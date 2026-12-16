with Arena;
with Example_Tls;
with Game_Api;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;

---------------
-- Blob_Game --
---------------

procedure Blob_Game is
   SITE_ROOT : constant Str := Sparrow.Environment ("SITE_ROOT", Default => "blob_game/public");
   Routes    : Router (Capacity => 2);
   begin
      Add (Routes, Get, "/api/play", Sparrow.Http.Serve (Game_Api.Players, On_Reactor, Max_Message => 64), On_Reactor);
      Add (Routes, Get, "/*file",    Sparrow.Http.Folder (SITE_ROOT));

      Arena.Start;
      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, Security => Example_Tls.Security);
      Arena.Stop;
   end;
