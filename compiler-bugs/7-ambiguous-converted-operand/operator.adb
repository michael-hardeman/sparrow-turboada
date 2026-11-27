-- Expected: a clean compile, printing " 2". Got: "'Image' is ambiguous". The same as main.adb without a conversion
-- or a literal: any operator call as the operand (here X + X, both Long objects) is enough.
with Text_IO;
procedure Operator is
   type Long is range -2**63..2**63 - 1;
   function Image (Item : Long)    return String is (Long'Image (Item));
   function Image (Item : Integer) return String is (Integer'Image (Item));
   X : constant Long := 1;
begin
   Text_IO.Put_Line (Image (X + X));
end;
