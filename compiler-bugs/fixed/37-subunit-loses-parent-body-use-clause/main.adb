--  Expected output: " 8", from `ta -P t.gpr` (then obj/main). A subunit is compiled in the context of its parent
--  body (RM 10.1.3(6)), so P's `use Interfaces` makes Unsigned_8 visible in P.Q. The project build compiles p-q.adb
--  with P's body loaded but its use clauses taken back: "undefined identifier 'Unsigned_8'". `ta main.adb` works.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line (Integer'Image (P.Get));
end Main;
