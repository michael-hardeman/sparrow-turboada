--  Expected a few bytes. A discriminant-bounded array that is not the record's last such component is sized at
--  the discriminant subtype's largest value when the discriminant is of a user-defined integer type (4194315 here;
--  with Positive it is right). Large enough bounds raise STORAGE_ERROR on the stack.
with Text_IO;
procedure Main is
   type Count is range 0 .. 2 ** 20;
   subtype Index is Count range 1 .. Count'Last;
   type Arr is array (Index range <>) of Integer;
   type R (N : Index; T : Positive) is record
      A : Arr (1 .. N);
      B : String (1 .. T);
   end record;
   function Get return Index is (3);
   V : R (Get, 3);
begin
   Text_IO.Put_Line (Integer'Image (V'Size / 8));
end Main;
