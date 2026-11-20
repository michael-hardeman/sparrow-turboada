--  Message digests (EVP_Digest).
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Crypto.Hashes is

   function Hash (Algorithm : Digest_Algorithm; Data : Str) return Str;

end Sparrow.Crypto.Hashes;
