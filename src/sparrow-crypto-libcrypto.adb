with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Crypto.Libcrypto is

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

  function Digest_Of (Algorithm : Digest_Algorithm) return Address is
    (case Algorithm is
       when Sha256      => EVP_sha256,
       when Sha384      => EVP_sha384,
       when Sha512      => EVP_sha512,
       when Sha3_256    => EVP_sha3_256,
       when Blake2b_512 => EVP_blake2b512,
       when Sha1        => EVP_sha1);

  function Name_Of (Algorithm : Digest_Algorithm) return Str is
    (Str'(case Algorithm is
            when Sha256      => "SHA2-256",
            when Sha384      => "SHA2-384",
            when Sha512      => "SHA2-512",
            when Sha3_256    => "SHA3-256",
            when Blake2b_512 => "BLAKE2B-512",
            when Sha1        => "SHA1") & NUL);

  ----------------
  -- Parameters --
  ----------------

  function Entry_Of (Key : Str; Kind : unsigned; Data : Address; Size : Natural) return Parameter is
    ((Key => Key'Address, Data_Type => Kind, Data => Data, Data_Size => size_t (Size), others => <>));

  function Octets         (Key : Str; Value : Str)     return Parameter is
    (Entry_Of (Key, OSSL_PARAM_OCTET_STRING,     Start_Of (Value), Value'Length));
  function Text           (Key : Str; Value : Str)     return Parameter is
    (Entry_Of (Key, OSSL_PARAM_UTF8_STRING,      Value'Address,    Value'Length - 1));
  function Unsigned_Bytes (Key : Str; Value : Str)     return Parameter is
    (Entry_Of (Key, OSSL_PARAM_UNSIGNED_INTEGER, Value'Address,    Value'Length));
  function Number         (Key : Str; Value : Address) return Parameter is
    (Entry_Of (Key, OSSL_PARAM_UNSIGNED_INTEGER, Value,            4));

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
