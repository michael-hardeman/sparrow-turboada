with Sparrow.Encoding;      use Sparrow.Encoding;
with Sparrow.Http.Requests;
with Sparrow.Strings;       use Sparrow.Strings;

package Sparrow.Http.Route_Patterns is

  MAX_CAPTURES : constant          := Requests.MAX_PARAMETERS;
  MAX_INDEX    : constant Positive := Positive'Last - 2;

  type Problem is (None, No_Leading_Slash, Bad_Capture_Name, Star_Not_Last, Too_Many_Captures, Repeated_Name);

  type Capture is record
      Name  : Span := EMPTY;
      Value : Span := EMPTY;
    end record;

  type Capture_List is array (1..MAX_CAPTURES) of Capture;

  function  Check         (Pattern : Str)       return Problem;
  function  Matches       (Pattern, Path : Str) return Boolean;
  procedure Find_Captures (Pattern, Path : Str; Captures : in out Capture_List; Count : in out Natural);

end;
