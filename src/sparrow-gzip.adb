with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Gzip is

  POLYNOMIAL   : constant Unsigned_32 := 16#EDB8_8320#;
  HEAD_LENGTH  : constant             := 10;
  TRAILER      : constant             := 8;
  PAD_SYMBOL   : constant Char        := 'x';
  FNAME        : constant             := 8;
  UNKNOWN_OS   : constant             := 255;
  DEFLATED     : constant             := 8;

  type Crc_Table is array (Unsigned_8) of Unsigned_32;

  function Crc_Bits (Value : Unsigned_32; Count : Natural := 8) return Unsigned_32 is
    (if Count = 0 then Value
     else Crc_Bits ((if (Value and 1) = 1 then Shift_Right (Value, 1) xor POLYNOMIAL else Shift_Right (Value, 1)), Count - 1));

  TABLE : constant Crc_Table := (for Byte in Unsigned_8 => Crc_Bits (Unsigned_32 (Byte)));

  function Crc_32 (Data : Str; Previous : Unsigned_32 := 0) return Unsigned_32 is
    Value : Unsigned_32 := not Previous;
    begin
      for Item of Data loop
        Value := TABLE (Unsigned_8 (Value and 16#FF#) xor Unsigned_8 (Char'Pos (Item))) xor Shift_Right (Value, 8);
      end loop;
      return not Value;
    end;

  function Little_Endian (Value : Unsigned_32) return Str is
    (Str'(for I in 1..4 => Char'Val (Shift_Right (Value, 8 * (I - 1)) and 16#FF#)));

  function Header (Padding : Natural) return Str is
    (Str'(Char'Val (16#1F#), Char'Val (16#8B#), Char'Val (DEFLATED), Char'Val (if Padding > 0 then FNAME else 0),
          NUL, NUL, NUL, NUL, NUL, Char'Val (UNKNOWN_OS))
     & (if Padding > 0 then Str'(1..Padding => PAD_SYMBOL) & NUL else ""));

  procedure Compress (Work    : in out Deflate.State;
                      Input   : Str;
                      Output  : in out Str;
                      Last    : in out Natural;
                      Fits    : in out Boolean;
                      Padding : Natural := 0) is
    LENGTH    : constant Natural := HEAD_LENGTH + (if Padding > 0 then Padding + 1 else 0);
    Data_Last : Natural;
    begin
      Last := Output'First - 1;
      Fits := False;
      if Output'Length < LENGTH + TRAILER then return; end if;
      Output (Output'First..Output'First + LENGTH - 1) := Header (Padding);
      Deflate.Compress (Work, Input, Output (Output'First + LENGTH..Output'Last - TRAILER), Data_Last, Fits);
      if not Fits then return; end if;
      Output (Data_Last + 1..Data_Last + TRAILER) :=
        Little_Endian (Crc_32 (Input)) & Little_Endian (Unsigned_32 (Input'Length mod 2 ** 32));
      Last := Data_Last + TRAILER;
    end;

end;
