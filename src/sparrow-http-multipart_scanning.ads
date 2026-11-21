with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Http.Multipart_Scanning is

  MAX_INDEX : constant Positive := Positive'Last - 8;

  type Part_Head is record
      Name, File_Name, Kind : Span := EMPTY;
    end record;

  type Step_Kind is (Part_Found, Closed, Malformed);

  type Step is record
      Kind    : Step_Kind := Malformed;
      Head    : Span      := EMPTY;
      Content : Span      := EMPTY;
      Next    : Positive  := 1;
    end record;

  function Find      (Text, Pattern : Str)                       return Natural;
  function Parameter (Value, Key : Str)                          return Span;
  function Read_Head (Head : Str)                                return Part_Head;
  function Next_Part (Data, Marker : Str; Position : Positive)   return Step;

end;
