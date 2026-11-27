with Checks;  use Checks;
-- TODO: BUG-14: with the parent explicitly; a project link drops a parent body reached only through a child.
with Sparrow; use Sparrow;
with Sparrow.Http;
with Sparrow.Http.Http_2_Checks;

procedure Http_2_Tests is
   begin
      Sparrow.Http.Http_2_Checks.Run;
      Finish ("http_2");
   end;
