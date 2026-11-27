--  Expected output: "length 0", then "length 4 wxyz". In a Limited_Controlled extension with a discriminant-sized
--  array, a component after the array, the array's default value and the object's size are laid out as if the
--  parent part were absent: Length overlaps the array's last 4 bytes, the default is written 4 bytes early, and
--  an allocated object is 4 bytes short. TurboAda prints a garbage length or raises CONSTRAINT_ERROR.
with Ada.Text_IO;
with Ada.Finalization;

procedure Main is
   type Doc (Capacity : Positive) is new Ada.Finalization.Limited_Controlled with record
         Text   : String (1..Capacity);
         Length : Natural := 0;
      end record;

   procedure Fill (This : in out Doc; Content : String) is
      begin
         Ada.Text_IO.Put_Line ("length" & Natural'Image (This.Length));
         for Symbol of Content loop
            This.Length             := This.Length + 1;
            This.Text (This.Length) := Symbol;
         end loop;
         Ada.Text_IO.Put_Line ("length" & Natural'Image (This.Length) & " " & This.Text (1..This.Length));
      end;

   procedure Run (Capacity : Positive) is
      D : Doc (Capacity);
      begin
         Fill (D, "wxyz");
      end;
begin
   Run (5);
end;
