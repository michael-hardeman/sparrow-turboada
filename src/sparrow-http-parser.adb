with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Parser is

  NO_SPAN : constant Span := (1, 0);

  type Length_Field (Valid : Boolean := False) is record
      case Valid is
        when True  => Value  : Body_Size;
        when False => Status : Status_Code;
      end case;
    end record;

  function Invalid (Status : Status_Code) return Request_Head is (Outcome => Invalid, Status => Status);

  function Lower (Symbol : Char) return Char is (if Symbol in 'A'..'Z' then Char'Val (Char'Pos (Symbol) + 32) else Symbol);

  function Same_Name (Text : Str; Name : Str) return Boolean is
    (Text'Length = Name'Length
       and then (for all Offset in 0..Text'Length - 1 => Lower (Text (Text'First + Offset)) = Name (Name'First + Offset)));

  function Is_Token_Character (Symbol : Char) return Boolean is
    (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`'
             | '|' | '~');

  function Is_Token       (Text : Str) return Boolean is
    (Text'Length > 0 and then (for all Symbol of Text => Is_Token_Character (Symbol)));
  function Is_Target      (Text : Str) return Boolean is
    (Text'Length > 0 and then (for all Symbol of Text => Symbol in '!'..'~'));
  function Is_Field_Value (Text : Str) return Boolean is
    (for all Symbol of Text => Symbol = HT or else (Symbol >= ' ' and then Symbol /= DEL));

  function Verb_Of (Text : Str) return Method is
    (if    Text = "GET"     then Get
     elsif Text = "HEAD"    then Head
     elsif Text = "POST"    then Post
     elsif Text = "PUT"     then Put
     elsif Text = "PATCH"   then Patch
     elsif Text = "DELETE"  then Delete
     elsif Text = "OPTIONS" then Options
     else Other);

  function Find (Text : Str; Symbol : Char; From, Before : Positive) return Positive is
    Position : Positive := From;
    begin
      while Position < Before and then Text (Position) /= Symbol loop Position := Position + 1; end loop;
      return Position;
    end;

  function Trimmed (Text : Str; First : Positive; Last : Natural) return Span is
    Low  : Positive := First;
    High : Natural  := Last;
    begin
      while Low <= High and then Text (Low) in ' ' | HT  loop Low  := Low + 1;  end loop;
      while High >= Low and then Text (High) in ' ' | HT loop High := High - 1; end loop;
      return (Low, High);
    end;

  function Contains_Token (Text : Str; Token : Str) return Boolean is
    First : Integer := Text'First;
    begin
      while First <= Text'Last loop
        declare
          LAST    : constant Positive := Find (Text, ',', First, Text'Last + 1);
          ELEMENT : constant Span     := Trimmed (Text, First, LAST - 1);
        begin
          if Same_Name (Text (ELEMENT.First..ELEMENT.Last), Token) then return True; end if;
          exit when LAST >= Text'Last;
          First := LAST + 1;
        end;
      end loop;
      return False;
    end;

  function Body_Length_Of (Text : Str; Limit : Body_Size) return Length_Field is
    Value : Body_Size := 0;
    begin
      if Text'Length = 0 or else (for some Symbol of Text => Symbol not in '0'..'9') then
        return (Valid => False, Status => BAD_REQUEST);
      end if;
      for Symbol of Text loop
        if Value > (Body_Size'Last - 9) / 10 then return (Valid => False, Status => PAYLOAD_TOO_LARGE); end if;
        Value := Value * 10 + (Char'Pos (Symbol) - Char'Pos ('0'));
        if Value > Limit then return (Valid => False, Status => PAYLOAD_TOO_LARGE); end if;
      end loop;
      return (Valid => True, Value => Value);
    end;

  ----------------
  -- Parse_Head --
  ----------------

  function Head_End_Of (Request : Str; Max_Head_Length : Positive) return Natural is
    SEARCH_LAST : constant Integer :=
      (if Request'Length > Max_Head_Length then Request'First + Max_Head_Length - 1 else Request'Last);
    begin
      if Request'Length >= 4 and then SEARCH_LAST >= Request'First + 3 then
        for Position in Request'First..SEARCH_LAST - 3 loop
          if Request (Position..Position + 3) = CRLF & CRLF then return Position + 3; end if;
        end loop;
      end if;
      return 0;
    end;

  function Has_Bare_Line_Feed (Request : Str; Last : Positive) return Boolean is
    (for some Position in Request'First..Last =>
       Request (Position) = LF and then (Position = Request'First or else Request (Position - 1) /= CR));

  function Parse_Head (Request : Str; Within_Limits : Limits := DEFAULT_LIMITS) return Request_Head is
    HEAD_END     : constant Natural := Head_End_Of (Request, Within_Limits.Max_Head_Length);
    LENGTH_LIMIT : constant Body_Size :=
      Body_Size'Max (Body_Size (Within_Limits.Max_Body_Length), Within_Limits.Max_Streamed_Length);
    Line_End     : Positive;
    First_Space  : Positive;
    Second_Space : Positive;
    Question     : Positive;
    Line_First   : Positive;
    Http_1_0     : Boolean;
    Has_Host     : Boolean := False;
    Has_Length   : Boolean := False;
    Wants_Alive  : Boolean := False;
    Result       : Request_Head (Complete);
    begin
      if HEAD_END = 0 then
        return (if Request'Length >= Within_Limits.Max_Head_Length then Invalid (HEADER_FIELDS_TOO_LARGE)
                else (Outcome => Incomplete));
      elsif Has_Bare_Line_Feed (Request, HEAD_END) then
        return Invalid (BAD_REQUEST);
      end if;
      Line_End    := Find (Request, CR, Request'First, HEAD_END);
      First_Space := Find (Request, ' ', Request'First, Line_End);
      if First_Space >= Line_End or else First_Space = Request'First then return Invalid (BAD_REQUEST); end if;
      Second_Space := Find (Request, ' ', First_Space + 1, Line_End);
      if Second_Space >= Line_End or else Second_Space = First_Space + 1 then return Invalid (BAD_REQUEST); end if;
      if    Request (Second_Space + 1..Line_End - 1) = "HTTP/1.1" then Http_1_0 := False;
      elsif Request (Second_Space + 1..Line_End - 1) = "HTTP/1.0" then Http_1_0 := True;
      else return Invalid (BAD_REQUEST);
      end if;
      if not Is_Token (Request (Request'First..First_Space - 1))
        or else not Is_Target (Request (First_Space + 1..Second_Space - 1))
        or else (Request (First_Space + 1) /= '/'
                   and then not (Request (First_Space + 1..Second_Space - 1) = "*"
                                   and then Request (Request'First..First_Space - 1) = "OPTIONS"))
      then
        return Invalid (BAD_REQUEST);
      end if;
      Question := Find (Request, '?', First_Space + 1, Second_Space);
      Result   := (Outcome      => Complete,
                   Verb         => Verb_Of (Request (Request'First..First_Space - 1)),
                   Verb_Text    => (Request'First, First_Space - 1),
                   Path         => (First_Space + 1, Question - 1),
                   Query        => (if Question < Second_Space then (Question + 1, Second_Space - 1) else NO_SPAN),
                   Headers      => (others => (Name => NO_SPAN, Value => NO_SPAN)),
                   Header_Total => 0,
                   Head_Length  => HEAD_END - Request'First + 1,
                   Body_Length  => 0,
                   Chunked      => False,
                   Keep_Alive   => not Http_1_0);
      Line_First := Line_End + 2;
      while Line_First < HEAD_END - 1 loop
        declare
          NEXT_LINE_END : constant Positive := Find (Request, CR, Line_First, HEAD_END);
          COLON         : constant Positive := Find (Request, ':', Line_First, NEXT_LINE_END);
          VALUE         : constant Span     := Trimmed (Request, COLON + 1, NEXT_LINE_END - 1);
        begin
          if COLON >= NEXT_LINE_END or else not Is_Token (Request (Line_First..COLON - 1)) then
            return Invalid (BAD_REQUEST);
          elsif Result.Header_Total = MAX_HEADERS then
            return Invalid (HEADER_FIELDS_TOO_LARGE);
          end if;
          declare
            NAME : Str renames Request (Line_First..COLON - 1);
            TEXT : Str renames Request (VALUE.First..VALUE.Last);
          begin
            if not Is_Field_Value (TEXT) then return Invalid (BAD_REQUEST); end if;
            if Same_Name (NAME, "content-length") then
              declare
                FIELD : constant Length_Field := Body_Length_Of (TEXT, LENGTH_LIMIT);
              begin
                if    not FIELD.Valid                                         then return Invalid (FIELD.Status);
                elsif Result.Chunked                                          then return Invalid (BAD_REQUEST);
                elsif Has_Length and then FIELD.Value /= Result.Body_Length then return Invalid (BAD_REQUEST);
                end if;
                Has_Length         := True;
                Result.Body_Length := FIELD.Value;
              end;
            elsif Same_Name (NAME, "transfer-encoding") then
              if    not Same_Name (TEXT, "chunked")        then return Invalid (NOT_IMPLEMENTED);
              elsif Has_Length or else Result.Chunked then return Invalid (BAD_REQUEST);
              end if;
              Result.Chunked := True;
            elsif Same_Name (NAME, "host") then
              if Has_Host then return Invalid (BAD_REQUEST); end if;
              Has_Host := True;
            elsif Same_Name (NAME, "connection") then
              if Contains_Token (TEXT, "close") then
                Result.Keep_Alive := False;
                Wants_Alive       := False;
              elsif Http_1_0 and then Contains_Token (TEXT, "keep-alive") then
                Wants_Alive := True;
              end if;
            end if;
          end;
          Result.Header_Total                  := Result.Header_Total + 1;
          Result.Headers (Result.Header_Total) := (Name => (Line_First, COLON - 1), Value => VALUE);
          Line_First                           := NEXT_LINE_END + 2;
        end;
      end loop;
      if not Has_Host and then not Http_1_0 then return Invalid (BAD_REQUEST); end if;
      Result.Keep_Alive := Result.Keep_Alive or else (Http_1_0 and then Wants_Alive);
      return Result;
    end;

  function Header_Value (Request : Str; Head : Request_Head; Name : Str) return Span is
    begin
      for I in 1..Head.Header_Total loop
        declare
          ITEM : constant Header := Head.Headers (I);
        begin
          if Length (ITEM.Name) = Name'Length and then Equal_Ignoring_Case (Slice (Request, ITEM.Name), Name) then
            return ITEM.Value;
          end if;
        end;
      end loop;
      return NO_SPAN;
    end;

end;
