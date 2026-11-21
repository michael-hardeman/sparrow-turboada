with Interfaces.C;
with System;                   use System;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with Sparrow.Strings;          use Sparrow.Strings;

package body Sparrow.Crypto.Ciphers is

  use Interfaces.C;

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

  function Cipher_Of (Algorithm : Aead_Algorithm) return Address is
    (case Algorithm is
       when Aes_256_Gcm       => EVP_aes_256_gcm,
       when Chacha20_Poly1305 => EVP_chacha20_poly1305);

  function Update (Context, Into : Address; Written : access int; Data : Str) return Boolean is
    (Data'Length = 0 or else EVP_CipherUpdate (Context, Into, Written, Data'Address, int (Data'Length)) = 1);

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

end;
