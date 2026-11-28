-- Expected: a clean compile, printing " 100". Got: "'Image' is ambiguous".
with Text_IO;
procedure Main is
   type Long is range -2**63..2**63 - 1;
   function Image (Item : Long)    return String is (Long'Image (Item));
   function Image (Item : Integer) return String is (Integer'Image (Item));
   X : constant Integer := 1000;
begin
   Text_IO.Put_Line (Image (Long (X) - 900));
end;
