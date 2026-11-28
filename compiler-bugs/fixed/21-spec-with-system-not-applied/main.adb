--  Expected output: "b". P's spec says "with System", and a library unit's context clause applies to its body and
--  subunits (RM 10.1.2). TurboAda counts only the body's own with clauses for an address clause:
--  p.adb:3:35: error: an address clause requires a with clause naming SYSTEM to apply to this compilation unit
--  Writing "with System;" on p.adb as well compiles.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line ((1 => P.Second ("ab")));
end;
