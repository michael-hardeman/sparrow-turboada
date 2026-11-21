with Sparrow.OS;
with Interfaces.C;
with System;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Crypto is

   use Interfaces.C;   --  here, not in the context clause, which this compiler lets leak to clients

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
   function OpenSSL_version (Kind : int) return System.Address
      with Import, Convention => C, External_Name => "OpenSSL_version";

begin
   declare
      Problem : constant Str :=
        Version_Problem (Long (OpenSSL_version_num), From_C (OpenSSL_version (0)));
      Line    : constant Str := "sparrow: " & Problem & LF;
   begin
      if Problem /= "" then
         OS.Write_Error (Line);
         OS.Quit (1);
      end if;
   end;
end Sparrow.Crypto;
