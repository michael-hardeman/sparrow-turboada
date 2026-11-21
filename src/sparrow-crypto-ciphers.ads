with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Ciphers is

  ----------
  -- Aead --
  ----------

  type Aead_Algorithm is (Aes_256_Gcm, Chacha20_Poly1305);

  subtype Key_Bytes   is Str (1..32);
  subtype Nonce_Bytes is Str (1..12);

  TAG_LENGTH : constant := 16;
  MAX_LENGTH : constant := 2 ** 30;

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

end;
