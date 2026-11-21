with Unchecked_Conversion;
with System;
with Sparrow.Base64;
with Sparrow.Crypto.Hashes;
with Sparrow.Encoding;
with Sparrow.Http.Delivery;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Strings;        use Sparrow.Strings;

package body Sparrow.Http.Websockets is

  HANDSHAKE_GUID : constant Str := "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
  KEY_LENGTH     : constant     := 24;
  VERSION        : constant Str := "13";
  SCHEME_MARK    : constant Str := "://";

  type Ptr_Endpoint is access all Endpoint;

  function To_Endpoint is new Unchecked_Conversion (System.Address, Ptr_Endpoint);

  function Accept_Key (Key : Str) return Str is
    (Base64.Encode (Crypto.Hashes.Hash (Crypto.Sha1, Key & HANDSHAKE_GUID)));

  function Has_Item (List : Str; Separator : Char; Wanted : Str; Trimmed : Boolean) return Boolean is
    Start : Positive := List'First;
    begin
      for I in List'First..List'Last + 1 loop
        if I > List'Last or else List (I) = Separator then
          declare
            ITEM : constant Str := (if Trimmed then Trim (List (Start..I - 1), Both) else Str'(List (Start..I - 1)));
          begin
            if ITEM'Length > 0 and then Encoding.Equal_Ignoring_Case (ITEM, Wanted) then return True; end if;
          end;
          Start := I + 1;
        end if;
      end loop;
      return False;
    end;

  function Has_Token (Value, Token : Str) return Boolean is (Has_Item (Value, ',', Token, Trimmed => True));

  function Origin_Allowed (Origin, Host, Allowed : Str) return Boolean is
    (declare
       MARK : constant Natural := Index (Origin, SCHEME_MARK);
     begin
       (if Origin'Length = 0 or else Allowed = "*" then True
        elsif Allowed'Length = 0
        then MARK > 0 and then Encoding.Equal_Ignoring_Case (Origin (MARK + SCHEME_MARK'Length..Origin'Last), Host)
        else Has_Item (Allowed, ' ', Origin, Trimmed => False)));

  ---------------
  -- Endpoints --
  ---------------

  procedure Forward_Message (State   : System.Address;
                             Socket  : Connection_Id;
                             Message : Str;
                             Binary  : Boolean;
                             Context : Handler_Context) is
    TARGET : Endpoint renames To_Endpoint (State).all;
    begin
      TARGET.On_Message (TARGET.State, Socket, Message, Binary, Context);
    end;

  procedure Forward_Close (State : System.Address; Socket : Connection_Id) is
    TARGET : Endpoint renames To_Endpoint (State).all;
    begin
      if TARGET.On_Close /= null then TARGET.On_Close (TARGET.State, Socket); end if;
    end;

  procedure Answer (This : Upgrade; Request : Http_Request; Response : in out Http_Response) is
    KEY : constant Str := Requests.Header (Request, "Sec-WebSocket-Key");
    begin
      if not Has_Token (Requests.Header (Request, "Upgrade"), "websocket")
        or else not Has_Token (Requests.Header (Request, "Connection"), "upgrade")
        or else KEY'Length /= KEY_LENGTH
      then
        Responses.Send (Response, BAD_REQUEST, "A WebSocket handshake was expected.");
      elsif Requests.Header (Request, "Sec-WebSocket-Version") /= VERSION then
        Responses.Set_Header (Response, "Sec-WebSocket-Version", VERSION);
        Responses.Fail (Response, UPGRADE_REQUIRED);
      elsif not Origin_Allowed (Requests.Header (Request, "Origin"), Requests.Header (Request, "Host"), This.Allowed_Origins.all)
      then
        Responses.Fail (Response, FORBIDDEN);
      else
        Responses.Clear (Response);
        Response.Status   := SWITCHING_PROTOCOLS;
        Response.Mode     := Responses.Upgrade;
        Response.Endpoint := This.Number;
        Responses.Set_Header (Response, "Upgrade",              "websocket");
        Responses.Set_Header (Response, "Connection",           "Upgrade");
        Responses.Set_Header (Response, "Sec-WebSocket-Accept", Accept_Key (KEY));
        if This.Handlers.On_Open /= null then
          This.Handlers.On_Open (This.Handlers.State, Requests.Connection (Request), Request);
        end if;
      end if;
    end;

  package Upgrade_Routes is new Object_Routes (Upgrade, Answer);

  function Serve (Handlers        : not null Endpoint_Access;
                  Run             : Placement := On_Worker;
                  Max_Message     : Positive  := 1_048_576;
                  Allowed_Origins : Str       := "") return Route_Handler is
    NUMBER : constant Positive := Delivery.Register ((State       => Handlers.all'Address,
                                                      On_Message  => Forward_Message'Access,
                                                      On_Close    => Forward_Close'Access,
                                                      Run         => Run,
                                                      Max_Message => Max_Message));
    begin
      return Upgrade_Routes.Route ((Handlers => Handlers, Number => NUMBER, Allowed_Origins => new Str'(Allowed_Origins)));
    end;

end;
