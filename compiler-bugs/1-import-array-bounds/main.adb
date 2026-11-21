--  Expected 0 (RM B.3: an array is passed as a pointer to its first element). A Convention C import receives each
--  unconstrained array's bounds as an extra argument, shifting the ones after it: strncmp compares "abc" with the
--  bounds of "abc". The same happens without pragma Dynamic_Library.
with Text_IO;
with Interfaces.C;
with Strncmp_Dynamic; use Strncmp_Dynamic;
procedure Main is
   Left  : constant Bytes := "abc" & ASCII.NUL;
   Right : constant Bytes := "abd" & ASCII.NUL;
begin
   Text_IO.Put_Line (Interfaces.C.int'Image (Strncmp (Left, Right, 2)));
end Main;
