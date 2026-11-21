with Interfaces;            use Interfaces;
with Sparrow.Crypto;
with Sparrow.Crypto.Random;
with Sparrow.Encoding;
with Sparrow.Http.Requests;
with Sparrow.OS;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.Http.Spans is

  FULL_RANGE    : constant := 2 ** 56;
  SAMPLE_DIGITS : constant := 14;
  SPAN_BYTES    : constant := 8;

  Active_Exporter : Exporter    := null;
  Threshold       : Unsigned_64 := 0 with Atomic;

  function Now return Unix_Nanoseconds is (Unix_Nanoseconds (OS.Unix_Nanoseconds));

  procedure Set_Exporter (Export : Exporter; Sample_Ratio : Long_Float := 1.0) is
    begin
      Threshold       := Unsigned_64 (Floor (Sample_Ratio * Long_Float (FULL_RANGE)));
      Active_Exporter := Export;
    end;

  function Recording (Trace : Trace_Context) return Boolean is (Trace.Sampled and then Active_Exporter /= null);

  function Hex_Number (Text : Str) return Unsigned_64 is
    (if Text'Length = 0 then 0
     else Hex_Number (Text (Text'First..Text'Last - 1)) * 16
          + Unsigned_64 (Integer'Max (0, Encoding.Hex_Value (Text (Text'Last)))));

  function Sampled_By_Ratio (Trace_Id : Str) return Boolean is
    (Threshold /= 0 and then Trace_Id'Length >= SAMPLE_DIGITS
       and then Hex_Number (Trace_Id (Trace_Id'Last - SAMPLE_DIGITS + 1..Trace_Id'Last)) < Threshold);

  procedure Finish (Item : Finished_Span) is
    EXPORT : constant Exporter := Active_Exporter;
    begin
      if EXPORT /= null and then Item.Trace.Sampled then EXPORT (Item); end if;
    end;

  procedure Put (Into : in out Str; Length : in out Natural; Text : Str) is
    begin
      Length                                    := Natural'Min (Text'Length, Into'Length);
      Into                                      := (others => ' ');
      Into (Into'First..Into'First + Length - 1) := Text (Text'First..Text'First + Length - 1);
    end;

  ----------
  -- Span --
  ----------

  function Start (Context : Handler_Context; Name : Str) return Span is
    begin
      return Result : Span do
        Result.Within := Context;
        if Recording (Context.Trace) then
          declare
            Bytes : Str (1..SPAN_BYTES);
          begin
            Crypto.Random.Fill (Bytes);
            Result.Within.Trace.Parent_Id := Context.Trace.Span_Id;
            Result.Within.Trace.Span_Id   := Crypto.To_Hex (Bytes);
          end;
          Result.Records      := True;
          Result.Item.Trace   := Result.Within.Trace;
          Result.Item.Kind    := Internal;
          Put (Result.Item.Name, Result.Item.Name_Length, Name);
          Result.Item.Started := Now;
        end if;
      end return;
    end;

  function  Start   (Request : Http_Request; Name : Str) return Span is (Start (Requests.Context (Request), Name));
  function  Context (This : Span) return Handler_Context            is (This.Within);
  procedure Fail    (This : in out Span)                            is begin This.Item.Failed := True; end;

  procedure Finalize (This : in out Span) is
    begin
      if not This.Records then return; end if;
      This.Records    := False;
      This.Item.Ended := Now;
      Finish (This.Item);
    end;

end;
