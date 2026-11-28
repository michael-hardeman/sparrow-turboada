--  Expected output: "x 0". P's body says "use Q", which applies only inside that body (RM 8.4).
--  TurboAda also applies it here, so Q.Parameter (a type) hides the use-visible function P.Parameter:
--  main.adb:8:25: error: 'Parameter' is declared at line 2 but is hidden at this point
with Ada.Text_IO;
with P; use P;
procedure Main is
begin
   Ada.Text_IO.Put_Line (Parameter ("x"));
end;
