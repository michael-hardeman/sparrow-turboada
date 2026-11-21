with Sparrow.Encoding;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Strings;        use Sparrow.Strings;

package body Sparrow.Http.Cors is

  function Listed_In (Origin, Allowed : Str) return Boolean is
    (declare
       SPACE : constant Natural := Index (Allowed, ' ');
       LAST  : constant Natural := (if SPACE = 0 then Allowed'Last else SPACE - 1);
     begin
       Allowed (Allowed'First..LAST) = Origin
         or else (SPACE /= 0 and then Listed_In (Origin, Allowed (SPACE + 1..Allowed'Last))));

  function Listed (Origin, Allowed : Str) return Boolean is
    (Origin'Length > 0 and then (Allowed = "*" or else Listed_In (Origin, Allowed)));

  function Allow (Origins     : Str;
                  Methods     : Str     := "GET, POST, PUT, PATCH, DELETE";
                  Headers     : Str     := "Content-Type, Authorization";
                  Exposed     : Str     := "";
                  Credentials : Boolean := False;
                  Max_Age     : Natural := 600) return Policy is
    (if Credentials and then Origins = "*"
     then raise Program_Error with "CORS: credentials cannot be allowed to every origin"
     else (Origins     => new Str'(Origins),
           Methods     => new Str'(Methods),
           Headers     => new Str'(Headers),
           Exposed     => new Str'(Exposed),
           Credentials => Credentials,
           Max_Age     => Max_Age));

  procedure Apply (This : Policy; Request : Http_Request; Response : in out Http_Response) is
    ORIGIN : constant Str := Requests.Header (Request, "Origin");
    begin
      Responses.Set_Header (Response, "Vary", "Origin");
      if not Listed (ORIGIN, This.Origins.all) then return; end if;
      Responses.Set_Header (Response, "Access-Control-Allow-Origin",
                            (if This.Origins.all = "*" and then not This.Credentials then "*" else ORIGIN));
      if This.Credentials then Responses.Set_Header (Response, "Access-Control-Allow-Credentials", "true"); end if;
      if This.Exposed'Length > 0 then
        Responses.Set_Header (Response, "Access-Control-Expose-Headers", This.Exposed.all);
      end if;
    end;

  procedure Answer_Preflight (Rules : Policy; Request : Http_Request; Response : in out Http_Response) is
    begin
      Responses.Clear (Response);
      Response.Status := NO_CONTENT;
      Apply (Rules, Request, Response);
      if not Listed (Requests.Header (Request, "Origin"), Rules.Origins.all) then return; end if;
      Responses.Set_Header (Response, "Access-Control-Allow-Methods", Rules.Methods.all);
      Responses.Set_Header (Response, "Access-Control-Allow-Headers", Rules.Headers.all);
      Responses.Set_Header (Response, "Access-Control-Max-Age",       Encoding.Decimal_Image (Long (Rules.Max_Age)));
    end;

  procedure Answer_Shared (This : Shared_Route; Request : Http_Request; Response : in out Http_Response) is
    begin
      This.Action (Request, Response);
      Apply (This.Rules, Request, Response);
    end;

  package Preflight_Routes is new Object_Routes (Policy,       Answer_Preflight);
  package Shared_Routes    is new Object_Routes (Shared_Route, Answer_Shared);

  function Preflight (This : Policy)                            return Route_Handler is (Preflight_Routes.Route (This));
  function Share     (This : Policy; Action : not null Handler) return Route_Handler is
    (Shared_Routes.Route ((Rules => This, Action => Action)));

end;
