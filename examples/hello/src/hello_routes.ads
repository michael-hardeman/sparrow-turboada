with Sparrow.Http.Routers; use Sparrow.Http.Routers;

package Hello_Routes is

  procedure Root   (Request : Http_Request; Response : in out Http_Response);
  procedure Greet  (Request : Http_Request; Response : in out Http_Response);
  procedure Digest (Request : Http_Request; Response : in out Http_Response);

end;
