with GNAT.OS_Lib;
with Interfaces.C; use Interfaces.C;
with Interfaces.C.Strings;
with System;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Crypto is

   function CRYPTO_memcmp (Left, Right : System.Address; Length : size_t) return int
      with Import, Convention => C, External_Name => "CRYPTO_memcmp";

   function Constant_Time_Equal (Left, Right : Str) return Boolean is
     (Left'Length = Right'Length
      and then (Left'Length = 0
                or else CRYPTO_memcmp (Left (Left'First)'Address, Right (Right'First)'Address,
                                       size_t (Left'Length)) = 0));

   function To_Hex (Data : Str) return Str is
      Hex_Digits : constant Str (1 .. 16) := "0123456789abcdef";
      Result     : Str (1 .. 2 * Data'Length);
   begin
      for Offset in 0 .. Data'Length - 1 loop
         Result (2 * Offset + 1) := Hex_Digits (Char'Pos (Data (Data'First + Offset)) / 16 + 1);
         Result (2 * Offset + 2) := Hex_Digits (Char'Pos (Data (Data'First + Offset)) mod 16 + 1);
      end loop;
      return Result;
   end To_Hex;

   function OpenSSL_version_num return unsigned_long
      with Import, Convention => C, External_Name => "OpenSSL_version_num";
   function OpenSSL_version (Kind : int) return Interfaces.C.Strings.chars_ptr
      with Import, Convention => C, External_Name => "OpenSSL_version";

begin
   declare
      Problem : constant Str :=
        Version_Problem (Long (OpenSSL_version_num), Interfaces.C.Strings.Value (OpenSSL_version (0)));
      Line    : constant Str := "sparrow: " & Problem & LF;
      Written : Integer;
   begin
      if Problem /= "" then
         Written := GNAT.OS_Lib.Write (GNAT.OS_Lib.Standerr, Line'Address, Line'Length);
         GNAT.OS_Lib.OS_Exit (1);
      end if;
   end;
end Sparrow.Crypto;
