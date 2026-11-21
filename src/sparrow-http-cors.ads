with Sparrow.Buffers;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Http.Cors is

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

private

  type Policy is record
      Origins     : Sparrow.Buffers.Ptr_Str;
      Methods     : Sparrow.Buffers.Ptr_Str;
      Headers     : Sparrow.Buffers.Ptr_Str;
      Exposed     : Sparrow.Buffers.Ptr_Str;
      Credentials : Boolean := False;
      Max_Age     : Natural := 600;
    end record;

  type Shared_Route is record
      Rules  : Policy;
      Action : Handler;
    end record;

end;
