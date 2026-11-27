with Example_Tls;
with Note_Routes;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;

---------------
-- Notes_Api --
---------------

procedure Notes_Api is
   HOOKS  : constant Sparrow.Http.Worker_Hooks :=
      (On_Start => Note_Routes.Open_Connection'Access, On_Stop => Note_Routes.Close_Connection'Access);
   Routes : Router (Capacity => 8);
   begin
      Note_Routes.Start (Issuer   => Sparrow.Environment ("ISSUER_URL", Default => "http://localhost:8081"),
                         Database => Sparrow.Environment ("DATABASE_URL",
                                                                     Default => "postgres://postgres@localhost:5432/notes"));

      Sparrow.Http.Add_Health_Routes (Routes, Check => Note_Routes.Database_Ready'Access);
      Add (Routes, Get,    "/api/notes",     Note_Routes.List'Access);
      Add (Routes, Post,   "/api/notes",     Note_Routes.Create'Access);
      Add (Routes, Get,    "/api/notes/:id", Note_Routes.Show'Access);
      Add (Routes, Delete, "/api/notes/:id", Note_Routes.Remove'Access);

      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, HOOKS, Example_Tls.Security);
   end;
