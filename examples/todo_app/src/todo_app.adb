with Example_Tls;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Servers;
with Sparrow.Http.Static;
with Sparrow.Strings;      use Sparrow.Strings;
with Todo_Pages;

--------------
-- Todo_App --
--------------

procedure Todo_App is
  HOOKS  : constant Sparrow.Http.Servers.Worker_Hooks :=
    (On_Start => Todo_Pages.Open_Connection'Access, On_Stop => Todo_Pages.Close_Connection'Access);
  Routes : Router (Capacity => 8);
  begin
    Todo_Pages.Load_Views ("todo_app/templates");

    Add (Routes, Get,    "/",                 Todo_Pages.Home'Access);
    Add (Routes, Get,    "/todos",            Todo_Pages.List'Access);
    Add (Routes, Post,   "/todos",            Todo_Pages.Add'Access);
    Add (Routes, Post,   "/todos/clear",      Todo_Pages.Clear_Done'Access);
    Add (Routes, Patch,  "/todos/:id/toggle", Todo_Pages.Toggle'Access);
    Add (Routes, Delete, "/todos/:id",        Todo_Pages.Remove'Access);
    Add (Routes, Get,    "/static/*file",     Sparrow.Http.Static.Folder ("todo_app/public", Max_Age => 3600));

    Sparrow.Http.Servers.Run (Sparrow.Http.Servers.From_Environment, Routes, HOOKS, Example_Tls.Security);
  end;
