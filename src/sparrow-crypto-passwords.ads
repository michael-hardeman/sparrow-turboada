with Sparrow.Crypto.Key_Derivation; use Sparrow.Crypto.Key_Derivation;
with Sparrow.Strings;               use Sparrow.Strings;

package Sparrow.Crypto.Passwords is

  ----------
  -- Cost --
  ----------

  type Algorithm is (Argon2id, Scrypt);

  subtype Scrypt_Block_Size  is Positive range 1..64;
  subtype Scrypt_Parallelism is Positive range 1..16;
  subtype Salt_Bytes         is Str (1..16);

  type Cost is record
      Memory     : Argon2_Memory     := 19_456;
      Iterations : Argon2_Iterations := 2;
      Lanes      : Argon2_Lanes      := 1;
    end record;

  type Fallback_Cost is record
      Log_N       : Scrypt_Cost        := 15;
      Block_Size  : Scrypt_Block_Size  := 8;
      Parallelism : Scrypt_Parallelism := 3;
    end record;

  DEFAULT_COST        : constant Cost          := (others => <>);
  DEFAULT_FALLBACK    : constant Fallback_Cost := (others => <>);
  MAX_MEMORY          : constant Argon2_Memory := 1_048_576;
  MAX_PASSWORD_LENGTH : constant               := 4096;
  MAX_HASH_LENGTH     : constant               := 128;

  function Preferred                          return Algorithm is (if Argon2_Available then Argon2id else Scrypt);
  function Memory_Of (Using : Fallback_Cost)  return Long      is (Long (Using.Block_Size) * 2 ** Using.Log_N / 8);

  ------------
  -- Hashes --
  ------------

  function Hash (Password : Str;
                 Salt     : Salt_Bytes;
                 Using    : Cost          := DEFAULT_COST;
                 Fallback : Fallback_Cost := DEFAULT_FALLBACK;
                 Kind     : Algorithm     := Preferred) return Str;

  function Verify (Password : Str; Stored : Str) return Boolean;

  function Needs_Rehash (Stored   : Str;
                         Using    : Cost          := DEFAULT_COST;
                         Fallback : Fallback_Cost := DEFAULT_FALLBACK) return Boolean;

end;
