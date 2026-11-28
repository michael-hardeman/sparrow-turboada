--  Expected output: " 3" then "TRUE". TurboAda rejects both calls: P.Text resolves to the enumeration literal.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line (P.Text (1, 2));
   Text_IO.Put_Line (Boolean'Image (P.Text (1, 2) = " 3"));
end;
