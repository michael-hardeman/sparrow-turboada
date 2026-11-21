--  Authenticated encryption: AES-256-GCM and ChaCha20-Poly1305, each with a 32-byte key, a 12-byte nonce and a
--  16-byte tag.
--
--  A nonce must never repeat under one key. Draw it with Sparrow.Crypto.Random.Fill and store it beside the
--  sealed text; with random nonces, rotate a key before it has sealed about 2 ** 32 messages.
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Crypto.Ciphers is

   type Aead_Algorithm is (Aes_256_Gcm, Chacha20_Poly1305);

   subtype Key_Bytes is Str (1 .. 32);
   subtype Nonce_Bytes is Str (1 .. 12);
   Tag_Length : constant := 16;
   Max_Length : constant := 2 ** 30;

   --  Plain encrypted, followed by the tag, which also covers Associated (sent or known in the clear).
   function Seal
     (Algorithm  : Aead_Algorithm;
      Key        : Key_Bytes;
      Nonce      : Nonce_Bytes;
      Plain      : Str;
      Associated : Str := "") return Str;

   --  The plain text of Sealed into Plain (First .. Last), or Valid = False when the tag does not match: the
   --  wrong key, nonce or associated data, or a changed text. Plain is cleared then.
   procedure Open
     (Algorithm  : Aead_Algorithm;
      Key        : Key_Bytes;
      Nonce      : Nonce_Bytes;
      Sealed     : Str;
      Plain      : in out Str;
      Last       : in out Natural;
      Valid      : in out Boolean;
      Associated : Str := "");

end Sparrow.Crypto.Ciphers;
