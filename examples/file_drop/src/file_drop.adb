with Drop_Api;
with Example_Tls;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;

---------------
-- File_Drop --
---------------

procedure File_Drop is
   SITE_ROOT : constant Str := Sparrow.Environment ("SITE_ROOT", Default => "file_drop/public");
   BUCKET    : constant Str := Sparrow.Environment ("S3_BUCKET");
   FOLDER    : constant Str := Sparrow.Environment ("UPLOADS", Default => "file_drop/uploads");
   Routes    : Router (Capacity => 12);
   begin
      if BUCKET /= "" then
         Drop_Api.Use_Bucket (BUCKET);
      else
         Drop_Api.Use_Folder (FOLDER);
      end if;

      Add (Routes, Get,    "/api/files",              Drop_Api.List'Access,   On_Reactor);
      Add (Routes, Post,   "/api/files",              Drop_Api.Upload'Access, Body_Mode => Streamed);
      Add (Routes, Post,   "/api/uploads",            Drop_Api.Presign'Access);
      Add (Routes, Post,   "/api/uploads/:name/done", Drop_Api.Uploaded'Access);
      Add (Routes, Delete, "/api/files/:name",        Drop_Api.Remove'Access);
      Add (Routes, Get,    "/api/events",             Drop_Api.Events'Access, On_Reactor);
      if Drop_Api.Uses_Bucket then
         Add (Routes, Get, "/files/*file", Drop_Api.Download'Access, On_Reactor);
      else
         Add (Routes, Get, "/files/*file", Sparrow.Http.Folder (FOLDER));
      end if;
      Add (Routes, Get, "/*file", Sparrow.Http.Folder (SITE_ROOT, Max_Age => 60));

      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, Security => Example_Tls.Security);
   end;
