--  Structured logging: a message, a level and named fields, written one line at a time to standard error (or a
--  sink of your own), as text for people or JSON for log collectors.
--
--     Logs.Info ("cache warmed", Logs.Field ("entries", 1_200), Logs.Field ("source", "disk"));
--
--     2026-11-17T14:21:55.123Z INFO  cache warmed entries=1200 source=disk                      (LOG_FORMAT=text)
--     {"time":"2026-11-17T14:21:55.123Z","level":"info","message":"cache warmed","entries":1200,"source":"disk"}
--
--  LOG_LEVEL (debug, info, warning, error; default info) and LOG_FORMAT (text, json; default text) are read
--  when the program starts; Configure changes them. In a request handler, Sparrow.Http.Log adds the request's
--  id and trace to every line.
--
--  Any task may log. Values are escaped: a client-supplied string cannot forge a line or a field.
--
--  Each line to standard error is one system call, so lines from several tasks stay whole and in order.
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Logs is

   type Level is (Debug_Level, Info_Level, Warning_Level, Error_Level);
   type Format is (Text, Json);

   --  Named values for a line. The logging procedures take up to six; join more (or build them up) with "&".
   type Fields (<>) is private;
   No_Fields : constant Fields;

   function "&" (Left, Right : Fields) return Fields;

   function Field (Name : Str; Value : Str) return Fields;
   function Field (Name : Str; Value : Long) return Fields;
   function Field (Name : Str; Value : Boolean) return Fields;
   function Field (Name : Str; Value : Duration) return Fields;   --  as milliseconds, with microseconds

   procedure Log (At_Level : Level; Message : Str; Details : Fields := No_Fields);

   procedure Debug (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields);
   procedure Info (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields);
   procedure Warning (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields);
   procedure Error (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := No_Fields);

   --  Whether a line at At_Level would be written: skip building costly fields when not.
   function Enabled (At_Level : Level) return Boolean;

   --  A line formatted field by field into a buffer of its own, for code that logs on every request (the
   --  server's access log): it builds no Fields. Declare it where the line is made, so it lives on the stack.
   --
   --     Line : Logs.Line_Builder (Capacity => 2048);
   --     ...
   --     Logs.Start (Line, Logs.Info, "request");
   --     Logs.Add (Line, "status", 200);
   --     Logs.Write (Line);
   --
   --  Nothing is formatted when At_Level is not enabled. A field that might not fit (Capacity is checked
   --  against its worst case, every byte escaped) is left out, and the line ends with truncated=true.
   type Line_Builder (Capacity : Positive) is limited private;

   procedure Start (This : in out Line_Builder; At_Level : Level; Message : Str);
   procedure Add (This : in out Line_Builder; Name : Str; Value : Str);
   procedure Add (This : in out Line_Builder; Name : Str; Value : Long);
   procedure Add (This : in out Line_Builder; Name : Str; Value : Duration);   --  milliseconds
   procedure Write (This : in out Line_Builder);

   --  The line Log would write, without its line break (for tests and custom sinks).
   function Format_Line (At_Level : Level; Message : Str; Details : Fields := No_Fields) return Str;

   procedure Configure (Threshold : Level := Info_Level; Style : Format := Text);

   --  Kept for the programs that call it: every line is written at once, so the settings change nothing.
   type Overflow_Policy is (Wait, Drop);
   procedure Configure_Output
     (Buffered       : Boolean := True;
      Flush_Interval : Duration := 0.05;
      On_Overflow    : Overflow_Policy := Wait);

   --  Nothing is buffered, so nothing waits to be written: returns at once.
   procedure Flush;

   --  Where lines go instead of standard error (null: back to it), one call per line. Called from
   --  any task, possibly at once: a sink must be safe for that.
   type Sink is access procedure (Line : Str);
   procedure Set_Sink (To : Sink);

private

   type Line_Builder (Capacity : Positive) is limited record
      Text      : Str (1 .. Capacity);
      Last      : Natural := 0;
      At_Level  : Level := Info_Level;
      Active    : Boolean := False;   --  started, at an enabled level
      As_Json   : Boolean := False;
      Truncated : Boolean := False;
   end record;

   --  Each field: Field_Start, the name, Field_Middle, a kind ('s' text, 'n' number, 'b' boolean), the value. Names and
   --  values never contain Field_Start or Field_Middle (they are replaced).
   type Fields is new Str;
   No_Fields : constant Fields := "";

   Field_Start  : constant Char := Char'Val (1);
   Field_Middle : constant Char := Char'Val (2);

end Sparrow.Logs;
