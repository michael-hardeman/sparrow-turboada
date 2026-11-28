--  Expected output: " 304" then " 302".
--  "1;" & (1..300 => 'e') is of every string type, and with CRLF it is
--  CRLF's.  Read without context it was refused ("catenation of components
--  requires a one-dimensional array context"), or taken for a String the
--  formal Item, a Str, did not accept.
with Text_IO;
procedure Main is
   type Char is (NUL, 'a', 'b', 'e', ';', '1');
   type Str is array (Positive range <>) of Char;
   CRLF : constant Str := "ab";
   function Decoded (Item : Str) return Natural is (Item'Length);
begin
   Text_IO.Put_Line (Natural'Image (Decoded ("1;" & (1..300 => 'e') & CRLF)));
   Text_IO.Put_Line (Natural'Image (Decoded ("1;" & (1..300 => 'e'))));
end Main;
