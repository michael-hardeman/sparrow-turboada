--  Expected output: " 10". "ab" & LF, with LF a Char, is of either of Char's string types, Str and Str_UTF8; as a
--  branch of a conditional that is an operand of Str's "&", it is a Str. TurboAda read the branch before its context,
--  took it for a String, and refused LF: "an operand of "&" must be of the array type or of its component type".
--  Qualifying the literal, Str'("ab") & LF, compiles.
with Text_IO;
procedure Main is
   type Char is (NUL, 'a', 'b', 'c', 'x');
   type Str is array (Positive range <>) of Char;
   type Str_UTF8 is new Str;
   LF : constant Char := 'x';
   function Line (Head : Str; Flag : Boolean) return Str
      is (Head & LF & (if Flag then "" else "ab" & LF) & "cc" & LF);
begin
   Text_IO.Put_Line (Integer'Image (Line ("abc", False)'Length));
end Main;
