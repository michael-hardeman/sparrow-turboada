with Interfaces.C;
with System;                    use System;
with Sparrow.Crypto.Libcrypto;  use Sparrow.Crypto.Libcrypto;
with Sparrow.Crypto.Public_Keys;
with Sparrow.Strings;           use Sparrow.Strings;

package body Sparrow.Crypto.Signatures is

  use Interfaces.C;

  EVP_PKEY_ED25519 : constant := 1087;

  function  EVP_PKEY_new_raw_private_key (Kind : int; Engine : Address; Key : Address; Length : size_t) return Address
    with Import, Convention => C, External_Name => "EVP_PKEY_new_raw_private_key";
  function  EVP_PKEY_get_raw_public_key  (Key : Address; Into : Address; Length : access size_t)       return int
    with Import, Convention => C, External_Name => "EVP_PKEY_get_raw_public_key";
  procedure EVP_PKEY_free                (Key : Address)
    with Import, Convention => C, External_Name => "EVP_PKEY_free";

  -------------
  -- Ed25519 --
  -------------

  function Public_Of (Key : Private_Key) return Public_Key is
    PAIR   : constant Address := EVP_PKEY_new_raw_private_key (EVP_PKEY_ED25519, Null_Address, Key'Address, Key'Length);
    Result : aliased Public_Key;
    Length : aliased size_t := Result'Length;
    begin
      if PAIR = Null_Address then Fail ("EVP_PKEY_new_raw_private_key"); end if;
      if EVP_PKEY_get_raw_public_key (PAIR, Result'Address, Length'Access) /= 1 or else Length /= Result'Length then
        EVP_PKEY_free (PAIR);
        Fail ("EVP_PKEY_get_raw_public_key");
      end if;
      EVP_PKEY_free (PAIR);
      return Result;
    end;

  function Sign   (Key : Private_Key; Message : Str)      return Signature is
    (Public_Keys.Sign (Public_Keys.Ed25519_Private (Key), Message));
  function Verify (Key : Public_Key; Message, Signed : Str) return Boolean  is
    (Public_Keys.Verify (Public_Keys.Ed25519_Key (Key), Message, Signed));

end;
