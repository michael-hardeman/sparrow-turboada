with Sparrow.Client;
with Sparrow.Strings; use Sparrow.Strings;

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
                      Using         : Client.Settings := Client.DEFAULT_SETTINGS) return Bucket;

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
      Using         : Client.Settings;
    end record;

end;
