--  Small text routines shared by the protocol code: the checked conversions between bytes and UTF8_String,
--  spans, decimal numbers, case-insensitive comparison and percent-decoding.

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Encoding is

   --  A range of some text's bytes; First > Last when empty. Parsers return spans instead of copies.
   type Span is record
      First : Positive := 1;
      Last  : Natural := 0;
   end record;

   Empty : constant Span := (First => 1, Last => 0);

   function Length (Item : Span) return Natural is (if Item.Last < Item.First then 0 else Item.Last - Item.First + 1);

   --  Empty, or inside Source.
   function Within (Item : Span; Source : Str) return Boolean is
     (Length (Item) = 0 or else (Item.First >= Source'First and then Item.Last <= Source'Last));

   --  The bytes of Source that Item covers; "" when Item is empty.
   function Slice (Source : Str; Item : Span) return Str;

   ---------------------------------------------------------------------------------------------------------------
   --  bytes and text

   --  Well-formed UTF-8: no overlong forms, no surrogates, nothing past U+10FFFF, no sequence cut short.
   function Valid_Utf8 (Source : Str) return Boolean;

   --  The one sound way from bytes to text: check Valid_Utf8 first.
   function To_UTF8 (Source : Str) return Str_UTF8;

   function To_Bytes (Source : Str_UTF8) return Str;

   --  Text given as Unicode code points, the way to write text that is not plain ASCII, since a source file is.
   --  Code points that are not characters (surrogates, past U+10FFFF) become U+FFFD.
   type Code_Points is array (Positive range <>) of Natural;
   function From_Unicode (Source : Code_Points) return Str_UTF8;

   --  Text in Ada's own encoding (Latin-1: what 'Image and Text_IO deal in) as UTF-8, and back. Characters
   --  past U+00FF have no Latin-1 form: Valid is False then, and when Into is too short.
   function Encode_Latin_1 (Source : Str) return Str_UTF8;

   procedure Decode_Latin_1 (Source : Str_UTF8; Into : in out Str; Last : in out Natural; Valid : in out Boolean);

   ---------------------------------------------------------------------------------------------------------------
   --  numbers

   --  Decimal digits, with a leading '-' when negative.
   function Decimal_Image (Value : Long) return Str;

   --  An optional '-' then digits, nothing else. Valid is False (and Value 0) for anything else or on overflow.
   procedure Parse_Decimal (Source : Str; Value : in out Long; Valid : in out Boolean);

   ---------------------------------------------------------------------------------------------------------------
   --  comparison

   --  Equality with ASCII letters compared without case (header names, schemes).
   function Equal_Ignoring_Case (Left, Right : Str) return Boolean;

   ---------------------------------------------------------------------------------------------------------------
   --  percent-encoding (RFC 3986), for request targets, query strings and form bodies

   --  Into (Into'First .. Last) receives Source with every %XX resolved; '+' becomes a space when Plus_Is_Space
   --  (query strings and forms). Valid is False on a broken escape or when Into is too short; the decoded text
   --  is never longer than Source.
   procedure Percent_Decode
     (Source        : Str;
      Into          : in out Str;
      Last          : in out Natural;
      Valid         : in out Boolean;
      Plus_Is_Space : Boolean := False);

   --  The value of Name in a query string or form body (a=1&b=2), still encoded; Empty when absent. Names are
   --  compared as written (not decoded).
   function Query_Value (Query : Str; Name : Str) return Span;

end Sparrow.Encoding;
