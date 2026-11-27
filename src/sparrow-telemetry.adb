with Unchecked_Deallocation;

package body Sparrow.Telemetry is

   HEX_DIGITS     : constant Str := "0123456789abcdef";
   MAX_STACK_LINE : constant     := 16_384;
   FIXED_PART     : constant     := 96;
   START_PART     : constant     := 64;
   FIELD_PART     : constant     := 8;
   LINE_CLOSE     : constant     := 32;
   ESCAPED_WIDTH  : constant     := 6;
   MICRO          : constant     := 1_000_000;

   LEVEL_COLUMNS : constant array (Log_Level) of Str (1..8) := ("DEBUG   ", "INFO    ", "WARNING ", "ERROR   ");

   Threshold_Now : Log_Level  := Info_Level with Atomic;
   Style_Now     : Log_Format := Text_Logs with Atomic;
   Sink_Now      : Log_Sink   := null;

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

   function Make (Name : Str; Kind : Char; Value : Str) return Fields
      is (if Is_Clean (Name) and then Is_Clean (Value) then Fields (FIELD_START & Name & FIELD_MIDDLE & Kind & Value)
          else Fields (FIELD_START & Clean (Name) & FIELD_MIDDLE & Kind & Clean (Value)));

   function Milliseconds_Image (Value : Duration) return Str
      is (declare
            MICROS : constant Long := Long (Value * MICRO);
            PART   : constant Str  := Sparrow.Image (Long'(abs MICROS mod 1000 + 1000));
          begin
            (if MICROS < 0 then "-" else "") & Sparrow.Image (Long'(abs MICROS / 1000)) & "." & PART (PART'First + 1..PART'Last));

   function Field (Name : Str; Value : Str)      return Fields is (Make (Name, 's', Value));
   function Field (Name : Str; Value : Long)     return Fields is (Make (Name, 'n', Sparrow.Image (Value)));
   function Field (Name : Str; Value : Boolean)  return Fields is (Make (Name, 'b', (if Value then "true" else "false")));
   function Field (Name : Str; Value : Duration) return Fields is (Make (Name, 'n', Milliseconds_Image (Value)));

   function Log_Enabled (At_Level : Log_Level) return Boolean is (At_Level >= Threshold_Now);

   procedure Configure_Logs (Threshold : Log_Level := Info_Level; Style : Log_Format := Text_Logs) is
      begin
         Threshold_Now := Threshold;
         Style_Now     := Style;
      end;

   procedure Set_Log_Sink (To : Log_Sink) is
      begin
         Sink_Now := To;
      end;

   procedure Flush_Logs is null;

   procedure Configure_Log_Output (Buffered       : Boolean         := True;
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
      VALID : constant Boolean := (for all Symbol of Text => Symbol < Char'Val (128)) or else Sparrow.Valid_Utf8 (Text);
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

   function Level_Name (At_Level : Log_Level) return Str
      is (case At_Level is
            when Debug_Level   => "debug",
            when Info_Level    => "info",
            when Warning_Level => "warning",
            when Error_Level   => "error");

   function Timestamp return Sparrow.Rfc3339_Text is
      Now : Sparrow.Unix_Microseconds;
      begin
         Sparrow.Read_Clock (Now);
         if Now < 0 then return Sparrow.Rfc3339 (Now); end if;
         declare
            MILLIS : constant Natural := Natural (Now mod MICRO / 1000);
         begin
            return Sparrow.Rfc3339 (Now / MICRO * MICRO) (1..20)
                   & Str'(Char'Val (48 + MILLIS / 100), Char'Val (48 + MILLIS / 10 mod 10), Char'Val (48 + MILLIS mod 10), 'Z');
         end;
      end;

   procedure Put_Head (Into : in out Str; Last : in out Natural; As_Json : Boolean; At_Level : Log_Level; Message : Str) is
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

   procedure Format_Into (Into : in out Str; Last : in out Natural; At_Level : Log_Level; Message : Str; Details : Fields) is
      ITEMS    : Str renames Str (Details);
      AS_JSON  : constant Boolean := Style_Now = Json_Logs;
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

   function Worst_Length (Message : Str; Details : Fields) return Positive
      is (FIXED_PART + ESCAPED_WIDTH * Message'Length + FIELD_PART * Details'Length);

   function Format_Line (At_Level : Log_Level; Message : Str; Details : Fields := NO_FIELDS) return Str is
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

   procedure Emit (Line : Str; Target : Log_Sink) is
      begin
         if Target = null then IO.Log (Line); else Target (Line); end if;
      end;

   -------------
   -- Logging --
   -------------

   procedure Log (At_Level : Log_Level; Message : Str; Details : Fields := NO_FIELDS) is
      TARGET : constant Log_Sink     := Sink_Now;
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
               IO.Log (Line (1..Last));
            end;
         end if;
      end;

   procedure Log_Six (At_Level : Log_Level; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields) is
      begin
         if Log_Enabled (At_Level) then Log (At_Level, Message, First & Second & Third & Fourth & Fifth & Sixth); end if;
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

   procedure Start (This : in out Line_Builder; At_Level : Log_Level; Message : Str) is
      begin
         This.Last      := 0;
         This.At_Level  := At_Level;
         This.Truncated := False;
         This.As_Json   := Style_Now = Json_Logs;
         This.Active    := Log_Enabled (At_Level)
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
         if This.Active then Add_Number (This, Name, Sparrow.Image (Value)); end if;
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


   LARGEST_SUM : constant Long_Float := 9.0E12;
   MILLION     : constant            := 1_000_000;
   NO_BOUNDS   : constant Bucket_Bounds (1..0) := (others => 0.0);

   subtype Cell is Sparrow.Atomic_Count;

   type Metric_Kind   is (Counter_Kind, Gauge_Kind, Histogram_Kind);
   type Bounds_Access is access constant Bucket_Bounds;

   type Family is record
         Name   : Ptr_Str;
         Help   : Ptr_Str;
         Kind   : Metric_Kind := Counter_Kind;
         Bounds : Bounds_Access;
      end record;

   type Series is record
         Family : Positive := 1;
         Set    : Ptr_Str;
         First  : Positive := 1;
      end record;

   ------------------------------------------------------------------------------
   -- Written under Registry's lock, appended only; totals rise after entries  --
   ------------------------------------------------------------------------------

   Families     : array (1..MAX_METRIC_FAMILIES) of Family;
   Series_Table : array (1..MAX_METRIC_SERIES)   of Series;
   Cells        : array (1..MAX_METRIC_CELLS)    of aliased Cell := (others => 0);
   Family_Total : Natural := 0 with Atomic;
   Series_Total : Natural := 0 with Atomic;
   Cell_Total   : Natural := 0;

   ------------
   -- Labels --
   ------------

   function Valid_Name (Name : Str; Colons : Boolean) return Boolean
      is (Name'Length > 0
            and then (for all I in Name'Range =>
                        Name (I) in 'a'..'z' | 'A'..'Z' | '_'
                        or else (Colons and then Name (I) = ':')
                        or else (I /= Name'First and then Is_Digit (Name (I)))));

   function Escaped (Text : Str; Quote : Boolean) return Str is
      Result : Str (1..2 * Text'Length);
      Last   : Natural := 0;
      begin
         for Item of Text loop
            if Item = '\' or else (Quote and then Item = '"') then
               Result (Last + 1..Last + 2) := Str'('\', Item);
               Last                        := Last + 2;
            elsif Item = LF then
               Result (Last + 1..Last + 2) := "\n";
               Last                        := Last + 2;
            else
               Last          := Last + 1;
               Result (Last) := Item;
            end if;
         end loop;
         return Result (1..Last);
      end;

   function Label (Name : Str; Value : Str) return Labels is
      begin
         if not Valid_Name (Name, Colons => False) or else Name = "le" then
            raise Invalid_Metric with To_String ("label name """ & Name & """");
         end if;
         return Labels (Name & "=""" & Escaped (Value, Quote => True) & """");
      end;

   function "&" (Left, Right : Labels) return Labels
      is (if    Left'Length  = 0 then Right
          elsif Right'Length = 0 then Left
          else  Labels (Str (Left) & "," & Str (Right)));

   -------------
   -- Declare --
   -------------

   function Same (Left, Right : Bucket_Bounds) return Boolean
      is (Left'Length = Right'Length
            and then (for all Offset in 0..Left'Length - 1 => Left (Left'First + Offset) = Right (Right'First + Offset)));

   function Family_Of (Name : Str) return Natural is
      begin
         for I in 1..Family_Total loop
            if Families (I).Name.all = Name then return I; end if;
         end loop;
         return 0;
      end;

   protected Registry is
         procedure Find_Or_Add (Name   : Str;
                                Help   : Str;
                                Kind   : Metric_Kind;
                                Bounds : Bucket_Bounds;
                                Set    : Str;
                                First  : in out Positive);
      end;

   protected body Registry is

      procedure Find_Or_Add (Name   : Str;
                             Help   : Str;
                             Kind   : Metric_Kind;
                             Bounds : Bucket_Bounds;
                             Set    : Str;
                             First  : in out Positive) is
         WIDTH : constant Positive := (if Kind = Histogram_Kind then Bounds'Length + 2 else 1);
         Found : Natural           := Family_Of (Name);
         begin
            if Found = 0 then
               if Family_Total = MAX_METRIC_FAMILIES then
                  raise Invalid_Metric with "more than" & Integer'Image (MAX_METRIC_FAMILIES) & " metric names";
               end if;
               Families (Family_Total + 1) := (Name   => new Str'(Name),
                                              Help   => new Str'(Help),
                                              Kind   => Kind,
                                              Bounds => (if Kind = Histogram_Kind then new Bucket_Bounds'(Bounds) else null));
               Family_Total := Family_Total + 1;
               Found        := Family_Total;
            elsif Families (Found).Kind /= Kind then
               raise Invalid_Metric with To_String (Name & " is declared already as another kind of metric");
            elsif Kind = Histogram_Kind and then not Same (Families (Found).Bounds.all, Bounds) then
               raise Invalid_Metric with To_String (Name & " is declared already with other bounds");
            end if;
            for I in 1..Series_Total loop
               if Series_Table (I).Family = Found and then Series_Table (I).Set.all = Set then
                  First := Series_Table (I).First;
                  return;
               end if;
            end loop;
            if Series_Total = MAX_METRIC_SERIES or else Cell_Total + WIDTH > MAX_METRIC_CELLS then
               raise Invalid_Metric with To_String ("no room for " & Name & " (see Sparrow.Telemetry.MAX_METRIC_SERIES)");
            end if;
            First                           := Cell_Total + 1;
            Cell_Total                      := Cell_Total + WIDTH;
            Series_Table (Series_Total + 1) := (Family => Found, Set => new Str'(Set), First => First);
            Series_Total                    := Series_Total + 1;
         end;

   end;

   function Declare_Series (Name   : Str;
                            Help   : Str;
                            Kind   : Metric_Kind;
                            Set    : Labels;
                            Bounds : Bucket_Bounds := NO_BOUNDS) return Positive is
      First : Positive;
      begin
         if not Valid_Name (Name, Colons => True) then raise Invalid_Metric with To_String ("metric name """ & Name & """"); end if;
         Registry.Find_Or_Add (Name, Help, Kind, Bounds, Str (Set), First);
         return First;
      end;

   function New_Counter (Name : Str; Help : Str; With_Labels : Labels := NO_LABELS) return Counter
      is (First => Declare_Series (Name, Help, Counter_Kind, With_Labels));

   function New_Gauge (Name : Str; Help : Str; With_Labels : Labels := NO_LABELS) return Gauge
      is (First => Declare_Series (Name, Help, Gauge_Kind, With_Labels));

   function New_Histogram (Name        : Str;
                           Help        : Str;
                           Bounds      : Bucket_Bounds := LATENCY_BOUNDS;
                           With_Labels : Labels        := NO_LABELS) return Histogram is
      First : Positive;
      begin
         if Bounds'Length = 0 or else (for some I in Bounds'First..Bounds'Last - 1 => Bounds (I) >= Bounds (I + 1)) then
            raise Invalid_Metric with To_String (Name & ": bounds must be ascending");
         end if;
         First := Declare_Series (Name, Help, Histogram_Kind, With_Labels, Bounds);
         return (First => First, Family => Family_Of (Name));
      end;

   ------------
   -- Update --
   ------------

   procedure Bump (First : Cell_Count; Amount : Long) is
      begin
         if First /= 0 then Sparrow.Atomic_Add (Cells (First)'Access, Long (Cell (Amount))); end if;
      end;

   procedure Add (This : Counter; Amount : Natural := 1) is begin Bump (This.First, Long (Amount)); end;
   procedure Add (This : Gauge; Amount : Long)           is begin Bump (This.First, Amount);        end;

   procedure Set (This : Gauge; To : Long) is
      begin
         if This.First /= 0 then Cells (This.First) := Cell (To); end if;
      end;

   function Value (This : Counter) return Long is (if This.First = 0 then 0 else Long (Cells (This.First)));
   function Value (This : Gauge)   return Long is (if This.First = 0 then 0 else Long (Cells (This.First)));

   function Clamped (Item : Long_Float) return Long_Float is (Long_Float'Max (-LARGEST_SUM, Long_Float'Min (LARGEST_SUM, Item)));

   procedure Observe (This : Histogram; Item : Long_Float) is
      begin
         if This.First = 0 or else Item /= Item then return; end if;
         declare
            Bounds : Bucket_Bounds renames Families (This.Family).Bounds.all;
            Bucket : Natural := Bounds'Length;
         begin
            for I in Bounds'Range loop
               if Item <= Bounds (I) then
                  Bucket := I - Bounds'First;
                  exit;
               end if;
            end loop;
            Sparrow.Atomic_Add (Cells (This.First + Bucket)'Access, Long (1));
            Sparrow.Atomic_Add (Cells (This.First + Bounds'Length + 1)'Access, Long (Cell (Clamped (Item) * 1.0E6)));
         end;
      end;

   procedure Observe (This : Histogram; Elapsed : Duration) is
      begin
         Observe (This, Long_Float (Elapsed));
      end;

   function Count (This : Histogram) return Long is
      Total : Long := 0;
      begin
         if This.First /= 0 then
            for Offset in 0..Families (This.Family).Bounds'Length loop Total := Total + Long (Cells (This.First + Offset)); end loop;
         end if;
         return Total;
      end;

   ----------
   -- Text --
   ----------

   function Decimal_Image (Millionths : Long) return Str is
      SIZE     : constant Long := abs Millionths;
      FRACTION : constant Str  := Image (Long'(MILLION + SIZE mod MILLION));
      Last     : Natural       := FRACTION'Last;
      begin
         while Last > FRACTION'First and then FRACTION (Last) = '0' loop Last := Last - 1; end loop;
         return (if Millionths < 0 then "-" else "") & Image (Long'(SIZE / MILLION))
                & (if Last = FRACTION'First then "" else "." & FRACTION (FRACTION'First + 1..Last));
      end;

   function Bound_Image (Bound : Long_Float) return Str is (Decimal_Image (Long (Clamped (Bound) * 1.0E6)));

   function Braced (Set : Str; Extra : Str := "") return Str
      is (if    Set'Length = 0 and then Extra'Length = 0 then ""
          elsif Set'Length = 0   then "{" & Extra & "}"
          elsif Extra'Length = 0 then "{" & Set & "}"
          else  "{" & Set & "," & Extra & "}");

   function Kind_Name (Kind : Metric_Kind) return Str
      is (case Kind is
            when Counter_Kind   => "counter",
            when Gauge_Kind     => "gauge",
            when Histogram_Kind => "histogram");

   procedure Write_Histogram (Into : in out Buffer; Name : Str; Set : Str; Bounds : Bucket_Bounds; First : Positive) is
      Cumulative : Long := 0;
      begin
         for Offset in 0..Bounds'Length loop
            Cumulative := Cumulative + Long (Cells (First + Offset));
            Append (Into, Name & "_bucket"
                          & Braced (Set, "le=""" & (if Offset = Bounds'Length then "+Inf"
                                                    else Bound_Image (Bounds (Bounds'First + Offset))) & """")
                          & " " & Image (Cumulative) & LF);
         end loop;
         Append (Into, Name & "_sum" & Braced (Set) & " " & Decimal_Image (Long (Cells (First + Bounds'Length + 1))) & LF);
         Append (Into, Name & "_count" & Braced (Set) & " " & Image (Cumulative) & LF);
      end;

   procedure Write_Metrics (Into : in out Buffer) is
      NAMES : constant Natural := Family_Total;
      TOTAL : constant Natural := Series_Total;
      begin
         for I in 1..NAMES loop
            declare
               ITEM : Family renames Families (I);
               NAME : Str    renames ITEM.Name.all;
            begin
               Append (Into, "# HELP " & NAME & " " & Escaped (ITEM.Help.all, Quote => False) & LF);
               Append (Into, "# TYPE " & NAME & " " & Kind_Name (ITEM.Kind) & LF);
               for J in 1..TOTAL loop
                  declare
                     ENTRY_ITEM : Series renames Series_Table (J);
                     SET        : Str    renames ENTRY_ITEM.Set.all;
                  begin
                     if ENTRY_ITEM.Family = I and then ITEM.Kind = Histogram_Kind then
                        Write_Histogram (Into, NAME, SET, ITEM.Bounds.all, ENTRY_ITEM.First);
                     elsif ENTRY_ITEM.Family = I then
                        Append (Into, NAME & Braced (SET) & " " & Image (Long (Cells (ENTRY_ITEM.First))) & LF);
                     end if;
                  end;
               end loop;
            end;
         end loop;
      end;

begin
   declare
      WANTED_LEVEL  : constant Str := To_Lower (Sparrow.Environment ("LOG_LEVEL", Default => "info"));
      WANTED_FORMAT : constant Str := To_Lower (Sparrow.Environment ("LOG_FORMAT", Default => "text"));
   begin
      Threshold_Now := (if    WANTED_LEVEL = "debug"               then Debug_Level
                        elsif WANTED_LEVEL in "warning" | "warn"   then Warning_Level
                        elsif WANTED_LEVEL = "error"               then Error_Level
                        else  Info_Level);
      Style_Now     := (if WANTED_FORMAT = "json" then Json_Logs else Text_Logs);
   end;
end;
