with Interfaces; use Interfaces;
with Interfaces.C;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with System; use System;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Crypto.Key_Derivation is

   use Interfaces.C;   --  here, not in the context clause, which this compiler lets leak to clients

   function PKCS5_PBKDF2_HMAC
     (Password : Address; Password_Length : int; Salt : Address; Salt_Length : int; Iterations : int;
      Kind : Address; Length : int; Into : Address) return int
      with Import, Convention => C, External_Name => "PKCS5_PBKDF2_HMAC";

   function EVP_PBE_scrypt
     (Password : Address; Password_Length : size_t; Salt : Address; Salt_Length : size_t;
      N, R, P, Max_Memory : Unsigned_64; Into : Address; Length : size_t) return int
      with Import, Convention => C, External_Name => "EVP_PBE_scrypt";

   --  OSSL_PARAM entries
   function Octets (Key : Str; Value : Str) return Parameter is
     ((Key => Key'Address, Data_Type => OSSL_PARAM_OCTET_STRING, Data => Start_Of (Value),
       Data_Size => Value'Length, others => <>));
   function Number (Key : Str; Value : System.Address) return Parameter is
     ((Key => Key'Address, Data_Type => OSSL_PARAM_UNSIGNED_INTEGER, Data => Value, Data_Size => 4,
       others => <>));
   function Text (Key : Str; Value : Str) return Parameter is
     ((Key => Key'Address, Data_Type => OSSL_PARAM_UTF8_STRING, Data => Value'Address,
       Data_Size => Value'Length - 1, others => <>));   --  without its NUL
   End_Of_List : constant Parameter := (others => <>);

   Digest_Key   : aliased constant Str := "digest" & Sparrow.NUL;
   Key_Key      : aliased constant Str := "key" & Sparrow.NUL;
   Salt_Key     : aliased constant Str := "salt" & Sparrow.NUL;
   Info_Key     : aliased constant Str := "info" & Sparrow.NUL;
   Pass_Key     : aliased constant Str := "pass" & Sparrow.NUL;
   Iter_Key     : aliased constant Str := "iter" & Sparrow.NUL;
   Memcost_Key  : aliased constant Str := "memcost" & Sparrow.NUL;
   Lanes_Key    : aliased constant Str := "lanes" & Sparrow.NUL;

   Has_Argon2 : constant Boolean := Has_Kdf (Str'("ARGON2ID") & Sparrow.NUL);

   function Argon2_Available return Boolean is (Has_Argon2);

   function Pbkdf2
     (Algorithm  : Digest_Algorithm;
      Password   : Str;
      Salt       : Str;
      Iterations : Positive;
      Length     : Positive) return Str
   is
      Result : aliased Str (1 .. Length);
   begin
      if PKCS5_PBKDF2_HMAC (Start_Of (Password), int (Password'Length), Start_Of (Salt), int (Salt'Length),
                            int (Iterations), Digest_Of (Algorithm), int (Length), Result'Address) /= 1
      then
         Fail ("PKCS5_PBKDF2_HMAC");
      end if;
      return Result;
   end Pbkdf2;

   function Hkdf
     (Algorithm : Digest_Algorithm;
      Secret    : Str;
      Salt      : Str;
      Info      : Str;
      Length    : Positive) return Str
   is
      Name : aliased constant Str := Name_Of (Algorithm);
   begin
      return Derive (Str'("HKDF") & Sparrow.NUL,
                     (Text (Digest_Key, Name), Octets (Key_Key, Secret), Octets (Salt_Key, Salt),
                      Octets (Info_Key, Info), End_Of_List),
                     Length);
   end Hkdf;

   function Scrypt
     (Password    : Str;
      Salt        : Str;
      Length      : Positive;
      Cost        : Scrypt_Cost := 15;
      Block_Size  : Positive := 8;
      Parallelism : Positive := 1) return Str
   is
      N      : constant Unsigned_64 := 2 ** Cost;
      R      : constant Unsigned_64 := Unsigned_64 (Block_Size);
      P      : constant Unsigned_64 := Unsigned_64 (Parallelism);
      Result : aliased Str (1 .. Length);
   begin
      --  The memory bound is what this call needs (OpenSSL's formula) plus slack; its default is only 32 MiB.
      if EVP_PBE_scrypt (Start_Of (Password), Password'Length, Start_Of (Salt), Salt'Length, N, R, P,
                         128 * R * (N + 2 + P) + 2 ** 20, Result'Address, size_t (Length)) /= 1
      then
         Fail ("EVP_PBE_scrypt");
      end if;
      return Result;
   end Scrypt;

   function Argon2id
     (Password   : Str;
      Salt       : Str;
      Length     : Positive;
      Memory     : Argon2_Memory;
      Iterations : Argon2_Iterations;
      Lanes      : Argon2_Lanes := 1) return Str
   is
      Memory_Value     : aliased constant Unsigned_32 := Unsigned_32 (Memory);
      Iterations_Value : aliased constant Unsigned_32 := Unsigned_32 (Iterations);
      Lanes_Value      : aliased constant Unsigned_32 := Unsigned_32 (Lanes);
   begin
      --  One thread computes all lanes: more needs OSSL_set_max_threads, and the server has its own workers.
      return Derive (Str'("ARGON2ID") & Sparrow.NUL,
                     (Octets (Pass_Key, Password), Octets (Salt_Key, Salt), Number (Iter_Key, Iterations_Value'Address),
                      Number (Memcost_Key, Memory_Value'Address), Number (Lanes_Key, Lanes_Value'Address), End_Of_List),
                     Length);
   end Argon2id;

end Sparrow.Crypto.Key_Derivation;
