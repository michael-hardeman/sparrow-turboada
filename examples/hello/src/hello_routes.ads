with Sparrow.Http.Routers; use Sparrow.Http.Routers;

-- The handlers of Hello. Each may run on any task.
package Hello_Routes is

  procedure Root   (Request : Http_Request; Response : in out Http_Response);
  procedure Greet  (Request : Http_Request; Response : in out Http_Response);
  procedure Digest (Request : Http_Request; Response : in out Http_Response); -- JSON with the name's SHA-256

end;
