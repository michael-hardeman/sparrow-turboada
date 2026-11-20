--  Keys from passwords and from other keys. For stored passwords use Sparrow.Crypto.Passwords, which wraps
--  Argon2id in a self-describing string.
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Crypto.Key_Derivation is

   Max_Length : constant := 1024;

   --  PBKDF2 (RFC 8018) with HMAC over Algorithm. SCRAM-SHA-256 uses it with Sha256 and 32 bytes.
   function Pbkdf2
     (Algorithm  : Digest_Algorithm;
      Password   : Str;
      Salt       : Str;
      Iterations : Positive;
      Length     : Positive) return Str;

   --  HKDF (RFC 5869), extract then expand: keys for separate purposes from one secret.
   function Hkdf
     (Algorithm : Digest_Algorithm;
      Secret    : Str;
      Salt      : Str;
      Info      : Str;
      Length    : Positive) return Str;

   --  scrypt (RFC 7914) with N = 2 ** Cost. Memory is about 128 * Block_Size * 2 ** Cost bytes.
   subtype Scrypt_Cost is Positive range 1 .. 24;
   function Scrypt
     (Password    : Str;
      Salt        : Str;
      Length      : Positive;
      Cost        : Scrypt_Cost := 15;
      Block_Size  : Positive := 8;
      Parallelism : Positive := 1) return Str;

   --  Whether OpenSSL has Argon2id: 3.2 and later do. Fixed for the life of the program.
   function Argon2_Available return Boolean;

   --  Argon2id (RFC 9106). Memory in KiB; it takes that much memory and Iterations passes over it. Raises
   --  Crypto_Error where it is not Argon2_Available.
   subtype Argon2_Memory is Positive range 8 .. 4_194_304;   --  up to 4 GiB
   subtype Argon2_Iterations is Positive range 1 .. 1000;
   subtype Argon2_Lanes is Positive range 1 .. 64;
   function Argon2id
     (Password   : Str;
      Salt       : Str;
      Length     : Positive;
      Memory     : Argon2_Memory;
      Iterations : Argon2_Iterations;
      Lanes      : Argon2_Lanes := 1) return Str;

end Sparrow.Crypto.Key_Derivation;
