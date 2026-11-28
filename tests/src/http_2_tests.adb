with Checks;  use Checks;
with Sparrow; use Sparrow;
with Sparrow.Http.Http_2_Checks;

procedure Http_2_Tests is
   begin
      Sparrow.Http.Http_2_Checks.Run;
      Finish ("http_2");
   end;
