--  WebSockets (RFC 6455): a route that upgrades its connection, then messages both ways until either side
--  closes. The server does the framing, answers pings, pings quiet clients and closes the silent ones.
--
--     Routers.Add (Routes, Get, "/chat", Websockets.Serve (new Websockets.Endpoint'(State => Room'Address,
--                                                                    On_Message => Chat'Access, others => <>)));
--
--  Send with Sparrow.Http.Streams: Send (text), Send_Bytes (binary), Close, and Groups for broadcasting.
--
--  A text Message has been checked to be UTF-8; a message is at most Max_Message bytes (larger ones close the
--  socket with 1009). Messages of one socket reach On_Message one at a time, in order; messages of different
--  sockets may reach it at the same time, on different tasks. Run chooses where (On_Reactor only for handlers
--  that never block). An exception that leaves On_Message closes the socket with 1011.
--
--  Browsers let any page open a WebSocket to any site, with the user's cookies: the Origin check is what stops
--  another site's page from talking to yours as your user. By default only pages from the same host may
--  connect; Serve's Allowed_Origins lists others ("https://app.example https://admin.example"), or "*" for any.
--  Clients that send no Origin (not browsers) are let in.
with Sparrow.Buffers;
with System;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Http.Websockets is

   --  What an application does with its sockets. One endpoint serves every socket of its route; each action is
   --  called with the endpoint's State, and On_Open and On_Close may be null.
   type Message_Action is access procedure
     (State : System.Address; Socket : Connection_Id; Message : Str; Binary : Boolean; Context : Handler_Context);
   type Open_Action is access procedure (State : System.Address; Socket : Connection_Id; Request : Http_Request);
   type Close_Action is access procedure (State : System.Address; Socket : Connection_Id);

   type Endpoint is record
      State      : System.Address := System.Null_Address;
      On_Message : Message_Action;
      On_Open    : Open_Action  := null;
      On_Close   : Close_Action := null;
   end record;

   type Endpoint_Access is access all Endpoint;

   --  The route that upgrades its connection (or answers 400, 403, 426), then calls On_Open: add it for GET.
   function Serve
     (Handlers        : not null Endpoint_Access;
      Run             : Placement := On_Worker;
      Max_Message     : Positive := 1_048_576;
      Allowed_Origins : Str := "") return Route_Handler;

   --  Sec-WebSocket-Accept for a client's Sec-WebSocket-Key.
   function Accept_Key (Key : Str) return Str;

   --  Whether a browser page from Origin may connect to Host under Allowed (as Endpoint's Allowed_Origins).
   function Origin_Allowed (Origin, Host, Allowed : Str) return Boolean;

private

   type Upgrade is record
      Handlers        : Endpoint_Access;
      Number          : Positive := 1;                 --  its place among Sparrow.Http.Delivery's endpoints
      Allowed_Origins : Sparrow.Buffers.Ptr_Str;
   end record;

end Sparrow.Http.Websockets;
