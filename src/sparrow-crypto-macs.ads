with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Macs is

  ----------
  -- Hmac --
  ----------

  type Hmac_Key is private;

  function Hmac         (Algorithm : Digest_Algorithm; Secret : Str; Data : Str) return Str;
  function Hmac         (Key : Hmac_Key; Data : Str)                            return Str;
  function To_Hmac_Key  (Algorithm : Digest_Algorithm; Secret : Str)            return Hmac_Key;
  function Algorithm_Of (Key : Hmac_Key)                                        return Digest_Algorithm;

private

  MAX_SECRET : constant := 144;

  type Hmac_Key is record
      Algorithm : Digest_Algorithm             := Sha256;
      Length    : Natural range 0..MAX_SECRET  := 0;
      Secret    : Str (1..MAX_SECRET)          := (others => NUL);
    end record;

  function Algorithm_Of (Key : Hmac_Key) return Digest_Algorithm is (Key.Algorithm);

end;
