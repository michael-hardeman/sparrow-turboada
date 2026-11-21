with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Encoding is

  ----------
  -- Span --
  ----------

  type Span is record
      First : Positive := 1;
      Last  : Natural  := 0;
    end record;

  EMPTY : constant Span := (First => 1, Last => 0);

  function Length (Item : Span)               return Natural is (if Item.Last < Item.First then 0 else Item.Last - Item.First + 1);
  function Within (Item : Span; Source : Str) return Boolean is
    (Length (Item) = 0 or else (Item.First >= Source'First and then Item.Last <= Source'Last));
  function Slice  (Source : Str; Item : Span) return Str;

  -----------
  -- UTF-8 --
  -----------

  subtype Code_Point is Natural range 0..16#10_FFFF#;

  type Code_Points is array (Positive range <>) of Natural;

  function Valid_Utf8     (Source : Str)         return Boolean;
  function To_UTF8        (Source : Str)         return Str_UTF8;
  function To_Bytes       (Source : Str_UTF8)    return Str;
  function Utf8_Of        (Point : Code_Point)   return Str;
  function From_Unicode   (Source : Code_Points) return Str_UTF8;
  function Encode_Latin_1 (Source : Str)         return Str_UTF8;

  procedure Decode_Latin_1 (Source : Str_UTF8; Into : in out Str; Last : in out Natural; Valid : in out Boolean);

  -------------
  -- Numbers --
  -------------

  NOT_HEX : constant := -1;

  function Decimal_Image (Value : Long) return Str;
  function Hex_Value     (Symbol : Char) return Integer is
    (case Symbol is
       when '0'..'9' => Char'Pos (Symbol) - Char'Pos ('0'),
       when 'a'..'f' => Char'Pos (Symbol) - Char'Pos ('a') + 10,
       when 'A'..'F' => Char'Pos (Symbol) - Char'Pos ('A') + 10,
       when others   => NOT_HEX);

  procedure Parse_Decimal (Source : Str; Value : in out Long; Valid : in out Boolean);

  ----------------
  -- Comparison --
  ----------------

  function Equal_Ignoring_Case (Left, Right : Str) return Boolean;

  ----------------------
  -- Percent_Encoding --
  ----------------------

  procedure Percent_Decode (Source        : Str;
                            Into          : in out Str;
                            Last          : in out Natural;
                            Valid         : in out Boolean;
                            Plus_Is_Space : Boolean := False);

  function Query_Value (Query : Str; Name : Str) return Span;

end;
