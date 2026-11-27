-- Requests made from text, for tests of what reads them (Http's request parser is in its private part).
package Sparrow.Http.Test_Requests is

   -- Frees what Request held, then parses Text into it; raises Constraint_Error when Text is not a whole request.
   procedure Load (Request : in out Http_Request; Text : Str);
   procedure Free (Request : in out Http_Request);

end;
