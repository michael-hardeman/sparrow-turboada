with Checks;  use Checks;
-- TODO: BUG-14: with the parent explicitly; a project link drops a parent body reached only through a child.
with Sparrow; use Sparrow;
with Sparrow.Http;
with Sparrow.Http.Client_Checks;

procedure Client_Tests is
   begin
      Sparrow.Http.Client_Checks.Run;
      Finish ("client");
   end;
