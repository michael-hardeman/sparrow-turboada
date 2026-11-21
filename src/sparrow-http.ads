with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package Sparrow.Http is

  -----------------
  -- Status_Code --
  -----------------

  type Status_Code is range 100..599;

  SWITCHING_PROTOCOLS     : constant Status_Code := 101;
  OK                      : constant Status_Code := 200;
  CREATED                 : constant Status_Code := 201;
  ACCEPTED                : constant Status_Code := 202;
  NO_CONTENT              : constant Status_Code := 204;
  PARTIAL_CONTENT         : constant Status_Code := 206;
  MOVED_PERMANENTLY       : constant Status_Code := 301;
  FOUND                   : constant Status_Code := 302;
  SEE_OTHER               : constant Status_Code := 303;
  NOT_MODIFIED            : constant Status_Code := 304;
  TEMPORARY_REDIRECT      : constant Status_Code := 307;
  PERMANENT_REDIRECT      : constant Status_Code := 308;
  BAD_REQUEST             : constant Status_Code := 400;
  UNAUTHORIZED            : constant Status_Code := 401;
  FORBIDDEN               : constant Status_Code := 403;
  NOT_FOUND               : constant Status_Code := 404;
  METHOD_NOT_ALLOWED      : constant Status_Code := 405;
  REQUEST_TIMEOUT         : constant Status_Code := 408;
  CONFLICT                : constant Status_Code := 409;
  LENGTH_REQUIRED         : constant Status_Code := 411;
  PAYLOAD_TOO_LARGE       : constant Status_Code := 413;
  UNSUPPORTED_MEDIA_TYPE  : constant Status_Code := 415;
  RANGE_NOT_SATISFIABLE   : constant Status_Code := 416;
  UNPROCESSABLE_CONTENT   : constant Status_Code := 422;
  UPGRADE_REQUIRED        : constant Status_Code := 426;
  TOO_MANY_REQUESTS       : constant Status_Code := 429;
  HEADER_FIELDS_TOO_LARGE : constant Status_Code := 431;
  INTERNAL_SERVER_ERROR   : constant Status_Code := 500;
  NOT_IMPLEMENTED         : constant Status_Code := 501;
  SERVICE_UNAVAILABLE     : constant Status_Code := 503;

  function Reason_Phrase (Status : Status_Code) return Str;

  ----------------
  -- Vocabulary --
  ----------------

  type Method is (Get, Head, Post, Put, Patch, Delete, Options, Other);

  CRLF             : constant Str := CR & LF;
  TEXT_PLAIN       : constant Str := "text/plain; charset=utf-8";
  TEXT_HTML        : constant Str := "text/html; charset=utf-8";
  APPLICATION_JSON : constant Str := "application/json";

  type    Worker_Count is range 0..1024;
  subtype Worker_Id    is Worker_Count range 1..Worker_Count'Last;

  REACTOR_TASK : constant Worker_Count := 0;

  ------------------
  -- Call_Context --
  ------------------

  type Connection_Id is private;
  type Trace_Context is private;

  NO_CONNECTION : constant Connection_Id;
  NO_TRACE      : constant Trace_Context;

  type Call_Context is record
      Worker     : Worker_Count              := REACTOR_TASK;
      Now        : Sparrow.Times.Unix_Seconds := 0;
      Connection : Connection_Id             := NO_CONNECTION;
      Trace      : Trace_Context             := NO_TRACE;
    end record;

private

  subtype Request_Id_Text is Str (1..64);

  type Connection_Id is record
      Reactor    : Natural := 0;
      Slot       : Natural := 0;
      Generation : Natural := 0;
      Stream     : Natural := 0;
    end record;

  type Trace_Context is record
      Trace_Id  : Str (1..32)                         := (others => '0');
      Span_Id   : Str (1..16)                         := (others => '0');
      Parent_Id : Str (1..16)                         := (others => '0');
      Sampled   : Boolean                             := False;
      Id        : Request_Id_Text                     := (others => ' ');
      Id_Length : Natural range 0..Request_Id_Text'Length := 0;
    end record;

  NO_CONNECTION : constant Connection_Id := (others => 0);
  NO_TRACE      : constant Trace_Context := (others => <>);

end;
