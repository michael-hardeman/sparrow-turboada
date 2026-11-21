with Bookmark_Api;
with Example_Tls;
with Sparrow;              use Sparrow;
with Sparrow.Crypto.Random;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Health;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Servers;
with Sparrow.IO.Process;
with Sparrow.Logs;
with Sparrow.Open_Telemetry;
with Sparrow.Strings;      use Sparrow.Strings;

------------------
-- Rest_Service --
------------------

procedure Rest_Service is
  HOOKS   : constant Sparrow.Http.Servers.Worker_Hooks :=
    (On_Start => Bookmark_Api.Open_Connection'Access, On_Stop => Bookmark_Api.Close_Connection'Access);
  GIVEN   : constant Str := Sparrow.IO.Process.Environment ("API_SECRET");
  Routes  : Router (Capacity => 8);
  Secret  : Str (1..32);
  Tracing : Boolean;
  begin
    if GIVEN'Length >= 32 then
      Bookmark_Api.Set_Secret (GIVEN);
    else
      Sparrow.Crypto.Random.Fill (Secret);
      Bookmark_Api.Set_Secret (Secret);
    end if;

    Sparrow.Http.Health.Add (Routes, Check => Bookmark_Api.Database_Ready'Access);
    Add (Routes, Get,    "/api/bookmarks",     Bookmark_Api.List'Access);
    Add (Routes, Post,   "/api/bookmarks",     Bookmark_Api.Create'Access);
    Add (Routes, Get,    "/api/bookmarks/:id", Bookmark_Api.Show'Access);
    Add (Routes, Put,    "/api/bookmarks/:id", Bookmark_Api.Replace'Access);
    Add (Routes, Delete, "/api/bookmarks/:id", Bookmark_Api.Remove'Access);

    Sparrow.Logs.Info ("a token for writes", Sparrow.Logs.Field ("token", Bookmark_Api.Demo_Token ("demo")));
    Sparrow.Open_Telemetry.Start_From_Environment ("bookmarks", Tracing);
    Sparrow.Http.Servers.Run (Sparrow.Http.Servers.From_Environment, Routes, HOOKS, Example_Tls.Security);
    Sparrow.Open_Telemetry.Stop;
  end;
