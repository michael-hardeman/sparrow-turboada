--  Ed25519 signatures (RFC 8032): for tokens other services verify with only the public key.
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Crypto.Signatures is

   subtype Private_Key is Str (1 .. 32);   --  the seed; draw it with Sparrow.Crypto.Random.Fill
   subtype Public_Key is Str (1 .. 32);
   subtype Signature is Str (1 .. 64);

   function Public_Of (Key : Private_Key) return Public_Key;
   function Sign (Key : Private_Key; Message : Str) return Signature;

   --  False for a wrong signature, a malformed one (any length but 64) or an invalid public key.
   function Verify (Key : Public_Key; Message : Str; Signed : Str) return Boolean;

end Sparrow.Crypto.Signatures;
