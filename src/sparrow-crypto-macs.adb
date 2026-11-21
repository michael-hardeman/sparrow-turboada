with Interfaces.C;
with System;                   use System;
with Sparrow.Crypto.Hashes;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with Sparrow.Strings;          use Sparrow.Strings;

package body Sparrow.Crypto.Macs is

  use Interfaces.C;

  function C_Hmac (Kind : Address; Key : Address; Key_Length : int; Data : Address; Count : size_t; Into : Address;
                   Size : access unsigned) return Address
    with Import, Convention => C, External_Name => "HMAC";

  ----------
  -- Hmac --
  ----------

  function Kept (Algorithm : Digest_Algorithm; Secret : Str) return Str is
    (if Secret'Length > MAX_SECRET then Hashes.Hash (Algorithm, Secret) else Secret);

  function Hmac (Algorithm : Digest_Algorithm; Secret : Str; Data : Str) return Str is
    KEY    : constant Str := Kept (Algorithm, Secret);
    Result : aliased Str (1..Digest_Length (Algorithm));
    Size   : aliased unsigned := 0;
    begin
      if C_Hmac (Digest_Of (Algorithm), Start_Of (KEY), int (KEY'Length), Start_Of (Data), Data'Length, Result'Address,
                 Size'Access) = Null_Address
        or else Size /= Result'Length
      then
        Fail ("HMAC");
      end if;
      return Result;
    end;

  function Hmac (Key : Hmac_Key; Data : Str) return Str is (Hmac (Key.Algorithm, Key.Secret (1..Key.Length), Data));

  function To_Hmac_Key (Algorithm : Digest_Algorithm; Secret : Str) return Hmac_Key is
    (declare
       KEY : constant Str := Kept (Algorithm, Secret);
     begin
       (Algorithm => Algorithm, Length => KEY'Length, Secret => Head (KEY, MAX_SECRET, NUL)));

end;
