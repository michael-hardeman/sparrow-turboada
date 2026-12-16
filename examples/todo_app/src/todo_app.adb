with Example_Tls;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Todo_Pages;

--------------
-- Todo_App --
--------------

procedure Todo_App is
   SITE_ROOT : constant Str := Sparrow.Environment ("SITE_ROOT", Default => "todo_app/public");
   HOOKS     : constant Sparrow.Http.Worker_Hooks :=
      (On_Start => Todo_Pages.Open_Connection'Access, On_Stop => Todo_Pages.Close_Connection'Access);
   Routes    : Router (Capacity => 8);
   begin
      Todo_Pages.Load_Views ("todo_app/templates");

      Add (Routes, Get,    "/",                 Todo_Pages.Home'Access);
      Add (Routes, Get,    "/todos",            Todo_Pages.List'Access);
      Add (Routes, Post,   "/todos",            Todo_Pages.Add'Access);
      Add (Routes, Post,   "/todos/clear",      Todo_Pages.Clear_Done'Access);
      Add (Routes, Patch,  "/todos/:id/toggle", Todo_Pages.Toggle'Access);
      Add (Routes, Delete, "/todos/:id",        Todo_Pages.Remove'Access);
      Add (Routes, Get,    "/static/*file",     Sparrow.Http.Folder (SITE_ROOT, Max_Age => 3600));

      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, HOOKS, Example_Tls.Security);
   end;
