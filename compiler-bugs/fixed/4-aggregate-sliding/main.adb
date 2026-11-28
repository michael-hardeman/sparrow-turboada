--  Expected "world". An array component of a record aggregate is not slid to the component's bounds
--  (RM 4.3.1, 4.6): CONSTRAINT_ERROR when the value's first index is not 1.
with Text_IO;
procedure Main is
   type R (L : Natural) is record
      S : String (1 .. L);
      N : Integer;
   end record;
   function Make (X : String) return R is ((L => X'Length, S => X, N => 0));
   Src : constant String := "hello world";
   V : constant R := Make (Src (7 .. 11));
begin
   Text_IO.Put_Line (V.S);
end Main;
