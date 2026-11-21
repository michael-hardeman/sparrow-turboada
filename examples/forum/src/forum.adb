with Example_Tls;
with Forum_Pages;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Limits;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Servers;
with Sparrow.Http.Static;
with Sparrow.IO.Process;
with Sparrow.Strings;      use Sparrow.Strings;
with Sparrow.Valkey.Limits;

-----------
-- Forum --
-----------

procedure Forum is
  HOOKS    : constant Sparrow.Http.Servers.Worker_Hooks :=
    (On_Start => Forum_Pages.Open_Connection'Access, On_Stop => Forum_Pages.Close_Connection'Access);
  SHARED   : constant Str := Sparrow.IO.Process.Environment ("VALKEY_URL", Default => "");
  STORE    : constant Sparrow.Http.Limits.Bucket_Store_Access :=
    (if SHARED = "" then null else Sparrow.Valkey.Limits.Buckets (SHARED, Name => "attempts"));
  ATTEMPTS : constant Sparrow.Http.Limits.Limit := Sparrow.Http.Limits.Per_Client (Rate => 0.1, Burst => 5, Store => STORE);
  Routes   : Router (Capacity => 16);
  begin
    Forum_Pages.Load_Views ("forum/templates");

    Add (Routes, Get,  "/",                    Forum_Pages.Home'Access);
    Add (Routes, Get,  "/boards/:id",          Forum_Pages.Show_Board'Access);
    Add (Routes, Post, "/boards/:id/threads",  Forum_Pages.New_Thread'Access);
    Add (Routes, Get,  "/threads/:id",         Forum_Pages.Show_Thread'Access);
    Add (Routes, Get,  "/members",             Forum_Pages.Members'Access);
    Add (Routes, Post, "/threads/:id/replies", Forum_Pages.Reply'Access);
    Add (Routes, Get,  "/register",            Forum_Pages.Register_Form'Access);
    Add (Routes, Post, "/register",            Sparrow.Http.Limits.Wrap (ATTEMPTS, Forum_Pages.Register'Access));
    Add (Routes, Get,  "/login",               Forum_Pages.Login_Form'Access);
    Add (Routes, Post, "/login",               Sparrow.Http.Limits.Wrap (ATTEMPTS, Forum_Pages.Login'Access));
    Add (Routes, Post, "/logout",              Forum_Pages.Logout'Access);
    Add (Routes, Get,  "/events",              Forum_Pages.Events'Access, On_Reactor);
    Add (Routes, Get,  "/static/*file",        Sparrow.Http.Static.Folder ("forum/public", Max_Age => 3600));
    Add (Routes, Get,  "/style/*file",         Sparrow.Http.Static.Folder (Forum_Pages.Style_Folder, Max_Age => 3600));

    Sparrow.Http.Servers.Run (Sparrow.Http.Servers.From_Environment, Routes, HOOKS, Example_Tls.Security);
  end;
