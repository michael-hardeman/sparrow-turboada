with Sparrow.Encoding;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Http.Cors is

   function Listed (Origin, Allowed : Str) return Boolean is
      Start : Positive := Allowed'First;
   begin
      if Origin'Length = 0 then
         return False;
      elsif Allowed = "*" then
         return True;
      end if;
      for Index in Allowed'First .. Allowed'Last + 1 loop
         if Index > Allowed'Last or else Allowed (Index) = ' ' then
            if Index > Start and then Allowed (Start .. Index - 1) = Origin then   --  origins compare exactly
               return True;
            end if;
            Start := Index + 1;
         end if;
      end loop;
      return False;
   end Listed;

   function Allow
     (Origins     : Str;
      Methods     : Str := "GET, POST, PUT, PATCH, DELETE";
      Headers     : Str := "Content-Type, Authorization";
      Exposed     : Str := "";
      Credentials : Boolean := False;
      Max_Age     : Natural := 600) return Policy
   is begin
      if Credentials and then Origins = "*" then
         raise Program_Error with "CORS: credentials cannot be allowed to every origin";
      end if;
      return (Origins     => new Str'(Origins),
              Methods     => new Str'(Methods),
              Headers     => new Str'(Headers),
              Exposed     => new Str'(Exposed),
              Credentials => Credentials,
              Max_Age     => Max_Age);
   end Allow;

   procedure Apply (This : Policy; Request : Http_Request; Response : in out Http_Response) is
      Origin : constant Str := Requests.Header (Request, "Origin");
   begin
      Responses.Set_Header (Response, "Vary", "Origin");   --  caches must keep answers per origin
      if not Listed (Origin, This.Origins.all) then
         return;
      end if;
      Responses.Set_Header (Response, "Access-Control-Allow-Origin",
                            (if This.Origins.all = "*" and then not This.Credentials then "*" else Origin));
      if This.Credentials then
         Responses.Set_Header (Response, "Access-Control-Allow-Credentials", "true");
      end if;
      if This.Exposed'Length > 0 then
         Responses.Set_Header (Response, "Access-Control-Expose-Headers", This.Exposed.all);
      end if;
   end Apply;

   procedure Answer_Preflight (Rules : Policy; Request : Http_Request; Response : in out Http_Response) is
   begin
      Responses.Clear (Response);
      Response.Status := No_Content;
      Apply (Rules, Request, Response);
      if Listed (Requests.Header (Request, "Origin"), Rules.Origins.all) then
         Responses.Set_Header (Response, "Access-Control-Allow-Methods", Rules.Methods.all);
         Responses.Set_Header (Response, "Access-Control-Allow-Headers", Rules.Headers.all);
         Responses.Set_Header (Response, "Access-Control-Max-Age", Encoding.Decimal_Image (Long (Rules.Max_Age)));
      end if;
   end Answer_Preflight;

   procedure Answer_Shared (This : Shared_Route; Request : Http_Request; Response : in out Http_Response) is
   begin
      This.Action (Request, Response);
      Apply (This.Rules, Request, Response);
   end Answer_Shared;

   package Preflight_Routes is new Object_Routes (Policy, Answer_Preflight);
   package Shared_Routes    is new Object_Routes (Shared_Route, Answer_Shared);

   function Preflight (This : Policy) return Route_Handler is (Preflight_Routes.Route (This));

   function Share (This : Policy; Action : not null Handler) return Route_Handler is
     (Shared_Routes.Route ((Rules => This, Action => Action)));

end Sparrow.Http.Cors;
