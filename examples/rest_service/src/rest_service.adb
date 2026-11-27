with Bookmark_Api;
with Example_Tls;
with Sparrow;              use Sparrow;
with Sparrow.Crypto;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Telemetry;

------------------
-- Rest_Service --
------------------

procedure Rest_Service is
   HOOKS   : constant Sparrow.Http.Worker_Hooks :=
      (On_Start => Bookmark_Api.Open_Connection'Access, On_Stop => Bookmark_Api.Close_Connection'Access);
   GIVEN   : constant Str := Sparrow.Environment ("API_SECRET");
   Routes  : Router (Capacity => 8);
   Secret  : Str (1..32);
   Tracing : Boolean;
   begin
      if GIVEN'Length >= 32 then
         Bookmark_Api.Set_Secret (GIVEN);
      else
         Sparrow.Crypto.Fill_Random (Secret);
         Bookmark_Api.Set_Secret (Secret);
      end if;

      Sparrow.Http.Add_Health_Routes (Routes, Check => Bookmark_Api.Database_Ready'Access);
      Add (Routes, Get,    "/api/bookmarks",     Bookmark_Api.List'Access);
      Add (Routes, Post,   "/api/bookmarks",     Bookmark_Api.Create'Access);
      Add (Routes, Get,    "/api/bookmarks/:id", Bookmark_Api.Show'Access);
      Add (Routes, Put,    "/api/bookmarks/:id", Bookmark_Api.Replace'Access);
      Add (Routes, Delete, "/api/bookmarks/:id", Bookmark_Api.Remove'Access);

      Telemetry.Info ("a token for writes", Telemetry.Field ("token", Bookmark_Api.Demo_Token ("demo")));
      Sparrow.Http.Start_Tracing_From_Environment ("bookmarks", Tracing);
      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, HOOKS, Example_Tls.Security);
      Sparrow.Http.Stop_Tracing;
   end;
