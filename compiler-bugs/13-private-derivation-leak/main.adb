--  Expected output: "TRUE". TurboAda calls P.Is_Null ambiguous: the private full view's inherited W.Is_Null leaks.
with Text_IO;
with P;
procedure Main is
   F : constant P.Field := P.Make (-1);
begin
   Text_IO.Put_Line (Boolean'Image (P.Is_Null (F)));
end;
