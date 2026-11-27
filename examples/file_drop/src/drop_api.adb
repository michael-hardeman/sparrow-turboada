with Sparrow.Http; use Sparrow.Http;
with Ada.Containers.Indefinite_Ordered_Maps;
with Sparrow;               use Sparrow;
with Sparrow.Json;          use Sparrow.Json;
with Sparrow.Telemetry;
with Sparrow.S3;

package body Drop_Api is


   Folder_Path : Str_Unbound;
   Store       : Sparrow.S3.Bucket;
   In_Bucket   : Boolean := False;

   function Key_Of (Name : Str) return Str is ("drop/" & Name);

   ---------------
   -- File List --
   ---------------

   package Size_Maps is new Ada.Containers.Indefinite_Ordered_Maps (Str, Long);

   protected Catalog is
      procedure Add    (Name : Str; Size : Long);
      procedure Remove (Name : Str);
      function  Has    (Name : Str) return Boolean;
      function  Files  return Size_Maps.Map;
   private
      Sizes : Size_Maps.Map;
   end;

   protected body Catalog is

      procedure Add (Name : Str; Size : Long) is
         begin
            Sizes.Include (Name, Size);
         end;

      procedure Remove (Name : Str) is
         begin
            Sizes.Exclude (Name);
         end;

      function Has   (Name : Str) return Boolean is (Sizes.Contains (Name));
      function Files return Size_Maps.Map      is (Sizes);

   end;

   Watchers : Sparrow.Http.Group (Capacity => 256);

   procedure Changed is
      begin
         Sparrow.Http.Send_Event (Watchers, "", Name => "changed");
      end;

   -----------
   -- Names --
   -----------

   function Safe_Name (Given : Str) return Str is
      Result : Str (1..Natural'Min (Given'Length, 100));
      begin
         for Index in Result'Range loop
            declare
               ITEM : constant Char := Given (Given'First + Index - 1);
            begin
               Result (Index) := (if ITEM in 'a'..'z' | 'A'..'Z' | '0'..'9' | '.' | '-' | '_' then ITEM else '_');
            end;
         end loop;
         if Result'Length = 0 then
            return "file";
         elsif Result (1) = '.' then
            Result (1) := '_';
         end if;
         return Result;
      end;

   function Free_Name (Name : Str) return Str is
      begin
         if not Catalog.Has (Name) then
            return Name;
         end if;
         for Count in 2..10_000 loop
            declare
               CANDIDATE : constant Str := Image (Count) & "-" & Name;
            begin
               if not Catalog.Has (CANDIDATE) then
                  return CANDIDATE;
               end if;
            end;
         end loop;
         raise Constraint_Error with To_String ("too many files named " & Name);
      end;

   -----------
   -- Setup --
   -----------

   procedure Use_Folder (Folder : Str) is
      Names : Str_Unbound;
      First : Positive := 1;
      begin
         Folder_Path := To_Str_Unbound (Folder);
         Sparrow.Create_Path (Sparrow.Compose (Folder, ".incoming"));
         Names := To_Str_Unbound (Sparrow.File_Names (Folder));
         for Last in 1..Length (Names) loop
            if Element (Names, Last) = NUL then
               declare
                  NAME : constant Str := Slice (Names, First, Last - 1);
               begin
                  First := Last + 1;
                  if NAME = Safe_Name (NAME) then
                     Catalog.Add (NAME, Sparrow.Size (Sparrow.Compose (Folder, NAME)));
                  end if;
               end;
            end if;
         end loop;
      end;

   procedure Use_Bucket (Bucket : Str) is
      begin
         Store     := Sparrow.S3.Bucket_From_Environment (Bucket);
         In_Bucket := True;
      end;

   function Uses_Bucket return Boolean is (In_Bucket);

   -------------
   -- Answers --
   -------------

   procedure Send_Error (Response : in out Http_Response; Status : Status_Code; Message : Str_UTF8) is
      Json : Builder (Response.Content'Access);
      begin
         Begin_Content (Response, Status, APPLICATION_JSON);
         Begin_Object (Json);
         Member (Json, "error", Message);
         End_Object (Json);
      end;

   procedure Send_List (Response : in out Http_Response; Status : Status_Code := OK) is
      Json : Builder (Response.Content'Access);
      begin
         Begin_Content (Response, Status, APPLICATION_JSON);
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
      end;

   function Allowed (Request : Http_Request; Response : in out Http_Response; Bucket : Boolean) return Boolean is
      begin
         if Header (Request, "X-Requested-With") = "" then
            Send_Error (Response, FORBIDDEN, "send X-Requested-With");
            return False;
         elsif Bucket /= In_Bucket then
            Send_Error (Response, CONFLICT, (if In_Bucket then "uploads go to the bucket: POST /api/uploads"
                                             else "uploads go to the server: POST /api/files"));
            return False;
         end if;
         return True;
      end;

   ------------
   -- Routes --
   ------------

   procedure List (Request : Http_Request; Response : in out Http_Response) is
      begin
         Send_List (Response);
      end;

   procedure Upload (Request : Http_Request; Response : in out Http_Response) is
      FOLDER : constant Str := To_Str (Folder_Path);
      Parts  : Form;
      Valid  : Boolean;
      begin
         if not Allowed (Request, Response, Bucket => False) then
            return;
         end if;
         Save_Stream (Request, Sparrow.Compose (FOLDER, ".incoming"), Parts, Valid, Max_Parts => 50);
         if not Valid then
            Send_Error (Response, BAD_REQUEST, "send multipart/form-data with file parts");
            return;
         end if;
         for Index in 1..Part_Count (Parts) loop
            declare
               SAVED : constant Str  := Saved_Path (Parts, Index);
               SIZE  : constant Long := Saved_Size (Parts, Index);
            begin
               if SAVED /= "" then
                  declare
                     NAME : constant Str := Free_Name (Safe_Name (File_Name (Parts, Index)));
                  begin
                     if not Sparrow.Rename (SAVED, Sparrow.Compose (FOLDER, NAME)) then
                        raise Sparrow.Use_Error;
                     end if;
                     Catalog.Add (NAME, SIZE);
                     Telemetry.Info ("file stored", Telemetry.Field ("name", NAME), Telemetry.Field ("size", SIZE));
                  end;
               end if;
            end;
         end loop;
         Changed;
         Send_List (Response, CREATED);
      end;

   procedure Presign (Request : Http_Request; Response : in out Http_Response) is
      begin
         if not Allowed (Request, Response, Bucket => True) then
            return;
         end if;
         declare
            Fields : Document (Json_Nodes (Request), Json_Text (Request));
         begin
            Parse_Json (Request, Fields);
            declare
               KIND : constant Str := Str (Text (Fields, "type", Default => "application/octet-stream"));
               NAME : constant Str := Free_Name (Safe_Name (Str (Text (Fields, "name", Default => ""))));
               Json : Builder (Response.Content'Access);
            begin
               if not Is_Valid (Fields) or else KIND'Length > 200 then
                  Send_Error (Response, BAD_REQUEST, "send {""name"": ..., ""type"": ...}");
                  return;
               end if;
               Begin_Content (Response, OK, APPLICATION_JSON);
               Begin_Object (Json);
               Member (Json, "name", Str_UTF8 (NAME));
               Member (Json, "url",  Str_UTF8 (Sparrow.S3.Presigned_Put (Store, Key_Of (NAME), Media_Type => KIND)));
               End_Object (Json);
            end;
         end;
      end;

   procedure Uploaded (Request : Http_Request; Response : in out Http_Response) is
      NAME : constant Str := Parameter (Request, "name");
      Size : Long;
      begin
         if not Allowed (Request, Response, Bucket => True) then
            return;
         elsif NAME'Length = 0 or else NAME /= Safe_Name (NAME) then
            Send_Error (Response, NOT_FOUND, "no such file");
            return;
         end if;
         Size := Sparrow.S3.Size (Store, Key_Of (NAME));
         if Size < 0 then
            Send_Error (Response, NOT_FOUND, "the bucket has no such file");
            return;
         end if;
         Catalog.Add (NAME, Size);
         Telemetry.Info ("file stored in the bucket", Telemetry.Field ("name", NAME));
         Changed;
         Send_List (Response, CREATED);
      end;

   procedure Remove (Request : Http_Request; Response : in out Http_Response) is
      NAME : constant Str := Parameter (Request, "name");
      begin
         if not Allowed (Request, Response, Bucket => In_Bucket) then
            return;
         elsif not Catalog.Has (NAME) then
            Send_Error (Response, NOT_FOUND, "no such file");
            return;
         end if;
         if In_Bucket then
            Sparrow.S3.Delete (Store, Key_Of (NAME));
         else
            Sparrow.Delete_File (Sparrow.Compose (To_Str (Folder_Path), NAME));
         end if;
         Catalog.Remove (NAME);
         Changed;
         Fail (Response, NO_CONTENT);
      end;

   procedure Events (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Begin_Events (Response, Retry => 3_000);
         Sparrow.Http.Add (Watchers, Connection_Of (Request));
      end;

   procedure Download (Request : Http_Request; Response : in out Http_Response) is
      NAME : constant Str := Parameter (Request, "file");
      begin
         if not Catalog.Has (NAME) then
            Fail (Response, NOT_FOUND);
         else
            Redirect (Response, Sparrow.S3.Presigned_Get (Store, Key_Of (NAME), Lifetime => 300));
         end if;
      end;

end;
