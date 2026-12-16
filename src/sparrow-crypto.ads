with Ada.Finalization;
with System;

package Sparrow.Crypto is

   -- OpenSSL 4 is used where it is installed, and 3 where it is not. Sparrow.Tls lists its libraries in the same order.
   pragma Dynamic_Library ("libcrypto.so.4",      "libcrypto.so.3",      "libcrypto.so",
                           "libcrypto-4-x64.dll", "libcrypto-3-x64.dll",
                           "libcrypto.4.dylib",   "libcrypto.3.dylib");

   Crypto_Error : exception;

   -------------
   -- Version --
   -------------

   MINIMUM_VERSION : constant := 16#3000_0000#;
   NAME_SHOWN      : constant := 256;

   function Version_Problem (Version : Long; Name : Str) return Str
      is (if Version >= MINIMUM_VERSION then ""
          else "Sparrow needs OpenSSL 3.0 or later, and this program loaded "
               & Name (Name'First..Name'First - 1 + Integer'Min (Name'Length, NAME_SHOWN))
               & ". Install or update the system's OpenSSL package (libssl, openssl@4 or openssl@3), then start it again.");

   -------------
   -- Digests --
   -------------

   type Digest_Algorithm is (Sha256, Sha384, Sha512, Sha3_256, Blake2b_512, Sha1);

   function Digest_Length (Algorithm : Digest_Algorithm) return Positive
      is (case Algorithm is
            when Sha1                 => 20,
            when Sha256 | Sha3_256    => 32,
            when Sha384               => 48,
            when Sha512 | Blake2b_512 => 64);

   function Constant_Time_Equal (Left, Right : Str) return Boolean;
   function To_Hex              (Data : Str)        return Str;


   ----------
   -- Hash --
   ----------

   function Hash (Algorithm : Digest_Algorithm; Data : Str) return Str;


   ------------
   -- Random --
   ------------

   procedure Fill_Random  (Into : in out Str);
   procedure Random_Token (Byte_Count : Positive; Into : in out Str; Last : in out Natural);


   ----------
   -- Hmac --
   ----------

   type Hmac_Key is private;

   function Hmac         (Algorithm : Digest_Algorithm; Secret : Str; Data : Str) return Str;
   function Hmac         (Key : Hmac_Key; Data : Str)                            return Str;
   function To_Hmac_Key  (Algorithm : Digest_Algorithm; Secret : Str)            return Hmac_Key;
   function Algorithm_Of (Key : Hmac_Key)                                        return Digest_Algorithm;


   ----------
   -- Aead --
   ----------

   type Aead_Algorithm is (Aes_256_Gcm, Chacha20_Poly1305);

   subtype Key_Bytes   is Str (1..32);
   subtype Nonce_Bytes is Str (1..12);

   TAG_LENGTH : constant := 16;
   MAX_SEALED_LENGTH : constant := 2 ** 30;

   function Seal (Algorithm  : Aead_Algorithm;
                  Key        : Key_Bytes;
                  Nonce      : Nonce_Bytes;
                  Plain      : Str;
                  Associated : Str := "") return Str;

   procedure Open (Algorithm  : Aead_Algorithm;
                   Key        : Key_Bytes;
                   Nonce      : Nonce_Bytes;
                   Sealed     : Str;
                   Plain      : in out Str;
                   Last       : in out Natural;
                   Valid      : in out Boolean;
                   Associated : Str := "");


   -------------
   -- Ed25519 --
   -------------

   subtype Ed25519_Seed is Str (1..32);
   subtype Ed25519_Public  is Str (1..32);
   subtype Ed25519_Signature   is Str (1..64);

   function Ed25519_Public_Of (Key : Ed25519_Seed)                 return Ed25519_Public;
   function Ed25519_Sign      (Key : Ed25519_Seed; Message : Str)  return Ed25519_Signature;
   function Ed25519_Verify    (Key : Ed25519_Public; Message, Signed : Str) return Boolean;


   MAX_DERIVED_LENGTH : constant := 1024;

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


   ----------
   -- Cost --
   ----------

   type Password_Algorithm is (Argon2id_Password, Scrypt_Password);

   subtype Scrypt_Block_Size  is Positive range 1..64;
   subtype Scrypt_Parallelism is Positive range 1..16;
   subtype Salt_Bytes         is Str (1..16);

   type Password_Cost is record
         Memory     : Argon2_Memory     := 19_456;
         Iterations : Argon2_Iterations := 2;
         Lanes      : Argon2_Lanes      := 1;
      end record;

   type Password_Fallback_Cost is record
         Log_N       : Scrypt_Cost        := 15;
         Block_Size  : Scrypt_Block_Size  := 8;
         Parallelism : Scrypt_Parallelism := 3;
      end record;

   DEFAULT_PASSWORD_COST        : constant Password_Cost          := (others => <>);
   DEFAULT_PASSWORD_FALLBACK    : constant Password_Fallback_Cost := (others => <>);
   MAX_PASSWORD_MEMORY          : constant Argon2_Memory := 1_048_576;
   MAX_PASSWORD_LENGTH : constant               := 4096;
   MAX_PASSWORD_HASH_LENGTH     : constant               := 128;

   function Preferred_Password_Algorithm                          return Password_Algorithm is (if Argon2_Available then Argon2id_Password else Scrypt_Password);
   function Memory_Of (Using : Password_Fallback_Cost)  return Long      is (Long (Using.Block_Size) * 2 ** Using.Log_N / 8);

   ------------
   -- Hashes --
   ------------

   function Hash_Password (Password : Str;
                  Salt     : Salt_Bytes;
                  Using    : Password_Cost          := DEFAULT_PASSWORD_COST;
                  Fallback : Password_Fallback_Cost := DEFAULT_PASSWORD_FALLBACK;
                  Kind     : Password_Algorithm     := Preferred_Password_Algorithm) return Str;

   function Verify_Password (Password : Str; Stored : Str) return Boolean;

   function Needs_Rehash (Stored   : Str;
                          Using    : Password_Cost          := DEFAULT_PASSWORD_COST;
                          Fallback : Password_Fallback_Cost := DEFAULT_PASSWORD_FALLBACK) return Boolean;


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

   MAX_SECRET : constant := 144;

   type Hmac_Key is record
         Algorithm : Digest_Algorithm             := Sha256;
         Length    : Natural range 0..MAX_SECRET  := 0;
         Secret    : Str (1..MAX_SECRET)          := (others => NUL);
      end record;

   function Algorithm_Of (Key : Hmac_Key) return Digest_Algorithm is (Key.Algorithm);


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
