with Checks;  use Checks;
-- TODO: BUG-14: with the parent explicitly; a project link drops a parent body reached only through a child.
with Sparrow; use Sparrow;
with Sparrow.Tls_Checks;

procedure Tls_Tests is
   begin
      Sparrow.Tls_Checks.Run;
      Finish ("tls");
   end;
