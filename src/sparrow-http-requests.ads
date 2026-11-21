with Sparrow.Buffers;     use Sparrow.Buffers;
with Sparrow.Encoding;    use Sparrow.Encoding;
with Sparrow.Http.Parser;
with Sparrow.Json;
with Sparrow.Strings;     use Sparrow.Strings;
with Sparrow.Times;

package Sparrow.Http.Requests is

  MAX_PARAMETERS : constant := 8;

  type Request is limited private;

  -----------
  -- Reads --
  -----------

  function Verb             (This : Request)                     return Method;
  function Path             (This : Request)                     return Str;
  function Query            (This : Request)                     return Str;
  function Content          (This : Request)                     return Str;
  function Body_Streamed    (This : Request)                     return Boolean;
  function Header           (This : Request; Name : Str)         return Str;
  function Has_Header       (This : Request; Name : Str)         return Boolean;
  function Has_Content_Type (This : Request; Media_Type : Str)   return Boolean;
  function Parameter        (This : Request; Name : Str)         return Str;
  function Query_Value      (This : Request; Name : Str)         return Str;
  function Has_Query_Value  (This : Request; Name : Str)         return Boolean;
  function Form_Value       (This : Request; Name : Str)         return Str;
  function Cookie           (This : Request; Name : Str)         return Str;

  function Parameter_Text    (This : Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
  function Query_Text        (This : Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
  function Form_Text         (This : Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
  function Integer_Parameter (This : Request; Name : Str; Default : Long := 0)      return Long;
  function Integer_Query     (This : Request; Name : Str; Default : Long := 0)      return Long;

  ----------
  -- JSON --
  ----------

  function Json_Nodes (This : Request) return Json.Node_Index;
  function Json_Text  (This : Request) return Positive;
  procedure Parse_Json (This    : Request;
                        Into    : in out Json.Document;
                        Options : Json.Parse_Options := Json.DEFAULT_OPTIONS);

  -------------
  -- Context --
  -------------

  function Context        (This : Request) return Call_Context;
  function Worker         (This : Request) return Worker_Count;
  function Now            (This : Request) return Sparrow.Times.Unix_Seconds;
  function Connection     (This : Request) return Connection_Id;
  function Trace          (This : Request) return Trace_Context;
  function Client_Address (This : Request) return Str;

  ------------
  -- Server --
  ------------

  procedure Set_Context        (This : in out Request; To : Call_Context);
  procedure Load               (This : in out Request; Bytes : in out Buffer; Valid : in out Boolean);
  procedure Load_Head          (This : in out Request; Bytes : in out Buffer; Valid : in out Boolean);
  procedure Set_Client_Address (This : in out Request; Address : Str);
  procedure Set_Streamed       (This : in out Request);
  procedure Add_Parameter      (This : in out Request; Name : Str; Value : Span);
  procedure Free               (This : in out Request);
  function  Path_First         (This : Request) return Positive;
  function  Is_Empty           (This : Request) return Boolean;

private

  MAX_NAME    : constant := 32;
  MAX_ADDRESS : constant := 45;

  subtype Parameter_Name is Str (1..MAX_NAME);

  type Captured is record
      Name        : Parameter_Name            := (others => ' ');
      Name_Length : Natural range 0..MAX_NAME := 0;
      Value       : Span;
    end record;

  type Captured_List is array (1..MAX_PARAMETERS) of Captured;

  type Request is limited record
      Bytes           : Buffer;
      Head            : Parser.Request_Head;
      Parameters      : Captured_List;
      Parameter_Total : Natural range 0..MAX_PARAMETERS := 0;
      Called          : Call_Context;
      Streamed        : Boolean                        := False;
      Client          : Str (1..MAX_ADDRESS)           := (others => ' ');
      Client_Length   : Natural range 0..MAX_ADDRESS   := 0;
    end record;

  function Client_Address (This : Request) return Str                        is (This.Client (1..This.Client_Length));
  function Body_Streamed  (This : Request) return Boolean                    is (This.Streamed);
  function Context        (This : Request) return Call_Context               is (This.Called);
  function Worker         (This : Request) return Worker_Count               is (This.Called.Worker);
  function Now            (This : Request) return Sparrow.Times.Unix_Seconds is (This.Called.Now);
  function Connection     (This : Request) return Connection_Id              is (This.Called.Connection);
  function Trace          (This : Request) return Trace_Context              is (This.Called.Trace);
  function Is_Empty       (This : Request) return Boolean                    is (This.Bytes.Data = null);

end;
