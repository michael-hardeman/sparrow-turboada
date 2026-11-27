with Checks;  use Checks;
-- TODO: BUG-14: with the parent explicitly; a project link drops a parent body reached only through a child.
with Sparrow; use Sparrow;
with Sparrow.Http;
with Sparrow.Http.Server_Checks;

procedure Http_Tests is
   begin
      Sparrow.Http.Server_Checks.Run;
      Finish ("http");
   end;
