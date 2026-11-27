-- Expected: a compile error at p-api.ads:1. P.Hidden is a private child, so only a body, or the spec of a private
-- descendant, may name it in a plain with clause (RM 10.1.2(8)); P.Api is a public spec. TurboAda accepts it and
-- prints " 1". The same holds for a public child of P.Hidden. A `with P.Hidden` in this main is rejected, as it
-- should be.
with Text_IO;
with P.Api;
procedure Main is
begin
   Text_IO.Put_Line (Integer'Image (P.Api.VALUE));
end;
