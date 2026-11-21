with Interfaces;      use Interfaces;
with Sparrow.Deflate;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Gzip is

  OVERHEAD : constant := 18;

  procedure Compress (Work    : in out Deflate.State;
                      Input   : Str;
                      Output  : in out Str;
                      Last    : in out Natural;
                      Fits    : in out Boolean;
                      Padding : Natural := 0);

  function Crc_32 (Data : Str; Previous : Unsigned_32 := 0) return Unsigned_32;

end;
