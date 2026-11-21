with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Times is

  subtype Wide is Long;

  LIMIT        : constant := 10 ** 17;
  DAY_LIMIT    : constant := 10 ** 14;
  DAY_NAMES    : constant Str := "ThuFriSatSunMonTueWed";
  MONTH_NAMES  : constant Str := "JanFebMarAprMayJunJulAugSepOctNovDec";

  function Floor_Divide (Left, Right : Wide) return Wide is (if Left >= 0 then Left / Right else -((-(Left + 1)) / Right) - 1);
  function Clamp        (Item, Bound : Wide) return Wide is (Wide'Max (-Bound, Wide'Min (Bound, Item)));

  ----------------
  -- Civil_Date --
  ----------------

  type Civil_Date is record
      Year  : Wide;
      Month : Wide range 1..12;
      Day   : Wide range 1..31;
    end record;

  function To_Civil (Day : Wide) return Civil_Date is
    (declare
       SHIFTED      : constant Wide := Day + 719_468;
       ERA          : constant Wide := Floor_Divide (SHIFTED, 146_097);
       DAY_OF_ERA   : constant Wide := SHIFTED - ERA * 146_097;
       YEAR_OF_ERA  : constant Wide := (DAY_OF_ERA - DAY_OF_ERA / 1460 + DAY_OF_ERA / 36_524 - DAY_OF_ERA / 146_096) / 365;
       DAY_OF_YEAR  : constant Wide := DAY_OF_ERA - (365 * YEAR_OF_ERA + YEAR_OF_ERA / 4 - YEAR_OF_ERA / 100);
       MARCH_MONTH  : constant Wide := (5 * DAY_OF_YEAR + 2) / 153;
       DAY_OF_MONTH : constant Wide := DAY_OF_YEAR - (153 * MARCH_MONTH + 2) / 5 + 1;
       MONTH        : constant Wide := (if MARCH_MONTH < 10 then MARCH_MONTH + 3 else MARCH_MONTH - 9);
     begin
       (Year  => YEAR_OF_ERA + ERA * 400 + (if MONTH <= 2 then 1 else 0),
        Month => Wide'Max (1, Wide'Min (12, MONTH)),
        Day   => Wide'Max (1, Wide'Min (31, DAY_OF_MONTH))));

  function From_Civil (Year, Month, Day : Wide) return Wide is
    (declare
       SHIFTED_YEAR : constant Wide := (if Month <= 2 then Year - 1 else Year);
       ERA          : constant Wide := Floor_Divide (SHIFTED_YEAR, 400);
       YEAR_OF_ERA  : constant Wide := SHIFTED_YEAR - ERA * 400;
       DAY_OF_YEAR  : constant Wide := (153 * (if Month > 2 then Month - 3 else Month + 9) + 2) / 5 + Day - 1;
       DAY_OF_ERA   : constant Wide := YEAR_OF_ERA * 365 + YEAR_OF_ERA / 4 - YEAR_OF_ERA / 100 + DAY_OF_YEAR;
     begin
       ERA * 146_097 + DAY_OF_ERA - 719_468);

  function Days_In (Year, Month : Wide) return Wide is
    (case Month is
       when 4 | 6 | 9 | 11 => 30,
       when 2              => (if Year mod 4 = 0 and then (Year mod 100 /= 0 or else Year mod 400 = 0) then 29 else 28),
       when others         => 31);

  ------------
  -- Format --
  ------------

  function To_Seconds      (Time : Unix_Microseconds) return Unix_Seconds      is
    (Unix_Seconds (Floor_Divide (Wide (Time), 1_000_000)));
  function To_Microseconds (Time : Unix_Seconds)      return Unix_Microseconds is (Unix_Microseconds (Wide (Time) * 1_000_000));

  function Digits_Of (Value : Wide; Width : Positive) return Str is
    (Str'(for Place in 1..Width => Char'Val (Char'Pos ('0') + Natural (abs (Value / 10 ** (Width - Place) rem 10)))));

  function Clock_Of (Hour, Minute, Second : Wide) return Str is
    (Digits_Of (Hour, 2) & ':' & Digits_Of (Minute, 2) & ':' & Digits_Of (Second, 2));

  function Rfc3339 (Time : Unix_Microseconds) return Rfc3339_Text is
    (declare
       TOTAL_MS : constant Wide       := Floor_Divide (Wide (Time), 1000);
       DAY      : constant Wide       := Floor_Divide (TOTAL_MS, 86_400_000);
       OF_DAY   : constant Wide       := TOTAL_MS - DAY * 86_400_000;
       DATE     : constant Civil_Date := To_Civil (Clamp (DAY, DAY_LIMIT));
     begin
       Digits_Of (DATE.Year, 4) & '-' & Digits_Of (DATE.Month, 2) & '-' & Digits_Of (DATE.Day, 2) & 'T'
       & Clock_Of (OF_DAY / 3_600_000, OF_DAY / 60_000 mod 60, OF_DAY / 1000 mod 60) & '.' & Digits_Of (OF_DAY mod 1000, 3) & 'Z');

  function Http_Date (Time : Unix_Seconds) return Http_Date_Text is
    (declare
       CLAMPED : constant Wide       := Clamp (Wide (Time), LIMIT);
       DAY     : constant Wide       := Floor_Divide (CLAMPED, 86_400);
       OF_DAY  : constant Wide       := CLAMPED - DAY * 86_400;
       DATE    : constant Civil_Date := To_Civil (DAY);
       WEEKDAY : constant Natural    := Natural (DAY - Floor_Divide (DAY, 7) * 7);
       MONTH   : constant Natural    := Natural (DATE.Month);
     begin
       Slid (DAY_NAMES (WEEKDAY * 3 + 1..WEEKDAY * 3 + 3)) & ", " & Digits_Of (DATE.Day, 2) & ' '
       & MONTH_NAMES (MONTH * 3 - 2..MONTH * 3) & ' ' & Digits_Of (DATE.Year, 4) & ' '
       & Clock_Of (OF_DAY / 3600, OF_DAY / 60 mod 60, OF_DAY mod 60) & " GMT");

  -----------
  -- Parse --
  -----------

  function Digit_Run (Source : Str; From : Natural) return Natural is
    (if From < Source'Length and then Source (Source'First + From) in '0'..'9' then Digit_Run (Source, From + 1) else From);

  function Number_At (Source : Str; From, Width : Natural) return Wide is
    (if Digit_Run (Source, From) < From + Width then -1
     else Wide (Value (Str'(Source (Source'First + From..Source'First + From + Width - 1)))));

  procedure Parse_Rfc3339 (Source : Str; Time : in out Unix_Microseconds; Valid : in out Boolean) is
    function Symbol (Offset : Natural)        return Char is
      (if Offset < Source'Length then Source (Source'First + Offset) else NUL);
    function Number (Offset, Width : Natural) return Wide is (Number_At (Source, Offset, Width));

    FITS          : constant Boolean := Source'Length in 20..40 and then Source'Last < Integer'Last;
    YEAR          : constant Wide    := (if FITS then Number (0, 4)  else -1);
    MONTH         : constant Wide    := (if FITS then Number (5, 2)  else -1);
    DAY           : constant Wide    := (if FITS then Number (8, 2)  else -1);
    HOUR          : constant Wide    := (if FITS then Number (11, 2) else -1);
    MINUTE        : constant Wide    := (if FITS then Number (14, 2) else -1);
    SECOND        : constant Wide    := (if FITS then Number (17, 2) else -1);
    HAS_FRACTION  : constant Boolean := FITS and then Symbol (19) = '.';
    ZONE_AT       : constant Natural := (if HAS_FRACTION then Digit_Run (Source, 20) else 19);
    PLACES        : constant Natural := (if HAS_FRACTION then Natural'Min (6, ZONE_AT - 20) else 0);
    MICROS        : constant Wide    := (if PLACES = 0 then 0 else Number (20, PLACES) * 10 ** (6 - PLACES));
    ZONE          : constant Char    := Symbol (ZONE_AT);
    IS_UTC        : constant Boolean := ZONE in 'Z' | 'z';
    OFFSET_HOUR   : constant Wide    := (if IS_UTC then 0 else Number (ZONE_AT + 1, 2));
    OFFSET_MINUTE : constant Wide    := (if IS_UTC then 0 else Number (ZONE_AT + 4, 2));
    OFFSET        : constant Wide    := (if ZONE = '-' then -1 else 1) * (OFFSET_HOUR * 60 + OFFSET_MINUTE);
    STOP          : constant Natural := (if IS_UTC then ZONE_AT + 1 else ZONE_AT + 6);

    WELL_FORMED : constant Boolean :=
      FITS
        and then Symbol (4) = '-' and then Symbol (7) = '-' and then Symbol (10) in 'T' | 't' | ' '
        and then Symbol (13) = ':' and then Symbol (16) = ':'
        and then YEAR >= 0 and then HOUR in 0..23 and then MINUTE in 0..59 and then SECOND in 0..60
        and then MONTH in 1..12 and then DAY in 1..31 and then DAY <= Days_In (YEAR, MONTH)
        and then (not HAS_FRACTION or else PLACES > 0)
        and then (IS_UTC or else (ZONE in '+' | '-' and then Symbol (ZONE_AT + 3) = ':'
                                  and then OFFSET_HOUR in 0..23 and then OFFSET_MINUTE in 0..59))
        and then STOP = Source'Length;
    begin
      Valid := WELL_FORMED;
      Time  := (if not WELL_FORMED then 0
                else Unix_Microseconds ((From_Civil (YEAR, MONTH, DAY) * 86_400 + HOUR * 3600 + MINUTE * 60 + SECOND - OFFSET * 60)
                                        * 1_000_000 + MICROS));
    end;

end;
