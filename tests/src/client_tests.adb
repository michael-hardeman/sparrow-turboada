with Checks;  use Checks;
with Sparrow; use Sparrow;
with Sparrow.Http.Client_Checks;

procedure Client_Tests is
   begin
      Sparrow.Http.Client_Checks.Run;
      Finish ("client");
   end;
