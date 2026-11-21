with Sparrow.Encoding;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package body Sparrow.Valkey is

  use Sparrow.Buffers;
  use Sparrow.IO;
  use type Sparrow.Tls.Outcome;
  use type IO.Sockets.Port_Number;
  use type Valkey_Protocol.Element_Kind;
  use type Valkey_Protocol.Scan_Outcome;

  READ_CHUNK      : constant := 16_384;
  DROP_TAKEN_AT   : constant := 65_536;
  MAX_ADDRESSES   : constant := 8;
  MAX_PORT        : constant := 65_535;
  MAX_DATABASE    : constant := 65_535;
  MAX_DIGITS      : constant := 5;
  MAX_HOST        : constant := 255;
  LONGEST_WAIT    : constant := 3_600_000;
  INCREMENT_QUEUE : constant := 3;

  ------------
  -- Server --
  ------------

  function Starts (Url, Prefix : Str) return Boolean is
    (Url'Length >= Prefix'Length and then Url (Url'First..Url'First + Prefix'Length - 1) = Prefix);

  function Decoded (Text : Str) return Str is
    Into  : Str (1..Text'Length);
    Last  : Natural;
    Valid : Boolean;
    begin
      Encoding.Percent_Decode (Text, Into, Last, Valid);
      if not Valid then raise Constraint_Error with "a broken %-escape in the server URL"; end if;
      return Into (1..Last);
    end;

  function Whole (Text : Str; Limit : Natural) return Natural is
    Value : Natural := 0;
    begin
      if Text'Length not in 1..MAX_DIGITS or else (for some Digit of Text => Digit not in '0'..'9') then
        raise Constraint_Error with "a bad number in the server URL";
      end if;
      for Digit of Text loop Value := Value * 10 + Char'Pos (Digit) - Char'Pos ('0'); end loop;
      if Value > Limit then raise Constraint_Error with "a number out of range in the server URL"; end if;
      return Value;
    end;

  procedure Take_Credentials (Result : in out Server; Credentials : Str) is
    begin
      for I in Credentials'Range loop
        if Credentials (I) = ':' then
          Result.User     := To_Str_Unbound (Decoded (Credentials (Credentials'First..I - 1)));
          Result.Password := To_Str_Unbound (Decoded (Credentials (I + 1..Credentials'Last)));
          return;
        end if;
      end loop;
      Result.User := To_Str_Unbound (Decoded (Credentials));
    end;

  procedure Take_Host_Port (Result : in out Server; Host_Port : Str) is
    Port_From : Natural := 0;
    begin
      if Host_Port'Length > 0 and then Host_Port (Host_Port'First) = '[' then
        for I in Host_Port'Range loop
          if Host_Port (I) = ']' then
            Result.Host := To_Str_Unbound (Host_Port (Host_Port'First + 1..I - 1));
            if I < Host_Port'Last then
              if Host_Port (I + 1) /= ':' then raise Constraint_Error with "a bad host in the server URL"; end if;
              Port_From := I + 1;
            end if;
            exit;
          end if;
        end loop;
        if Length (Result.Host) = 0 then raise Constraint_Error with "a bad host in the server URL"; end if;
      else
        for I in reverse Host_Port'Range loop
          if Host_Port (I) = ':' then
            Port_From := I;
            exit;
          end if;
        end loop;
        Result.Host := To_Str_Unbound (Host_Port (Host_Port'First..(if Port_From = 0 then Host_Port'Last else Port_From - 1)));
      end if;
      if Port_From /= 0 then
        Result.Port := IO.Sockets.Port_Number (Whole (Host_Port (Port_From + 1..Host_Port'Last), MAX_PORT));
      end if;
    end;

  function Server_At (Url : Str; Trust_File : Str := ""; Timeout : Positive := 5_000) return Server is
    Result : Server  := (Trust_File => To_Str_Unbound (Trust_File), Timeout => Timeout, others => <>);
    First  : Positive;
    Last   : Natural := Url'Last;
    begin
      if Starts (Url, "valkey://") or else Starts (Url, "redis://") then
        First := Url'First + (if Starts (Url, "valkey://") then 9 else 8);
      elsif Starts (Url, "valkeys://") or else Starts (Url, "rediss://") then
        First          := Url'First + (if Starts (Url, "valkeys://") then 10 else 9);
        Result.Use_Tls := True;
      else
        raise Constraint_Error with "a server URL starts with valkey:// or valkeys://";
      end if;
      for I in First..Url'Last loop
        if Url (I) = '/' then
          if I < Url'Last then Result.Database := Whole (Url (I + 1..Url'Last), MAX_DATABASE); end if;
          Last := I - 1;
          exit;
        end if;
      end loop;
      for I in reverse First..Last loop
        if Url (I) = '@' then
          Take_Credentials (Result, Url (First..I - 1));
          First := I + 1;
          exit;
        end if;
      end loop;
      Take_Host_Port (Result, Url (First..Last));
      if Length (Result.Host) not in 1..MAX_HOST or else Result.Port = 0 then
        raise Constraint_Error with "a bad host or port in the server URL";
      end if;
      return Result;
    end;

  -------------
  -- Traffic --
  -------------

  procedure Fail (This : in out Connection; Message : Str) is
    NAME : constant Str := To_Str (This.Name);
    begin
      Close (This);
      raise Connection_Error with To_String ("valkey " & NAME & ": " & Message);
    end;

  procedure Fail (This : in out Connection; Timed_Out : Boolean; Timeout_Message, Failure : Str) is
    begin
      Fail (This, (if Timed_Out then Timeout_Message else Failure));
    end;

  procedure Send_Output (This : in out Connection) is
    Sent_Bytes : Natural := 0;
    Moved      : Natural := 0;
    Count      : Integer := 0;
    Result     : Tls.Outcome;
    Failure    : IO.Error;
    begin
      while Sent_Bytes < This.Output.Length loop
        if This.Use_Tls then
          Tls.Send (This.Session, This.Output.Data (Sent_Bytes + 1..This.Output.Length), Moved, Result);
          if Result /= Tls.Done then
            Fail (This, Result in Tls.Want_Read | Tls.Want_Write,
                  "timed out sending",
                  "sending failed: " & Tls.Last_Failure (This.Session));
          end if;
          Count := Moved;
        else
          IO.Sockets.Send (This.Socket, This.Output.Data (Sent_Bytes + 1..This.Output.Length), Count, Failure);
          if Count < 0 and then Failure.Kind /= Interrupted then
            Fail (This, Failure.Kind in Would_Block | Timed_Out, "timed out sending", "sending failed: " & Message (Failure));
          end if;
        end if;
        Sent_Bytes := Sent_Bytes + Integer'Max (Count, 0);
      end loop;
      Clear (This.Output);
    end;

  procedure Receive_More (This : in out Connection) is
    WAITING : constant Str := "timed out waiting for a reply";
    CLOSED  : constant Str := "the server closed the connection";
    Moved   : Natural := 0;
    Count   : Integer := 0;
    Result  : Tls.Outcome;
    Failure : IO.Error;
    begin
      Reserve (This.Input, Natural'Max (READ_CHUNK, This.Input.Length - This.Taken));
      if Capacity (This.Input) = This.Input.Length then Fail (This, "a reply too large to hold"); end if;
      loop
        if This.Use_Tls then
          Tls.Receive (This.Session, This.Input.Data (This.Input.Length + 1..Capacity (This.Input)), Moved, Result);
          case Result is
            when Tls.Done                      =>
              Extend (This.Input, Moved);
              return;
            when Tls.Want_Read | Tls.Want_Write => Fail (This, WAITING);
            when Tls.Closed                     => Fail (This, CLOSED);
            when Tls.Failed                     => Fail (This, "receiving failed: " & Tls.Last_Failure (This.Session));
          end case;
        else
          IO.Sockets.Receive (This.Socket, This.Input.Data (This.Input.Length + 1..Capacity (This.Input)), Count, Failure);
          if Count > 0 then
            Extend (This.Input, Count);
            return;
          elsif Count = 0 then
            Fail (This, CLOSED);
          elsif Failure.Kind /= Interrupted then
            Fail (This, Failure.Kind in Would_Block | Timed_Out, WAITING, "receiving failed: " & Message (Failure));
          end if;
        end if;
      end loop;
    end;

  ----------------
  -- Connection --
  ----------------

  procedure Connect (This : in out Connection; Where : Server) is
    HOST      : constant Str := To_Str (Where.Host);
    Addresses : IO.Sockets.Address_List (1..MAX_ADDRESSES);
    Found     : Natural;
    Failure   : IO.Error;
    Result    : Tls.Outcome;
    Answer    : Reply;
    begin
      if Is_Connected (This) then Close (This); end if;
      This.Name := To_Str_Unbound ((if (for some Symbol of HOST => Symbol = ':') then "[" & HOST & "]" else HOST)
                                   & ":" & Encoding.Decimal_Image (Long (Where.Port)));
      IO.Sockets.Resolve_All (HOST, Addresses, Found);
      if Found = 0 then
        raise Connection_Error with To_String ("valkey " & To_Str (This.Name) & ": the host name does not resolve");
      end if;
      for Address of Addresses (1..Found) loop
        IO.Sockets.Connect (Address, Where.Port, This.Socket, Failure,
                            Timeout => Times.Milliseconds (Positive'Min (Where.Timeout, LONGEST_WAIT)));
        exit when This.Socket /= NO_DESCRIPTOR;
      end loop;
      if This.Socket = NO_DESCRIPTOR then
        raise Connection_Error with To_String ("valkey " & To_Str (This.Name) & ": " & Message (Failure));
      end if;
      This.Use_Tls := Where.Use_Tls;
      if Where.Use_Tls then
        Tls.Open_Client (This.Context, Trust_File => To_Str (Where.Trust_File));
        if not Tls.Is_Open (This.Context) then Fail (This, "TLS: " & Tls.Last_Failure (This.Context)); end if;
        Tls.Start_Client (This.Session, This.Context, Tls.Socket_Handle (This.Socket), HOST);
        Tls.Handshake (This.Session, Result);
        if Result /= Tls.Done then
          Fail (This, Result in Tls.Want_Read | Tls.Want_Write,
                "timed out in the TLS handshake",
                "TLS: " & Tls.Last_Failure (This.Session));
        end if;
      end if;
      if Length (Where.Password) > 0 then
        Start (This, "AUTH");
        if Length (Where.User) > 0 then Add (This, To_Str (Where.User)); end if;
        Add (This, To_Str (Where.Password));
      end if;
      if Where.Database /= 0 then
        Start (This, "SELECT");
        Add (This, Long (Where.Database));
      end if;
      if Replies_Due (This) = 0 then Start (This, "PING"); end if;
      while Replies_Due (This) > 0 loop
        Read_Reply (This, Answer);
        if Answer.Kind = Error then Fail (This, Text (This, Answer)); end if;
      end loop;
    end;

  procedure Close (This : in out Connection) is
    Ignored : Tls.Outcome;
    begin
      if Tls.Is_Active (This.Session) then
        Tls.Shut_Down (This.Session, Ignored);
        Tls.Free (This.Session);
      end if;
      if Tls.Is_Open (This.Context) then Tls.Close (This.Context); end if;
      if This.Socket /= NO_DESCRIPTOR then
        IO.Close (This.Socket);
        This.Socket := NO_DESCRIPTOR;
      end if;
      Clear (This.Output);
      Clear (This.Arguments);
      Clear (This.Input);
      This.Argument_Sum := 0;
      This.Building     := False;
      This.Sent         := 0;
      This.Taken        := 0;
    end;

  procedure Finalize (This : in out Connection) is
    begin
      Close (This);
      Free (This.Output);
      Free (This.Arguments);
      Free (This.Input);
    end;

  ------------------
  -- Any Commands --
  ------------------

  procedure End_Command (This : in out Connection) is
    begin
      if This.Building then
        Append (This.Output, Valkey_Protocol.Header (This.Argument_Sum));
        Append (This.Output, Content (This.Arguments));
        Clear (This.Arguments);
        This.Building     := False;
        This.Argument_Sum := 0;
        This.Sent         := This.Sent + 1;
      end if;
    end;

  procedure Start (This : in out Connection; Name : Str) is
    begin
      End_Command (This);
      This.Building := True;
      Add (This, Name);
    end;

  procedure Add (This : in out Connection; Argument : Str) is
    begin
      if not This.Building then raise Program_Error with "Add before Start"; end if;
      Valkey_Protocol.Append_Argument (This.Arguments, Argument);
      This.Argument_Sum := This.Argument_Sum + 1;
    end;

  procedure Add (This : in out Connection; Argument : Long) is
    begin
      Add (This, Encoding.Decimal_Image (Argument));
    end;

  procedure Flush (This : in out Connection) is
    begin
      End_Command (This);
      if This.Output.Overflowed or else This.Arguments.Overflowed then Fail (This, "commands too large to send"); end if;
      if This.Output.Length > 0 then Send_Output (This); end if;
    end;

  function Reply_At (This : Connection; Position : Positive) return Reply is
    ITEM : constant Valkey_Protocol.Element := Valkey_Protocol.Element_At (This.Input.Data (1..This.Input.Length), Position);
    begin
      return (Kind => (case ITEM.Kind is
                         when Valkey_Protocol.Simple_Text  => Status,
                         when Valkey_Protocol.Error_Text   => Error,
                         when Valkey_Protocol.Whole_Number => Number,
                         when Valkey_Protocol.Bulk_Text    => Text,
                         when Valkey_Protocol.List         => List,
                         when others                       => Nil),
              Item => ITEM);
    end;

  procedure Read_Reply (This : in out Connection; Answer : in out Reply) is
    begin
      Flush (This);
      if This.Taken = This.Input.Length then
        Clear (This.Input);
        This.Taken := 0;
      elsif This.Taken >= DROP_TAKEN_AT then
        Consume (This.Input, This.Taken);
        This.Taken := 0;
      end if;
      Reserve (This.Input, READ_CHUNK);
      loop
        declare
          FOUND : constant Valkey_Protocol.Scan_Result :=
            Valkey_Protocol.Scan (This.Input.Data (This.Taken + 1..This.Input.Length));
        begin
          case FOUND.Outcome is
            when Valkey_Protocol.Complete =>
              Answer     := Reply_At (This, This.Taken + 1);
              This.Taken := This.Taken + FOUND.Length;
              This.Sent  := This.Sent - 1;
              return;
            when Valkey_Protocol.Refused =>
              Fail (This, "a malformed reply");
            when Valkey_Protocol.Waiting =>
              Receive_More (This);
          end case;
        end;
      end loop;
    end;

  function Text (This : Connection; Answer : Reply) return Str is
    (Encoding.Slice (This.Input.Data (1..This.Input.Length), Answer.Item.Text));

  function Item (This : Connection; Answer : Reply; Index : Positive) return Reply is
    DATA     : Str renames This.Input.Data (1..This.Input.Length);
    Position : Positive := Answer.Item.Next;
    begin
      for Skipped in 1..Index - 1 loop
        Position := Position + Valkey_Protocol.Scan (DATA (Position..DATA'Last)).Length;
      end loop;
      return Reply_At (This, Position);
    end;

  --------------
  -- Commands --
  --------------

  function Unexpected (This : Connection; Answer : Reply) return String is
    (To_String ("valkey " & To_Str (This.Name) & ": an unexpected " & To_Str (Reply_Kind'Image (Answer.Kind)) & " reply"));

  procedure Run (This : in out Connection; Answer : in out Reply) is
    begin
      Read_Reply (This, Answer);
      if Answer.Kind = Error then raise Command_Error with To_String (Text (This, Answer)); end if;
    end;

  procedure Start (This : in out Connection; Name, Key : Str) is
    begin
      Start (This, Name);
      Add (This, Key);
    end;

  procedure Add_Lifetime (This : in out Connection; Lifetime : Natural) is
    begin
      if Lifetime > 0 then
        Add (This, "EX");
        Add (This, Long (Lifetime));
      end if;
    end;

  function Number_Of (This : in out Connection) return Long is
    Answer : Reply;
    begin
      Run (This, Answer);
      if Answer.Kind /= Number then raise Command_Error with Unexpected (This, Answer); end if;
      return Answer.Item.Number;
    end;

  function Get (This : in out Connection; Key : Str; Default : Str := "") return Str is
    Answer : Reply;
    begin
      Start (This, "GET", Key);
      Run (This, Answer);
      case Answer.Kind is
        when Text   => return Text (This, Answer);
        when Nil    => return Default;
        when others => raise Command_Error with Unexpected (This, Answer);
      end case;
    end;

  procedure Set (This : in out Connection; Key : Str; Value : Str; Lifetime : Natural := 0) is
    Answer : Reply;
    begin
      Start (This, "SET", Key);
      Add (This, Value);
      Add_Lifetime (This, Lifetime);
      Run (This, Answer);
    end;

  procedure Delete (This : in out Connection; Key : Str) is
    Answer : Reply;
    begin
      Start (This, "DEL", Key);
      Run (This, Answer);
    end;

  function Exists (This : in out Connection; Key : Str) return Boolean is
    begin
      Start (This, "EXISTS", Key);
      return Number_Of (This) > 0;
    end;

  function Increment (This : in out Connection; Key : Str; By : Long := 1) return Long is
    begin
      Start (This, "INCRBY", Key);
      Add (This, By);
      return Number_Of (This);
    end;

  function Increment (This : in out Connection; Key : Str; By : Long := 1; Lifetime : Positive) return Long is
    Answer : Reply;
    begin
      Start (This, "MULTI");
      Start (This, "INCRBY", Key);
      Add (This, By);
      Start (This, "EXPIRE", Key);
      Add (This, Long (Lifetime));
      Add (This, "NX");
      Start (This, "EXEC");
      for Queued in 1..INCREMENT_QUEUE loop Read_Reply (This, Answer); end loop;
      Run (This, Answer);
      if Answer.Kind /= List or else Count (Answer) /= 2 then raise Command_Error with Unexpected (This, Answer); end if;
      declare
        SUM : constant Reply := Item (This, Answer, 1);
      begin
        case SUM.Kind is
          when Number => return SUM.Item.Number;
          when Error  => raise Command_Error with To_String (Text (This, SUM));
          when others => raise Command_Error with Unexpected (This, SUM);
        end case;
      end;
    end;

  function Set_If_Absent (This : in out Connection; Key : Str; Value : Str; Lifetime : Natural := 0) return Boolean is
    Answer : Reply;
    begin
      Start (This, "SET", Key);
      Add (This, Value);
      Add (This, "NX");
      Add_Lifetime (This, Lifetime);
      Run (This, Answer);
      return Answer.Kind = Status;
    end;

  function Expire (This : in out Connection; Key : Str; Lifetime : Positive) return Boolean is
    begin
      Start (This, "EXPIRE", Key);
      Add (This, Long (Lifetime));
      return Number_Of (This) = 1;
    end;

end;
