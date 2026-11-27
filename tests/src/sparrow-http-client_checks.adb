with Ada.Exceptions;
with Checks;
with Http_Handlers; use Http_Handlers;

-- The outbound client: its URL and response-head parsing, against a Sparrow server in this process (plain and
-- over TLS), and against a scripted server for the answers a well-behaved one never gives.
package body Sparrow.Http.Client_Checks is

   use IO;
   use Client_Wire;

   CRLF : constant Str := CR & LF;

   function Occurrences (Text, Part : Str) return Natural is
      Total : Natural  := 0;
      From  : Positive := Text'First;
      begin
         loop
            declare
               AT_INDEX : constant Natural := (if From > Text'Last then 0 else Index (Text, Part, From));
            begin
               exit when AT_INDEX = 0;
               Total := Total + 1;
               From  := AT_INDEX + Part'Length;
            end;
         end loop;
         return Total;
      end;

   PORT           : constant := 18_477;
   Routes         : Router (8);
   Server_Context : aliased Tls_Context;

   ---------------------------------------------------------------------------------------------------------------
   -- URLs and heads

   function Target_Of (Url : Str) return Str is
      PARTS : constant Url_Parts := Split_Url (Url);
      begin
         return (if PARTS.Valid then Sparrow.Slice (Url, PARTS.Target) else "!");
      end;

   procedure Url_Tests is
      Parts : Url_Parts;
      begin
         Parts := Split_Url ("HTTPS://Example.com");
         Checks.Check (Parts.Valid and then Parts.Secure and then Parts.Port = 443
            and then Sparrow.Slice ("HTTPS://Example.com", Parts.Host) = "Example.com"
            and then Sparrow.Length (Parts.Target) = 0, "a URL: the scheme in any case, no path");
         Parts := Split_Url ("http://[::1]:8080/a?b#c");
         Checks.Check (Parts.Valid and then Parts.Bracketed and then Parts.Port = 8080
            and then Sparrow.Slice ("http://[::1]:8080/a?b#c", Parts.Host) = "::1",
            "a URL: an IPv6 address and a port");
         Checks.Equal (Target_Of ("http://[::1]:8080/a?b#c"), "/a?b", "a URL: the fragment is dropped");
         Checks.Equal (Target_Of ("http://h?q=1"), "?q=1", "a URL: a query without a path");
         Checks.Equal (Target_Of ("http://h:/x"), "/x", "a URL: an empty port is the scheme's");
         Checks.Equal (Target_Of ("ftp://h/"), "!", "a URL: another scheme");
         Checks.Equal (Target_Of ("http://user:pass@h/"), "!", "a URL: credentials");
         Checks.Equal (Target_Of ("http:///x"), "!", "a URL: no host");
         Checks.Equal (Target_Of ("http://h:0/"), "!", "a URL: port 0");
         Checks.Equal (Target_Of ("http://h:65536/"), "!", "a URL: a port past 65535");
         Checks.Equal (Target_Of ("http://h/a b"), "!", "a URL: a space in the path");
         Checks.Equal (Target_Of (Str'("http://h/a") & CR & LF & "X: y"), "!", "a URL: a line break in the path");
         Checks.Equal (Target_Of ("http://h%0d/"), "!", "a URL: a host that is not a name");
         Checks.Equal (Target_Of ("http://[::1/"), "!", "a URL: an address not closed");
      end;

   function Head_Of (Answer : Str; Asked_Head : Boolean := False) return Response_Head
      is (Parse_Head (Answer, Asked_Head, Max_Head_Length => 4096));

   procedure Head_Tests is
      PLAIN : constant Str := Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 5" & CRLF & "X-A:  b " & CRLF & CRLF
                        & "hello";
      Head  : Response_Head := Head_Of (PLAIN);
      begin
         Checks.Check (Head.Outcome = Complete and then Head.Status = 200 and then Head.Minor_Version = 1
            and then Head.Framing = Sized and then Head.Body_Length = 5 and then Head.Head_Length = PLAIN'Length - 5
            and then Sparrow.Slice (PLAIN, Header_Value (PLAIN, Head, "x-a")) = "b",
            "a head: status, length, a header trimmed and found in any case");
         Checks.Check (Head_Of (PLAIN (PLAIN'First..PLAIN'Last - 7)).Outcome = Incomplete, "a head without its blank line");
         Head := Head_Of (Str'("HTTP/1.0 204") & LF & LF);
         Checks.Check (Head.Outcome = Complete and then Head.Minor_Version = 0 and then Head.Framing = No_Body,
            "a head: HTTP/1.0, bare line feeds, no reason, no body for 204");
         Checks.Check (Head_Of (PLAIN, Asked_Head => True).Framing = No_Body, "a head: no body after HEAD");
         Checks.Check (Head_Of (Str'("HTTP/1.1 200 OK") & CRLF & CRLF).Framing = Until_Close, "a head: neither length nor chunked");
         Checks.Check (Head_Of (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 3" & CRLF & "Transfer-Encoding: gzip, Chunked"
                    & CRLF & CRLF).Framing = Chunks, "a head: chunked last wins over a length");
         Checks.Check (Head_Of (Str'("HTTP/1.1 200 OK") & CRLF & "Transfer-Encoding: chunked, gzip" & CRLF & CRLF).Framing
            = Until_Close, "a head: chunked not last");
         Checks.Check (Head_Of (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 3" & CRLF & "Content-Length: 3" & CRLF & CRLF)
            .Outcome = Complete, "a head: a length repeated alike");
         declare
            BAD_HEADS : constant array (1..11) of Str_Unbound :=
                    (To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 3" & CRLF & "Content-Length: 4"),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: -3"),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 99999999999999999999"),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "X-A: b" & CRLF & " folded"),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "X A: b"),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & ": b"),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "X-A: b" & NUL),
                    To_Str_Unbound ("HTTP/2.0 200 OK"),
                    To_Str_Unbound ("HTTP/1.1 20 OK"),
                    To_Str_Unbound ("HTTP/1.1 200OK"),
                    To_Str_Unbound ("SMTP ready"));
         begin
            for Bad of BAD_HEADS loop
               Checks.Check (Head_Of (To_Str (Bad) & CRLF & CRLF).Outcome = Invalid,
                  Str'("a head refused: ") & To_Str (Bad) (1..Natural'Min (Length (Bad), 60)));
            end loop;
         end;
         declare
            Many : Str_Unbound := To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF);
         begin
            for Index in 1..Client_Wire.MAX_HEADERS + 1 loop
               Append (Many, Str'("X: y") & CRLF);
            end loop;
            Checks.Check (Head_Of (To_Str (Many) & CRLF).Outcome = Invalid, "a head: more than Max_Headers");
         end;
         Checks.Check (Head_Of ((1..5000 => 'x')).Outcome = Invalid, "a head: longer than the limit");
      end;

   ---------------------------------------------------------------------------------------------------------------
   -- a scripted server: answers each connection with the next answer as written, and keeps what it was sent

   SCRIPT_PORT : constant     := 18_476;
   SILENT      : constant Str := "(silent)";   -- answer nothing, and hold the connection for 3 seconds

   type Answer_List is array (1..4) of Str_Unbound;

   task type Script_Server is
      entry Start (Answers : Answer_List; Count : Positive);
      entry Finished (Requests : out Str_Unbound);
   end;

   task body Script_Server is
      Listener : Descriptor;
      Failure  : Error;
      Script   : Answer_List;
      Total    : Positive;
      Seen     : Str_Unbound;
      begin
         -- Listening before Start returns, so the caller's client cannot connect first.
         accept Start (Answers : Answer_List; Count : Positive) do
            Script := Answers;
            Total  := Count;
            Open_Listener (LOOPBACK, SCRIPT_PORT, Listener, Failure, Share_Port => False);
         end;
         for Turn in 1..Total loop
            declare
               Socket   : Descriptor := NO_DESCRIPTOR;
               Received : Str_Unbound;
               Room     : Str (1..4096);
               Count    : Integer;
            begin
               for Attempt in 1..500 loop
                  Accept_Client (Listener, Socket, Failure);
                  exit when Socket /= NO_DESCRIPTOR;
                  Sleep (10);
               end loop;
               exit when Socket = NO_DESCRIPTOR;
               for Attempt in 1..500 loop
                  Receive (Socket, Room, Count, Failure);
                  if Count > 0 then
                     Append (Received, Room (1..Count));
                  else
                     Sleep (2);
                  end if;
                  exit when Sparrow.Index (To_Str (Received), CRLF & CRLF) > 0 or else Count = 0;
               end loop;
               Append (Seen, Received);
               if Script (Turn) = SILENT then
                  Sleep (3000);
               else
                  declare
                     ANSWER : constant Str := To_Str (Script (Turn));
                     Sent   : Natural      := 0;
                  begin
                     while Sent < ANSWER'Length loop
                        Send (Socket, ANSWER (ANSWER'First + Sent..ANSWER'Last), Count, Failure);
                        exit when Count < 0 and then Failure.Kind /= Would_Block;
                        Sent := Sent + Integer'Max (Count, 0);
                     end loop;
                  end;
               end if;
               Close (Socket);
            end;
         end loop;
         Close (Listener);
         accept Finished (Requests : out Str_Unbound) do
            Requests := Seen;
         end;
      end;

   -- The answers of Count connections, and what was sent; Problem is the client's Request_Error, if any.
   procedure Scripted
      (Answers  : Answer_List;
      Count : Positive;
      Url   : Str;
      Answer   : in out Client_Response;
      Problem  : out Str_Unbound;
      Requests : out Str_Unbound;
      Headers  : Str := "";
      Using    : Client_Settings := DEFAULT_CLIENT_SETTINGS) is
      Server : Script_Server;
   begin
      Server.Start (Answers, Count);
      Problem := NULL_STR_UNBOUND;
      begin
         Get (Url, Answer, Headers => Headers, Using => Using);
      exception
         when Failure : Request_Error =>
            Problem := To_Str_Unbound (To_Str (Ada.Exceptions.Exception_Message (Failure)));
      end;
      Server.Finished (Requests);
   end;

   procedure Script_Tests is
      BASE     : constant Str := Str'("http://127.0.0.1:") & "18476";
      Answer   : Client_Response;
      Problem  : Str_Unbound;
      Requests : Str_Unbound;

      function Only (Text : Str) return Answer_List is (1 => To_Str_Unbound (Text), others => <>);

      function Says (Fragment : Str) return Boolean
         is (Sparrow.Index (To_Str (Problem), Fragment) > 0);
         begin
            Scripted (Only (Str'("HTTP/1.1 100 Continue") & CRLF & CRLF & "HTTP/1.1 200 OK" & CRLF & "Content-Length: 2"
                       & CRLF & CRLF & "hi"), 1, BASE & "/a?b=1", Answer, Problem, Requests);
            Checks.Check (To_Str (Problem) = "" and then Status (Answer) = 200 and then Content (Answer) = "hi",
               "scripted: an interim answer is passed over");
            Checks.Check (Sparrow.Index (To_Str (Requests), Str'("GET /a?b=1 HTTP/1.1") & CRLF & "Host: 127.0.0.1:18476"
                                  & CRLF) = 1
                 and then Sparrow.Index (To_Str (Requests), Str'("Connection: close") & CRLF) > 0,
                 "scripted: the request line, Host with its port, Connection: close");

            Scripted (Only (Str'("HTTP/1.0 200 OK") & CRLF & CRLF & "all of it"), 1, BASE & "/", Answer, Problem, Requests);
            Checks.Check (To_Str (Problem) = "" and then Content (Answer) = "all of it" and then Version (Answer) = 10,
               "scripted: content up to the end of the connection, HTTP/1.0");

            Scripted (Only (Str'("HTTP/1.1 200 OK") & CRLF & "Transfer-Encoding: chunked" & CRLF & CRLF & "3" & CRLF & "abc"
                       & CRLF & "2;x=y" & CRLF & "de" & CRLF & "0" & CRLF & "T: 1" & CRLF & CRLF),
                   1, BASE & "/", Answer, Problem, Requests);
            Checks.Check (To_Str (Problem) = "" and then Content (Answer) = "abcde", "scripted: chunked content");

            Scripted (Only (Str'("HTTP/1.1 200 OK") & LF & "X-A: b" & LF & "Content-Length: 1" & LF & LF
                       & "z"), 1, BASE & "/", Answer, Problem, Requests);
            Checks.Check (To_Str (Problem) = "" and then Header (Answer, "X-A") = "b" and then Content (Answer) = "z",
               "scripted: lines ended by bare line feeds");

            Scripted (Only (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 10" & CRLF & CRLF & "abc"), 1, BASE & "/",
                   Answer, Problem, Requests);
            Checks.Check (Says ("cut short"), "scripted: content shorter than its length raises");

            Scripted (Only (Str'("HTTP/1.1 200 OK") & CRLF & "Transfer-Encoding: chunked" & CRLF & CRLF & "3" & CRLF & "ab"),
                   1, BASE & "/", Answer, Problem, Requests);
            Checks.Check (Says ("cut short"), "scripted: chunked content cut short raises");

            Scripted (Only (Str'("HTTP/1.1 200 OK") & CRLF & "Transfer-Encoding: chunked" & CRLF & CRLF & "zz" & CRLF), 1,
                   BASE & "/", Answer, Problem, Requests);
            Checks.Check (Says ("malformed"), "scripted: malformed chunks raise");

            Scripted (Only (Str'("220 smtp.example ESMTP") & CRLF & CRLF), 1, BASE & "/", Answer, Problem, Requests);
            Checks.Check (Says ("not HTTP"), "scripted: an answer that is not HTTP raises");

            Scripted (Only (""), 1, BASE & "/", Answer, Problem, Requests);
            Checks.Check (Says ("without answering"), "scripted: a connection closed without an answer raises");

            Scripted (Only (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 5000" & CRLF & CRLF), 1, BASE & "/", Answer,
                   Problem, Requests, Using => (Max_Response => 1000, others => <>));
            Checks.Check (Says ("larger than"), "scripted: a length past Max_Response raises before reading");

            Scripted (Only (SILENT), 1, BASE & "/", Answer, Problem, Requests, Using => (Timeout => 300, others => <>));
            Checks.Check (Says ("time ran out"), Str'("scripted: a server that never answers runs out of time (said: ")
               & To_Str (Problem) & ")");

            Scripted ((To_Str_Unbound (Str'("HTTP/1.1 302 Found") & CRLF & "Location: http://localhost:18476/next"
                                  & CRLF & "Content-Length: 0" & CRLF & CRLF),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 4" & CRLF & CRLF & "done"),
                    others => <>),
                   2, BASE & "/first", Answer, Problem, Requests, Headers => "Authorization: Bearer secret",
                   Using => (Follow_Redirects => True, others => <>));
            Checks.Check (To_Str (Problem) = "" and then Content (Answer) = "done"
               and then Occurrences (To_Str (Requests), "Authorization: Bearer secret") = 1
               and then Sparrow.Index (To_Str (Requests), Str'("GET /next HTTP/1.1") & CRLF
                                      & "Host: localhost:18476") > 0,
               "scripted: a redirect to another host is followed without the caller's headers");

            Scripted ((To_Str_Unbound (Str'("HTTP/1.1 307 Temporary") & CRLF & "Location: again" & CRLF & CRLF),
                    To_Str_Unbound (Str'("HTTP/1.1 200 OK") & CRLF & "Content-Length: 2" & CRLF & CRLF & "ok"),
                    others => <>),
                   2, BASE & "/dir/first", Answer, Problem, Requests, Headers => "X-Kept: 1",
                   Using => (Follow_Redirects => True, others => <>));
            Checks.Check (To_Str (Problem) = "" and then Content (Answer) = "ok"
               and then Occurrences (To_Str (Requests), "X-Kept: 1") = 2
               and then Sparrow.Index (To_Str (Requests), "GET /dir/again HTTP/1.1") > 0,
               "scripted: a relative redirect on the same origin keeps the caller's headers");
         end;

   procedure Refusal_Tests is
      Answer : Client_Response;

      procedure Refused (Url : Str; Headers : Str; Name : Str; Method : Str := "GET") is
         begin
            Send (Method, Url, Answer, Headers => Headers);
            Checks.Check (False, Name);
         exception
            when Request_Error => Checks.Check (True, Name);
         end;
         begin
            Refused ("http://127.0.0.1:18478/", "", "a refused connection raises Request_Error");
            Refused ("ftp://127.0.0.1/", "", "another scheme raises Request_Error");
            Refused ("http://127.0.0.1/a b", "", "a space in the URL raises Request_Error");
            Refused ("http://127.0.0.1/", Str'("X: a") & CR & "Injected: b", "a CR inside a header line is refused");
            Refused ("http://127.0.0.1/", "No colon", "a header line without a name is refused");
            Refused ("http://127.0.0.1/", "Host: elsewhere", "a Host header from the caller is refused");
            Refused ("http://127.0.0.1/", "", "a method that is not a token is refused", Method => "GET /x");
            Refused ("http://no-such-host.invalid/", "", "a name that does not resolve raises Request_Error");
         end;

   ---------------------------------------------------------------------------------------------------------------
   -- against Sparrow's own server

   task type Server_Task is
      entry Start (Secure : Boolean);
      entry Finished;
   end;

   task body Server_Task is
      Use_Tls : Boolean;
      begin
         accept Start (Secure : Boolean) do
            Use_Tls := Secure;
         end;
         Sparrow.Http.Run (Settings => (Port => PORT, Reactors => 1, Workers => 2, Catch_Signals => False, Access_Log => False,
                           others => <>),
                  Routes   => Routes,
                  Security => (if Use_Tls then Server_Context'Access else null));
         accept Finished;
      end;

   procedure Await_Server is
      Socket  : Descriptor;
      Failure : Error;
      begin
         for Attempt in 1..200 loop
            Connect (LOOPBACK, PORT, Socket, Failure);
            if Succeeded (Failure) then
               Close (Socket);
               return;
            end if;
            Sleep (10);
         end loop;
      end;

   procedure Exchanges (Base : Str; Using : Client_Settings; Mode : Str) is
      Answer : Client_Response;
      begin
         Get (Base & "/hello", Answer, Using => Using);
         Checks.Check (Status (Answer) = 200 and then Content (Answer) = "hello"
            and then Sparrow.Index (Header (Answer, "content-type"), "text/plain") = 1
            and then Version (Answer) = 11,
            Mode & "GET, its status, content and a header in any case");

         declare
            PAYLOAD : constant Str := Str'(1..100_000 => 'z') & "end";
         begin
            Post (Base & "/echo", PAYLOAD, Answer, Media_Type => "application/octet-stream", Using => Using);
            Checks.Check (Status (Answer) = 200 and then Content (Answer) = PAYLOAD, Mode & "POST 100 KB, echoed");
         end;

         Send ("PUT", Base & "/echo", Answer, Content => "x", Using => Using);
         Checks.Check (Status (Answer) = 405, Mode & "another method, answered 405 (not an error)");

         Send ("HEAD", Base & "/hello", Answer, Using => Using);
         Checks.Check (Status (Answer) = 200 and then Content (Answer) = ""
            and then Header (Answer, "Content-Length") = "5", Mode & "HEAD: the length, no content");

         Get (Base & "/who/ada", Answer, Headers => Str'("X-Extra: 1") & LF & "Accept: text/plain",
                 Using => Using);
         Checks.Check (Content (Answer) = "worker ada", Mode & "extra headers");

         Get (Base & "/nowhere", Answer, Using => Using);
         Checks.Check (Status (Answer) = 404, Mode & "404 is an answer");

         Get (Base & "/moved", Answer, Using => Using);
         Checks.Check (Status (Answer) = 303 and then Header (Answer, "Location") = "/hello",
            Mode & "redirects are not followed by default");
         declare
            Following : Client_Settings := Using;
         begin
            Following.Follow_Redirects := True;
            Get (Base & "/moved", Answer, Using => Following);
            Checks.Check (Status (Answer) = 200 and then Content (Answer) = "hello", Mode & "following one");
         end;

         declare
            Small : Client_Settings := Using;
         begin
            Small.Max_Response := 1000;
            Post (Base & "/echo", (1..5000 => 'q'), Answer, Using => Small);
            Checks.Check (False, Mode & "an answer past Max_Response raises");
         exception
            when Problem : Request_Error =>
               Checks.Check (Sparrow.Index (To_Str (Ada.Exceptions.Exception_Message (Problem)), "larger than") > 0,
                  Mode & "an answer past Max_Response raises");
         end;
      end;

   procedure Run is
      begin
         Checks.Check (Url_Encode (Str'("a b&c=d/" & Checks.E_ACUTE & "~")) = "a%20b%26c%3Dd%2F%C3%A9~", "URL encoding");
         Checks.Check (Form_Pair ("grant type", "x+y") = "grant%20type=x%2By", "a form pair");
         Url_Tests;
         Head_Tests;
         Refusal_Tests;
         Script_Tests;

         Add (Routes, Get, "/hello", Hello'Access, On_Reactor);
         Add (Routes, Post, "/echo", Echo'Access);
         Add (Routes, Get, "/who/:name", Who'Access);
         Add (Routes, Get, "/moved", Moved'Access);

         declare
            Plain : Server_Task;
         begin
            Plain.Start (Secure => False);
            Await_Server;
            Exchanges ("http://localhost:18477", DEFAULT_CLIENT_SETTINGS, "http: ");
            Sparrow.Http.Stop;
            Plain.Finished;
         end;

         Open_Tls (Server_Context, "data/cert.pem", "data/key.pem");
         declare
            Secure : Server_Task;
            Answer : Client_Response;
         begin
            Secure.Start (Secure => True);
            Await_Server;
            begin
               Get ("https://localhost:18477/hello", Answer);
               Checks.Check (False, "https: a certificate the system does not trust is refused");
            exception
               when Request_Error => Checks.Check (True, "https: a certificate the system does not trust is refused");
            end;
            begin
               Get ("https://127.0.0.1:18477/hello", Answer,
                       Using => (Trust_File => new Str'("data/cert.pem"), others => <>));
               Checks.Check (False, "https: an address the certificate does not name is refused");
            exception
               when Request_Error => Checks.Check (True, "https: an address the certificate does not name is refused");
            end;
            Exchanges ("https://localhost:18477",
                    (Trust_File => new Str'("data/cert.pem"), others => <>), "https: ");
            Sparrow.Http.Stop;
            Secure.Finished;
         end;
         Close_Tls (Server_Context);
         Free (Routes);
      end;

end;
