with Interfaces;      use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Encoding is

  REPLACEMENT : constant Code_Point := 16#FFFD#;

  function Slice (Source : Str; Item : Span) return Str is
    (if Length (Item) = 0 then "" else Str'(Source (Item.First..Item.Last)));

  -----------
  -- UTF-8 --
  -----------

  function Valid_Utf8 (Source : Str) return Boolean is

    function Byte      (Offset : Natural) return Natural is
      (if Offset < Source'Length then Char'Pos (Source (Source'First + Offset)) else 0);
    function Continues (Offset : Natural) return Boolean is (Byte (Offset) in 16#80#..16#BF#);

    function Sequence_Length (Offset : Natural) return Natural is
      (declare
         LEAD   : constant Natural := Byte (Offset);
         SECOND : constant Natural := Byte (Offset + 1);
         TWO    : constant Boolean := Continues (Offset + 1);
         THREE  : constant Boolean := TWO and then Continues (Offset + 2);
         FOUR   : constant Boolean := THREE and then Continues (Offset + 3);
       begin
         (case LEAD is
            when 16#00#..16#7F#                   => 1,
            when 16#C2#..16#DF#                   => (if TWO then 2 else 0),
            when 16#E0#                           => (if THREE and then SECOND >= 16#A0# then 3 else 0),
            when 16#ED#                           => (if THREE and then SECOND <= 16#9F# then 3 else 0),
            when 16#E1#..16#EC# | 16#EE#..16#EF# => (if THREE then 3 else 0),
            when 16#F0#                           => (if FOUR and then SECOND >= 16#90# then 4 else 0),
            when 16#F4#                           => (if FOUR and then SECOND <= 16#8F# then 4 else 0),
            when 16#F1#..16#F3#                   => (if FOUR then 4 else 0),
            when others                           => 0));

    Next : Natural := 0;
    begin
      while Next < Source'Length loop
        declare
          STEP : constant Natural := Sequence_Length (Next);
        begin
          if STEP = 0 then return False; end if;
          Next := Next + STEP;
        end;
      end loop;
      return True;
    end;

  function To_UTF8  (Source : Str)      return Str_UTF8 is (Str_UTF8 (Source));
  function To_Bytes (Source : Str_UTF8) return Str      is (Str (Source));

  function Following (Point : Natural) return Char is (Char'Val (16#80# + Point mod 64));

  function Utf8_Of (Point : Code_Point) return Str is
    (case Point is
       when 0..16#7F#         => Str'(1 => Char'Val (Point)),
       when 16#80#..16#7FF#   => Str'(Char'Val (16#C0# + Point / 64), Following (Point)),
       when 16#800#..16#FFFF# => Str'(Char'Val (16#E0# + Point / 4096), Following (Point / 64), Following (Point)),
       when others            => Str'(Char'Val (16#F0# + Point / 262_144), Following (Point / 4096), Following (Point / 64),
                                      Following (Point)));

  function From_Unicode (Source : Code_Points) return Str_UTF8 is
    Result : Str_Unbound;
    begin
      for Raw of Source loop
        Append (Result, Utf8_Of (if Raw in 16#D800#..16#DFFF# or else Raw > Code_Point'Last then REPLACEMENT else Raw));
      end loop;
      return Str_UTF8 (To_Str (Result));
    end;

  function Encode_Latin_1 (Source : Str) return Str_UTF8 is
    Result : Str_Unbound;
    begin
      for Symbol of Source loop Append (Result, Utf8_Of (Char'Pos (Symbol))); end loop;
      return Str_UTF8 (To_Str (Result));
    end;

  procedure Decode_Latin_1 (Source : Str_UTF8; Into : in out Str; Last : in out Natural; Valid : in out Boolean) is
    Next : Integer := Source'First;
    begin
      Into  := (others => ' ');
      Last  := Into'First - 1;
      Valid := False;
      if Source'Last = Integer'Last then return; end if;
      while Next <= Source'Last loop
        if Last >= Into'Last then return; end if;
        declare
          LEAD : constant Natural := Char'Pos (Source (Next));
          TAIL : constant Natural := (if Next < Source'Last then Char'Pos (Source (Next + 1)) else 0);
        begin
          if LEAD < 16#80# then
            Into (Last + 1) := Char'Val (LEAD);
            Next            := Next + 1;
          elsif LEAD in 16#C2#..16#C3# and then TAIL in 16#80#..16#BF# then
            Into (Last + 1) := Char'Val ((LEAD - 16#C0#) * 64 + TAIL - 16#80#);
            Next            := Next + 2;
          else
            return;
          end if;
          Last := Last + 1;
        end;
      end loop;
      Valid := True;
    end;

  -------------
  -- Numbers --
  -------------

  function Decimal_Image (Value : Long) return Str is
    Text      : Str (1..20);
    First     : Positive    := Text'Last + 1;
    Magnitude : Unsigned_64 := (if Value < 0 then Unsigned_64 (-(Value + 1)) + 1 else Unsigned_64 (Value));
    begin
      loop
        First        := First - 1;
        Text (First) := Char'Val (Char'Pos ('0') + Natural (Magnitude mod 10));
        Magnitude    := Magnitude / 10;
        exit when Magnitude = 0;
      end loop;
      return (if Value < 0 then '-' & Slid (Text (First..Text'Last)) else Slid (Text (First..Text'Last)));
    end;

  procedure Parse_Decimal (Source : Str; Value : in out Long; Valid : in out Boolean) is
    NEGATIVE  : constant Boolean     := Source'Length > 1 and then Source (Source'First) = '-';
    FIRST     : constant Integer     := (if NEGATIVE then Source'First + 1 else Source'First);
    LIMIT     : constant Unsigned_64 := (if NEGATIVE then 2 ** 63 else 2 ** 63 - 1);
    Magnitude : Unsigned_64          := 0;
    begin
      Value := 0;
      Valid := False;
      if FIRST > Source'Last then return; end if;
      for Symbol of Source (FIRST..Source'Last) loop
        if Symbol not in '0'..'9' then return; end if;
        declare
          DIGIT : constant Unsigned_64 := Char'Pos (Symbol) - Char'Pos ('0');
        begin
          if Magnitude > (LIMIT - DIGIT) / 10 then return; end if;
          Magnitude := Magnitude * 10 + DIGIT;
        end;
      end loop;
      Value := (if not NEGATIVE then Long (Magnitude) elsif Magnitude = 2 ** 63 then Long'First else -Long (Magnitude));
      Valid := True;
    end;

  ----------------
  -- Comparison --
  ----------------

  function Equal_Ignoring_Case (Left, Right : Str) return Boolean is
    (Left'Length = Right'Length
       and then (for all Offset in 0..Left'Length - 1 =>
                   To_Lower (Left (Left'First + Offset)) = To_Lower (Right (Right'First + Offset))));

  ----------------------
  -- Percent_Encoding --
  ----------------------

  procedure Percent_Decode (Source        : Str;
                            Into          : in out Str;
                            Last          : in out Natural;
                            Valid         : in out Boolean;
                            Plus_Is_Space : Boolean := False) is
    Next : Integer := Source'First;
    begin
      Into  := (others => ' ');
      Last  := Into'First - 1;
      Valid := False;
      if Source'Last = Integer'Last then return; end if;
      while Next <= Source'Last loop
        if Last >= Into'Last then return; end if;
        Last := Last + 1;
        if Source (Next) = '%' then
          if Next > Source'Last - 2 or else Hex_Value (Source (Next + 1)) < 0 or else Hex_Value (Source (Next + 2)) < 0 then
            return;
          end if;
          Into (Last) := Char'Val (Hex_Value (Source (Next + 1)) * 16 + Hex_Value (Source (Next + 2)));
          Next        := Next + 3;
        else
          Into (Last) := (if Plus_Is_Space and then Source (Next) = '+' then ' ' else Source (Next));
          Next        := Next + 1;
        end if;
      end loop;
      Valid := True;
    end;

  function Query_Value (Query : Str; Name : Str) return Span is
    Start : Positive := Query'First;
    begin
      if Query'Last = Integer'Last then return EMPTY; end if;
      while Start <= Query'Last loop
        declare
          AMPERSAND : constant Natural  := Index (Query (Start..Query'Last), '&');
          STOP      : constant Positive := (if AMPERSAND = 0 then Query'Last + 1 else AMPERSAND);
          EQUALS    : constant Natural  := Index (Query (Start..STOP - 1), '=');
        begin
          if EQUALS = 0 and then STOP > Start and then Query (Start..STOP - 1) = Name then
            return (First => Start, Last => Start - 1);
          elsif EQUALS > 0 and then Query (Start..EQUALS - 1) = Name then
            return (First => EQUALS + 1, Last => STOP - 1);
          end if;
          Start := STOP + 1;
        end;
      end loop;
      return EMPTY;
    end;

end;
