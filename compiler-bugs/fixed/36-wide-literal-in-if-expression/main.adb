--  Expected output: " 4294867296 -100000". A conditional expression that is an operand of "-" takes the
--  operator's type (Long), so its 2 ** 32 is 4294967296. Got: " 4294867296 4294867296": the branch value is
--  cut to 32 bits (0) and nothing is subtracted. A branch of 5 is subtracted; qualifying the conditional,
--  Long'(if ...), gives the right answer.
with Text_IO;
procedure Main is
   type Long is range -2 ** 63 .. 2 ** 63 - 1;
   function Signed (V : Long; High : Boolean) return Long is (V - (if High then 2 ** 32 else 0));
   X : Long := 4_294_867_296;
begin
   Text_IO.Put_Line (Long'Image (Signed (X, False)) & Long'Image (Signed (X, True)));
end;
