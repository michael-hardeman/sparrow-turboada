with Example_Tls;
with Sparrow;         use Sparrow;
with Sparrow.Http;    use Sparrow.Http;
with Sparrow.Http.Routers;
with Sparrow.Http.Servers;
with Sparrow.Http.Static;
with Sparrow.IO.Process;
with Sparrow.Strings; use Sparrow.Strings;

-----------------
-- Static_Site --
-----------------

procedure Static_Site is
  SITE_ROOT : constant Str := Sparrow.IO.Process.Environment ("SITE_ROOT", Default => "static_site/public");
  Routes    : Sparrow.Http.Routers.Router (Capacity => 1);
  begin
    Sparrow.Http.Routers.Add (Routes, Get, "/*file", Sparrow.Http.Static.Folder (SITE_ROOT, Max_Age => 60));
    Sparrow.Http.Servers.Run (Sparrow.Http.Servers.From_Environment, Routes, Security => Example_Tls.Security);
  end;
