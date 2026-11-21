with Interfaces;               use Interfaces;
with Interfaces.C;
with System;                   use System;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with Sparrow.Strings;          use Sparrow.Strings;

package body Sparrow.Crypto.Key_Derivation is

  use Interfaces.C;

  SCRYPT_SLACK : constant := 2 ** 20;

  function PKCS5_PBKDF2_HMAC (Password        : Address;
                              Password_Length : int;
                              Salt            : Address;
                              Salt_Length     : int;
                              Iterations      : int;
                              Kind            : Address;
                              Length          : int;
                              Into            : Address) return int
    with Import, Convention => C, External_Name => "PKCS5_PBKDF2_HMAC";

  function EVP_PBE_scrypt (Password        : Address;
                           Password_Length : size_t;
                           Salt            : Address;
                           Salt_Length     : size_t;
                           N, R, P         : Unsigned_64;
                           Max_Memory      : Unsigned_64;
                           Into            : Address;
                           Length          : size_t) return int
    with Import, Convention => C, External_Name => "EVP_PBE_scrypt";

  ----------------
  -- Parameters --
  ----------------

  DIGEST_KEY  : aliased constant Str := "digest"  & Sparrow.NUL;
  KEY_KEY     : aliased constant Str := "key"     & Sparrow.NUL;
  SALT_KEY    : aliased constant Str := "salt"    & Sparrow.NUL;
  INFO_KEY    : aliased constant Str := "info"    & Sparrow.NUL;
  PASS_KEY    : aliased constant Str := "pass"    & Sparrow.NUL;
  ITER_KEY    : aliased constant Str := "iter"    & Sparrow.NUL;
  MEMCOST_KEY : aliased constant Str := "memcost" & Sparrow.NUL;
  LANES_KEY   : aliased constant Str := "lanes"   & Sparrow.NUL;
  HKDF_NAME   : aliased constant Str := "HKDF"     & Sparrow.NUL;
  ARGON2_NAME : aliased constant Str := "ARGON2ID" & Sparrow.NUL;

  HAS_ARGON2 : constant Boolean := Has_Kdf (ARGON2_NAME);

  -------------
  -- Derived --
  -------------

  function Pbkdf2 (Algorithm  : Digest_Algorithm;
                   Password   : Str;
                   Salt       : Str;
                   Iterations : Positive;
                   Length     : Positive) return Str is
    Result : aliased Str (1..Length);
    begin
      if PKCS5_PBKDF2_HMAC (Start_Of (Password), int (Password'Length), Start_Of (Salt), int (Salt'Length), int (Iterations),
                            Digest_Of (Algorithm), int (Length), Result'Address) /= 1
      then
        Fail ("PKCS5_PBKDF2_HMAC");
      end if;
      return Result;
    end;

  function Hkdf (Algorithm : Digest_Algorithm;
                 Secret    : Str;
                 Salt      : Str;
                 Info      : Str;
                 Length    : Positive) return Str is
    NAME : aliased constant Str := Name_Of (Algorithm);
    begin
      return Derive (HKDF_NAME,
                     (Text   (DIGEST_KEY, NAME),
                      Octets (KEY_KEY,    Secret),
                      Octets (SALT_KEY,   Salt),
                      Octets (INFO_KEY,   Info),
                      END_OF_LIST),
                     Length);
    end;

  function Scrypt (Password    : Str;
                   Salt        : Str;
                   Length      : Positive;
                   Cost        : Scrypt_Cost := 15;
                   Block_Size  : Positive    := 8;
                   Parallelism : Positive    := 1) return Str is
    N      : constant Unsigned_64 := 2 ** Cost;
    R      : constant Unsigned_64 := Unsigned_64 (Block_Size);
    P      : constant Unsigned_64 := Unsigned_64 (Parallelism);
    Result : aliased Str (1..Length);
    begin
      if EVP_PBE_scrypt (Start_Of (Password), Password'Length, Start_Of (Salt), Salt'Length, N, R, P,
                         128 * R * (N + 2 + P) + SCRYPT_SLACK, Result'Address, size_t (Length)) /= 1
      then
        Fail ("EVP_PBE_scrypt");
      end if;
      return Result;
    end;

  function Argon2_Available return Boolean is (HAS_ARGON2);

  function Argon2id (Password   : Str;
                     Salt       : Str;
                     Length     : Positive;
                     Memory     : Argon2_Memory;
                     Iterations : Argon2_Iterations;
                     Lanes      : Argon2_Lanes := 1) return Str is
    MEMORY_VALUE     : aliased constant Unsigned_32 := Unsigned_32 (Memory);
    ITERATIONS_VALUE : aliased constant Unsigned_32 := Unsigned_32 (Iterations);
    LANES_VALUE      : aliased constant Unsigned_32 := Unsigned_32 (Lanes);
    begin
      return Derive (ARGON2_NAME,
                     (Octets (PASS_KEY,    Password),
                      Octets (SALT_KEY,    Salt),
                      Number (ITER_KEY,    ITERATIONS_VALUE'Address),
                      Number (MEMCOST_KEY, MEMORY_VALUE'Address),
                      Number (LANES_KEY,   LANES_VALUE'Address),
                      END_OF_LIST),
                     Length);
    end;

end;
