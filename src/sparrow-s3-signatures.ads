--  AWS Signature Version 4, the signing of S3 requests (and of any other AWS API). Sparrow.S3 uses it; it is
--  public for other AWS services and for checking against AWS's published examples.
--
--  Paths and query strings are given encoded (Uri_Encode); headers as "name:value" lines separated by LF, in any
--  order and case.
with Sparrow.Times;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.S3.Signatures is

   --  RFC 3986 percent-encoding as AWS wants it: every byte but A-Z a-z 0-9 - . _ ~ (and '/' when Keep_Slash).
   function Uri_Encode (Text : Str; Keep_Slash : Boolean := False) return Str;

   --  20130524T000000Z
   function Amz_Date (Time : Times.Unix_Seconds) return Str;

   --  The hex SHA-256 of Content, for the x-amz-content-sha256 header.
   function Payload_Hash (Content : Str) return Str;

   --  "host;range;x-amz-date": the names of Headers, lower case, sorted.
   function Signed_Headers (Headers : Str) return Str;

   function Canonical_Request
     (Method       : Str;
      Path         : Str;    --  encoded, from '/'
      Query        : Str;    --  encoded name=value pairs joined by '&', in any order; "" for none
      Headers      : Str;
      Payload_Hash : Str) return Str;

   --  The hex signature of Canonical (a canonical request) at Stamp (Amz_Date) for Region and Service.
   function Signature
     (Secret_Key : Str;
      Region     : Str;
      Service    : Str;
      Stamp      : Str;
      Canonical  : Str) return Str;

   --  "20130524/us-east-1/s3/aws4_request"
   function Scope (Stamp : Str; Region : Str; Service : Str) return Str;

end Sparrow.S3.Signatures;
