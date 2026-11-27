with Arena;
with Example_Tls;
with Game_Api;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;

---------------
-- Blob_Game --
---------------

procedure Blob_Game is
   Routes : Router (Capacity => 2);
   begin
      Add (Routes, Get, "/api/play", Sparrow.Http.Serve (Game_Api.Players, On_Reactor, Max_Message => 64), On_Reactor);
      Add (Routes, Get, "/*file",    Sparrow.Http.Folder ("blob_game/public"));

      Arena.Start;
      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, Security => Example_Tls.Security);
      Arena.Stop;
   end;
