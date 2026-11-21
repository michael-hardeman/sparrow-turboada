with Ada.Finalization;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Http.Spans is

  MAX_TEXT : constant := 200;

  type Unix_Nanoseconds is new Long;
  type Span_Kind        is (Server, Internal);

  type Finished_Span is record
      Trace        : Trace_Context;
      Kind         : Span_Kind                := Internal;
      Name         : Str (1..MAX_TEXT)        := (others => ' ');
      Name_Length  : Natural range 0..MAX_TEXT := 0;
      Started      : Unix_Nanoseconds         := 0;
      Ended        : Unix_Nanoseconds         := 0;
      Failed       : Boolean                  := False;
      Verb         : Method                   := Get;
      Route        : Str (1..MAX_TEXT)        := (others => ' ');
      Route_Length : Natural range 0..MAX_TEXT := 0;
      Path         : Str (1..MAX_TEXT)        := (others => ' ');
      Path_Length  : Natural range 0..MAX_TEXT := 0;
      Status       : Natural                  := 0;
    end record;

  type Exporter is access procedure (Item : Finished_Span);

  function  Now                                                        return Unix_Nanoseconds;
  procedure Set_Exporter     (Export : Exporter; Sample_Ratio : Long_Float := 1.0);
  function  Recording        (Trace : Trace_Context)                   return Boolean;
  function  Sampled_By_Ratio (Trace_Id : Str)                          return Boolean;
  procedure Finish           (Item : Finished_Span);
  procedure Put              (Into : in out Str; Length : in out Natural; Text : Str);

  ----------
  -- Span --
  ----------

  type Span is limited private;

  function  Start   (Request : Http_Request; Name : Str)    return Span;
  function  Start   (Context : Handler_Context; Name : Str) return Span;
  procedure Fail    (This : in out Span);
  function  Context (This : Span)                           return Handler_Context;

private

  type Span is new Ada.Finalization.Limited_Controlled with record
      Within  : Call_Context;
      Item    : Finished_Span;
      Records : Boolean := False;
    end record;

  procedure Finalize (This : in out Span);

end;
