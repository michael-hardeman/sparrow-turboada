with Ada.Finalization;
with System;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Crypto.Public_Keys is

  type Key_Kind is (None, Rsa, Ec_P256, Ed25519);

  ----------------
  -- Public_Key --
  ----------------

  type Public_Key is private;

  NO_PUBLIC_KEY : constant Public_Key;

  function Kind        (Key : Public_Key)              return Key_Kind;
  function Is_Valid    (Key : Public_Key)              return Boolean is (Kind (Key) /= None);
  function Rsa_Key     (Modulus, Exponent : Str)       return Public_Key;
  function Ec_P256_Key (X, Y : Str)                    return Public_Key;
  function Ed25519_Key (X : Str)                       return Public_Key;
  function From_Pem    (Text : Str)                    return Public_Key;
  function Verify      (Key : Public_Key; Message, Signed : Str) return Boolean;

  -----------------
  -- Private_Key --
  -----------------

  type Private_Key is private;

  function Kind             (Key : Private_Key)                return Key_Kind;
  function Is_Valid         (Key : Private_Key)                return Boolean is (Kind (Key) /= None);
  function Private_From_Pem (Text : Str)                       return Private_Key;
  function Ed25519_Private  (Seed : Str)                       return Private_Key;
  function Public_Of        (Key : Private_Key)                return Public_Key;
  function Sign             (Key : Private_Key; Message : Str) return Str;

private

  type Key_Reference is new Ada.Finalization.Controlled with record
      Handle : System.Address := System.Null_Address;
      Kind   : Key_Kind       := None;
    end record;

  procedure Adjust   (This : in out Key_Reference);
  procedure Finalize (This : in out Key_Reference);

  NO_REFERENCE : constant Key_Reference := (Ada.Finalization.Controlled with Handle => System.Null_Address, Kind => None);

  type Public_Key is record
      Reference : Key_Reference;
    end record;

  type Private_Key is record
      Reference : Key_Reference;
    end record;

  NO_PUBLIC_KEY : constant Public_Key :=
    (Reference => (Ada.Finalization.Controlled with Handle => System.Null_Address, Kind => None));

end;
