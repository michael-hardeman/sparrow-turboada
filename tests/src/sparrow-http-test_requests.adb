package body Sparrow.Http.Test_Requests is

   procedure Load (Request : in out Http_Request; Text : Str) is
      Bytes : Buffer;
      Valid : Boolean := False;
      begin
         Http.Free (Request);
         Append (Bytes, Text);
         Http.Load (Request, Bytes, Valid);
         Sparrow.Free (Bytes);
         if not Valid then
            raise Constraint_Error with "not a whole request";
         end if;
      end;

   procedure Free (Request : in out Http_Request) is
      begin
         Http.Free (Request);
      end;

end;
