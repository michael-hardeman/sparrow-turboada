with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Multipart_Scanning is

  CRLF      : constant Str  := CR & LF;
  BLANK     : constant Str  := CRLF & CRLF;
  BROKEN    : constant Step := (Kind => Malformed, others => <>);

  function Find (Text, Pattern : Str) return Natural is
    begin
      if Text'Length < Pattern'Length then return 0; end if;
      for Start in Text'First..Text'Last - Pattern'Length + 1 loop
        if Text (Start) = Pattern (Pattern'First) and then Text (Start..Start + Pattern'Length - 1) = Pattern then
          return Start;
        end if;
      end loop;
      return 0;
    end;

  function Skip (Text : Str; From : Positive; Symbols : Str) return Positive is
    Position : Positive := From;
    begin
      while Position <= Text'Last and then Index (Symbols, Text (Position)) /= 0 loop Position := Position + 1; end loop;
      return Position;
    end;

  function Trimmed (Text : Str; First : Positive; Last : Natural) return Span is
    Low  : Positive := First;
    High : Natural  := Last;
    begin
      while Low <= High and then Text (Low) = ' '  loop Low  := Low + 1;  end loop;
      while High >= Low and then Text (High) = ' ' loop High := High - 1; end loop;
      return (First => Low, Last => High);
    end;

  function Same_Folded (Text, Key : Str) return Boolean renames Encoding.Equal_Ignoring_Case;

  ---------------
  -- Parameter --
  ---------------

  function Value_At (Value : Str; Equals : Positive) return Span is
    (if Equals < Value'Last and then Value (Equals + 1) = '"' then
       (declare
          CLOSING : constant Natural := Find (Value (Equals + 2..Value'Last), """");
        begin
          (if CLOSING = 0 then EMPTY else (First => Equals + 2, Last => CLOSING - 1)))
     else
       (declare
          NEXT : constant Natural := Find (Value (Equals + 1..Value'Last), ";");
        begin
          Trimmed (Value, Equals + 1, (if NEXT = 0 then Value'Last else NEXT - 1))));

  function Parameter (Value, Key : Str) return Span is
    Position : Positive := Value'First;
    begin
      while Position <= Value'Last loop
        declare
          SEMICOLON : constant Natural  := Find (Value (Position..Value'Last), ";");
          FIRST     : constant Positive :=
            (if SEMICOLON = 0 then Value'Last + 1 else Skip (Value, SEMICOLON + 1, " "));
          EQUALS    : constant Natural  := (if SEMICOLON = 0 then 0 else Find (Value (FIRST..Value'Last), "="));
        begin
          exit when EQUALS = 0;
          declare
            NAME : constant Span := Trimmed (Value, FIRST, EQUALS - 1);
          begin
            if Same_Folded (Value (NAME.First..NAME.Last), Key) then return Value_At (Value, EQUALS); end if;
          end;
          Position := EQUALS + 1;
        end;
      end loop;
      return EMPTY;
    end;

  ----------
  -- Head --
  ----------

  function Base_Name (Text : Str; Item : Span) return Span is
    begin
      for I in reverse Item.First..Item.Last loop
        if Text (I) in '/' | '\' then return (First => I + 1, Last => Item.Last); end if;
      end loop;
      return Item;
    end;

  function Read_Head (Head : Str) return Part_Head is
    Disposition     : Span    := EMPTY;
    Has_Disposition : Boolean := False;
    Result          : Part_Head;
    Line_Start      : Positive := Head'First;
    begin
      while Line_Start <= Head'Last loop
        declare
          BREAK    : constant Natural  := Find (Head (Line_Start..Head'Last), CRLF);
          LINE_END : constant Positive := (if BREAK = 0 then Head'Last + 1 else BREAK);
          COLON    : constant Natural  := Find (Head (Line_Start..LINE_END - 1), ":");
        begin
          if COLON > 0 then
            if Same_Folded (Head (Line_Start..COLON - 1), "content-disposition") then
              Disposition     := Trimmed (Head, COLON + 1, LINE_END - 1);
              Has_Disposition := True;
            elsif Same_Folded (Head (Line_Start..COLON - 1), "content-type") then
              Result.Kind := Trimmed (Head, COLON + 1, LINE_END - 1);
            end if;
          end if;
          Line_Start := LINE_END + 2;
        end;
      end loop;
      if Has_Disposition and then Disposition.First <= Disposition.Last then
        declare
          VALUE : Str renames Head (Disposition.First..Disposition.Last);
        begin
          Result.Name      := Parameter (VALUE, "name");
          Result.File_Name := Base_Name (Head, Parameter (VALUE, "filename"));
        end;
      end if;
      return Result;
    end;

  ---------------
  -- Next_Part --
  ---------------

  function Next_Part (Data, Marker : Str; Position : Positive) return Step is
    (declare
       AFTER : constant Positive := Position + Marker'Length;
       PLACE : constant Positive := Skip (Data, AFTER, Str'(' ', HT));
     begin
       (if AFTER < Data'Last and then Data (AFTER..AFTER + 1) = "--" then (Kind => Closed, others => <>)
        elsif PLACE >= Data'Last or else Data (PLACE..PLACE + 1) /= CRLF then BROKEN
        else (declare
                START    : constant Positive := PLACE + 2;
                BARE     : constant Boolean  := START < Data'Last and then Data (START..START + 1) = CRLF;
                HEAD_END : constant Natural  := (if BARE then START else Find (Data (START..Data'Last), BLANK));
              begin
                (if HEAD_END = 0 then BROKEN
                 else (declare
                         CONTENT_FROM : constant Positive := (if BARE then START + 2 else HEAD_END + 4);
                         CONTENT_END  : constant Natural  := Find (Data (CONTENT_FROM..Data'Last), CRLF & Marker);
                       begin
                         (if CONTENT_END = 0 then BROKEN
                          else (Kind    => Part_Found,
                                Head    => (First => START, Last => HEAD_END - 1),
                                Content => (First => CONTENT_FROM, Last => CONTENT_END - 1),
                                Next    => CONTENT_END + 2)))))));

end;
