with Sparrow; use Sparrow;
with Ada.Containers.Indefinite_Ordered_Maps;
with Sparrow.OS;
with Sparrow.Http.Event_Streams;
with Sparrow.Http.Multipart;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Http.Streams;
with Sparrow.Json; use Sparrow.Json;
with Sparrow.Json.Builders; use Sparrow.Json.Builders;
with Sparrow.Logs;
with Sparrow.S3;

with Sparrow.Strings; use Sparrow.Strings;
package body Drop_Api is

   package Requests renames Sparrow.Http.Requests;
   package Responses renames Sparrow.Http.Responses;

   Folder_Path : Str_Unbound;
   Store       : Sparrow.S3.Bucket;
   In_Bucket   : Boolean := False;

   function Key_Of (Name : Str) return Str is ("drop/" & Name);

   ---------------------------------------------------------------------------------------------------------------
   --  the list of files, shared by every task

   package Size_Maps is new Ada.Containers.Indefinite_Ordered_Maps (Str, Long);

   protected Catalog is
      procedure Add (Name : Str; Size : Long);
      procedure Remove (Name : Str);
      function Has (Name : Str) return Boolean;
      function Files return Size_Maps.Map;
   private
      Sizes : Size_Maps.Map;
   end Catalog;

   protected body Catalog is
      procedure Add (Name : Str; Size : Long) is begin
         Sizes.Include (Name, Size);
      end Add;
      procedure Remove (Name : Str) is begin
         Sizes.Exclude (Name);
      end Remove;
      function Has (Name : Str) return Boolean is (Sizes.Contains (Name));
      function Files return Size_Maps.Map is (Sizes);
   end Catalog;

   --  Pages with an event stream open, told when the list changes.
   Watchers : Sparrow.Http.Streams.Group (Capacity => 256);

   procedure Changed is begin
      Sparrow.Http.Event_Streams.Send (Watchers, "", Name => "changed");
   end Changed;

   ---------------------------------------------------------------------------------------------------------------
   --  names

   --  A name safe in a path, a URL and an S3 key, from what the client called the file: letters, digits, '.',
   --  '-' and '_' kept, anything else '_', no leading '.', at most 100 bytes.
   function Safe_Name (Given : Str) return Str is
      Result : Str (1 .. Natural'Min (Given'Length, 100));
   begin
      for Index in Result'Range loop
         declare
            Item : constant Char := Given (Given'First + Index - 1);
         begin
            Result (Index) := (if Item in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '.' | '-' | '_' then Item else '_');
         end;
      end loop;
      if Result'Length = 0 then
         return "file";
      elsif Result (1) = '.' then
         Result (1) := '_';
      end if;
      return Result;
   end Safe_Name;

   --  Name, or "2-name", "3-name" ... when it is taken.
   function Free_Name (Name : Str) return Str is
   begin
      if not Catalog.Has (Name) then
         return Name;
      end if;
      for Count in 2 .. 10_000 loop
         declare
            Candidate : constant Str := Image (Count) & "-" & Name;
         begin
            if not Catalog.Has (Candidate) then
               return Candidate;
            end if;
         end;
      end loop;
      raise Constraint_Error with To_String ("too many files named " & Name);
   end Free_Name;

   ---------------------------------------------------------------------------------------------------------------
   --  set-up

   procedure Use_Folder (Folder : Str) is
      Names : Str_Unbound;
      First : Positive := 1;
   begin
      Folder_Path := To_Str_Unbound (Folder);
      Sparrow.OS.Create_Path (Sparrow.OS.Compose (Folder, ".incoming"));
      Names := To_Str_Unbound (Sparrow.OS.File_Names (Folder));
      for Last in 1 .. Length (Names) loop
         if Element (Names, Last) = NUL then
            declare
               Name : constant Str := Slice (Names, First, Last - 1);
            begin
               First := Last + 1;
               if Name = Safe_Name (Name) then
                  Catalog.Add (Name, Sparrow.OS.Size (Sparrow.OS.Compose (Folder, Name)));
               end if;
            end;
         end if;
      end loop;
   end Use_Folder;

   procedure Use_Bucket (Bucket : Str) is begin
      Store     := Sparrow.S3.Bucket_From_Environment (Bucket);
      In_Bucket := True;
   end Use_Bucket;

   function Uses_Bucket return Boolean is (In_Bucket);

   ---------------------------------------------------------------------------------------------------------------
   --  answers

   procedure Send_Error (Response : in out Http_Response; Status : Status_Code; Message : Str_UTF8) is
      Json : Builder (Response.Content'Access);
   begin
      Sparrow.Http.Responses.Begin_Content (Response, Status, APPLICATION_JSON);
      Begin_Object (Json);
      Member (Json, "error", Message);
      End_Object (Json);
   end Send_Error;

   procedure Send_List (Response : in out Http_Response; Status : Status_Code := OK) is
      Json : Builder (Response.Content'Access);
   begin
      Sparrow.Http.Responses.Begin_Content (Response, Status, APPLICATION_JSON);
      Begin_Object (Json);
      Member (Json, "mode", (if In_Bucket then "s3" else "local"));
      Key (Json, "files");
      Begin_Array (Json);
      for Position in Catalog.Files.Iterate loop
         Begin_Object (Json);
         Member (Json, "name", Str_UTF8 (Size_Maps.Key (Position)));
         Member (Json, "size", Size_Maps.Element (Position));
         End_Object (Json);
      end loop;
      End_Array (Json);
      End_Object (Json);
   end Send_List;

   --  Whether a write may go ahead: the header a cross-site form cannot send, and the right mode.
   function Allowed (Request : Http_Request; Response : in out Http_Response; Bucket : Boolean) return Boolean is
   begin
      if Sparrow.Http.Requests.Header (Request, "X-Requested-With") = "" then
         Send_Error (Response, FORBIDDEN, "send X-Requested-With");
         return False;
      elsif Bucket /= In_Bucket then
         Send_Error (Response, CONFLICT, (if In_Bucket then "uploads go to the bucket: POST /api/uploads"
                                          else "uploads go to the server: POST /api/files"));
         return False;
      end if;
      return True;
   end Allowed;

   ---------------------------------------------------------------------------------------------------------------
   --  routes

   procedure List (Request : Http_Request; Response : in out Http_Response) is
   begin
      Send_List (Response);
   end List;

   procedure Upload (Request : Http_Request; Response : in out Http_Response) is
      Folder : constant Str := To_Str (Folder_Path);
      Form   : Sparrow.Http.Multipart.Form;
      Valid  : Boolean;
   begin
      if not Allowed (Request, Response, Bucket => False) then
         return;
      end if;
      --  File parts go to .incoming as they arrive, under names Sparrow chooses; then each moves to its own.
      Sparrow.Http.Multipart.Save_Stream
        (Request, Sparrow.OS.Compose (Folder, ".incoming"), Form, Valid, Max_Parts => 50);
      if not Valid then
         Send_Error (Response, BAD_REQUEST, "send multipart/form-data with file parts");
         return;
      end if;
      for Index in 1 .. Sparrow.Http.Multipart.Part_Count (Form) loop
         if Sparrow.Http.Multipart.Saved_Path (Form, Index) /= "" then
            declare
               Name : constant Str := Free_Name (Safe_Name (Sparrow.Http.Multipart.File_Name (Form, Index)));
            begin
               if not Sparrow.OS.Rename (Sparrow.Http.Multipart.Saved_Path (Form, Index), Sparrow.OS.Compose (Folder, Name)) then
                  raise Sparrow.OS.Use_Error;
               end if;
               Catalog.Add (Name, Sparrow.Http.Multipart.Saved_Size (Form, Index));
               Sparrow.Logs.Info ("file stored", Sparrow.Logs.Field ("name", Name),
                                  Sparrow.Logs.Field ("size", Sparrow.Http.Multipart.Saved_Size (Form, Index)));
            end;
         end if;
      end loop;
      Changed;
      Send_List (Response, CREATED);
   end Upload;

   procedure Presign (Request : Http_Request; Response : in out Http_Response) is
   begin
      if not Allowed (Request, Response, Bucket => True) then
         return;
      end if;
      declare
         Fields : Document (Sparrow.Http.Requests.Json_Nodes (Request), Sparrow.Http.Requests.Json_Text (Request));
      begin
         Sparrow.Http.Requests.Parse_Json (Request, Fields);
         declare
            Kind : constant Str := Str (Text (Fields, "type", Default => "application/octet-stream"));
            Name : constant Str := Free_Name (Safe_Name (Str (Text (Fields, "name", Default => ""))));
            Json : Builder (Response.Content'Access);
         begin
            if not Is_Valid (Fields) or else Kind'Length > 200 then
               Send_Error (Response, BAD_REQUEST, "send {""name"": ..., ""type"": ...}");
               return;
            end if;
            Sparrow.Http.Responses.Begin_Content (Response, OK, APPLICATION_JSON);
            Begin_Object (Json);
            Member (Json, "name", Str_UTF8 (Name));
            Member (Json, "url", Str_UTF8 (Sparrow.S3.Presigned_Put (Store, Key_Of (Name), Media_Type => Kind)));
            End_Object (Json);
         end;
      end;
   end Presign;

   procedure Uploaded (Request : Http_Request; Response : in out Http_Response) is
      Name : constant Str := Sparrow.Http.Requests.Parameter (Request, "name");
      Size : Long;
   begin
      if not Allowed (Request, Response, Bucket => True) then
         return;
      elsif Name'Length = 0 or else Name /= Safe_Name (Name) then
         Send_Error (Response, NOT_FOUND, "no such file");
         return;
      end if;
      Size := Sparrow.S3.Size (Store, Key_Of (Name));
      if Size < 0 then
         Send_Error (Response, NOT_FOUND, "the bucket has no such file");
         return;
      end if;
      Catalog.Add (Name, Size);
      Sparrow.Logs.Info ("file stored in the bucket", Sparrow.Logs.Field ("name", Name));
      Changed;
      Send_List (Response, CREATED);
   end Uploaded;

   procedure Remove (Request : Http_Request; Response : in out Http_Response) is
      Name : constant Str := Sparrow.Http.Requests.Parameter (Request, "name");
   begin
      if not Allowed (Request, Response, Bucket => In_Bucket) then
         return;
      elsif not Catalog.Has (Name) then
         Send_Error (Response, NOT_FOUND, "no such file");
         return;
      end if;
      if In_Bucket then
         Sparrow.S3.Delete (Store, Key_Of (Name));
      else
         Sparrow.OS.Delete_File (Sparrow.OS.Compose (To_Str (Folder_Path), Name));
      end if;
      Catalog.Remove (Name);
      Changed;
      Sparrow.Http.Responses.Fail (Response, NO_CONTENT);
   end Remove;

   procedure Events (Request : Http_Request; Response : in out Http_Response) is
   begin
      Sparrow.Http.Event_Streams.Begin_Events (Response, Retry => 3_000);
      Sparrow.Http.Streams.Add (Watchers, Sparrow.Http.Requests.Connection (Request));
   end Events;

   procedure Download (Request : Http_Request; Response : in out Http_Response) is
      Name : constant Str := Sparrow.Http.Requests.Parameter (Request, "file");
   begin
      if not Catalog.Has (Name) then
         Sparrow.Http.Responses.Fail (Response, NOT_FOUND);
      else
         Sparrow.Http.Responses.Redirect (Response, Sparrow.S3.Presigned_Get (Store, Key_Of (Name), Lifetime => 300));
      end if;
   end Download;

end Drop_Api;
