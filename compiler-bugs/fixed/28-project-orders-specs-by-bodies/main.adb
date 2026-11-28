--  Expected output: "hello from Q after P", from `ta -P t.gpr` (then obj/main). Q's spec withs P; P's body withs Q.
--  That is no cycle: Q's spec needs only P's spec (RM 10.2). A project build orders each with by the unit's body
--  source, so it sees p.adb -> q.adb -> p.adb and stops:
--  ta: error: the sources around 'p.adb' depend on each other in a cycle, which a library that records one
--  compilation time per unit cannot order
--  A one-file build (`ta main.adb -o main`) compiles and runs it.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line (P.Greeting);
end;
