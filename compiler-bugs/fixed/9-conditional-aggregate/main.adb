--  Expected output: "plain ok" then " 5 6". A positional aggregate as a branch of a conditional expression
--  assigned to a slice takes the slice's bounds (RM 4.3.3(15)); TurboAda raises CONSTRAINT_ERROR.
with Ada.Text_IO;

procedure Main is
   type Bytes is array (Positive range <>) of Natural;
   Into : Bytes (1..8) := (others => 0);
   FLAG : constant Boolean := Into (1) = 0;
begin
   Into (3..4) := (7, 8);
   Ada.Text_IO.Put_Line ("plain ok");
   Into (1..2) := (if FLAG then (5, 6) else (6, 5));
   Ada.Text_IO.Put_Line (Natural'Image (Into (1)) & Natural'Image (Into (2)));
end;
