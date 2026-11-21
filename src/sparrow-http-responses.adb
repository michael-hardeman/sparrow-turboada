with Sparrow.Encoding;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Responses is

  MAX_COOKIE_PART : constant := 4096;

  function Fits_Line (Text : Str) return Boolean is
    (for all Symbol of Text => Symbol = HT or else (Symbol >= ' ' and then Symbol /= DEL));

  function Is_Name (Text : Str) return Boolean is
    (Text'Length > 0
       and then (for all Symbol of Text =>
                   Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '_' | '.' | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+'
                           | '^' | '`' | '|' | '~'));

  function Cookie_Safe (Text : Str) return Boolean is
    (Text'Length <= MAX_COOKIE_PART
       and then (for all Symbol of Text => Symbol in '!' | '#'..'+' | '-'..':' | '<'..'[' | ']'..'~'));

  -------------
  -- Headers --
  -------------

  function Line_End (Text : Str; Start : Positive) return Positive is
    begin
      for I in Start..Text'Last - 1 loop
        if Text (I) = CR and then Text (I + 1) = LF then return I; end if;
      end loop;
      return Text'Last + 1;
    end;

  function Named (Text : Str; Start, Stop : Positive; Name : Str) return Natural is
    begin
      for I in Start..Stop - 1 loop
        if Text (I) = ':' then return (if Encoding.Equal_Ignoring_Case (Text (Start..I - 1), Name) then I else 0); end if;
      end loop;
      return 0;
    end;

  function Trimmed (Text : Str; First : Positive; Last : Natural) return Str is
    Low  : Positive := First;
    High : Natural  := Last;
    begin
      while Low <= High and then Text (Low) in ' ' | HT  loop Low  := Low + 1;  end loop;
      while High >= Low and then Text (High) in ' ' | HT loop High := High - 1; end loop;
      return Text (Low..High);
    end;

  procedure Set_Header (This : in out Response; Name, Value : Str) is
    begin
      if Is_Name (Name) and then Fits_Line (Value) then
        Append (This.Headers, Name);
        Append (This.Headers, ": ");
        Append (This.Headers, Value);
        Append (This.Headers, CRLF);
      end if;
    end;

  procedure Set_Content_Type (This : in out Response; Media_Type : Str) is
    begin
      Set_Header (This, "Content-Type", Media_Type);
    end;

  function Header (This : Response; Name : Str) return Str is
    TEXT  : constant Str := Content (This.Headers);
    Start : Positive     := 1;
    begin
      while Start <= TEXT'Last loop
        declare
          STOP  : constant Positive := Line_End (TEXT, Start);
          COLON : constant Natural  := Named (TEXT, Start, STOP, Name);
        begin
          if COLON > 0 then return Trimmed (TEXT, COLON + 1, STOP - 1); end if;
          exit when STOP > TEXT'Last - 2;
          Start := STOP + 2;
        end;
      end loop;
      return "";
    end;

  procedure Remove_Header (This : in out Response; Name : Str) is
    TEXT  : constant Str := Content (This.Headers);
    Start : Positive     := 1;
    begin
      Clear (This.Headers);
      while Start <= TEXT'Last loop
        declare
          STOP : constant Positive := Line_End (TEXT, Start);
        begin
          if Named (TEXT, Start, STOP, Name) = 0 then
            Append (This.Headers, TEXT (Start..STOP - 1));
            Append (This.Headers, CRLF);
          end if;
          exit when STOP > TEXT'Last - 2;
          Start := STOP + 2;
        end;
      end loop;
    end;

  procedure Set_Cookie (This      : in out Response;
                        Name      : Str;
                        Value     : Str;
                        Max_Age   : Integer          := 0;
                        Path      : Str              := "/";
                        Http_Only : Boolean          := True;
                        Secure    : Boolean          := True;
                        Same_Site : Same_Site_Policy := Lax) is
    begin
      if Is_Name (Name) and then Name'Length <= MAX_COOKIE_PART and then Cookie_Safe (Value) and then Cookie_Safe (Path) then
        Set_Header (This, "Set-Cookie",
                    Slid (Name) & "=" & Value & "; Path=" & Path
                    & (if    Max_Age > 0 then "; Max-Age=" & Encoding.Decimal_Image (Long (Max_Age))
                       elsif Max_Age < 0 then "; Max-Age=0"
                       else "")
                    & (if Http_Only then "; HttpOnly" else "")
                    & (if Secure or else Same_Site = None then "; Secure" else "")
                    & "; SameSite=" & (case Same_Site is when Strict => "Strict", when Lax => "Lax", when None => "None"));
      end if;
    end;

  ------------
  -- Bodies --
  ------------

  procedure Begin_Content (This : in out Response; Status : Status_Code; Media_Type : Str) is
    begin
      This.Status := Status;
      Set_Content_Type (This, Media_Type);
      Buffers.Clear (This.Content);
    end;

  procedure Send (This : in out Response; Status : Status_Code; Text : Str_UTF8; Media_Type : Str := TEXT_PLAIN) is
    begin
      Begin_Content (This, Status, Media_Type);
      Append_Text (This.Content, Text);
    end;

  procedure Send_Bytes (This : in out Response; Status : Status_Code; Content : Str; Media_Type : Str) is
    begin
      Begin_Content (This, Status, Media_Type);
      Append (This.Content, Content);
    end;

  procedure Begin_Stream (This : in out Response; Media_Type : Str; Status : Status_Code := OK) is
    begin
      Begin_Content (This, Status, Media_Type);
      This.Mode := Stream;
    end;

  procedure Fail (This : in out Response; Status : Status_Code) is
    begin
      Send (This, Status, Str_UTF8 (Reason_Phrase (Status)) & Str_UTF8'(1 => LF));
    end;

  procedure Redirect (This : in out Response; Location : Str; Status : Status_Code := SEE_OTHER) is
    begin
      if Fits_Line (Location) then
        This.Status := Status;
        Set_Header (This, "Location", Location);
        Buffers.Clear (This.Content);
      else
        Fail (This, INTERNAL_SERVER_ERROR);
      end if;
    end;

  procedure Reset (This : in out Response) is
    begin
      This.Status    := OK;
      This.Close     := False;
      This.Mode      := Whole;
      This.Heartbeat := False;
      This.Endpoint  := 0;
    end;

  procedure Clear (This : in out Response) is
    begin
      Reset (This);
      Buffers.Clear (This.Headers);
      Buffers.Clear (This.Content);
    end;

  procedure Free (This : in out Response) is
    begin
      Reset (This);
      Buffers.Free (This.Headers);
      Buffers.Free (This.Content);
    end;

  ----------
  -- Head --
  ----------

  procedure Write_Head (This : Response; Into : in out Buffer; Now : Sparrow.Times.Unix_Seconds; Keep_Alive : Boolean) is
    begin
      Append (Into, "HTTP/1.1 ");
      Append (Into, Encoding.Decimal_Image (Long (This.Status)));
      Append (Into, ' ');
      Append (Into, Reason_Phrase (This.Status));
      Append (Into, CRLF);
      Append (Into, "Date: ");
      Append (Into, Sparrow.Times.Http_Date (Now));
      Append (Into, CRLF);
      if This.Mode = Stream then
        Append (Into, "Transfer-Encoding: chunked" & CRLF);
      elsif This.Status >= 200 and then This.Status not in NO_CONTENT | NOT_MODIFIED then
        Append (Into, "Content-Length: ");
        Append_Integer (Into, Long (This.Content.Length));
        Append (Into, CRLF);
      end if;
      if not Keep_Alive then Append (Into, "Connection: close" & CRLF); end if;
      Append (Into, Content (This.Headers));
      Append (Into, CRLF);
    end;

end;
