with Unchecked_Deallocation;
with Sparrow.Encoding;
with Sparrow.IO.Process;
with Sparrow.Metrics;
with Sparrow.Times;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Logs is

   Threshold_Now : Level := Info_Level with Atomic;
   Style_Now     : Format := Text with Atomic;
   Sink_Now      : Sink := null;

   function "&" (Left, Right : Fields) return Fields is (Fields (Str (Left) & Str (Right)));

   function Clean (Text : Str) return Str is
      Result : Str := Text;
   begin
      for Symbol of Result loop
         if Symbol in Field_Start | Field_Middle then
            Symbol := '?';
         end if;
      end loop;
      return Result;
   end Clean;

   function Is_Clean (Text : Str) return Boolean is
     (for all Symbol of Text => Symbol not in Field_Start | Field_Middle);

   --  Copied once when nothing needs replacing, the usual case.
   function Make (Name : Str; Kind : Char; Value : Str) return Fields is
     (if Is_Clean (Name) and then Is_Clean (Value) then Fields (Field_Start & Name & Field_Middle & Kind & Value)
      else Fields (Field_Start & Clean (Name) & Field_Middle & Kind & Clean (Value)));

   function Field (Name : Str; Value : Str) return Fields is (Make (Name, 's', Value));

   function Field (Name : Str; Value : Long) return Fields is
     (Make (Name, 'n', Encoding.Decimal_Image (Value)));

   function Field (Name : Str; Value : Boolean) return Fields is
     (Make (Name, 'b', (if Value then "true" else "false")));

   function Milliseconds_Image (Value : Duration) return Str;

   function Field (Name : Str; Value : Duration) return Fields is (Make (Name, 'n', Milliseconds_Image (Value)));

   function Enabled (At_Level : Level) return Boolean is (At_Level >= Threshold_Now);

   procedure Configure (Threshold : Level := Info_Level; Style : Format := Text) is begin
      Threshold_Now := Threshold;
      Style_Now     := Style;
   end Configure;

   procedure Set_Sink (To : Sink) is begin
      Sink_Now := To;
   end Set_Sink;

   ---------------------------------------------------------------------------------------------------------------
   --  formatting, in one pass into a buffer sized for the worst case (every byte escaped as \u00XX)

   Hex : constant Str := "0123456789abcdef";

   procedure Put (Into : in out Str; Last : in out Natural; Part : Str) is begin
      Into (Last + 1 .. Last + Part'Length) := Part;
      Last := Last + Part'Length;
   end Put;

   procedure Put (Into : in out Str; Last : in out Natural; Symbol : Char) is begin
      Last := Last + 1;
      Into (Last) := Symbol;
   end Put;

   --  Text inside a JSON string. Text that is not UTF-8 has its bytes above 127 escaped as code points, so the
   --  line stays valid JSON.
   procedure Put_Json (Into : in out Str; Last : in out Natural; Text : Str) is
      Valid : constant Boolean := (for all Symbol of Text => Symbol < Char'Val (128))
                                  or else Encoding.Valid_Utf8 (Text);

      procedure Put_Code (Symbol : Char) is begin
         Put (Into, Last, "\u00");
         Put (Into, Last, Hex (Char'Pos (Symbol) / 16 + 1));
         Put (Into, Last, Hex (Char'Pos (Symbol) mod 16 + 1));
      end Put_Code;
   begin
      for Symbol of Text loop
         case Symbol is
            when '"'      => Put (Into, Last, "\""");
            when '\'      => Put (Into, Last, "\\");
            when LF => Put (Into, Last, "\n");
            when CR => Put (Into, Last, "\r");
            when HT => Put (Into, Last, "\t");
            when Char'Val (0) .. Char'Val (8) | Char'Val (11) .. Char'Val (12)
               | Char'Val (14) .. Char'Val (31) | Char'Val (127) =>
               Put_Code (Symbol);
            when Char'Val (128) .. Char'Val (255) =>
               if Valid then
                  Put (Into, Last, Symbol);
               else
                  Put_Code (Symbol);
               end if;
            when others => Put (Into, Last, Symbol);
         end case;
      end loop;
   end Put_Json;

   --  A value in a text line: bare when it is plain, quoted and escaped otherwise.
   procedure Put_Text_Value (Into : in out Str; Last : in out Natural; Text : Str) is begin
      if Text'Length > 0
        and then (for all Symbol of Text => Symbol in '!' .. '~' and then Symbol not in '"' | '=' | '\')
      then
         Put (Into, Last, Text);
      else
         Put (Into, Last, '"');
         Put_Json (Into, Last, Text);
         Put (Into, Last, '"');
      end if;
   end Put_Text_Value;

   --  A message in a text line: as it is, but with control characters escaped, so it stays one line.
   procedure Put_Message (Into : in out Str; Last : in out Natural; Text : Str) is begin
      if (for all Symbol of Text => Symbol >= ' ' and then Symbol /= Char'Val (127)) then
         Put (Into, Last, Text);
      else
         Put_Json (Into, Last, Text);
      end if;
   end Put_Message;

   function Level_Name (At_Level : Level) return Str is
     (case At_Level is when Debug_Level => "debug", when Info_Level => "info", when Warning_Level => "warning", when Error_Level => "error");

   Level_Columns : constant array (Level) of Str (1 .. 8) :=
     (Debug_Level => "DEBUG   ", Info_Level => "INFO    ", Warning_Level => "WARNING ", Error_Level => "ERROR   ");


   function Timestamp return Times.Rfc3339_Text is
      use type Times.Unix_Microseconds;
      Now    : Times.Unix_Microseconds;
      Second : Long;
      Millis : Natural;
   begin
      IO.Process.Read_Clock (Now);
      if Now < 0 then
         return Times.Rfc3339 (Now);
      end if;
      Second := Long (Now / 1_000_000);
      Millis := Natural (Now mod 1_000_000 / 1000);
      return Times.Rfc3339 (Times.Unix_Microseconds (Second) * 1_000_000) (1 .. 20) & (Char'Val (48 + Millis / 100), Char'Val (48 + Millis / 10 mod 10),
                            Char'Val (48 + Millis mod 10), 'Z');
   end Timestamp;

   procedure Format_Into
     (Into     : in out Str;
      Last     : in out Natural;
      At_Level : Level;
      Message  : Str;
      Details  : Fields)
   is
      Items    : Str renames Str (Details);
      As_Json  : constant Boolean := Style_Now = Json;
      Position : Natural := Items'First;
   begin
      Last := Into'First - 1;
      if As_Json then
         Put (Into, Last, "{""time"":""");
         Put (Into, Last, Timestamp);
         Put (Into, Last, """,""level"":""");
         Put (Into, Last, Level_Name (At_Level));
         Put (Into, Last, """,""message"":""");
         Put_Json (Into, Last, Message);
         Put (Into, Last, '"');
      else
         Put (Into, Last, Timestamp);
         Put (Into, Last, ' ');
         Put (Into, Last, Level_Columns (At_Level));
         Put_Message (Into, Last, Message);
      end if;

      --  Each field: Field_Start, the name, Field_Middle, the kind, the value.
      while Position <= Items'Last and then Items (Position) = Field_Start loop
         declare
            Name_Last  : Natural := Position;
            Value_Last : Natural;
         begin
            while Name_Last < Items'Last and then Items (Name_Last + 1) /= Field_Middle loop
               Name_Last := Name_Last + 1;
            end loop;
            exit when Name_Last + 2 > Items'Last;
            Value_Last := Name_Last + 2;
            while Value_Last < Items'Last and then Items (Value_Last + 1) /= Field_Start loop
               Value_Last := Value_Last + 1;
            end loop;
            declare
               Name  : Str renames Items (Position + 1 .. Name_Last);
               Kind  : constant Char := Items (Name_Last + 2);
               Value : Str renames Items (Name_Last + 3 .. Value_Last);
            begin
               if As_Json then
                  Put (Into, Last, ",""");
                  Put_Json (Into, Last, Name);
                  Put (Into, Last, """:");
                  if Kind = 's' then
                     Put (Into, Last, '"');
                     Put_Json (Into, Last, Value);
                     Put (Into, Last, '"');
                  else
                     Put (Into, Last, Value);
                  end if;
               else
                  Put (Into, Last, ' ');
                  Put_Text_Value (Into, Last, Name);
                  Put (Into, Last, '=');
                  if Kind = 's' then
                     Put_Text_Value (Into, Last, Value);
                  else
                     Put (Into, Last, Value);
                  end if;
               end if;
            end;
            Position := Value_Last + 1;
         end;
      end loop;
      if As_Json then
         Put (Into, Last, '}');
      end if;
   end Format_Into;

   --  Room for any line of this message and these fields: six bytes for each escaped byte, plus the fixed parts.
   function Worst_Length (Message : Str; Details : Fields) return Positive is
     (96 + 6 * Message'Length + 8 * Details'Length);

   function Format_Line (At_Level : Level; Message : Str; Details : Fields := No_Fields) return Str is
      type Text_Access is access Str;
      procedure Free is new Unchecked_Deallocation (Str, Text_Access);
      Room : constant Positive := Worst_Length (Message, Details);
   begin
      if Room <= 16_384 then
         declare
            Line : Str (1 .. Room);
            Last : Natural;
         begin
            Format_Into (Line, Last, At_Level, Message, Details);
            return Line (1 .. Last);
         end;
      else
         declare
            Line : Text_Access := new Str (1 .. Room);
            Last : Natural;
         begin
            Format_Into (Line.all, Last, At_Level, Message, Details);
            return Result : constant Str := Line (1 .. Last) do
               Free (Line);
            end return;
         end;
      end if;
   end Format_Line;

   ---------------------------------------------------------------------------------------------------------------
   --  lines built field by field

   Line_Close : constant := 32;   --  kept free for the end of a line: ' truncated=true' or ',"truncated":true}'

   procedure Start (This : in out Line_Builder; At_Level : Level; Message : Str) is begin
      This.Last      := 0;
      This.At_Level  := At_Level;
      This.Truncated := False;
      This.As_Json   := Style_Now = Json;
      This.Active    := Enabled (At_Level) and then 64 + 6 * Message'Length + Line_Close <= This.Capacity;
      if not This.Active then
         return;
      end if;
      if This.As_Json then
         Put (This.Text, This.Last, "{""time"":""");
         Put (This.Text, This.Last, Timestamp);
         Put (This.Text, This.Last, """,""level"":""");
         Put (This.Text, This.Last, Level_Name (At_Level));
         Put (This.Text, This.Last, """,""message"":""");
         Put_Json (This.Text, This.Last, Message);
         Put (This.Text, This.Last, '"');
      else
         Put (This.Text, This.Last, Timestamp);
         Put (This.Text, This.Last, ' ');
         Put (This.Text, This.Last, Level_Columns (At_Level));
         Put_Message (This.Text, This.Last, Message);
      end if;
   end Start;

   --  Whether a field of these sizes surely fits; marks the line truncated when not.
   function Room_For (This : in out Line_Builder; Name_Length, Value_Length : Natural) return Boolean is begin
      if not This.Active then
         return False;
      elsif This.Last + 8 + 6 * (Name_Length + Value_Length) + Line_Close > This.Capacity then
         This.Truncated := True;
         return False;
      end if;
      return True;
   end Room_For;

   procedure Put_Name (This : in out Line_Builder; Name : Str) is begin
      if This.As_Json then
         Put (This.Text, This.Last, ",""");
         Put_Json (This.Text, This.Last, Name);
         Put (This.Text, This.Last, """:");
      else
         Put (This.Text, This.Last, ' ');
         Put_Text_Value (This.Text, This.Last, Name);
         Put (This.Text, This.Last, '=');
      end if;
   end Put_Name;

   procedure Add (This : in out Line_Builder; Name : Str; Value : Str) is begin
      if Room_For (This, Name'Length, Value'Length) then
         Put_Name (This, Name);
         if This.As_Json then
            Put (This.Text, This.Last, '"');
            Put_Json (This.Text, This.Last, Value);
            Put (This.Text, This.Last, '"');
         else
            Put_Text_Value (This.Text, This.Last, Value);
         end if;
      end if;
   end Add;

   procedure Add_Number (This : in out Line_Builder; Name : Str; Image : Str) is begin
      if Room_For (This, Name'Length, Image'Length) then
         Put_Name (This, Name);
         Put (This.Text, This.Last, Image);
      end if;
   end Add_Number;

   procedure Add (This : in out Line_Builder; Name : Str; Value : Long) is begin
      if This.Active then
         Add_Number (This, Name, Encoding.Decimal_Image (Value));
      end if;
   end Add;

   function Milliseconds_Image (Value : Duration) return Str is
      Micro : constant Long := Long (Value * 1_000_000);
      Whole : constant Str := Encoding.Decimal_Image (abs Micro / 1000);
      Part  : constant Str := Encoding.Decimal_Image (abs Micro mod 1000 + 1000);   --  "1xyz"
   begin
      return (if Micro < 0 then "-" else "") & Whole & "." & Part (Part'First + 1 .. Part'Last);
   end Milliseconds_Image;

   procedure Add (This : in out Line_Builder; Name : Str; Value : Duration) is begin
      if This.Active then
         Add_Number (This, Name, Milliseconds_Image (Value));
      end if;
   end Add;

   procedure Write_Out (Line : Str; Urgent : Boolean);

   procedure Write (This : in out Line_Builder) is
      Target : constant Sink := Sink_Now;
   begin
      if not This.Active then
         return;
      end if;
      This.Active := False;
      if This.Truncated then
         Put (This.Text, This.Last, (if This.As_Json then ",""truncated"":true" else " truncated=true"));
      end if;
      if This.As_Json then
         Put (This.Text, This.Last, '}');
      end if;
      if Target = null then
         Write_Out (This.Text (1 .. This.Last), Urgent => This.At_Level >= Warning_Level);
      else
         Target (This.Text (1 .. This.Last));
      end if;
   end Write;

   ---------------------------------------------------------------------------------------------------------------
   --  output to standard error: one write a line, so lines from several tasks never mix

   procedure Write_Out (Line : Str; Urgent : Boolean) is begin
      IO.Process.Log (Line);
   end Write_Out;

   procedure Flush is null;

   procedure Configure_Output
     (Buffered       : Boolean := True;
      Flush_Interval : Duration := 0.05;
      On_Overflow    : Overflow_Policy := Wait)
   is null;

   ---------------------------------------------------------------------------------------------------------------

   procedure Log (At_Level : Level; Message : Str; Details : Fields := No_Fields) is
      Target : constant Sink := Sink_Now;
      Room   : constant Positive := Worst_Length (Message, Details);
   begin
      if At_Level < Threshold_Now then
         return;
      elsif Target /= null or else Room > 16_384 then
         declare
            Line : constant Str := Format_Line (At_Level, Message, Details);
         begin
            if Target = null then
               Write_Out (Line, Urgent => At_Level >= Warning_Level);
            else
               Target (Line);
            end if;
         end;
      else
         declare
            Line : Str (1 .. Room);
            Last : Natural;
         begin
            Format_Into (Line, Last, At_Level, Message, Details);
            Write_Out (Line (1 .. Last), Urgent => At_Level >= Warning_Level);
         end;
      end if;
   end Log;

   procedure Debug (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields) is begin
      if Enabled (Logs.Debug_Level) then
         Log (Logs.Debug_Level, Message, First & Second & Third & Fourth & Fifth & Sixth);
      end if;
   end Debug;

   procedure Info (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields) is begin
      if Enabled (Logs.Info_Level) then
         Log (Logs.Info_Level, Message, First & Second & Third & Fourth & Fifth & Sixth);
      end if;
   end Info;

   procedure Warning (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields) is begin
      if Enabled (Logs.Warning_Level) then
         Log (Logs.Warning_Level, Message, First & Second & Third & Fourth & Fifth & Sixth);
      end if;
   end Warning;

   procedure Error (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields) is begin
      if Enabled (Logs.Error_Level) then
         Log (Logs.Error_Level, Message, First & Second & Third & Fourth & Fifth & Sixth);
      end if;
   end Error;

begin
   declare
      use Strings;
      Wanted_Level    : constant Str := To_Lower (IO.Process.Environment ("LOG_LEVEL", Default => "info"));
      Wanted_Format   : constant Str := To_Lower (IO.Process.Environment ("LOG_FORMAT", Default => "text"));
   begin
      Threshold_Now := (if Wanted_Level = "debug" then Debug_Level
                        elsif Wanted_Level in "warning" | "warn" then Warning_Level
                        elsif Wanted_Level = "error" then Error_Level
                        else Info_Level);
      Style_Now := (if Wanted_Format = "json" then Json else Text);
   end;
end Sparrow.Logs;
