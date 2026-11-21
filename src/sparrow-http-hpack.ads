with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Hpack is

  TABLE_CAPACITY : constant := 4096;

  type Decoder is private;
  type Outcome is (Decoded, Malformed, Too_Large);

  type Field is record
      Name_First  : Positive := 1;
      Name_Last   : Natural  := 0;
      Value_First : Positive := 1;
      Value_Last  : Natural  := 0;
    end record;

  type Field_Array is array (Positive range <>) of Field;

  function New_Decoder return Decoder;

  function Within (Item : Field; Last : Natural) return Boolean is
    (Item.Name_First - 1 <= Item.Name_Last and then Item.Name_Last <= Last
       and then Item.Value_First - 1 <= Item.Value_Last and then Item.Value_Last <= Last);

  procedure Decode (This      : in out Decoder;
                    Block     : Str;
                    Text      : in out Str;
                    Text_Last : in out Natural;
                    Fields    : in out Field_Array;
                    Count     : in out Natural;
                    Result    : in out Outcome);

  procedure Encode_Status  (Into : in out Buffer; Status : Status_Code);
  procedure Encode_Field   (Into : in out Buffer; Name, Value : Str);
  procedure Encode_Integer (Into : in out Buffer; Value : Natural; Prefix_Bits : Positive; Flags : Natural);
  procedure Decode_Huffman (Source : Str; Text : in out Str; Last : in out Natural; Result : in out Outcome);

private

  MAX_ENTRIES : constant := TABLE_CAPACITY / 32;

  type Ring_Position  is mod TABLE_CAPACITY;
  type Entry_Position is mod MAX_ENTRIES;

  subtype Table_Size is Natural range 0..TABLE_CAPACITY;

  type Table_Entry is record
      Start        : Ring_Position := 0;
      Name_Length  : Table_Size    := 0;
      Value_Length : Table_Size    := 0;
    end record;

  type Byte_Ring  is array (Ring_Position)  of Char;
  type Entry_Ring is array (Entry_Position) of Table_Entry;

  type Decoder is record
      Bytes     : Byte_Ring                    := (others => ' ');
      Next_Byte : Ring_Position                := 0;
      Entries   : Entry_Ring;
      Newest    : Entry_Position               := Entry_Position'Last;
      Count     : Natural range 0..MAX_ENTRIES := 0;
      Size      : Table_Size                   := 0;
      Max_Size  : Table_Size                   := TABLE_CAPACITY;
    end record;

  function New_Decoder return Decoder is ((others => <>));

end;
