with Text_IO;
package body P.C is
   procedure Run is
   begin
      Text_IO.Put_Line (Integer'Image (Inner.Twice (4)));
   end Run;
end P.C;
