with Unchecked_Deallocation;
with Sparrow.Encoding;
with Sparrow.IO.Process;
with Sparrow.Metrics;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package body Sparrow.Logs is

  HEX_DIGITS     : constant Str := "0123456789abcdef";
  MAX_STACK_LINE : constant     := 16_384;
  FIXED_PART     : constant     := 96;
  START_PART     : constant     := 64;
  FIELD_PART     : constant     := 8;
  LINE_CLOSE     : constant     := 32;
  ESCAPED_WIDTH  : constant     := 6;
  MICRO          : constant     := 1_000_000;

  LEVEL_COLUMNS : constant array (Level) of Str (1..8) := ("DEBUG   ", "INFO    ", "WARNING ", "ERROR   ");

  Threshold_Now : Level  := Info_Level with Atomic;
  Style_Now     : Format := Text with Atomic;
  Sink_Now      : Sink   := null;

  ------------
  -- Fields --
  ------------

  function "&" (Left, Right : Fields) return Fields is (Fields (Str (Left) & Str (Right)));

  function Is_Clean (Text : Str) return Boolean is (for all Symbol of Text => Symbol not in FIELD_START | FIELD_MIDDLE);

  function Clean (Text : Str) return Str is
    Result : Str := Text;
    begin
      for Symbol of Result loop
        if Symbol in FIELD_START | FIELD_MIDDLE then Symbol := '?'; end if;
      end loop;
      return Result;
    end;

  function Make (Name : Str; Kind : Char; Value : Str) return Fields is
    (if Is_Clean (Name) and then Is_Clean (Value) then Fields (FIELD_START & Name & FIELD_MIDDLE & Kind & Value)
     else Fields (FIELD_START & Clean (Name) & FIELD_MIDDLE & Kind & Clean (Value)));

  function Milliseconds_Image (Value : Duration) return Str is
    (declare
       MICROS : constant Long := Long (Value * MICRO);
       PART   : constant Str  := Encoding.Decimal_Image (abs MICROS mod 1000 + 1000);
     begin
       (if MICROS < 0 then "-" else "") & Encoding.Decimal_Image (abs MICROS / 1000) & "." & PART (PART'First + 1..PART'Last));

  function Field (Name : Str; Value : Str)      return Fields is (Make (Name, 's', Value));
  function Field (Name : Str; Value : Long)     return Fields is (Make (Name, 'n', Encoding.Decimal_Image (Value)));
  function Field (Name : Str; Value : Boolean)  return Fields is (Make (Name, 'b', (if Value then "true" else "false")));
  function Field (Name : Str; Value : Duration) return Fields is (Make (Name, 'n', Milliseconds_Image (Value)));

  function Enabled (At_Level : Level) return Boolean is (At_Level >= Threshold_Now);

  procedure Configure (Threshold : Level := Info_Level; Style : Format := Text) is
    begin
      Threshold_Now := Threshold;
      Style_Now     := Style;
    end;

  procedure Set_Sink (To : Sink) is
    begin
      Sink_Now := To;
    end;

  procedure Flush is null;

  procedure Configure_Output (Buffered       : Boolean         := True;
                              Flush_Interval : Duration        := 0.05;
                              On_Overflow    : Overflow_Policy := Wait) is null;

  ----------------
  -- Formatting --
  ----------------

  procedure Put (Into : in out Str; Last : in out Natural; Part : Str) is
    begin
      Into (Last + 1..Last + Part'Length) := Part;
      Last                                := Last + Part'Length;
    end;

  procedure Put (Into : in out Str; Last : in out Natural; Symbol : Char) is
    begin
      Last        := Last + 1;
      Into (Last) := Symbol;
    end;

  procedure Put_Code (Into : in out Str; Last : in out Natural; Symbol : Char) is
    begin
      Put (Into, Last, "\u00");
      Put (Into, Last, HEX_DIGITS (Char'Pos (Symbol) / 16 + 1));
      Put (Into, Last, HEX_DIGITS (Char'Pos (Symbol) mod 16 + 1));
    end;

  procedure Put_Json (Into : in out Str; Last : in out Natural; Text : Str) is
    VALID : constant Boolean := (for all Symbol of Text => Symbol < Char'Val (128)) or else Encoding.Valid_Utf8 (Text);
    begin
      for Symbol of Text loop
        case Symbol is
          when '"'                                  => Put (Into, Last, "\""");
          when '\'                                  => Put (Into, Last, "\\");
          when LF                                   => Put (Into, Last, "\n");
          when CR                                   => Put (Into, Last, "\r");
          when HT                                   => Put (Into, Last, "\t");
          when NUL..BS | VT..FF | SO..US | DEL      => Put_Code (Into, Last, Symbol);
          when Char'Val (128)..Char'Val (255)       =>
            if VALID then Put (Into, Last, Symbol); else Put_Code (Into, Last, Symbol); end if;
          when others                               => Put (Into, Last, Symbol);
        end case;
      end loop;
    end;

  procedure Put_Quoted (Into : in out Str; Last : in out Natural; Text : Str) is
    begin
      Put (Into, Last, '"');
      Put_Json (Into, Last, Text);
      Put (Into, Last, '"');
    end;

  procedure Put_Text_Value (Into : in out Str; Last : in out Natural; Text : Str) is
    begin
      if Text'Length > 0 and then (for all Symbol of Text => Symbol in '!'..'~' and then Symbol not in '"' | '=' | '\') then
        Put (Into, Last, Text);
      else
        Put_Quoted (Into, Last, Text);
      end if;
    end;

  procedure Put_Message (Into : in out Str; Last : in out Natural; Text : Str) is
    begin
      if (for all Symbol of Text => not Is_Control (Symbol)) then Put (Into, Last, Text); else Put_Json (Into, Last, Text); end if;
    end;

  function Level_Name (At_Level : Level) return Str is
    (case At_Level is
       when Debug_Level   => "debug",
       when Info_Level    => "info",
       when Warning_Level => "warning",
       when Error_Level   => "error");

  function Timestamp return Times.Rfc3339_Text is
    use type Times.Unix_Microseconds;
    Now : Times.Unix_Microseconds;
    begin
      IO.Process.Read_Clock (Now);
      if Now < 0 then return Times.Rfc3339 (Now); end if;
      declare
        MILLIS : constant Natural := Natural (Now mod MICRO / 1000);
      begin
        return Times.Rfc3339 (Now / MICRO * MICRO) (1..20)
               & Str'(Char'Val (48 + MILLIS / 100), Char'Val (48 + MILLIS / 10 mod 10), Char'Val (48 + MILLIS mod 10), 'Z');
      end;
    end;

  procedure Put_Head (Into : in out Str; Last : in out Natural; As_Json : Boolean; At_Level : Level; Message : Str) is
    begin
      if As_Json then
        Put (Into, Last, "{""time"":""");
        Put (Into, Last, Timestamp);
        Put (Into, Last, """,""level"":""");
        Put (Into, Last, Level_Name (At_Level));
        Put (Into, Last, """,""message"":");
        Put_Quoted (Into, Last, Message);
      else
        Put (Into, Last, Timestamp);
        Put (Into, Last, ' ');
        Put (Into, Last, LEVEL_COLUMNS (At_Level));
        Put_Message (Into, Last, Message);
      end if;
    end;

  procedure Put_Name (Into : in out Str; Last : in out Natural; As_Json : Boolean; Name : Str) is
    begin
      if As_Json then
        Put (Into, Last, ',');
        Put_Quoted (Into, Last, Name);
        Put (Into, Last, ':');
      else
        Put (Into, Last, ' ');
        Put_Text_Value (Into, Last, Name);
        Put (Into, Last, '=');
      end if;
    end;

  procedure Put_Text (Into : in out Str; Last : in out Natural; As_Json : Boolean; Value : Str) is
    begin
      if As_Json then Put_Quoted (Into, Last, Value); else Put_Text_Value (Into, Last, Value); end if;
    end;

  procedure Format_Into (Into : in out Str; Last : in out Natural; At_Level : Level; Message : Str; Details : Fields) is
    ITEMS    : Str renames Str (Details);
    AS_JSON  : constant Boolean := Style_Now = Json;
    Position : Natural          := ITEMS'First;
    begin
      Last := Into'First - 1;
      Put_Head (Into, Last, AS_JSON, At_Level, Message);
      while Position <= ITEMS'Last and then ITEMS (Position) = FIELD_START loop
        declare
          Name_Last  : Natural := Position;
          Value_Last : Natural;
        begin
          while Name_Last < ITEMS'Last and then ITEMS (Name_Last + 1) /= FIELD_MIDDLE loop Name_Last := Name_Last + 1; end loop;
          exit when Name_Last + 2 > ITEMS'Last;
          Value_Last := Name_Last + 2;
          while Value_Last < ITEMS'Last and then ITEMS (Value_Last + 1) /= FIELD_START loop Value_Last := Value_Last + 1; end loop;
          Put_Name (Into, Last, AS_JSON, ITEMS (Position + 1..Name_Last));
          if ITEMS (Name_Last + 2) = 's' then
            Put_Text (Into, Last, AS_JSON, ITEMS (Name_Last + 3..Value_Last));
          else
            Put (Into, Last, ITEMS (Name_Last + 3..Value_Last));
          end if;
          Position := Value_Last + 1;
        end;
      end loop;
      if AS_JSON then Put (Into, Last, '}'); end if;
    end;

  function Worst_Length (Message : Str; Details : Fields) return Positive is
    (FIXED_PART + ESCAPED_WIDTH * Message'Length + FIELD_PART * Details'Length);

  function Format_Line (At_Level : Level; Message : Str; Details : Fields := NO_FIELDS) return Str is
    type Text_Access is access Str;
    procedure Free is new Unchecked_Deallocation (Str, Text_Access);
    ROOM : constant Positive := Worst_Length (Message, Details);
    Last : Natural;
    begin
      if ROOM <= MAX_STACK_LINE then
        declare
          Line : Str (1..ROOM);
        begin
          Format_Into (Line, Last, At_Level, Message, Details);
          return Line (1..Last);
        end;
      end if;
      declare
        Line : Text_Access := new Str (1..ROOM);
      begin
        Format_Into (Line.all, Last, At_Level, Message, Details);
        return Result : constant Str := Line (1..Last) do
          Free (Line);
        end return;
      end;
    end;

  procedure Emit (Line : Str; Target : Sink) is
    begin
      if Target = null then IO.Process.Log (Line); else Target (Line); end if;
    end;

  -------------
  -- Logging --
  -------------

  procedure Log (At_Level : Level; Message : Str; Details : Fields := NO_FIELDS) is
    TARGET : constant Sink     := Sink_Now;
    ROOM   : constant Positive := Worst_Length (Message, Details);
    begin
      if At_Level < Threshold_Now then
        return;
      elsif TARGET /= null or else ROOM > MAX_STACK_LINE then
        Emit (Format_Line (At_Level, Message, Details), TARGET);
      else
        declare
          Line : Str (1..ROOM);
          Last : Natural;
        begin
          Format_Into (Line, Last, At_Level, Message, Details);
          IO.Process.Log (Line (1..Last));
        end;
      end if;
    end;

  procedure Log_Six (At_Level : Level; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields) is
    begin
      if Enabled (At_Level) then Log (At_Level, Message, First & Second & Third & Fourth & Fifth & Sixth); end if;
    end;

  procedure Debug (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin
      Log_Six (Debug_Level, Message, First, Second, Third, Fourth, Fifth, Sixth);
    end;

  procedure Info (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin
      Log_Six (Info_Level, Message, First, Second, Third, Fourth, Fifth, Sixth);
    end;

  procedure Warning (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin
      Log_Six (Warning_Level, Message, First, Second, Third, Fourth, Fifth, Sixth);
    end;

  procedure Error (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin
      Log_Six (Error_Level, Message, First, Second, Third, Fourth, Fifth, Sixth);
    end;

  -------------
  -- Builder --
  -------------

  procedure Start (This : in out Line_Builder; At_Level : Level; Message : Str) is
    begin
      This.Last      := 0;
      This.At_Level  := At_Level;
      This.Truncated := False;
      This.As_Json   := Style_Now = Json;
      This.Active    := Enabled (At_Level)
                          and then START_PART + ESCAPED_WIDTH * Message'Length + LINE_CLOSE <= This.Capacity;
      if This.Active then Put_Head (This.Text, This.Last, This.As_Json, At_Level, Message); end if;
    end;

  function Room_For (This : in out Line_Builder; Name_Length, Value_Length : Natural) return Boolean is
    begin
      if This.Active
        and then This.Last + FIELD_PART + ESCAPED_WIDTH * (Name_Length + Value_Length) + LINE_CLOSE > This.Capacity
      then
        This.Truncated := True;
        return False;
      end if;
      return This.Active;
    end;

  procedure Add (This : in out Line_Builder; Name : Str; Value : Str) is
    begin
      if Room_For (This, Name'Length, Value'Length) then
        Put_Name (This.Text, This.Last, This.As_Json, Name);
        Put_Text (This.Text, This.Last, This.As_Json, Value);
      end if;
    end;

  procedure Add_Number (This : in out Line_Builder; Name : Str; Image : Str) is
    begin
      if Room_For (This, Name'Length, Image'Length) then
        Put_Name (This.Text, This.Last, This.As_Json, Name);
        Put (This.Text, This.Last, Image);
      end if;
    end;

  procedure Add (This : in out Line_Builder; Name : Str; Value : Long) is
    begin
      if This.Active then Add_Number (This, Name, Encoding.Decimal_Image (Value)); end if;
    end;

  procedure Add (This : in out Line_Builder; Name : Str; Value : Duration) is
    begin
      if This.Active then Add_Number (This, Name, Milliseconds_Image (Value)); end if;
    end;

  procedure Write (This : in out Line_Builder) is
    begin
      if This.Active then
        This.Active := False;
        if This.Truncated then
          Put (This.Text, This.Last, (if This.As_Json then ",""truncated"":true" else " truncated=true"));
        end if;
        if This.As_Json then Put (This.Text, This.Last, '}'); end if;
        Emit (This.Text (1..This.Last), Sink_Now);
      end if;
    end;

begin
  declare
    WANTED_LEVEL  : constant Str := To_Lower (IO.Process.Environment ("LOG_LEVEL", Default => "info"));
    WANTED_FORMAT : constant Str := To_Lower (IO.Process.Environment ("LOG_FORMAT", Default => "text"));
  begin
    Threshold_Now := (if    WANTED_LEVEL = "debug"               then Debug_Level
                      elsif WANTED_LEVEL in "warning" | "warn"   then Warning_Level
                      elsif WANTED_LEVEL = "error"               then Error_Level
                      else  Info_Level);
    Style_Now     := (if WANTED_FORMAT = "json" then Json else Text);
  end;
end;
