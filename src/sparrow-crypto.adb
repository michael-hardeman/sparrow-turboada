with Interfaces.C;
with System;
with Sparrow.OS;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Crypto is

  use Interfaces.C;

  HEX_DIGITS : constant Str (1..16) := "0123456789abcdef";

  function CRYPTO_memcmp       (Left, Right : System.Address; Length : size_t) return int
    with Import, Convention => C, External_Name => "CRYPTO_memcmp";
  function OpenSSL_version_num                                                 return unsigned_long
    with Import, Convention => C, External_Name => "OpenSSL_version_num";
  function OpenSSL_version     (Kind : int)                                    return System.Address
    with Import, Convention => C, External_Name => "OpenSSL_version";

  -------------
  -- Digests --
  -------------

  function Constant_Time_Equal (Left, Right : Str) return Boolean is
    (Left'Length = Right'Length
       and then (Left'Length = 0
                 or else CRYPTO_memcmp (Left (Left'First)'Address, Right (Right'First)'Address, size_t (Left'Length)) = 0));

  function To_Hex (Data : Str) return Str is
    (Str'(for Place in 1..2 * Data'Length =>
            (declare
               BYTE : constant Natural := Char'Pos (Data (Data'First + (Place - 1) / 2));
             begin
               HEX_DIGITS ((if Place mod 2 = 1 then BYTE / 16 else BYTE mod 16) + 1))));

  begin
    declare
      PROBLEM : constant Str := Version_Problem (Long (OpenSSL_version_num), From_C (OpenSSL_version (0)));
    begin
      if PROBLEM /= "" then
        OS.Write_Error ("sparrow: " & PROBLEM & LF);
        OS.Quit (1);
      end if;
    end;
end;
