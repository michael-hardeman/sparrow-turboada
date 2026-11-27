package Sparrow.Telemetry is

   ----------
   -- Logs --
   ----------

   type Log_Level       is (Debug_Level, Info_Level, Warning_Level, Error_Level);
   type Log_Format      is (Text_Logs, Json_Logs);
   type Overflow_Policy is (Wait, Drop);
   type Log_Sink        is access procedure (Line : Str);
   type Fields (<>)     is private;

   type Line_Builder (Capacity : Positive) is limited private;

   NO_FIELDS : constant Fields;

   function "&"   (Left, Right : Fields)         return Fields;
   function Field (Name : Str; Value : Str)      return Fields;
   function Field (Name : Str; Value : Long)     return Fields;
   function Field (Name : Str; Value : Boolean)  return Fields;
   function Field (Name : Str; Value : Duration) return Fields;

   procedure Log     (At_Level : Log_Level; Message : Str; Details : Fields := NO_FIELDS);
   procedure Debug   (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
   procedure Info    (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
   procedure Warning (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
   procedure Error   (Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);

   function Log_Enabled (At_Level : Log_Level) return Boolean;
   function Format_Line (At_Level : Log_Level; Message : Str; Details : Fields := NO_FIELDS) return Str;

   procedure Start (This : in out Line_Builder; At_Level : Log_Level; Message : Str);
   procedure Add   (This : in out Line_Builder; Name : Str; Value : Str);
   procedure Add   (This : in out Line_Builder; Name : Str; Value : Long);
   procedure Add   (This : in out Line_Builder; Name : Str; Value : Duration);
   procedure Write (This : in out Line_Builder);

   procedure Configure_Logs       (Threshold : Log_Level := Info_Level; Style : Log_Format := Text_Logs);
   procedure Configure_Log_Output (Buffered       : Boolean         := True;
                                   Flush_Interval : Duration        := 0.05;
                                   On_Overflow    : Overflow_Policy := Wait);
   procedure Flush_Logs;
   procedure Set_Log_Sink         (To : Log_Sink);

   -------------
   -- Metrics --
   -------------

   MAX_METRIC_FAMILIES    : constant := 256;
   MAX_METRIC_SERIES      : constant := 4096;
   MAX_METRIC_CELLS       : constant := 32_768;
   METRICS_MEDIA_TYPE     : constant Str := "text/plain; version=0.0.4; charset=utf-8";

   Invalid_Metric : exception;

   type Labels        is new Str;
   type Bucket_Bounds is array (Positive range <>) of Long_Float;
   type Counter       is private;
   type Gauge         is private;
   type Histogram     is private;

   NO_LABELS      : constant Labels        := "";
   LATENCY_BOUNDS : constant Bucket_Bounds := (0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0);
   NO_COUNTER     : constant Counter;
   NO_GAUGE       : constant Gauge;
   NO_HISTOGRAM   : constant Histogram;

   function Label (Name : Str; Value : Str) return Labels;
   function "&"   (Left, Right : Labels)    return Labels;

   function New_Counter   (Name : Str; Help : Str; With_Labels : Labels := NO_LABELS) return Counter;
   function New_Gauge     (Name : Str; Help : Str; With_Labels : Labels := NO_LABELS) return Gauge;
   function New_Histogram (Name        : Str;
                           Help        : Str;
                           Bounds      : Bucket_Bounds := LATENCY_BOUNDS;
                           With_Labels : Labels        := NO_LABELS) return Histogram;

   procedure Add     (This : Counter; Amount : Natural := 1);
   procedure Add     (This : Gauge; Amount : Long);
   procedure Set     (This : Gauge; To : Long);
   procedure Observe (This : Histogram; Item : Long_Float);
   procedure Observe (This : Histogram; Elapsed : Duration);
   function  Value   (This : Counter)   return Long;
   function  Value   (This : Gauge)     return Long;
   function  Count   (This : Histogram) return Long;

   procedure Write_Metrics (Into : in out Sparrow.Buffer);

private

   type Line_Builder (Capacity : Positive) is limited record
         Text      : Str (1..Capacity);
         Last      : Natural := 0;
         At_Level  : Log_Level   := Info_Level;
         Active    : Boolean := False;
         As_Json   : Boolean := False;
         Truncated : Boolean := False;
      end record;

   type Fields is new Str;

   NO_FIELDS    : constant Fields := "";
   FIELD_START  : constant Char   := Char'Val (1);
   FIELD_MIDDLE : constant Char   := Char'Val (2);

   subtype Cell_Count is Natural range 0..MAX_METRIC_CELLS;

   type Counter is record
         First : Cell_Count := 0;
      end record;

   type Gauge is record
         First : Cell_Count := 0;
      end record;

   type Histogram is record
         First  : Cell_Count := 0;
         Family : Natural    := 0;
      end record;

   NO_COUNTER   : constant Counter   := (First => 0);
   NO_GAUGE     : constant Gauge     := (First => 0);
   NO_HISTOGRAM : constant Histogram := (First => 0, Family => 0);

end;
