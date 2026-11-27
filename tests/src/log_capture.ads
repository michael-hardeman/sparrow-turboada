with Sparrow; use Sparrow;
-- A Sparrow.Logs sink that keeps the lines, for tests.
package Log_Capture is

   procedure Keep (Line : Str);

   -- The kept lines containing every one of the parts ("" when none does); the latest first.
   function Find (First_Part : Str; Second_Part : Str := ""; Third_Part : Str := "") return Str;

   procedure Clear;

end;
