with Sparrow;              use Sparrow;
with Hello_Routes;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Health;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Servers;

-- A server of three routes: plain text, a path parameter, and JSON holding a SHA-256 from OpenSSL. PORT and the
-- rest are read as by every Sparrow server.
--
--   bin/hello
--   curl localhost:8080/hello/ada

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
