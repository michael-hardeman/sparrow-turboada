with Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package body Sparrow.Http.Ranges is

  NO_RANGE    : constant Byte_Range := (Kind => Whole,         others => 0);
  OUT_OF_SIZE : constant Byte_Range := (Kind => Unsatisfiable, others => 0);
  UNIT        : constant Str        := "bytes=";

  ------------
  -- Number --
  ------------

  function Is_Number (Text : Str) return Boolean is (Text'Length > 0 and then (for all Symbol of Text => Symbol in '0'..'9'));

  function Number_Of (Text : Str) return Byte_Count is
    Total : Byte_Count := 0;
    begin
      for Symbol of Text loop
        exit when Symbol not in '0'..'9';
        Total := (if Total > (Byte_Count'Last - 9) / 10 then Byte_Count'Last
                  else Total * 10 + (Char'Pos (Symbol) - Char'Pos ('0')));
      end loop;
      return Total;
    end;

  -------------
  -- Part_Of --
  -------------

  function Suffix_Of (Last_Text : Str; Size : Byte_Count) return Byte_Range is
    (declare
       COUNT : constant Byte_Count := Number_Of (Last_Text);
     begin
       (if not Is_Number (Last_Text)     then NO_RANGE
        elsif COUNT = 0 or else Size = 0 then OUT_OF_SIZE
        else (Kind => Part, First => (if COUNT >= Size then 0 else Size - COUNT), Last => Size - 1)));

  function Span_Of (First_Text, Last_Text : Str; Size : Byte_Count) return Byte_Range is
    (declare
       FIRST    : constant Byte_Count := Number_Of (First_Text);
       LAST     : constant Byte_Count := Number_Of (Last_Text);
       OPEN_END : constant Boolean    := Last_Text'Length = 0;
     begin
       (if not Is_Number (First_Text)
           or else (not OPEN_END and then (not Is_Number (Last_Text) or else LAST < FIRST))
        then NO_RANGE
        elsif FIRST >= Size then OUT_OF_SIZE
        else (Kind => Part, First => FIRST, Last => (if OPEN_END or else LAST >= Size then Size - 1 else LAST))));

  function Part_Of (First_Text, Last_Text : Str; Size : Byte_Count) return Byte_Range is
    (if First_Text'Length = 0 then Suffix_Of (Last_Text, Size) else Span_Of (First_Text, Last_Text, Size));

  -----------
  -- Parse --
  -----------

  function Parse (Header : Str; Size : Byte_Count) return Byte_Range is
    (declare
       TEXT    : constant Str     := Trim (Header, Both);
       IS_UNIT : constant Boolean :=
         TEXT'Length > UNIT'Length
           and then TEXT'Last < Positive'Last
           and then Encoding.Equal_Ignoring_Case (Str'(TEXT (TEXT'First..TEXT'First + UNIT'Length - 1)), UNIT);
       SPEC    : constant Str     := (if IS_UNIT then Str'(TEXT (TEXT'First + UNIT'Length..TEXT'Last)) else "");
       DASH    : constant Natural := Index (SPEC, '-');
     begin
       (if DASH = 0 or else Index (SPEC, ',') > 0 then NO_RANGE
        else Part_Of (Str'(SPEC (SPEC'First..DASH - 1)), Str'(SPEC (DASH + 1..SPEC'Last)), Size)));

end;
