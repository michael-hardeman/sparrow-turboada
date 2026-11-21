with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package Sparrow.S3.Signatures is

  function Uri_Encode     (Text : Str; Keep_Slash : Boolean := False) return Str;
  function Amz_Date       (Time : Times.Unix_Seconds)                 return Str;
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
