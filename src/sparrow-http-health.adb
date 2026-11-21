with Unchecked_Conversion;
with System;
with Sparrow.Http.Responses;
with Sparrow.Http.Servers;
with Sparrow.Metrics;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Http.Health is

   procedure Live (Request : Http_Request; Response : in out Http_Response) is
   begin
      Responses.Send (Response, OK, "ok");
      Responses.Set_Header (Response, "Cache-Control", "no-store");
   end Live;

   procedure Metrics (Request : Http_Request; Response : in out Http_Response) is
   begin
      Responses.Begin_Content (Response, OK, Sparrow.Metrics.Text_Media_Type);
      Sparrow.Metrics.Write_Text (Response.Content);
      Responses.Set_Header (Response, "Cache-Control", "no-store");
   end Metrics;

   type Readiness_State is record
      Check : Readiness_Check;
   end record;
   type Ptr_Readiness_State is access all Readiness_State;
   function To_State is new Unchecked_Conversion (System.Address, Ptr_Readiness_State);

   procedure Answer_Readiness (Context : System.Address; Request : Http_Request; Response : in out Http_Response) is
      This : Readiness_State renames To_State (Context).all;

      function Checked return Boolean is
      begin
         return This.Check = null or else This.Check (Request);
      exception
         when others =>
            return False;
      end Checked;
   begin
      if not Servers.Is_Stopping and then Checked then
         Responses.Send (Response, OK, "ready");
      else
         Responses.Send (Response, Service_Unavailable, "not ready");
      end if;
      Responses.Set_Header (Response, "Cache-Control", "no-store");
   end Answer_Readiness;

   function Readiness (Check : Readiness_Check) return Route_Handler is
      State : constant Ptr_Readiness_State := new Readiness_State'(Check => Check);
   begin
      return (Run => Answer_Readiness'Access, Context => State.all'Address, others => <>);
   end Readiness;

   procedure Add (Routes : in out Router; Check : Readiness_Check := null) is begin
      Routers.Add (Routes, Get, "/healthz", Live'Access, Run => On_Reactor);
      Routers.Add (Routes, Get, "/readyz", Readiness (Check),
                   Run => (if Check = null then On_Reactor else On_Worker));
      Routers.Add (Routes, Get, "/metrics", Metrics'Access, Run => On_Reactor);
   end Add;

end Sparrow.Http.Health;
