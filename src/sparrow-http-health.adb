with Unchecked_Conversion;
with System;
with Sparrow.Http.Responses;
with Sparrow.Http.Servers;
with Sparrow.Metrics;
with Sparrow.Strings;         use Sparrow.Strings;

package body Sparrow.Http.Health is

  type Readiness_State is record
      Check : Readiness_Check;
    end record;

  type Ptr_Readiness_State is access all Readiness_State;

  function To_State is new Unchecked_Conversion (System.Address, Ptr_Readiness_State);

  procedure Uncached (Response : in out Http_Response) is
    begin
      Responses.Set_Header (Response, "Cache-Control", "no-store");
    end;

  procedure Live (Request : Http_Request; Response : in out Http_Response) is
    begin
      Responses.Send (Response, OK, "ok");
      Uncached (Response);
    end;

  procedure Metrics (Request : Http_Request; Response : in out Http_Response) is
    begin
      Responses.Begin_Content (Response, OK, Sparrow.Metrics.TEXT_MEDIA_TYPE);
      Sparrow.Metrics.Write_Text (Response.Content);
      Uncached (Response);
    end;

  function Passes (Check : Readiness_Check; Request : Http_Request) return Boolean is
    begin
      return Check = null or else Check (Request);
    exception when others =>
      return False;
    end;

  procedure Answer_Readiness (Context : System.Address; Request : Http_Request; Response : in out Http_Response) is
    begin
      if not Servers.Is_Stopping and then Passes (To_State (Context).Check, Request)
      then Responses.Send (Response, OK, "ready");
      else Responses.Send (Response, SERVICE_UNAVAILABLE, "not ready");
      end if;
      Uncached (Response);
    end;

  function Readiness (Check : Readiness_Check) return Route_Handler is
    ((Run     => Answer_Readiness'Access,
      Context => Ptr_Readiness_State'(new Readiness_State'(Check => Check)).all'Address,
      others  => <>));

  procedure Add (Routes : in out Router; Check : Readiness_Check := null) is
    begin
      Routers.Add (Routes, Get, "/healthz", Live'Access,       Run => On_Reactor);
      Routers.Add (Routes, Get, "/readyz",  Readiness (Check), Run => (if Check = null then On_Reactor else On_Worker));
      Routers.Add (Routes, Get, "/metrics", Metrics'Access,    Run => On_Reactor);
    end;

end;
