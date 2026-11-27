with Sparrow.Http;             use Sparrow.Http;
with Sparrow;                  use Sparrow;
with Sparrow.Json;             use Sparrow.Json;
with Sparrow.Jwt;              use Sparrow.Jwt;
with Sparrow.Telemetry;
with Sparrow.Postgres;         use Sparrow.Postgres;
with Unchecked_Deallocation;

package body Note_Routes is

   Issuer_Url   : Str_Unbound;
   Database_Url : Str_Unbound;

   -----------------
   -- Issuer Keys --
   -----------------

   protected Trusted is
      procedure Replace (Keys : Key_Set; Now : Unix_Seconds);
      procedure Mark    (Now : Unix_Seconds);
      function  Keys    return Key_Set;
      function  Fetched return Unix_Seconds;
   private
      Current : Key_Set      := EMPTY_SET;
      When_At : Unix_Seconds := 0;
   end;

   protected body Trusted is

      procedure Replace (Keys : Key_Set; Now : Unix_Seconds) is
         begin
            Current := Keys;
            When_At := Now;
         end;

      procedure Mark (Now : Unix_Seconds) is
         begin
            When_At := Now;
         end;

      function Keys    return Key_Set      is (Current);
      function Fetched return Unix_Seconds is (When_At);

   end;

   procedure Fetch_Keys (Now : Unix_Seconds) is
      URL    : constant Str := To_Str (Issuer_Url) & "/.well-known/jwks.json";
      Answer : Http.Client_Response;
      begin
         Trusted.Mark (Now);
         -- TODO: BUG-26: through the prefix, Get is taken for the Method literal.
         Get (URL, Answer, Headers => "Accept: application/json");
         if Http.Status (Answer) /= 200 then
            Telemetry.Warning ("the issuer's keys were refused", Telemetry.Field ("url", URL),
                                  Telemetry.Field ("status", Long (Http.Status (Answer))));
            return;
         end if;
         declare
            KEYS : constant Key_Set := Parse_Jwks (Http.Content (Answer));
         begin
            if Count (KEYS) = 0 then
               Telemetry.Warning ("the issuer's JWKS has no signing key", Telemetry.Field ("url", URL));
            else
               Trusted.Replace (KEYS, Now);
               Telemetry.Info ("issuer keys fetched", Telemetry.Field ("url", URL),
                                  Telemetry.Field ("keys", Long (Count (KEYS))));
            end if;
         end;
      exception
         when Problem : Http.Request_Error =>
            Telemetry.Warning ("the issuer cannot be reached", Telemetry.Field ("url", URL),
                                  Telemetry.Field ("problem", To_Str (Exception_Message (Problem))));
      end;

   --------------
   -- Database --
   --------------

   STEPS : constant Sparrow.Postgres.Step_List :=
      (1 => Sparrow.Postgres.Step (1, Str'("CREATE TABLE notes (")
                                                 & "  id      bigserial PRIMARY KEY,"
                                                 & "  owner   text NOT NULL,"
                                                 & "  body    text NOT NULL,"
                                                 & "  created timestamptz NOT NULL DEFAULT now());"
                                                 & "CREATE INDEX notes_by_owner ON notes (owner, id)"));

   COLUMNS : constant Str := "id, body, extract(epoch FROM created)::bigint AS created";

   LIST_NOTES  : aliased constant Statement :=
      Define ("list_notes", "SELECT " & COLUMNS & " FROM notes WHERE owner = $1 ORDER BY id DESC LIMIT 100");
   FIND_NOTE   : aliased constant Statement :=
      Define ("find_note", "SELECT " & COLUMNS & " FROM notes WHERE owner = $1 AND id = $2");
   ADD_NOTE    : aliased constant Statement :=
      Define ("add_note", "INSERT INTO notes (owner, body) VALUES ($1, $2) RETURNING " & COLUMNS);
   DELETE_NOTE : aliased constant Statement :=
      Define ("delete_note", "DELETE FROM notes WHERE owner = $1 AND id = $2");

   type Connection_Access is access Connection;
   procedure Free is new Unchecked_Deallocation (Connection, Connection_Access);

   Connections : array (Worker_Id) of Connection_Access;

   procedure Open_Connection (Worker : Worker_Id) is
      begin
         Connections (Worker) := new Connection;
         Connect (Connections (Worker).all, To_Str (Database_Url));
         Prepare (Connections (Worker).all,
                  Statement_List'(LIST_NOTES'Access, FIND_NOTE'Access, ADD_NOTE'Access, DELETE_NOTE'Access));
      end;

   procedure Close_Connection (Worker : Worker_Id) is
      begin
         if Connections (Worker) /= null then
            Disconnect (Connections (Worker).all);
            Free (Connections (Worker));
         end if;
      end;

   function Database (Request : Http_Request) return Connection_Access is
      WORKER : constant Worker_Id := Sparrow.Http.Worker (Request);
      begin
         if Connections (WORKER) = null or else not Is_Connected (Connections (WORKER).all) then
            Close_Connection (WORKER);
            Open_Connection (WORKER);
         end if;
         return Connections (WORKER);
      end;

   function Database_Ready (Request : Http_Request) return Boolean
      is (declare
            WORKER : constant Worker_Count := Sparrow.Http.Worker (Request);
          begin
            WORKER in Worker_Id and then Connections (WORKER) /= null and then Is_Connected (Connections (WORKER).all));

   procedure Start (Issuer, Database : Str) is
      Setup : Connection;
      Now   : Unix_Seconds;
      begin
         Issuer_Url   := To_Str_Unbound (Issuer);
         Database_Url := To_Str_Unbound (Database);
         Connect (Setup, Database);
         Sparrow.Postgres.Apply_Migrations (Setup, STEPS);
         Disconnect (Setup);
         Sparrow.Read_Clock (Now);
         Fetch_Keys (Now);
      end;

   -------------
   -- Answers --
   -------------

   procedure Send_Error (Response : in out Http_Response; Status : Status_Code; Message : Str_UTF8) is
      Json : Builder (Response.Content'Access);
      begin
         Begin_Content (Response, Status, APPLICATION_JSON);
         Begin_Object (Json);
         Member (Json, "error", Message);
         End_Object (Json);
      end;

   procedure Write_Note (Json : in out Builder; Row : Sparrow.Postgres.Row) is
      begin
         Begin_Object (Json);
         Member (Json, "id",      Row.Integer_Value ("id"));
         Member (Json, "text",    Row.Text ("body"));
         Member (Json, "created", Str_UTF8 (Rfc3339 (To_Microseconds (Unix_Seconds (Row.Integer_Value ("created"))))));
         End_Object (Json);
      end;

   procedure Send_Note (Response : in out Http_Response;
                        Db       : Connection_Access;
                        Result   : Statement_Result;
                        Status   : Status_Code := OK) is
      Json  : Builder (Response.Content'Access);
      Found : Boolean := False;
      begin
         for Row in Rows (Db.all, Result) loop
            Begin_Content (Response, Status, APPLICATION_JSON);
            Write_Note (Json, Row);
            Found := True;
         end loop;
         if not Found then
            Send_Error (Response, NOT_FOUND, "no such note");
         end if;
      end;

   -------------
   -- Callers --
   -------------

   REFETCH_AFTER : constant Unix_Seconds := 10;

   function Caller (Request : Http_Request; Response : in out Http_Response) return Str is
      TOKEN  : constant Str          := Sparrow.Jwt.Bearer_Token (Header (Request, "Authorization"));
      NOW    : constant Unix_Seconds := Sparrow.Http.Now (Request);
      Claims : Document (Node_Capacity => 32, Text_Capacity => 2048);
      Valid  : Boolean := False;
      begin
         if TOKEN'Length in 1..MAX_SIGNED_TOKEN_LENGTH then
            if not Has_Key (Trusted.Keys, Key_Id_Of (TOKEN)) and then NOW - Trusted.Fetched >= REFETCH_AFTER then
               Fetch_Keys (NOW);
            end if;
            Verify (Trusted.Keys, TOKEN, NOW, Claims, Valid);
         end if;
         if Valid and then Str (Text (Claims, "iss")) = To_Str (Issuer_Url)
            and then Text (Claims, "aud") = "notes" and then Text (Claims, "sub")'Length in 1..64
         then
            return Str (Text (Claims, "sub"));
         end if;
         Set_Header (Response, "WWW-Authenticate", "Bearer");
         Send_Error (Response, UNAUTHORIZED, "a valid bearer token from the issuer is required");
         return "";
      end;

   ------------
   -- Routes --
   ------------

   procedure List (Request : Http_Request; Response : in out Http_Response) is
      USER : constant Str := Caller (Request, Response);
      begin
         if USER = "" then
            return;
         end if;
         declare
            DB     : constant Connection_Access := Database (Request);
            Result : Statement_Result;
            Json   : Builder (Response.Content'Access);
         begin
            Query (DB.all, LIST_NOTES, (1 => +Str_UTF8 (USER)), Result);
            Begin_Content (Response, OK, APPLICATION_JSON);
            Begin_Array (Json);
            for Row in Rows (DB.all, Result) loop
               Write_Note (Json, Row);
            end loop;
            End_Array (Json);
         end;
      end;

   NOTE_RULES : constant Rule_List := (1 => Required ("text", Text_Shape, Shortest => 1, Longest => 10_000));

   procedure Create (Request : Http_Request; Response : in out Http_Response) is
      USER : constant Str := Caller (Request, Response);
      begin
         if USER = "" then
            return;
         end if;
         declare
            Fields : Document (Json_Nodes (Request), Json_Text (Request));
            Db     : Connection_Access;
            Result : Statement_Result;
         begin
            Parse_Json (Request, Fields);
            if not Is_Valid (Fields) or else Problem (Fields, NOTE_RULES) /= "" then
               Send_Error (Response, UNPROCESSABLE_CONTENT,
                           (if Is_Valid (Fields) then Problem (Fields, NOTE_RULES) else "the body is not JSON"));
               return;
            end if;
            Db := Database (Request);
            Query (Db.all, ADD_NOTE, (+Str_UTF8 (USER), +Text (Fields, "text")), Result);
            Send_Note (Response, Db, Result, CREATED);
         end;
      end;

   procedure Show (Request : Http_Request; Response : in out Http_Response) is
      USER : constant Str := Caller (Request, Response);
      begin
         if USER = "" then
            return;
         end if;
         declare
            DB     : constant Connection_Access := Database (Request);
            Result : Statement_Result;
         begin
            Query (DB.all, FIND_NOTE, (+Str_UTF8 (USER), +Integer_Parameter (Request, "id")), Result);
            Send_Note (Response, DB, Result);
         end;
      end;

   procedure Remove (Request : Http_Request; Response : in out Http_Response) is
      USER : constant Str := Caller (Request, Response);
      begin
         if USER = "" then
            return;
         end if;
         declare
            DB     : constant Connection_Access := Database (Request);
            Result : Statement_Result;
         begin
            Query (DB.all, DELETE_NOTE, (+Str_UTF8 (USER), +Integer_Parameter (Request, "id")), Result);
            if Result.Affected_Rows = 0 then
               Send_Error (Response, NOT_FOUND, "no such note");
            else
               Response.Status := NO_CONTENT;
            end if;
         end;
      end;

end;
