-- Expected output: " 0"
with P;
with Text_IO;
procedure Main is
  package C is new P.Counted;
begin
  Text_IO.Put_Line (Natural'Image (C.Count));
end Main;
