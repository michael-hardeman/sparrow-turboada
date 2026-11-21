with System;
with Sparrow.Buffers;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Http.Websockets is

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

private

  type Upgrade is record
      Handlers        : Endpoint_Access;
      Number          : Positive := 1;
      Allowed_Origins : Sparrow.Buffers.Ptr_Str;
    end record;

end;
