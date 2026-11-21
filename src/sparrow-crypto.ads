with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto is

  pragma Dynamic_Library ("libcrypto.so.3", "libcrypto.so", "libcrypto-3-x64.dll", "libcrypto.3.dylib");

  Crypto_Error : exception;

  -------------
  -- Version --
  -------------

  MINIMUM_VERSION : constant := 16#3000_0000#;
  NAME_SHOWN      : constant := 256;

  function Version_Problem (Version : Long; Name : Str) return Str is
    (if Version >= MINIMUM_VERSION then ""
     else "Sparrow needs OpenSSL 3.0 or later, and this program loaded "
          & Name (Name'First..Name'First - 1 + Integer'Min (Name'Length, NAME_SHOWN))
          & ". Install or update the system's OpenSSL package (libssl, openssl@3), then start it again.");

  -------------
  -- Digests --
  -------------

  type Digest_Algorithm is (Sha256, Sha384, Sha512, Sha3_256, Blake2b_512, Sha1);

  function Digest_Length (Algorithm : Digest_Algorithm) return Positive is
    (case Algorithm is
       when Sha1                 => 20,
       when Sha256 | Sha3_256    => 32,
       when Sha384               => 48,
       when Sha512 | Blake2b_512 => 64);

  function Constant_Time_Equal (Left, Right : Str) return Boolean;
  function To_Hex              (Data : Str)        return Str;

end;
