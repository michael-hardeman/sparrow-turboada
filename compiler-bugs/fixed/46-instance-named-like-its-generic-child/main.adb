--  Expected output: " 7". Instead: "'Add' is hidden within its own declaration and denotes nothing here" at P.Add.
--  RM 8.3(16) hides the new Add until the end of its declaration, but P.Add names P's generic child, a different
--  entity, by selection. Naming the instance Add_R compiles and prints " 7".
with P, P.Add, Text_IO;
procedure Main is
   type R is new Integer;
   function Count (From : R) return Natural is (Natural (From));
   procedure Add is new P.Add (R);
   S : P.Set;
begin
   Add (S, 7);
   Text_IO.Put_Line (Natural'Image (S.N));
end Main;
