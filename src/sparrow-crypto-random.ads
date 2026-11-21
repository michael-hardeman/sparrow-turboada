--  Random bytes from OpenSSL's generator (RAND_bytes, seeded by the system): salts, nonces, keys, session
--  identifiers.
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Crypto.Random is

   procedure Fill (Into : in out Str);

   --  Count random bytes as Url_Safe Base64 without padding: a token safe in a URL, cookie or header.
   procedure Token (Byte_Count : Positive; Into : in out Str; Last : in out Natural);

end Sparrow.Crypto.Random;
