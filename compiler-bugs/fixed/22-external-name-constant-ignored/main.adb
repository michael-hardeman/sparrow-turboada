--  Expected output: " 3". External_Name may be any static string expression (RM B.1), and a constant String
--  initialized with a literal is static (RM 4.9). TurboAda ignores a named constant there and links the Ada name:
--  undefined reference to `_ada_main__c_abs'. Writing the literal "abs" links.
with Text_IO;
with Names;
procedure Main is
   function C_Abs (Value : Integer) return Integer with Import, Convention => C, External_Name => Names.ABS_FUNCTION;
begin
   Text_IO.Put_Line (Integer'Image (C_Abs (-3)));
end;
