--  Expected output: "function [hello]", "protected [hello]", "done". A container element iterator over a
--  protected function's result must iterate it like any other function's result. Got: the loop over P.Get runs
--  zero times ("function [hello]", "done") or raises CONSTRAINT_ERROR, from run to run; copying P.Get into an
--  object first iterates fine.
with Ada.Containers.Indefinite_Vectors;
with Text_IO;
procedure Main is
   package Lists is new Ada.Containers.Indefinite_Vectors (Positive, String);
   protected P is
      function Get return Lists.Vector;
   end;
   protected body P is
      function Get return Lists.Vector is
      begin
         return V : Lists.Vector do
            V.Append ("hello");
         end return;
      end;
   end;
   function F return Lists.Vector is (P.Get);
begin
   for T of F loop Text_IO.Put_Line ("function [" & T & "]"); end loop;
   for T of P.Get loop Text_IO.Put_Line ("protected [" & T & "]"); end loop;
   Text_IO.Put_Line ("done");
end;
