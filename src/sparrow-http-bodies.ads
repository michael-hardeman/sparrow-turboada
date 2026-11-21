with Sparrow.Http.Requests;
with Sparrow.Strings;       use Sparrow.Strings;

package Sparrow.Http.Bodies is

  Body_Error : exception;

  procedure Read            (Request : Requests.Request; Into : in out Str; Last : in out Natural);
  function  Read_All        (Request : Requests.Request; Max_Length : Positive) return Str;
  function  Declared_Length (Request : Requests.Request)                        return Long;

end;
