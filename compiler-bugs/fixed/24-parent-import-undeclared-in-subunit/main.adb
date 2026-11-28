--  Expected output: " 3", from `ta -P t.gpr` (then obj/main). P's body imports C's abs as C_Abs, and its subunit
--  P.Magnitude calls it. The subunit's module refers to the import without declaring it:
--  ta: error: IR parse (obj/p-magnitude.ll): ... error: use of undefined value '@abs'
--  Declaring the import in the subunit instead builds.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line (Integer'Image (P.Magnitude (-3)));
end;
