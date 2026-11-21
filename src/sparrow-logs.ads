with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Logs is

  type Level           is (Debug_Level, Info_Level, Warning_Level, Error_Level);
  type Format          is (Text, Json);
  type Overflow_Policy is (Wait, Drop);
  type Sink            is access procedure (Line : Str);
  type Fields (<>)     is private;

  type Line_Builder (Capacity : Positive) is limited private;

  NO_FIELDS : constant Fields;

  function "&"   (Left, Right : Fields)         return Fields;
  function Field (Name : Str; Value : Str)      return Fields;
  function Field (Name : Str; Value : Long)     return Fields;
  function Field (Name : Str; Value : Boolean)  return Fields;
  function Field (Name : Str; Value : Duration) return Fields;

  procedure Log     (At_Level : Level; Message : Str; Details : Fields := NO_FIELDS);
  procedure Debug   (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Info    (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Warning (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Error   (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);

  function Enabled     (At_Level : Level)                                              return Boolean;
  function Format_Line (At_Level : Level; Message : Str; Details : Fields := NO_FIELDS) return Str;

  procedure Start (This : in out Line_Builder; At_Level : Level; Message : Str);
  procedure Add   (This : in out Line_Builder; Name : Str; Value : Str);
  procedure Add   (This : in out Line_Builder; Name : Str; Value : Long);
  procedure Add   (This : in out Line_Builder; Name : Str; Value : Duration);
  procedure Write (This : in out Line_Builder);

  procedure Configure        (Threshold : Level := Info_Level; Style : Format := Text);
  procedure Configure_Output (Buffered       : Boolean         := True;
                              Flush_Interval : Duration        := 0.05;
                              On_Overflow    : Overflow_Policy := Wait);
  procedure Flush;
  procedure Set_Sink         (To : Sink);

private

  type Line_Builder (Capacity : Positive) is limited record
      Text      : Str (1..Capacity);
      Last      : Natural := 0;
      At_Level  : Level   := Info_Level;
      Active    : Boolean := False;
      As_Json   : Boolean := False;
      Truncated : Boolean := False;
    end record;

  type Fields is new Str;

  NO_FIELDS    : constant Fields := "";
  FIELD_START  : constant Char   := Char'Val (1);
  FIELD_MIDDLE : constant Char   := Char'Val (2);

end;
