with Text_IO;
package body P is
   package body Inner is
      function Twice (X : Integer) return Integer is (2 * X);
   end Inner;
   procedure Greet is
   begin
      Text_IO.Put_Line ("parent body reached");
   end Greet;
end P;
