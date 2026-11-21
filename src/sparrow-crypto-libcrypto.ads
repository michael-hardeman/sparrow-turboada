with Interfaces;      use Interfaces;
with Interfaces.C;
with System;          use System;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Libcrypto is

  use Interfaces.C;

  ---------------
  -- Libcrypto --
  ---------------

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

  type Parameter is record
      Key         : Address  := Null_Address;
      Data_Type   : unsigned := 0;
      Data        : Address  := Null_Address;
      Data_Size   : size_t   := 0;
      Return_Size : size_t   := size_t'Last;
    end record with Convention => C;

  type Parameter_List is array (Positive range <>) of Parameter with Convention => C;

  END_OF_LIST : constant Parameter := (others => <>);

  function Octets         (Key : Str; Value : Str)     return Parameter;
  function Text           (Key : Str; Value : Str)     return Parameter;
  function Unsigned_Bytes (Key : Str; Value : Str)     return Parameter;
  function Number         (Key : Str; Value : Address) return Parameter;

  function Has_Kdf (Name : Str)                                                return Boolean;
  function Derive  (Name : Str; Parameters : Parameter_List; Length : Positive) return Str;

  --------------
  -- Contexts --
  --------------

  function  EVP_MD_CTX_new                    return Address with Import, Convention => C, External_Name => "EVP_MD_CTX_new";
  procedure EVP_MD_CTX_free (Context : Address)                with Import, Convention => C, External_Name => "EVP_MD_CTX_free";

end;
