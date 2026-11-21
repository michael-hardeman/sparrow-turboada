with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Strings;        use Sparrow.Strings;

package Sparrow.Http.Compression is

  MINIMUM_LENGTH : constant := 1024;

  function  Accepts_Gzip (Accept_Encoding : Str) return Boolean;
  function  Compressible (Media_Type : Str)      return Boolean;
  procedure Apply        (Request : Requests.Request; Response : in out Responses.Response);

end;
