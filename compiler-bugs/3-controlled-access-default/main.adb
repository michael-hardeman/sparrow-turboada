--  Expected 3. The default expression of Items (an allocator using the discriminant) is not evaluated in a
--  Limited_Controlled extension with discriminants; Items is garbage and the program crashes.
with Text_IO;
with P; use P;
procedure Main is
   function N return Index is (3);
   D : Doc (N, 20);
begin
   Set (D);
   Text_IO.Put_Line (Integer'Image (Get (D)));
end Main;
