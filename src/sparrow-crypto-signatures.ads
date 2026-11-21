with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Signatures is

  -------------
  -- Ed25519 --
  -------------

  subtype Private_Key is Str (1..32);
  subtype Public_Key  is Str (1..32);
  subtype Signature   is Str (1..64);

  function Public_Of (Key : Private_Key)                 return Public_Key;
  function Sign      (Key : Private_Key; Message : Str)  return Signature;
  function Verify    (Key : Public_Key; Message, Signed : Str) return Boolean;

end;
