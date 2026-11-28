with Sparrow.Http;

package Sparrow.S3 is

   S3_Error : exception;

   DEFAULT_LIFETIME : constant := 900;

   type Bucket is private;

   function Bucket_At (Endpoint      : Str;
                       Region        : Str;
                       Name          : Str;
                       Access_Key    : Str;
                       Secret_Key    : Str;
                       Session_Token : Str             := "";
                       Using         : Http.Client_Settings := Http.DEFAULT_CLIENT_SETTINGS) return Bucket;

   function Bucket_From_Environment (Name : Str) return Bucket;

   -------------
   -- Objects --
   -------------

   procedure Put    (Where : Bucket; Key : Str; Content : Str; Media_Type : Str := "application/octet-stream");
   procedure Delete (Where : Bucket; Key : Str);
   function  Get    (Where : Bucket; Key : Str) return Str;
   function  Exists (Where : Bucket; Key : Str) return Boolean;
   function  Size   (Where : Bucket; Key : Str) return Long;

   function Presigned_Get (Where : Bucket; Key : Str; Lifetime : Positive := DEFAULT_LIFETIME)                    return Str;
   function Presigned_Put (Where : Bucket; Key : Str; Media_Type : Str := ""; Lifetime : Positive := DEFAULT_LIFETIME) return Str;

private

   type Bucket is record
         Scheme        : Str_Unbound;
         Host          : Str_Unbound;
         Base_Path     : Str_Unbound;
         Region        : Str_Unbound;
         Access_Key    : Str_Unbound;
         Secret_Key    : Str_Unbound;
         Session_Token : Str_Unbound;
         Using         : Http.Client_Settings;
      end record;

   -- AWS Signature Version 4.
   package Signatures is

      function Uri_Encode     (Text : Str; Keep_Slash : Boolean := False) return Str is (Percent_Encode (Text, Keep_Slash));
      function Amz_Date       (Time : Sparrow.Unix_Seconds)                 return Str;
      function Payload_Hash   (Content : Str)                             return Str;
      function Signed_Headers (Headers : Str)                             return Str;
      function Scope          (Stamp : Str; Region : Str; Service : Str)  return Str;

      function Canonical_Request (Method       : Str;
                                  Path         : Str;
                                  Query        : Str;
                                  Headers      : Str;
                                  Payload_Hash : Str) return Str;

      function Signature (Secret_Key : Str;
                          Region     : Str;
                          Service    : Str;
                          Stamp      : Str;
                          Canonical  : Str) return Str;

   end;

end;
