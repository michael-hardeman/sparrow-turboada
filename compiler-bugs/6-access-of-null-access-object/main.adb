--  Expected "null". Ptr'Access, where Ptr is an aliased object of an access type, checks Ptr's value and raises
--  CONSTRAINT_ERROR when it is null, as if the prefix were dereferenced.
with Text_IO;
procedure Main is
   type Int_Access is access Integer;
   procedure Fill (Into : access Int_Access) is
   begin
      Text_IO.Put_Line (if Into.all = null then "null" else "set");
   end Fill;
   Ptr : aliased Int_Access;
   begin
      Fill (Ptr'Access);
   end Main;
