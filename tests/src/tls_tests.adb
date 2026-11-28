with Checks;  use Checks;
with Sparrow; use Sparrow;
with Sparrow.Tls_Checks;

procedure Tls_Tests is
   begin
      Sparrow.Tls_Checks.Run;
      Finish ("tls");
   end;
