with Example_Tls;
with Sparrow;         use Sparrow;
with Sparrow.Http;    use Sparrow.Http;

-----------------
-- Static_Site --
-----------------

procedure Static_Site is
   SITE_ROOT : constant Str := Sparrow.Environment ("SITE_ROOT", Default => "static_site/public");
   Routes    : Sparrow.Http.Router (Capacity => 1);
   begin
      Sparrow.Http.Add (Routes, Get, "/*file", Sparrow.Http.Folder (SITE_ROOT, Max_Age => 60));
      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, Security => Example_Tls.Security);
   end;
