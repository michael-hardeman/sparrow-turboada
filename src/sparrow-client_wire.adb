with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Client_Wire is

  HTTP_PORT     : constant := 80;
  HTTPS_PORT    : constant := 443;
  STATUS_LENGTH : constant := 12;
  REJECTED      : constant Url_Parts     := (Valid => False);
  INVALID_HEAD  : constant Response_Head := (Outcome => Invalid);

  function Digit (Symbol : Char) return Natural is (Char'Pos (Symbol) - Char'Pos ('0'));

  function Is_Token (Symbol : Char) return Boolean is
    (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9'
             | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~');

  function Is_Host_Name (Symbol : Char) return Boolean is (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '.' | '_');
  function Is_Address   (Symbol : Char) return Boolean is (Is_Hexadecimal_Digit (Symbol) or else Symbol in ':' | '.');

  function Starts_With (Text, Prefix : Str) return Boolean is
    (Text'Length >= Prefix'Length and then Equal_Ignoring_Case (Text (Text'First..Text'First + Prefix'Length - 1), Prefix));

  ----------
  -- URLs --
  ----------

  function Split_Url (Url : Str) return Url_Parts is
    SECURE         : constant Boolean  := Starts_With (Url, "https://");
    REST           : constant Positive := Url'First + (if SECURE then 8 else 7);
    Authority_Last : Natural;
    Host_First     : Positive;
    Host_Last      : Natural;
    Bracketed      : Boolean     := False;
    Position       : Positive;
    Port           : Port_Number := (if SECURE then HTTPS_PORT else HTTP_PORT);
    Target_Last    : Natural;
    begin
      if not (SECURE or else Starts_With (Url, "http://")) or else REST > Url'Last then return REJECTED; end if;
      Authority_Last := REST - 1;
      while Authority_Last < Url'Last and then Url (Authority_Last + 1) not in '/' | '?' | '#' loop
        if Url (Authority_Last + 1) = '@' then return REJECTED; end if;
        Authority_Last := Authority_Last + 1;
      end loop;
      if Authority_Last < REST then return REJECTED; end if;
      if Url (REST) = '[' then
        Position := REST + 1;
        while Position <= Authority_Last and then Url (Position) /= ']' loop
          if not Is_Address (Url (Position)) then return REJECTED; end if;
          Position := Position + 1;
        end loop;
        if Position > Authority_Last or else Position = REST + 1 then return REJECTED; end if;
        Host_First := REST + 1;
        Host_Last  := Position - 1;
        Bracketed  := True;
        Position   := Position + 1;
      else
        Position := REST;
        while Position <= Authority_Last and then Url (Position) /= ':' loop
          if not Is_Host_Name (Url (Position)) then return REJECTED; end if;
          Position := Position + 1;
        end loop;
        if Position = REST then return REJECTED; end if;
        Host_First := REST;
        Host_Last  := Position - 1;
      end if;
      if Host_Last - Host_First + 1 > MAX_HOST_LENGTH then return REJECTED; end if;
      if Position <= Authority_Last and then Url (Position) /= ':' then
        return REJECTED;
      elsif Position < Authority_Last then
        declare
          Value : Natural := 0;
        begin
          for I in Position + 1..Authority_Last loop
            if not Is_Digit (Url (I)) then return REJECTED; end if;
            Value := Value * 10 + Digit (Url (I));
            if Value > Natural (Port_Number'Last) then return REJECTED; end if;
          end loop;
          if Value = 0 then return REJECTED; end if;
          Port := Port_Number (Value);
        end;
      end if;
      Target_Last := Authority_Last;
      while Target_Last < Url'Last and then Url (Target_Last + 1) /= '#' loop
        if Is_Control (Url (Target_Last + 1)) or else Url (Target_Last + 1) = ' ' then return REJECTED; end if;
        Target_Last := Target_Last + 1;
      end loop;
      return (Valid     => True,
              Secure    => SECURE,
              Host      => (First => Host_First, Last => Host_Last),
              Bracketed => Bracketed,
              Port      => Port,
              Target    => (if Target_Last > Authority_Last then (First => Authority_Last + 1, Last => Target_Last) else EMPTY));
    end;

  -----------
  -- Heads --
  -----------

  function Head_End (Answer : Str) return Natural is
    begin
      for I in Answer'Range loop
        if Answer (I) = LF
          and then I > Answer'First
          and then (Answer (I - 1) = LF or else (Answer (I - 1) = CR and then I - 1 > Answer'First and then Answer (I - 2) = LF))
        then
          return I;
        end if;
      end loop;
      return 0;
    end;

  function Next_Line_Feed (Answer : Str; From, Last : Positive) return Positive is
    begin
      for I in From..Last loop
        if Answer (I) = LF then return I; end if;
      end loop;
      return Last;
    end;

  procedure Parse_Length (Answer : Str; Item : Span; Value : in out Body_Size; Valid : in out Boolean) is
    begin
      Value := 0;
      Valid := Length (Item) > 0;
      if Valid then
        for I in Item.First..Item.Last loop
          if not Is_Digit (Answer (I)) or else Value > (Body_Size'Last - 9) / 10 then
            Valid := False;
            Value := 0;
            return;
          end if;
          Value := Value * 10 + Body_Size (Digit (Answer (I)));
        end loop;
      end if;
    end;

  function Ends_Chunked (Answer : Str; Item : Span) return Boolean is
    First : Positive := Item.First;
    begin
      if Length (Item) = 0 then return False; end if;
      for I in Item.First..Item.Last loop
        if Answer (I) = ',' and then I < Item.Last then First := I + 1; end if;
      end loop;
      while First <= Item.Last and then Answer (First) in ' ' | HT loop First := First + 1; end loop;
      return First <= Item.Last and then Equal_Ignoring_Case (Answer (First..Item.Last), "chunked");
    end;

  function Is_Status_Line (Answer : Str; First, Last : Natural) return Boolean is
    (Last - First >= STATUS_LENGTH - 1
       and then Answer (First..First + 6) = "HTTP/1."
       and then Answer (First + 7) in '0' | '1'
       and then Answer (First + 8) = ' '
       and then Answer (First + 9) in '1'..'9'
       and then Is_Digit (Answer (First + 10))
       and then Is_Digit (Answer (First + 11))
       and then (Last - First = STATUS_LENGTH - 1 or else Answer (First + STATUS_LENGTH) = ' '));

  function Parse_Head (Answer : Str; Asked_Head : Boolean; Max_Head_Length : Positive) return Response_Head is
    LAST_FEED    : constant Natural := Head_End (Answer);
    Headers      : Header_List      := (others => (Name => EMPTY, Value => EMPTY));
    Header_Total : Header_Count     := 0;
    Status       : Status_Code      := 200;
    Minor        : Natural range 0..1 := 1;
    Position     : Positive;
    Feed         : Positive;
    Line_Last    : Natural;
    Status_Seen  : Boolean          := False;
    Blank_Feed   : Positive;
    begin
      if LAST_FEED = 0 then
        return (if Answer'Length >= Max_Head_Length then INVALID_HEAD else (Outcome => Incomplete));
      elsif LAST_FEED - Answer'First + 1 > Max_Head_Length then
        return INVALID_HEAD;
      end if;
      Position := Answer'First;
      loop
        Feed      := Next_Line_Feed (Answer, Position, LAST_FEED);
        Line_Last := (if Feed > Position and then Answer (Feed - 1) = CR then Feed - 2 else Feed - 1);
        if not Status_Seen then
          if not Is_Status_Line (Answer, Position, Line_Last) then return INVALID_HEAD; end if;
          Minor       := (if Answer (Position + 7) = '1' then 1 else 0);
          Status      := Digit (Answer (Position + 9)) * 100 + Digit (Answer (Position + 10)) * 10
                         + Digit (Answer (Position + 11));
          Status_Seen := True;
        elsif Line_Last < Position then
          Blank_Feed := Feed;
          exit;
        else
          if Answer (Position) in ' ' | HT or else Header_Total = MAX_HEADERS then return INVALID_HEAD; end if;
          declare
            Colon : Positive := Position;
            First : Positive;
            Last  : Natural  := Line_Last;
          begin
            while Colon <= Line_Last and then Answer (Colon) /= ':' loop
              if not Is_Token (Answer (Colon)) then return INVALID_HEAD; end if;
              Colon := Colon + 1;
            end loop;
            if Colon > Line_Last or else Colon = Position then return INVALID_HEAD; end if;
            First := Colon + 1;
            while First <= Last and then Answer (First) in ' ' | HT loop First := First + 1; end loop;
            while Last >= First and then Answer (Last) in ' ' | HT  loop Last  := Last - 1;  end loop;
            for I in First..Last loop
              if Is_Control (Answer (I)) and then Answer (I) /= HT then return INVALID_HEAD; end if;
            end loop;
            Header_Total           := Header_Total + 1;
            Headers (Header_Total) := (Name  => (First => Position, Last => Colon - 1),
                                       Value => (if Last >= First then (First => First, Last => Last) else EMPTY));
          end;
        end if;
        if Feed = LAST_FEED then return INVALID_HEAD; end if;
        Position := Feed + 1;
      end loop;
      declare
        Framing     : Body_Framing := Until_Close;
        Body_Length : Body_Size    := 0;
        Has_Length  : Boolean      := False;
        Coding      : Span         := EMPTY;
        Has_Coding  : Boolean      := False;
        Value       : Body_Size;
        Valid       : Boolean;
      begin
        for I in 1..Header_Total loop
          declare
            NAME : constant Str := Slice (Answer, Headers (I).Name);
          begin
            if Equal_Ignoring_Case (NAME, "transfer-encoding") then
              Has_Coding := True;
              Coding     := Headers (I).Value;
            elsif Equal_Ignoring_Case (NAME, "content-length") then
              Parse_Length (Answer, Headers (I).Value, Value, Valid);
              if not Valid or else (Has_Length and then Value /= Body_Length) then return INVALID_HEAD; end if;
              Has_Length  := True;
              Body_Length := Value;
            end if;
          end;
        end loop;
        if Asked_Head or else Status < 200 or else Status in 204 | 304 then
          Framing     := No_Body;
          Body_Length := 0;
        elsif Has_Coding then
          Framing     := (if Ends_Chunked (Answer, Coding) then Chunks else Until_Close);
          Body_Length := 0;
        elsif Has_Length then
          Framing := Sized;
        end if;
        return (Outcome       => Complete,
                Status        => Status,
                Minor_Version => Minor,
                Headers       => Headers,
                Header_Total  => Header_Total,
                Head_Length   => Blank_Feed - Answer'First + 1,
                Framing       => Framing,
                Body_Length   => Body_Length);
      end;
    end;

  function Header_Value (Answer : Str; Head : Response_Head; Name : Str) return Span is
    begin
      for I in 1..Head.Header_Total loop
        if Equal_Ignoring_Case (Slice (Answer, Head.Headers (I).Name), Name) then return Head.Headers (I).Value; end if;
      end loop;
      return EMPTY;
    end;

end;
