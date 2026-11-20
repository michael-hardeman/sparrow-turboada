--  Message digests (EVP_Digest).
package Sparrow.Crypto.Hashes is

   function Hash (Algorithm : Digest_Algorithm; Data : String) return String;

end Sparrow.Crypto.Hashes;
