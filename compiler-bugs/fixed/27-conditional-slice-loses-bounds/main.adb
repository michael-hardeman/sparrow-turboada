--  Expected output:
--   6 [secret]
--  constant 6
--  else-slice 6
--  A conditional expression whose chosen branch is a slice, Plain (1..Last), can take the whole array instead:
--   8 [secret..]          (passed straight to a String parameter, other branch a literal)
--  constant 6             (right: declared as a constant, other branch a literal)
--  else-slice 8           (other branch the whole object, even declared as a constant)
with Text_IO;
procedure Main is
   Plain : String (1..8) := "secret..";
   Last  : Natural := 6;
   Valid : Boolean := True;
   KEPT  : constant String := (if Valid then Plain (1..Last) else "invalid");
   SAME  : constant String := (if Last = 0 then Plain else Plain (1..Last));
   procedure Show (Text : String) is
   begin
      Text_IO.Put_Line (Integer'Image (Text'Length) & " [" & Text & "]");
   end;
begin
   Show ((if Valid then Plain (1..Last) else "invalid"));
   Text_IO.Put_Line ("constant" & Integer'Image (KEPT'Length));
   Text_IO.Put_Line ("else-slice" & Integer'Image (SAME'Length));
end;
