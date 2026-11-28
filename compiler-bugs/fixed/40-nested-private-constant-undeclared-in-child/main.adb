--  Expected output: " 3", from `ta -P t.gpr` (then obj/main). Like bug 23, with the constant in a package nested in
--  P's private part: P.C's body reads Inner.NONE, and P.C's module refers to it without declaring it:
--  ta: error: IR parse (obj/p-c.ll): ... error: use of undefined value '@p__inner__none'
--  Sparrow.IO.NO_ERROR, read by Sparrow.Http, has this shape.
with Text_IO;
with P;
with P.C;
procedure Main is
begin
   Text_IO.Put_Line (Integer'Image (P.C.Sum));
end;
