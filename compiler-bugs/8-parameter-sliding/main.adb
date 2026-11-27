--  Expected output: " 10". A slice passed to a constrained array subtype parameter slides to its bounds
--  (RM 6.4.1(10), 4.6(37)); TurboAda raises CONSTRAINT_ERROR instead.
with Ada.Text_IO;

procedure Main is
   type Bytes is array (Positive range <>) of Natural;
   subtype Four is Bytes (1..4);

   function Sum (Item : Four) return Natural is (Item (1) + Item (2) + Item (3) + Item (4));

   DATA : constant Bytes (1..16) := (13 => 1, 14 => 2, 15 => 3, 16 => 4, others => 0);
begin
   Ada.Text_IO.Put_Line (Natural'Image (Sum (DATA (13..16))));
end;
