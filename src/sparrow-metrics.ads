with Sparrow.Buffers;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Metrics is

  MAX_FAMILIES    : constant := 256;
  MAX_SERIES      : constant := 4096;
  MAX_CELLS       : constant := 32_768;
  TEXT_MEDIA_TYPE : constant Str := "text/plain; version=0.0.4; charset=utf-8";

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

  procedure Write_Text (Into : in out Buffers.Buffer);

private

  subtype Cell_Count is Natural range 0..MAX_CELLS;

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
