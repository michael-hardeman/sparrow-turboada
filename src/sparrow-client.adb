with Sparrow.Chunked;
with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.IO; use Sparrow.IO;
with Sparrow.IO.Process;
with Sparrow.IO.Sockets;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times; use Sparrow.Times;
with Sparrow.Tls;

package body Sparrow.Client is

  use Sparrow.Buffers;
  use type Client_Wire.Parse_Outcome;
  use type Client_Wire.Body_Framing;
  use type Client_Wire.Port_Number;
  use type Chunked.Decoder_State;
  use type Tls.Outcome;

  MAX_HEAD_LENGTH : constant := 65_536;
  READ_SIZE       : constant := 16_384;
  MAX_ADDRESSES   : constant := 8;
  LONGEST_WAIT    : constant := 3_600_000;
  CHUNK_FRAMING   : constant := 8;
  FRAMING_SLACK   : constant := 65_536;
  HEX             : constant Str := "0123456789ABCDEF";

  type Destination is record
      Secure : Boolean;
      Host   : Str_Unbound;
      Port   : Client_Wire.Port_Number;
      Target : Str_Unbound;
      Origin : Str_Unbound;
      Header : Str_Unbound;
    end record;

  type Connection is limited record
      Socket  : Descriptor := NO_DESCRIPTOR;
      Secure  : Boolean    := False;
      Session : Tls.Session;
    end record;

  System_Trust : Tls.Context;

  protected Trust_Opening is
    procedure Open (Opened : in out Boolean);
  end;

  protected body Trust_Opening is
    procedure Open (Opened : in out Boolean) is
      begin
        if not Tls.Is_Open (System_Trust) then Tls.Open_Client (System_Trust); end if;
        Opened := Tls.Is_Open (System_Trust);
      end;
  end;

  -------------
  -- Request --
  -------------

  function Is_Token (Symbol : Char) return Boolean is
    (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9'
             | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~');

  function Is_Field_Text (Text : Str) return Boolean is
    (for all Symbol of Text => (Symbol >= ' ' or else Symbol = HT) and then Symbol /= Char'Val (127));

  function Is_Own_Header (Name : Str) return Boolean is
    (Equal_Ignoring_Case (Name, "host")
       or else Equal_Ignoring_Case (Name, "content-length")
       or else Equal_Ignoring_Case (Name, "transfer-encoding")
       or else Equal_Ignoring_Case (Name, "connection"));

  function Colon_In (Line : Str) return Natural is
    begin
      for I in Line'Range loop
        if Line (I) = ':' then return I; end if;
      end loop;
      return 0;
    end;

  function Checked_Line (Line : Str) return Str is
    COLON : constant Natural := Colon_In (Line);
    begin
      if COLON <= Line'First
        or else (for some Symbol of Line (Line'First..COLON - 1) => not Is_Token (Symbol))
        or else not Is_Field_Text (Line (COLON + 1..Line'Last))
      then
        raise Request_Error with To_String ("a malformed header line: " & Line);
      elsif Is_Own_Header (Line (Line'First..COLON - 1)) then
        raise Request_Error with To_String ("the client writes the " & Line (Line'First..COLON - 1) & " header itself");
      end if;
      return Line & CR & LF;
    end;

  function Checked_Headers (Headers : Str) return Str is
    Result : Str_Unbound;
    Start  : Positive := Headers'First;
    Last   : Natural;
    begin
      for I in Headers'First..Headers'Last + 1 loop
        if I > Headers'Last or else Headers (I) = LF then
          Last := I - 1;
          if Last >= Start and then Headers (Last) = CR then Last := Last - 1; end if;
          if Last >= Start then Append (Result, Checked_Line (Headers (Start..Last))); end if;
          Start := I + 1;
        end if;
      end loop;
      return To_Str (Result);
    end;

  function Has_Header (Lines : Str; Name : Str) return Boolean is
    Start : Positive := Lines'First;
    begin
      for I in Lines'Range loop
        if Lines (I) = LF then
          if I - Start > Name'Length
            and then Lines (Start + Name'Length) = ':'
            and then Equal_Ignoring_Case (Lines (Start..Start + Name'Length - 1), Name)
          then
            return True;
          end if;
          Start := I + 1;
        end if;
      end loop;
      return False;
    end;

  function Image (Port : Client_Wire.Port_Number) return Str is
    TEXT : constant Str := ' ' & Image (Long (Port));
    begin
      return TEXT (TEXT'First + 1..TEXT'Last);
    end;

  function Destination_Of (Url : Str) return Destination is
    TEXT  : constant Str (1..Url'Length)  := Url;
    PARTS : constant Client_Wire.Url_Parts :=
      (if TEXT'Last < Positive'Last then Client_Wire.Split_Url (TEXT) else (Valid => False));
    begin
      if not PARTS.Valid then raise Request_Error with To_String ("not an http or https URL: " & Url); end if;
      declare
        HOST    : constant Str                     := Slice (TEXT, PARTS.Host);
        TARGET  : constant Str                     := Slice (TEXT, PARTS.Target);
        DEFAULT : constant Client_Wire.Port_Number := (if PARTS.Secure then 443 else 80);
        SHOWN   : constant Str                     := (if PARTS.Bracketed then "[" & HOST & "]" else HOST);
      begin
        return (Secure => PARTS.Secure,
                Host   => To_Str_Unbound (HOST),
                Port   => PARTS.Port,
                Target => To_Str_Unbound
                            (if TARGET'Length = 0 then "/" elsif TARGET (TARGET'First) = '/' then TARGET else "/" & TARGET),
                Origin => To_Str_Unbound ((if PARTS.Secure then "https://" else "http://") & SHOWN & ":" & Image (PARTS.Port)),
                Header => To_Str_Unbound (SHOWN & (if PARTS.Port = DEFAULT then "" else ":" & Image (PARTS.Port))));
      end;
    end;

  function Resolve (Location : Str; Base : Destination) return Str is
    SCHEME    : constant Str := (if Base.Secure then "https:" else "http:");
    ORIGIN    : constant Str := SCHEME & "//" & To_Str (Base.Header);
    TARGET    : constant Str := To_Str (Base.Target);
    Path_Last : Natural      := TARGET'Last;
    Slash     : Natural      := TARGET'First;
    Colon     : Natural      := 0;
    begin
      for I in TARGET'Range loop
        if TARGET (I) = '?' then
          Path_Last := I - 1;
          exit;
        end if;
      end loop;
      for I in TARGET'First..Path_Last loop
        if TARGET (I) = '/' then Slash := I; end if;
      end loop;
      for I in Location'Range loop
        exit when Location (I) in '/' | '?' | '#';
        if Location (I) = ':' then
          Colon := I;
          exit;
        end if;
      end loop;
      if Colon > Location'First then
        return Location;
      elsif Location'Length >= 2 and then Location (Location'First..Location'First + 1) = "//" then
        return SCHEME & Location;
      elsif Location'Length > 0 and then Location (Location'First) = '/' then
        return ORIGIN & Location;
      elsif Location'Length > 0 and then Location (Location'First) = '?' then
        return ORIGIN & TARGET (TARGET'First..Path_Last) & Location;
      end if;
      return ORIGIN & TARGET (TARGET'First..Slash) & Location;
    end;

  ----------------
  -- Connection --
  ----------------

  procedure Refuse (Timed_Out : Boolean; Timeout_Message, Failure : Str) is
    begin
      raise Request_Error with To_String (if Timed_Out then Timeout_Message else Failure);
    end;

  procedure Close (This : in out Connection) is
    begin
      if Tls.Is_Active (This.Session) then Tls.Free (This.Session); end if;
      if This.Socket /= NO_DESCRIPTOR then
        IO.Close (This.Socket);
        This.Socket := NO_DESCRIPTOR;
      end if;
    end;

  function Time_Left (Deadline : Milliseconds; What : Str) return Milliseconds is
    Now : Milliseconds;
    begin
      IO.Process.Read_Monotonic (Now);
      if Now >= Deadline then raise Request_Error with To_String (What & ": the time ran out"); end if;
      return Milliseconds'Min (Deadline - Now, LONGEST_WAIT);
    end;

  procedure Open (This : in out Connection; Where : Destination; Trust : Tls.Context; Using : Settings; Deadline : Milliseconds) is
    HOST      : constant Str          := To_Str (Where.Host);
    ORIGIN    : constant Str          := To_Str (Where.Origin);
    LIMIT     : constant Milliseconds := Milliseconds'Min (Milliseconds (Using.Connect_Timeout), Time_Left (Deadline, HOST));
    Addresses : IO.Sockets.Address_List (1..MAX_ADDRESSES);
    Found     : Natural;
    Failure   : Error := NO_ERROR;
    Ready     : Boolean;
    Result    : Tls.Outcome;
    begin
      IO.Process.Prepare_Networking (Ready);
      if not Ready then raise Request_Error with "the system's networking did not start"; end if;
      IO.Sockets.Resolve_All (HOST, Addresses, Found);
      if Found = 0 then raise Request_Error with To_String (HOST & ": the host name does not resolve"); end if;
      for Address of Addresses (1..Found) loop
        IO.Sockets.Connect (Address, IO.Sockets.Port_Number (Where.Port), This.Socket, Failure, Timeout => LIMIT);
        exit when This.Socket /= NO_DESCRIPTOR;
      end loop;
      if This.Socket = NO_DESCRIPTOR then raise Request_Error with To_String (ORIGIN & ": " & Message (Failure)); end if;
      This.Secure := Where.Secure;
      if Where.Secure then
        Tls.Start_Client (This.Session, Trust, Tls.Socket_Handle (This.Socket), HOST);
        if not Tls.Is_Active (This.Session) then raise Request_Error with To_String (ORIGIN & ": TLS did not start"); end if;
        Tls.Handshake (This.Session, Result);
        if Result /= Tls.Done then
          Refuse (Result in Tls.Want_Read | Tls.Want_Write,
                  ORIGIN & ": the TLS handshake timed out",
                  ORIGIN & ": TLS: " & Tls.Last_Failure (This.Session));
        end if;
      end if;
      IO.Sockets.Set_Timeout (This.Socket, Time_Left (Deadline, HOST));
    end;

  procedure Write (This : in out Connection; Data : Str; Deadline : Milliseconds) is
    Sent    : Natural := 0;
    Moved   : Natural := 0;
    Count   : Integer := 0;
    Result  : Tls.Outcome;
    Failure : Error;
    begin
      while Sent < Data'Length loop
        if This.Secure then
          Tls.Send (This.Session, Data (Data'First + Sent..Data'Last), Moved, Result);
          Count := Moved;
          if Result /= Tls.Done then
            Refuse (Result in Tls.Want_Read | Tls.Want_Write,
                    "sending timed out",
                    "sending failed: " & Tls.Last_Failure (This.Session));
          end if;
        else
          IO.Sockets.Send (This.Socket, Data (Data'First + Sent..Data'Last), Count, Failure);
          if Count < 0 and then Failure.Kind /= Interrupted then
            Refuse (Failure.Kind in Would_Block | Timed_Out, "sending timed out", "sending failed: " & Message (Failure));
          end if;
        end if;
        Sent := Sent + Integer'Max (Count, 0);
        if Sent < Data'Length then IO.Sockets.Set_Timeout (This.Socket, Time_Left (Deadline, "sending")); end if;
      end loop;
    end;

  function Read_More (This : in out Connection; Input : in out Buffer; Deadline : Milliseconds) return Boolean is
    WAITING : constant Str := "the time ran out waiting for the answer";
    Moved   : Natural := 0;
    Count   : Integer := 0;
    Result  : Tls.Outcome;
    Failure : Error;
    begin
      IO.Sockets.Set_Timeout (This.Socket, Time_Left (Deadline, "waiting for the answer"));
      Reserve (Input, READ_SIZE);
      if Capacity (Input) - Input.Length < 1 then
        raise Request_Error with "the answer is larger than this client can hold";
      end if;
      loop
        if This.Secure then
          Tls.Receive (This.Session, Input.Data (Input.Length + 1..Capacity (Input)), Moved, Result);
          case Result is
            when Tls.Done =>
              Extend (Input, Moved);
              return True;
            when Tls.Closed =>
              return False;
            when Tls.Want_Read | Tls.Want_Write | Tls.Failed =>
              Refuse (Result /= Tls.Failed, WAITING, "receiving failed: " & Tls.Last_Failure (This.Session));
          end case;
        else
          IO.Sockets.Receive (This.Socket, Input.Data (Input.Length + 1..Capacity (Input)), Count, Failure);
          if Count > 0 then
            Extend (Input, Count);
            return True;
          elsif Count = 0 then
            return False;
          elsif Failure.Kind /= Interrupted then
            Refuse (Failure.Kind in Would_Block | Timed_Out, WAITING, "receiving failed: " & Message (Failure));
          end if;
        end if;
      end loop;
    end;

  --------------
  -- Exchange --
  --------------

  procedure Too_Large (Using : Settings) is
    begin
      raise Request_Error with To_String ("the answer is larger than " & Image (Long (Using.Max_Response)) & " bytes");
    end;

  procedure Read_Head (Link     : in out Connection;
                       Input    : in out Buffer;
                       Method   : Str;
                       Head     : in out Client_Wire.Response_Head;
                       Deadline : Milliseconds) is
    begin
      loop
        Head := Client_Wire.Parse_Head (Content (Input), Method = "HEAD", MAX_HEAD_LENGTH);
        case Head.Outcome is
          when Client_Wire.Invalid =>
            raise Request_Error with "the answer is not HTTP/1.1";
          when Client_Wire.Incomplete =>
            if not Read_More (Link, Input, Deadline) then
              raise Request_Error with
                (if Input.Length = 0 then "the server closed the connection without answering"
                 else "the answer's head is cut short");
            end if;
          when Client_Wire.Complete =>
            if Head.Status = 101 then raise Request_Error with "the server switched protocols"; end if;
            exit when Head.Status >= 200;
            Consume (Input, Head.Head_Length);
        end case;
      end loop;
    end;

  procedure Read_Chunks (Link     : in out Connection;
                         Input    : in out Buffer;
                         Into     : in out Buffer;
                         Using    : Settings;
                         Deadline : Milliseconds) is
    FRAMING  : constant Natural :=
      Natural (Long'Min (CHUNK_FRAMING * Long (Using.Max_Response) + FRAMING_SLACK, Long (Natural'Last)));
    Chunks   : Chunked.Decoder  := Chunked.New_Decoder (Chunked.Body_Size (Using.Max_Response), FRAMING);
    Consumed : Natural;
    Part     : Span;
    begin
      loop
        while Input.Length > 0 and then Chunks.State not in Chunked.Done | Chunked.Failed loop
          Chunked.Decode (Chunks, Input.Data (1..Input.Length), Consumed, Part);
          Append (Into, Slice (Input.Data (1..Input.Length), Part));
          Consume (Input, Consumed);
        end loop;
        if Chunks.State = Chunked.Failed then
          if Chunks.Too_Large then Too_Large (Using); end if;
          raise Request_Error with "the answer's chunked content is malformed";
        end if;
        exit when Chunks.State = Chunked.Done;
        if not Read_More (Link, Input, Deadline) then raise Request_Error with "the answer's content is cut short"; end if;
      end loop;
    end;

  procedure Exchange (Method   : Str;
                      Where    : Destination;
                      Request  : Str;
                      Answer   : in out Response;
                      Trust    : Tls.Context;
                      Using    : Settings;
                      Deadline : Milliseconds) is
    Link  : Connection;
    Input : Buffer;
    Head  : Client_Wire.Response_Head;
    begin
      Open (Link, Where, Trust, Using, Deadline);
      Write (Link, Request, Deadline);
      Read_Head (Link, Input, Method, Head, Deadline);
      Clear (Answer.Head);
      Append (Answer.Head, Input.Data (1..Head.Head_Length));
      Answer.Parsed  := Head;
      Answer.Status  := Head.Status;
      Answer.Version := 10 + Head.Minor_Version;
      Consume (Input, Head.Head_Length);
      case Head.Framing is
        when Client_Wire.No_Body =>
          null;
        when Client_Wire.Sized =>
          if Head.Body_Length > Client_Wire.Body_Size (Using.Max_Response) then Too_Large (Using); end if;
          while Input.Length < Natural (Head.Body_Length) loop
            if not Read_More (Link, Input, Deadline) then raise Request_Error with "the answer's content is cut short"; end if;
          end loop;
          Append (Answer.Content, Input.Data (1..Natural (Head.Body_Length)));
        when Client_Wire.Until_Close =>
          loop
            if Input.Length > Using.Max_Response then Too_Large (Using); end if;
            exit when not Read_More (Link, Input, Deadline);
          end loop;
          if Input.Length > Using.Max_Response then Too_Large (Using); end if;
          Append (Answer.Content, Content (Input));
        when Client_Wire.Chunks =>
          Read_Chunks (Link, Input, Answer.Content, Using, Deadline);
      end case;
      if Answer.Content.Overflowed then Too_Large (Using); end if;
      Free (Input);
      Close (Link);
    exception
      when others =>
        Free (Input);
        Close (Link);
        raise;
    end;

  --------------
  -- Response --
  --------------

  function Status  (This : Response) return Natural is (This.Status);
  function Version (This : Response) return Natural is (This.Version);
  function Content (This : Response) return Str     is (Buffers.Content (This.Content));

  function Header (This : Response; Name : Str) return Str is
    begin
      if This.Parsed.Outcome /= Client_Wire.Complete then return ""; end if;
      declare
        HEAD  : constant Str                   := Buffers.Content (This.Head);
        VALUE : constant Span                  := Client_Wire.Header_Value (HEAD, This.Parsed, Name);
        FOUND : constant Str (1..Length (VALUE)) := Slice (HEAD, VALUE);
      begin
        return FOUND;
      end;
    end;

  procedure Finalize (This : in out Response) is
    begin
      Free (This.Head);
      Free (This.Content);
    end;

  -----------
  -- Calls --
  -----------

  procedure Send (Method     : Str;
                  Url        : Str;
                  Answer     : in out Response;
                  Content    : Str      := "";
                  Media_Type : Str      := "application/json";
                  Headers    : Str      := "";
                  Using      : Settings := DEFAULT_SETTINGS) is
    LINES       : constant Str         := Checked_Headers (Headers);
    FIRST_WHERE : constant Destination := Destination_Of (Url);
    Started     : Milliseconds;
    Deadline    : Milliseconds;
    Own_Trust   : Tls.Context;
    Opened      : Boolean;
    Verb        : Str_Unbound          := To_Str_Unbound (Method);
    Payload     : Str_Unbound          := To_Str_Unbound (Content);
    Where       : Destination          := FIRST_WHERE;

    function Request return Str is
      VERB_TEXT    : constant Str := To_Str (Verb);
      CONTENT_TEXT : constant Str := To_Str (Payload);
      OWN_LINES    : constant Str := (if Where.Origin = FIRST_WHERE.Origin then LINES else "");
      begin
        return VERB_TEXT & " " & To_Str (Where.Target) & " HTTP/1.1" & CR & LF
             & Str'("Host: ") & To_Str (Where.Header) & CR & LF
             & (if Has_Header (OWN_LINES, "user-agent") then "" else Str'("User-Agent: Sparrow") & CR & LF)
             & (if Has_Header (OWN_LINES, "accept") then "" else Str'("Accept: */*") & CR & LF)
             & (if CONTENT_TEXT'Length > 0 then "Content-Type: " & Media_Type & CR & LF else "")
             & (if CONTENT_TEXT'Length > 0 or else VERB_TEXT in "POST" | "PUT" | "PATCH"
                then "Content-Length: " & Image (Long (CONTENT_TEXT'Length)) & CR & LF
                else "")
             & "Connection: close" & CR & LF
             & OWN_LINES
             & CR & LF
             & CONTENT_TEXT;
      end;

    procedure Clean_Up is
      begin
        if Tls.Is_Open (Own_Trust) then Tls.Close (Own_Trust); end if;
      end;

    begin
      Clear (Answer.Head);
      Clear (Answer.Content);
      Answer.Status  := 0;
      Answer.Version := 0;
      Answer.Parsed  := (Outcome => Client_Wire.Incomplete);
      if Method'Length = 0 or else (for some Symbol of Method => not Is_Token (Symbol)) then
        raise Request_Error with To_String ("not a method: " & Method);
      elsif not Is_Field_Text (Media_Type) then
        raise Request_Error with "a malformed media type";
      end if;
      IO.Process.Read_Monotonic (Started);
      Deadline := Started + Milliseconds (Using.Timeout);
      if Using.Trust_File /= null then
        Tls.Open_Client (Own_Trust, Trust_File => Using.Trust_File.all);
        if not Tls.Is_Open (Own_Trust) then raise Request_Error with To_String ("TLS: " & Tls.Last_Failure (Own_Trust)); end if;
      end if;
      for Hop in 0..MAX_REDIRECTS loop
        if Where.Secure and then Using.Trust_File = null then
          Trust_Opening.Open (Opened);
          if not Opened then raise Request_Error with To_String ("TLS: " & Tls.Last_Failure (System_Trust)); end if;
        end if;
        Clear (Answer.Content);
        if Using.Trust_File = null then
          Exchange (To_Str (Verb), Where, Request, Answer, System_Trust, Using, Deadline);
        else
          Exchange (To_Str (Verb), Where, Request, Answer, Own_Trust, Using, Deadline);
        end if;
        exit when not Using.Follow_Redirects or else Answer.Status not in 301 | 302 | 303 | 307 | 308;
        declare
          LOCATION : constant Str := Header (Answer, "Location");
        begin
          exit when LOCATION = "" or else Hop = MAX_REDIRECTS;
          Where := Destination_Of (Resolve (LOCATION, Where));
          if Answer.Status in 301 | 302 | 303 and then To_Str (Verb) /= "HEAD" then
            Verb    := To_Str_Unbound ("GET");
            Payload := NULL_STR_UNBOUND;
          end if;
        end;
      end loop;
      Clean_Up;
    exception
      when others =>
        Clean_Up;
        raise;
    end;

  procedure Get (Url : Str; Answer : in out Response; Headers : Str := ""; Using : Settings := DEFAULT_SETTINGS) is
    begin
      Send ("GET", Url, Answer, Headers => Headers, Using => Using);
    end;

  procedure Post (Url        : Str;
                  Content    : Str;
                  Answer     : in out Response;
                  Media_Type : Str      := "application/json";
                  Headers    : Str      := "";
                  Using      : Settings := DEFAULT_SETTINGS) is
    begin
      Send ("POST", Url, Answer, Content, Media_Type, Headers, Using);
    end;

  function Url_Encode (Text : Str) return Str is
    Result : Str (1..Text'Length * 3);
    Last   : Natural := 0;
    begin
      for Symbol of Text loop
        if Symbol in 'A'..'Z' | 'a'..'z' | '0'..'9' | '-' | '.' | '_' | '~' then
          Last          := Last + 1;
          Result (Last) := Symbol;
        else
          Result (Last + 1..Last + 3) := ('%', HEX (Char'Pos (Symbol) / 16 + 1), HEX (Char'Pos (Symbol) mod 16 + 1));
          Last                        := Last + 3;
        end if;
      end loop;
      return Result (1..Last);
    end;

end;
