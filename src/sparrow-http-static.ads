with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Http.Routers;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Http.Static is

  -------------------
  -- Media_Type_Of --
  -------------------

  function Media_Type_Of (File_Name : Str) return Str;

  ------------------
  -- Is_Safe_Path --
  ------------------

  function Is_Safe_Path (Relative : Str) return Boolean;

  ----------------
  -- Serve_File --
  ----------------

  MAX_FILE_SIZE : constant := 64 * 1024 * 1024;

  procedure Serve_File (Request  : Requests.Request;
                        Response : in out Responses.Response;
                        Root     : Str;
                        Relative : Str;
                        Max_Age  : Natural := 0);

  ------------
  -- Folder --
  ------------

  function Folder (Root : Str; Capture : Str := "file"; Max_Age : Natural := 0) return Routers.Route_Handler;

end Sparrow.Http.Static;
