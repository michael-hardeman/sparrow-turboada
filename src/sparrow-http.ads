with Interfaces;
with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Containers.Indefinite_Ordered_Maps;
with Ada.Containers.Indefinite_Vectors;
with Ada.Finalization;
with System;
with Sparrow.Crypto;
with Sparrow.Json;
with Sparrow.Telemetry;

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
         Now        : Sparrow.Unix_Seconds := 0;
         Connection : Connection_Id             := NO_CONNECTION;
         Trace      : Trace_Context             := NO_TRACE;
      end record;

   ------------
   -- Limits --
   ------------

   subtype Body_Size is Long range 0..2 ** 62;

   type Request_Limits is record
         Max_Head_Length     : Positive  := 16_384;
         Max_Body_Length     : Natural   := 1_048_576;
         Max_Streamed_Length : Body_Size := 16 * 2 ** 30;
      end record;

   DEFAULT_LIMITS : constant Request_Limits := (others => <>);

   --------------
   -- Requests --
   --------------

   MAX_PARAMETERS : constant := 8;

   type Http_Request is limited private;

   -----------
   -- Reads --
   -----------

   function Verb             (This : Http_Request)                     return Method;
   function Path             (This : Http_Request)                     return Str;
   function Query            (This : Http_Request)                     return Str;
   function Content          (This : Http_Request)                     return Str;
   function Body_Streamed    (This : Http_Request)                     return Boolean;
   function Header           (This : Http_Request; Name : Str)         return Str;
   function Has_Header       (This : Http_Request; Name : Str)         return Boolean;
   function Has_Content_Type (This : Http_Request; Media_Type : Str)   return Boolean;
   function Parameter        (This : Http_Request; Name : Str)         return Str;
   function Query_Value      (This : Http_Request; Name : Str)         return Str;
   function Has_Query_Value  (This : Http_Request; Name : Str)         return Boolean;
   function Form_Value       (This : Http_Request; Name : Str)         return Str;
   function Cookie           (This : Http_Request; Name : Str)         return Str;

   function Parameter_Text    (This : Http_Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
   function Query_Text        (This : Http_Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
   function Form_Text         (This : Http_Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
   function Integer_Parameter (This : Http_Request; Name : Str; Default : Long := 0)      return Long;
   function Integer_Query     (This : Http_Request; Name : Str; Default : Long := 0)      return Long;

   ----------
   -- JSON --
   ----------

   function Json_Nodes (This : Http_Request) return Json.Node_Index;
   function Json_Text  (This : Http_Request) return Positive;
   procedure Parse_Json (This    : Http_Request;
                         Into    : in out Json.Document;
                         Options : Json.Parse_Options := Json.DEFAULT_OPTIONS);

   -------------
   -- Context --
   -------------

   function Context        (This : Http_Request) return Call_Context;
   function Worker         (This : Http_Request) return Worker_Count;
   function Now            (This : Http_Request) return Sparrow.Unix_Seconds;
   function Connection_Of     (This : Http_Request) return Connection_Id;
   function Trace          (This : Http_Request) return Trace_Context;
   function Client_Address (This : Http_Request) return Str;

   ---------------
   -- Responses --
   ---------------

   type Response_Mode    is (Whole, Stream, Upgrade);
   type Same_Site_Policy is (Strict, Lax, None);

   type Http_Response is record
         Status    : Status_Code   := OK;
         Headers   : Buffer;
         Content   : aliased Buffer;
         Close     : Boolean       := False;
         Mode      : Response_Mode := Whole;
         Heartbeat : Boolean       := False;
         Endpoint  : Natural       := 0;
         File      : File_Handle   := NO_FILE;
         File_From : Long          := 0;
         File_Left : Long          := 0;
      end record;

   -- Content is sent first, then File_Left bytes of File from File_From, read as the client takes them.

   function Valid (This : Http_Response) return Boolean is (Valid (This.Headers) and then Valid (This.Content));

   -------------
   -- Headers --
   -------------

   procedure Set_Header       (This : in out Http_Response; Name, Value : Str);
   procedure Set_Content_Type (This : in out Http_Response; Media_Type : Str);
   procedure Remove_Header    (This : in out Http_Response; Name : Str);
   function  Header           (This : Http_Response; Name : Str) return Str;

   procedure Set_Cookie (This      : in out Http_Response;
                         Name      : Str;
                         Value     : Str;
                         Max_Age   : Integer          := 0;
                         Path      : Str              := "/";
                         Http_Only : Boolean          := True;
                         Secure    : Boolean          := True;
                         Same_Site : Same_Site_Policy := Lax);

   ------------
   -- Bodies --
   ------------

   procedure Send          (This : in out Http_Response; Status : Status_Code; Text : Str_UTF8;
                            Media_Type : Str := TEXT_PLAIN);
   procedure Send_Bytes    (This : in out Http_Response; Status : Status_Code; Content : Str; Media_Type : Str);
   procedure Begin_Content (This : in out Http_Response; Status : Status_Code; Media_Type : Str);
   procedure Begin_Stream  (This : in out Http_Response; Media_Type : Str; Status : Status_Code := OK);
   procedure Fail          (This : in out Http_Response; Status : Status_Code);
   procedure Fail_Json     (This : in out Http_Response; Status : Status_Code; Message : Str_UTF8);   -- {"error":Message}
   procedure Redirect      (This : in out Http_Response; Location : Str; Status : Status_Code := SEE_OTHER);
   procedure Clear         (This : in out Http_Response);
   procedure Free          (This : in out Http_Response);

   procedure Write_Head (This : Http_Response; Into : in out Buffer; Now : Sparrow.Unix_Seconds; Keep_Alive : Boolean);

   -------------------
   -- Streamed_Body --
   -------------------

   -- A route added with Body_Mode => Streamed reads its body as it arrives: Read_Body gives the next piece, and
   -- Last < Into'First at the end. Body_Error when the client breaks off, sends a malformed body, or sends too much.
   Body_Error : exception;

   procedure Read_Body       (Request : Http_Request; Into : in out Str; Last : in out Natural);
   function  Read_Whole_Body (Request : Http_Request; Max_Length : Positive) return Str;
   function  Declared_Length (Request : Http_Request)                        return Long;

   -------------
   -- Routing --
   -------------

   Too_Many_Routes : exception;
   Invalid_Pattern : exception;

   subtype Handler_Context is Call_Context;

   type Placement     is (On_Reactor, On_Worker);
   type Body_Handling is (Buffered, Streamed);

   --------------
   -- Handlers --
   --------------

   type Handler        is access procedure (Request : Http_Request; Response : in out Http_Response);
   type Context_Action is access procedure (Context  : System.Address;
                                           Request  : Http_Request;
                                           Response : in out Http_Response);

   type Route_Handler is record
         Action  : Handler        := null;
         Run     : Context_Action := null;
         Context : System.Address := System.Null_Address;
      end record;

   type Route_Handler_Access is access constant Route_Handler;

   procedure Handle (This : Route_Handler; Request : Http_Request; Response : in out Http_Response);

   generic
      type State is private;
      with procedure Answer (This : State; Request : Http_Request; Response : in out Http_Response);
   package Object_Routes is
      function  Route (This : State) return Route_Handler;
      procedure Run   (Context : System.Address; Request : Http_Request; Response : in out Http_Response);
   end;

   -------------
   -- Routers --
   -------------

   type Router (Capacity : Positive) is limited private;

   procedure Add (This      : in out Router;
                  Verb      : Method;
                  Pattern   : Str;
                  Action    : not null Handler;
                  Run       : Placement     := On_Worker;
                  Body_Mode : Body_Handling := Buffered);

   procedure Add (This      : in out Router;
                  Verb      : Method;
                  Pattern   : Str;
                  Action    : Route_Handler;
                  Run       : Placement     := On_Worker;
                  Body_Mode : Body_Handling := Buffered);

   procedure Set_Fallback (This : in out Router; Action : not null Handler; Run : Placement := On_Reactor);
   procedure Set_Fallback (This : in out Router; Action : Route_Handler;    Run : Placement := On_Reactor);

   ---------
   -- Tls --
   ---------

   -- A server certificate for Run: HTTPS, with HTTP/2 offered through ALPN.

   type Tls_Version is (Tls_1_2, Tls_1_3);
   type Tls_Context is limited private;

   procedure Open_Tls    (This             : in out Tls_Context;
                          Certificate_File : Str;
                          Key_File         : Str;
                          Minimum_Version  : Tls_Version := Tls_1_2;
                          Offer_Http_2     : Boolean     := True);
   procedure Close_Tls   (This : in out Tls_Context);
   function  Tls_Is_Open (This : Tls_Context) return Boolean;
   function  Tls_Failure (This : Tls_Context) return Str;

   ------------
   -- Server --
   ------------

   type Worker_Hook is access procedure (Worker : Worker_Id);

   -- Workers mostly wait (on databases, files and other servers), so twice the processors, and never fewer than 8
   function Default_Workers return Worker_Id;

   type Configuration is record
         Address           : IP_Address  := LOOPBACK;
         Port              : Port_Number := 8080;
         Reactors          : Natural                := 0;
         Workers           : Worker_Id              := Default_Workers;
         Limits            : Request_Limits          := DEFAULT_LIMITS;
         Max_Connections   : Positive               := 16_384;
         Idle_Timeout      : Sparrow.Milliseconds     := 60_000;
         Handshake_Timeout : Sparrow.Milliseconds     := 10_000;
         Queue_Limit       : Positive               := 10_000;
         Catch_Signals     : Boolean                := True;
         Access_Log        : Boolean                := True;
         Trust_Trace       : Boolean                := True;
         -- Client_Address (and so Per_Client limits and the access log) is the last X-Forwarded-For entry, the one the
         -- nearest proxy wrote, instead of the connection's peer. BEHIND_PROXY=on sets it in From_Environment. Only
         -- for a server that clients cannot reach directly: anyone who can may claim any address.
         Behind_Proxy      : Boolean                := False;
         Http_2            : Boolean                := True;
         Compression       : Boolean                := True;
      end record;

   type Worker_Hooks is record
         On_Start : Worker_Hook;
         On_Stop  : Worker_Hook;
      end record;

   NO_HOOKS : constant Worker_Hooks := (null, null);

   Start_Error : exception;

   ------------
   -- Server --
   ------------

   procedure Run              (Settings : Configuration;
                               Routes   : Router;
                               Hooks    : Worker_Hooks                := NO_HOOKS;
                               Security : access constant Tls_Context := null);
   procedure Stop;
   function  Is_Stopping      return Boolean;
   function  From_Environment (Defaults : Configuration := (others => <>)) return Configuration;

   ------------------
   -- Static_Files --
   ------------------

   -------------------
   -- Media_Type_Of --
   -------------------

   function Media_Type_Of (File_Name : Str) return Str;

   ------------------
   -- Is_Safe_Path --
   ------------------

   function Is_Safe_Path (Relative : Str) return Boolean;

   ----------------
   -- Serve_File --
   ----------------

   procedure Serve_File (Request  : Http_Request;
                         Response : in out Http_Response;
                         Root     : Str;
                         Relative : Str;
                         Max_Age  : Natural := 0);

   ------------
   -- Folder --
   ------------

   function Folder (Root : Str; Capture : Str := "file"; Max_Age : Natural := 0) return Route_Handler;

   --------------
   -- Sessions --
   --------------

   DEFAULT_MAX_AGE : constant := 14 * 24 * 60 * 60;

   Too_Large : exception;

   -- Where sessions live, for Table_Store: a record of callbacks over Context (Sparrow.Valkey.Sessions builds one).
   type Read_Action   is access function  (Context : System.Address; Id : Str) return Str;
   type Write_Action  is access procedure (Context : System.Address; Id, User, Data : Str; Expires : Long);
   type Delete_Action is access procedure (Context : System.Address; Key : Str);

   type Session_Table is record
         Context        : System.Address := System.Null_Address;
         On_Read        : Read_Action    := null;
         On_Write       : Write_Action   := null;
         On_Delete      : Delete_Action  := null;
         On_Delete_User : Delete_Action  := null;
      end record;

   type Session_Table_Access is access all Session_Table;

   type Session is private;
   type Store   is private;

   -------------
   -- Session --
   -------------

   function  Get              (This : Session; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
   function  Has              (This : Session; Name : Str)                           return Boolean;
   function  Generation       (This : Session)                                       return Natural;
   function  Csrf_Token       (This : Session)                                       return Str;
   function  Csrf_Field       (This : Session)                                       return Str;
   function  Csrf_Valid       (This : Session; Request : Http_Request)           return Boolean;
   procedure Set              (This : in out Session; Name : Str; Value : Str_UTF8);
   procedure Remove           (This : in out Session; Name : Str);
   procedure Clear            (This : in out Session);
   procedure Renew            (This : in out Session);
   procedure Set_Generation   (This : in out Session; Generation : Natural);
   procedure Check_Generation (This : in out Session; Current : Natural);

   function Random_Secret return Str;
   function Memory_Table  return Session_Table_Access;
   function Count         (Table : Session_Table_Access) return Natural;

   -----------
   -- Store --
   -----------

   function Cookie_Store (Secret          : Str;
                          Cookie_Name     : Str                        := "session";
                          Max_Age         : Positive                   := DEFAULT_MAX_AGE;
                          Secure          : Boolean                    := True;
                          Same_Site       : Same_Site_Policy := Lax;
                          Previous_Secret : Str                        := "") return Store;

   function Table_Store (Table       : not null Session_Table_Access;
                         Cookie_Name : Str                        := "session";
                         Max_Age     : Positive                   := DEFAULT_MAX_AGE;
                         Secure      : Boolean                    := True;
                         Same_Site   : Same_Site_Policy := Lax) return Store;

   procedure Revoke_User (This : Store; User : Str);
   function  Load        (This : Store; Request : Http_Request) return Session;
   procedure Save        (This : Store; Item : in out Session; Response : in out Http_Response);

   -------------
   -- Streams --
   -------------

   ----------------
   -- Connection --
   ----------------

   procedure Send       (Target : Connection_Id; Text : Str_UTF8);
   procedure Send_Bytes (Target : Connection_Id; Data : Str);
   procedure Close      (Target : Connection_Id);
   function  Is_Open    (Target : Connection_Id) return Boolean;

   -----------
   -- Group --
   -----------

   type Group (Capacity : Positive) is limited private;

   procedure Add        (This : in out Group; Member : Connection_Id; Added : in out Boolean);
   procedure Add        (This : in out Group; Member : Connection_Id);
   procedure Remove     (This : in out Group; Member : Connection_Id);
   procedure Send       (This : in out Group; Text : Str_UTF8);
   procedure Send_Bytes (This : in out Group; Data : Str);
   function  Count      (This : Group) return Natural;

   ------------------------
   -- Server_Sent_Events --
   ------------------------

   procedure Begin_Events (Response : in out Http_Response; Retry : Natural := 0);

   function  Event (Data : Str_UTF8; Name : Str := ""; Id : Str := "") return Str_UTF8;

   procedure Send_Event (Target   : Connection_Id;         Data : Str_UTF8; Name : Str := ""; Id : Str := "");
   procedure Send_Event (Audience : in out Group; Data : Str_UTF8; Name : Str := ""; Id : Str := "");

   ----------------
   -- WebSockets --
   ----------------

   type Message_Action is access procedure
      (State : System.Address; Socket : Connection_Id; Message : Str; Binary : Boolean; Context : Handler_Context);
   type Open_Action    is access procedure (State : System.Address; Socket : Connection_Id; Request : Http_Request);
   type Close_Action   is access procedure (State : System.Address; Socket : Connection_Id);

   type Endpoint is record
         State      : System.Address := System.Null_Address;
         On_Message : Message_Action;
         On_Open    : Open_Action    := null;
         On_Close   : Close_Action   := null;
      end record;

   type Endpoint_Access is access all Endpoint;

   function Serve (Handlers        : not null Endpoint_Access;
                   Run             : Placement := On_Worker;
                   Max_Message     : Positive  := 1_048_576;
                   Allowed_Origins : Str       := "") return Route_Handler;

   function Accept_Key     (Key : Str)                   return Str;
   function Origin_Allowed (Origin, Host, Allowed : Str) return Boolean;

   ---------------------
   -- Multipart_Forms --
   ---------------------

   Name_Error : exception;

   type Form is private;

   procedure Parse        (Request : Http_Request; Into : in out Form; Valid : in out Boolean);
   procedure Save         (This : Form; Name : Str; Path : Str);
   procedure Discard      (This : Form);
   function  Part_Count   (This : Form)                                         return Natural;
   function  Name         (This : Form; Index : Positive)                       return Str;
   function  File_Name    (This : Form; Index : Positive)                       return Str;
   function  Content_Type (This : Form; Index : Positive)                       return Str;
   function  Content      (This : Form; Index : Positive)                       return Str;
   function  Saved_Path   (This : Form; Index : Positive)                       return Str;
   function  Saved_Size   (This : Form; Index : Positive)                       return Long;
   function  Find         (This : Form; Name : Str)                             return Natural;
   function  Has_File     (This : Form; Name : Str)                             return Boolean;
   function  Field        (This : Form; Name : Str; Default : Str_UTF8 := "")   return Str_UTF8;
   function  Boundary_Of  (Content_Type : Str)                                  return Str;

   procedure Save_Stream (Request          : Http_Request;
                          Directory        : Str;
                          Into             : in out Form;
                          Valid            : in out Boolean;
                          Max_Field_Length : Positive := 65_536;
                          Max_Parts        : Positive := 100);

   ----------
   -- CORS --
   ----------

   type Policy is private;

   function Allow (Origins     : Str;
                   Methods     : Str     := "GET, POST, PUT, PATCH, DELETE";
                   Headers     : Str     := "Content-Type, Authorization";
                   Exposed     : Str     := "";
                   Credentials : Boolean := False;
                   Max_Age     : Natural := 600) return Policy;

   procedure Apply     (This : Policy; Request : Http_Request; Response : in out Http_Response);
   function  Preflight (This : Policy)                            return Route_Handler;
   function  Share     (This : Policy; Action : not null Handler) return Route_Handler;
   function  Listed    (Origin, Allowed : Str)                    return Boolean;

   -----------------
   -- Rate_Limits --
   -----------------

   DEFAULT_MAX_KEYS : constant := 100_000;

   type Limit is private;

   -- Where token buckets live, for a shared Limit: a record of callbacks over Context (Sparrow.Valkey.Buckets builds one).
   type Take_Action is access procedure (Context     : System.Address;
                                         Key         : Str;
                                         Rate        : Long_Float;
                                         Burst       : Positive;
                                         Allowed     : in out Boolean;
                                         Retry_After : in out Natural);

   type Bucket_Store is record
         Context : System.Address := System.Null_Address;
         On_Take : Take_Action    := null;
      end record;

   type Bucket_Store_Access is access all Bucket_Store;

   type Key_Function is access function (Request : Http_Request) return Str;

   function Memory_Buckets (Max_Keys : Positive) return Bucket_Store_Access;

   function Per_Key (Rate     : Long_Float;
                     Burst    : Positive;
                     Key      : not null Key_Function;
                     Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                     Store    : Bucket_Store_Access := null) return Limit;

   function Per_Client (Rate     : Long_Float;
                        Burst    : Positive;
                        Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                        Store    : Bucket_Store_Access := null) return Limit;

   procedure Take  (This : Limit; Key : Str; Allowed : in out Boolean; Retry_After : in out Natural);
   procedure Check (This : Limit; Request : Http_Request; Response : in out Http_Response; Allowed : in out Boolean);

   function Wrap (This : Limit; Action : not null Handler) return Route_Handler;
   function Wrap (This : Limit; Action : Route_Handler)    return Route_Handler;

   ------------
   -- Health --
   ------------

   type Readiness_Check is access function (Request : Http_Request) return Boolean;

   procedure Liveness  (Request : Http_Request; Response : in out Http_Response);
   procedure Metrics_Page(Request : Http_Request; Response : in out Http_Response);
   function  Readiness (Check : Readiness_Check) return Route_Handler;
   procedure Add_Health_Routes(Routes : in out Router; Check : Readiness_Check := null);

   ------------------
   -- Request_Logs --
   ------------------

   -----------
   -- Lines --
   -----------

   procedure Log_Debug   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);
   procedure Log_Info    (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);
   procedure Log_Warning (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);
   procedure Log_Error   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);

   procedure Log_Debug   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);
   procedure Log_Info    (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);
   procedure Log_Warning (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);
   procedure Log_Error   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS);

   ------------
   -- Traces --
   ------------

   function Trace_Fields      (Trace : Trace_Context)     return Telemetry.Fields;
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

   -----------
   -- Spans --
   -----------

   MAX_TEXT : constant := 200;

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
   procedure Put_Text              (Into : in out Str; Length : in out Natural; Text : Str);

   ----------
   -- Span --
   ----------

   type Trace_Span is limited private;

   function  Start_Span   (Request : Http_Request; Name : Str)    return Trace_Span;
   function  Start_Span   (Context : Handler_Context; Name : Str) return Trace_Span;
   procedure Fail    (This : in out Trace_Span);
   function  Context (This : Trace_Span)                           return Handler_Context;


   ---------------------
   -- Trace Exporting --
   ---------------------

   -- Sends finished spans to an OpenTelemetry collector over OTLP/HTTP (JSON), in batches from a background task.
   DEFAULT_TRACE_ENDPOINT : constant Str := "http://localhost:4318/v1/traces";

   procedure Start_Tracing (Service      : Str;
                    Endpoint     : Str        := DEFAULT_TRACE_ENDPOINT;
                    Sample_Ratio : Long_Float := 1.0;
                    Headers      : Str        := "";
                    Queue_Limit  : Positive   := 4096;
                    Batch_Size   : Positive   := 512);

   procedure Start_Tracing_From_Environment (Default_Service : Str; Started : in out Boolean);
   procedure Flush_Traces;
   procedure Stop_Tracing;
   function  Tracing return Boolean;

   ------------
   -- Client --
   ------------

   -- An HTTP/1.1 client, for calling other services: one request per call, over TLS for https URLs.

   MAX_REDIRECTS   : constant := 5;
   FORM_MEDIA_TYPE : constant Str := "application/x-www-form-urlencoded";

   Request_Error : exception;

   type Path_Access is access constant Str;
   type Client_Response    is limited private;

   type Client_Settings is record
         Timeout          : Positive    := 30_000;
         Connect_Timeout  : Positive    := 10_000;
         Max_Response     : Positive    := 16 * 1_048_576;
         Follow_Redirects : Boolean     := False;
         Trust_File       : Path_Access := null;
      end record;

   DEFAULT_CLIENT_SETTINGS : constant Client_Settings := (others => <>);

   function Status  (This : Client_Response)             return Natural;
   function Version (This : Client_Response)             return Natural;
   function Content (This : Client_Response)             return Str;
   function Header  (This : Client_Response; Name : Str) return Str;

   procedure Get  (Url     : Str;
                   Answer  : in out Client_Response;
                   Headers : Str      := "";
                   Using   : Client_Settings := DEFAULT_CLIENT_SETTINGS);
   procedure Post (Url        : Str;
                   Content    : Str;
                   Answer     : in out Client_Response;
                   Media_Type : Str      := "application/json";
                   Headers    : Str      := "";
                   Using      : Client_Settings := DEFAULT_CLIENT_SETTINGS);
   procedure Send (Method     : Str;
                   Url        : Str;
                   Answer     : in out Client_Response;
                   Content    : Str      := "";
                   Media_Type : Str      := "application/json";
                   Headers    : Str      := "";
                   Using      : Client_Settings := DEFAULT_CLIENT_SETTINGS);

   function Url_Encode (Text : Str)         return Str is (Percent_Encode (Text));
   function Form_Pair  (Name, Value : Str) return Str is (Url_Encode (Name) & "=" & Url_Encode (Value));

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

   ------------
   -- Parser --
   ------------

   MAX_HEADERS : constant := 64;

   type Header_Field is record
         Name  : Span;
         Value : Span;
      end record;

   type    Header_Count is range 0..MAX_HEADERS;
   subtype Header_Index is Header_Count range 1..MAX_HEADERS;
   type    Header_List  is array (Header_Index) of Header_Field;

   type Parse_Outcome is (Complete, Incomplete, Invalid);

   type Request_Head (Outcome : Parse_Outcome := Incomplete) is record
         case Outcome is
            when Complete =>
               Verb         : Method;
               Verb_Text    : Span;
               Path         : Span;
               Query        : Span;
               Headers      : Header_List;
               Header_Total : Header_Count;
               Head_Length  : Positive;
               Body_Length  : Body_Size;
               Chunked      : Boolean;
               Keep_Alive   : Boolean;
            when Incomplete =>
               null;
            when Invalid =>
               Status : Status_Code;
         end case;
      end record;

   function Consistent (Head : Request_Head; Request : Str) return Boolean
      is (Head.Outcome /= Complete
            or else (Head.Head_Length <= Request'Length
                       and then Within (Head.Verb_Text, Request)
                       and then Within (Head.Path, Request)
                       and then Within (Head.Query, Request)
                       and then (for all I in 1..Head.Header_Total =>
                                   Within (Head.Headers (I).Name, Request) and then Within (Head.Headers (I).Value, Request))));

   function Parse_Head   (Request : Str; Within_Limits : Request_Limits := DEFAULT_LIMITS) return Request_Head;
   function Header_Value (Request : Str; Head : Request_Head; Name : Str)         return Span;

   --------------
   -- Requests --
   --------------

   procedure Set_Context        (This : in out Http_Request; To : Call_Context);
   procedure Load               (This : in out Http_Request; Bytes : in out Buffer; Valid : in out Boolean);
   procedure Load_Head          (This : in out Http_Request; Bytes : in out Buffer; Valid : in out Boolean);
   procedure Set_Client_Address (This : in out Http_Request; Address : Str);
   procedure Set_Streamed       (This : in out Http_Request);
   procedure Add_Parameter      (This : in out Http_Request; Name : Str; Value : Span);
   procedure Free               (This : in out Http_Request);
   function  Path_First         (This : Http_Request) return Positive;
   function  Is_Empty           (This : Http_Request) return Boolean;

   MAX_NAME    : constant := 32;
   MAX_ADDRESS : constant := 45;

   subtype Parameter_Name is Str (1..MAX_NAME);

   type Captured is record
         Name        : Parameter_Name            := (others => ' ');
         Name_Length : Natural range 0..MAX_NAME := 0;
         Value       : Span;
      end record;

   type Captured_List is array (1..MAX_PARAMETERS) of Captured;

   type Http_Request is limited record
         Bytes           : Buffer;
         Head            : Request_Head;
         Parameters      : Captured_List;
         Parameter_Total : Natural range 0..MAX_PARAMETERS := 0;
         Called          : Call_Context;
         Streamed        : Boolean                        := False;
         Client          : Str (1..MAX_ADDRESS)           := (others => ' ');
         Client_Length   : Natural range 0..MAX_ADDRESS   := 0;
      end record;

   function Client_Address (This : Http_Request) return Str                        is (This.Client (1..This.Client_Length));
   function Body_Streamed  (This : Http_Request) return Boolean                    is (This.Streamed);
   function Context        (This : Http_Request) return Call_Context               is (This.Called);
   function Worker         (This : Http_Request) return Worker_Count               is (This.Called.Worker);
   function Now            (This : Http_Request) return Sparrow.Unix_Seconds is (This.Called.Now);
   function Connection_Of     (This : Http_Request) return Connection_Id              is (This.Called.Connection);
   function Trace          (This : Http_Request) return Trace_Context              is (This.Called.Trace);
   function Is_Empty       (This : Http_Request) return Boolean                    is (This.Bytes.Data = null);

   -------------
   -- Routing --
   -------------

   type Route_Match is record
         Action       : Route_Handler_Access;
         Run          : Placement     := On_Reactor;
         Path_Matched : Boolean       := False;
         Index        : Natural       := 0;
         Body_Mode    : Body_Handling := Buffered;
      end record;

   procedure Find              (This : Router; Request : in out Http_Request; Result : in out Route_Match);
   procedure Free              (This : in out Router);
   function  Route_Count       (This : Router)                   return Natural;
   function  Has_Streamed_Body (This : Router)                   return Boolean;
   function  Pattern           (This : Router; Index : Positive) return Str;
   function  Verb              (This : Router; Index : Positive) return Method;

   type Route is record
         Verb    : Method        := Get;
         Pattern : Sparrow.Ptr_Str;
         Action  : Route_Handler_Access;
         Run     : Placement     := On_Worker;
         Mode    : Body_Handling := Buffered;
      end record;

   type Route_List is array (Positive range <>) of Route;

   type Router (Capacity : Positive) is limited record
         Routes       : Route_List (1..Capacity);
         Route_Total  : Natural   := 0;
         Fallback     : Route_Handler_Access;
         Fallback_Run : Placement := On_Reactor;
         Any_Streamed : Boolean   := False;
      end record;

   --------------
   -- Sessions --
   --------------

   TOKEN_LENGTH : constant := 24;
   ID_LENGTH    : constant := 43;

   subtype Session_Id is Str (1..ID_LENGTH);

   package Value_Maps is new Ada.Containers.Indefinite_Ordered_Maps (Str, Str);

   type Store is record
         Key         : Sparrow.Crypto.Key_Bytes := (others => NUL);
         Old_Key     : Sparrow.Crypto.Key_Bytes := (others => NUL);
         Has_Old_Key : Boolean                          := False;
         Table       : Session_Table_Access;
         Cookie_Name : Sparrow.Ptr_Str;
         Max_Age     : Positive                         := DEFAULT_MAX_AGE;
         Secure      : Boolean                          := True;
         Same_Site   : Same_Site_Policy       := Lax;
      end record;

   type Session is record
         Values   : Value_Maps.Map;
         Token    : Str (1..TOKEN_LENGTH) := (others => ' ');
         Issued   : Long                  := 0;
         Changed  : Boolean               := True;
         Id       : Session_Id            := (others => ' ');
         Stored   : Boolean               := False;
         Old_Id   : Session_Id            := (others => ' ');
         Drop_Old : Boolean               := False;
      end record;

   type Saved (User_Length, Data_Length : Natural) is record
         User    : Str (1..User_Length);
         Data    : Str (1..Data_Length);
         Expires : Long;
      end record;

   package Saved_Maps is new Ada.Containers.Indefinite_Hashed_Maps (Key_Type        => Str,
                                                                    Element_Type    => Saved,
                                                                    Hash            => Hash,
                                                                    Equivalent_Keys => "=");

   protected type Guarded_Sessions is
         procedure Write       (Id : Str; Item : Saved; Now : Long);
         procedure Delete      (Id : Str);
         procedure Delete_User (User : Str);
         function  Read        (Id : Str; Now : Long) return Str;
         function  Count       return Natural;
      private
         procedure Delete_Matching (User : Str; Expired_Before : Long);
         Sessions : Saved_Maps.Map;
         Writes   : Natural := 0;
      end;

   -------------
   -- Streams --
   -------------

   type Member_Array is array (Positive range <>) of Connection_Id;

   protected type Group (Capacity : Positive) is
      procedure Add     (Member : Connection_Id; Added : in out Boolean);
      procedure Remove  (Member : Connection_Id);
      procedure Prune;
      function  Members return Member_Array;
   private
      Items : Member_Array (1..Capacity);
      Total : Natural := 0;
   end;

   ----------------
   -- WebSockets --
   ----------------

   type Socket_Upgrade is record
         Handlers        : Endpoint_Access;
         Number          : Positive := 1;
         Allowed_Origins : Sparrow.Ptr_Str;
      end record;

   ---------------------
   -- Multipart_Forms --
   ---------------------

   type Part (Name_Length, File_Length, Type_Length, Content_Length, Path_Length : Natural) is record
         Name         : Str (1..Name_Length);
         File_Name    : Str (1..File_Length);
         Content_Type : Str (1..Type_Length);
         Content      : Str (1..Content_Length);
         Path         : Str (1..Path_Length);
         Size         : Long := 0;
      end record;

   package Part_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Part);

   type Form is record
         Parts : Part_Vectors.Vector;
      end record;

   ----------
   -- CORS --
   ----------

   type Policy is record
         Origins     : Sparrow.Ptr_Str;
         Methods     : Sparrow.Ptr_Str;
         Headers     : Sparrow.Ptr_Str;
         Exposed     : Sparrow.Ptr_Str;
         Credentials : Boolean := False;
         Max_Age     : Natural := 600;
      end record;

   type Shared_Route is record
         Rules  : Policy;
         Action : Handler;
      end record;

   -----------------
   -- Rate_Limits --
   -----------------

   SHARD_COUNT : constant := 16;

   type Bucket is record
         Tokens  : Long_Float;
         Updated : Duration;
      end record;

   package Bucket_Maps is new Ada.Containers.Indefinite_Hashed_Maps
      (Key_Type => Str, Element_Type => Bucket, Hash => Hash, Equivalent_Keys => "=");

   protected type Shard is
         procedure Take (Key         : Str;
                         Rate        : Long_Float;
                         Burst       : Positive;
                         Max_Keys    : Natural;
                         Allowed     : in out Boolean;
                         Retry_After : in out Natural);
      private
         Buckets : Bucket_Maps.Map;
      end;

   type Shard_Array is array (0..SHARD_COUNT - 1) of Shard;

   type Bucket_Shards (Max_Keys : Positive) is limited record
         Shards : Shard_Array;
      end record;

   type Limit is record
         Rate  : Long_Float := 1.0;
         Burst : Positive   := 1;
         Key   : Key_Function;
         Store : Bucket_Store_Access;
      end record;

   type Limited_Route is record
         Rule   : Limit;
         Action : Route_Handler;
      end record;

   -----------
   -- Spans --
   -----------

   type Trace_Span is new Ada.Finalization.Limited_Controlled with record
         Within  : Call_Context;
         Item    : Finished_Span;
         Records : Boolean := False;
      end record;

   procedure Finalize (This : in out Trace_Span);


   -------------
   -- Chunked --
   -------------

   -- The chunked transfer coding, decoded incrementally: the server's request bodies and the client's responses.
   package Chunked is

      LARGEST_BODY : constant := 2 ** 62 - 16;

      subtype Body_Size is Long range 0..2 ** 62;

      type Decoder_State is
         (Size_Start, Size, Extension, Size_End, Data, Data_End, Data_End_Line, Trailer_Start, Trailer, Trailer_Line_End,
          Final_Line_End, Done, Failed);

      type Decoder is record
            State         : Decoder_State := Size_Start;
            Remaining     : Body_Size     := 0;
            Decoded       : Body_Size     := 0;
            Framing       : Natural       := 0;
            Body_Limit    : Body_Size     := 0;
            Framing_Limit : Natural       := 0;
            Too_Large     : Boolean       := False;
         end record;

      function New_Decoder (Max_Body_Length : Body_Size; Max_Framing : Natural) return Decoder
         is ((Body_Limit => Max_Body_Length, Framing_Limit => Max_Framing, others => <>));

      function Valid (This : Decoder) return Boolean
         is (This.Body_Limit <= LARGEST_BODY
               and then This.Decoded <= This.Body_Limit
               and then This.Framing <= This.Framing_Limit
               and then (if This.State in Extension | Size_End | Data then This.Remaining <= This.Body_Limit - This.Decoded)
               and then (if This.State = Data then This.Remaining > 0)
               and then (if This.State = Size then This.Remaining <= This.Body_Limit + 15));

      procedure Decode (This : in out Decoder; Received : Str; Consumed : in out Natural; Content : in out Span);
   end;

   -----------------
   -- Client Wire --
   -----------------

   -- The client's URLs and response heads.
   package Client_Wire is

      MAX_HOST_LENGTH : constant := 255;
      MAX_HEADERS     : constant := 100;

      type Port_Number   is range 0..65_535;
      type Header_Count  is range 0..MAX_HEADERS;
      type Parse_Outcome is (Complete, Incomplete, Invalid);
      type Body_Framing  is (No_Body, Sized, Chunks, Until_Close);

      subtype Header_Index is Header_Count range 1..MAX_HEADERS;
      subtype Body_Size    is Chunked.Body_Size;
      subtype Status_Code  is Natural range 100..999;

      ----------
      -- URLs --
      ----------

      type Url_Parts (Valid : Boolean := False) is record
            case Valid is
               when True =>
                  Secure    : Boolean;
                  Host      : Span;
                  Bracketed : Boolean;
                  Port      : Port_Number;
                  Target    : Span;
               when False =>
                  null;
            end case;
         end record;

      function Consistent (Parts : Url_Parts; Url : Str) return Boolean
         is (not Parts.Valid
               or else (Length (Parts.Host) in 1..MAX_HOST_LENGTH and then Within (Parts.Host, Url) and then Within (Parts.Target, Url)));

      function Split_Url (Url : Str) return Url_Parts;

      -----------
      -- Heads --
      -----------

      type Header is record
            Name  : Span;
            Value : Span;
         end record;

      type Header_List is array (Header_Index) of Header;

      type Response_Head (Outcome : Parse_Outcome := Incomplete) is record
            case Outcome is
               when Complete =>
                  Status        : Status_Code;
                  Minor_Version : Natural range 0..1;
                  Headers       : Header_List;
                  Header_Total  : Header_Count;
                  Head_Length   : Positive;
                  Framing       : Body_Framing;
                  Body_Length   : Body_Size;
               when Incomplete | Invalid =>
                  null;
            end case;
         end record;

      function Consistent (Head : Response_Head; Answer : Str) return Boolean
         is (Head.Outcome /= Complete
               or else (Head.Head_Length <= Answer'Length
                          and then (for all I in 1..Head.Header_Total =>
                                      Within (Head.Headers (I).Name, Answer) and then Within (Head.Headers (I).Value, Answer))));

      function Parse_Head   (Answer : Str; Asked_Head : Boolean; Max_Head_Length : Positive) return Response_Head;
      function Header_Value (Answer : Str; Head : Response_Head; Name : Str)                  return Span;
   end;


   type Client_Response is new Ada.Finalization.Limited_Controlled with record
         Status  : Natural := 0;
         Version : Natural := 0;
         Head    : Sparrow.Buffer;
         Parsed  : Client_Wire.Response_Head;
         Content : Sparrow.Buffer;
      end record;

   procedure Finalize (This : in out Client_Response);

   type Tls_Context is limited record
         Inner : aliased Tls.Context;
      end record;

   -- Deflate (RFC 1951) and its gzip framing (RFC 1952), for compressed responses.
   package Deflate is

      use Interfaces;

      type State is limited private;

      procedure Compress (Work : in out State; Input : Str; Output : in out Str; Last : in out Natural; Fits : in out Boolean);

   private

      WINDOW_SIZE   : constant := 32_768;
      HASH_BITS     : constant := 15;
      BLOCK_SYMBOLS : constant := 16_384;

      type Hash_Index   is mod 2 ** HASH_BITS;
      type Window_Index is mod WINDOW_SIZE;
      type Head_Table   is array (Hash_Index) of Unsigned_32;
      type Chain_Table  is array (Window_Index) of Unsigned_16;

      subtype Symbol_Index is Positive range 1..BLOCK_SYMBOLS;

      type Symbol_Table is array (Symbol_Index) of Unsigned_16;

      type State is limited record
            Head    : Head_Table   := (others => 0);
            Chain   : Chain_Table  := (others => 0);
            Lengths : Symbol_Table := (others => 0);
            Values  : Symbol_Table := (others => 0);
         end record;

   end;

   package Gzip is

      use Interfaces;

      OVERHEAD : constant := 18;

      procedure Compress (Work    : in out Deflate.State;
                          Input   : Str;
                          Output  : in out Str;
                          Last    : in out Natural;
                          Fits    : in out Boolean;
                          Padding : Natural := 0);

      function Crc_32 (Data : Str; Previous : Unsigned_32 := 0) return Unsigned_32;

   end;

   -- The internal packages, whose bodies are at the end of the body.

   package Hpack_Tables is

      STATIC_SIZE : constant := 61;

      subtype Code_Length is Positive range 5..30;
      subtype Symbol      is Natural range 0..256;

      type Static_Index is range 1..STATIC_SIZE;

      type Static_Entry is record
            Name_First, Name_Last, Value_First, Value_Last : Natural;
         end record;

      END_OF_STRING : constant Symbol := 256;

      ------------------
      -- Static Table --
      ------------------

      STATIC_TEXT : constant Str :=
        ":authority:methodGET:methodPOST:path/:path/index.html:schemehttp:schemehttps:status200:sta"
         & "tus204:status206:status304:status400:status404:status500accept-charsetaccept-encodinggzip,"
         & " deflateaccept-languageaccept-rangesacceptaccess-control-allow-originageallowauthorization"
         & "cache-controlcontent-dispositioncontent-encodingcontent-languagecontent-lengthcontent-loca"
         & "tioncontent-rangecontent-typecookiedateetagexpectexpiresfromhostif-matchif-modified-sincei"
         & "f-none-matchif-rangeif-unmodified-sincelast-modifiedlinklocationmax-forwardsproxy-authenti"
         & "cateproxy-authorizationrangerefererrefreshretry-afterserverset-cookiestrict-transport-secu"
         & "ritytransfer-encodinguser-agentvaryviawww-authenticate";

      STATIC_ENTRIES : constant array (Static_Index) of Static_Entry :=
         ((1, 10, 11, 10), (11, 17, 18, 20), (21, 27, 28, 31), (32, 36, 37, 37), (38, 42, 43, 53), (54, 60, 61, 64),
          (65, 71, 72, 76), (77, 83, 84, 86), (87, 93, 94, 96), (97, 103, 104, 106), (107, 113, 114, 116),
          (117, 123, 124, 126), (127, 133, 134, 136), (137, 143, 144, 146), (147, 160, 161, 160), (161, 175, 176, 188),
          (189, 203, 204, 203), (204, 216, 217, 216), (217, 222, 223, 222), (223, 249, 250, 249), (250, 252, 253, 252),
          (253, 257, 258, 257), (258, 270, 271, 270), (271, 283, 284, 283), (284, 302, 303, 302), (303, 318, 319, 318),
          (319, 334, 335, 334), (335, 348, 349, 348), (349, 364, 365, 364), (365, 377, 378, 377), (378, 389, 390, 389),
          (390, 395, 396, 395), (396, 399, 400, 399), (400, 403, 404, 403), (404, 409, 410, 409), (410, 416, 417, 416),
          (417, 420, 421, 420), (421, 424, 425, 424), (425, 432, 433, 432), (433, 449, 450, 449), (450, 462, 463, 462),
          (463, 470, 471, 470), (471, 489, 490, 489), (490, 502, 503, 502), (503, 506, 507, 506), (507, 514, 515, 514),
          (515, 526, 527, 526), (527, 544, 545, 544), (545, 563, 564, 563), (564, 568, 569, 568), (569, 575, 576, 575),
          (576, 582, 583, 582), (583, 593, 594, 593), (594, 599, 600, 599), (600, 609, 610, 609), (610, 634, 635, 634),
          (635, 651, 652, 651), (652, 661, 662, 661), (662, 665, 666, 665), (666, 668, 669, 668), (669, 684, 685, 684));

      ------------------
      -- Huffman Code --
      ------------------

      FIRST_CODE   : constant array (Code_Length) of Natural :=
         (0, 20, 92, 248, 0, 1016, 2042, 4090, 8184, 16380, 32764, 0, 0, 0, 524272, 1048550, 2097116, 4194258, 8388568,
          16777194, 33554412, 67108832, 134217694, 268435426, 0, 1073741820);
      CODE_COUNT   : constant array (Code_Length) of Symbol :=
         (10, 26, 32, 6, 0, 5, 3, 2, 6, 2, 3, 0, 0, 0, 3, 8, 13, 26, 29, 12, 4, 15, 19, 29, 0, 4);
      FIRST_SYMBOL : constant array (Code_Length) of Symbol :=
         (0, 10, 36, 68, 0, 74, 79, 82, 84, 90, 92, 0, 0, 0, 95, 98, 106, 119, 145, 174, 186, 190, 205, 224, 0, 253);
      BY_CODE      : constant array (Symbol) of Symbol :=
         (48, 49, 50, 97, 99, 101, 105, 111, 115, 116, 32, 37, 45, 46, 47, 51, 52, 53, 54, 55, 56, 57, 61, 65, 95, 98,
          100, 102, 103, 104, 108, 109, 110, 112, 114, 117, 58, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79,
          80, 81, 82, 83, 84, 85, 86, 87, 89, 106, 107, 113, 118, 119, 120, 121, 122, 38, 42, 44, 59, 88, 90, 33, 34, 40,
          41, 63, 39, 43, 124, 35, 62, 0, 36, 64, 91, 93, 126, 94, 125, 60, 96, 123, 92, 195, 208, 128, 130, 131, 162,
          184, 194, 224, 226, 153, 161, 167, 172, 176, 177, 179, 209, 216, 217, 227, 229, 230, 129, 132, 133, 134, 136,
          146, 154, 156, 160, 163, 164, 169, 170, 173, 178, 181, 185, 186, 187, 189, 190, 196, 198, 228, 232, 233, 1, 135,
          137, 138, 139, 140, 141, 143, 147, 149, 150, 151, 152, 155, 157, 158, 165, 166, 168, 174, 175, 180, 182, 183,
          188, 191, 197, 231, 239, 9, 142, 144, 145, 148, 159, 171, 206, 215, 225, 236, 237, 199, 207, 234, 235, 192, 193,
          200, 201, 202, 205, 210, 213, 218, 219, 238, 240, 242, 243, 255, 203, 204, 211, 212, 214, 221, 222, 223, 241,
          244, 245, 246, 247, 248, 250, 251, 252, 253, 254, 2, 3, 4, 5, 6, 7, 8, 11, 12, 14, 15, 16, 17, 18, 19, 20, 21,
          23, 24, 25, 26, 27, 28, 29, 30, 31, 127, 220, 249, 10, 13, 22, 256);

   end;

   package Hpack is

      TABLE_CAPACITY : constant := 4096;

      type Decoder is private;
      type Outcome is (Decoded, Malformed, Too_Large);

      type Field is record
            Name_First  : Positive := 1;
            Name_Last   : Natural  := 0;
            Value_First : Positive := 1;
            Value_Last  : Natural  := 0;
         end record;

      type Field_Array is array (Positive range <>) of Field;

      function New_Decoder return Decoder;

      function Within (Item : Field; Last : Natural) return Boolean
         is (Item.Name_First - 1 <= Item.Name_Last and then Item.Name_Last <= Last
               and then Item.Value_First - 1 <= Item.Value_Last and then Item.Value_Last <= Last);

      procedure Decode (This      : in out Decoder;
                        Block     : Str;
                        Text      : in out Str;
                        Text_Last : in out Natural;
                        Fields    : in out Field_Array;
                        Count     : in out Natural;
                        Result    : in out Outcome);

      procedure Encode_Status  (Into : in out Buffer; Status : Status_Code);
      procedure Encode_Field   (Into : in out Buffer; Name, Value : Str);
      procedure Encode_Integer (Into : in out Buffer; Value : Natural; Prefix_Bits : Positive; Flags : Natural);
      procedure Decode_Huffman (Source : Str; Text : in out Str; Last : in out Natural; Result : in out Outcome);

   private

      MAX_ENTRIES : constant := TABLE_CAPACITY / 32;

      type Ring_Position  is mod TABLE_CAPACITY;
      type Entry_Position is mod MAX_ENTRIES;

      subtype Table_Size is Natural range 0..TABLE_CAPACITY;

      type Table_Entry is record
            Start        : Ring_Position := 0;
            Name_Length  : Table_Size    := 0;
            Value_Length : Table_Size    := 0;
         end record;

      type Byte_Ring  is array (Ring_Position)  of Char;
      type Entry_Ring is array (Entry_Position) of Table_Entry;

      type Decoder is record
            Bytes     : Byte_Ring                    := (others => ' ');
            Next_Byte : Ring_Position                := 0;
            Entries   : Entry_Ring;
            Newest    : Entry_Position               := Entry_Position'Last;
            Count     : Natural range 0..MAX_ENTRIES := 0;
            Size      : Table_Size                   := 0;
            Max_Size  : Table_Size                   := TABLE_CAPACITY;
         end record;

      function New_Decoder return Decoder is ((others => <>));

   end;

   package Frames is

      subtype Opcode is Natural range 0..15;

      CONTINUATION    : constant Opcode := 0;
      TEXT            : constant Opcode := 1;
      BINARY          : constant Opcode := 2;
      CLOSE           : constant Opcode := 8;
      PING            : constant Opcode := 9;
      PONG            : constant Opcode := 10;
      MAX_HEAD_LENGTH : constant        := 14;

      type Frame_Outcome is (Whole_Head, Short, Refused);

      type Frame_Head (Outcome : Frame_Outcome := Short) is record
            case Outcome is
               when Whole_Head =>
                  Final          : Boolean;
                  Kind           : Opcode;
                  Payload_First  : Positive;
                  Payload_Length : Natural;
               when Short =>
                  null;
               when Refused =>
                  Close_Code : Natural;
            end case;
         end record;

      function Total_Length (Head : Frame_Head)          return Positive is (Head.Payload_First - 1 + Head.Payload_Length);
      function Read_Head    (Data : Str; Largest : Natural) return Frame_Head;
      function Unmasked     (Data : Str; Head : Frame_Head) return Str;

   end;

   package Http_2 is

      PREFACE     : constant Str := "PRI * HTTP/2.0" & CR & LF & CR & LF & "SM" & CR & LF & CR & LF;
      MAX_STREAMS : constant     := 100;
      FRAME_SIZE  : constant     := 16_384;

      type Stream_Id  is range 0..2 ** 31 - 1;
      type Event_Kind is (No_Event, Head_Ready, Request_Ready, Refused, Body_Ready, Stream_Reset);
      type Session    is limited private;

      subtype Lane is Positive range 1..MAX_STREAMS;

      type Event is record
            Kind   : Event_Kind  := No_Event;
            Place  : Lane        := 1;
            Stream : Stream_Id   := 0;
            Status : Status_Code := OK;
         end record;

      -------------
      -- Session --
      -------------

      procedure Start        (This : in out Session; Limits : Http.Request_Limits; Output : in out Buffer);
      procedure Receive      (This   : in out Session;
                              Input  : Str;
                              Now    : Sparrow.Milliseconds;
                              Used   : in out Natural;
                              Output : in out Buffer);
      procedure Go_Away      (This : in out Session; Output : in out Buffer);
      procedure Free         (This : in out Session);
      function  Failed       (This : Session) return Boolean;
      function  Going_Away   (This : Session) return Boolean;
      function  Open_Streams (This : Session) return Natural;

      --------------
      -- Requests --
      --------------

      procedure Next_Event    (This : in out Session; Item : in out Event);
      procedure Buffer_Body   (This : in out Session; Place : Lane; Output : in out Buffer);
      procedure Stream_Body   (This : in out Session; Place : Lane);
      procedure Take_Request  (This : in out Session; Place : Lane; Into : in out Buffer);
      procedure Take_Body     (This : in out Session; Place : Lane; Count : Natural; Output : in out Buffer);
      function  Place_Of      (This : Session; Stream : Stream_Id)               return Natural;
      function  Holds         (This : Session; Place : Lane; Stream : Stream_Id) return Boolean;
      function  Head          (This : Session; Place : Lane)                     return Str;
      function  Received      (This : Session; Place : Lane)                     return Str;
      function  Body_Ended    (This : Session; Place : Lane)                     return Boolean;
      function  Body_Too_Long (This : Session; Place : Lane)                     return Boolean;

      -------------
      -- Answers --
      -------------

      procedure Respond      (This           : in out Session;
                              Place          : Lane;
                              Status         : Status_Code;
                              Header_Lines   : Str;
                              Content        : in out Buffer;
                              Content_Length : Long;
                              Finished       : Boolean;
                              Output         : in out Buffer);
      procedure Push         (This : in out Session; Place : Lane; Data : Str);
      function  Takes_Push   (This : Session; Place : Lane) return Boolean;
      function  Unsent       (This : Session; Place : Lane) return Natural;
      procedure Finish       (This : in out Session; Place : Lane);
      procedure Fill         (This : in out Session; Output : in out Buffer; Limit : Natural);
      function  Pending_Data (This : Session) return Natural;

   private

      LARGEST_WINDOW    : constant := 2 ** 31 - 1;
      CONNECTION_WINDOW : constant := 16_777_216;
      MAX_EVENTS        : constant := 4 * MAX_STREAMS;

      subtype Held_Buffer is Buffer;
      subtype Window_Size is Long range -LARGEST_WINDOW..LARGEST_WINDOW;
      subtype Body_Total  is Long range 0..2 ** 62;

      type Body_Handling  is (Undecided, Buffered, Streamed);
      type Event_Position is mod MAX_EVENTS;
      type Event_Ring     is array (Event_Position) of Event;

      type Stream_Record is record
            Id              : Stream_Id                := 0;
            Receiving       : Boolean                  := False;
            Sending         : Boolean                  := False;
            Responded       : Boolean                  := False;
            Reported        : Boolean                  := False;
            Discarding      : Boolean                  := False;
            Handling        : Body_Handling            := Undecided;
            Head            : Held_Buffer;
            Content         : Held_Buffer;
            Declared_Length : Long range -1..10 ** 18 := -1;
            Received_Total  : Body_Total               := 0;
            Receive_Window  : Window_Size              := 0;
            Send_Window     : Window_Size              := 0;
            Output          : Held_Buffer;
            Output_Sent     : Natural                  := 0;
            End_After       : Boolean                  := False;
         end record;

      type Stream_Array is array (Lane) of Stream_Record;

      type Session is limited record
            Limits             : Http.Request_Limits;
            Decoder            : Hpack.Decoder;
            Streams            : Stream_Array;
            Open_Count         : Natural range 0..MAX_STREAMS            := 0;
            Events             : Event_Ring;
            First_Event        : Event_Position                          := 0;
            Event_Count        : Natural range 0..MAX_EVENTS             := 0;
            Preface_Seen       : Boolean                                 := False;
            Settings_Seen      : Boolean                                 := False;
            Failed             : Boolean                                 := False;
            Going_Away         : Boolean                                 := False;
            Last_Client_Stream : Stream_Id                               := 0;
            Block              : Held_Buffer;
            Block_Stream       : Stream_Id                               := 0;
            Block_Ends_Stream  : Boolean                                 := False;
            Block_Is_Trailer   : Boolean                                 := False;
            Block_Ignored      : Boolean                                 := False;
            Receive_Window     : Window_Size                             := 65_535;
            Receive_Credit     : Long range 0..CONNECTION_WINDOW / 2     := 0;
            Send_Window        : Window_Size                             := 65_535;
            Peer_Initial       : Long range 0..LARGEST_WINDOW            := 65_535;
            Next_Lane          : Lane                                    := 1;
            Reset_Window_Start : Sparrow.Milliseconds                      := 0;
            Resets_In_Window   : Natural range 0..1_000                  := 0;
         end record;

   end;

   package Delivery is

      MAX_ENDPOINTS : constant             := 64;
      PIPE_CAPACITY : constant             := 65_536;
      CLIENT_CLOSED : constant Status_Code := 499;
      MAX_LANES     : constant             := 100;

      subtype Reactor_Index is Positive;

      ----------
      -- Jobs --
      ----------

      type Job_Kind is (Handle_Request, Push_Data, Push_Close, Socket_Message, Socket_Closed, Body_Wanted);

      type Job;
      type Job_Access is access Job;

      type Job is limited record
            Kind       : Job_Kind      := Handle_Request;
            Request    : Http.Http_Request;
            Response   : Http.Http_Response;
            Action     : Http.Route_Handler_Access;
            Data       : Buffer;
            Binary     : Boolean       := False;
            Endpoint   : Natural       := 0;
            Reactor    : Reactor_Index := 1;
            Slot       : Positive      := 1;
            Generation : Natural       := 0;
            Stream     : Natural       := 0;
            Trace      : Trace_Context := NO_TRACE;
            Next       : Job_Access;
         end record;

      procedure Free  (Item : in out Job_Access);
      procedure Post  (Item : in out Job_Access);
      function  Id_Of (Item : Job) return Connection_Id;

      protected type Mailbox is
            procedure Push     (Item : in out Job_Access);
            procedure Take_All (Chain : in out Job_Access);
         private
            First, Last : Job_Access;
         end;

      type Mailbox_Array        is array (Reactor_Index range <>) of Mailbox;
      type Mailbox_Array_Access is access Mailbox_Array;
      type Waker_Array          is array (Reactor_Index range <>) of IO.Waker;
      type Waker_Array_Access   is access Waker_Array;

      Mailboxes : Mailbox_Array_Access;
      Wakers    : Waker_Array_Access;

      ----------
      -- Live --
      ----------

      type Live_Value        is new Natural with Atomic;
      type Live_Array        is array (Positive range <>) of Live_Value;
      type Live_Array_Access is access Live_Array;
      type Live_Table        is array (Reactor_Index range <>) of Live_Array_Access;
      type Live_Table_Access is access Live_Table;

      Live : Live_Table_Access;

      function Is_Live (Id : Connection_Id) return Boolean;

      ---------------
      -- Endpoints --
      ---------------

      type Message_Action is access procedure (State   : System.Address;
                                               Socket  : Connection_Id;
                                               Message : Str;
                                               Binary  : Boolean;
                                               Context : Call_Context);

      type Close_Action is access procedure (State : System.Address; Socket : Connection_Id);

      type Endpoint_Entry is record
            State       : System.Address    := System.Null_Address;
            On_Message  : Message_Action;
            On_Close    : Close_Action;
            Run         : Http.Placement := Http.On_Worker;
            Max_Message : Positive          := 1;
         end record;

      type Endpoint_Table is array (1..MAX_ENDPOINTS) of Endpoint_Entry;

      Endpoints      : Endpoint_Table;
      Endpoint_Total : Natural := 0;

      function Register (Item : Endpoint_Entry) return Positive;

      -----------
      -- Pipes --
      -----------

      type Pipe_State is (Flowing, Finished, Broken);

      protected type Body_Pipe is
            procedure Open   (Generation : Natural; Stream : Natural := 0);
            procedure Put    (Data : Str; Taken : in out Natural);
            procedure Finish;
            procedure Break  (Status : Status_Code);

            entry Take (Generation  : Natural;
                        Stream      : Natural;
                        Into        : in out Str;
                        Last        : in out Natural;
                        State       : in out Pipe_State;
                        Status      : in out Status_Code;
                        Wanted_More : in out Boolean);
         private
            Ring         : Str (1..PIPE_CAPACITY);
            First        : Positive    := 1;
            Length       : Natural     := 0;
            Current      : Pipe_State  := Broken;
            Why          : Status_Code := CLIENT_CLOSED;
            Owner        : Natural     := 0;
            Owner_Stream : Natural     := 0;
            Waiting      : Boolean     := False;
         end;

      type Pipe_Access       is access Body_Pipe;
      type Pipe_Array        is array (Positive range <>) of Pipe_Access;
      type Pipe_Array_Access is access Pipe_Array;
      type Pipe_Table        is array (Reactor_Index range <>) of Pipe_Array_Access;
      type Pipe_Table_Access is access Pipe_Table;

      Pipes : Pipe_Table_Access;

      -----------
      -- Lanes --
      -----------

      type Lane_Stream       is new Natural with Atomic;
      type Lane_Stream_Array is array (1..MAX_LANES) of Lane_Stream;
      type Lane_Pipe_Array   is array (1..MAX_LANES) of Pipe_Access with Atomic_Components;

      type Lane_Record is limited record
            Streams : Lane_Stream_Array := (others => 0);
            Pipes   : Lane_Pipe_Array   := (others => null);
         end record;

      type Lane_Access       is access Lane_Record;
      type Lane_Slots        is array (Positive range <>) of Lane_Access with Atomic_Components;
      type Lane_Slots_Access is access Lane_Slots;
      type Lane_Table        is array (Reactor_Index range <>) of Lane_Slots_Access;
      type Lane_Table_Access is access Lane_Table;

      Lanes : Lane_Table_Access;

      function Lane_Of (Id : Connection_Id) return Natural;

   end;

   package Bodies is

      procedure Read            (Request : Http.Http_Request; Into : in out Str; Last : in out Natural);
      function  Read_All        (Request : Http.Http_Request; Max_Length : Positive) return Str;
      function  Declared_Length (Request : Http.Http_Request)                        return Long;

   end;

   package Compression is

      MINIMUM_LENGTH : constant := 1024;

      function  Accepts_Gzip (Accept_Encoding : Str) return Boolean;
      function  Compressible (Media_Type : Str)      return Boolean;
      procedure Apply        (Request : Http.Http_Request; Response : in out Http.Http_Response);

   end;

   package Multipart_Scanning is

      MAX_INDEX : constant Positive := Positive'Last - 8;

      type Part_Head is record
            Name, File_Name, Kind : Span := EMPTY;
         end record;

      type Step_Kind is (Part_Found, Closed, Malformed);

      type Step is record
            Kind    : Step_Kind := Malformed;
            Head    : Span      := EMPTY;
            Content : Span      := EMPTY;
            Next    : Positive  := 1;
         end record;

      function Find      (Text, Pattern : Str)                       return Natural;
      function Parameter (Value, Key : Str)                          return Span;
      function Read_Head (Head : Str)                                return Part_Head;
      function Next_Part (Data, Marker : Str; Position : Positive)   return Step;

   end;

   package Ranges is

      ----------------
      -- Byte_Range --
      ----------------

      subtype Byte_Count is Long range 0..2 ** 62;

      type Range_Kind is (Whole, Part, Unsatisfiable);

      type Byte_Range is record
            Kind  : Range_Kind := Whole;
            First : Byte_Count := 0;
            Last  : Byte_Count := 0;
         end record;

      -----------
      -- Parse --
      -----------

      function Parse (Header : Str; Size : Byte_Count) return Byte_Range;

   end;

   package Route_Patterns is

      MAX_CAPTURES : constant          := Http.MAX_PARAMETERS;
      MAX_INDEX    : constant Positive := Positive'Last - 2;

      type Problem is (None, No_Leading_Slash, Bad_Capture_Name, Star_Not_Last, Too_Many_Captures, Repeated_Name);

      type Capture is record
            Name  : Span := EMPTY;
            Value : Span := EMPTY;
         end record;

      type Capture_List is array (1..MAX_CAPTURES) of Capture;

      function  Check         (Pattern : Str)       return Problem;
      function  Matches       (Pattern, Path : Str) return Boolean;
      procedure Find_Captures (Pattern, Path : Str; Captures : in out Capture_List; Count : in out Natural);

   end;

   package Session_Envelope is

      TOKEN_LENGTH : constant          := 24;
      MAX_INDEX    : constant Positive := Positive'Last - TOKEN_LENGTH - 2;

      procedure Read_Head  (Text : Str; Issued : in out Long; Token : in out Span; Next : in out Positive; Valid : in out Boolean);
      procedure Read_Field (Text : Str; Position : in out Positive; Field : in out Span; Valid : in out Boolean);

   end;

end;
