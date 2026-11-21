with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Key_Derivation is

  MAX_LENGTH : constant := 1024;

  ------------
  -- Pbkdf2 --
  ------------

  function Pbkdf2 (Algorithm  : Digest_Algorithm;
                   Password   : Str;
                   Salt       : Str;
                   Iterations : Positive;
                   Length     : Positive) return Str;

  ----------
  -- Hkdf --
  ----------

  function Hkdf (Algorithm : Digest_Algorithm;
                 Secret    : Str;
                 Salt      : Str;
                 Info      : Str;
                 Length    : Positive) return Str;

  ------------
  -- Scrypt --
  ------------

  subtype Scrypt_Cost is Positive range 1..24;

  function Scrypt (Password    : Str;
                   Salt        : Str;
                   Length      : Positive;
                   Cost        : Scrypt_Cost := 15;
                   Block_Size  : Positive    := 8;
                   Parallelism : Positive    := 1) return Str;

  --------------
  -- Argon2id --
  --------------

  subtype Argon2_Memory     is Positive range 8..4_194_304;
  subtype Argon2_Iterations is Positive range 1..1000;
  subtype Argon2_Lanes      is Positive range 1..64;

  function Argon2_Available return Boolean;

  function Argon2id (Password   : Str;
                     Salt       : Str;
                     Length     : Positive;
                     Memory     : Argon2_Memory;
                     Iterations : Argon2_Iterations;
                     Lanes      : Argon2_Lanes := 1) return Str;

end;
