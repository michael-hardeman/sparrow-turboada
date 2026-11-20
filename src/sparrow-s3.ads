--  Objects in Amazon S3 and the stores that speak its protocol (MinIO, Cloudflare R2, Backblaze B2, Garage,
--  Ceph): put, get, delete, and presigned URLs that let a browser upload or download directly.
--
--     Uploads : constant S3.Bucket := S3.Bucket_From_Environment ("uploads");
--     ...
--     S3.Put (Uploads, "avatars/" & User & ".png", Image, Media_Type => "image/png");
--     Response.Redirect (S3.Presigned_Get (Uploads, "avatars/" & User & ".png", Lifetime => 300));
--
--  Requests are signed with AWS Signature Version 4 (Sparrow.S3.Signatures) and made with sparrow_client, so
--  every call blocks: run handlers that use a bucket on workers.
with Sparrow.Client;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.S3 is

   --  The store refused a request: the message is its error code and message ("NoSuchKey: The specified key
   --  does not exist."). Client.Request_Error when there was no answer at all.
   S3_Error : exception;

   type Bucket is private;

   --  Endpoint: the store's base URL ("https://s3.eu-west-1.amazonaws.com", "http://localhost:9000"). On
   --  amazonaws.com the bucket goes in the host name (virtual-hosted style); elsewhere in the path, as other
   --  stores expect. Session_Token: for temporary credentials, "" otherwise.
   function Bucket_At
     (Endpoint      : Str;
      Region        : Str;
      Name          : Str;
      Access_Key    : Str;
      Secret_Key    : Str;
      Session_Token : Str := "";
      Using         : Client.Settings := Client.Default_Settings) return Bucket;

   --  The same from AWS's variables: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN, AWS_REGION
   --  (else us-east-1), and AWS_ENDPOINT_URL_S3 or AWS_ENDPOINT_URL (else AWS in that region).
   --  Constraint_Error when the keys are missing.
   function Bucket_From_Environment (Name : Str) return Bucket;

   --  Store Content under Key, replacing what was there.
   procedure Put
     (Where      : Bucket;
      Key        : Str;
      Content    : Str;
      Media_Type : Str := "application/octet-stream");

   --  The object under Key: S3_Error ("NoSuchKey: ...") when there is none.
   function Get (Where : Bucket; Key : Str) return Str;

   function Exists (Where : Bucket; Key : Str) return Boolean;

   --  The size in bytes of the object under Key, or -1 when there is none (one HEAD request, as Exists).
   function Size (Where : Bucket; Key : Str) return Long;

   --  Delete Key; deleting what is not there is not an error.
   procedure Delete (Where : Bucket; Key : Str);

   --  A URL that lets whoever holds it GET Key, or PUT it, for Lifetime seconds (at most a week), without the
   --  keys. For a PUT URL, the uploader must send exactly Media_Type as Content-Type.
   function Presigned_Get (Where : Bucket; Key : Str; Lifetime : Positive := 900) return Str;
   function Presigned_Put
     (Where : Bucket; Key : Str; Media_Type : Str := ""; Lifetime : Positive := 900) return Str;

private

   use Strings;

   type Bucket is record
      Scheme        : Str_Unbound;   --  "https://"
      Host          : Str_Unbound;   --  with the port when it is not the scheme's, and the bucket when virtual
      Base_Path     : Str_Unbound;   --  "/bucket" in path style, "" otherwise
      Region        : Str_Unbound;
      Access_Key    : Str_Unbound;
      Secret_Key    : Str_Unbound;
      Session_Token : Str_Unbound;
      Using         : Client.Settings;
   end record;

end Sparrow.S3;
