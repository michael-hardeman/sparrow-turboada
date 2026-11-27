with Sparrow;        use Sparrow;
with Sparrow.Http;
with Ada.Exceptions;
with Text_IO;
with Checks;         use Checks;
with Sparrow.Http.Test_Requests;
-- TODO: BUG-14: with the parent explicitly; a project link drops a parent body reached only through a child.
with Sparrow.Valkey; use Sparrow.Valkey;
with Sparrow.Valkey.Protocol_Checks;

-- The protocol on its own, then against the server valkey_server.sh starts (skipped when nothing listens on
-- localhost:16379).
procedure Valkey_Tests is

   CRLF : constant Str := (CR, LF);

   PASSWORD : constant Str := "sparrow%20p%C3%A4ssword";
   PLAIN    : constant Str := Str'("valkey://:") & PASSWORD & "@localhost:16379";
   SECURE   : constant Str := Str'("valkeys://default:") & PASSWORD & "@localhost:16380/2";

   procedure Url_Tests is
      function Refused (Url : Str) return Boolean is
         Unused : Server;
         begin
            Unused := Server_At (Url);
            return False;
         exception
            when Constraint_Error =>
               return True;
         end;
         begin
            Check (not Refused ("valkey://localhost") and then not Refused ("redis://h:1/15")
               and then not Refused ("rediss://user:p%40ss@[::1]:6380/0") and then not Refused ("valkeys://:pw@cache"),
               "server URLs of each form");
            Check (Refused ("http://localhost") and then Refused ("valkey://") and then Refused ("valkey://h:0")
               and then Refused ("valkey://h:65536") and then Refused ("valkey://h:x") and then Refused ("valkey://h/x")
               and then Refused ("valkey://[::1") and then Refused ("valkey://:%zz@h"),
               "malformed server URLs are refused");
         end;

   -- Whether connecting to Url fails with a message that holds Expected.
   function Connect_Refused (Url : Str; Expected : Str; Trust_File : Str := "") return Boolean is
      Link : Connection;
      begin
         Connect (Link, Server_At (Url, Trust_File => Trust_File, Timeout => 2_000));
         return False;
      exception
         when Problem : Connection_Error =>
            declare
               REASON : constant Str := To_Str (Ada.Exceptions.Exception_Message (Problem));
            begin
               if Sparrow.Index (REASON, Expected) = 0 then
                  Text_IO.Put_Line (To_String (Str'("   refused for another reason: " & REASON)));
                  return False;
               end if;
               return not Is_Connected (Link);
            end;
      end;

   function Now return Long is
      Seconds : Unix_Seconds := 0;
      begin
         Read_Clock (Seconds);
         return Long (Seconds);
      end;

   Link   : Connection;
   Answer : Reply;
      begin
         Sparrow.Valkey.Protocol_Checks.Run;
         Url_Tests;

         begin
            Connect (Link, Server_At (PLAIN, Timeout => 2_000));
         exception
            when Problem : Connection_Error =>
               Text_IO.Put_Line (To_String (Str'("valkey: skipped, no test server (run tests/valkey_server.sh): "
                      & To_Str (Ada.Exceptions.Exception_Message (Problem)))));
               Finish ("valkey");
               return;
         end;
         Check (Is_Connected (Link), "connect and sign in, unencrypted");

         Check (Connect_Refused ("valkey://:wrong@localhost:16379", "WRONGPASS"), "a wrong password is refused");
         Check (Connect_Refused ("valkey://localhost:16379", "NOAUTH")
            or else Connect_Refused ("valkey://localhost:16379", "authentication"),
            "no password: the first command is refused");
         Check (Connect_Refused ("valkey://localhost:16399", "refused"), "nothing listening");
         Check (Connect_Refused (Str'("valkeys://:") & PASSWORD & "@localhost:16380", "certificate"),
            "TLS: a certificate the system does not trust is refused");

         -- The everyday commands.
         Delete (Link, "greeting");
         Check (Get (Link, "greeting", Default => "none") = "none" and then not Exists (Link, "greeting"),
            "a missing key gives the default");
         Set (Link, "greeting", "hello");
         Check (Get (Link, "greeting") = "hello" and then Exists (Link, "greeting"), "set, then get");
         declare
            BINARY : constant Str                := Str'("a") & NUL & CRLF & Str'(U_UMLAUT) & Char'Val (255);
            LARGE  : constant Str (1..5_000_000) := (others => 'v');
         begin
            Set (Link, "binary", BINARY);
            Check (Get (Link, "binary") = BINARY, "any bytes come back as they went");
            Set (Link, "large", LARGE);
            Check (Get (Link, "large") = LARGE, "a 5 MB value");
            Delete (Link, "large");
         end;
         Delete (Link, "counter");
         Check (Increment (Link, "counter") = 1 and then Increment (Link, "counter", By => 41) = 42,
            "a counter");
         Check (Expire (Link, "counter", 100) and then not Expire (Link, "no such key", 100), "expiry");
         Set (Link, "short", "lived", Lifetime => 1);
         Start (Link, "TTL"); Add (Link, "short");
         Read_Reply (Link, Answer);
         Check (Kind (Answer) = Number and then Number (Answer) in 0..1, "a value with a lifetime");
         begin
            Set (Link, "counter", "not a number");
            Check (Increment (Link, "counter") = 0, "a refused helper command raises Command_Error");
         exception
            when Command_Error =>
               Check (Is_Connected (Link), "a refused helper command raises Command_Error");
         end;

         -- A counter for a window, and setting only what is absent.
         Delete (Link, "window");
         Check (Increment (Link, "window", Lifetime => 100) = 1, "a window counter starts");
         Start (Link, "EXPIRE"); Add (Link, "window"); Add (Link, 30);
         Read_Reply (Link, Answer);
         Check (Increment (Link, "window", By => 4, Lifetime => 100) = 5, "a window counter counts");
         Start (Link, "TTL"); Add (Link, "window");
         Read_Reply (Link, Answer);
         Check (Number (Answer) in 29..30, "a window counter keeps the end it has");
         Set (Link, "window", "not a number");
         begin
            Check (Increment (Link, "window", Lifetime => 100) = 0, "a window counter of text is refused");
         exception
            when Command_Error =>
               Check (Is_Connected (Link) and then Replies_Due (Link) = 0, "a window counter of text is refused");
         end;
         Delete (Link, "once");
         Check (Set_If_Absent (Link, "once", "first", Lifetime => 60), "set when absent");
         Check (not Set_If_Absent (Link, "once", "second") and then Get (Link, "once") = "first",
            "not set when present");

         -- Any command, pipelined.
         Delete (Link, "list");
         for Position in 1..1_000 loop
            Start (Link, "RPUSH"); Add (Link, "list"); Add (Link, Long (Position));
         end loop;
         Check (Replies_Due (Link) = 1_000, "a thousand commands built");
         declare
            Every_Reply : Boolean := True;
         begin
            for Position in 1..1_000 loop
               Read_Reply (Link, Answer);
               Every_Reply := Every_Reply and then Kind (Answer) = Number
                         and then Number (Answer) = Long (Position);
            end loop;
            Check (Every_Reply and then Replies_Due (Link) = 0, "a thousand replies, in order");
         end;
         Start (Link, "LRANGE"); Add (Link, "list"); Add (Link, 0); Add (Link, -1);
         Read_Reply (Link, Answer);
         Check (Kind (Answer) = List and then Count (Answer) = 1_000 and then Text (Link, Item (Link, Answer, 1)) = "1"
            and then Text (Link, Item (Link, Answer, 1_000)) = "1000", "a list reply");
         Start (Link, "EVAL"); Add (Link, "return {1, {'x', false}, 'y'}"); Add (Link, 0);
         Read_Reply (Link, Answer);
         declare
            INNER : constant Reply := Item (Link, Answer, 2);
         begin
            Check (Kind (Answer) = List and then Count (Answer) = 3 and then Number (Item (Link, Answer, 1)) = 1
               and then Kind (INNER) = List and then Count (INNER) = 2 and then Text (Link, Item (Link, INNER, 1)) = "x"
               and then Kind (Item (Link, INNER, 2)) = Nil and then Text (Link, Item (Link, Answer, 3)) = "y",
               "a nested reply");
         end;
         Start (Link, "NO-SUCH-COMMAND");
         Read_Reply (Link, Answer);
         Check (Kind (Answer) = Error and then Sparrow.Index (Text (Link, Answer), "unknown command") > 0,
            "a refused command is an Error reply");
         Start (Link, "PING");
         Read_Reply (Link, Answer);
         Check (Kind (Answer) = Status and then Text (Link, Answer) = "PONG", "the connection goes on after a refusal");

         -- TLS, with the test certificate trusted, on database 2.
         declare
            Safe : Connection;
         begin
            Connect (Safe, Server_At (SECURE, Trust_File => "data/cert.pem"));
            Set (Safe, "greeting", "over TLS");
            Check (Get (Safe, "greeting") = "over TLS" and then Get (Link, "greeting") = "hello",
               "TLS, on its own database");
            Close (Safe);
            Check (not Is_Connected (Safe), "close");
         exception
            when Problem : Connection_Error =>
               Check (False, Str'("TLS: ") & To_Str (Ada.Exceptions.Exception_Message (Problem)));
         end;

         -- The server ends the connection: Connection_Error, and the connection is closed.
         declare
            Victim : Connection;
         begin
            Connect (Victim, Server_At (PLAIN));
            Start (Victim, "CLIENT"); Add (Victim, "SETNAME"); Add (Victim, "victim");
            Read_Reply (Victim, Answer);
            Start (Link, "CLIENT"); Add (Link, "KILL"); Add (Link, "SKIPME"); Add (Link, "yes");
            Add (Link, "TYPE"); Add (Link, "normal");
            Read_Reply (Link, Answer);
            begin
               Check (Get (Victim, "greeting") = "", "a lost connection raises Connection_Error");
            exception
               when Connection_Error =>
                  Check (not Is_Connected (Victim), "a lost connection raises Connection_Error, and is closed");
            end;
         end;
         Check (Is_Connected (Link), "the connection that killed the others lives");

         -- Sessions kept in Valkey.
         declare
            package Http renames Sparrow.Http;
            TABLE : constant Http.Session_Table_Access := Valkey.Sessions (PLAIN, Prefix => "test:", Connections => 2);
            KEPT  : constant Http.Store                := Http.Table_Store (TABLE);
            ENDS  : constant Long                      := Now + 600;

            Request : Http.Http_Request;

            -- TODO: BUG-26: Http.Get (...) is taken for the Method literal, so the session's Get is renamed.
            function Value_Of (This : Http.Session; Name : Str; Default : Str_UTF8 := "") return Str_UTF8 renames Http.Get;

            -- The table's callbacks.
            procedure Write (Id, User, Data : Str; Expires : Long) is
               begin
                  TABLE.On_Write (TABLE.Context, Id, User, Data, Expires);
               end;
            function Read (Id : Str) return Str is (TABLE.On_Read (TABLE.Context, Id));
            procedure Delete (Id : Str) is
               begin
                  TABLE.On_Delete (TABLE.Context, Id);
               end;
            procedure Delete_User (User : Str) is
               begin
                  TABLE.On_Delete_User (TABLE.Context, User);
               end;

            function Loaded (Id : Str) return Http.Session is
               begin
                  Sparrow.Http.Test_Requests.Load
                     (Request, Str'("GET / HTTP/1.1") & CRLF & "Host: localhost" & CRLF
                               & (if Id = "" then "" else Str'("Cookie: session=") & Id & CRLF) & CRLF);
                  return Http.Load (KEPT, Request);
               end;

            -- Saves Session; the id the cookie carries.
            function Saved (Session : in out Http.Session) return Str is
               Response : Http.Http_Response;
               Head     : Buffer;
               begin
                  Http.Save (KEPT, Session, Response);
                  Http.Write_Head (Response, Head, 0, Keep_Alive => True);
                  declare
                     TEXT  : constant Str     := Content (Head);
                     FIRST : constant Natural := Sparrow.Index (TEXT, "session=");
                  begin
                     Free (Head);
                     Http.Free (Response);
                     return (if FIRST = 0 then "" else TEXT (FIRST + 8..FIRST + 8 + 42));
                  end;
               end;
         begin
            Write ("a", "", "data a", ENDS);
            Write ("b", "7", "data b", ENDS);
            Write ("c", "7", "data c", ENDS);
            Write ("d", "8", "data d", ENDS);
            Check (Read ("a") = "data a" and then Read ("b") = "data b" and then Read ("none") = "",
               "the table: write, read");
            Check (Get (Link, "test:session:b") = "data b" and then Exists (Link, "test:user:7"),
               "the table: one key a session, one set a user");
            Start (Link, "TTL"); Add (Link, "test:session:b");
            Read_Reply (Link, Answer);
            Check (Number (Answer) in 590..600, "the table: Valkey ends the session on time");
            Start (Link, "TTL"); Add (Link, "test:user:7");
            Read_Reply (Link, Answer);
            Check (Number (Answer) in 590..600, "the table: and the user's set with it");
            Delete ("a");
            Delete_User ("7");
            Check (Read ("a") = "" and then Read ("b") = "" and then Read ("c") = ""
               and then Read ("d") = "data d" and then not Exists (Link, "test:user:7"),
               "the table: delete one, then every session of user 7 and only those");
            Delete_User ("8");

            declare
               Session : Http.Session := Loaded ("");
               Id      : Buffer;
            begin
               Http.Set (Session, "user", "9");
               Http.Set (Session, "cart", "3 apples");
               Append (Id, Saved (Session));
               Check (Id.Length = 43 and then Value_Of (Loaded (Content (Id)), "cart") = "3 apples",
                  "a Table_Store over Valkey: the session comes back by its id");
               Http.Revoke_User (KEPT, "9");
               Check (not Http.Has (Loaded (Content (Id)), "cart"), "and Revoke_User ends it");
               Free (Id);
            end;

            -- Valkey restarts under the table: the next call connects again.
            Start (Link, "CLIENT"); Add (Link, "KILL"); Add (Link, "SKIPME"); Add (Link, "yes");
            Add (Link, "TYPE"); Add (Link, "normal");
            Read_Reply (Link, Answer);
            Write ("e", "", "data e", ENDS);
            Check (Read ("e") = "data e", "the table connects again after losing its connections");
            Delete ("e");

            -- Many tasks at once share the table's two connections.
            declare
               task type Visitor is
                  entry Visit (Number : Positive);
               end;
               task body Visitor is
                  Order : Positive;
                  begin
                     accept Visit (Number : Positive) do
                        Order := Number;
                     end;
                     declare
                        ID : constant Str := Str'("visitor") & Image (Long (Order));
                     begin
                     for Round in 1..50 loop
                        Write (ID, "", ID & Image (Long (Round)), ENDS);
                        if Read (ID) /= ID & Image (Long (Round)) then
                           Text_IO.Put_Line (To_String (Str'("   " & ID & " read another's write")));
                        end if;
                     end loop;
                     Delete (Id);
                     end;
                  exception
                     when Problem : others =>
                        Text_IO.Put_Line ("   visitor: " & Ada.Exceptions.Exception_Information (Problem));
                  end;
               Visitors : array (1..8) of Visitor;
            begin
               for Index in Visitors'Range loop
                  Visitors (Index).Visit (Index);
               end loop;
            end;
            Check (Read ("visitor1") = "" and then Read ("visitor8") = "",
               "eight tasks share two connections");
            Sparrow.Http.Test_Requests.Free (Request);
         end;

         -- Rate limits counted in Valkey: two limits of the same name stand for two servers.
         declare
            package Limits renames Sparrow.Http;
            FIRST_SERVER  : constant Limits.Limit :=
               Limits.Per_Client (0.001, 3, Store => Valkey.Buckets (PLAIN, Name => "test-shared"));
            SECOND_SERVER : constant Limits.Limit :=
               Limits.Per_Client (0.001, 3, Store => Valkey.Buckets (PLAIN, Name => "test-shared"));
            OTHER_LIMIT   : constant Limits.Limit :=
               Limits.Per_Client (0.001, 1, Store => Valkey.Buckets (PLAIN, Name => "test-other"));
            UNREACHABLE   : constant Limits.Limit :=
               Limits.Per_Client (0.001, 1, Store => Valkey.Buckets ("valkey://localhost:16399", Name => "x"));
            Allowed     : Boolean;
            Retry_After : Natural;
            Every       : Boolean;
         begin
            Delete (Link, "sparrow:limit:test-shared:192.0.2.1");
            Delete (Link, "sparrow:limit:test-other:192.0.2.1");
            Delete (Link, "sparrow:limit:test-shared:192.0.2.2");
            Limits.Take (FIRST_SERVER, "192.0.2.1", Allowed, Retry_After);
            Every := Allowed;
            Limits.Take (SECOND_SERVER, "192.0.2.1", Allowed, Retry_After);
            Every := Every and then Allowed;
            Limits.Take (FIRST_SERVER, "192.0.2.1", Allowed, Retry_After);
            Check (Every and then Allowed, "a shared bucket gives its burst, whichever server asks");
            Limits.Take (SECOND_SERVER, "192.0.2.1", Allowed, Retry_After);
            Check (not Allowed and then Retry_After in 999..1000, "then refuses on every server, and says how long");
            Limits.Take (FIRST_SERVER, "192.0.2.2", Allowed, Retry_After);
            Check (Allowed, "another client has its own bucket");
            Limits.Take (OTHER_LIMIT, "192.0.2.1", Allowed, Retry_After);
            Check (Allowed, "another limit has its own buckets");
            Start (Link, "PTTL"); Add (Link, "sparrow:limit:test-shared:192.0.2.1");
            Read_Reply (Link, Answer);
            Check (Number (Answer) in 2_000_000..3_001_000, "an empty bucket expires once it would be full again");
            Limits.Take (UNREACHABLE, "192.0.2.1", Allowed, Retry_After);
            Limits.Take (UNREACHABLE, "192.0.2.1", Allowed, Retry_After);
            Check (Allowed and then Retry_After = 0, "with Valkey out of reach, requests are let through");
         end;

         Close (Link);
         Finish ("valkey");
      end;
