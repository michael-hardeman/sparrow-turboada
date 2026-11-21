with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Http.Health is

  type Readiness_Check is access function (Request : Http_Request) return Boolean;

  procedure Live      (Request : Http_Request; Response : in out Http_Response);
  procedure Metrics   (Request : Http_Request; Response : in out Http_Response);
  function  Readiness (Check : Readiness_Check) return Route_Handler;
  procedure Add       (Routes : in out Router; Check : Readiness_Check := null);

end;
