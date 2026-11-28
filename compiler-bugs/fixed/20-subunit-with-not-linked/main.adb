--  Expected output: "from the subunit". `ta -P t.gpr` compiles every unit, but the link leaves out Text_IO,
--  which only the subunit P.Hello names in a with clause: undefined reference to `text_io__put_line_...'.
--  A with of Text_IO in the main (or in P's body) links.
with P;
procedure Main is
begin
   P.Hello;
end;
