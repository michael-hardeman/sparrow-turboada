with Interfaces; use Interfaces;
with Interfaces.C;
with System; use System;

package body Sparrow.Crypto is

   use Interfaces.C;

   use Interfaces.C;

   HEX_DIGITS : constant Str (1..16) := "0123456789abcdef";

   function CRYPTO_memcmp       (Left, Right : System.Address; Length : size_t) return int
      with Import, Convention => C, External_Name => "CRYPTO_memcmp";
   function OpenSSL_version_num                                                 return unsigned_long
      with Import, Convention => C, External_Name => "OpenSSL_version_num";
   function OpenSSL_version     (Kind : int)                                    return System.Address
      with Import, Convention => C, External_Name => "OpenSSL_version";

   -------------
   -- Digests --
   -------------

   function Constant_Time_Equal (Left, Right : Str) return Boolean
      is (Left'Length = Right'Length
            and then (Left'Length = 0
                      or else CRYPTO_memcmp (Left (Left'First)'Address, Right (Right'First)'Address, size_t (Left'Length)) = 0));

   function To_Hex (Data : Str) return Str
      is (Str'(for Place in 1..2 * Data'Length =>
                 (declare
                    BYTE : constant Natural := Char'Pos (Data (Data'First + (Place - 1) / 2));
                  begin
                    HEX_DIGITS ((if Place mod 2 = 1 then BYTE / 16 else BYTE mod 16) + 1))));


   ---------------
   -- Libcrypto --
   ---------------

   -- Calls and helpers the bodies below share.
   package Libcrypto is

      use Interfaces.C;

      ---------------
      -- Libcrypto --
      ---------------

      -- TODO: BUG-1: pass the first element; a C import of an unconstrained array also passes its bounds.
      function Start_Of  (Data : Str)                    return Address;
      function Digest_Of (Algorithm : Digest_Algorithm)  return Address;
      function Name_Of   (Algorithm : Digest_Algorithm)  return Str;

      procedure Fail (What : Str);
      procedure Clear_Errors;

      ----------------
      -- Parameters --
      ----------------

      OSSL_PARAM_UNSIGNED_INTEGER : constant := 2;
      OSSL_PARAM_UTF8_STRING      : constant := 4;
      OSSL_PARAM_OCTET_STRING     : constant := 5;

      type Ossl_Parameter is record
            Key         : Address  := Null_Address;
            Data_Type   : unsigned := 0;
            Data        : Address  := Null_Address;
            Data_Size   : size_t   := 0;
            Return_Size : size_t   := size_t'Last;
         end record with Convention => C;

      type Parameter_List is array (Positive range <>) of Ossl_Parameter with Convention => C;

      END_OF_LIST : constant Ossl_Parameter := (others => <>);

      function Octets         (Key : Str; Value : Str)     return Ossl_Parameter;
      function Text           (Key : Str; Value : Str)     return Ossl_Parameter;
      function Unsigned_Bytes (Key : Str; Value : Str)     return Ossl_Parameter;
      function Number         (Key : Str; Value : Address) return Ossl_Parameter;

      function Has_Kdf (Name : Str)                                                return Boolean;
      function Derive  (Name : Str; Parameters : Parameter_List; Length : Positive) return Str;

      --------------
      -- Contexts --
      --------------

      function  EVP_MD_CTX_new                    return Address with Import, Convention => C, External_Name => "EVP_MD_CTX_new";
      procedure EVP_MD_CTX_free (Context : Address)                with Import, Convention => C, External_Name => "EVP_MD_CTX_free";
   end;

   package body Libcrypto is

      DETAIL_LENGTH : constant := 256;

      EMPTY : aliased constant Str (1..1) := (1 => NUL);

      function  ERR_get_error                                                       return unsigned_long
         with Import, Convention => C, External_Name => "ERR_get_error";
      procedure ERR_error_string_n (Code : unsigned_long; Into : Address; Length : size_t)
         with Import, Convention => C, External_Name => "ERR_error_string_n";
      procedure ERR_clear_error
         with Import, Convention => C, External_Name => "ERR_clear_error";

      function EVP_sha256     return Address with Import, Convention => C, External_Name => "EVP_sha256";
      function EVP_sha384     return Address with Import, Convention => C, External_Name => "EVP_sha384";
      function EVP_sha512     return Address with Import, Convention => C, External_Name => "EVP_sha512";
      function EVP_sha3_256   return Address with Import, Convention => C, External_Name => "EVP_sha3_256";
      function EVP_sha1       return Address with Import, Convention => C, External_Name => "EVP_sha1";
      function EVP_blake2b512 return Address with Import, Convention => C, External_Name => "EVP_blake2b512";

      function  EVP_KDF_fetch    (Library, Name, Properties : Address)                                return Address
         with Import, Convention => C, External_Name => "EVP_KDF_fetch";
      procedure EVP_KDF_free     (Kdf : Address)
         with Import, Convention => C, External_Name => "EVP_KDF_free";
      function  EVP_KDF_CTX_new  (Kdf : Address)                                                      return Address
         with Import, Convention => C, External_Name => "EVP_KDF_CTX_new";
      procedure EVP_KDF_CTX_free (Context : Address)
         with Import, Convention => C, External_Name => "EVP_KDF_CTX_free";
      function  EVP_KDF_derive   (Context : Address; Key : Address; Length : size_t; Parameters : Address) return int
         with Import, Convention => C, External_Name => "EVP_KDF_derive";

      ------------
      -- Errors --
      ------------

      function Start_Of (Data : Str) return Address is (if Data'Length = 0 then EMPTY'Address else Data (Data'First)'Address);

      procedure Clear_Errors is begin ERR_clear_error; end;

      function Reason (Code : unsigned_long) return Str is
         Detail : aliased Str (1..DETAIL_LENGTH) := (others => NUL);
         begin
            if Code /= 0 then ERR_error_string_n (Code, Detail'Address, Detail'Length); end if;
            return From_C (Detail'Address);
         end;

      procedure Fail (What : Str) is
         DETAIL : constant Str := Reason (ERR_get_error);
         begin
            ERR_clear_error;
            raise Crypto_Error with To_String (What & (if DETAIL'Length = 0 then "" else ": " & DETAIL));
         end;

      -------------
      -- Digests --
      -------------

      function Digest_Of (Algorithm : Digest_Algorithm) return Address
         is (case Algorithm is
               when Sha256      => EVP_sha256,
               when Sha384      => EVP_sha384,
               when Sha512      => EVP_sha512,
               when Sha3_256    => EVP_sha3_256,
               when Blake2b_512 => EVP_blake2b512,
               when Sha1        => EVP_sha1);

      function Name_Of (Algorithm : Digest_Algorithm) return Str
         is (Str'(case Algorithm is
                    when Sha256      => "SHA2-256",
                    when Sha384      => "SHA2-384",
                    when Sha512      => "SHA2-512",
                    when Sha3_256    => "SHA3-256",
                    when Blake2b_512 => "BLAKE2B-512",
                    when Sha1        => "SHA1") & NUL);

      ----------------
      -- Parameters --
      ----------------

      function Entry_Of (Key : Str; Kind : unsigned; Data : Address; Size : Natural) return Ossl_Parameter
         is ((Key => Key'Address, Data_Type => Kind, Data => Data, Data_Size => size_t (Size), others => <>));

      function Octets         (Key : Str; Value : Str)     return Ossl_Parameter
         is (Entry_Of (Key, OSSL_PARAM_OCTET_STRING,     Start_Of (Value), Value'Length));
      function Text           (Key : Str; Value : Str)     return Ossl_Parameter
         is (Entry_Of (Key, OSSL_PARAM_UTF8_STRING,      Value'Address,    Value'Length - 1));
      function Unsigned_Bytes (Key : Str; Value : Str)     return Ossl_Parameter
         is (Entry_Of (Key, OSSL_PARAM_UNSIGNED_INTEGER, Value'Address,    Value'Length));
      function Number         (Key : Str; Value : Address) return Ossl_Parameter
         is (Entry_Of (Key, OSSL_PARAM_UNSIGNED_INTEGER, Value,            4));

      ---------
      -- Kdf --
      ---------

      function Bare (Name : Str) return Str is (Name (Name'First..Name'Last - 1));

      function Has_Kdf (Name : Str) return Boolean is
         KDF : constant Address := EVP_KDF_fetch (Null_Address, Name'Address, Null_Address);
         begin
            if KDF = Null_Address then ERR_clear_error; return False; end if;
            EVP_KDF_free (KDF);
            return True;
         end;

      function Derive (Name : Str; Parameters : Parameter_List; Length : Positive) return Str is
         KDF     : constant Address := EVP_KDF_fetch (Null_Address, Name'Address, Null_Address);
         Context : Address;
         Result  : aliased Str (1..Length);
         Status  : int;
         begin
            if KDF = Null_Address then Fail ("EVP_KDF_fetch " & Bare (Name)); end if;
            Context := EVP_KDF_CTX_new (KDF);
            EVP_KDF_free (KDF);
            if Context = Null_Address then Fail ("EVP_KDF_CTX_new"); end if;
            Status := EVP_KDF_derive (Context, Result'Address, size_t (Length), Parameters'Address);
            EVP_KDF_CTX_free (Context);
            if Status /= 1 then Fail ("EVP_KDF_derive " & Bare (Name)); end if;
            return Result;
         end;
   end;

   use Libcrypto;



   function EVP_Digest (Data : Address; Count : size_t; Into : Address; Size : access unsigned; Kind, Engine : Address) return int
      with Import, Convention => C, External_Name => "EVP_Digest";

   ----------
   -- Hash --
   ----------

   function Hash (Algorithm : Digest_Algorithm; Data : Str) return Str is
      Result : aliased Str (1..Digest_Length (Algorithm));
      Size   : aliased unsigned := 0;
      begin
         if EVP_Digest (Start_Of (Data), Data'Length, Result'Address, Size'Access, Digest_Of (Algorithm), Null_Address) /= 1
            or else Size /= Result'Length
         then
            Fail ("EVP_Digest");
         end if;
         return Result;
      end;



   CHUNK : constant := 2 ** 20;

   function RAND_bytes (Into : System.Address; Count : int) return int with Import, Convention => C, External_Name => "RAND_bytes";

   ------------
   -- Random --
   ------------

   procedure Fill_Random (Into : in out Str) is
      First : Integer := Into'First;
      begin
         Into := (others => Sparrow.NUL);
         while First <= Into'Last loop
            declare
               COUNT : constant Natural := Natural'Min (CHUNK, Into'Last - First + 1);
            begin
               if RAND_bytes (Into (First)'Address, int (COUNT)) /= 1 then Fail ("RAND_bytes"); end if;
               exit when Into'Last - First < CHUNK;
               First := First + COUNT;
            end;
         end loop;
      end;

   procedure Random_Token (Byte_Count : Positive; Into : in out Str; Last : in out Natural) is
      Bytes : Str (1..Byte_Count);
      begin
         Fill_Random (Bytes);
         declare
            TEXT : constant Str := Sparrow.Base64_Encode (Bytes, Sparrow.Base64_Url_Safe);
         begin
            Last                    := Into'First + TEXT'Length - 1;
            Into                    := (others => ' ');
            Into (Into'First..Last) := TEXT;
         end;
      end;



   function C_Hmac (Kind : Address; Key : Address; Key_Length : int; Data : Address; Count : size_t; Into : Address;
                    Size : access unsigned) return Address
      with Import, Convention => C, External_Name => "HMAC";

   ----------
   -- Hmac --
   ----------

   function Kept (Algorithm : Digest_Algorithm; Secret : Str) return Str
      is (if Secret'Length > MAX_SECRET then Hash (Algorithm, Secret) else Secret);

   function Hmac (Algorithm : Digest_Algorithm; Secret : Str; Data : Str) return Str is
      KEY    : constant Str := Kept (Algorithm, Secret);
      Result : aliased Str (1..Digest_Length (Algorithm));
      Size   : aliased unsigned := 0;
      begin
         if C_Hmac (Digest_Of (Algorithm), Start_Of (KEY), int (KEY'Length), Start_Of (Data), Data'Length, Result'Address,
                    Size'Access) = Null_Address
           or else Size /= Result'Length
         then
            Fail ("HMAC");
         end if;
         return Result;
      end;

   function Hmac (Key : Hmac_Key; Data : Str) return Str is (Hmac (Key.Algorithm, Key.Secret (1..Key.Length), Data));

   function To_Hmac_Key (Algorithm : Digest_Algorithm; Secret : Str) return Hmac_Key
      is (declare
            KEY : constant Str := Kept (Algorithm, Secret);
          begin
            (Algorithm => Algorithm, Length => KEY'Length, Secret => Head (KEY, MAX_SECRET, NUL)));



   EVP_CTRL_AEAD_GET_TAG : constant := 16#10#;
   EVP_CTRL_AEAD_SET_TAG : constant := 16#11#;
   BLOCK_SIZE            : constant := 16;

   function  EVP_aes_256_gcm                                                                     return Address
      with Import, Convention => C, External_Name => "EVP_aes_256_gcm";
   function  EVP_chacha20_poly1305                                                               return Address
      with Import, Convention => C, External_Name => "EVP_chacha20_poly1305";
   function  EVP_CIPHER_CTX_new                                                                  return Address
      with Import, Convention => C, External_Name => "EVP_CIPHER_CTX_new";
   procedure EVP_CIPHER_CTX_free (Context : Address)
      with Import, Convention => C, External_Name => "EVP_CIPHER_CTX_free";
   function  EVP_CIPHER_CTX_ctrl (Context : Address; Kind : int; Argument : int; Data : Address) return int
      with Import, Convention => C, External_Name => "EVP_CIPHER_CTX_ctrl";
   function  EVP_CipherInit_ex   (Context, Cipher, Engine, Key, Nonce : Address; Encrypt : int)  return int
      with Import, Convention => C, External_Name => "EVP_CipherInit_ex";
   function  EVP_CipherUpdate    (Context, Into : Address; Written : access int; From : Address; Count : int) return int
      with Import, Convention => C, External_Name => "EVP_CipherUpdate";
   function  EVP_CipherFinal_ex  (Context, Into : Address; Written : access int)                return int
      with Import, Convention => C, External_Name => "EVP_CipherFinal_ex";

   ----------
   -- Aead --
   ----------

   function Cipher_Of (Algorithm : Aead_Algorithm) return Address
      is (case Algorithm is
            when Aes_256_Gcm       => EVP_aes_256_gcm,
            when Chacha20_Poly1305 => EVP_chacha20_poly1305);

   function Update (Context, Into : Address; Written : access int; Data : Str) return Boolean
      is (Data'Length = 0 or else EVP_CipherUpdate (Context, Into, Written, Data'Address, int (Data'Length)) = 1);

   function Start (Algorithm : Aead_Algorithm; Key : Key_Bytes; Nonce : Nonce_Bytes; Associated : Str; Encrypt : Boolean)
      return Address is
      CONTEXT : constant Address := EVP_CIPHER_CTX_new;
      Written : aliased int := 0;
      begin
         if CONTEXT = Null_Address then Fail ("EVP_CIPHER_CTX_new"); end if;
         if EVP_CipherInit_ex (CONTEXT, Cipher_Of (Algorithm), Null_Address, Key'Address, Nonce'Address, Boolean'Pos (Encrypt)) /= 1
            or else not Update (CONTEXT, Null_Address, Written'Access, Associated)
         then
            EVP_CIPHER_CTX_free (CONTEXT);
            Fail ("EVP_CipherInit_ex");
         end if;
         return CONTEXT;
      end;

   function Seal (Algorithm  : Aead_Algorithm;
                  Key        : Key_Bytes;
                  Nonce      : Nonce_Bytes;
                  Plain      : Str;
                  Associated : Str := "") return Str is
      CONTEXT : constant Address := Start (Algorithm, Key, Nonce, Associated, Encrypt => True);
      Result  : aliased Str (1..Plain'Length + TAG_LENGTH) := (others => Sparrow.NUL);
      Written : aliased int := 0;
      Final   : aliased int := 0;
      SEALED  : constant Boolean :=
         Update (CONTEXT, Result'Address, Written'Access, Plain)
           and then EVP_CipherFinal_ex (CONTEXT, Result (Natural (Written) + 1)'Address, Final'Access) = 1
           and then Natural (Written + Final) = Plain'Length
           and then EVP_CIPHER_CTX_ctrl (CONTEXT, EVP_CTRL_AEAD_GET_TAG, TAG_LENGTH, Result (Plain'Length + 1)'Address) = 1;
      begin
         EVP_CIPHER_CTX_free (CONTEXT);
         if not SEALED then Fail ("AEAD seal"); end if;
         return Result;
      end;

   procedure Open (Algorithm  : Aead_Algorithm;
                   Key        : Key_Bytes;
                   Nonce      : Nonce_Bytes;
                   Sealed     : Str;
                   Plain      : in out Str;
                   Last       : in out Natural;
                   Valid      : in out Boolean;
                   Associated : Str := "") is
      LENGTH  : constant Integer := Sealed'Length - TAG_LENGTH;
      Tag     : aliased Str (1..TAG_LENGTH);
      Written : aliased int := 0;
      Final   : aliased int := 0;
      Spare   : aliased Str (1..BLOCK_SIZE);
      Context : Address;
      begin
         Plain := (others => Sparrow.NUL);
         Last  := 0;
         Valid := False;
         if LENGTH < 0 then return; end if;
         Tag     := Sealed (Sealed'Last - TAG_LENGTH + 1..Sealed'Last);
         Context := Start (Algorithm, Key, Nonce, Associated, Encrypt => False);
         Valid   := Update (Context, Plain'Address, Written'Access, Sealed (Sealed'First..Sealed'First + LENGTH - 1))
                      and then EVP_CIPHER_CTX_ctrl (Context, EVP_CTRL_AEAD_SET_TAG, TAG_LENGTH, Tag'Address) = 1
                      and then EVP_CipherFinal_ex (Context, Spare'Address, Final'Access) = 1
                      and then Natural (Written) = LENGTH;
         EVP_CIPHER_CTX_free (Context);
         if Valid then Last := LENGTH; else Plain := (others => Sparrow.NUL); Clear_Errors; end if;
      end;



   EVP_PKEY_ED25519 : constant := 1087;

   function  EVP_PKEY_new_raw_private_key (Kind : int; Engine : Address; Key : Address; Length : size_t) return Address
      with Import, Convention => C, External_Name => "EVP_PKEY_new_raw_private_key";
   function  EVP_PKEY_get_raw_public_key  (Key : Address; Into : Address; Length : access size_t)       return int
      with Import, Convention => C, External_Name => "EVP_PKEY_get_raw_public_key";
   procedure EVP_PKEY_free                (Key : Address)
      with Import, Convention => C, External_Name => "EVP_PKEY_free";

   -------------
   -- Ed25519 --
   -------------

   function Ed25519_Public_Of (Key : Ed25519_Seed) return Ed25519_Public is
      PAIR   : constant Address := EVP_PKEY_new_raw_private_key (EVP_PKEY_ED25519, Null_Address, Key'Address, Key'Length);
      Result : aliased Ed25519_Public;
      Length : aliased size_t := Result'Length;
      begin
         if PAIR = Null_Address then Fail ("EVP_PKEY_new_raw_private_key"); end if;
         if EVP_PKEY_get_raw_public_key (PAIR, Result'Address, Length'Access) /= 1 or else Length /= Result'Length then
            EVP_PKEY_free (PAIR);
            Fail ("EVP_PKEY_get_raw_public_key");
         end if;
         EVP_PKEY_free (PAIR);
         return Result;
      end;

   function Ed25519_Sign   (Key : Ed25519_Seed; Message : Str)      return Ed25519_Signature
      is (Sign (Ed25519_Private (Key), Message));
   function Ed25519_Verify (Key : Ed25519_Public; Message, Signed : Str) return Boolean
      is (Verify (Ed25519_Key (Key), Message, Signed));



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


   HASH_BYTES       : constant := 32;
   MAX_STORED       : constant := 512;
   MAX_DIGITS       : constant := 9;
   MIN_SALT         : constant := 8;
   ARGON2_PREFIX    : constant Str := "$argon2id$v=19$m=";
   SCRYPT_PREFIX    : constant Str := "$scrypt$ln=";
   ARGON2_SEPARATOR : constant Str := ",t=";
   SCRYPT_SEPARATOR : constant Str := ",r=";
   LANES_SEPARATOR  : constant Str := ",p=";

   function Prefix_Of    (Kind : Password_Algorithm) return Str
      is (case Kind is when Argon2id_Password => ARGON2_PREFIX,    when Scrypt_Password => SCRYPT_PREFIX);
   function Separator_Of (Kind : Password_Algorithm) return Str
      is (case Kind is when Argon2id_Password => ARGON2_SEPARATOR, when Scrypt_Password => SCRYPT_SEPARATOR);
   function Image        (Value : Positive) return Str is (Sparrow.Image (Long (Value)));

   function Unpadded (Data : Str) return Str
      is (declare
            TEXT : constant Str     := Sparrow.Base64_Encode (Data, Sparrow.Base64_Standard);
            PAD  : constant Natural := Index (TEXT, '=');
          begin
            (if PAD = 0 then TEXT else Str'(TEXT (TEXT'First..PAD - 1))));

   ----------
   -- Hash --
   ----------

   function Derive (Kind : Password_Algorithm; Password, Salt : Str; Length : Positive; Using : Password_Cost; Fallback : Password_Fallback_Cost) return Str
      is (case Kind is
            when Argon2id_Password =>
              (if not Argon2_Available
               then raise Crypto_Error with "this password hash is Argon2id, which needs OpenSSL 3.2 or later; "
                                            & "the OpenSSL this program loaded only has scrypt"
               else Argon2id (Password, Salt, Length, Using.Memory, Using.Iterations, Using.Lanes)),
            when Scrypt_Password =>
              Scrypt (Password, Salt, Length, Fallback.Log_N, Fallback.Block_Size, Fallback.Parallelism));

   function Hash_Password (Password : Str;
                  Salt     : Salt_Bytes;
                  Using    : Password_Cost          := DEFAULT_PASSWORD_COST;
                  Fallback : Password_Fallback_Cost := DEFAULT_PASSWORD_FALLBACK;
                  Kind     : Password_Algorithm     := Preferred_Password_Algorithm) return Str
      is (declare
            PARAMETERS : constant Str :=
              (case Kind is
                 when Argon2id_Password => Image (Using.Memory) & ARGON2_SEPARATOR & Image (Using.Iterations)
                                  & LANES_SEPARATOR & Image (Using.Lanes),
                 when Scrypt_Password   => Image (Fallback.Log_N) & SCRYPT_SEPARATOR & Image (Fallback.Block_Size)
                                  & LANES_SEPARATOR & Image (Fallback.Parallelism));
          begin
            Prefix_Of (Kind) & PARAMETERS & "$" & Unpadded (Salt)
            & "$" & Unpadded (Derive (Kind, Password, Salt, HASH_BYTES, Using, Fallback)));

   -----------
   -- Parse --
   -----------

   type Parsed (Valid : Boolean := False) is record
         case Valid is
            when True  =>
               Kind       : Password_Algorithm;
               Using      : Password_Cost;
               Fallback   : Password_Fallback_Cost;
               Salt_First : Positive;
               Salt_Last  : Natural;
               Hash_First : Positive;
            when False =>
               null;
         end case;
      end record;

   type Field is record
         Value : Long    := 0;
         Next  : Integer := 0;
         Valid : Boolean := False;
      end record;

   function Starts_With (Text, Prefix : Str) return Boolean
      is (Text'Length > Prefix'Length and then Text (Text'First..Text'First + Prefix'Length - 1) = Prefix);

   function Digit_End (Stored : Str; From : Integer) return Integer
      is (if From <= Stored'Last and then Stored (From) in '0'..'9' then Digit_End (Stored, From + 1) else From);

   function Field_At (Stored : Str; From : Integer; After : Str) return Field
      is (declare
            STOP : constant Integer := Digit_End (Stored, From);
          begin
            (if STOP = From or else STOP - From > MAX_DIGITS or else STOP + After'Length - 1 > Stored'Last
                or else Stored (STOP..STOP + After'Length - 1) /= After
             then (others => <>)
             else (Value => Value (Stored (From..STOP - 1)), Next => STOP + After'Length, Valid => True)));

   function Parse (Stored : Str) return Parsed
      is (declare
            KNOWN    : constant Boolean   :=
              Stored'Length <= MAX_STORED and then (Starts_With (Stored, ARGON2_PREFIX) or else Starts_With (Stored, SCRYPT_PREFIX));
            KIND     : constant Password_Algorithm := (if Starts_With (Stored, ARGON2_PREFIX) then Argon2id_Password else Scrypt_Password);
            FIRST    : constant Field     :=
              (if KNOWN then Field_At (Stored, Stored'First + Prefix_Of (KIND)'Length, Separator_Of (KIND)) else (others => <>));
            SECOND   : constant Field     := (if FIRST.Valid  then Field_At (Stored, FIRST.Next,  LANES_SEPARATOR) else (others => <>));
            THIRD    : constant Field     := (if SECOND.Valid then Field_At (Stored, SECOND.Next, "$")             else (others => <>));
            DOLLAR   : constant Natural   := (if THIRD.Valid  then Index (Stored (THIRD.Next..Stored'Last), '$')  else 0);
            IN_RANGE : constant Boolean   :=
              (case KIND is
                 when Argon2id_Password => FIRST.Value in 8..Long (MAX_PASSWORD_MEMORY)
                                    and then SECOND.Value in 1..Long (Argon2_Iterations'Last)
                                    and then THIRD.Value in 1..Long (Argon2_Lanes'Last)
                                    and then FIRST.Value >= 8 * THIRD.Value,
                 when Scrypt_Password   => FIRST.Value in Long (Scrypt_Cost'First)..Long (Scrypt_Cost'Last)
                                    and then SECOND.Value in 1..Long (Scrypt_Block_Size'Last)
                                    and then THIRD.Value in 1..Long (Scrypt_Parallelism'Last)
                                    and then SECOND.Value * 2 ** Natural (FIRST.Value) / 8 <= Long (MAX_PASSWORD_MEMORY));
          begin
            (if DOLLAR = 0 or else not IN_RANGE then (Valid => False)
             else (Valid      => True,
                   Kind       => KIND,
                   Using      => (if KIND = Argon2id_Password
                                  then (Memory     => Argon2_Memory (FIRST.Value),
                                        Iterations => Argon2_Iterations (SECOND.Value),
                                        Lanes      => Argon2_Lanes (THIRD.Value))
                                  else DEFAULT_PASSWORD_COST),
                   Fallback   => (if KIND = Scrypt_Password
                                  then (Log_N       => Scrypt_Cost (FIRST.Value),
                                        Block_Size  => Scrypt_Block_Size (SECOND.Value),
                                        Parallelism => Scrypt_Parallelism (THIRD.Value))
                                  else DEFAULT_PASSWORD_FALLBACK),
                   Salt_First => THIRD.Next,
                   Salt_Last  => DOLLAR - 1,
                   Hash_First => DOLLAR + 1)));

   ------------
   -- Verify --
   ------------

   function Verify_Password (Password : Str; Stored : Str) return Boolean is
      PARTS : constant Parsed := Parse (Stored);
      begin
         if not PARTS.Valid or else Password'Length > MAX_PASSWORD_LENGTH then return False; end if;
         declare
            SALT_TEXT  : Str renames Stored (PARTS.Salt_First..PARTS.Salt_Last);
            HASH_TEXT  : Str renames Stored (PARTS.Hash_First..Stored'Last);
            Salt       : Str (1..Base64_Decoded_Length (SALT_TEXT'Length));
            Expected   : Str (1..Base64_Decoded_Length (HASH_TEXT'Length));
            Salt_Last  : Natural;
            Hash_Last  : Natural;
            Salt_Valid : Boolean;
            Hash_Valid : Boolean;
         begin
            Sparrow.Base64_Decode (SALT_TEXT, Salt,     Salt_Last, Salt_Valid);
            Sparrow.Base64_Decode (HASH_TEXT, Expected, Hash_Last, Hash_Valid);
            return Salt_Valid and then Hash_Valid and then Salt_Last >= MIN_SALT and then Hash_Last in 4..MAX_DERIVED_LENGTH
               and then Constant_Time_Equal (Derive (PARTS.Kind, Password, Salt (1..Salt_Last), Hash_Last, PARTS.Using, PARTS.Fallback),
                                             Expected (1..Hash_Last));
         end;
      end;

   function Needs_Rehash (Stored   : Str;
                          Using    : Password_Cost          := DEFAULT_PASSWORD_COST;
                          Fallback : Password_Fallback_Cost := DEFAULT_PASSWORD_FALLBACK) return Boolean
      is (declare
            PARTS : constant Parsed := Parse (Stored);
          begin
            (if not PARTS.Valid or else PARTS.Kind /= Preferred_Password_Algorithm then True
             else (case PARTS.Kind is
                     when Argon2id_Password => PARTS.Using    /= Using,
                     when Scrypt_Password   => PARTS.Fallback /= Fallback)));



   EVP_PKEY_RSA        : constant := 6;
   EVP_PKEY_EC         : constant := 408;
   EVP_PKEY_PUBLIC_KEY : constant := 16#86#;
   MIN_RSA_BITS        : constant := 2048;
   MAX_RSA_BYTES       : constant := 2048;
   MAX_EXPONENT_BYTES  : constant := 8;
   MAX_PEM             : constant := 1_000_000;
   MAX_SIGNATURE       : constant := 1024;
   MAX_DER             : constant := 80;
   POINT_BYTES         : constant := 32;
   GROUP_LENGTH        : constant := 32;
   UNCOMPRESSED        : constant Char := Char'Val (4);

   N_NAME     : aliased constant Str := "n"     & NUL;
   E_NAME     : aliased constant Str := "e"     & NUL;
   GROUP_NAME : aliased constant Str := "group" & NUL;
   POINT_NAME : aliased constant Str := "pub"   & NUL;
   P256_NAME  : aliased constant Str := "P-256" & NUL;
   RSA_NAME   : aliased constant Str := "RSA"   & NUL;
   EC_NAME    : aliased constant Str := "EC"    & NUL;

   -- TODO: BUG-1: names and key bytes go through Start_Of; a C import of an unconstrained array also passes its bounds.
   function  EVP_PKEY_CTX_new_from_name     (Library, Name, Properties : Address)                                 return Address
      with Import, Convention => C, External_Name => "EVP_PKEY_CTX_new_from_name";
   procedure EVP_PKEY_CTX_free              (Context : Address)
      with Import, Convention => C, External_Name => "EVP_PKEY_CTX_free";
   function  EVP_PKEY_fromdata_init         (Context : Address)                                                   return int
      with Import, Convention => C, External_Name => "EVP_PKEY_fromdata_init";
   function  EVP_PKEY_fromdata              (Context : Address; Key : access Address; Selection : int; Parameters : Address)
      return int
      with Import, Convention => C, External_Name => "EVP_PKEY_fromdata";
   function  EVP_PKEY_new_raw_public_key    (Kind : int; Engine : Address; Key : Address; Length : size_t)        return Address
      with Import, Convention => C, External_Name => "EVP_PKEY_new_raw_public_key";
   function  EVP_PKEY_up_ref                (Key : Address)                                                       return int
      with Import, Convention => C, External_Name => "EVP_PKEY_up_ref";
   function  EVP_PKEY_get_id                (Key : Address)                                                       return int
      with Import, Convention => C, External_Name => "EVP_PKEY_get_id";
   function  EVP_PKEY_get_bits              (Key : Address)                                                       return int
      with Import, Convention => C, External_Name => "EVP_PKEY_get_bits";
   function  EVP_PKEY_get_utf8_string_param (Key, Name, Into : Address; Size : size_t; Length : access size_t)    return int
      with Import, Convention => C, External_Name => "EVP_PKEY_get_utf8_string_param";
   function  EVP_sha256                                                                                           return Address
      with Import, Convention => C, External_Name => "EVP_sha256";
   function  EVP_DigestSignInit             (Context, Key_Context, Kind, Engine, Key : Address)                   return int
      with Import, Convention => C, External_Name => "EVP_DigestSignInit";
   function  EVP_DigestSign                 (Context, Into : Address; Length : access size_t; Data : Address; Count : size_t)
      return int
      with Import, Convention => C, External_Name => "EVP_DigestSign";
   function  EVP_DigestVerifyInit           (Context, Key_Context, Kind, Engine, Key : Address)                   return int
      with Import, Convention => C, External_Name => "EVP_DigestVerifyInit";
   function  EVP_DigestVerify               (Context, Signed : Address; Signed_Length : size_t; Data : Address; Count : size_t)
      return int
      with Import, Convention => C, External_Name => "EVP_DigestVerify";
   function  BIO_new_mem_buf                (Data : Address; Length : int)                                        return Address
      with Import, Convention => C, External_Name => "BIO_new_mem_buf";
   function  BIO_free                       (Bio : Address)                                                       return int
      with Import, Convention => C, External_Name => "BIO_free";
   function  PEM_read_bio_PUBKEY            (Bio, Into, Callback, User : Address)                                 return Address
      with Import, Convention => C, External_Name => "PEM_read_bio_PUBKEY";
   function  PEM_read_bio_PrivateKey        (Bio, Into, Callback, User : Address)                                 return Address
      with Import, Convention => C, External_Name => "PEM_read_bio_PrivateKey";
   function  BN_bin2bn                      (Data : Address; Length : int; Into : Address)                        return Address
      with Import, Convention => C, External_Name => "BN_bin2bn";
   procedure BN_free                        (Number : Address)
      with Import, Convention => C, External_Name => "BN_free";
   function  BN_bn2binpad                   (Number : Address; Into : Address; Length : int)                      return int
      with Import, Convention => C, External_Name => "BN_bn2binpad";
   function  ECDSA_SIG_new                                                                                        return Address
      with Import, Convention => C, External_Name => "ECDSA_SIG_new";
   procedure ECDSA_SIG_free                 (Signature : Address)
      with Import, Convention => C, External_Name => "ECDSA_SIG_free";
   function  ECDSA_SIG_set0                 (Signature, R, S : Address)                                           return int
      with Import, Convention => C, External_Name => "ECDSA_SIG_set0";
   function  ECDSA_SIG_get0_r               (Signature : Address)                                                 return Address
      with Import, Convention => C, External_Name => "ECDSA_SIG_get0_r";
   function  ECDSA_SIG_get0_s               (Signature : Address)                                                 return Address
      with Import, Convention => C, External_Name => "ECDSA_SIG_get0_s";
   function  i2d_ECDSA_SIG                  (Signature : Address; Into : access Address)                          return int
      with Import, Convention => C, External_Name => "i2d_ECDSA_SIG";
   function  d2i_ECDSA_SIG                  (Into : Address; From : access Address; Length : long)                return Address
      with Import, Convention => C, External_Name => "d2i_ECDSA_SIG";

   ----------------
   -- References --
   ----------------

   procedure Adjust (This : in out Key_Reference) is
      begin
         if This.Handle /= Null_Address and then EVP_PKEY_up_ref (This.Handle) /= 1 then
            This.Handle := Null_Address;
            This.Kind   := None;
         end if;
      end;

   procedure Finalize (This : in out Key_Reference) is
      begin
         if This.Handle = Null_Address then return; end if;
         EVP_PKEY_free (This.Handle);
         This.Handle := Null_Address;
         This.Kind   := None;
      end;

   function Kind (Key : Public_Key)  return Key_Kind is (Key.Reference.Kind);
   function Kind (Key : Private_Key) return Key_Kind is (Key.Reference.Kind);

   function Group_Of (Handle : Address) return Str is
      Group  : aliased Str (1..GROUP_LENGTH) := (others => NUL);
      Length : aliased size_t := 0;
      begin
         return (if EVP_PKEY_get_utf8_string_param (Handle, GROUP_NAME'Address, Group'Address, Group'Length, Length'Access) = 1
                 then From_C (Group'Address) else "");
      end;

   function Kind_Found (Handle : Address) return Key_Kind
      is (if Handle = Null_Address then None
          else (case EVP_PKEY_get_id (Handle) is
                  when EVP_PKEY_RSA     => (if EVP_PKEY_get_bits (Handle) >= MIN_RSA_BITS then Rsa else None),
                  when EVP_PKEY_EC      => (declare
                                              GROUP : constant Str := Group_Of (Handle);
                                            begin
                                              (if GROUP = "prime256v1" or else GROUP = "P-256" then Ec_P256 else None)),
                  when EVP_PKEY_ED25519 => Ed25519,
                  when others           => None));

   function Reference_To (Handle : Address) return Key_Reference is
      FOUND : constant Key_Kind := Kind_Found (Handle);
      begin
         if FOUND = None then
            if Handle /= Null_Address then EVP_PKEY_free (Handle); end if;
            Clear_Errors;
            return NO_REFERENCE;
         end if;
         return (Ada.Finalization.Controlled with Handle => Handle, Kind => FOUND);
      end;

   function Public_From  (Handle : Address) return Public_Key  is ((Reference => Reference_To (Handle)));
   function Private_From (Handle : Address) return Private_Key is ((Reference => Reference_To (Handle)));

   ----------------
   -- Public_Key --
   ----------------

   function From_Data (Name : Str; Parameters : Parameter_List) return Address is
      CONTEXT : constant Address := EVP_PKEY_CTX_new_from_name (Null_Address, Name'Address, Null_Address);
      Result  : aliased Address  := Null_Address;
      begin
         if CONTEXT = Null_Address then return Null_Address; end if;
         if EVP_PKEY_fromdata_init (CONTEXT) /= 1
            or else EVP_PKEY_fromdata (CONTEXT, Result'Access, EVP_PKEY_PUBLIC_KEY, Parameters'Address) /= 1
         then
            Result := Null_Address;
         end if;
         EVP_PKEY_CTX_free (CONTEXT);
         return Result;
      end;

   function Native_Order (Number : Str) return Str is (Str'(for I in 1..Number'Length => Number (Number'Last - (I - 1))));

   function Rsa_Key (Modulus, Exponent : Str) return Public_Key is
      N : aliased constant Str := Native_Order (Modulus);
      E : aliased constant Str := Native_Order (Exponent);
      begin
         if Modulus'Length not in 1..MAX_RSA_BYTES or else Exponent'Length not in 1..MAX_EXPONENT_BYTES then
            return NO_PUBLIC_KEY;
         end if;
         return Public_From (From_Data (RSA_NAME, (Unsigned_Bytes (N_NAME, N), Unsigned_Bytes (E_NAME, E), END_OF_LIST)));
      end;

   function Ec_P256_Key (X, Y : Str) return Public_Key is
      POINT : aliased constant Str := UNCOMPRESSED & X & Y;
      begin
         if X'Length /= POINT_BYTES or else Y'Length /= POINT_BYTES then return NO_PUBLIC_KEY; end if;
         return Public_From (From_Data (EC_NAME, (Text (GROUP_NAME, P256_NAME), Octets (POINT_NAME, POINT), END_OF_LIST)));
      end;

   function Ed25519_Key (X : Str) return Public_Key
      is (if X'Length /= POINT_BYTES then NO_PUBLIC_KEY
          else Public_From (EVP_PKEY_new_raw_public_key (EVP_PKEY_ED25519, Null_Address, Start_Of (X), POINT_BYTES)));

   type Pem_Reader is access function (Bio, Into, Callback, User : Address) return Address with Convention => C;

   function Read_Pem (Text : Str; Reader : Pem_Reader) return Address is
      Bio    : Address;
      Result : Address := Null_Address;
      begin
         if Text'Length not in 1..MAX_PEM then return Null_Address; end if;
         Bio := BIO_new_mem_buf (Start_Of (Text), int (Text'Length));
         if Bio = Null_Address then return Null_Address; end if;
         Result := Reader (Bio, Null_Address, Null_Address, Null_Address);
         if BIO_free (Bio) /= 1 then null; end if;
         return Result;
      end;

   function From_Pem         (Text : Str) return Public_Key  is (Public_From  (Read_Pem (Text, PEM_read_bio_PUBKEY'Access)));
   function Private_From_Pem (Text : Str) return Private_Key is (Private_From (Read_Pem (Text, PEM_read_bio_PrivateKey'Access)));
   function Public_Of        (Key : Private_Key) return Public_Key is ((Reference => Key.Reference));

   function Ed25519_Private (Seed : Str) return Private_Key
      is (if Seed'Length /= POINT_BYTES then (Reference => NO_REFERENCE)
          else Private_From (EVP_PKEY_new_raw_private_key (EVP_PKEY_ED25519, Null_Address, Start_Of (Seed), POINT_BYTES)));

   -----------
   -- Ecdsa --
   -----------

   function Der_Of (Raw : Str) return Str is
      SIGNATURE : constant Address := ECDSA_SIG_new;
      R, S      : Address;
      begin
         if SIGNATURE = Null_Address then Fail ("ECDSA_SIG_new"); end if;
         R := BN_bin2bn (Start_Of (Raw),                                        POINT_BYTES, Null_Address);
         S := BN_bin2bn (Start_Of (Raw (Raw'First + POINT_BYTES..Raw'Last)), POINT_BYTES, Null_Address);
         if R = Null_Address or else S = Null_Address or else ECDSA_SIG_set0 (SIGNATURE, R, S) /= 1 then
            BN_free (R);
            BN_free (S);
            ECDSA_SIG_free (SIGNATURE);
            Fail ("ECDSA_SIG_set0");
         end if;
         declare
            Result : aliased Str (1..MAX_DER);
            Cursor : aliased Address := Result'Address;
            LENGTH : constant int    := i2d_ECDSA_SIG (SIGNATURE, Cursor'Access);
         begin
            ECDSA_SIG_free (SIGNATURE);
            if LENGTH not in 1..Result'Length then Fail ("i2d_ECDSA_SIG"); end if;
            return Result (1..Natural (LENGTH));
         end;
      end;

   function Raw_Of (Der : Str) return Str is
      Cursor    : aliased Address := Start_Of (Der);
      SIGNATURE : constant Address := d2i_ECDSA_SIG (Null_Address, Cursor'Access, long (Der'Length));
      Result    : Str (1..2 * POINT_BYTES);
      begin
         if SIGNATURE = Null_Address then Fail ("d2i_ECDSA_SIG"); end if;
         if BN_bn2binpad (ECDSA_SIG_get0_r (SIGNATURE), Result (1)'Address, POINT_BYTES) /= POINT_BYTES
            or else BN_bn2binpad (ECDSA_SIG_get0_s (SIGNATURE), Result (POINT_BYTES + 1)'Address, POINT_BYTES) /= POINT_BYTES
         then
            ECDSA_SIG_free (SIGNATURE);
            Fail ("BN_bn2binpad");
         end if;
         ECDSA_SIG_free (SIGNATURE);
         return Result;
      end;

   ---------------------
   -- Verify_And_Sign --
   ---------------------

   function Digest_For (Kind : Key_Kind) return Address is (if Kind = Ed25519 then Null_Address else EVP_sha256);

   function Verify (Key : Public_Key; Message, Signed : Str) return Boolean is
      KIND    : constant Key_Kind := Key.Reference.Kind;
      Context : Address;
      Status  : int := 0;
      begin
         if KIND = None or else Signed'Length = 0 or else (KIND in Ec_P256 | Ed25519 and then Signed'Length /= 2 * POINT_BYTES) then
            return False;
         end if;
         declare
            CHECKED : constant Str := (if KIND = Ec_P256 then Der_Of (Signed) else Signed);
         begin
            Context := EVP_MD_CTX_new;
            if Context /= Null_Address
               and then EVP_DigestVerifyInit (Context, Null_Address, Digest_For (KIND), Null_Address, Key.Reference.Handle) = 1
            then
               Status := EVP_DigestVerify (Context, Start_Of (CHECKED), CHECKED'Length, Start_Of (Message), Message'Length);
            end if;
            EVP_MD_CTX_free (Context);
         end;
         if Status /= 1 then Clear_Errors; end if;
         return Status = 1;
      end;

   function Sign (Key : Private_Key; Message : Str) return Str is
      KIND    : constant Key_Kind := Key.Reference.Kind;
      CONTEXT : constant Address  := EVP_MD_CTX_new;
      Result  : aliased Str (1..MAX_SIGNATURE);
      Length  : aliased size_t := Result'Length;
      Status  : int := 0;
      begin
         if CONTEXT /= Null_Address
            and then EVP_DigestSignInit (CONTEXT, Null_Address, Digest_For (KIND), Null_Address, Key.Reference.Handle) = 1
         then
            Status := EVP_DigestSign (CONTEXT, Result'Address, Length'Access, Start_Of (Message), Message'Length);
         end if;
         EVP_MD_CTX_free (CONTEXT);
         if Status /= 1 then Fail ("EVP_DigestSign"); end if;
         return (if KIND = Ec_P256 then Raw_Of (Result (1..Natural (Length))) else Str'(Result (1..Natural (Length))));
      end;

   begin
      declare
         PROBLEM : constant Str := Version_Problem (Long (OpenSSL_version_num), From_C (OpenSSL_version (0)));
      begin
         if PROBLEM /= "" then
            Sparrow.Write_Error ("sparrow: " & PROBLEM & LF);
            Sparrow.Quit (1);
         end if;
      end;
end;
