with Arena;
with Example_Tls;
with Game_Api;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Servers;
with Sparrow.Http.Static;
with Sparrow.Http.Websockets;
with Sparrow.Strings;      use Sparrow.Strings;

---------------
-- Blob_Game --
---------------

procedure Blob_Game is
  Routes : Router (Capacity => 2);
  begin
    Add (Routes, Get, "/api/play", Sparrow.Http.Websockets.Serve (Game_Api.Players, On_Reactor, Max_Message => 64), On_Reactor);
    Add (Routes, Get, "/*file",    Sparrow.Http.Static.Folder ("blob_game/public"));

    Arena.Start;
    Sparrow.Http.Servers.Run (Sparrow.Http.Servers.From_Environment, Routes, Security => Example_Tls.Security);
    Arena.Stop;
  end;
