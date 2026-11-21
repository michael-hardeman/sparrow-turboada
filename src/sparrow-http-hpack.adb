with Interfaces;                use Interfaces;
with Sparrow.Http.Hpack_Tables; use Sparrow.Http.Hpack_Tables;
with Sparrow.Strings;           use Sparrow.Strings;

package body Sparrow.Http.Hpack is

  LARGEST_INTEGER : constant := 2 ** 28;
  ENTRY_OVERHEAD  : constant := 32;
  MAX_CODE_BITS   : constant := 30;
  STATUS_ENTRY    : constant := 8;
  INDEXED         : constant := 128;
  INCREMENTAL     : constant := 64;
  SIZE_UPDATE     : constant := 32;

  -------------------
  -- Dynamic Table --
  -------------------

  function Entry_At (This : Decoder; Offset : Natural) return Table_Entry is
    (This.Entries (This.Newest - Entry_Position'Mod (Offset)));

  procedure Evict_Oldest (This : in out Decoder) is
    OLDEST : constant Table_Entry := Entry_At (This, This.Count - 1);
    FREED  : constant Natural     := OLDEST.Name_Length + OLDEST.Value_Length + ENTRY_OVERHEAD;
    begin
      This.Count := This.Count - 1;
      This.Size  := (if This.Count = 0 or else This.Size < FREED then 0 else This.Size - FREED);
    end;

  procedure Make_Room (This : in out Decoder; Needed : Natural) is
    begin
      while This.Count > 0 and then This.Size > This.Max_Size - Natural'Min (Needed, This.Max_Size) loop
        Evict_Oldest (This);
      end loop;
      if This.Count = 0 then This.Size := 0; end if;
    end;

  procedure Insert (This : in out Decoder; Name, Value : Str) is
    procedure Put (Text : Str) is
      begin
        for Item of Text loop
          This.Bytes (This.Next_Byte) := Item;
          This.Next_Byte              := This.Next_Byte + 1;
        end loop;
      end;
    begin
      if Name'Length > TABLE_CAPACITY
        or else Value'Length > TABLE_CAPACITY - Name'Length
        or else Name'Length + Value'Length + ENTRY_OVERHEAD > This.Max_Size
      then
        This.Count := 0;
        This.Size  := 0;
        return;
      end if;
      declare
        NEEDED : constant Table_Size := Name'Length + Value'Length + ENTRY_OVERHEAD;
      begin
        Make_Room (This, NEEDED);
        if This.Count = MAX_ENTRIES then Evict_Oldest (This); end if;
        This.Newest                := This.Newest + 1;
        This.Entries (This.Newest) := (Start => This.Next_Byte, Name_Length => Name'Length, Value_Length => Value'Length);
        Put (Name);
        Put (Value);
        This.Count := This.Count + 1;
        This.Size  := Table_Size'Min (This.Size + Natural'Min (NEEDED, TABLE_CAPACITY - This.Size), TABLE_CAPACITY);
      end;
    end;

  --------------
  -- Encoding --
  --------------

  procedure Encode_Integer (Into : in out Buffer; Value : Natural; Prefix_Bits : Positive; Flags : Natural) is
    LIMIT : constant Natural := 2 ** Prefix_Bits - 1;
    Rest  : Natural          := Value - Natural'Min (Value, LIMIT);
    begin
      if Value < LIMIT then
        Append (Into, Char'Val ((Flags + Value) mod 256));
      else
        Append (Into, Char'Val ((Flags + LIMIT) mod 256));
        while Rest >= 128 loop
          Append (Into, Char'Val (Rest mod 128 + 128));
          Rest := Rest / 128;
        end loop;
        Append (Into, Char'Val (Rest));
      end if;
    end;

  procedure Encode_String (Into : in out Buffer; Text : Str) is
    begin
      Encode_Integer (Into, Text'Length, 7, 0);
      Append (Into, Text);
    end;

  function Static_Name (Index : Static_Index) return Str is
    (STATIC_TEXT (STATIC_ENTRIES (Index).Name_First..STATIC_ENTRIES (Index).Name_Last));

  function Numeral (Value : Natural) return Char is (Char'Val (Char'Pos ('0') + Value mod 10));

  procedure Encode_Status (Into : in out Buffer; Status : Status_Code) is
    INDEX : constant Natural :=
      (case Status is
         when 200    => 8,
         when 204    => 9,
         when 206    => 10,
         when 304    => 11,
         when 400    => 12,
         when 404    => 13,
         when 500    => 14,
         when others => 0);
    CODE  : constant Natural := Natural (Status);
    begin
      if INDEX > 0 then
        Encode_Integer (Into, INDEX, 7, INDEXED);
      else
        Encode_Integer (Into, STATUS_ENTRY, 4, 0);
        Append (Into, Str'(Char'Val (3), Numeral (CODE / 100), Numeral (CODE / 10), Numeral (CODE)));
      end if;
    end;

  procedure Encode_Field (Into : in out Buffer; Name, Value : Str) is
    Index : Natural := 0;
    begin
      for Candidate in Static_Index loop
        if STATIC_ENTRIES (Candidate).Name_First in STATIC_TEXT'Range
          and then STATIC_ENTRIES (Candidate).Name_Last in STATIC_TEXT'Range
          and then Static_Name (Candidate) = Name
        then
          Index := Natural (Candidate);
          exit;
        end if;
      end loop;
      Encode_Integer (Into, Index, 4, 0);
      if Index = 0 then Encode_String (Into, Name); end if;
      Encode_String (Into, Value);
    end;

  --------------
  -- Decoding --
  --------------

  procedure Decode_Huffman (Source : Str; Text : in out Str; Last : in out Natural; Result : in out Outcome) is
    Code   : Unsigned_32 := 0;
    Length : Natural     := 0;
    begin
      Result := Decoded;
      for Byte of Source loop
        for Bit in reverse 0..7 loop
          Code   := Code * 2 + Unsigned_32 (Char'Pos (Byte) / 2 ** Bit mod 2);
          Length := Length + 1;
          if Length >= Code_Length'First
            and then Code >= Unsigned_32 (FIRST_CODE (Length))
            and then Code - Unsigned_32 (FIRST_CODE (Length)) < Unsigned_32 (CODE_COUNT (Length))
          then
            declare
              POSITION : constant Natural := FIRST_SYMBOL (Length) + Natural (Code - Unsigned_32 (FIRST_CODE (Length)));
            begin
              if POSITION > Symbol'Last or else BY_CODE (POSITION) = END_OF_STRING then
                Result := Malformed;
                return;
              elsif Last = Text'Last then
                Result := Too_Large;
                return;
              end if;
              Last        := Last + 1;
              Text (Last) := Char'Val (BY_CODE (POSITION));
              Code        := 0;
              Length      := 0;
            end;
          elsif Length = MAX_CODE_BITS then
            Result := Malformed;
            return;
          end if;
        end loop;
      end loop;
      if Length > 7 or else Code /= Shift_Left (1, Length) - 1 then Result := Malformed; end if;
    end;

  procedure Decode (This      : in out Decoder;
                    Block     : Str;
                    Text      : in out Str;
                    Text_Last : in out Natural;
                    Fields    : in out Field_Array;
                    Count     : in out Natural;
                    Result    : in out Outcome) is
    SCALE    : constant array (0..3) of Natural := (1, 2 ** 7, 2 ** 14, 2 ** 21);
    Position : Natural := Block'First;
    Seen     : Boolean := False;
    Prefix   : Natural;
    Index    : Natural;
    Valid    : Boolean;
    Current  : Field;

    procedure Read_Integer (Prefix_Bits : Positive; Value : in out Natural; Valid : in out Boolean) is
      LIMIT : constant Natural := 2 ** Prefix_Bits - 1;
      Step  : Natural range 0..3 := 0;
      Byte  : Natural;
      begin
        Value    := Char'Pos (Block (Position)) mod (LIMIT + 1);
        Position := Position + 1;
        Valid    := True;
        if Value < LIMIT then return; end if;
        loop
          Valid := Position <= Block'Last;
          if not Valid then return; end if;
          Byte     := Char'Pos (Block (Position));
          Position := Position + 1;
          Valid    := Byte mod 128 * SCALE (Step) <= LARGEST_INTEGER - Value;
          if not Valid then return; end if;
          Value := Value + Byte mod 128 * SCALE (Step);
          exit when Byte < 128;
          Valid := Step < 3;
          if not Valid then return; end if;
          Step := Step + 1;
        end loop;
      end;

    procedure Append_Text (Source : Str; Status : in out Outcome) with Inline is
      begin
        if Source'Length > Text'Last - Text_Last then
          Status := Too_Large;
        else
          Text (Text_Last + 1..Text_Last + Source'Length) := Source;
          Text_Last                                       := Text_Last + Source'Length;
          Status                                          := Decoded;
        end if;
      end;

    procedure Read_String (Status : in out Outcome) is
      HUFFMAN : constant Boolean := Char'Pos (Block (Position)) >= 128;
      Length  : Natural;
      Valid   : Boolean;
      begin
        Read_Integer (7, Length, Valid);
        if not Valid or else Length > Block'Last + 1 - Position then
          Status := Malformed;
          return;
        end if;
        declare
          FIRST : constant Positive := Position;
          LAST  : constant Natural  := Position + Length - 1;
        begin
          Position := Position + Length;
          if HUFFMAN then
            Decode_Huffman (Block (FIRST..LAST), Text, Text_Last, Status);
          else
            Append_Text (Block (FIRST..LAST), Status);
          end if;
        end;
      end;

    procedure Copy_Entry (Index : Positive; Value_Part : Boolean; Status : in out Outcome) is
      begin
        if Index <= STATIC_SIZE then
          declare
            ITEM  : constant Static_Entry := STATIC_ENTRIES (Static_Index (Index));
            FIRST : constant Natural      := (if Value_Part then ITEM.Value_First else ITEM.Name_First);
            LAST  : constant Natural      := (if Value_Part then ITEM.Value_Last else ITEM.Name_Last);
          begin
            if LAST < FIRST then
              Status := Decoded;
            elsif FIRST not in STATIC_TEXT'Range or else LAST not in STATIC_TEXT'Range then
              Status := Malformed;
            else
              Append_Text (STATIC_TEXT (FIRST..LAST), Status);
            end if;
          end;
        elsif Index - STATIC_SIZE > This.Count then
          Status := Malformed;
        else
          declare
            ITEM   : constant Table_Entry   := Entry_At (This, Index - STATIC_SIZE - 1);
            START  : constant Ring_Position :=
              (if Value_Part then ITEM.Start + Ring_Position'Mod (ITEM.Name_Length) else ITEM.Start);
            LENGTH : constant Table_Size    := (if Value_Part then ITEM.Value_Length else ITEM.Name_Length);
          begin
            if LENGTH > Text'Last - Text_Last then
              Status := Too_Large;
              return;
            end if;
            for Offset in 0..LENGTH - 1 loop
              Text_Last        := Text_Last + 1;
              Text (Text_Last) := This.Bytes (START + Ring_Position'Mod (Offset));
            end loop;
            Status := Decoded;
          end;
        end if;
      end;

    procedure Read_Part (Indexed : Boolean; Value_Part : Boolean; First : in out Positive; Last : in out Natural) with Inline is
      begin
        First := Text_Last + 1;
        if Indexed then
          Copy_Entry (Index, Value_Part, Result);
        elsif Position > Block'Last then
          Result := Malformed;
        else
          Read_String (Result);
        end if;
        Last := Text_Last;
      end;

    begin
      Text      := (others => ' ');
      Text_Last := 0;
      Fields    := (others => (others => <>));
      Count     := 0;
      Result    := Decoded;
      while Position in Block'Range loop
        Prefix := Char'Pos (Block (Position));
        if Prefix in SIZE_UPDATE..INCREMENTAL - 1 then
          Read_Integer (5, Index, Valid);
          if Seen or else not Valid or else Index > TABLE_CAPACITY then
            Result := Malformed;
            return;
          end if;
          This.Max_Size := Index;
          Make_Room (This, 0);
        else
          if Count = Fields'Last then
            Result := Too_Large;
            return;
          end if;
          Seen := True;
          Read_Integer ((if Prefix >= INDEXED then 7 elsif Prefix >= INCREMENTAL then 6 else 4), Index, Valid);
          if not Valid or else (Prefix >= INDEXED and then Index = 0) then
            Result := Malformed;
            return;
          end if;
          Read_Part (Index > 0, Value_Part => False, First => Current.Name_First, Last => Current.Name_Last);
          if Result /= Decoded then return; end if;
          Read_Part (Prefix >= INDEXED, Value_Part => True, First => Current.Value_First, Last => Current.Value_Last);
          if Result /= Decoded then return; end if;
          Count          := Count + 1;
          Fields (Count) := Current;
          if Prefix in INCREMENTAL..INDEXED - 1 then
            Insert (This, Text (Current.Name_First..Current.Name_Last), Text (Current.Value_First..Current.Value_Last));
          end if;
        end if;
      end loop;
    end;

end;
