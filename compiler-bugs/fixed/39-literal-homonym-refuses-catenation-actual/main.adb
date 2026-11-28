--  Expected output: " 7". P declares the enumeration literal Get and the procedure Get; a call with arguments can
--  only be the procedure, whose Headers formal (a Str) then gives "a:" & LF & "b" its type (RM 8.6). TurboAda read
--  the actual before the call, took it for a String, dropped the procedure, and refused the literal: "'Get' is an
--  enumeration literal; it takes no arguments". Qualified, Str'("a:") & LF & "b", it compiles.
with Text_IO;
with P; use P;
procedure Main is
   N : Natural;
begin
   Get ("abc", N, Headers => "a:" & LF & "b");
   Text_IO.Put_Line (Natural'Image (N));
end Main;
