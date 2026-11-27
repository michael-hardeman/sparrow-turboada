with Sparrow;

-- The smallest test harness: count what holds and what does not, and exit accordingly.
package Checks is

   procedure Check (Condition : Boolean; Name : Sparrow.Str);
   procedure Equal (Actual, Expected : Sparrow.Str; Name : Sparrow.Str);

   -- Print the totals and set the exit status.
   procedure Finish (Suite : Sparrow.Str);

   -- UTF-8 encodings, for the tests' text beyond ASCII.
   A_UMLAUT      : constant Sparrow.Str := (Sparrow.Char'Val (16#C3#), Sparrow.Char'Val (16#A4#));
   E_ACUTE       : constant Sparrow.Str := (Sparrow.Char'Val (16#C3#), Sparrow.Char'Val (16#A9#));
   E_UMLAUT      : constant Sparrow.Str := (Sparrow.Char'Val (16#C3#), Sparrow.Char'Val (16#AB#));
   U_UMLAUT      : constant Sparrow.Str := (Sparrow.Char'Val (16#C3#), Sparrow.Char'Val (16#BC#));
   SHARP_S       : constant Sparrow.Str := (Sparrow.Char'Val (16#C3#), Sparrow.Char'Val (16#9F#));
   EURO          : constant Sparrow.Str := (Sparrow.Char'Val (16#E2#), Sparrow.Char'Val (16#82#), Sparrow.Char'Val (16#AC#));
   G_CLEF        : constant Sparrow.Str :=
      (Sparrow.Char'Val (16#F0#), Sparrow.Char'Val (16#9D#), Sparrow.Char'Val (16#84#), Sparrow.Char'Val (16#9E#));
   CHINESE_WORLD : constant Sparrow.Str :=   -- "world"
      (Sparrow.Char'Val (16#E4#), Sparrow.Char'Val (16#B8#), Sparrow.Char'Val (16#96#),
       Sparrow.Char'Val (16#E7#), Sparrow.Char'Val (16#95#), Sparrow.Char'Val (16#8C#));

end;
