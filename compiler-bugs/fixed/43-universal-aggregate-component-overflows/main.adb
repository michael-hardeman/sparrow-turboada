--  Expected output: " 17179869184" twice; CONSTRAINT_ERROR instead.
--  16 * 2 ** 30 is universal, and a Long component's value in an aggregate,
--  given by a box from the default or written: lowered as a Long with its
--  operands at Integer's width, it raised CONSTRAINT_ERROR.
with Text_IO;
procedure Main is
   type Long is range -2**63 .. 2**63 - 1;
   subtype Body_Size is Long range 0 .. 2 ** 62;
   type Limits is record
      Max : Body_Size := 16 * 2 ** 30;
   end record;
   Defaulted : constant Limits := (others => <>);
   Written   : constant Limits := (Max => 16 * 2 ** 30);
begin
   Text_IO.Put_Line (Long'Image (Defaulted.Max));
   Text_IO.Put_Line (Long'Image (Written.Max));
end Main;
