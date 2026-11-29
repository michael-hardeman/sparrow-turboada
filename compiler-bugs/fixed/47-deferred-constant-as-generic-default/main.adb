-- Expected: refused, "p.ads:5:21: error: the deferred constant 'NONE' cannot be named here before its full
-- declaration" (7.4.3). It reached the code generator instead: a spec loaded through a with clause was never
-- checked for legality.
with P;
with Text_IO;
procedure Main is
  package C is new P.Counted;
begin
  Text_IO.Put_Line (Natural'Image (C.Count));
end Main;
