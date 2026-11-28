with Ada.Text_IO;

package body P is

   procedure Greet is
      begin
         Ada.Text_IO.Put_Line ("parent body reached");
      end;

end;
