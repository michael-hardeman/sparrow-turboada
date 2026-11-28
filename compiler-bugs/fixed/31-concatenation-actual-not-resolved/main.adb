--  Expected output: " 2" twice. Size's formal is a Str, so "h" & Hi is Str's "&" (RM 8.6: the expected type
--  resolves the operator). As a declaration's initial value it compiles; as an actual parameter it does not:
--  main.adb:14:46: error: actual parameter is not of the type of formal 'Source'
--  main.adb:14:48: error: an operand of "&" must be of the array type or of its component type
--  Str'("h") & Hi compiles in both places.
with Text_IO;
procedure Main is
   type Char is ('a', 'h', 'x', Hi);
   type Str  is array (Positive range <>) of Char;
   function Size (Source : Str) return Natural is (Source'Length);
   X : constant Str := "h" & Hi;
begin
   Text_IO.Put_Line (Natural'Image (X'Length));
   Text_IO.Put_Line (Natural'Image (Size ("h" & Hi)));
end;
