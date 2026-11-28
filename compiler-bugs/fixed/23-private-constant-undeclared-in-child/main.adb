--  Expected output: " 3", from `ta -P t.gpr` (then obj/main). A child body reads NONE, a constant of a composite
--  type in its parent's private part. P.C's module refers to it without declaring it, and the build stops:
--  ta: error: IR parse (obj/p-c.ll): ... error: use of undefined value '@p__none'
--  Declaring NONE in P's visible part, or leaving "with P;" off this main, builds; a one-file build is fine too.
with Text_IO;
with P;
with P.C;
procedure Main is
begin
   Text_IO.Put_Line (Integer'Image (P.C.Sum));
end;
