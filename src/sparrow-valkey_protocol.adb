with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Valkey_Protocol is

  CRLF            : constant Str         := (CR, LF);
  MAX_DIGITS      : constant             := 18;
  NO_NUMBER       : constant Long        := Long'First;
  BAD_ELEMENT     : constant Element     := (Kind => Malformed,  others => <>);
  PARTIAL_ELEMENT : constant Element     := (Kind => Incomplete, others => <>);
  WAIT_MORE       : constant Scan_Result := (Outcome => Waiting);
  REFUSE          : constant Scan_Result := (Outcome => Refused);

  function Line_End (Data : Str; From : Positive) return Natural is
    begin
      for I in From..Data'Last - 1 loop
        if Data (I) = CR and then Data (I + 1) = LF then return I; end if;
      end loop;
      return 0;
    end;

  function Number_Of (Text : Str) return Long is
    (declare
       NEGATIVE : constant Boolean := Text'Length > 0 and then Text (Text'First) = '-';
       NUMERALS : Str renames Text ((if NEGATIVE then Text'First + 1 else Text'First)..Text'Last);
     begin
       (if NUMERALS'Length not in 1..MAX_DIGITS or else (for some Symbol of NUMERALS => Symbol not in '0'..'9')
        then NO_NUMBER
        elsif NEGATIVE then -Value (NUMERALS)
        else Value (NUMERALS)));

  function Element_At (Data : Str; Position : Positive) return Element is
    (declare
       MARK      : constant Char    := Data (Position);
       LAST_LINE : constant Natural := (if Position < Data'Last then Line_End (Data, Position + 1) else 0);
     begin
       (if MARK not in '+' | '-' | ':' | '$' | '*' then BAD_ELEMENT
        elsif LAST_LINE = 0 then PARTIAL_ELEMENT
        else (declare
                LINE   : constant Span     := (First => Position + 1, Last => LAST_LINE - 1);
                NEXT   : constant Positive := LAST_LINE + 2;
                NUMBER : constant Long     :=
                  (if MARK in ':' | '$' | '*' then Number_Of (Data (Position + 1..LAST_LINE - 1)) else 0);
              begin
                (case MARK is
                   when '+' => (Kind => Simple_Text, Text => LINE, Number => 0, Next => NEXT),
                   when '-' => (Kind => Error_Text,  Text => LINE, Number => 0, Next => NEXT),
                   when ':' => (if NUMBER = NO_NUMBER then BAD_ELEMENT
                                else (Kind => Whole_Number, Text => EMPTY, Number => NUMBER, Next => NEXT)),
                   when '*' => (if NUMBER < -1 or else NUMBER > MAX_ELEMENTS then BAD_ELEMENT
                                elsif NUMBER = -1 then (Kind => Nil,  Text => EMPTY, Number => 0,      Next => NEXT)
                                else                   (Kind => List, Text => EMPTY, Number => NUMBER, Next => NEXT)),
                   when others =>
                     (if NUMBER < -1 or else NUMBER > MAX_BULK_LENGTH then BAD_ELEMENT
                      elsif NUMBER = -1 then (Kind => Nil, Text => EMPTY, Number => 0, Next => NEXT)
                      elsif NEXT > Data'Last or else Long (Data'Last - NEXT) < NUMBER + 1 then PARTIAL_ELEMENT
                      else (declare
                              TEXT_LAST : constant Natural := NEXT + Natural (NUMBER) - 1;
                            begin
                              (if Data (TEXT_LAST + 1..TEXT_LAST + 2) /= CRLF then BAD_ELEMENT
                               else (Kind   => Bulk_Text,
                                     Text   => (First => NEXT, Last => TEXT_LAST),
                                     Number => 0,
                                     Next   => TEXT_LAST + 3))))))));

  function Scan (Data : Str) return Scan_Result is
    Position : Positive := Data'First;
    Pending  : Long     := 1;
    Total    : Long     := 0;
    begin
      if Data'Length = 0 then return WAIT_MORE; end if;
      loop
        declare
          ITEM : constant Element := Element_At (Data, Position);
        begin
          case ITEM.Kind is
            when Incomplete => return WAIT_MORE;
            when Malformed  => return REFUSE;
            when List       =>
              if ITEM.Number > MAX_ELEMENTS - Total then return REFUSE; end if;
              Total   := Total + ITEM.Number;
              Pending := Pending - 1 + ITEM.Number;
            when others     => Pending := Pending - 1;
          end case;
          if Pending = 0                then return (Outcome => Complete, Length => ITEM.Next - Data'First); end if;
          if ITEM.Next > Data'Last      then return WAIT_MORE; end if;
          if Pending > MAX_ELEMENTS + 1 then return REFUSE; end if;
          Position := ITEM.Next;
        end;
      end loop;
    end;

  function Header (Count : Positive) return Str is ("*" & Decimal_Image (Long (Count)) & CRLF);

  procedure Append_Argument (To : in out Buffer; Argument : Str) is
    begin
      Append (To, "$" & Decimal_Image (Long (Argument'Length)) & CRLF);
      Append (To, Argument);
      Append (To, CRLF);
    end;

end;
