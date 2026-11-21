with Ada.Finalization;
with Sparrow.Buffers;
with Sparrow.Client_Wire;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Client is

  MAX_REDIRECTS   : constant := 5;
  FORM_MEDIA_TYPE : constant Str := "application/x-www-form-urlencoded";

  Request_Error : exception;

  type Path_Access is access constant Str;
  type Response    is limited private;

  type Settings is record
      Timeout          : Positive    := 30_000;
      Connect_Timeout  : Positive    := 10_000;
      Max_Response     : Positive    := 16 * 1_048_576;
      Follow_Redirects : Boolean     := False;
      Trust_File       : Path_Access := null;
    end record;

  DEFAULT_SETTINGS : constant Settings := (others => <>);

  function Status  (This : Response)             return Natural;
  function Version (This : Response)             return Natural;
  function Content (This : Response)             return Str;
  function Header  (This : Response; Name : Str) return Str;

  procedure Get  (Url     : Str;
                  Answer  : in out Response;
                  Headers : Str      := "";
                  Using   : Settings := DEFAULT_SETTINGS);
  procedure Post (Url        : Str;
                  Content    : Str;
                  Answer     : in out Response;
                  Media_Type : Str      := "application/json";
                  Headers    : Str      := "";
                  Using      : Settings := DEFAULT_SETTINGS);
  procedure Send (Method     : Str;
                  Url        : Str;
                  Answer     : in out Response;
                  Content    : Str      := "";
                  Media_Type : Str      := "application/json";
                  Headers    : Str      := "";
                  Using      : Settings := DEFAULT_SETTINGS);

  function Url_Encode (Text : Str)         return Str;
  function Form_Pair  (Name, Value : Str) return Str is (Url_Encode (Name) & "=" & Url_Encode (Value));

private

  type Response is new Ada.Finalization.Limited_Controlled with record
      Status  : Natural := 0;
      Version : Natural := 0;
      Head    : Sparrow.Buffers.Buffer;
      Parsed  : Client_Wire.Response_Head;
      Content : Sparrow.Buffers.Buffer;
    end record;

  procedure Finalize (This : in out Response);

end;
