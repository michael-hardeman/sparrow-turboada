--  Base64 (RFC 4648): the standard alphabet with padding and the URL alphabet without padding.

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Base64 is

   type Alphabet is (Standard, Url_Safe);

   --  Standard output is padded with '=' to a multiple of four; Url_Safe output is not padded.
   function Encode (Data : Str; Using : Alphabet := Standard) return Str;

   --  The most bytes Decode can produce from Text_Length characters.
   function Decoded_Length (Text_Length : Natural) return Natural is ((Text_Length + 3) / 4 * 3);

   --  Data (Data'First .. Last) receives the bytes. Valid is False on a character outside the alphabet, an
   --  impossible length, or when Data is too short.
   procedure Decode
     (Text  : Str;
      Data  : in out Str;
      Last  : in out Natural;
      Valid : in out Boolean;
      Using : Alphabet := Standard);

end Sparrow.Base64;
