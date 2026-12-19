with Checks;
with Sparrow.Json;
with Interfaces; use type Interfaces.Unsigned_8;
with Log_Capture;
with Sparrow.Telemetry;
with Http_Handlers; use Http_Handlers;
with Zlib;

-- The server's parts (parser, router, static files, compression, ranges, frames, multipart, responses, limits,
-- sessions, tracing) and the server itself, over sockets in this process.
package body Sparrow.Http.Server_Checks is

   use IO;

   subtype Session_State is Session;

   use type Tls.Outcome;

   function Contains (Text, Part : Str) return Boolean is (Sparrow.Index (Text, Part) > 0);

   -- OK for a complete head, 100 for an incomplete one, else the status it is refused with.
   function Status_Of (Request : Str; Within_Limits : Request_Limits := DEFAULT_LIMITS) return Status_Code is
      HEAD : constant Request_Head := Parse_Head (Request, Within_Limits);
      begin
         return (case HEAD.Outcome is when Complete => OK, when Incomplete => 100, when Invalid => HEAD.Status);
      end;

   ---------------------------------------------------------------------------------------------------------------

   -- A chunked body decoded as it would arrive, Step bytes at a time: its bytes, or "!" and the status.
   function Decoded (Framed : Str; Step : Positive := 1_000_000; Limit : Body_Size := 1000) return Str is
      package Chunking renames Chunked;
      Chunks   : Chunking.Decoder := Chunking.New_Decoder (Limit, Max_Framing => 200);
      Result   : Buffer;
      First    : Positive := Framed'First;
      Position : Positive;
      Last     : Natural;
      Consumed : Natural;
      Part     : Span;
      begin
         while First <= Framed'Last and then Chunks.State not in Chunking.Done | Chunking.Failed loop
            Last     := Natural'Min (Framed'Last, First + Step - 1);
            Position := First;
            while Position <= Last and then Chunks.State not in Chunking.Done | Chunking.Failed loop
               Chunking.Decode (Chunks, Framed (Position..Last), Consumed, Part);
               Append (Result, Slice (Framed, Part));
               Position := Position + Consumed;
            end loop;
            First := (if Chunks.State in Chunking.Done | Chunking.Failed then Position else Last + 1);
         end loop;
         return Text : constant Str :=
            (case Chunks.State is
              when Chunking.Done   => Content (Result) & (if First <= Framed'Last then "+" & Framed (First..Framed'Last)
                                else ""),
              when Chunking.Failed => "!" & (if Chunks.Too_Large then " 413" else " 400"),
              when others => "?" & Content (Result))
         do
            Free (Result);
         end return;
      end;

   procedure Chunk_Tests is
      FRAMED : constant Str :=
         "5" & CRLF & "hello" & CRLF & "6;name=value" & CRLF & " world" & CRLF & "0" & CRLF
         & "Trailer: x" & CRLF & CRLF;
      begin
         Checks.Equal (Decoded (FRAMED), "hello world", "chunked: sizes, an extension, a trailer");
         Checks.Equal (Decoded (FRAMED, Step => 1), "hello world", "chunked: the same a byte at a time");
         Checks.Equal (Decoded (FRAMED, Step => 7), "hello world", "chunked: seven bytes at a time");
         Checks.Equal (Decoded ("A" & CRLF & "0123456789" & CRLF & "0" & CRLF & CRLF), "0123456789", "chunked: hex sizes");
         Checks.Equal (Decoded ("0" & CRLF & CRLF & "GET"), "+GET", "chunked: what follows the body is left");
         Checks.Equal (Decoded ("5" & CRLF & "hel"), "?hel", "chunked: not finished");
         Checks.Equal (Decoded ("x" & CRLF), "! 400", "chunked: a size that is not hex");
         Checks.Equal (Decoded ("5" & CRLF & "helloX"), "! 400", "chunked: data longer than its size");
         Checks.Equal (Decoded ("5" & LF & "hello"), "! 400", "chunked: a bare LF");
         Checks.Equal (Decoded ("3E9" & CRLF), "! 413", "chunked: a chunk past the limit");
         Checks.Equal (Decoded ("FFFFFFFFFFFFFFFFFFFF" & CRLF), "! 413", "chunked: a size that overflows");
         Checks.Equal (Decoded ("1F4" & CRLF & (1..500 => 'a') & CRLF & "1F4" & CRLF & (1..500 => 'b') & CRLF & "1"
                    & CRLF), "! 413", "chunked: chunks that add up past the limit");
         Checks.Equal (Decoded ("1;" & (1..300 => 'e') & CRLF), "! 413", "chunked: endless framing");
      end;

   procedure Parser_Tests is
      SIMPLE : constant Str :=
         "GET /a/b?x=1&y=two HTTP/1.1" & CRLF & "Host: h" & CRLF & "X-Thing:  spaced value  " & CRLF & CRLF;
      HEAD : constant Request_Head := Parse_Head (SIMPLE);
      Many : Buffer;
      begin
         Checks.Check (HEAD.Outcome = Complete, "parse a simple GET");
         if HEAD.Outcome = Complete then
            Checks.Check (HEAD.Verb = Get and then Slice (SIMPLE, HEAD.Path) = "/a/b", "method and path");
            Checks.Check (Slice (SIMPLE, HEAD.Query) = "x=1&y=two", "query");
            Checks.Check (Slice (SIMPLE, Header_Value (SIMPLE, HEAD, "x-thing")) = "spaced value", "trimmed header");
            Checks.Check (HEAD.Keep_Alive and then HEAD.Head_Length = SIMPLE'Length and then HEAD.Header_Total = 2,
               "keep-alive by default, head length");
         end if;

         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & "Host: h" & CRLF) = 100, "incomplete head");
         Checks.Check (Status_Of ("GET / HTTP/1.0" & CRLF & CRLF) = OK, "HTTP/1.0 needs no Host");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & CRLF) = Bad_Request, "HTTP/1.1 without Host");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & "Host: a" & CRLF & "Host: b" & CRLF & CRLF) = Bad_Request,
            "two Host headers");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & LF & "Host: h" & CRLF & CRLF) = Bad_Request, "a bare LF");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & "Host : h" & CRLF & CRLF) = Bad_Request, "a blank before ':'");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & "Host: h" & CRLF & " folded" & CRLF & CRLF) = Bad_Request,
            "an obs-fold line");
         Checks.Check (Status_Of ("GET / HTTP/2.0" & CRLF & "Host: h" & CRLF & CRLF) = Bad_Request, "an unknown version");
         Checks.Check (Status_Of ("GET http://x/ HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF) = Bad_Request,
            "an absolute-form target");
         Checks.Check (Status_Of ("GET /a b HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF) = Bad_Request, "a blank in the target");
         declare
            CHUNKED : constant Str :=
               "POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Transfer-Encoding: chunked" & CRLF & CRLF;
            HEAD    : constant Request_Head := Parse_Head (CHUNKED);
         begin
            Checks.Check (HEAD.Outcome = Complete and then HEAD.Chunked and then HEAD.Body_Length = 0, "a chunked body");
         end;
         Checks.Check (Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Transfer-Encoding: gzip, chunked" & CRLF
                     & CRLF) = Not_Implemented, "other transfer codings are not implemented");
         Checks.Check (Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Transfer-Encoding: chunked" & CRLF
                     & "Content-Length: 5" & CRLF & CRLF) = Bad_Request
              and then Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 5" & CRLF
                           & "Transfer-Encoding: chunked" & CRLF & CRLF) = Bad_Request,
              "chunked with a length, either order: refused (request smuggling)");
         Checks.Check (Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 2000000" & CRLF & CRLF,
                     (Max_Head_Length => 1000, Max_Body_Length => 1000, Max_Streamed_Length => 0))
              = Payload_Too_Large
              and then Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 2000000" & CRLF
                           & CRLF, (Max_Head_Length => 1000, Max_Body_Length => 1000,
                                 Max_Streamed_Length => 2_000_000)) = OK,
              "a length past both limits is refused; one a streamed route may take is not");
         Checks.Check (Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 1" & CRLF
                     & "Content-Length: 2" & CRLF & CRLF) = Bad_Request, "two different lengths");
         Checks.Check (Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: -1" & CRLF & CRLF)
            = Bad_Request, "a negative length");
         Checks.Check (Status_Of ("POST / HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 99999999999999999999"
                     & CRLF & CRLF) = Payload_Too_Large, "a huge length");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & "Host: h" & CRLF & "X: a" & NUL & "b" & CRLF & CRLF)
            = Bad_Request, "a control character in a value");
         Checks.Check (Status_Of ("GET /" & (1..20_000 => 'a')) = Header_Fields_Too_Large, "an endless head");
         Checks.Check (Status_Of ("GET / HTTP/1.1" & CRLF & "Host: h" & CRLF & (1..100 => 'b') & ": c" & CRLF & CRLF,
                     (Max_Head_Length => 64, Max_Body_Length => 0, Max_Streamed_Length => 0))
              = Header_Fields_Too_Large,
              "a head over the limit");

         Append (Many, "GET / HTTP/1.1" & CRLF & "Host: h" & CRLF);
         for Index in 1..Max_Headers loop
            Append (Many, "X: y" & CRLF);
         end loop;
         Append (Many, CRLF);
         Checks.Check (Status_Of (Content (Many)) = Header_Fields_Too_Large, "too many headers");
         Free (Many);

         Chunk_Tests;
      end;

   ---------------------------------------------------------------------------------------------------------------

   -- WebSocket frames, from RFC 6455 5.7.
   procedure Frame_Tests is
      use Sparrow.Http.Frames;

      HELLO : constant Str :=   -- a masked text frame, "Hello"
         ((Char'Val (16#81#), Char'Val (16#85#), Char'Val (16#37#), Char'Val (16#FA#),
              Char'Val (16#21#), Char'Val (16#3D#), Char'Val (16#7F#), Char'Val (16#9F#),
              Char'Val (16#4D#), Char'Val (16#51#), Char'Val (16#58#)));
      HEAD  : constant Frame_Head := Read_Head (HELLO, Largest => 1000);
      begin
         Checks.Check (HEAD.Outcome = Whole_Head and then HEAD.Final and then HEAD.Kind = Text
            and then HEAD.Payload_Length = 5 and then Total_Length (HEAD) = HELLO'Length, "frame head");
         Checks.Equal (Unmasked (HELLO, HEAD), "Hello", "frame payload unmasked");
         Checks.Check (Read_Head (HELLO (1..1), 1000).Outcome = Short, "one byte is short of a head");
         Checks.Check (Read_Head (HELLO, Largest => 4) = (Outcome => Refused, Close_Code => 1009), "too big: 1009");
         Checks.Check (Read_Head ((Char'Val (16#81#), Char'Val (16#05#)), 1000)
            = (Outcome => Refused, Close_Code => 1002), "an unmasked client frame: 1002");
         Checks.Check (Read_Head ((Char'Val (16#09#), Char'Val (16#80#)), 1000)
            = (Outcome => Refused, Close_Code => 1002), "a fragmented ping: 1002");
         Checks.Check (Read_Head ((Char'Val (16#82#), Char'Val (16#FE#), Char'Val (1), Char'Val (0)), 1000)
            = (Outcome => Whole_Head, Final => True, Kind => Binary, Payload_First => 9, Payload_Length => 256),
            "a 16-bit length");
         Checks.Check (Read_Head (Str'(Char'Val (16#82#) & (1..13 => Char'Val (16#FF#))), 1000)
            = (Outcome => Refused, Close_Code => 1009), "the largest 64-bit length: 1009, no overflow");
      end;

   procedure Compression_And_Range_Tests is
      use Sparrow.Http.Compression;
      use Sparrow.Http.Ranges;

      function Parse_Of (Header : Str; Size : Byte_Count := 1000) return Byte_Range renames Parse;
      Answer : Http_Response;
      begin
         Checks.Check (Accepts_Gzip ("gzip") and then Accepts_Gzip ("GZIP") and then Accepts_Gzip ("deflate, gzip;q=0.5")
            and then Accepts_Gzip ("br;q=1.0, gzip ; q=0.1") and then Accepts_Gzip ("x-gzip")
            and then Accepts_Gzip ("*") and then Accepts_Gzip ("*;q=0.2, br"), "Accept-Encoding: gzip taken");
         Checks.Check (not Accepts_Gzip ("") and then not Accepts_Gzip ("identity") and then not Accepts_Gzip ("gzip;q=0")
            and then not Accepts_Gzip ("gzip; Q=0.000") and then not Accepts_Gzip ("br, *;q=0")
            and then not Accepts_Gzip ("gzip;q=0, *") and then not Accepts_Gzip ("gzipx, br")
            and then not Accepts_Gzip (",,;"), "Accept-Encoding: gzip refused");
         Checks.Check (Compressible ("text/html; charset=utf-8") and then Compressible ("application/json")
            and then Compressible ("application/problem+json") and then Compressible ("image/svg+xml")
            and then Compressible ("Text/CSS"), "compressible types");
         Checks.Check (not Compressible ("image/png") and then not Compressible ("text/event-stream")
            and then not Compressible ("") and then not Compressible ("application/octet-stream")
            and then not Compressible ("video/mp4"), "types left alone");

         Checks.Check (Parse_Of ("bytes=0-499") = (Ranges.Part, 0, 499) and then Parse_Of ("bytes=500-") = (Ranges.Part, 500, 999)
            and then Parse_Of ("BYTES=1-2") = (Ranges.Part, 1, 2) and then Parse_Of (" bytes=7-7 ") = (Ranges.Part, 7, 7),
            "ranges");
         Checks.Check (Parse_Of ("bytes=-100") = (Ranges.Part, 900, 999) and then Parse_Of ("bytes=-5000") = (Ranges.Part, 0, 999)
            and then Parse_Of ("bytes=900-5000") = (Ranges.Part, 900, 999), "suffix ranges, and ends past the size");
         Checks.Check (Parse_Of ("bytes=1000-").Kind = Unsatisfiable and then Parse_Of ("bytes=-0").Kind = Unsatisfiable
            and then Parse_Of ("bytes=0-0", 0).Kind = Unsatisfiable
            and then Parse_Of ("bytes=99999999999999999999999-").Kind = Unsatisfiable, "unsatisfiable ranges");
         Checks.Check (Parse_Of ("bytes=5-1").Kind = Whole and then Parse_Of ("bytes=0-1,5-6").Kind = Whole
            and then Parse_Of ("items=0-1").Kind = Whole and then Parse_Of ("bytes=a-b").Kind = Whole
            and then Parse_Of ("bytes=").Kind = Whole and then Parse_Of ("bytes=-").Kind = Whole
            and then Parse_Of ("").Kind = Whole and then Parse_Of ("bytes=1-x").Kind = Whole,
            "ranges read as the whole: reversed, several, other units, malformed");

         Set_Header (Answer, "X-One", "a");
         Set_Header (Answer, "Content-Type", "  text/plain ");
         Set_Header (Answer, "X-One", "b");
         Checks.Equal (Header (Answer, "content-type"), "text/plain", "a response header, any case, trimmed");
         Checks.Equal (Header (Answer, "X-One"), "a", "the first of two");
         Remove_Header (Answer, "x-ONE");
         Checks.Check (Header (Answer, "X-One") = "" and then Header (Answer, "Content-Type") = "text/plain",
            "removing a header removes every line of it, and only those");
         Free (Answer);
      end;

   procedure Static_Tests is
      begin
         Checks.Check (Is_Safe_Path ("index.html") and then Is_Safe_Path ("css/site.css") and then Is_Safe_Path ("a/b/c.v2.js"),
            "safe paths");
         Checks.Check (not Is_Safe_Path ("../etc/passwd") and then not Is_Safe_Path ("a/../../b")
            and then not Is_Safe_Path ("a/.."), "no way up");
         Checks.Check (not Is_Safe_Path ("/etc/passwd") and then not Is_Safe_Path ("c:/x") and then not Is_Safe_Path ("a\b"),
            "no absolute paths, drives or backslashes");
         Checks.Check (not Is_Safe_Path (".env") and then not Is_Safe_Path ("a/.git/config"), "no hidden files");
         Checks.Check (not Is_Safe_Path ("a//b") and then not Is_Safe_Path ("a/") and then not Is_Safe_Path (""),
            "no empty segments");
         Checks.Check (not Is_Safe_Path ("a" & NUL & "b") and then not Is_Safe_Path ("a" & LF), "no control bytes");
         Checks.Equal (Media_Type_Of ("site.CSS"), "text/css; charset=utf-8", "media type, any case");
         Checks.Equal (Media_Type_Of ("app.min.js"), "text/javascript; charset=utf-8", "media type, last extension");
         Checks.Equal (Media_Type_Of ("v1.2/README"), "application/octet-stream", "media type, no extension");
         Checks.Equal (Media_Type_Of ("logo.svg"), "image/svg+xml", "media type, svg");
      end;

   procedure Request_And_Router_Tests is
      Routes  : Router (8);   -- hides the server's
      Request : Http_Request;
      Bytes   : Buffer;
      Valid   : Boolean;
      Found   : Route_Match;

      use type Route_Handler_Access;

      procedure Load (Raw : Str) is
         begin
            Append (Bytes, Raw);
            Load (Request, Bytes, Valid);
         end;

      -- What the matched route's handler answers to the current request: which handler it is.
      function Answer_Of (Match : Route_Match) return Str is
         Response : Http_Response;
         begin
            if Match.Action = null then
               return "(none)";
            end if;
            Match.Action.Handle (Request, Response);
            return Result : constant Str := Content (Response.Content) do
               Free (Response);
            end return;
         end;
         begin
            Add (Routes, Get, "/articles", Hello'Access, On_Reactor);
            Add (Routes, Get, "/articles/:slug/comments/:id", Hello'Access);
            Add (Routes, Post, "/articles/:slug", Echo'Access);
            Add (Routes, Get, "/static/*file", Hello'Access);

            begin
               Add (Routes, Get, "/a/:x/:x", Hello'Access);
               Checks.Check (False, "a repeated capture name is refused");
            exception
               when Invalid_Pattern => Checks.Check (True, "a repeated capture name is refused");
            end;
            begin
               Add (Routes, Get, "/a/*rest/b", Hello'Access);
               Checks.Check (False, "a '*' segment before the end is refused");
            exception
               when Invalid_Pattern => Checks.Check (True, "a '*' segment before the end is refused");
            end;
            begin
               Add (Routes, Get, "relative", Hello'Access);
               Checks.Check (False, "a pattern without '/' is refused");
            exception
               when Invalid_Pattern => Checks.Check (True, "a pattern without '/' is refused");
            end;

            Load ("GET /articles/hello%20world/comments/42?sort=new&q=a+b%21&flag HTTP/1.1" & CRLF & "Host: h" & CRLF
               & "Cookie: session=abc; theme=""dark""" & CRLF & CRLF);
            Checks.Check (Valid, "load a request");
            Find (Routes, Request, Found);
            Checks.Check (Found.Action /= null and then Found.Run = On_Worker, "route with captures");
            Checks.Equal (Parameter (Request, "slug"), "hello world", "capture, decoded");
            Checks.Equal (Parameter (Request, "id"), "42", "second capture");
            Checks.Equal (Query_Value (Request, "q"), "a b!", "query value, decoded");
            Checks.Check (Has_Query_Value (Request, "flag") and then not Has_Query_Value (Request, "nope"),
               "a query name without a value");
            Checks.Equal (Cookie (Request, "session"), "abc", "cookie");
            Checks.Equal (Cookie (Request, "theme"), "dark", "quoted cookie");
            Checks.Equal (Header (Request, "HOST"), "h", "header, any case");
            Checks.Check (Content (Request) = "", "no body");

            Load ("POST /articles/x HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 13" & CRLF & CRLF
               & "name=A+B&c=%3D");
            Checks.Check (not Valid, "a body shorter than its length is refused");
            Free (Bytes);
            Load ("POST /articles/x HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 14" & CRLF & CRLF
               & "name=A+B&c=%3D");
            Checks.Check (Valid, "load a request with a body");
            Checks.Equal (Form_Value (Request, "name"), "A B", "form value");
            Checks.Equal (Form_Value (Request, "c"), "=", "form value, decoded");
            Find (Routes, Request, Found);
            Checks.Check (Answer_Of (Found) = "name=A+B&c=%3D", "POST route");

            Load ("GET /static/css/site.css HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
            Find (Routes, Request, Found);
            Checks.Equal (Parameter (Request, "file"), "css/site.css", "a '*' capture takes the rest");

            Load ("POST /articles/7 HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Type: Application/JSON; charset=utf-8"
               & CRLF & "Content-Length: 23" & CRLF & CRLF & "title=caf%C3%A9&bad=%FF");
            Find (Routes, Request, Found);
            Checks.Check (Has_Content_Type (Request, "application/json"), "content type, ignoring case and parameters");
            Checks.Check (not Has_Content_Type (Request, "application/js"), "content type, whole");
            Checks.Check (Str (Form_Text (Request, "title")) = "caf" & Checks.E_ACUTE,
               "form text, checked UTF-8");
            Checks.Check (Str (Form_Text (Request, "bad", Default => "?")) = "?", "form text, not UTF-8: the default");
            Checks.Check (Integer_Parameter (Request, "slug") = 7, "integer capture");
            Checks.Check (Integer_Parameter (Request, "none", Default => -1) = -1, "integer capture, absent: the default");

            -- a JSON body, parsed into a document sized to it
            Load ("POST /articles/7 HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Type: application/json" & CRLF
               & "Content-Length: 38" & CRLF & CRLF & "{""a"": [1, 2, {""c"": true}], ""b"": ""x,y""}");
            declare
               Fields : Sparrow.Json.Document (Json_Nodes (Request), Json_Text (Request));
            begin
               Parse_Json (Request, Fields);
               Checks.Check (Sparrow.Json.Is_Valid (Fields) and then Sparrow.Json.Length (Fields, "a") = 3
                  and then Sparrow.Json.Boolean_Value (Fields, "a.2.c")
                  and then Str (Sparrow.Json.Text (Fields, "b")) = "x,y", "a JSON body");
            end;
            Load ("POST /articles/7 HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 5" & CRLF & CRLF & "[1, }");
            declare
               Fields : Sparrow.Json.Document (Json_Nodes (Request), Json_Text (Request));
            begin
               Parse_Json (Request, Fields);
               Checks.Check (not Sparrow.Json.Is_Valid (Fields), "a body that is not JSON");
            end;
            Load ("GET /articles/7 HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
            declare
               Fields : Sparrow.Json.Document (Json_Nodes (Request), Json_Text (Request));
            begin
               Parse_Json (Request, Fields);
               Checks.Check (not Sparrow.Json.Is_Valid (Fields), "no body is not JSON");
            end;
            Checks.Check (Integer_Query (Request, "page", Default => 1) = 1, "integer query, absent: the default");

            Load ("DELETE /articles HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
            Find (Routes, Request, Found);
            Checks.Check (Found.Action = null and then Found.Path_Matched, "the path under another method");

            Load ("HEAD /articles HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
            Find (Routes, Request, Found);
            Checks.Check (Answer_Of (Found) = "hello" and then Found.Run = On_Reactor, "HEAD takes the GET route");

            Load ("GET /articles/x/comments HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
            Find (Routes, Request, Found);
            Checks.Check (Found.Action = null and then not Found.Path_Matched, "no route");

            Load ("GET /articles//comments/1 HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
            Find (Routes, Request, Found);
            Checks.Check (Found.Action = null, "a capture never matches an empty segment");

            Free (Request);
            Free (Routes);
         end;

   ---------------------------------------------------------------------------------------------------------------

   -- The proved scanners, on what the client controls: malformed input is reported, never raised.
   procedure Scanner_Tests is
      package Patterns renames Sparrow.Http.Route_Patterns;
      package Scanning renames Sparrow.Http.Multipart_Scanning;
      package Envelope renames Sparrow.Http.Session_Envelope;
      use type Patterns.Problem;
      use type Scanning.Step_Kind;
      begin
         Checks.Check (Patterns.Check ("/a/:id/*rest") = Patterns.None, "a pattern with captures");
         Checks.Check (Patterns.Check ("a") = Patterns.No_Leading_Slash and then Patterns.Check ("") = Patterns.No_Leading_Slash,
            "a pattern without '/'");
         Checks.Check (Patterns.Check ("/a/:") = Patterns.Bad_Capture_Name
            and then Patterns.Check ("/:" & (1..33 => 'n')) = Patterns.Bad_Capture_Name, "capture names 1 .. 32");
         Checks.Check (Patterns.Check ("/*a/b") = Patterns.Star_Not_Last, "'*' last");
         Checks.Check (Patterns.Check ("/:a/:b/:c/:d/:e/:f/:g/:h/:i") = Patterns.Too_Many_Captures, "at most 8 captures");
         Checks.Check (Patterns.Check ("/:a/x/:a") = Patterns.Repeated_Name, "no repeated name");
         Checks.Check (Patterns.Matches ("/a/:id", "/a/7") and then not Patterns.Matches ("/a/:id", "/a/")
            and then not Patterns.Matches ("/a/:id", "/a/7/8") and then Patterns.Matches ("/s/*f", "/s/")
            and then Patterns.Matches ("/s/*f", "/s/x/y") and then not Patterns.Matches ("/a", "a")
            and then not Patterns.Matches ("/a", ""), "matching");
         declare
            PATTERN  : constant Str := "/a/:id/*rest";
            PATH     : constant Str := "/a/7/x/y";
            Captures : Patterns.Capture_List;
            Count    : Natural;
         begin
            Patterns.Find_Captures (PATTERN, PATH, Captures, Count);
            Checks.Check (Count = 2 and then Slice (PATTERN, Captures (1).Name) = "id"
               and then Slice (PATH, Captures (1).Value) = "7" and then Slice (PATTERN, Captures (2).Name) = "rest"
               and then Slice (PATH, Captures (2).Value) = "x/y", "captures");
         end;

         declare
            VALUE : constant Str                := "form-data; NAME =""a b""; filename=C:\dir\f.txt ;x=1";
            HEAD  : constant Str                := "Content-Disposition: " & VALUE & CRLF & "content-type:  text/plain ";
            FOUND : constant Scanning.Part_Head := Scanning.Read_Head (HEAD);
         begin
            Checks.Check (Slice (VALUE, Scanning.Parameter (VALUE, "name")) = "a b"
               and then Slice (VALUE, Scanning.Parameter (VALUE, "x")) = "1"
               and then Length (Scanning.Parameter (VALUE, "none")) = 0, "header parameters");
            Checks.Check (Slice (HEAD, FOUND.Name) = "a b" and then Slice (HEAD, FOUND.File_Name) = "f.txt"
               and then Slice (HEAD, FOUND.Kind) = "text/plain", "a part's head");
            Checks.Check (Length (Scanning.Parameter ("a; name=""open", "name")) = 0, "an unclosed quote");
         end;
         declare
            MARKER : constant Str           := "--b";
            DATA   : constant Str           := "--b" & CRLF & "X: 1" & CRLF & CRLF & "body" & CRLF & "--b--";
            NEXT   : constant Scanning.Step := Scanning.Next_Part (DATA, MARKER, 1);
         begin
            Checks.Check (NEXT.Kind = Scanning.Part_Found and then Slice (DATA, NEXT.Head) = "X: 1"
               and then Slice (DATA, NEXT.Content) = "body"
               and then Scanning.Next_Part (DATA, MARKER, NEXT.Next).Kind = Scanning.Closed, "a part, then the end");
            Checks.Check (Scanning.Next_Part ("--b" & CRLF & "X: 1", MARKER, 1).Kind = Scanning.Malformed
               and then Scanning.Next_Part ("--bx", MARKER, 1).Kind = Scanning.Malformed
               and then Scanning.Next_Part ("--b" & CRLF & CRLF & "no end", MARKER, 1).Kind = Scanning.Malformed,
               "parts that break off");
         end;

         declare
            type Text_Access is access constant Str;
            BAD_FIELDS : constant array (1..5) of Text_Access :=
               (new Str'("9:ab"), new Str'("x:a"), new Str'(":a"), new Str'("99999999999999999999:a"),
               new Str'("3"));
            TOKEN  : constant Str := (1..Envelope.Token_Length => 't');
            GOOD   : constant Str := "1700000000" & LF & TOKEN & "1:a2:bc";
            Issued : Long;
            Place  : Span;
            Next   : Positive;
            Field  : Span;
            Valid  : Boolean;
         begin
            Envelope.Read_Head (GOOD, Issued, Place, Next, Valid);
            Checks.Check (Valid and then Issued = 1_700_000_000 and then Slice (GOOD, Place) = TOKEN, "an envelope's head");
            Envelope.Read_Field (GOOD, Next, Field, Valid);
            Checks.Check (Valid and then Slice (GOOD, Field) = "a", "its first field");
            Envelope.Read_Field (GOOD, Next, Field, Valid);
            Checks.Check (Valid and then Slice (GOOD, Field) = "bc" and then Next = GOOD'Last + 1, "its last field");
            Envelope.Read_Head ("-5" & LF & TOKEN, Issued, Place, Next, Valid);
            Checks.Check (not Valid, "a negative time");
            Envelope.Read_Head ("17" & LF & "short", Issued, Place, Next, Valid);
            Checks.Check (not Valid, "a token cut short");
            for Bad of BAD_FIELDS loop
               Next := 1;
               Envelope.Read_Field (Bad.all, Next, Field, Valid);
               Checks.Check (not Valid, "a malformed field: " & Bad.all);
            end loop;
         end;
      end;

   procedure Response_Tests is
      Answer : Http_Response;
      Head   : Buffer;
      begin
         Set_Header (Answer, "X-Bad", "a" & CRLF & "Injected: yes");
         Set_Header (Answer, "Bad Name", "x");
         Set_Header (Answer, "X-Good", "fine");
         Set_Cookie (Answer, "id", "abc", Max_Age => 60);
         Set_Cookie (Answer, "bad", "a;b");
         Send (Answer, Created, "made");
         Write_Head (Answer, Head, 784_111_777, Keep_Alive => False);
         declare
            TEXT : constant Str := Content (Head);
         begin
            Checks.Check (TEXT'Length > 9 and then TEXT (1..21) = "HTTP/1.1 201 Created" & CR, "status line");
            Checks.Check (Contains (TEXT, "Date: Sun, 06 Nov 1994 08:49:37 GMT" & CRLF), "Date");
            Checks.Check (Contains (TEXT, "Content-Length: 4" & CRLF) and then Contains (TEXT, "Connection: close" & CRLF),
               "length and close");
            Checks.Check (Contains (TEXT, "X-Good: fine" & CRLF) and then not Contains (TEXT, "Injected")
               and then not Contains (TEXT, "Bad Name"), "header injection is dropped");
            Checks.Check (Contains (TEXT, "Set-Cookie: id=abc; Path=/; Max-Age=60; HttpOnly; Secure; SameSite=Lax" & CRLF)
               and then not Contains (TEXT, "bad="), "cookies");
            Checks.Check (TEXT (TEXT'Last - 3..TEXT'Last) = CRLF & CRLF, "ends with a blank line");
         end;

         Clear (Answer);
         Clear (Head);
         Answer.Status := No_Content;
         Write_Head (Answer, Head, 0, Keep_Alive => True);
         Checks.Check (not Contains (Content (Head), "Content-Length"), "204 has no length");
         Free (Head);
         Free (Answer);
      end;

   ---------------------------------------------------------------------------------------------------------------
   -- Sessions, CSRF, CORS and multipart, on requests parsed from text.

   procedure Limit_Tests is
      Allowed     : Boolean;
      Retry_After : Natural;

      function Takes (Rule : Sparrow.Http.Limit; Key : Str) return Boolean is
         begin
            Sparrow.Http.Take (Rule, Key, Allowed, Retry_After);
            return Allowed;
         end;

      SLOW  : constant Sparrow.Http.Limit := Sparrow.Http.Per_Key (0.001, 3, Key => Any_Key'Access);
      QUICK : constant Sparrow.Http.Limit := Sparrow.Http.Per_Key (50.0, 1, Key => Any_Key'Access);
      SMALL : constant Sparrow.Http.Limit :=
         Sparrow.Http.Per_Key (0.001, 1, Key => Any_Key'Access, Max_Keys => 16);
         begin
            Checks.Check (Takes (SLOW, "a") and then Takes (SLOW, "a") and then Takes (SLOW, "a"), "limit: a burst of three");
            Checks.Check (not Takes (SLOW, "a") and then Retry_After = 1000, "limit: the fourth waits, told how long");
            Checks.Check (Takes (SLOW, "b"), "limit: keys have their own buckets");
            Checks.Check (Takes (QUICK, "a") and then not Takes (QUICK, "a"), "limit: an empty bucket");
            Sleep (40);
            Checks.Check (Takes (QUICK, "a"), "limit: refilled at its rate");
            Checks.Check (Takes (SMALL, "a") and then not Takes (SMALL, "a"), "limit: one key spent");
            for Index in 1..2000 loop
               Allowed := Takes (SMALL, "k" & Image (Long (Index)));
            end loop;
            Checks.Check (Takes (SMALL, "a"), "limit: past Max_Keys, the least recently used bucket is forgotten");
         end;

   procedure Helper_Tests is
      VISITS    : constant Store := Cookie_Store (Secret => (1..32 => 's'));
      OTHER_KEY : constant Store := Cookie_Store (Secret => (1..32 => 't'));
      ROTATED   : constant Store :=
         Cookie_Store (Secret => (1..32 => 't'), Previous_Secret => (1..32 => 's'));
      TABLE : constant Session_Table_Access := Memory_Table;
      KEPT  : constant Store                := Table_Store (TABLE);
      SHARED    : constant Policy :=
         Allow ("https://app.example https://admin.example", Credentials => True, Exposed => "X-Total");

      function Get_Text (Path : Str; Extra : Str := "") return Str
         is ("GET " & Path & " HTTP/1.1" & CRLF & "Host: localhost" & CRLF & Extra & CRLF);

      Request : Http_Request;
      Bytes   : Buffer;
      Valid   : Boolean;

      procedure Load (Raw : Str) is
         begin
            Free (Request);
            Clear (Bytes);
            Append (Bytes, Raw);
            Load (Request, Bytes, Valid);
            Checks.Check (Valid, "a test request parses");
         end;

      -- The head Response would send.
      function Head_Of (Response : in out Http_Response) return Str is
         Head : Buffer;
         begin
            Write_Head (Response, Head, 0, Keep_Alive => True);
            return Text : constant Str := Content (Head) do
               Free (Head);
            end return;
         end;

      -- The value of the session cookie a response sets; "" for none.
      function Cookie_Set (Head : Str) return Str is
         FIRST : constant Natural := Sparrow.Index (Head, "Set-Cookie: session=");
         begin
            if FIRST = 0 then
               return "";
            end if;
            return Head (FIRST + 20..Sparrow.Index (Head (FIRST..Head'Last), ";") - 1);
         end;

      Cookie : Buffer;
      Token  : Str (1..24);
         begin
            -- Sessions: a new one, saved, comes back with its values and token.
            Load (Get_Text ("/"));
            declare
               Session  : Session_State := Load (VISITS, Request);
               Response : Http_Response;
            begin
               Checks.Check (not Has (Session, "user") and then Csrf_Token (Session)'Length = 24,
                  "a new session is empty and has a token");
               Set (Session, "user", "42");
               Set (Session, "name", Str_UTF8 ("Zo" & Checks.E_UMLAUT & LF & "x:9:y"));
               Save (VISITS, Session, Response);
               declare
                  HEAD : constant Str := Head_Of (Response);
               begin
                  Append (Cookie, Cookie_Set (HEAD));
                  Checks.Check (Cookie.Length > 0 and then Contains (HEAD, "HttpOnly; Secure; SameSite=Lax"),
                     "saving a changed session sets its cookie");
               end;
               Token := Csrf_Token (Session);
               Checks.Check (not Contains (Content (Cookie), "user"), "the cookie does not show the session");
               Free (Response);
            end;
            Load (Get_Text ("/", "Cookie: theme=dark; session=" & Content (Cookie) & CRLF));
            declare
               Session  : Session_State := Load (VISITS, Request);
               Response : Http_Response;
            begin
               Checks.Check (Get (Session, "user") = "42"
                  and then Get (Session, "name") = "Zo" & Checks.E_UMLAUT & LF & "x:9:y"
                  and then Csrf_Token (Session) = Token, "a session survives the round trip");
               Save (VISITS, Session, Response);
               Checks.Check (Cookie_Set (Head_Of (Response)) = "", "an unchanged, fresh session is not sent again");
               Free (Response);
            end;
            Load (Get_Text ("/", "Cookie: session=" & Content (Cookie) & CRLF));
            Checks.Check (not Has (Load (OTHER_KEY, Request), "user"), "another key cannot open the session");
            declare
               Forged : Str := Content (Cookie);
            begin
               Forged (Forged'Last - 3) := (if Forged (Forged'Last - 3) = 'A' then 'B' else 'A');
               Load (Get_Text ("/", "Cookie: session=" & Forged & CRLF));
               Checks.Check (not Has (Load (VISITS, Request), "user"), "a changed cookie is refused");
            end;
            Load (Get_Text ("/", "Cookie: session=!!!not-base64" & CRLF));
            Checks.Check (not Has (Load (VISITS, Request), "user"), "a garbage cookie gives a new session");

            -- CSRF: header or form field, and only this session's token.
            Load (Get_Text ("/", "Cookie: session=" & Content (Cookie) & CRLF & "X-CSRF-Token: " & Token & CRLF));
            Checks.Check (Csrf_Valid (Load (VISITS, Request), Request), "CSRF token in the header");
            Load ("POST / HTTP/1.1" & CRLF & "Host: x" & CRLF & "Cookie: session=" & Content (Cookie) & CRLF
               & "Content-Type: application/x-www-form-urlencoded" & CRLF & "Content-Length: 35" & CRLF & CRLF
               & "csrf_token=" & Token);
            Checks.Check (Csrf_Valid (Load (VISITS, Request), Request), "CSRF token in the form");
            Load (Get_Text ("/", "Cookie: session=" & Content (Cookie) & CRLF & "X-CSRF-Token: " & (1..24 => 'A') & CRLF));
            Checks.Check (not Csrf_Valid (Load (VISITS, Request), Request), "a wrong CSRF token");
            Load (Get_Text ("/", "X-CSRF-Token: " & Token & CRLF));
            Checks.Check (not Csrf_Valid (Load (VISITS, Request), Request), "a token without its session");
            declare
               Session : Session_State := Load (VISITS, Request);
               BEFORE  : constant Str  := Csrf_Token (Session);
            begin
               Set (Session, "user", "1");
               Renew (Session);
               Checks.Check (Csrf_Token (Session) /= BEFORE and then Has (Session, "user"),
                  "renewing draws a new token and keeps the values");
               Clear (Session);
               Checks.Check (not Has (Session, "user"), "clearing forgets the values");
               Checks.Check (Contains (Csrf_Field (Session), "name=""csrf_token"" value="""
                                             & Csrf_Token (Session) & """"), "the CSRF field");
               Set (Session, "user", "1");
               Set_Generation (Session, 3);
               Check_Generation (Session, 3);
               Checks.Check (Get (Session, "user") = "1" and then Generation (Session) = 3,
                  "a session of the current generation stays");
               Check_Generation (Session, 4);
               Checks.Check (not Has (Session, "user"), "a session of an older generation is logged out");
            end;

            -- Rotating the secret: a cookie sealed with the previous one is read, and sealed again.
            Load (Get_Text ("/", "Cookie: session=" & Content (Cookie) & CRLF));
            declare
               Session  : Session_State := Load (ROTATED, Request);
               Response : Http_Response;
            begin
               Checks.Check (Get (Session, "user") = "42", "a session sealed with the previous secret is read");
               Save (ROTATED, Session, Response);
               declare
                  AGAIN : constant Str := Cookie_Set (Head_Of (Response));
               begin
                  Load (Get_Text ("/", "Cookie: session=" & AGAIN & CRLF));
                  Checks.Check (AGAIN /= "" and then Get (Load (OTHER_KEY, Request), "user") = "42",
                     "and sealed again with the new one");
               end;
               Free (Response);
            end;
            Checks.Check (not Has (Load (ROTATED, Request), "nothing"), "rotation: a session with no values");

            -- A table store: the cookie is only an id.
            declare
               First_Id, Second_Id : Buffer;

               -- Saves Session; the cookie set, if any.
               function Saved (Session : in out Session_State) return Str is
                  Response : Http_Response;
                  begin
                     Save (KEPT, Session, Response);
                     return Result : constant Str := Cookie_Set (Head_Of (Response)) do
                        Free (Response);
                     end return;
                  end;

               function Loaded (Id : Str) return Session_State is
                  begin
                     Load (Get_Text ("/", "Cookie: session=" & Id & CRLF));
                     return Load (KEPT, Request);
                  end;
            begin
               Load (Get_Text ("/"));
               declare
                  Session : Session_State := Load (KEPT, Request);
               begin
                  Set (Session, "user", "7");
                  Set (Session, "cart", "3 apples");
                  Append (First_Id, Saved (Session));
                  Checks.Check (First_Id.Length = 43 and then not Contains (Content (First_Id), "apples")
                     and then Count (TABLE) = 1, "table: the cookie holds a random id");
               end;
               declare
                  Session : Session_State := Loaded (Content (First_Id));
               begin
                  Checks.Check (Get (Session, "cart") = "3 apples", "table: the session comes back by its id");
                  Checks.Check (Saved (Session) = "", "table: an unchanged session is not written again");
                  Renew (Session);
                  Append (Second_Id, Saved (Session));
                  Checks.Check (Second_Id.Length = 43 and then Content (Second_Id) /= Content (First_Id)
                     and then Count (TABLE) = 1, "table: renewing moves the session to a new id");
               end;
               Checks.Check (not Has (Loaded (Content (First_Id)), "user")
                  and then Get (Loaded (Content (Second_Id)), "cart") = "3 apples",
                  "table: the old id is gone");
               Checks.Check (not Has (Loaded ((1..43 => 'A')), "user") and then not Has (Loaded ("x"), "user"),
                  "table: an unknown id gives a new session");
               declare
                  Other   : Session_State := Loaded ("");
                  Another : Session_State := Loaded ("");
               begin
                  Set (Other, "user", "7");
                  Set (Another, "user", "8");
                  Clear (First_Id);
                  Append (First_Id, Saved (Other));
                  Clear (First_Id);
                  Append (First_Id, Saved (Another));
               end;
               Checks.Check (Count (TABLE) = 3, "table: three sessions, two of user 7");
               Revoke_User (KEPT, "7");
               Checks.Check (Count (TABLE) = 1 and then not Has (Loaded (Content (Second_Id)), "user")
                  and then Get (Loaded (Content (First_Id)), "user") = "8",
                  "table: Revoke_User ends every session of that user, and only those");
               declare
                  Visitor : Session_State := Loaded ("");
                  ID      : constant Str  := Saved (Visitor);
                  Again   : Session_State := Loaded (ID);
               begin
                  Checks.Check (ID'Length = 43 and then Count (TABLE) = 1,
                     "table: a session with no values sets its cookie but stores no row");
                  Checks.Check (Csrf_Token (Again) = Csrf_Token (Visitor),
                     "table: the cookie alone gives back an empty session's CSRF token");
                  Set (Again, "cart", "1 pear");
                  Checks.Check (Saved (Again) = ID and then Count (TABLE) = 2, "table: a value stores the row");
                  Remove (Again, "cart");
                  Checks.Check (Saved (Again) = ID and then Count (TABLE) = 1, "table: an emptied session loses its row");
               end;
               begin
                  Revoke_User (VISITS, "7");
                  Checks.Check (False, "a cookie store cannot revoke");
               exception
                  when Program_Error =>
                     Checks.Check (True, "a cookie store cannot revoke");
               end;
               Free (First_Id);
               Free (Second_Id);
            end;

            -- Serve_File: which answer each request gets. A small file comes whole in the response; a large one is
            -- left open for the reactor to send as the client reads.
            declare
               ROOT : constant Str := "obj/serve";
               BIG  : constant     := 2_000_000;
               File : File_Handle;
               Tag  : Str_Unbound;

               procedure Write (Path, Text : Str) is
                  begin
                     File := Create_File (Path);
                     Write_File (File, Text);
                     Close_File (File);
                  end;

               -- Content_Is: the answer in memory; From and Left: the part of the file left to send.
               procedure Serve (Relative : Str; Extra : Str; Status : Status_Code; Name : Str;
                                Content_Is : Str := ""; From, Left : Long := 0; Any_Content : Boolean := False) is
                  Response : Http_Response;
                  begin
                     Load (Get_Text ("/" & Relative, Extra));
                     Serve_File (Request, Response, ROOT, Relative);
                     Checks.Check (Response.Status = Status
                                     and then (Any_Content or else Sparrow.Content (Response.Content) = Content_Is)
                                     and then Response.File_From = From and then Response.File_Left = Left
                                     and then (Left = 0) = not Is_Open (Response.File),
                                   "Serve_File: " & Name);
                     if Tag = NULL_STR_UNBOUND then Tag := To_Str_Unbound (Header (Response, "ETag")); end if;
                     Free (Response);
                  end;
            begin
               Create_Path (ROOT & "/folder");
               Write (ROOT & "/page.txt", "0123456789");
               Write (ROOT & "/page.txt.gz", "GZ");
               Write (ROOT & "/big.bin", (1..BIG => 'b'));
               Serve ("page.txt", "", OK, "a small file, whole", Content_Is => "0123456789");
               Serve ("page.txt", "If-None-Match: " & To_Str (Tag) & CRLF, NOT_MODIFIED, "unchanged");
               Serve ("page.txt", "Range: bytes=2-5" & CRLF, PARTIAL_CONTENT, "a range", Content_Is => "2345");
               Serve ("page.txt", "Range: bytes=50-" & CRLF, RANGE_NOT_SATISFIABLE, "a range past the end",
                      Any_Content => True);
               Serve ("page.txt", "Range: bytes=2-5" & CRLF & "If-Range: ""other""" & CRLF, OK,
                      "a range of a changed file is the whole file", Content_Is => "0123456789");
               Serve ("page.txt", "Accept-Encoding: gzip" & CRLF, OK, "the gzip twin", Content_Is => "GZ");
               Serve ("big.bin", "", OK, "a large file, left to send", From => 0, Left => BIG);
               Serve ("big.bin", "Range: bytes=10-1999999" & CRLF, PARTIAL_CONTENT, "a large range, left to send",
                      From => 10, Left => BIG - 10);
               Serve ("../serve/page.txt", "", NOT_FOUND, "a parent segment", Any_Content => True);
               Serve ("missing.txt", "", NOT_FOUND, "a missing file", Any_Content => True);
               Serve ("folder", "", MOVED_PERMANENTLY, "a folder without its slash");
               declare
                  Response : Http_Response;
               begin
                  Load (Get_Text ("/big.bin"));
                  Serve_File (Request, Response, ROOT, "big.bin");
                  Fail (Response, FORBIDDEN);
                  Checks.Check (Response.File_Left = 0 and then not Is_Open (Response.File)
                                  and then Response.Status = FORBIDDEN,
                                "Serve_File, then Fail: the file is not sent");
                  Fail_Json (Response, NOT_FOUND, "no ""such"" note");
                  Checks.Check (Response.Status = NOT_FOUND and then Header (Response, "Content-Type") = APPLICATION_JSON
                                  and then Sparrow.Content (Response.Content) = "{""error"":""no \""such\"" note""}",
                                "Fail_Json: an error object, quoted");
                  Free (Response);
               end;
            end;

            -- CORS.
            Load (Get_Text ("/api", "Origin: https://app.example" & CRLF));
            declare
               Response : Http_Response;
            begin
               SHARED.Apply (Request, Response);
               declare
                  HEAD : constant Str := Head_Of (Response);
               begin
                  Checks.Check (Contains (HEAD, "Access-Control-Allow-Origin: https://app.example" & CRLF)
                     and then Contains (HEAD, "Access-Control-Allow-Credentials: true" & CRLF)
                     and then Contains (HEAD, "Access-Control-Expose-Headers: X-Total" & CRLF)
                     and then Contains (HEAD, "Vary: Origin" & CRLF), "CORS: a listed origin may read");
               end;
               Free (Response);
            end;
            Load (Get_Text ("/api", "Origin: https://app.example.evil" & CRLF));
            declare
               Response : Http_Response;
            begin
               SHARED.Apply (Request, Response);
               Checks.Check (not Contains (Head_Of (Response), "Access-Control"), "CORS: other origins get nothing");
               Free (Response);
            end;
            Load ("OPTIONS /api/items HTTP/1.1" & CRLF & "Host: x" & CRLF & "Origin: https://admin.example" & CRLF
               & "Access-Control-Request-Method: DELETE" & CRLF & CRLF);
            declare
               Response : Http_Response;
            begin
               Preflight (SHARED).Handle (Request, Response);
               declare
                  HEAD : constant Str := Head_Of (Response);
               begin
                  Checks.Check (Contains (HEAD, " 204 ") and then Contains (HEAD, "Access-Control-Allow-Methods: GET, POST")
                     and then Contains (HEAD, "Access-Control-Max-Age: 600" & CRLF), "CORS preflight");
               end;
               Free (Response);
            end;
            Checks.Check (Listed ("https://b.example", "*") and then not Listed ("", "*")
               and then not Listed ("https://B.example", "https://b.example"), "CORS origin lists");

            -- Multipart.
            declare
               BODY_TEXT : constant Str :=
                  "preamble" & CRLF
                  & "--XyZ" & CRLF
                  & "Content-Disposition: form-data; name=""title""" & CRLF & CRLF
                  & "Holiday" & CRLF
                  & "--XyZ" & CRLF
                  & "Content-Disposition: form-data; name=""photo""; filename=""C:\pics\beach.png""" & CRLF
                  & "Content-Type: image/png" & CRLF & CRLF
                  & "PNG" & CRLF & "--X not the end" & CRLF
                  & "--XyZ" & CRLF
                  & "Content-Disposition: form-data; name=""empty""; filename=""""" & CRLF
                  & "Content-Type: application/octet-stream" & CRLF & CRLF
                  & CRLF
                  & "--XyZ--" & CRLF;
               Upload : Form;
            begin
               Load ("POST /up HTTP/1.1" & CRLF & "Host: x" & CRLF
                  & "Content-Type: multipart/form-data; boundary=XyZ" & CRLF
                  & "Content-Length:" & Image (Long (BODY_TEXT'Length)) & CRLF & CRLF & BODY_TEXT);
               Parse (Request, Upload, Valid);
               Checks.Check (Valid and then Part_Count (Upload) = 3, "multipart: three parts");
               Checks.Check (Field (Upload, "title") = "Holiday" and then Field (Upload, "photo") = ""
                  and then Field (Upload, "none", "?") = "?", "multipart: fields");
               Checks.Check (Has_File (Upload, "photo") and then not Has_File (Upload, "empty")
                  and then File_Name (Upload, 2) = "beach.png"
                  and then Content_Type (Upload, 2) = "image/png"
                  and then Content (Upload, 2) = "PNG" & CRLF & "--X not the end",
                  "multipart: a file part, its name without directories");
               Save (Upload, "photo", "obj/upload.bin");
               Checks.Check (Sparrow.Size ("obj/upload.bin") = 20, "multipart: saved to a file");
               Delete_File ("obj/upload.bin");
               Checks.Check (Boundary_Of ("multipart/form-data; boundary=""a b""") = "a b",
                  "multipart: a quoted boundary");

               Load ("POST /up HTTP/1.1" & CRLF & "Host: x" & CRLF
                  & "Content-Type: multipart/form-data; boundary=XyZ" & CRLF & "Content-Length: 39" & CRLF & CRLF
                  & "--XyZ" & CRLF & "Content-Disposition: form-data; ");
               Parse (Request, Upload, Valid);
               Checks.Check (not Valid, "multipart: a cut-off body is refused");
               Load (Get_Text ("/"));
               Parse (Request, Upload, Valid);
               Checks.Check (not Valid, "multipart: not multipart");
            end;

            Free (Request);
            Free (Bytes);
            Free (Cookie);
         end;

   ---------------------------------------------------------------------------------------------------------------
   -- A live server, spoken to over a socket.

   PORT : constant Port_Number := 18_475;

   type Client is limited record
      Socket  : Descriptor := No_Descriptor;
      Channel : Tls.Session;
      Pending : Buffer;   -- received and not yet returned
   end record;

   Trust : Tls.Context;

   procedure Open (This : in out Client; Secure : Boolean := False) is
      Failure : Error;
      Result  : Tls.Outcome;
      begin
         Connect (Loopback, Port, This.Socket, Failure, Timeout => 5000);
         if Secure and then Succeeded (Failure) then
            Tls.Start_Client (This.Channel, Trust, Tls.Socket_Handle (This.Socket), "localhost");
            Tls.Handshake (This.Channel, Result);
            Checks.Check (Result = Tls.Done, "client handshake: " & Tls.Last_Failure (This.Channel));
         end if;
      end;

   procedure Close (This : in out Client) is
      begin
         Tls.Free (This.Channel);
         Close (This.Socket);
         This.Socket := No_Descriptor;
         Free (This.Pending);
      end;

   procedure Send (This : in out Client; Data : Str) is
      Count   : Integer;
      Done    : Natural;
      Result  : Tls.Outcome;
      Failure : Error;
      Sent    : Natural := 0;
      begin
         while Sent < Data'Length loop   -- a send may take only part (TLS: one record)
            if Tls.Is_Active (This.Channel) then
               Tls.Send (This.Channel, Data (Data'First + Sent..Data'Last), Done, Result);
               exit when Result /= Tls.Done;
               Sent := Sent + Done;
            else
               Send (This.Socket, Data (Data'First + Sent..Data'Last), Count, Failure);
               exit when Count <= 0;
               Sent := Sent + Count;
            end if;
         end loop;
      end;

   -- More bytes into Pending; False at the end of the stream (or after the 5 s timeout).
   function Receive_More (This : in out Client) return Boolean is
      Into    : Str (1..65_536);
      Count   : Integer;
      Done    : Natural;
      Result  : Tls.Outcome;
      Failure : Error;
      begin
         if Tls.Is_Active (This.Channel) then
            Tls.Receive (This.Channel, Into, Done, Result);
            Count := (if Result = Tls.Done then Done else 0);
         else
            Receive (This.Socket, Into, Count, Failure);
         end if;
         if Count > 0 then
            Append (This.Pending, Into (1..Count));
         end if;
         return Count > 0;
      end;

   -- The next whole response (head and Content-Length body); "" if the connection ended first.
   function Next_Response (This : in out Client; No_Body : Boolean := False) return Str is
      begin
         loop
            declare
               TEXT     : constant Str     := Content (This.Pending);
               HEAD_END : constant Natural := Sparrow.Index (TEXT, CRLF & CRLF);
            begin
               if HEAD_END > 0 then
                  declare
                     LENGTH_AT : constant Natural :=
                        Sparrow.Index (TEXT (1..HEAD_END), "Content-Length: ");
                     Length   : Natural := 0;
                     Position : Natural;
                  begin
                     if LENGTH_AT > 0 and then not No_Body then
                        Position := LENGTH_AT + 16;
                        while TEXT (Position) in '0' .. '9' loop
                           Length   := Length * 10 + Char'Pos (TEXT (Position)) - Char'Pos ('0');
                           Position := Position + 1;
                        end loop;
                     end if;
                     if TEXT'Length >= HEAD_END + 3 + Length then
                        Consume (This.Pending, HEAD_END + 3 + Length);
                        return TEXT (1..HEAD_END + 3 + Length);
                     end if;
                  end;
               end if;
            end;
            if not Receive_More (This) then
               return "";
            end if;
         end loop;
      end;

   function Exchange (This : in out Client; Request : Str) return Str is
      begin
         Send (This, Request);
         return Next_Response (This);
      end;

   function Body_Of (Response : Str) return Str is
      HEAD_END : constant Natural := Sparrow.Index (Response, CRLF & CRLF);
      begin
         return (if HEAD_END = 0 then "" else Response (HEAD_END + 4..Response'Last));
      end;

   function Get (Path : Str; Extra : Str := "") return Str
      is ("GET " & Path & " HTTP/1.1" & CRLF & "Host: localhost" & CRLF & Extra & CRLF);

   Routes : Router (28);

   Server_Context : aliased Tls_Context;

   task type Server_Task is
      entry Start (Secure : Boolean);
      entry Finished (Problem : out Boolean);
   end;

   task body Server_Task is
      Use_Tls : Boolean;
      Failed  : Boolean := False;
      begin
         accept Start (Secure : Boolean) do
            Use_Tls := Secure;
         end;
         begin
            Run (Settings => (Port => Port, Reactors => 2, Workers => 3, Idle_Timeout => 2_000,
                              Catch_Signals => False, Behind_Proxy => True, others => <>),
                     Routes   => Routes,
                     Hooks    => (On_Start => Count_Start'Access, On_Stop => Count_Stop'Access),
                     Security => (if Use_Tls then Server_Context'Access else null));
         exception
            when others =>
               Failed := True;
         end;
         accept Finished (Problem : out Boolean) do
            Problem := Failed;
         end;
      end;

   -- Wait until something listens on Port.
   procedure Await_Server is
      Socket  : Descriptor;
      Failure : Error;
      begin
         for Attempt in 1..200 loop
            Connect (Loopback, Port, Socket, Failure);
            if Succeeded (Failure) then
               Close (Socket);
               return;
            end if;
            Sleep (10);
         end loop;
      end;

   -- Chunked and streamed request bodies; Web is open, and left open.
   procedure Body_Tests (Web : in out Client; Mode : Str) is
      POST_HEAD : constant Str := " HTTP/1.1" & CRLF & "Host: h" & CRLF;
      CHUNKED   : constant Str := "Transfer-Encoding: chunked" & CRLF & CRLF;

      -- Size bytes of a pattern, and what Upload_Sum answers for them.
      function Pattern (Size : Natural) return Ptr_Str is
         BYTES : constant Ptr_Str := new Str (1..Size);
         begin
            for Index in BYTES'Range loop
               BYTES (Index) := Char'Val (Index mod 251);
            end loop;
            return BYTES;
         end;

      function Summary (Bytes : Str) return Str is
         Sum : Long := 0;
         begin
            for Byte of Bytes loop
               Sum := Sum + Char'Pos (Byte);
            end loop;
            return Image (Long (Bytes'Length)) & " " & Image (Sum);
         end;

      Payload : Ptr_Str          := Pattern (3_000_000);
      ERRORS  : constant Natural := Body_Errors.Total;
         begin
            -- Chunked, buffered: decoded before the handler runs.
            Send (Web, "POST /echo" & POST_HEAD & CHUNKED & "5" & CRLF & "hello" & CRLF & "6;x=y" & CRLF & " world" & CRLF
                    & "0" & CRLF & "T: 1" & CRLF & CRLF & Get ("/hello"));
            Checks.Equal (Body_Of (Next_Response (Web)), "hello world", Mode & "a chunked body, decoded");
            Checks.Equal (Body_Of (Next_Response (Web)), "hello", Mode & "and the request pipelined after it");
            Send (Web, "POST /echo" & POST_HEAD & CHUNKED);
            for Part in 0..2 loop
               Send (Web, "186A0" & CRLF & Payload (Part * 100_000 + 1..Part * 100_000 + 100_000) & CRLF);
            end loop;
            Send (Web, "0" & CRLF & CRLF);
            Checks.Check (Body_Of (Next_Response (Web)) = Payload (1..300_000), Mode & "a 300 kB chunked body");

            -- Streamed: the handler reads 3 MB 4 KiB at a time, more slowly than it comes.
            Send (Web, "POST /upload" & POST_HEAD & "Content-Length: 3000000" & CRLF & CRLF);
            Send (Web, Payload.all);
            Checks.Equal (Body_Of (Next_Response (Web)), Summary (Payload.all), Mode & "a 3 MB streamed body");
            Send (Web, "POST /upload" & POST_HEAD & CHUNKED);
            for Part in 0..15 loop
               Send (Web, "10000" & CRLF & Payload (Part * 65_536 + 1..Part * 65_536 + 65_536) & CRLF);
            end loop;
            Send (Web, "0" & CRLF & CRLF);
            Checks.Equal (Body_Of (Next_Response (Web)), Summary (Payload (1..1_048_576)), Mode & "a 1 MB chunked stream");
            Checks.Equal (Body_Of (Exchange (Web, "POST /upload" & POST_HEAD & "Content-Length: 0" & CRLF & CRLF)), "0 0",
               Mode & "a streamed route with no body");
            Send (Web, "POST /upload" & POST_HEAD & "Content-Length: 5" & CRLF & "Expect: 100-continue" & CRLF & CRLF);
            Checks.Check (Contains (Next_Response (Web, No_Body => True), "100 Continue"), Mode & "100 Continue, streamed");
            Send (Web, "abcde");
            Checks.Equal (Body_Of (Next_Response (Web)), "5 495", Mode & "the streamed body after 100 Continue");
            Checks.Equal (Body_Of (Exchange (Web, Get ("/hello"))), "hello", Mode & "the connection carries on after them");

            -- A multipart upload written to disk as it arrives.
            declare
               BOUNDARY  : constant Str := "BoUnDaRy42";
               FORM_TYPE : constant Str := "Content-Type: multipart/form-data; boundary=" & BOUNDARY & CRLF;
               BEFORE   : constant Str :=
                  "--" & BOUNDARY & CRLF & "Content-Disposition: form-data; name=""title""" & CRLF & CRLF & "Holiday"
                  & CRLF & "--" & BOUNDARY & CRLF
                  & "Content-Disposition: form-data; name=""file""; filename=""../a.bin""" & CRLF
                  & "Content-Type: application/octet-stream" & CRLF & CRLF;
               AFTER    : constant Str :=
                  CRLF & "--" & BOUNDARY & CRLF & "Content-Disposition: form-data; name=""other""; filename=""b.bin"""
                  & CRLF & CRLF & "x" & CRLF & "--BoUnDa" & CRLF & "--" & BOUNDARY & "--" & CRLF;
               TOTAL    : constant Natural := BEFORE'Length + 1_000_000 + AFTER'Length;

               -- The files Save_Stream left in obj/.
               function Leftovers return Natural is
                  NAMES : constant Str := File_Names ("obj");   -- each name followed by NUL
                  Count : Natural      := 0;
                  First : Positive     := NAMES'First;
                  begin
                     for Position in NAMES'Range loop
                        if NAMES (Position) = NUL then
                           declare
                              NAME : constant Str := NAMES (First..Position - 1);
                           begin
                              if NAME'Length > 7 and then NAME (NAME'First..NAME'First + 6) = "upload-"
                                 and then NAME /= "upload-moved.bin"
                              then
                                 Count := Count + 1;
                              end if;
                           end;
                           First := Position + 1;
                        end if;
                     end loop;
                     return Count;
                  end;
            begin
               Send (Web, "POST /upload-form" & POST_HEAD & FORM_TYPE & "Content-Length:" & Image (Long (TOTAL)) & CRLF & CRLF
                       & BEFORE);
               Send (Web, Payload (1..500_000));
               Send (Web, Payload (500_001..1_000_000) & AFTER);
               Checks.Equal (Body_Of (Next_Response (Web)), "Holiday 3 1000000 a.bin", Mode & "Save_Stream: fields and files");
               declare
                  Saved : Str (1..1_000_000);
                  GOT   : constant Natural := Read_Part ("obj/upload-moved.bin", 0, Saved'Address, Saved'Length);
               begin
                  Checks.Check (Sparrow.Size ("obj/upload-moved.bin") = 1_000_000 and then GOT = Saved'Length
                     and then Saved = Payload (1..1_000_000), Mode & "Save_Stream: the file whole, moved by Save");
                  Delete_File ("obj/upload-moved.bin");
               end;
               Checks.Check (Leftovers = 0, Mode & "Save_Stream: Discard deletes the files not moved");
               declare
                  LONG_FIELD : constant Str :=
                     "--" & Boundary & CRLF & "Content-Disposition: form-data; name=""file""; filename=""c""" & CRLF
                     & CRLF & "abc" & CRLF & "--" & Boundary & CRLF & "Content-Disposition: form-data; name=""title"""
                     & CRLF & CRLF & (1..200 => 't') & CRLF & "--" & Boundary & "--" & CRLF;
               begin
                  Checks.Check (Contains (Exchange (Web, "POST /upload-form" & POST_HEAD & Form_Type & "Content-Length:"
                                        & Image (Long (LONG_FIELD'Length)) & CRLF & CRLF & LONG_FIELD), " 400 ")
                       and then Leftovers = 0, Mode & "Save_Stream: a field too long; the files written are deleted");
               end;
            end;
            Free (Payload);

            -- Bodies that end early or run long.
            Close (Web);
            Open (Web, Mode = "https: ");
            Send (Web, "POST /upload-part" & POST_HEAD & "Content-Length: 1000" & CRLF & CRLF & "0123456789abcdef");
            declare
               ANSWER : constant Str := Next_Response (Web);
            begin
               Checks.Check (Body_Of (ANSWER) = "part 0123456789" and then Contains (ANSWER, "Connection: close")
                  and then not Receive_More (Web), Mode & "a handler that reads part: answered, then closed");
            end;
            Close (Web);
            Open (Web, Mode = "https: ");
            declare
               ANSWER : constant Str :=
                  Exchange (Web, "POST /upload-all" & POST_HEAD & "Content-Length: 2000" & CRLF & CRLF
                            & (1..2000 => 'q'));
            begin
               Checks.Check (Contains (ANSWER, " 413 ") and then Body_Errors.Total = ERRORS + 1,
                  Mode & "Read_All past its limit raises Body_Error");
            end;
            Close (Web);
            Open (Web, Mode = "https: ");
            Send (Web, "POST /upload" & POST_HEAD & "Content-Length: 1000000" & CRLF & CRLF & (1..1000 => 'r'));
            Sleep (100);
            Close (Web);
            for Attempt in 1..100 loop
               exit when Body_Errors.Total = ERRORS + 2;
               Sleep (20);
            end loop;
            Checks.Check (Body_Errors.Total = ERRORS + 2, Mode & "a client that leaves mid-upload: Body_Error");
            Open (Web, Mode = "https: ");
            declare
               ANSWER : constant Str :=
                  Exchange (Web, "POST /echo" & POST_HEAD & "Content-Length: 2000000" & CRLF & CRLF);
            begin
               Checks.Check (Contains (ANSWER, " 413 ") and then not Receive_More (Web),
                  Mode & "a buffered route refuses a body past Max_Body_Length before it comes");
            end;
            Close (Web);
            Open (Web, Mode = "https: ");
            Checks.Check (Contains (Exchange (Web, "POST /echo" & POST_HEAD & CHUNKED & "zz" & CRLF), " 400 ")
               and then not Receive_More (Web), Mode & "a malformed chunked body: 400");
            Close (Web);
            Open (Web, Mode = "https: ");
         end;

   -- One session against a running server; Secure speaks TLS.
   procedure Converse (Secure : Boolean) is
      MODE : constant Str := (if Secure then "https: " else "http: ");
      Web  : Client;
      begin
         Open (Web, Secure);
         declare
            ANSWER : constant Str := Exchange (Web, Get ("/hello"));
         begin
            Checks.Check (Contains (ANSWER, "HTTP/1.1 200 OK" & CRLF) and then Body_Of (ANSWER) = "hello",
               MODE & "GET on the reactor");
            Checks.Check (Contains (ANSWER, "Content-Type: text/plain; charset=utf-8" & CRLF)
               and then Contains (ANSWER, "Date: "), MODE & "content type and date");
         end;
         Checks.Equal (Body_Of (Exchange (Web, Get ("/who/ada%20lovelace"))), "worker ada lovelace", MODE & "on a worker");
         Checks.Equal (Body_Of (Exchange (Web, Get ("/here/x"))), "reactor x", MODE & "On_Reactor");

         -- Three requests in one write: answered in order on one connection.
         Send (Web, Get ("/slow/1") & Get ("/here/2") & Get ("/who/3"));
         Checks.Equal (Body_Of (Next_Response (Web)), "worker 1", MODE & "pipelined 1 (slow)");
         Checks.Equal (Body_Of (Next_Response (Web)), "reactor 2", MODE & "pipelined 2 waits its turn");
         Checks.Equal (Body_Of (Next_Response (Web)), "worker 3", MODE & "pipelined 3");

         declare
            PAYLOAD : constant Str := (1..200_000 => 'z');
            ANSWER  : constant Str :=
               Exchange (Web, "POST /echo HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 200000" & CRLF & CRLF
                         & PAYLOAD);
         begin
            Checks.Check (Body_Of (ANSWER) = PAYLOAD, MODE & "a 200 kB body both ways");
         end;

         Send (Web, "POST /echo HTTP/1.1" & CRLF & "Host: h" & CRLF & "Content-Length: 5" & CRLF
                 & "Expect: 100-continue" & CRLF & CRLF);
         Checks.Check (Contains (Next_Response (Web, No_Body => True), "100 Continue"), MODE & "100 Continue");
         Send (Web, "12345");
         Checks.Equal (Body_Of (Next_Response (Web)), "12345", MODE & "the body after 100 Continue");

         Body_Tests (Web, MODE);

         -- gzip, decided per response.
         declare
            TAKES  : constant Str := "Accept-Encoding: br, gzip;q=0.8" & CRLF;
            ZIPPED : constant Str := Exchange (Web, Get ("/text", TAKES));
            PLAIN  : constant Str := Exchange (Web, Get ("/text"));
            KEPT   : constant Str := Exchange (Web, Get ("/text-kept", TAKES));
            SMALL  : constant Str := Exchange (Web, Get ("/hello", TAKES));
         begin
            Checks.Check (Contains (ZIPPED, "Content-Encoding: gzip" & CRLF) and then Contains (ZIPPED, "Vary: Accept-Encoding")
               and then Zlib.Inflated (Body_Of (ZIPPED)) = Long_Text
               and then Body_Of (ZIPPED)'Length < Long_Text'Length / 2, MODE & "gzip when the client takes it");
            Checks.Check (not Contains (PLAIN, "Content-Encoding") and then Contains (PLAIN, "Vary: Accept-Encoding")
               and then Body_Of (PLAIN) = Long_Text, MODE & "the same bytes, and Vary, when it does not");
            Checks.Check (not Contains (KEPT, "Content-Encoding") and then Body_Of (KEPT) = Long_Text,
               MODE & "Cache-Control: no-transform is kept as it is");
            Checks.Check (not Contains (SMALL, "Content-Encoding") and then Body_Of (SMALL) = "hello",
               MODE & "a small body is left alone");
         exception
            when Zlib.Not_Gzip => Checks.Check (False, MODE & "gzip when the client takes it: zlib refused it");
         end;

         -- Ranges of a static file.
         declare
            SIZE : constant Natural := Natural (Sparrow.Size ("data/cert.pem"));
         begin
            declare
               Whole  : Str (1..SIZE);
               LENGTH : constant Str := Image (Long (SIZE));
               GOT    : constant Natural := Read_Part ("data/cert.pem", 0, Whole'Address, SIZE);
            begin
               declare
                  FIRST : constant Str := Exchange (Web, Get ("/files/cert.pem", "Range: bytes=0-9" & CRLF));
                  TAIL  : constant Str := Exchange (Web, Get ("/files/cert.pem", "Range: bytes=-5" & CRLF));
                  PAST  : constant Str :=
                     Exchange (Web, Get ("/files/cert.pem", "Range: bytes=" & LENGTH & "-" & CRLF));
                  STALE : constant Str :=
                     Exchange (Web, Get ("/files/cert.pem", "Range: bytes=0-9" & CRLF & "If-Range: ""old""" & CRLF));
               begin
                  Checks.Check (Contains (FIRST, "206 Partial Content") and then Body_Of (FIRST) = Whole (1..10)
                     and then Contains (FIRST, "Content-Range: bytes 0-9/" & LENGTH & CRLF)
                     and then Contains (FIRST, "Accept-Ranges: bytes"), MODE & "a range: 206 and its bytes");
                  Checks.Check (Contains (TAIL, "206") and then Body_Of (TAIL) = Whole (SIZE - 4..SIZE),
                     MODE & "the last bytes");
                  Checks.Check (Contains (PAST, "416 Range Not Satisfiable")
                     and then Contains (PAST, "Content-Range: bytes */" & LENGTH & CRLF), MODE & "past the end: 416");
                  Checks.Check (Contains (STALE, "200 OK") and then Body_Of (STALE) = Whole,
                     MODE & "If-Range for another version: the whole file");
               end;
            end;
         end;

         -- A rate limit, per client: the server is Behind_Proxy, so X-Forwarded-For names the client.
         declare
            FROM : constant Str := "X-Forwarded-For: 192.0.2." & (if Secure then "2" else "1") & CRLF;
         begin
            Checks.Check (Contains (Exchange (Web, Get ("/limited", FROM)), " 200 ")
               and then Contains (Exchange (Web, Get ("/limited", FROM)), " 200 "), MODE & "limit: the burst");
            declare
               ANSWER : constant Str := Exchange (Web, Get ("/limited", FROM));
            begin
               Checks.Check (Contains (ANSWER, " 429 ") and then Contains (ANSWER, "Retry-After: 1000" & CRLF),
                  MODE & "limit: then 429 with Retry-After");
            end;
            Checks.Check (Contains (Exchange (Web, Get ("/limited", "X-Forwarded-For: 198.51.100.7" & CRLF)), " 200 "),
               MODE & "limit: another client has its own bucket");
         end;

         Checks.Check (Contains (Exchange (Web, Get ("/nowhere")), "404 Not Found"), MODE & "404");
         Checks.Check (Contains (Exchange (Web, "DELETE /hello HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF),
                     "405 Method Not Allowed"), MODE & "405");
         Checks.Check (Contains (Exchange (Web, Get ("/boom")), "500 Internal Server Error"), MODE & "an exception is a 500");

         Send (Web, "HEAD /hello HTTP/1.1" & CRLF & "Host: h" & CRLF & CRLF);
         declare
            ANSWER : constant Str := Next_Response (Web, No_Body => True);
         begin
            Checks.Check (Contains (ANSWER, "Content-Length: 5") and then Body_Of (ANSWER) = "", MODE & "HEAD has no body");
         end;
         Checks.Equal (Body_Of (Exchange (Web, Get ("/hello"))), "hello", MODE & "still in step after HEAD");

         declare
            ANSWER : constant Str := Exchange (Web, Get ("/leave"));
         begin
            Checks.Check (Contains (ANSWER, "Connection: close"), MODE & "a handler closes the connection");
            Checks.Check (not Receive_More (Web), MODE & "and it is closed");
         end;
         Close (Web);

         Open (Web, Secure);
         declare
            ANSWER : constant Str := Exchange (Web, "GET / HTTP/1.1" & CRLF & CRLF);
         begin
            Checks.Check (Contains (ANSWER, "400 Bad Request") and then Contains (ANSWER, "Connection: close")
               and then not Receive_More (Web), MODE & "a bad request is answered, then closed");
         end;
         Close (Web);

         Open (Web, Secure);
         Checks.Check (Contains (Exchange (Web, "GET /hello HTTP/1.0" & CRLF & CRLF), "Connection: close")
            and then not Receive_More (Web), MODE & "HTTP/1.0 closes by default");
         Close (Web);

         Open (Web, Secure);
         Send (Web, "GET /hel");
         Checks.Check (not Receive_More (Web) and then Content (Web.Pending) = "", MODE & "an idle connection times out");
         Close (Web);
      end;

   -- Everything received up to and including Marker; "" if the connection ended first.
   function Read_Until (This : in out Client; Marker : Str) return Str is
      begin
         loop
            declare
               TEXT  : constant Str     := Content (This.Pending);
               FOUND : constant Natural := Sparrow.Index (TEXT, Marker);
            begin
               if FOUND > 0 then
                  Consume (This.Pending, FOUND + Marker'Length - 1);
                  return TEXT (1..FOUND + Marker'Length - 1);
               end if;
            end;
            if not Receive_More (This) then
               return "";
            end if;
         end loop;
      end;

   -- Whether the server closes the connection (rather than sending more, or nothing for 5 s).
   function Ends (This : in out Client) return Boolean
      is (This.Pending.Length = 0 and then not Receive_More (This));

   -- A client frame: masked unless told otherwise.
   function Frame (Opcode : Natural; Payload : Str; Final : Boolean := True; Masked : Boolean := True)
      return Str is
      MASK   : constant Str := "k3y!";
      HEADER : constant Str :=
         (1 => Char'Val ((if Final then 16#80# else 0) + Opcode))
         & (if Payload'Length < 126
           then (1 => Char'Val ((if Masked then 16#80# else 0) + Payload'Length))
           else (Char'Val ((if Masked then 16#80# else 0) + 126),
               Char'Val (Payload'Length / 256), Char'Val (Payload'Length mod 256)));
      Body_Of_Frame : Str (1..Payload'Length);
      begin
         for Index in Body_Of_Frame'Range loop
            Body_Of_Frame (Index) :=
               (if Masked
               then Char'Val (Interfaces.Unsigned_8 (Char'Pos (Payload (Payload'First + Index - 1)))
                             xor Interfaces.Unsigned_8 (Char'Pos (MASK ((Index - 1) mod 4 + 1))))
               else Payload (Payload'First + Index - 1));
         end loop;
         return HEADER & (if Masked then MASK else "") & Body_Of_Frame;
      end;

   -- The next server frame as its opcode (one character) then its payload; "" if the connection ended.
   function Next_Frame (This : in out Client) return Str is
      begin
         loop
            declare
               TEXT : constant Str := Content (This.Pending);
            begin
               if TEXT'Length >= 2 then
                  declare
                     SHORT  : constant Natural := Char'Pos (TEXT (2)) mod 128;
                     HEADER : constant Natural := (if SHORT = 126 then 4 else 2);
                     LENGTH : constant Natural :=
                        (if SHORT /= 126 then SHORT
                        elsif TEXT'Length >= 4 then Char'Pos (TEXT (3)) * 256 + Char'Pos (TEXT (4))
                        else Natural'Last - 8);
                  begin
                     if TEXT'Length >= HEADER + LENGTH then
                        Consume (This.Pending, HEADER + LENGTH);
                        return Char'Val (Char'Pos (TEXT (1)) mod 16) & TEXT (HEADER + 1..HEADER + LENGTH);
                     end if;
                  end;
               end if;
            end;
            if not Receive_More (This) then
               return "";
            end if;
         end loop;
      end;

   function Close_Frame (Code : Natural) return Str
      is (Char'Val (8), Char'Val (Code / 256), Char'Val (Code mod 256));

   function Wait_For (Condition : access function return Boolean) return Boolean is
      begin
         for Attempt in 1..300 loop
            if Condition.all then
               return True;
            end if;
            Sleep (10);
         end loop;
         return False;
      end;

   -- Streams, event streams and WebSockets against a running server.
   procedure Push_Tests (Secure : Boolean) is
      MODE       : constant Str := (if Secure then "https: " else "http: ");
      UPGRADE    : constant Str :=
         "Upgrade: websocket" & CRLF & "Connection: Upgrade" & CRLF
         & "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" & CRLF & "Sec-WebSocket-Version: 13" & CRLF;
      EXPECTED_STREAM : constant Str :=
         "4" & CRLF & "one;" & CRLF & "4" & CRLF & "two;" & CRLF & "6" & CRLF & "three;" & CRLF & "0" & CRLF & CRLF;

      function One_Watcher return Boolean is (Count (Watchers) = 1);
      function No_Watcher return Boolean is (Count (Watchers) = 0);
      CLOSES_BEFORE : constant Natural := Socket_Events.Closes;
      function Socket_Closed return Boolean is (Socket_Events.Closes > CLOSES_BEFORE);
      begin
         declare
            procedure Read_Stream (Path : Str) is
               Web : Client;
               begin
                  Open (Web, Secure);
                  Send (Web, Get (Path));
                  declare
                     ANSWER : constant Str := Read_Until (Web, CRLF & "0" & CRLF & CRLF);   -- the last chunk
                  begin
                     Checks.Check (Contains (ANSWER, "Transfer-Encoding: chunked" & CRLF)
                        and then not Contains (ANSWER, "Content-Length")
                        and then Body_Of (ANSWER) = EXPECTED_STREAM,
                        MODE & "a stream from " & Path & " arrives in order, then ends");
                  end;
                  Checks.Check (Ends (Web), MODE & "the connection closes after a stream ends");
                  Close (Web);
               end;
         begin
            Read_Stream ("/count");
            Read_Stream ("/count-here");
         end;

         declare   -- an event stream, sent to from this task
            Web : Client;
         begin
            Open (Web, Secure);
            Send (Web, Get ("/events"));
            Checks.Check (Contains (Read_Until (Web, "retry: 500" & LF & LF), "text/event-stream"),
               MODE & "an event stream starts with its retry");
            Checks.Check (Wait_For (One_Watcher'Access), MODE & "the stream joins its group");
            Send_Event (Watchers, Str_UTF8 (Str'("hi") & LF & "there"), Name => "note", Id => "7");
            Checks.Check (Contains (Read_Until (Web, "data: there" & LF & LF),
                        "event: note" & LF & "id: 7" & LF & "data: hi" & LF),
                 MODE & "an event reaches the group's members");
            Close (Web);
            Checks.Check (Wait_For (No_Watcher'Access), MODE & "a client that leaves drops out of the group");
         end;

         declare   -- a WebSocket conversation
            Web : Client;
         begin
            Open (Web, Secure);
            declare
               ANSWER : constant Str := Exchange (Web, Get ("/socket", UPGRADE));
            begin
               Checks.Check (Contains (ANSWER, "HTTP/1.1 101 Switching Protocols" & CRLF)
                  and then Contains (ANSWER, "Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=" & CRLF),
                  MODE & "the WebSocket handshake");
            end;
            Send (Web, Frame (1, "hello"));
            Checks.Check (Next_Frame (Web) = Char'Val (1) & "HELLO", MODE & "a text message and its answer");
            declare
               Bytes : Str (1..300);
            begin
               for Index in Bytes'Range loop
                  Bytes (Index) := Char'Val (Index mod 256);
               end loop;
               Send (Web, Frame (2, Bytes));
               Checks.Check (Next_Frame (Web) = Char'Val (2) & Bytes, MODE & "a 300-byte binary message");
            end;
            Send (Web, Frame (1, "ab", Final => False) & Frame (9, "ping?") & Frame (0, "cd"));
            Checks.Check (Next_Frame (Web) = Char'Val (10) & "ping?", MODE & "a ping inside a fragmented message");
            Checks.Check (Next_Frame (Web) = Char'Val (1) & "ABCD", MODE & "a fragmented message is joined");
            Send (Web, Frame (1, "bye"));
            Checks.Check (Next_Frame (Web) = Close_Frame (1000), MODE & "the server closes when asked");
            Checks.Check (Ends (Web), MODE & "the connection ends after the close");
            Close (Web);
            Checks.Check (Wait_For (Socket_Closed'Access), MODE & "the endpoint hears of the close");
         end;

         declare
            procedure Expect_Close (Sent : Str; Code : Natural; Name : Str) is
               Web : Client;
               begin
                  Open (Web, Secure);
                  if Contains (Exchange (Web, Get ("/socket", UPGRADE)), " 101 ") then
                     Send (Web, Sent);
                     Checks.Check (Next_Frame (Web) = Close_Frame (Code), MODE & Name);
                  else
                     Checks.Check (False, MODE & Name & " (no handshake)");
                  end if;
                  Close (Web);
               end;
         begin
            Expect_Close (Frame (1, "boom"), 1011, "a failing handler closes with 1011");
            Expect_Close (Frame (1, "hi", Masked => False), 1002, "an unmasked frame closes with 1002");
            Expect_Close (Frame (1, (1 => Char'Val (16#C3#))), 1007, "text that is not UTF-8 closes with 1007");
            Expect_Close (Frame (2, (1..1001 => 'x')), 1009, "a message past Max_Message closes with 1009");
            Expect_Close (Frame (0, "stray"), 1002, "a continuation of nothing closes with 1002");
            Expect_Close (Frame (8, Close_Frame (1000) (2..3)), 1000, "a client's close is echoed");
         end;

         declare   -- refused handshakes
            Web : Client;
         begin
            Open (Web, Secure);
            Checks.Check (Contains (Exchange (Web, Get ("/socket", UPGRADE & "Origin: https://elsewhere.example" & CRLF)),
                        " 403 "), MODE & "another site's page may not connect");
            Checks.Check (Contains (Exchange (Web, Get ("/socket")), " 400 "), MODE & "a plain GET of a socket is refused");
            Close (Web);
         end;
      end;

   -- The value of header Name in a response's head; "" without one.
   function Header_Of (Answer, Name : Str) return Str is
      START : constant Natural := Sparrow.Index (Answer, CRLF & Name & ": ");
      Stop  : Natural;
      begin
         if START = 0 then
            return "";
         end if;
         Stop := Sparrow.Index (Answer (START + 2..Answer'Last), CRLF);
         return Answer (START + Name'Length + 4..Stop - 1);
      end;

   -- Request ids, traces and the access log, against a running plain server.
   procedure Trace_Tests is
      Web    : Client;
      PARENT : constant Str := "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01";
      begin
         Open (Web);
         declare
            ANSWER : constant Str := Exchange (Web, Get ("/hello"));
            ID     : constant Str := Header_Of (ANSWER, "X-Request-Id");
         begin
            Checks.Check (ID'Length = 32 and then (for all C of Id => C in '0' .. '9' | 'a' .. 'f'),
               "each answer carries a new request id");
            Checks.Check (Log_Capture.Find ("request request_id=" & ID & " method=GET path=/hello status=200 bytes=5 ms=",
                             "client=127.0.0.1") /= "",
                 "the access log has the request, with its id");
         end;
         declare
            ANSWER : constant Str := Exchange (Web, Get ("/hello", "X-Request-Id: from-the-proxy.7" & CRLF));
         begin
            Checks.Check (Header_Of (ANSWER, "X-Request-Id") = "from-the-proxy.7"
               and then Log_Capture.Find ("request_id=from-the-proxy.7 trace_id=", "path=/hello") /= "",
               "a caller's request id is kept");
         end;
         -- Behind a proxy, the client is the last X-Forwarded-For entry, written canonically; anything that is not
         -- an address leaves the connection's own peer.
         for Case_Number in 1..7 loop
            declare
               FORWARDED : constant Str :=
                  (case Case_Number is
                    when 1 => "198.51.100.1, 203.0.113.5", when 2 => "2001:DB8:0::1",
                    when 3 => "[2001:db8::2]:443",          when 4 => "198.51.100.7:8080",
                    when 5 => "::ffff:192.0.2.9",           when 6 => "not an address",
                    when others => "198.51.100.1" & CRLF & "X-Forwarded-For: 203.0.113.9");   -- a proxy's own header
               EXPECTED  : constant Str :=
                  (case Case_Number is
                    when 1 => "203.0.113.5", when 2 => "2001:db8::1", when 3 => "2001:db8::2",
                    when 4 => "198.51.100.7", when 5 => "192.0.2.9",  when 6 => "127.0.0.1",
                    when others => "203.0.113.9");
               ANSWER    : constant Str :=
                  Exchange (Web, Get ("/hello", "X-Forwarded-For: " & FORWARDED & CRLF));
               ID        : constant Str := Header_Of (ANSWER, "X-Request-Id");
            begin
               Checks.Check (Log_Capture.Find ("request_id=" & ID, "client=" & EXPECTED) /= "", "forwarded client: " & FORWARDED);
            end;
         end loop;
         declare
            ANSWER : constant Str := Exchange (Web, Get ("/hello", "X-Request-Id: bad id" & CRLF));
         begin
            Checks.Check (Header_Of (ANSWER, "X-Request-Id")'Length = 32, "a malformed request id is replaced");
         end;
         declare
            ANSWER : constant Str                              := Exchange (Web, Get ("/traced", "traceparent: " & PARENT & CRLF));
            PASSED : constant Str (1..Body_Of (ANSWER)'Length) := Body_Of (ANSWER);
         begin
            Checks.Check (Header_Of (ANSWER, "X-Request-Id") = "4bf92f3577b34da6a3ce929d0e0e4736",
               "a traceparent's trace id becomes the request id");
            Checks.Check (Log_Capture.Find ("INFO    handled request_id=4bf92f3577b34da6a3ce929d0e0e4736 n=7") /= "",
               "a handler's log line carries the request id");
            Checks.Check (Sparrow.Index (PASSED, "traceparent: 00-4bf92f3577b34da6a3ce929d0e0e4736-") = 1
               and then PASSED'Length > 70
               and then PASSED (50..65) /= "00f067aa0ba902b7" and then PASSED (66..69) = "-01" & LF
               and then Sparrow.Index (PASSED, "X-Request-Id: 4bf92f3577b34da6a3ce929d0e0e4736") > 0,
               "Trace_Headers passes the trace on, with this request as the parent");
         end;
         declare
            ANSWER : constant Str :=
               Exchange (Web, Get ("/hello", "traceparent: 00-00000000000000000000000000000000-00f067aa0ba902b7-01"
                                   & CRLF));
         begin
            Checks.Check (Header_Of (ANSWER, "X-Request-Id") /= "00000000000000000000000000000000",
               "an invalid traceparent starts a new trace");
         end;
         declare
            ANSWER : constant Str := Exchange (Web, Get ("/boom"));
            ID     : constant Str := Header_Of (ANSWER, "X-Request-Id");
         begin
            Checks.Check (Log_Capture.Find ("ERROR   handler failed request_id=" & ID, "path=/boom",
                             "exception=CONSTRAINT_ERROR") /= ""
                 and then Log_Capture.Find ("ERROR   request request_id=" & ID, "status=500") /= "",
                 "a failing handler is logged with its request's id, and its 500 as an error");
         end;
         Checks.Check (Contains (Exchange (Web, Get ("/nowhere/at/all")), " 404 ")
            and then Log_Capture.Find ("path=/nowhere/at/all status=404") /= "", "a 404 is logged");
         Close (Web);

         Open (Web);
         Send (Web, Get ("/slow/gone"));
         Close (Web);
         declare
            function Logged return Boolean is (Log_Capture.Find ("path=/slow/gone") /= "");
         begin
            Checks.Check (Wait_For (Logged'Access), "a request whose client hung up meanwhile is still logged");
         end;

         Open (Web);
         Checks.Check (Contains (Exchange (Web, "BROKEN" & CRLF & CRLF), " 400 ")
            and then Log_Capture.Find ("method=- path=- status=400") /= "", "a malformed request is logged");
         Close (Web);
      end;

   procedure Live_Tests is
      Problem : Boolean;
      begin
         Add (Routes, Get, "/hello", Hello'Access, On_Reactor);
         Add (Routes, Get, "/who/:name", Who'Access);
         Add (Routes, Get, "/here/:name", Who'Access, On_Reactor);
         Add (Routes, Get, "/slow/:name", Slow'Access);
         Add (Routes, Post, "/echo", Echo'Access);
         Add (Routes, Get, "/boom", Boom'Access);
         Add (Routes, Get, "/leave", Leave'Access);
         Add (Routes, Get, "/count", Count_Up'Access);
         Add (Routes, Get, "/count-here", Count_Up'Access, On_Reactor);
         Add (Routes, Get, "/events", Watch'Access);
         Add (Routes, Get, "/socket", Sparrow.Http.Serve (Echo_Socket'Access, Max_Message => 1000));
         Add (Routes, Get, "/traced", Traced'Access);
         Add (Routes, Post, "/upload", Upload_Sum'Access, Body_Mode => Streamed);
         Add (Routes, Post, "/upload-part", Upload_Part'Access, Body_Mode => Streamed);
         Add (Routes, Post, "/upload-all", Upload_All'Access, Body_Mode => Streamed);
         Add (Routes, Post, "/upload-form", Upload_Form'Access, Body_Mode => Streamed);
         Add (Routes, Get, "/limited", Sparrow.Http.Wrap (TIGHT, Who'Access), On_Reactor);
         Add (Routes, Get, "/text", Long_Text_Route'Access);
         Add (Routes, Get, "/text-kept", Kept_Text'Access, On_Reactor);
         Add (Routes, Get, "/files/*file", Sparrow.Http.Folder ("data"));
         Sparrow.Telemetry.Configure_Logs (Threshold => Sparrow.Telemetry.Info_Level, Style => Sparrow.Telemetry.Text_Logs);
         Sparrow.Telemetry.Set_Log_Sink (Log_Capture.Keep'Access);

         declare
            Plain : Server_Task;
         begin
            Plain.Start (Secure => False);
            Await_Server;
            Converse (Secure => False);
            Push_Tests (Secure => False);
            Trace_Tests;
            Stop;
            Plain.Finished (Problem);
            Checks.Check (not Problem, "the plain server stops cleanly");
            Checks.Check (Counters.Starts = 3 and then Counters.Stops = 3, "worker hooks ran on every worker");
         end;

         Open_Tls (Server_Context, "data/cert.pem", "data/key.pem");
         Tls.Open_Client (Trust, Trust_File => "data/cert.pem");
         declare
            Secure : Server_Task;
         begin
            Secure.Start (Secure => True);
            Await_Server;
            Converse (Secure => True);
            Push_Tests (Secure => True);

            declare   -- a client that never finishes its handshake
               Socket  : Descriptor;
               Failure : Error;
               Bytes   : Str (1..16);
               Count   : Integer;
            begin
               Connect (Loopback, Port, Socket, Failure, Timeout => 5000);
               Send (Socket, "not a TLS hello" & CRLF, Count, Failure);
               Receive (Socket, Bytes, Count, Failure);
               Checks.Check (Count <= 0 or else Bytes (1) /= 'H', "https: plain text gets no HTTP answer");
               Close (Socket);
            end;

            Stop;
            Secure.Finished (Problem);
            Checks.Check (not Problem, "the TLS server stops cleanly");
         end;
         Tls.Close (Trust);
         Close_Tls (Server_Context);
         Free (Routes);
         Sparrow.Telemetry.Set_Log_Sink (null);
      end;

   procedure Run is
      begin
         Parser_Tests;
         Request_And_Router_Tests;
         Static_Tests;
         Compression_And_Range_Tests;
         Frame_Tests;
         Scanner_Tests;
         Response_Tests;
         Helper_Tests;
         Limit_Tests;
         Live_Tests;
         Checks.Check (Accept_Key ("dGhlIHNhbXBsZSBub25jZQ==") = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=",
            "the WebSocket accept key (RFC 6455 1.3)");
         Checks.Check (Origin_Allowed ("http://Example.com:8080", "example.com:8080", "")
            and then not Origin_Allowed ("http://evil.example", "example.com", "")
            and then Origin_Allowed ("", "example.com", "")
            and then Origin_Allowed ("https://b.example", "a.example", "https://a.example https://b.example")
            and then not Origin_Allowed ("https://c.example", "a.example", "https://b.example")
            and then Origin_Allowed ("https://c.example", "a.example", "*"),
            "WebSocket origin rules");
         Checks.Check (Str (Event (Str_UTF8 (Str'("a") & CR & LF & "b"), Name => "x" & LF & "y"))
            = "event: xy" & LF & "data: a" & LF & "data: b" & LF & LF,
            "an event's lines, and a name kept on one line");
         Checks.Check (Sparrow.Http.Valid_Traceparent ("00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01")
            and then not Sparrow.Http.Valid_Traceparent ("00-4BF92F3577B34DA6A3CE929D0E0E4736-00f067aa0ba902b7-01")
            and then not Sparrow.Http.Valid_Traceparent ("00-4bf92f3577b34da6a3ce929d0e0e4736-0000000000000000-01")
            and then not Sparrow.Http.Valid_Traceparent ("00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7"),
            "traceparent syntax");
         Checks.Check (Sparrow.Http.Valid_Request_Id ("req:42/a.b_c-d@e")
            and then not Sparrow.Http.Valid_Request_Id ("")
            and then not Sparrow.Http.Valid_Request_Id ("a b")
            and then not Sparrow.Http.Valid_Request_Id ((1..65 => 'x')), "request id syntax");
      end;

end;
