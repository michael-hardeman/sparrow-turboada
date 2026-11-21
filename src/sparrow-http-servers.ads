with Sparrow.Http.Parser;
with Sparrow.Http.Routers;
with Sparrow.IO.Sockets;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;
with Sparrow.Tls;

package Sparrow.Http.Servers is

  type Worker_Hook is access procedure (Worker : Worker_Id);

  type Configuration is record
      Address           : IO.Sockets.IP_Address  := IO.Sockets.LOOPBACK;
      Port              : IO.Sockets.Port_Number := 8080;
      Reactors          : Natural                := 0;
      Workers           : Worker_Id              := 8;
      Limits            : Parser.Limits          := Parser.DEFAULT_LIMITS;
      Max_Connections   : Positive               := 16_384;
      Idle_Timeout      : Times.Milliseconds     := 60_000;
      Handshake_Timeout : Times.Milliseconds     := 10_000;
      Queue_Limit       : Positive               := 10_000;
      Catch_Signals     : Boolean                := True;
      Access_Log        : Boolean                := True;
      Trust_Trace       : Boolean                := True;
      Behind_Proxy      : Boolean                := False;
      Http_2            : Boolean                := True;
      Compression       : Boolean                := True;
    end record;

  type Worker_Hooks is record
      On_Start : Worker_Hook;
      On_Stop  : Worker_Hook;
    end record;

  NO_HOOKS : constant Worker_Hooks := (null, null);

  Start_Error : exception;

  ------------
  -- Server --
  ------------

  procedure Run              (Settings : Configuration;
                              Routes   : Routers.Router;
                              Hooks    : Worker_Hooks                := NO_HOOKS;
                              Security : access constant Tls.Context := null);
  procedure Stop;
  function  Is_Stopping      return Boolean;
  function  From_Environment (Defaults : Configuration := (others => <>)) return Configuration;

end;
