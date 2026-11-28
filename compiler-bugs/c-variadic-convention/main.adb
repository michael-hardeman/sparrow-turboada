--  Expected output: "ok". Today: "open failed" (open returns -1). See NOTES.md.
--  C_Variadic_2 is C, with open's first two parameters fixed and its mode
--  the "...": the path, an unconstrained array, is passed as its data, and
--  the call names the variadic function type.  Not known as a convention,
--  it was taken as Ada: open was given the string's bounds too, and failed.
with Text_IO;
with Interfaces.C; use Interfaces.C;
procedure Main is
   type Str is array (Positive range <>) of Character;
   function C_Open (Path : Str; Flags : int; Mode : int) return int
      with Import, Convention => C_Variadic_2, External_Name => "open";
   function C_Close (File : int) return int
      with Import, Convention => C, External_Name => "close";
   NUL  : constant Character := Character'Val (0);
   File : constant int := C_Open ("/dev/null" & NUL, 0, 8#644#);
begin
   if File >= 0 and then C_Close (File) = 0 then
      Text_IO.Put_Line ("ok");
   else
      Text_IO.Put_Line ("open failed");
   end if;
end Main;
