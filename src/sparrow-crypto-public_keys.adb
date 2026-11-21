with Interfaces.C;
with System;                   use System;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with Sparrow.Strings;          use Sparrow.Strings;

package body Sparrow.Crypto.Public_Keys is

  use Interfaces.C;

  EVP_PKEY_RSA        : constant := 6;
  EVP_PKEY_EC         : constant := 408;
  EVP_PKEY_ED25519    : constant := 1087;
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
  function  EVP_PKEY_new_raw_private_key   (Kind : int; Engine : Address; Key : Address; Length : size_t)        return Address
    with Import, Convention => C, External_Name => "EVP_PKEY_new_raw_private_key";
  function  EVP_PKEY_up_ref                (Key : Address)                                                       return int
    with Import, Convention => C, External_Name => "EVP_PKEY_up_ref";
  procedure EVP_PKEY_free                  (Key : Address)
    with Import, Convention => C, External_Name => "EVP_PKEY_free";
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

  function Kind_Found (Handle : Address) return Key_Kind is
    (if Handle = Null_Address then None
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

  function Ed25519_Key (X : Str) return Public_Key is
    (if X'Length /= POINT_BYTES then NO_PUBLIC_KEY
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

  function Ed25519_Private (Seed : Str) return Private_Key is
    (if Seed'Length /= POINT_BYTES then (Reference => NO_REFERENCE)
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

end;
