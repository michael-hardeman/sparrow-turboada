with System;
with Sparrow.Buffers;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Strings;        use Sparrow.Strings;

package Sparrow.Http.Routers is

  Too_Many_Routes : exception;
  Invalid_Pattern : exception;

  subtype Http_Request    is Requests.Request;
  subtype Http_Response   is Responses.Response;
  subtype Handler_Context is Call_Context;

  type Placement     is (On_Reactor, On_Worker);
  type Body_Handling is (Buffered, Streamed);

  --------------
  -- Handlers --
  --------------

  type Handler        is access procedure (Request : Requests.Request; Response : in out Responses.Response);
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

  ------------
  -- Server --
  ------------

  type Route_Match is record
      Action       : Route_Handler_Access;
      Run          : Placement     := On_Reactor;
      Path_Matched : Boolean       := False;
      Index        : Natural       := 0;
      Body_Mode    : Body_Handling := Buffered;
    end record;

  procedure Find              (This : Router; Request : in out Requests.Request; Result : in out Route_Match);
  procedure Free              (This : in out Router);
  function  Route_Count       (This : Router)                   return Natural;
  function  Has_Streamed_Body (This : Router)                   return Boolean;
  function  Pattern           (This : Router; Index : Positive) return Str;
  function  Verb              (This : Router; Index : Positive) return Method;

private

  type Route is record
      Verb    : Method        := Get;
      Pattern : Sparrow.Buffers.Ptr_Str;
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

end;
