-- Expected output: " 42". A `private with` (RM 10.1.2(4.2)) lets a public child name a private sibling in its
-- private part. TurboAda rejects the clause itself: "PRIVATE may be written only on a child unit".
with Text_IO;
with P.Api;
procedure Main is
   T : P.Api.Thing;
begin
   Text_IO.Put_Line (Integer'Image (P.Api.Get (T)));
end;
