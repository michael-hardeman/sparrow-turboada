with Arena;
with Sparrow;         use Sparrow;
with Sparrow.Encoding;
with Sparrow.Http.Requests;
with Sparrow.Http.Streams;
with Sparrow.Strings; use Sparrow.Strings;

package body Game_Api is

  procedure On_Open (State : System.Address; Socket : Connection_Id; Request : Http_Request) is
    NAME   : constant Str_UTF8 := Sparrow.Http.Requests.Query_Text (Request, "name");
    Joined : Boolean;
    begin
      Arena.Join ((if NAME'Length in 1..32 then NAME else "Blob"), Socket, Joined);
      if not Joined then
        Sparrow.Http.Streams.Close (Socket);
      end if;
    end;

  procedure On_Message (State   : System.Address;
                        Socket  : Connection_Id;
                        Message : Str;
                        Binary  : Boolean;
                        Context : Handler_Context) is
    Space : Natural := 0;
    X, Y  : Long;
    Valid : Boolean;
    begin
      if Message = "respawn" then
        Arena.Respawn (Socket);
        return;
      end if;
      for Index in Message'Range loop
        if Message (Index) = ' ' then
          Space := Index;
        end if;
      end loop;
      if Space = 0 then
        return;
      end if;
      Sparrow.Encoding.Parse_Decimal (Message (Message'First..Space - 1), X, Valid);
      if Valid then
        Sparrow.Encoding.Parse_Decimal (Message (Space + 1..Message'Last), Y, Valid);
      end if;
      if Valid and then abs X < 1_000_000 and then abs Y < 1_000_000 then
        Arena.Steer (Socket, Long_Float (X), Long_Float (Y));
      end if;
    end;

  procedure On_Close (State : System.Address; Socket : Connection_Id) is
    begin
      Arena.Leave (Socket);
    end;

  function Players return Sparrow.Http.Websockets.Endpoint_Access is
    (new Sparrow.Http.Websockets.Endpoint'(State      => System.Null_Address,
                                           On_Message => On_Message'Access,
                                           On_Open    => On_Open'Access,
                                           On_Close   => On_Close'Access));

end;
