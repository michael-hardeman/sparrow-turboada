with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Base64 is

  ------------
  -- Base64 --
  ------------

  type Alphabet is (Standard, Url_Safe);

  function Encode         (Data : Str; Using : Alphabet := Standard) return Str;
  function Decoded_Length (Text_Length : Natural)                    return Natural is ((Text_Length + 3) / 4 * 3);

  procedure Decode (Text  : Str;
                    Data  : in out Str;
                    Last  : in out Natural;
                    Valid : in out Boolean;
                    Using : Alphabet := Standard);

end;
