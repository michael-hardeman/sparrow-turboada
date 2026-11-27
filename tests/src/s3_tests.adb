with Sparrow;    use Sparrow;
with Sparrow.Http;
with Ada.Exceptions;
with Ada.Strings.Fixed;
with Text_IO;
with Checks;     use Checks;
-- TODO: BUG-14: with the parent explicitly; a project link drops a parent body reached only through a child.
with Sparrow.S3; use Sparrow.S3;
with Sparrow.S3.Signature_Checks;

-- Signature V4 against AWS's own examples, then against the MinIO that s3_server.sh starts (skipped when
-- nothing listens on localhost:19000).
procedure S3_Tests is

   STORE : constant Bucket :=
      Bucket_At ("http://localhost:19000", "us-east-1", "sparrow", "sparrow-test", "sparrow-test-secret");

   -- Whether Action raises S3_Error with a message starting with Code.
   function Refused (Code : Str; Action : access procedure) return Boolean is
      begin
         Action.all;
         return False;
      exception
         when Problem : S3_Error =>
            declare
               MESSAGE : constant Str := To_Str (Ada.Exceptions.Exception_Message (Problem));
            begin
               if Sparrow.Index (MESSAGE, Code) /= MESSAGE'First then
                  Text_IO.Put_Line (To_String (Str'("   refused for another reason: " & MESSAGE)));
                  return False;
               end if;
               return True;
            end;
      end;

   ODD_KEY : constant Str := Str'("a folder/a file " & U_UMLAUT & "+&=?.txt");
      begin
         Sparrow.S3.Signature_Checks.Run;

         begin
            Put (STORE, "hello.txt", "hello", Media_Type => "text/plain");
         exception
            when Problem : Sparrow.Http.Request_Error =>
               Text_IO.Put_Line (To_String (Str'("s3: skipped, no test server (run tests/s3_server.sh): "
                              & To_Str (Ada.Exceptions.Exception_Message (Problem)))));
               Finish ("s3");
               return;
         end;
         Check (Get (STORE, "hello.txt") = "hello" and then Exists (STORE, "hello.txt"), "put, then get");
         Check (Size (STORE, "hello.txt") = 5 and then Size (STORE, "no-such-object") = -1, "size by HEAD");

         declare
            Large : Str (1..3_000_000);
         begin
            for Index in Large'Range loop
               Large (Index) := Char'Val (Index mod 256);
            end loop;
            Put (STORE, ODD_KEY, Large);
            Check (Get (STORE, ODD_KEY) = Large, "3 MB of every byte, under a key that needs encoding");
            Delete (STORE, ODD_KEY);
            Check (not Exists (STORE, ODD_KEY), "delete");
         end;
         Delete (STORE, "never there");
         Check (True, "deleting what is not there");

         declare
            procedure Missing is
               UNUSED : constant Str := Get (STORE, "never there");
               begin
                  null;
               end;

            procedure Wrong_Secret is
               begin
                  Put (Bucket_At ("http://localhost:19000", "us-east-1", "sparrow", "sparrow-test", "not the secret"),
                     "x", "y");
               end;

            procedure Wrong_Bucket is
               begin
                  Put (Bucket_At ("http://localhost:19000", "us-east-1", "no-such-bucket", "sparrow-test",
                             "sparrow-test-secret"), "x", "y");
               end;
         begin
            Check (Refused ("NoSuchKey", Missing'Access), "a missing object: NoSuchKey");
            Check (Refused ("SignatureDoesNotMatch", Wrong_Secret'Access), "a wrong secret: SignatureDoesNotMatch");
            Check (Refused ("NoSuchBucket", Wrong_Bucket'Access), "a missing bucket: NoSuchBucket");
         end;

         -- Presigned URLs, used without the keys.
         declare
            -- TODO: BUG-26: the client's Get is called unprefixed; Sparrow.Http.Get (...) resolves to the method literal.
            use Sparrow.Http;
            Answer : Sparrow.Http.Client_Response;
            URL    : constant Str := Presigned_Get (STORE, "hello.txt", Lifetime => 60);
            UPLOAD : constant Str := Presigned_Put (STORE, "uploaded.json", Media_Type => "application/json");
         begin
            Get (URL, Answer);
            Check (Sparrow.Http.Status (Answer) = 200 and then Sparrow.Http.Content (Answer) = "hello", "a presigned GET");
            Get (URL (URL'First..URL'Last - 1) & (if URL (URL'Last) = '0' then "1" else "0"), Answer);
            Check (Sparrow.Http.Status (Answer) = 403, "a presigned GET with its signature changed");
            Sparrow.Http.Send ("PUT", UPLOAD, Answer, Content => "{""a"":1}", Media_Type => "application/json");
            Check (Sparrow.Http.Status (Answer) = 200 and then Get (STORE, "uploaded.json") = "{""a"":1}", "a presigned PUT");
            Sparrow.Http.Send ("PUT", UPLOAD, Answer, Content => "<a/>", Media_Type => "text/xml");
            Check (Sparrow.Http.Status (Answer) = 403, "a presigned PUT with another media type");
            Delete (STORE, "uploaded.json");
         end;

         Delete (STORE, "hello.txt");
         Finish ("s3");
      end;
