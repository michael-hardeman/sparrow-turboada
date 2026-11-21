with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Crypto.Random is

  ------------
  -- Random --
  ------------

  procedure Fill  (Into : in out Str);
  procedure Token (Byte_Count : Positive; Into : in out Str; Last : in out Natural);

end;
