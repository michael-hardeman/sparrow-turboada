with Sparrow.Encoding;
with Sparrow.OS;
with Sparrow.S3.Signatures; use Sparrow.S3.Signatures;
with Sparrow.Strings;       use Sparrow.Strings;
with Sparrow.Times;

package body Sparrow.S3 is

  SERVICE   : constant Str := "s3";
  UNSIGNED  : constant Str := "UNSIGNED-PAYLOAD";
  ALGORITHM : constant Str := "AWS4-HMAC-SHA256";
  OCTETS    : constant Str := "application/octet-stream";

  function Now return Times.Unix_Seconds is (Times.Unix_Seconds (OS.Unix_Seconds));

  function Ends_With (Text, Suffix : Str) return Boolean is
    (Text'Length >= Suffix'Length and then Text (Text'Last - Suffix'Length + 1..Text'Last) = Suffix);

  function Unless_Empty (Text, Prefix : Str; Suffix : Str := "") return Str is
    (if Text = "" then "" else Prefix & Text & Suffix);

  -------------
  -- Buckets --
  -------------

  function Bucket_At (Endpoint      : Str;
                      Region        : Str;
                      Name          : Str;
                      Access_Key    : Str;
                      Secret_Key    : Str;
                      Session_Token : Str             := "";
                      Using         : Client.Settings := Client.DEFAULT_SETTINGS) return Bucket is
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

  function Bucket_From_Environment (Name : Str) return Bucket is
    (declare
       REGION   : constant Str := OS.Variable ("AWS_REGION", "us-east-1");
       ENDPOINT : constant Str :=
         OS.Variable ("AWS_ENDPOINT_URL_S3", OS.Variable ("AWS_ENDPOINT_URL", "https://s3." & REGION & ".amazonaws.com"));
     begin
       Bucket_At (ENDPOINT, REGION, Name, OS.Variable ("AWS_ACCESS_KEY_ID", ""), OS.Variable ("AWS_SECRET_ACCESS_KEY", ""),
                  Session_Token => OS.Variable ("AWS_SESSION_TOKEN", "")));

  --------------
  -- Requests --
  --------------

  function Origin_Of (Where : Bucket)              return Str is (To_Str (Where.Scheme) & To_Str (Where.Host));
  function Scope_Of  (Where : Bucket; Stamp : Str) return Str is (Scope (Stamp, To_Str (Where.Region), SERVICE));
  function Path_Of   (Where : Bucket; Key : Str)   return Str is
    (To_Str (Where.Base_Path) & "/" & Uri_Encode (Key, Keep_Slash => True));

  function Signed (Where : Bucket; Stamp, Method, Path, Query, Headers, Hash : Str) return Str is
    (Signature (To_Str (Where.Secret_Key), To_Str (Where.Region), SERVICE, Stamp,
                Canonical_Request (Method, Path, Query, Headers, Hash)));

  function Error_Of (Answer : Client.Response) return Str is
    (declare
       CONTENT : constant Str := Client.Content (Answer);

       function Element (Name : Str) return Str is
         (declare
            FIRST : constant Natural := Index (CONTENT, "<" & Name & ">");
            LAST  : constant Natural := Index (CONTENT, "</" & Name & ">");
          begin
            (if FIRST = 0 or else LAST < FIRST then "" else Str'(CONTENT (FIRST + Name'Length + 2..LAST - 1))));

       CODE : constant Str := Element ("Code");
     begin
       (if CODE = "" then "HTTP " & Image (Client.Status (Answer)) else CODE & ": " & Element ("Message")));

  procedure Require (Answer : Client.Response; Accepted : Boolean) is
    begin
      if not Accepted then raise S3_Error with To_String (Error_Of (Answer)); end if;
    end;

  procedure Send (Where      : Bucket;
                  Method     : Str;
                  Key        : Str;
                  Answer     : in out Client.Response;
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
      Client.Send (Method, Origin_Of (Where) & PATH, Answer,
                   Content    => Content,
                   Media_Type => (if Media_Type = "" then OCTETS else Media_Type),
                   Headers    => SENT,
                   Using      => Where.Using);
    end;

  -------------
  -- Objects --
  -------------

  procedure Put (Where : Bucket; Key : Str; Content : Str; Media_Type : Str := "application/octet-stream") is
    Answer : Client.Response;
    begin
      Send (Where, "PUT", Key, Answer, Content, Media_Type);
      Require (Answer, Client.Status (Answer) in 200..299);
    end;

  procedure Delete (Where : Bucket; Key : Str) is
    Answer : Client.Response;
    begin
      Send (Where, "DELETE", Key, Answer);
      Require (Answer, Client.Status (Answer) in 200..299);
    end;

  function Get (Where : Bucket; Key : Str) return Str is
    Answer : Client.Response;
    begin
      Send (Where, "GET", Key, Answer);
      Require (Answer, Client.Status (Answer) = 200);
      return Client.Content (Answer);
    end;

  function Size (Where : Bucket; Key : Str) return Long is
    Answer : Client.Response;
    Value  : Long;
    Valid  : Boolean;
    begin
      Send (Where, "HEAD", Key, Answer);
      if Client.Status (Answer) = 404 then return -1; end if;
      Require (Answer, Client.Status (Answer) = 200);
      Encoding.Parse_Decimal (Client.Header (Answer, "Content-Length"), Value, Valid);
      if not Valid or else Value < 0 then raise S3_Error with To_String ("HEAD " & Key & ": no Content-Length"); end if;
      return Value;
    end;

  function Exists (Where : Bucket; Key : Str) return Boolean is
    Answer : Client.Response;
    begin
      Send (Where, "HEAD", Key, Answer);
      Require (Answer, Client.Status (Answer) in 200 | 404);
      return Client.Status (Answer) = 200;
    end;

  ---------------
  -- Presigned --
  ---------------

  function Presigned (Where : Bucket; Method : Str; Key : Str; Media_Type : Str; Lifetime : Positive) return Str is
    (declare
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

  function Presigned_Get (Where : Bucket; Key : Str; Lifetime : Positive := DEFAULT_LIFETIME) return Str is
    (Presigned (Where, "GET", Key, "", Lifetime));

  function Presigned_Put (Where : Bucket; Key : Str; Media_Type : Str := ""; Lifetime : Positive := DEFAULT_LIFETIME) return Str is
    (Presigned (Where, "PUT", Key, Media_Type, Lifetime));

end;
