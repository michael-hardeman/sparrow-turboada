with Checks;  use Checks;
with Sparrow; use Sparrow;
with Sparrow.Http.Server_Checks;

procedure Http_Tests is
   begin
      Sparrow.Http.Server_Checks.Run;
      Finish ("http");
   end;
