with Text_IO;
with G;
package body H is
   W : G.Group (Capacity => 1024);
   type Flag_Array is array (1 .. 64) of Boolean;
   Flags : Flag_Array := (others => True);
   procedure Show is begin
      Text_IO.Put_Line (Natural'Image (W.List.Count));
   end Show;
end H;
