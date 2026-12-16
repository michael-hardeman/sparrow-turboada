with Example_Tls;
with Forum_Pages;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Valkey;

-----------
-- Forum --
-----------

procedure Forum is
   SITE_ROOT : constant Str := Sparrow.Environment ("SITE_ROOT", Default => "forum/public");
   HOOKS     : constant Sparrow.Http.Worker_Hooks :=
      (On_Start => Forum_Pages.Open_Connection'Access, On_Stop => Forum_Pages.Close_Connection'Access);
   SHARED    : constant Str := Sparrow.Environment ("VALKEY_URL", Default => "");
   STORE     : constant Sparrow.Http.Bucket_Store_Access :=
      (if SHARED = "" then null else Sparrow.Valkey.Buckets (SHARED, Name => "attempts"));
   ATTEMPTS  : constant Sparrow.Http.Limit := Sparrow.Http.Per_Client (Rate => 0.1, Burst => 5, Store => STORE);
   Routes    : Router (Capacity => 16);
   begin
      Forum_Pages.Load_Views ("forum/templates");

      Add (Routes, Get,  "/",                    Forum_Pages.Home'Access);
      Add (Routes, Get,  "/boards/:id",          Forum_Pages.Show_Board'Access);
      Add (Routes, Post, "/boards/:id/threads",  Forum_Pages.New_Thread'Access);
      Add (Routes, Get,  "/threads/:id",         Forum_Pages.Show_Thread'Access);
      Add (Routes, Get,  "/members",             Forum_Pages.Members'Access);
      Add (Routes, Post, "/threads/:id/replies", Forum_Pages.Reply'Access);
      Add (Routes, Get,  "/register",            Forum_Pages.Register_Form'Access);
      Add (Routes, Post, "/register",            Sparrow.Http.Wrap (ATTEMPTS, Forum_Pages.Register'Access));
      Add (Routes, Get,  "/login",               Forum_Pages.Login_Form'Access);
      Add (Routes, Post, "/login",               Sparrow.Http.Wrap (ATTEMPTS, Forum_Pages.Login'Access));
      Add (Routes, Post, "/logout",              Forum_Pages.Logout'Access);
      Add (Routes, Get,  "/events",              Forum_Pages.Events'Access, On_Reactor);
      Add (Routes, Get,  "/static/*file",        Sparrow.Http.Folder (SITE_ROOT, Max_Age => 3600));
      Add (Routes, Get,  "/style/*file",         Sparrow.Http.Folder (Forum_Pages.Style_Folder, Max_Age => 3600));

      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, HOOKS, Example_Tls.Security);
   end;
