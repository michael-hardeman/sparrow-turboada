with Text_IO;

package body Checks is

   use Sparrow;

   Passed, Failed : Natural := 0;

   procedure Line (Item : Str) is
      begin
         Text_IO.Put_Line (To_String (Item));
      end;

   procedure Check (Condition : Boolean; Name : Str) is
      begin
         if Condition then
            Passed := Passed + 1;
         else
            Failed := Failed + 1;
            Line ("FAIL: " & Name);
         end if;
      end;

   procedure Equal (Actual, Expected : Str; Name : Str) is
      begin
         if Actual = Expected then
            Passed := Passed + 1;
         else
            Failed := Failed + 1;
            Line ("FAIL: " & Name);
            Line ("   expected: " & Expected);
            Line ("   actual:   " & Actual);
         end if;
      end;

   procedure Finish (Suite : Str) is
      begin
         Line (Suite & ": " & Image (Passed) & " passed, " & Image (Failed) & " failed");
         Text_IO.Flush;
         Sparrow.Quit (if Failed = 0 then 0 else 1);
      end;

end;
