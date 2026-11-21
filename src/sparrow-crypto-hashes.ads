with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Hashes is

  ----------
  -- Hash --
  ----------

  function Hash (Algorithm : Digest_Algorithm; Data : Str) return Str;

end;
