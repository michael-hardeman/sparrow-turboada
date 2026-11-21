with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Http.Session_Envelope is

  TOKEN_LENGTH : constant          := 24;
  MAX_INDEX    : constant Positive := Positive'Last - TOKEN_LENGTH - 2;

  procedure Read_Head  (Text : Str; Issued : in out Long; Token : in out Span; Next : in out Positive; Valid : in out Boolean);
  procedure Read_Field (Text : Str; Position : in out Positive; Field : in out Span; Valid : in out Boolean);

end;
