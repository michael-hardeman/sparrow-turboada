with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Logs;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Http.Log is

  ------------
  -- Fields --
  ------------

  subtype Fields is Logs.Fields;

  NO_FIELDS : constant Fields := Logs.NO_FIELDS;

  function "&"   (Left, Right : Fields)           return Fields renames Logs."&";
  function Field (Name : Str; Value : Str)        return Fields renames Logs.Field;
  function Field (Name : Str; Value : Long)       return Fields renames Logs.Field;
  function Field (Name : Str; Value : Boolean)    return Fields renames Logs.Field;
  function Field (Name : Str; Value : Duration)   return Fields renames Logs.Field;

  -----------
  -- Lines --
  -----------

  procedure Debug   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Info    (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Warning (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Error   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);

  procedure Debug   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Info    (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Warning (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);
  procedure Error   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Fields := NO_FIELDS);

  ------------
  -- Traces --
  ------------

  function Trace_Fields      (Trace : Trace_Context)     return Fields;
  function Request_Id        (Request : Http_Request)    return Str;
  function Request_Id        (Context : Handler_Context) return Str;
  function Request_Id        (Trace : Trace_Context)     return Str;
  function Trace_Id          (Trace : Trace_Context)     return Str;
  function Span_Id           (Trace : Trace_Context)     return Str;
  function Parent_Id         (Trace : Trace_Context)     return Str;
  function Trace_Headers     (Request : Http_Request)    return Str;
  function Trace_Headers     (Context : Handler_Context) return Str;
  function Valid_Traceparent (Text : Str)                return Boolean;
  function Valid_Request_Id  (Text : Str)                return Boolean;

  function Start_Trace (Request_Id_Header, Traceparent_Header : Str; Trust_Callers : Boolean := True) return Trace_Context;

end;
