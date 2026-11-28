--  Expected output: " 5" then " 6", from `ta -P t.gpr` then obj/main. Instead the link of main.ll fails:
--  "use of undefined value '@__prot.q__box.entries'" (single-file `ta -w main.adb` works).
with Q, Text_IO;
procedure Main is
   N : Positive := 3;
   A : Q.Box_Array_Access := new Q.Box_Array (1 .. N);
   B : Q.Box_Access := new Q.Box;
   V : Integer;
begin
   A (2).Put (5); A (2).Take (V); Text_IO.Put_Line (Integer'Image (V));
   B.Put (6); B.Take (V); Text_IO.Put_Line (Integer'Image (V));
end Main;
