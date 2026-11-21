--  Routes: which handler answers which method and path, and on which kind of task it runs.
--
--  A pattern is a path of literal segments, ":name" segments that match any one segment, and optionally a
--  final "*name" that matches the rest:
--
--     /articles                       /articles/:slug/comments/:id                /static/*file
--
--  Routes are tried in the order they were added and the first match wins. A router is built at start-up,
--  then only read: every reactor shares it without locking.
with Sparrow.Buffers;
with System;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Http.Routers is

   --  Short names for a handler's parameter types, so a handler package needs only "use Sparrow.Http.Routers":
   --
   --     procedure Show (Request : Http_Request; Response : in out Http_Response);
   --
   --  The worker, the time, the connection and the trace are the request's: Requests.Worker (Request), ...
   subtype Http_Request is Requests.Request;
   subtype Http_Response is Responses.Response;
   subtype Handler_Context is Call_Context;   --  what WebSocket handlers are given in place of a request

   --  A handler fills Response. It must not keep Request, Response or anything inside them after it returns.
   --  An exception that leaves a handler is logged and answered with 500.
   type Handler is access procedure (Request : Requests.Request; Response : in out Responses.Response);

   --  A handler that carries settings or state, such as a static folder (Static.Folder), a CORS policy around
   --  another handler (Cors.Allow) or a WebSocket endpoint (Websockets.Serve): Run called with Context, which its
   --  maker allocated and keeps for the program's life. Run may be called on several tasks at once.
   type Context_Action is access procedure
     (Context : System.Address; Request : Http_Request; Response : in out Http_Response);

   type Route_Handler is record
      Action  : Handler        := null;   --  set: a handler procedure, and Run and Context are not used
      Run     : Context_Action := null;
      Context : System.Address := System.Null_Address;
   end record;

   procedure Handle (This : Route_Handler; Request : Http_Request; Response : in out Http_Response);

   type Route_Handler_Access is access constant Route_Handler;

   --  Route makes a handler of a value of State: it keeps a copy of This, on the heap for the program's life, and
   --  Answer is called with it. Instantiate it at library level.
   generic
      type State is private;
      with procedure Answer (This : State; Request : Http_Request; Response : in out Http_Response);
   package Object_Routes is
      function Route (This : State) return Route_Handler;
      procedure Run (Context : System.Address; Request : Http_Request; Response : in out Http_Response);
   end Object_Routes;

   --  Where a handler runs.
   --    On_Reactor: on the event loop, between socket events. For handlers that only compute: they must not
   --                block (no database, no file reads, no bcrypt), or every connection of that reactor waits.
   --    On_Worker:  handed to a worker task, which may block. The default, and the place for database calls.
   type Placement is (On_Reactor, On_Worker);

   --  How a request's body reaches the handler.
   --    Buffered: whole, in Requests.Content, before the handler runs; at most Limits.Max_Body_Length.
   --    Streamed: as it arrives, read with Sparrow.Http.Bodies while the handler runs; at most
   --              Limits.Max_Streamed_Length. For uploads larger than memory should hold. Only On_Worker.
   type Body_Handling is (Buffered, Streamed);

   type Router (Capacity : Positive) is limited private;

   Too_Many_Routes : exception;
   Invalid_Pattern : exception;

   --  Raises Invalid_Pattern for a pattern that does not start with '/', has an empty or repeated name, more
   --  than Requests.Max_Parameters names, or a '*' segment that is not last; Program_Error for a streamed body
   --  on the reactor.
   procedure Add
     (This    : in out Router;
      Verb    : Method;
      Pattern : Str;
      Action    : not null Handler;
      Run       : Placement := On_Worker;
      Body_Mode : Body_Handling := Buffered);

   --  The same with a handler object; the router keeps a copy of Action.
   procedure Add
     (This    : in out Router;
      Verb    : Method;
      Pattern : Str;
      Action    : Route_Handler;
      Run       : Placement := On_Worker;
      Body_Mode : Body_Handling := Buffered);

   --  Answers what no route matches (the default answers 404, or 405 when the path matches under another
   --  method).
   procedure Set_Fallback (This : in out Router; Action : not null Handler; Run : Placement := On_Reactor);
   procedure Set_Fallback (This : in out Router; Action : Route_Handler; Run : Placement := On_Reactor);

   ---------------------------------------------------------------------------------------------------------------
   --  For the server, and for tests.

   type Route_Match is record
      Action         : Route_Handler_Access;    --  null: nothing matched and there is no fallback
      Run            : Placement := On_Reactor;
      Path_Matched   : Boolean := False;        --  some route has this path, under whatever method
      Index          : Natural := 0;            --  the route's place in the order added; 0: the fallback or none
      Body_Mode      : Body_Handling := Buffered;
   end record;

   --  Find the route for Request's method and path and record its captures in Request.
   procedure Find (This : Router; Request : in out Requests.Request; Result : in out Route_Match);

   --  The routes added, for the server's metrics and traces.
   function Route_Count (This : Router) return Natural;
   function Has_Streamed_Body (This : Router) return Boolean;
   function Pattern (This : Router; Index : Positive) return Str;
   function Verb (This : Router; Index : Positive) return Method;

   procedure Free (This : in out Router);

private

   type Route is record
      Verb    : Method := Get;
      Pattern : Sparrow.Buffers.Ptr_Str;
      Action  : Route_Handler_Access;
      Run     : Placement := On_Worker;
      Mode    : Body_Handling := Buffered;
   end record;

   type Route_List is array (Positive range <>) of Route;

   type Router (Capacity : Positive) is limited record
      Routes       : Route_List (1 .. Capacity);
      Route_Total  : Natural := 0;
      Fallback     : Route_Handler_Access;
      Fallback_Run : Placement := On_Reactor;
      Any_Streamed : Boolean := False;
   end record;

end Sparrow.Http.Routers;
