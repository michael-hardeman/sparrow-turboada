with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Session_Envelope is

  procedure Read_Head (Text : Str; Issued : in out Long; Token : in out Span; Next : in out Positive; Valid : in out Boolean) is
    LINE_END : constant Natural := Index (Text, LF);
    begin
      Issued := 0;
      Token  := EMPTY;
      Next   := Text'First;
      Valid  := False;
      if LINE_END = 0 or else Text'Last - LINE_END < TOKEN_LENGTH then return; end if;
      Parse_Decimal (Text (Text'First..LINE_END - 1), Issued, Valid);
      if not Valid or else Issued < 0 then
        Issued := 0;
        Valid  := False;
        return;
      end if;
      Token := (First => LINE_END + 1, Last => LINE_END + TOKEN_LENGTH);
      Next  := LINE_END + TOKEN_LENGTH + 1;
    end;

  MAX_DIGITS : constant := 18;

  function Digits_End (Text : Str; From : Positive; Left : Natural := MAX_DIGITS + 1) return Positive is
    (if Left > 0 and then From <= Text'Last and then Text (From) in '0'..'9' then Digits_End (Text, From + 1, Left - 1) else From);

  procedure Read_Field (Text : Str; Position : in out Positive; Field : in out Span; Valid : in out Boolean) is
    COLON  : constant Positive := Digits_End (Text, Position);
    LENGTH : constant Long     :=
      (if COLON - Position in 1..MAX_DIGITS then Value (Text (Position..COLON - 1)) else Long'Last);
    begin
      Field := EMPTY;
      Valid := False;
      if COLON = Position or else COLON > Text'Last or else Text (COLON) /= ':' or else LENGTH > Long (Text'Last - COLON)
      then
        return;
      end if;
      Field    := (First => COLON + 1, Last => COLON + Natural (LENGTH));
      Position := COLON + Natural (LENGTH) + 1;
      Valid    := True;
    end;

end;
