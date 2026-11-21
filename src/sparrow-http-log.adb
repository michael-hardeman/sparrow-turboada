with Sparrow.Crypto;
with Sparrow.Crypto.Random;
with Sparrow.Http.Requests;
with Sparrow.Http.Spans;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.Http.Log is

  TRACEPARENT_LENGTH : constant := 55;
  TRACE_FIRST        : constant := 3;
  PARENT_FIRST       : constant := 36;
  FLAGS_FIRST        : constant := 53;
  SPAN_BYTES         : constant := 8;
  TRACE_BYTES        : constant := 16;

  ------------
  -- Traces --
  ------------

  function Request_Id (Trace : Trace_Context)     return Str is (Trace.Id (1..Trace.Id_Length));
  function Request_Id (Context : Handler_Context) return Str is (Request_Id (Context.Trace));
  function Request_Id (Request : Http_Request)    return Str is (Request_Id (Requests.Trace (Request)));
  function Trace_Id   (Trace : Trace_Context)     return Str is (Trace.Trace_Id);
  function Span_Id    (Trace : Trace_Context)     return Str is (Trace.Span_Id);
  function Parent_Id  (Trace : Trace_Context)     return Str is (Trace.Parent_Id);

  function Trace_Fields (Trace : Trace_Context) return Fields is
    (if Trace.Id_Length = 0 then NO_FIELDS
     elsif Request_Id (Trace) = Trace.Trace_Id then Field ("request_id", Request_Id (Trace))
     else Field ("request_id", Request_Id (Trace)) & Field ("trace_id", Trace.Trace_Id));

  function Is_Hex    (Text : Str) return Boolean is (for all Symbol of Text => Symbol in '0'..'9' | 'a'..'f');
  function All_Zeros (Text : Str) return Boolean is (for all Symbol of Text => Symbol = '0');

  function Part (Text : Str; From, Length : Natural) return Str is
    (Text (Text'First + From..Text'First + From + Length - 1));

  function Valid_Traceparent (Text : Str) return Boolean is
    (Text'Length = TRACEPARENT_LENGTH
       and then Part (Text, 0, 3) = "00-"
       and then Text (Text'First + PARENT_FIRST - 1) = '-' and then Text (Text'First + FLAGS_FIRST - 1) = '-'
       and then Is_Hex (Part (Text, TRACE_FIRST, 32)) and then not All_Zeros (Part (Text, TRACE_FIRST, 32))
       and then Is_Hex (Part (Text, PARENT_FIRST, 16)) and then not All_Zeros (Part (Text, PARENT_FIRST, 16))
       and then Is_Hex (Part (Text, FLAGS_FIRST, 2)));

  function Valid_Request_Id (Text : Str) return Boolean is
    (Text'Length in 1..Request_Id_Text'Length
       and then (for all Symbol of Text => Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '_' | '.' | ':' | '@' | '/'));

  function Random_Hex (Byte_Count : Positive) return Str is
    Bytes : Str (1..Byte_Count);
    begin
      Crypto.Random.Fill (Bytes);
      return Crypto.To_Hex (Bytes);
    end;

  function Start_Trace (Request_Id_Header, Traceparent_Header : Str; Trust_Callers : Boolean := True) return Trace_Context is
    CALLED : constant Boolean := Trust_Callers and then Valid_Traceparent (Traceparent_Header);
    Result : Trace_Context;
    begin
      Result.Span_Id := Random_Hex (SPAN_BYTES);
      if CALLED then
        Result.Trace_Id  := Part (Traceparent_Header, TRACE_FIRST, 32);
        Result.Parent_Id := Part (Traceparent_Header, PARENT_FIRST, 16);
        Result.Sampled   :=
          Traceparent_Header (Traceparent_Header'First + FLAGS_FIRST + 1) in '1' | '3' | '5' | '7' | '9' | 'b' | 'd' | 'f';
      else
        Result.Trace_Id := Random_Hex (TRACE_BYTES);
        Result.Sampled  := Spans.Sampled_By_Ratio (Result.Trace_Id);
      end if;
      declare
        ID : constant Str :=
          (if Trust_Callers and then Valid_Request_Id (Request_Id_Header) then Request_Id_Header else Result.Trace_Id);
      begin
        Result.Id_Length                := ID'Length;
        Result.Id (1..Result.Id_Length) := ID;
      end;
      return Result;
    end;

  function Trace_Headers (Request : Http_Request) return Str is (Trace_Headers (Requests.Context (Request)));

  function Trace_Headers (Context : Handler_Context) return Str is
    (declare
       TRACE : Trace_Context renames Context.Trace;
     begin
       (if TRACE.Id_Length = 0 then ""
        else "traceparent: 00-" & TRACE.Trace_Id & "-" & TRACE.Span_Id & "-" & (if TRACE.Sampled then "01" else "00")
             & LF & "X-Request-Id: " & Request_Id (TRACE)));

  -----------
  -- Lines --
  -----------

  procedure Write (Level   : Logs.Level;
                   Context : Handler_Context;
                   Message : Str;
                   First, Second, Third, Fourth, Fifth, Sixth : Fields) is
    begin
      if Logs.Enabled (Level) then
        Logs.Log (Level, Message, Trace_Fields (Context.Trace) & First & Second & Third & Fourth & Fifth & Sixth);
      end if;
    end;

  procedure Debug   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Debug_Level,   Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;
  procedure Info    (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Info_Level,    Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;
  procedure Warning (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Warning_Level, Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;
  procedure Error   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Error_Level,   Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;

  procedure Debug   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Debug_Level,   Requests.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;
  procedure Info    (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Info_Level,    Requests.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;
  procedure Warning (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Warning_Level, Requests.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;
  procedure Error   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS) is
    begin Write (Logs.Error_Level,   Requests.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;

end;
