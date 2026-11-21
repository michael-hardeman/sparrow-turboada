with Hello_Routes;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Health;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Servers;

-----------
-- Hello --
-----------

procedure Hello is
  Routes : Router (Capacity => 8);
  begin
    Sparrow.Http.Health.Add (Routes);
    Add (Routes, Get, "/",             Hello_Routes.Root'Access,  Run => On_Reactor);
    Add (Routes, Get, "/hello/:name",  Hello_Routes.Greet'Access, Run => On_Reactor);
    Add (Routes, Get, "/digest/:name", Hello_Routes.Digest'Access);
    Sparrow.Http.Servers.Run (Sparrow.Http.Servers.From_Environment, Routes);
  end;
