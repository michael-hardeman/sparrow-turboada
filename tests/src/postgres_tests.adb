with Sparrow;          use Sparrow;
with Text_IO;
with Checks;           use Checks;
with Ada.Exceptions;
with Sparrow.Postgres; use Sparrow.Postgres;
with Sparrow.Templates;

-- Against the server postgres_server.sh starts on localhost:15432.
procedure Postgres_Tests is

   BASE  : constant Str := "postgres://postgres:sparrow%20p%C3%A4ssword@localhost:15432/sparrow";
   PLAIN : constant Str := BASE & "?sslmode=disable";
   SAFE  : constant Str := BASE & "?sslmode=verify-full&sslrootcert=data/cert.pem&application_name=sparrow-tests";

   -- Whether connecting to Url fails, and Last_Failure then holds Expected.
   function Refused (Url : Str; Expected : Str) return Boolean is
      Store : Connection;
      begin
         Connect (Store, Url);
         Disconnect (Store);
         return False;
      exception
         when Connection_Error =>
            declare
               REASON : constant Str := Last_Failure (Store);
               FOUND  : constant Boolean :=
                  (for some Position in REASON'First..REASON'Last - Expected'Length + 1 =>
                    REASON (Position..Position + Expected'Length - 1) = Expected);
            begin
               if not FOUND then
                  Text_IO.Put_Line (To_String ("   refused for another reason: " & REASON));
               end if;
               Disconnect (Store);
               return Found;
            end;
      end;

   INSERT_ITEM : aliased constant Statement := Define
      ("insert_item",
      "insert into item (small, medium, large, name, flag, ratio, single, stamp, blob, numbers, words) "
      & "values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11) returning id",
      (Int2_Oid, Int4_Oid, Int8_Oid, Text_Oid, Bool_Oid, Float8_Oid, Float4_Oid, Timestamptz_Oid, Bytea_Oid,
       Int4_Array_Oid, Text_Array_Oid));
   SELECT_ITEM : aliased constant Statement := Define
      ("select_item",
      "select small, medium, large, name, flag, ratio, single, stamp, blob, numbers, words from item where id = $1",
      (1 => Int8_Oid));
   RENAME_ALL  : aliased constant Statement := Define ("rename_all", "update item set name = $1", (1 => Text_Oid));
   INSERT_NAME : aliased constant Statement := Define
      ("insert_name", "insert into item (name) values ($1)", (1 => Text_Oid));
   COUNT_ITEMS : aliased constant Statement := Define ("count_items", "select count(*) from item");
   INSERT_SMALL : aliased constant Statement := Define
      ("insert_small", "insert into item (name, small, single) values ($1, $2, $3)");   -- types inferred
   FIND_SMALL   : aliased constant Statement := Define
      ("find_small", "select small, name as label, single from item where name like $1 order by id");
   USING_TLS   : aliased constant Statement := Define
      ("using_tls", "select ssl, current_setting('application_name') from pg_stat_ssl where pid = pg_backend_pid()");

   Store   : Connection;
   Result  : Statement_Result;
   Results : Result_Array (1..3);
   STAMP   : constant Unix_Microseconds := 1_700_000_000_123_456;
   NAME    : constant Str_UTF8 := Str_UTF8 ("Gr" & U_UMLAUT & SHARP_S & "e, " & CHINESE_WORLD);
   Id      : Long;
      begin
         begin
            Connect (Store, PLAIN);
         exception
            when Connection_Error =>
               Check (False, "the test server on localhost:15432 (start it with tests/servers.sh): " & Last_Failure (Store));
               Disconnect (Store);
               Finish ("postgres");
               return;
         end;
         Check (Is_Connected (Store), "connect with SCRAM, unencrypted");
         Disconnect (Store);
         Check (not Is_Connected (Store), "disconnect");

         Check (Refused ("postgres://postgres:wrong@localhost:15432/sparrow?sslmode=disable", "password"),
            "a wrong password is refused");
         Check (Refused (BASE & "?sslmode=verify-full", "certificate verify failed"),
            "self-signed certificate against the system roots");
         Check (Refused ("postgres://postgres:x@127.0.0.1:15432/sparrow?sslmode=verify-full&sslrootcert=data/cert.pem",
                    "does not match host name"),
              "verify-full refuses a certificate that does not name the host");
         Check (Refused (BASE & "?sslmode=sometimes", "sslmode"), "an unknown sslmode");
         Check (Refused ("postgres://postgres:x@localhost:1/sparrow?connect_timeout=2", "connect"), "connection refused");
         Check (Refused ("postgres://localhost:99999/x", "invalid port"), "bad port");

         Connect (Store, SAFE);
         Prepare (Store, USING_TLS);
         Bind (Store, USING_TLS);
         Execute (Store);
         Fetch (Store, Result);
         Check (Result.Succeeded and then Result.Row_Count = 1 and then Boolean_Value (Store, Field_At (Store, Result, 1, 1)),
            "verify-full: the session is encrypted");
         Check (Text (Store, Field_At (Store, Result, 1, 2)) = "sparrow-tests", "URL options become session settings");

         Run_Script (Store, "drop table if exists item; create table item (id bigserial primary key, small int2, "
                 & "medium int4, large int8, name text unique, flag bool, ratio float8, single float4, "
                 & "stamp timestamptz, blob bytea, numbers int4[], words text[])", Result);
         Check (Result.Succeeded, "run a script: " & Last_Failure (Store));

         -- The statements are local to this test program, which outlives the connection: the accesses do not dangle.
         Prepare (Store, Statement_List'(INSERT_ITEM'Unchecked_Access, SELECT_ITEM'Unchecked_Access,
                             RENAME_ALL'Unchecked_Access, INSERT_NAME'Unchecked_Access,
                             COUNT_ITEMS'Unchecked_Access));

         Bind (Store, INSERT_ITEM);
         Add_Parameter (Store, Long'(-12));
         Add_Parameter (Store, Long'(-100_000));
         Add_Parameter (Store, Long'(9_000_000_000));
         Add_Parameter (Store, NAME);
         Add_Parameter (Store, True);
         Add_Parameter (Store, Long_Float'(2.5));
         Add_Parameter (Store, Long_Float'(-0.25));
         Add_Timestamp (Store, STAMP);
         Add_Bytes (Store, "a" & NUL & Char'Val (255));
         Begin_Array (Store, Int4_Oid, 3);
         Add_Element (Store, Long'(1));
         Add_Element (Store, Long'(-2));
         Add_Element (Store, Long'(300));
         End_Array (Store);
         Begin_Array (Store, Text_Oid, 0);
         End_Array (Store);
         Execute (Store);
         Fetch (Store, Result);
         Check (Result.Succeeded and then Result.Row_Count = 1, "insert every parameter type: " & Last_Failure (Store));
         Id := Integer_Value (Store, Field_At (Store, Result, 1, 1));
         Check (Id >= 1, "returning id");

         Bind (Store, SELECT_ITEM);
         Add_Parameter (Store, Id);
         Execute (Store);
         Fetch (Store, Result);
         Check (Result.Succeeded and then Result.Row_Count = 1 and then Result.Column_Count = 11, "select it back");
         Check (Integer_Value (Store, Field_At (Store, Result, 1, 1)) = -12, "int2");
         Check (Integer_Value (Store, Field_At (Store, Result, 1, 2)) = -100_000, "int4");
         Check (Integer_Value (Store, Field_At (Store, Result, 1, 3)) = 9_000_000_000, "int8");
         Check (Text (Store, Field_At (Store, Result, 1, 4)) = NAME, "UTF-8 text");
         Check (Boolean_Value (Store, Field_At (Store, Result, 1, 5)), "bool");
         Check (Float_Value (Store, Field_At (Store, Result, 1, 6)) = 2.5, "float8");
         Check (Float_Value (Store, Field_At (Store, Result, 1, 7)) = -0.25, "float4");
         Check (Timestamp_Value (Store, Field_At (Store, Result, 1, 8)) = STAMP, "timestamptz");
         Check (Bytes (Store, Field_At (Store, Result, 1, 9)) = "a" & NUL & Char'Val (255), "bytea");
         declare
            NUMBERS : constant Sparrow.Postgres.Field := Field_At (Store, Result, 1, 10);
         begin
            Check (Element_Count (Store, NUMBERS) = 3
               and then Integer_Value (Store, Element (Store, NUMBERS, 2)) = -2
               and then Integer_Value (Store, Element (Store, NUMBERS, 3)) = 300
               and then Is_Null (Element (Store, NUMBERS, 4)), "int4[]");
         end;
         Check (Element_Count (Store, Field_At (Store, Result, 1, 11)) = 0, "empty text[]");
         Check (Is_Null (Field_At (Store, Result, 1, 12)) and then Is_Null (Field_At (Store, Result, 2, 1)),
            "outside the result reads as NULL");

         -- A pipeline: three groups sent at once, read in order. The second fails and leaves the others alone.
         Bind (Store, INSERT_NAME); Add_Parameter (Store, "second"); Execute (Store); Sync (Store);
         Bind (Store, INSERT_NAME); Add_Parameter (Store, NAME); Execute (Store);
         Bind (Store, INSERT_NAME); Add_Parameter (Store, "skipped"); Execute (Store); Sync (Store);
         Bind (Store, COUNT_ITEMS); Execute (Store); Sync (Store);
         Flush (Store);
         Read_Results (Store, Results (1..1));
         Check (Results (1).Succeeded and then Results (1).Affected_Rows = 1, "pipelined insert");
         Read_Results (Store, Results (1..2));
         Check (not Results (1).Succeeded and then Results (1).State = Unique_Violation, "unique violation's SQLSTATE");
         Check (not Results (2).Succeeded and then Results (2).State = No_State, "the rest of a failed group is skipped");
         Read_Results (Store, Results (1..1));
         Check (Results (1).Succeeded and then Integer_Value (Store, Field_At (Store, Results (1), 1, 1)) = 2,
            "a failed group rolls back alone");

         Bind (Store, RENAME_ALL);
         Add_Null (Store);
         Execute (Store);
         Fetch (Store, Result);
         Check (Result.Succeeded and then Result.Affected_Rows = 2, "affected rows of an update");

         -- Too few parameters: the pipeline cannot be sent, and the connection stays usable once it is discarded.
         Bind (Store, SELECT_ITEM);
         Execute (Store);
         begin
            Fetch (Store, Result);
            Check (False, "a statement missing parameters is refused");
         exception
            when Connection_Error =>
               Check (True, "a statement missing parameters is refused");
               Discard_Unsent (Store);
         end;
         Bind (Store, INSERT_ITEM);
         Add_Parameter (Store, Long'(40_000));   -- does not fit int2
         begin
            Flush (Store);
            Check (False, "an integer too wide for its parameter is refused");
         exception
            when Connection_Error =>
               Check (True, "an integer too wide for its parameter is refused");
               Discard_Unsent (Store);
         end;
         Bind (Store, COUNT_ITEMS);
         Execute (Store);
         Fetch (Store, Result);
         Check (Result.Succeeded and then Integer_Value (Store, Field_At (Store, Result, 1, 1)) = 2,
            "usable after discarding");

         Run_Script (Store, "selec 1", Result);
         Check (not Result.Succeeded and then Result.State = "42601" and then Last_Failure (Store)'Length > 0,
            "a script with a syntax error");
         Run_Script (Store, "begin; insert into item (name) values ('x'); rollback; select generate_series(1, 100000)", Result);
         Check (Result.Succeeded, "a script returning many rows");
         begin
            Prepare (Store, COUNT_ITEMS);
            Check (False, "preparing a statement twice fails");
         exception
            when Connection_Error =>
               Check (Last_Failure (Store)'Length > 0, "preparing a statement twice fails");
         end;

         -- inferred parameter types, one-call queries, rows by name
         declare
            Seen  : Natural := 0;
            Total : Long    := 0;
         begin
            Prepare (Store, INSERT_SMALL);
            Prepare (Store, FIND_SMALL);
            Query (Store, INSERT_SMALL, (+"inferred one", +Long'(7), +Long_Float'(0.25)), Result);
            Check (Result.Succeeded and then Result.Affected_Rows = 1, "a one-call insert with inferred int2 and float4");
            Query (Store, INSERT_SMALL, (+"inferred two", +Integer'(9), Null_Value), Result);
            Check (Result.Succeeded, "a one-call insert with a NULL: " & Last_Failure (Store));
            Query (Store, FIND_SMALL, (1 => +"inferred%"), Result);
            Check (Result.Succeeded and then Result.Row_Count = 2, "a one-call select");
            Check (Column_Of (Store, Result, "label") = 2 and then Column_Of (Store, Result, "name") = 0,
               "columns found by their AS names");
            Check (Text (Store, Field_At (Store, Result, 2, "label")) = "inferred two", "a field by column name");
            for Row in Rows (Store, Result) loop
               Seen  := Seen + 1;
               Total := Total + Row.Integer_Value ("small");
               Check (Row.Number = Seen and then Row.Text (2) = (if Seen = 1 then "inferred one" else "inferred two"),
                  "rows in order, read by number");
               Check (Row.Is_Null ("single") = (Seen = 2), "NULL read by name");
            end loop;
            Check (Seen = 2 and then Total = 16 and then Float_Value (Store, Field_At (Store, Result, 1, "single")) = 0.25,
               "rows read by name");
            for Row in Rows (Store, Result) loop
               begin
                  Check (Row.Integer_Value ("missing") = 0, "an unknown column raises");
               exception
                  when Constraint_Error => Check (True, "an unknown column raises");
               end;
               exit;
            end loop;
            begin
               Query (Store, FIND_SMALL, (+"x", +"too many"), Result);
               Check (False, "too many parameters raise");
            exception
               when Connection_Error => Check (True, "too many parameters raise");
            end;
            Query (Store, COUNT_ITEMS, Result);
            Check (Result.Succeeded and then Result.Row_Count = 1, "usable after a refused query");

            -- rows into a template, decoded from binary by column type
            Query (Store, FIND_SMALL, (1 => +"inferred%"), Result);
            declare
               procedure Add_Result_Rows is new Sparrow.Templates.Add_Rows (Result_Reader);
               Page    : Sparrow.Templates.Template;
               Data    : Sparrow.Templates.Binding_Set;
               Into    : Sparrow.Buffer;
               Valid   : Boolean;
               Reading : Result_Reader := Reader (Store, Result);
            begin
               Sparrow.Templates.Compile
                  (Page, "{{#items}}{{label}}={{small}}/{{single}}{{^single}}-{{/single}};{{/items}}", Valid);
               Add_Result_Rows (Data, "items", Reading);
               Sparrow.Templates.Render (Page, Sparrow.Templates.Source (Data), Into);
               Equal (Sparrow.Content (Into), "inferred one=7/0.25;inferred two=9/-;",
                  "Postgres rows rendered by a template");
               Sparrow.Free (Into);
            end;
            Run_Script (Store, "SELECT 5 AS n, 'x' AS t", Result);
            declare
               Reading : Result_Reader := Reader (Store, Result);
            begin
               Check (Next_Row (Reading) and then Column_Name (Reading, 1) = "n" and then Text (Reading, 1) = "5"
                  and then Text (Reading, 2) = "x" and then not Next_Row (Reading), "a script's text rows read as text");
            end;
         end;

         -- migrations
         declare
            STEPS  : constant Step_List :=
               (Step (1, "DROP TABLE IF EXISTS note; CREATE TABLE note (id bigserial PRIMARY KEY, body text NOT NULL)"),
               Step (2, "ALTER TABLE note ADD COLUMN pinned bool NOT NULL DEFAULT false;"
                     & " INSERT INTO note (body) VALUES ('first')"));
            BROKEN : constant Step_List :=
               (STEPS (1), STEPS (2), Step (3, "INSERT INTO note (body) VALUES ('third'); ALTER TABLE nowhere ADD x int"));
         begin
            Run_Script (Store, "DROP TABLE IF EXISTS schema_migrations", Result);
            Check (Schema_Version (Store) = 0, "a database never migrated is at version 0");
            Apply_Migrations (Store, STEPS);
            Apply_Migrations (Store, STEPS);
            Check (Schema_Version (Store) = 2, "migrated to the last step");
            Run_Script (Store, "SELECT count(*)::text FROM note", Result);   -- after Version: its script replaces the rows
            Check (Result.Succeeded and then Text (Store, Field_At (Store, Result, 1, 1)) = "1", "each step ran once");
            begin
               Apply_Migrations (Store, BROKEN);
               Check (False, "a failing step raises");
            exception
               when Error : Migration_Error =>
                  Check (To_Str (Ada.Exceptions.Exception_Message (Error))'Length > 12
                     and then To_Str (Ada.Exceptions.Exception_Message (Error)) (1..12) = "migration 3:",
                     "a failing step raises, naming it");
            end;
            Check (Schema_Version (Store) = 2, "a failing step leaves the version as it was");
            Run_Script (Store, "SELECT count(*)::text FROM note", Result);
            Check (Text (Store, Field_At (Store, Result, 1, 1)) = "1", "a failing step leaves the data as it was");
         end;

         declare
            type Two_Workers is range 1..2;
            function Location return Str is (PLAIN);
            package Workers is new Per_Worker (Two_Workers, Location, Statements => (1 => COUNT_ITEMS'Unchecked_Access));   -- the test outlives Workers
            Result : Statement_Result;
         begin
            Workers.Open (2);
            Check (Workers.Is_Ready (2) and then not Workers.Is_Ready (1), "Per_Worker: Open connects that worker only");
            Query (Workers.Connection (2), COUNT_ITEMS, Result);
            Check (Result.Succeeded and then Result.Row_Count = 1, "Per_Worker: the connection has its statements prepared");
            Workers.Close (2);
            Query (Workers.Connection (2), COUNT_ITEMS, Result);
            Check (Workers.Is_Ready (2) and then Result.Succeeded, "Per_Worker: a lost connection is made again, prepared");
            Workers.Close (2);
         end;

         Disconnect (Store);
         Finish ("postgres");
      end;
