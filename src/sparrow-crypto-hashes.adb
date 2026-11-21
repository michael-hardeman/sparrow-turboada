with Interfaces.C;
with System;                    use System;
with Sparrow.Crypto.Libcrypto;  use Sparrow.Crypto.Libcrypto;
with Sparrow.Strings;           use Sparrow.Strings;

package body Sparrow.Crypto.Hashes is

  use Interfaces.C;

  function EVP_Digest (Data : Address; Count : size_t; Into : Address; Size : access unsigned; Kind, Engine : Address) return int
    with Import, Convention => C, External_Name => "EVP_Digest";

  ----------
  -- Hash --
  ----------

  function Hash (Algorithm : Digest_Algorithm; Data : Str) return Str is
    Result : aliased Str (1..Digest_Length (Algorithm));
    Size   : aliased unsigned := 0;
    begin
      if EVP_Digest (Start_Of (Data), Data'Length, Result'Address, Size'Access, Digest_Of (Algorithm), Null_Address) /= 1
        or else Size /= Result'Length
      then
        Fail ("EVP_Digest");
      end if;
      return Result;
    end;

end;
