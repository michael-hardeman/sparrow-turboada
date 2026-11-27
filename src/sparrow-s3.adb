with Sparrow.Crypto;
with Ada.Containers.Generic_Array_Sort;

package body Sparrow.S3 is

   ----------------
   -- Signatures --
   ----------------

   package body Signatures is

      use Sparrow.Crypto;

      HEX_DIGITS  : constant Str := "0123456789ABCDEF";
      ALGORITHM   : constant Str := "AWS4-HMAC-SHA256";
      TERMINATION : constant Str := "aws4_request";
      DAY_LENGTH  : constant     := 8;

      type Text_Array is array (Positive range <>) of Str_Unbound;

      procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Str_Unbound, Text_Array);

      function Uri_Encode (Text : Str; Keep_Slash : Boolean := False) return Str is
         Result : Str_Unbound;
         begin
            for Item of Text loop
               if Item in 'A'..'Z' | 'a'..'z' | '0'..'9' | '-' | '.' | '_' | '~'
                  or else (Keep_Slash and then Item = '/')
               then
                  Append (Result, Item);
               else
                  Append (Result, Str'('%', HEX_DIGITS (Char'Pos (Item) / 16 + 1), HEX_DIGITS (Char'Pos (Item) mod 16 + 1)));
               end if;
            end loop;
            return To_Str (Result);
         end;

      function Amz_Date (Time : Sparrow.Unix_Seconds) return Str
         is (declare
               TEXT : constant Sparrow.Rfc3339_Text := Sparrow.Rfc3339 (Sparrow.To_Microseconds (Time));
             begin
               TEXT (1..4) & TEXT (6..7) & TEXT (9..10) & "T" & TEXT (12..13) & TEXT (15..16) & TEXT (18..19) & "Z");

      function Payload_Hash (Content : Str) return Str is (To_Hex (Crypto.Hash (Sha256, Content)));

      function Day_Of (Stamp : Str) return Str is (Stamp (Stamp'First..Stamp'First + DAY_LENGTH - 1));

      function Scope (Stamp : Str; Region : Str; Service : Str) return Str
         is (Day_Of (Stamp) & "/" & Region & "/" & Service & "/" & TERMINATION);

      -------------
      -- Headers --
      -------------

      function Split (Text : Str; Separator : Char) return Text_Array is
         Parts : Text_Array (1..Count (Text, (1 => Separator)) + 1);
         First : Positive := Text'First;
         Next  : Positive := 1;
         begin
            for Position in Text'Range loop
               if Text (Position) = Separator then
                  Parts (Next) := To_Str_Unbound (Text (First..Position - 1));
                  Next         := Next + 1;
                  First        := Position + 1;
               end if;
            end loop;
            Parts (Next) := To_Str_Unbound (Text (First..Text'Last));
            return Parts;
         end;

      function Joined (Parts : Text_Array; Separator : Str; Last : Str := "") return Str is
         Result : Str_Unbound;
         begin
            for I in Parts'Range loop
               if I > Parts'First then Append (Result, Separator); end if;
               Append (Result, Parts (I));
            end loop;
            return To_Str (Result) & (if Parts'Length > 0 then Last else "");
         end;

      function Canonical_Headers (Headers : Str) return Text_Array is
         LINES  : constant Text_Array := Split (Headers, LF);
         Result : Text_Array (1..LINES'Length);
         Last   : Natural := 0;
         begin
            for Line of LINES loop
               declare
                  TEXT  : constant Str     := To_Str (Line);
                  COLON : constant Natural := Index (TEXT, ":");
               begin
                  if COLON > 0 then
                     Last          := Last + 1;
                     Result (Last) := To_Str_Unbound (To_Lower (Trim (TEXT (TEXT'First..COLON - 1), Both)) & ":"
                                                      & Trim (TEXT (COLON + 1..TEXT'Last), Both));
                  end if;
               end;
            end loop;
            Sort (Result (1..Last));
            return Result (1..Last);
         end;

      function Signed_Headers (Headers : Str) return Str is
         Result : Str_Unbound;
         begin
            for Line of Canonical_Headers (Headers) loop
               if Length (Result) > 0 then Append (Result, ';'); end if;
               Append (Result, Head (To_Str (Line), Index (Line, ":") - 1));
            end loop;
            return To_Str (Result);
         end;

      -------------
      -- Request --
      -------------

      function Canonical_Query (Query : Str) return Str is
         Pairs : Text_Array := Split (Query, '&');
         begin
            if Query = "" then return ""; end if;
            for Pair of Pairs loop
               if Index (Pair, "=") = 0 then Append (Pair, '='); end if;
            end loop;
            Sort (Pairs);
            return Joined (Pairs, "&");
         end;

      function Canonical_Request (Method       : Str;
                                  Path         : Str;
                                  Query        : Str;
                                  Headers      : Str;
                                  Payload_Hash : Str) return Str
         is (Method & LF & Path & LF & Canonical_Query (Query) & LF
             & Joined (Canonical_Headers (Headers), (1 => LF), Last => (1 => LF))
             & LF & Signed_Headers (Headers) & LF & Payload_Hash);

      function Signature (Secret_Key : Str;
                          Region     : Str;
                          Service    : Str;
                          Stamp      : Str;
                          Canonical  : Str) return Str
         is (declare
               DAY_KEY     : constant Str := Crypto.Hmac (Sha256, "AWS4" & Secret_Key, Day_Of (Stamp));
               REGION_KEY  : constant Str := Crypto.Hmac (Sha256, DAY_KEY, Region);
               SERVICE_KEY : constant Str := Crypto.Hmac (Sha256, REGION_KEY, Service);
               SIGNING_KEY : constant Str := Crypto.Hmac (Sha256, SERVICE_KEY, TERMINATION);
               TO_SIGN     : constant Str :=
                 ALGORITHM & LF & Stamp & LF & Scope (Stamp, Region, Service) & LF & Payload_Hash (Canonical);
             begin
               To_Hex (Crypto.Hmac (Sha256, SIGNING_KEY, TO_SIGN)));

   end;

   use Signatures;

   SERVICE   : constant Str := "s3";
   UNSIGNED  : constant Str := "UNSIGNED-PAYLOAD";
   ALGORITHM : constant Str := "AWS4-HMAC-SHA256";
   OCTETS    : constant Str := "application/octet-stream";

   function Now return Unix_Seconds is
      Result : Unix_Seconds := 0;
      begin
         Read_Clock (Result);
         return Result;
      end;

   function Ends_With (Text, Suffix : Str) return Boolean
      is (Text'Length >= Suffix'Length and then Text (Text'Last - Suffix'Length + 1..Text'Last) = Suffix);

   function Unless_Empty (Text, Prefix : Str; Suffix : Str := "") return Str
      is (if Text = "" then "" else Prefix & Text & Suffix);

   -------------
   -- Buckets --
   -------------

   function Bucket_At (Endpoint      : Str;
                       Region        : Str;
                       Name          : Str;
                       Access_Key    : Str;
                       Secret_Key    : Str;
                       Session_Token : Str             := "";
                       Using         : Http.Client_Settings := Http.DEFAULT_CLIENT_SETTINGS) return Bucket is
      SCHEME_END : constant Natural := Index (Endpoint, "://");
      REST       : constant Str     := (if SCHEME_END = 0 then "" else Str'(Endpoint (SCHEME_END + 3..Endpoint'Last)));
      SLASH      : constant Natural := Index (REST, "/");
      HOST       : constant Str     := (if SLASH = 0 then REST else Str'(REST (REST'First..SLASH - 1)));
      SCHEME     : constant Str     := (if SCHEME_END = 0 then "" else Str'(Endpoint (Endpoint'First..SCHEME_END + 2)));
      VIRTUAL    : constant Boolean := Ends_With (HOST, ".amazonaws.com");
      PORT_COLON : constant Natural := Index (HOST, ":", Backward);
      PORT       : constant Str     := (if PORT_COLON = 0 then "" else Str'(HOST (PORT_COLON..HOST'Last)));
      PLAIN_HOST : constant Str     :=
         (if (SCHEME = "https://" and then PORT = ":443") or else (SCHEME = "http://" and then PORT = ":80")
          then Str'(HOST (HOST'First..PORT_COLON - 1))
          else HOST);
      begin
         if SCHEME not in "https://" | "http://" or else HOST = "" then
            raise Constraint_Error with To_String ("an S3 endpoint is an http:// or https:// URL");
         elsif Access_Key = "" or else Secret_Key = "" then
            raise Constraint_Error with To_String ("S3 needs an access key and a secret key");
         end if;
         return (Scheme        => To_Str_Unbound (SCHEME),
                 Host          => To_Str_Unbound (if VIRTUAL then Name & "." & PLAIN_HOST else PLAIN_HOST),
                 Base_Path     => To_Str_Unbound (if VIRTUAL then "" else "/" & Name),
                 Region        => To_Str_Unbound (Region),
                 Access_Key    => To_Str_Unbound (Access_Key),
                 Secret_Key    => To_Str_Unbound (Secret_Key),
                 Session_Token => To_Str_Unbound (Session_Token),
                 Using         => Using);
      end;

   function Bucket_From_Environment (Name : Str) return Bucket
      is (declare
            REGION   : constant Str := Sparrow.Environment ("AWS_REGION", "us-east-1");
            ENDPOINT : constant Str :=
              Sparrow.Environment ("AWS_ENDPOINT_URL_S3", Sparrow.Environment ("AWS_ENDPOINT_URL", "https://s3." & REGION & ".amazonaws.com"));
          begin
            Bucket_At (ENDPOINT, REGION, Name, Sparrow.Environment ("AWS_ACCESS_KEY_ID", ""), Sparrow.Environment ("AWS_SECRET_ACCESS_KEY", ""),
                       Session_Token => Sparrow.Environment ("AWS_SESSION_TOKEN", "")));

   --------------
   -- Requests --
   --------------

   function Origin_Of (Where : Bucket)              return Str is (To_Str (Where.Scheme) & To_Str (Where.Host));
   function Scope_Of  (Where : Bucket; Stamp : Str) return Str is (Scope (Stamp, To_Str (Where.Region), SERVICE));
   function Path_Of   (Where : Bucket; Key : Str)   return Str
      is (To_Str (Where.Base_Path) & "/" & Uri_Encode (Key, Keep_Slash => True));

   function Signed (Where : Bucket; Stamp, Method, Path, Query, Headers, Hash : Str) return Str
      is (Signature (To_Str (Where.Secret_Key), To_Str (Where.Region), SERVICE, Stamp,
                     Canonical_Request (Method, Path, Query, Headers, Hash)));

   function Error_Of (Answer : Http.Client_Response) return Str
      is (declare
            CONTENT : constant Str := Http.Content (Answer);

            function Element (Name : Str) return Str is
              (declare
                 FIRST : constant Natural := Index (CONTENT, "<" & Name & ">");
                 LAST  : constant Natural := Index (CONTENT, "</" & Name & ">");
               begin
                 (if FIRST = 0 or else LAST < FIRST then "" else Str'(CONTENT (FIRST + Name'Length + 2..LAST - 1))));

            CODE : constant Str := Element ("Code");
          begin
            (if CODE = "" then "HTTP " & Image (Http.Status (Answer)) else CODE & ": " & Element ("Message")));

   procedure Require (Answer : Http.Client_Response; Accepted : Boolean) is
      begin
         if not Accepted then raise S3_Error with To_String (Error_Of (Answer)); end if;
      end;

   procedure Send (Where      : Bucket;
                   Method     : Str;
                   Key        : Str;
                   Answer     : in out Http.Client_Response;
                   Content    : Str := "";
                   Media_Type : Str := "") is
      STAMP   : constant Str := Amz_Date (Now);
      HASH    : constant Str := Payload_Hash (Content);
      PATH    : constant Str := Path_Of (Where, Key);
      TOKEN   : constant Str := To_Str (Where.Session_Token);
      HEADERS : constant Str :=
         "host:" & To_Str (Where.Host) & LF & Unless_Empty (Media_Type, "content-type:", (1 => LF))
         & "x-amz-content-sha256:" & HASH & LF & "x-amz-date:" & STAMP & Unless_Empty (TOKEN, Str'(LF & "x-amz-security-token:"));
      SENT    : constant Str :=
         "x-amz-content-sha256: " & HASH & LF & "x-amz-date: " & STAMP & LF
         & Unless_Empty (TOKEN, "x-amz-security-token: ", (1 => LF))
         & "Authorization: " & ALGORITHM & " Credential=" & To_Str (Where.Access_Key) & "/" & Scope_Of (Where, STAMP)
         & ", SignedHeaders=" & Signed_Headers (HEADERS) & ", Signature=" & Signed (Where, STAMP, Method, PATH, "", HEADERS, HASH);
      begin
         Http.Send (Method, Origin_Of (Where) & PATH, Answer,
                      Content    => Content,
                      Media_Type => (if Media_Type = "" then OCTETS else Media_Type),
                      Headers    => SENT,
                      Using      => Where.Using);
      end;

   -------------
   -- Objects --
   -------------

   procedure Put (Where : Bucket; Key : Str; Content : Str; Media_Type : Str := "application/octet-stream") is
      Answer : Http.Client_Response;
      begin
         Send (Where, "PUT", Key, Answer, Content, Media_Type);
         Require (Answer, Http.Status (Answer) in 200..299);
      end;

   procedure Delete (Where : Bucket; Key : Str) is
      Answer : Http.Client_Response;
      begin
         Send (Where, "DELETE", Key, Answer);
         Require (Answer, Http.Status (Answer) in 200..299);
      end;

   function Get (Where : Bucket; Key : Str) return Str is
      Answer : Http.Client_Response;
      begin
         Send (Where, "GET", Key, Answer);
         Require (Answer, Http.Status (Answer) = 200);
         return Http.Content (Answer);
      end;

   function Size (Where : Bucket; Key : Str) return Long is
      Answer : Http.Client_Response;
      Value  : Long;
      Valid  : Boolean;
      begin
         Send (Where, "HEAD", Key, Answer);
         if Http.Status (Answer) = 404 then return -1; end if;
         Require (Answer, Http.Status (Answer) = 200);
         Sparrow.Parse_Decimal (Http.Header (Answer, "Content-Length"), Value, Valid);
         if not Valid or else Value < 0 then raise S3_Error with To_String ("HEAD " & Key & ": no Content-Length"); end if;
         return Value;
      end;

   function Exists (Where : Bucket; Key : Str) return Boolean is
      Answer : Http.Client_Response;
      begin
         Send (Where, "HEAD", Key, Answer);
         Require (Answer, Http.Status (Answer) in 200 | 404);
         return Http.Status (Answer) = 200;
      end;

   ---------------
   -- Presigned --
   ---------------

   function Presigned (Where : Bucket; Method : Str; Key : Str; Media_Type : Str; Lifetime : Positive) return Str
      is (declare
            STAMP   : constant Str := Amz_Date (Now);
            PATH    : constant Str := Path_Of (Where, Key);
            HEADERS : constant Str := "host:" & To_Str (Where.Host) & Unless_Empty (Media_Type, Str'(LF & "content-type:"));
            QUERY   : constant Str :=
              "X-Amz-Algorithm=" & ALGORITHM
              & "&X-Amz-Credential=" & Uri_Encode (To_Str (Where.Access_Key) & "/" & Scope_Of (Where, STAMP))
              & "&X-Amz-Date=" & STAMP
              & "&X-Amz-Expires=" & Image (Long (Lifetime))
              & Unless_Empty (Uri_Encode (To_Str (Where.Session_Token)), "&X-Amz-Security-Token=")
              & "&X-Amz-SignedHeaders=" & Uri_Encode (Signed_Headers (HEADERS));
          begin
            Origin_Of (Where) & PATH & "?" & QUERY & "&X-Amz-Signature="
            & Signed (Where, STAMP, Method, PATH, QUERY, HEADERS, UNSIGNED));

   function Presigned_Get (Where : Bucket; Key : Str; Lifetime : Positive := DEFAULT_LIFETIME) return Str
      is (Presigned (Where, "GET", Key, "", Lifetime));

   function Presigned_Put (Where : Bucket; Key : Str; Media_Type : Str := ""; Lifetime : Positive := DEFAULT_LIFETIME) return Str
      is (Presigned (Where, "PUT", Key, Media_Type, Lifetime));

end;
