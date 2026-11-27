with Unchecked_Conversion;
with System;
with Sparrow.Telemetry;

package body Sparrow.Valkey is

   package body Valkey_Protocol is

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

      function Number_Of (Text : Str) return Long
         is (declare
               NEGATIVE : constant Boolean := Text'Length > 0 and then Text (Text'First) = '-';
               NUMERALS : Str renames Text ((if NEGATIVE then Text'First + 1 else Text'First)..Text'Last);
             begin
               (if NUMERALS'Length not in 1..MAX_DIGITS or else (for some Symbol of NUMERALS => Symbol not in '0'..'9')
                then NO_NUMBER
                elsif NEGATIVE then -Value (NUMERALS)
                else Value (NUMERALS)));

      function Element_At (Data : Str; Position : Positive) return Element
         is (declare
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

      function Header (Count : Positive) return Str is ("*" & Sparrow.Image (Long (Count)) & CRLF);

      procedure Append_Argument (To : in out Buffer; Argument : Str) is
         begin
            Append (To, "$" & Sparrow.Image (Long (Argument'Length)) & CRLF);
            Append (To, Argument);
            Append (To, CRLF);
         end;

   end;

   use Sparrow.IO;
   use type Sparrow.Tls.Outcome;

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

   function Starts (Url, Prefix : Str) return Boolean
      is (Url'Length >= Prefix'Length and then Url (Url'First..Url'First + Prefix'Length - 1) = Prefix);

   function Decoded (Text : Str) return Str is
      Into  : Str (1..Text'Length);
      Last  : Natural;
      Valid : Boolean;
      begin
         Sparrow.Percent_Decode (Text, Into, Last, Valid);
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
            Result.Port := Port_Number (Whole (Host_Port (Port_From + 1..Host_Port'Last), MAX_PORT));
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
               IO.Send (IO.Descriptor (This.Socket), This.Output.Data (Sent_Bytes + 1..This.Output.Length), Count, Failure);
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
               IO.Receive (IO.Descriptor (This.Socket), This.Input.Data (This.Input.Length + 1..Capacity (This.Input)), Count, Failure);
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
      Addresses : IO.Address_List (1..MAX_ADDRESSES);
      Found     : Natural;
      Failure   : IO.Error;
      Result    : Tls.Outcome;
      Answer    : Reply;
      begin
         if Is_Connected (This) then Close (This); end if;
         This.Name := To_Str_Unbound ((if (for some Symbol of HOST => Symbol = ':') then "[" & HOST & "]" else HOST)
                                      & ":" & Sparrow.Image (Long (Where.Port)));
         IO.Resolve_All (HOST, Addresses, Found);
         if Found = 0 then
            raise Connection_Error with To_String ("valkey " & To_Str (This.Name) & ": the host name does not resolve");
         end if;
         for Address of Addresses (1..Found) loop
            IO.Connect (Address, Where.Port, IO.Descriptor (This.Socket), Failure,
                                Timeout => Sparrow.Milliseconds (Positive'Min (Where.Timeout, LONGEST_WAIT)));
            exit when This.Socket /= NO_SOCKET;
         end loop;
         if This.Socket = NO_SOCKET then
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
         if This.Socket /= NO_SOCKET then
            IO.Close (IO.Descriptor (This.Socket));
            This.Socket := NO_SOCKET;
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
         Add (This, Sparrow.Image (Argument));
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

   function Text (This : Connection; Answer : Reply) return Str
      is (Sparrow.Slice (This.Input.Data (1..This.Input.Length), Answer.Item.Text));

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

   function Unexpected (This : Connection; Answer : Reply) return String
      is (To_String ("valkey " & To_Str (This.Name) & ": an unexpected " & To_Str (Reply_Kind'Image (Answer.Kind)) & " reply"));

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

   -----------
   -- Pools --
   -----------

   protected body Lender is

      entry Borrow (Index : in out Positive) when Available > 0 is
         begin
            for Candidate in Lent'Range loop
               if not Lent (Candidate) then
                  Lent (Candidate) := True;
                  Available        := Available - 1;
                  Index            := Candidate;
                  return;
               end if;
            end loop;
            raise Program_Error;
         end;

      procedure Give_Back (Index : Positive) is
         begin
            Lent (Index) := False;
            Available    := Available + 1;
         end;

   end;

   function New_Pool (Where : Server; Size : Positive) return Pool_Access is
      RESULT : constant Pool_Access := new Pool (Size);
      begin
         RESULT.Where := Where;
         RESULT.Guard := new Lender (Size);
         return RESULT;
      end;

   procedure With_Connection (This   : not null Pool_Access;
                              Action : not null access procedure (Link : in out Connection)) is
      Index : Positive;
      begin
         This.Guard.Borrow (Index);
         declare
            Link : Connection renames This.Links (Index);
         begin
            if not Is_Connected (Link) then Connect (Link, This.Where); end if;
            begin
               Action (Link);
            exception when Connection_Error =>
               Connect (Link, This.Where);
               Action (Link);
            end;
         exception when others =>
            if Is_Connected (Link) and then Replies_Due (Link) > 0 then Close (Link); end if;
            This.Guard.Give_Back (Index);
            raise;
         end;
         This.Guard.Give_Back (Index);
      end;

   procedure Read_Replies (Link : in out Connection) is
      Answer  : Reply;
      Refused : Str_Unbound;
      begin
         while Replies_Due (Link) > 0 loop
            Read_Reply (Link, Answer);
            if Kind (Answer) = Error and then Length (Refused) = 0 then Refused := To_Str_Unbound (Text (Link, Answer)); end if;
         end loop;
         if Length (Refused) > 0 then raise Command_Error with To_String (To_Str (Refused)); end if;
      end;

   --------------
   -- Sessions --
   --------------

   DELETE_USER_SCRIPT : constant Str :=
     "local ids = redis.call('SMEMBERS', KEYS[1]) "
      & "for _, id in ipairs(ids) do redis.call('DEL', ARGV[1] .. id) end "
      & "redis.call('DEL', KEYS[1]) return #ids";

   type Valkey_Table is record
         Links  : Pool_Access;
         Prefix : Str_Unbound;
      end record;

   type Ptr_Valkey_Table is access Valkey_Table;

   function To_Table is new Unchecked_Conversion (System.Address, Ptr_Valkey_Table);

   function Session_Key (This : Valkey_Table; Id : Str)   return Str is (To_Str (This.Prefix) & "session:" & Id);
   function User_Key    (This : Valkey_Table; User : Str) return Str is (To_Str (This.Prefix) & "user:" & User);

   -----------
   -- Calls --
   -----------

   function Read (Context : System.Address; Id : Str) return Str is
      THIS   : Valkey_Table renames To_Table (Context).all;
      Result : Str_Unbound;
      procedure Action (Link : in out Connection) is begin Result := To_Str_Unbound (Get (Link, Session_Key (THIS, Id))); end;
      begin
         With_Connection (THIS.Links, Action'Access);
         return To_Str (Result);
      end;

   procedure Write (Context : System.Address; Id, User, Data : Str; Expires : Long) is
      THIS : Valkey_Table renames To_Table (Context).all;
      ENDS : constant Long := Long'Max (Expires, 1);
      procedure Expire_At (Link : in out Connection; Mode : Str) is
         begin
            Start (Link, "EXPIREAT"); Add (Link, User_Key (THIS, User)); Add (Link, ENDS); Add (Link, Mode);
         end;
      procedure Action (Link : in out Connection) is
         begin
            Start (Link, "SET"); Add (Link, Session_Key (THIS, Id)); Add (Link, Data); Add (Link, "EXAT"); Add (Link, ENDS);
            if User /= "" then
               Start (Link, "SADD"); Add (Link, User_Key (THIS, User)); Add (Link, Id);
               Expire_At (Link, "NX");
               Expire_At (Link, "GT");
            end if;
            Read_Replies (Link);
         end;
      begin
         With_Connection (THIS.Links, Action'Access);
      end;

   procedure Delete (Context : System.Address; Id : Str) is
      THIS : Valkey_Table renames To_Table (Context).all;
      procedure Action (Link : in out Connection) is begin Delete (Link, Session_Key (THIS, Id)); end;
      begin
         With_Connection (THIS.Links, Action'Access);
      end;

   procedure Delete_User (Context : System.Address; User : Str) is
      THIS : Valkey_Table renames To_Table (Context).all;
      procedure Action (Link : in out Connection) is
         begin
            Start (Link, "EVAL"); Add (Link, DELETE_USER_SCRIPT); Add (Link, 1);
            Add (Link, User_Key (THIS, User)); Add (Link, Session_Key (THIS, ""));
            Read_Replies (Link);
         end;
      begin
         With_Connection (THIS.Links, Action'Access);
      end;

   -----------
   -- Table --
   -----------

   function Sessions (Url         : Str;
                   Prefix      : Str      := "sparrow:";
                   Connections : Positive := 8;
                   Trust_File  : Str      := "") return Http.Session_Table_Access is
      STATE : constant Ptr_Valkey_Table :=
         new Valkey_Table'(Links  => New_Pool (Server_At (Url, Trust_File => Trust_File), Connections),
                           Prefix => To_Str_Unbound (Prefix));
      begin
         return new Http.Session_Table'(Context        => STATE.all'Address,
                                          On_Read        => Read'Access,
                                          On_Write       => Write'Access,
                                          On_Delete      => Delete'Access,
                                          On_Delete_User => Delete_User'Access);
      end;

   -------------
   -- Buckets --
   -------------

   WARNING_EVERY : constant Duration := 10.0;
   MAX_WAIT      : constant Long     := 86_400 * 365;
   TAKE_SCRIPT   : constant Str      :=
     "local rate = tonumber(ARGV[1]) local burst = tonumber(ARGV[2]) "
      & "local time = redis.call('TIME') local now = tonumber(time[1]) + tonumber(time[2]) / 1000000 "
      & "local saved = redis.call('HMGET', KEYS[1], 'tokens', 'updated') "
      & "local tokens = tonumber(saved[1]) "
      & "if tokens == nil then tokens = burst "
      & "else tokens = math.min(burst, tokens + rate * math.max(0, now - tonumber(saved[2]))) end "
      & "local allowed = 0 local wait = 0 "
      & "if tokens >= 1 then tokens = tokens - 1 allowed = 1 "
      & "else wait = math.max(1, math.ceil((1 - tokens) / rate)) end "
      & "redis.call('HSET', KEYS[1], 'tokens', tostring(tokens), 'updated', tostring(now)) "
      & "redis.call('PEXPIRE', KEYS[1], math.ceil((burst - tokens) / rate * 1000) + 1000) "
      & "return {allowed, wait}";

   type Valkey_Buckets is record
         Links  : Pool_Access;
         Prefix : Str_Unbound;
      end record;

   type Ptr_Valkey_Buckets is access Valkey_Buckets;

   function To_Buckets is new Unchecked_Conversion (System.Address, Ptr_Valkey_Buckets);

   --------------
   -- Warnings --
   --------------

   protected Warnings is
      procedure Due (Now : Duration; Log : in out Boolean; Skipped : in out Natural);
   private
      Warned : Boolean  := False;
      Last   : Duration := 0.0;
      Quiet  : Natural  := 0;
   end;

   protected body Warnings is

      procedure Due (Now : Duration; Log : in out Boolean; Skipped : in out Natural) is
         begin
            Log := not Warned or else Now - Last >= WARNING_EVERY;
            if Log then
               Warned  := True;
               Last    := Now;
               Skipped := Quiet;
               Quiet   := 0;
            else
               Skipped := 0;
               Quiet   := Quiet + 1;
            end if;
         end;

   end;

   procedure Warn (Problem : Exception_Occurrence) is
      Log     : Boolean;
      Skipped : Natural;
      begin
         Warnings.Due (Sparrow.Monotonic, Log, Skipped);
         if not Log then return; end if;
         Telemetry.Warning ("rate limit not checked, request let through: " & To_Str (Exception_Message (Problem))
                       & (if Skipped > 0 then " (and " & Image (Long (Skipped)) & " more since the last warning)" else ""));
      end;

   ----------
   -- Take --
   ----------

   procedure Take (Context     : System.Address;
                   Key         : Str;
                   Rate        : Long_Float;
                   Burst       : Positive;
                   Allowed     : in out Boolean;
                   Retry_After : in out Natural) is
      THIS : Valkey_Buckets renames To_Buckets (Context).all;
      procedure Action (Link : in out Connection) is
         Answer : Reply;
         begin
            Start (Link, "EVAL"); Add (Link, TAKE_SCRIPT); Add (Link, 1); Add (Link, To_Str (THIS.Prefix) & Key);
            Add (Link, To_Str (Long_Float'Image (Rate))); Add (Link, Long (Burst));
            Read_Reply (Link, Answer);
            if Kind (Answer) = Error then raise Command_Error with To_String (Text (Link, Answer)); end if;
            if Kind (Answer) /= List or else Count (Answer) /= 2
               or else Kind (Item (Link, Answer, 1)) /= Number or else Kind (Item (Link, Answer, 2)) /= Number
            then
               raise Command_Error with "an unexpected reply to the rate limit script";
            end if;
            Allowed     := Number (Item (Link, Answer, 1)) = 1;
            Retry_After := Natural (Long'Min (Number (Item (Link, Answer, 2)), MAX_WAIT));
         end;
      begin
         Allowed     := True;
         Retry_After := 0;
         With_Connection (THIS.Links, Action'Access);
      exception when Problem : Connection_Error | Command_Error =>
         Warn (Problem);
         Allowed     := True;
         Retry_After := 0;
      end;

   function Buckets (Url         : Str;
                     Name        : Str;
                     Prefix      : Str      := "sparrow:";
                     Connections : Positive := 4;
                     Trust_File  : Str      := "") return Http.Bucket_Store_Access is
      STATE : constant Ptr_Valkey_Buckets :=
         new Valkey_Buckets'(Links  => New_Pool (Server_At (Url, Trust_File => Trust_File), Connections),
                             Prefix => To_Str_Unbound (Prefix & "limit:" & Name & ":"));
      begin
         return new Http.Bucket_Store'(Context => STATE.all'Address, On_Take => Take'Access);
      end;

end;
