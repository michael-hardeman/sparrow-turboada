--  gzip (RFC 1952): DEFLATE with a header and a CRC-32 trailer, as HTTP's Content-Encoding: gzip carries it.
--
--  SPARK: no run-time errors, and nothing is written outside Output.
with Interfaces; use Interfaces;
with Sparrow.Deflate;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Gzip is

   --  Bytes a gzip member adds around its DEFLATE data, padding aside.
   Overhead : constant := 18;

   --  Input as one gzip member in Output (Output'First .. Last); Fits is False when it does not fit. Padding
   --  bytes go into the header's file-name field, which decoders skip: a random amount makes the length of a
   --  compressed response a worse guide to its content (a defense against BREACH-style guessing).
   procedure Compress
     (Work    : in out Deflate.State;
      Input   : Str;
      Output  : in out Str;
      Last    : in out Natural;
      Fits    : in out Boolean;
      Padding : Natural := 0);

   --  The CRC-32 of Data (ISO 3309, as gzip, zlib and PNG use it), continued from Previous.
   function Crc_32 (Data : Str; Previous : Unsigned_32 := 0) return Unsigned_32;

end Sparrow.Gzip;
