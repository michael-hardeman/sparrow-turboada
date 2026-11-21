with Unchecked_Conversion;
with System;
with Sparrow.Base64;
with Sparrow.Crypto.Hashes;
with Sparrow.Encoding;
with Sparrow.Http.Delivery;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Http.Websockets is

   Handshake_Guid : constant Str := "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

   function Accept_Key (Key : Str) return Str is
     (Base64.Encode (Crypto.Hashes.Hash (Crypto.Sha1, Key & Handshake_Guid)));

   --  Whether the comma-separated list Value holds Token, ignoring case and spaces.
   function Has_Token (Value, Token : Str) return Boolean is
      Start : Positive := Value'First;
   begin
      for Index in Value'First .. Value'Last + 1 loop
         if Index > Value'Last or else Value (Index) = ',' then
            if Encoding.Equal_Ignoring_Case
                 (Trim (Value (Start .. Index - 1), Both), Token)
            then
               return True;
            end if;
            Start := Index + 1;
         end if;
      end loop;
      return False;
   end Has_Token;

   function Origin_Allowed (Origin, Host, Allowed : Str) return Boolean is
      Marker : constant Natural := Index (Origin, "://");
   begin
      if Origin'Length = 0 or else Allowed = "*" then
         return True;
      elsif Allowed'Length = 0 then
         return Marker > 0 and then Encoding.Equal_Ignoring_Case (Origin (Marker + 3 .. Origin'Last), Host);
      end if;
      --  A space-separated list of whole origins.
      declare
         Start : Positive := Allowed'First;
      begin
         for Index in Allowed'First .. Allowed'Last + 1 loop
            if Index > Allowed'Last or else Allowed (Index) = ' ' then
               if Index > Start and then Encoding.Equal_Ignoring_Case (Allowed (Start .. Index - 1), Origin) then
                  return True;
               end if;
               Start := Index + 1;
            end if;
         end loop;
      end;
      return False;
   end Origin_Allowed;

   --  What the server calls, passed on to the application's endpoint.
   type Ptr_Endpoint is access all Endpoint;
   function To_Endpoint is new Unchecked_Conversion (System.Address, Ptr_Endpoint);

   procedure Forward_Message
     (State : System.Address; Socket : Connection_Id; Message : Str; Binary : Boolean; Context : Handler_Context)
   is
      Target : Endpoint renames To_Endpoint (State).all;
   begin
      Target.On_Message (Target.State, Socket, Message, Binary, Context);
   end Forward_Message;

   procedure Forward_Close (State : System.Address; Socket : Connection_Id) is
      Target : Endpoint renames To_Endpoint (State).all;
   begin
      if Target.On_Close /= null then
         Target.On_Close (Target.State, Socket);
      end if;
   end Forward_Close;

   procedure Answer (This : Upgrade; Request : Http_Request; Response : in out Http_Response);
   package Upgrade_Routes is new Object_Routes (Upgrade, Answer);

   function Serve
     (Handlers        : not null Endpoint_Access;
      Run             : Placement := On_Worker;
      Max_Message     : Positive := 1_048_576;
      Allowed_Origins : Str := "") return Route_Handler
   is
      Number : constant Positive :=
        Delivery.Register ((State      => Handlers.all'Address,
                            On_Message => Forward_Message'Access,
                            On_Close   => Forward_Close'Access,
                            Run        => Run,
                            Max_Message => Max_Message));
   begin
      return Upgrade_Routes.Route ((Handlers => Handlers, Number => Number,
                                    Allowed_Origins => new Str'(Allowed_Origins)));
   end Serve;

   procedure Answer (This : Upgrade; Request : Http_Request; Response : in out Http_Response) is
      Key : constant Str := Requests.Header (Request, "Sec-WebSocket-Key");
   begin
      if not Has_Token (Requests.Header (Request, "Upgrade"), "websocket")
        or else not Has_Token (Requests.Header (Request, "Connection"), "upgrade")
        or else Key'Length /= 24
      then
         Responses.Send (Response, Bad_Request, "A WebSocket handshake was expected.");
         return;
      elsif Requests.Header (Request, "Sec-WebSocket-Version") /= "13" then
         Responses.Set_Header (Response, "Sec-WebSocket-Version", "13");
         Responses.Fail (Response, Upgrade_Required);
         return;
      elsif not Origin_Allowed (Requests.Header (Request, "Origin"), Requests.Header (Request, "Host"),
                                This.Allowed_Origins.all)
      then
         Responses.Fail (Response, Forbidden);
         return;
      end if;

      Responses.Clear (Response);
      Response.Status   := Switching_Protocols;
      Response.Mode     := Responses.Upgrade;
      Response.Endpoint := This.Number;
      Responses.Set_Header (Response, "Upgrade", "websocket");
      Responses.Set_Header (Response, "Connection", "Upgrade");
      Responses.Set_Header (Response, "Sec-WebSocket-Accept", Accept_Key (Key));
      if This.Handlers.On_Open /= null then
         This.Handlers.On_Open (This.Handlers.State, Requests.Connection (Request), Request);
      end if;
   end Answer;

end Sparrow.Http.Websockets;
