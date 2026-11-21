with Interfaces; use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Http_2 is

  use type Hpack.Outcome;

  CRLF : constant Str := CR & LF;

  DATA_FRAME          : constant := 0;
  HEADERS_FRAME       : constant := 1;
  PRIORITY_FRAME      : constant := 2;
  RESET_FRAME         : constant := 3;
  SETTINGS_FRAME      : constant := 4;
  PUSH_PROMISE_FRAME  : constant := 5;
  PING_FRAME          : constant := 6;
  GOAWAY_FRAME        : constant := 7;
  WINDOW_UPDATE_FRAME : constant := 8;
  CONTINUATION_FRAME  : constant := 9;

  END_STREAM_FLAG  : constant := 16#01#;
  ACK_FLAG         : constant := 16#01#;
  END_HEADERS_FLAG : constant := 16#04#;
  PADDED_FLAG      : constant := 16#08#;
  PRIORITY_FLAG    : constant := 16#20#;

  type Error_Code is new Unsigned_32;
  NO_ERROR            : constant Error_Code := 16#0#;
  PROTOCOL_ERROR      : constant Error_Code := 16#1#;
  FLOW_CONTROL_ERROR  : constant Error_Code := 16#3#;
  STREAM_CLOSED       : constant Error_Code := 16#5#;
  FRAME_SIZE_ERROR    : constant Error_Code := 16#6#;
  REFUSED_STREAM      : constant Error_Code := 16#7#;
  COMPRESSION_ERROR   : constant Error_Code := 16#9#;
  ENHANCE_YOUR_CALM   : constant Error_Code := 16#B#;

  SETTINGS_ENABLE_PUSH            : constant := 2;
  SETTINGS_MAX_CONCURRENT_STREAMS : constant := 3;
  SETTINGS_INITIAL_WINDOW_SIZE    : constant := 4;
  SETTINGS_MAX_FRAME_SIZE         : constant := 5;
  SETTINGS_MAX_HEADER_LIST_SIZE   : constant := 6;

  STREAM_WINDOW  : constant := 262_144;
  DEFAULT_WINDOW : constant := 65_535;

  MAX_RESETS_PER_SECOND : constant := 200;

  type Byte is mod 256;

  function Byte_At (Text : Str; Position : Positive) return Byte is (Char'Pos (Text (Position)));

  function Number_At (Text : Str; Position : Positive) return Unsigned_32 is
    (Shift_Left (Unsigned_32 (Byte_At (Text, Position)) and 16#7F#, 24)
       or Shift_Left (Unsigned_32 (Byte_At (Text, Position + 1)), 16)
       or Shift_Left (Unsigned_32 (Byte_At (Text, Position + 2)), 8)
       or Unsigned_32 (Byte_At (Text, Position + 3)));

  --------------------
  -- Writing Frames --
  --------------------

  procedure Append_Frame_Head (Output : in out Buffer; Length : Natural; Kind : Byte; Flags : Byte; Stream : Stream_Id) is
    begin
      Append (Output, Char'Val (Length / 2 ** 16));
      Append (Output, Char'Val (Length / 2 ** 8 mod 256));
      Append (Output, Char'Val (Length mod 256));
      Append (Output, Char'Val (Kind));
      Append (Output, Char'Val (Flags));
      Append_Big_Endian (Output, Unsigned_32 (Stream));
    end;

  procedure Append_Reset (Output : in out Buffer; Stream : Stream_Id; Code : Error_Code) is
    begin
      Append_Frame_Head (Output, 4, RESET_FRAME, 0, Stream);
      Append_Big_Endian (Output, Unsigned_32 (Code));
    end;

  procedure Append_Window_Update (Output : in out Buffer; Stream : Stream_Id; Increment : Positive) is
    begin
      Append_Frame_Head (Output, 4, WINDOW_UPDATE_FRAME, 0, Stream);
      Append_Big_Endian (Output, Unsigned_32 (Increment));
    end;

  procedure Append_Goaway (Output : in out Buffer; Last_Stream : Stream_Id; Code : Error_Code) is
    begin
      Append_Frame_Head (Output, 8, GOAWAY_FRAME, 0, 0);
      Append_Big_Endian (Output, Unsigned_32 (Last_Stream));
      Append_Big_Endian (Output, Unsigned_32 (Code));
    end;

  ----------------------
  -- Lanes And Events --
  ----------------------

  procedure Push_Event (This : in out Session; Item : Event; Output : in out Buffer);

  procedure Fail (This : in out Session; Code : Error_Code; Output : in out Buffer) is
    begin
      if not This.Failed then
        Append_Goaway (Output, This.Last_Client_Stream, Code);
      end if;
      This.Failed := True;
    end;

  procedure Push_Event (This : in out Session; Item : Event; Output : in out Buffer) is
    begin
      if This.Event_Count = MAX_EVENTS then
        Fail (This, ENHANCE_YOUR_CALM, Output);
        return;
      end if;
      This.Events (This.First_Event + Event_Position'Mod (This.Event_Count)) := Item;
      This.Event_Count := This.Event_Count + 1;
    end;

  procedure Report (This : in out Session; Kind : Event_Kind; Place : Lane; Output : in out Buffer) is
    begin
      Push_Event (This, (Kind => Kind, Place => Place, Stream => This.Streams (Place).Id, Status => OK), Output);
    end;

  function Find (This : Session; Stream : Stream_Id) return Natural is
    begin
      if Stream = 0 then
        return 0;
      end if;
      for Place in Lane loop
        if This.Streams (Place).Id = Stream then
          return Place;
        end if;
      end loop;
      return 0;
    end;

  function Place_Of (This : Session; Stream : Stream_Id) return Natural is (Find (This, Stream));

  function Holds (This : Session; Place : Lane; Stream : Stream_Id) return Boolean is
    (Stream /= 0 and then This.Streams (Place).Id = Stream);

  procedure Close_Lane (This : in out Session; Place : Lane; Notify : Boolean; Output : in out Buffer) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      if Item.Id = 0 then
        return;
      end if;
      if Notify and then Item.Reported then
        Report (This, Stream_Reset, Place, Output);
      end if;
      Free (Item.Head);
      Free (Item.Content);
      Free (Item.Output);
      Item := (others => <>);
      if This.Open_Count > 0 then
        This.Open_Count := This.Open_Count - 1;
      end if;
    end;

  procedure Reset_Stream (This : in out Session; Stream : Stream_Id; Code : Error_Code; Output : in out Buffer) is
    PLACE : constant Natural := Find (This, Stream);
    begin
      Append_Reset (Output, Stream, Code);
      if PLACE /= 0 then
        Close_Lane (This, PLACE, Notify => True, Output => Output);
      end if;
    end;

  procedure Response_Done (This : in out Session; Place : Lane; Output : in out Buffer) is
    begin
      This.Streams (Place).Sending := False;
      if This.Streams (Place).Receiving then
        Append_Reset (Output, This.Streams (Place).Id, NO_ERROR);
      end if;
      Close_Lane (This, Place, Notify => False, Output => Output);
    end;

  procedure Refuse (This : in out Session; Place : Lane; Status : Status_Code; Output : in out Buffer) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      Item.Discarding := True;
      Item.Reported   := True;
      Free (Item.Content);
      Push_Event (This, (Kind => Refused, Place => Place, Stream => Item.Id, Status => Status), Output);
    end;

  procedure Credit_Stream (This : in out Session; Place : Lane; Count : Natural; Output : in out Buffer) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      if Count > 0 and then Item.Receiving
        and then Item.Receive_Window <= LARGEST_WINDOW - Long (Count)
      then
        Item.Receive_Window := Item.Receive_Window + Long (Count);
        Append_Window_Update (Output, Item.Id, Count);
      end if;
    end;

  procedure End_Request (This : in out Session; Place : Lane; Output : in out Buffer) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      Item.Receiving := False;
      if Item.Declared_Length >= 0 and then Item.Declared_Length /= Item.Received_Total then
        Reset_Stream (This, Item.Id, PROTOCOL_ERROR, Output);
        return;
      end if;
      if Item.Discarding then
        if not Item.Sending then
          Close_Lane (This, Place, Notify => False, Output => Output);
        end if;
        return;
      end if;
      case Item.Handling is
        when Buffered  => Report (This, Request_Ready, Place, Output);
        when Streamed  => Report (This, Body_Ready, Place, Output);
        when Undecided => null;
      end case;
    end;

  -------------------
  -- Request Heads --
  -------------------

  function Is_Name_Character (Item : Char) return Boolean is
    (Item in 'a'..'z' | '0'..'9' | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~');

  function Is_Connection_Specific (Name : Str) return Boolean is
    (Name = "connection"
       or else Name = "keep-alive"
       or else Name = "proxy-connection"
       or else Name = "transfer-encoding"
       or else Name = "upgrade");

  function Is_Clean_Value (Value : Str) return Boolean is
    ((for all Item of Value => Item not in NUL | CR | LF)
       and then (Value'Length = 0 or else (Value (Value'First) not in ' ' | HT and then Value (Value'Last) not in ' ' | HT)));

  procedure Build_Head (This      : in out Session;
                        Place     : Lane;
                        Text      : Str;
                        Fields    : Hpack.Field_Array;
                        Count     : Natural;
                        Valid     : in out Boolean;
                        Too_Large : in out Boolean) is
    Item          : Stream_Record renames This.Streams (Place);
    Method_First  : Positive := 1;
    Method_Last   : Natural := 0;
    Path_First    : Positive := 1;
    Path_Last     : Natural := 0;
    Host_First    : Positive := 1;
    Host_Last     : Natural := 0;
    Has_Method    : Boolean := False;
    Has_Scheme    : Boolean := False;
    Has_Path      : Boolean := False;
    Has_Authority : Boolean := False;
    Has_Host      : Boolean := False;
    Regular_Seen  : Boolean := False;
    Lines         : Held_Buffer;
    Cookies       : Held_Buffer;
    Line_Count    : Natural := 0;
    Rejected      : Boolean := False;
    begin
      Valid     := False;
      Too_Large := False;
      for Index in 1..Count loop
        declare
          NAME  : constant Str := Text (Fields (Index).Name_First..Fields (Index).Name_Last);
          VALUE : constant Str := Text (Fields (Index).Value_First..Fields (Index).Value_Last);
        begin
          if NAME'Length = 0 or else not Is_Clean_Value (VALUE) then
            Rejected := True;
            exit;
          end if;
          if NAME (NAME'First) = ':' then
            if Regular_Seen then
              Rejected := True;
              exit;
            end if;
            if NAME = ":method" and then not Has_Method and then VALUE'Length > 0 then
              Has_Method   := True;
              Method_First := Fields (Index).Value_First;
              Method_Last  := Fields (Index).Value_Last;
            elsif NAME = ":scheme" and then not Has_Scheme then
              Has_Scheme := True;
            elsif NAME = ":path" and then not Has_Path and then VALUE'Length > 0 then
              Has_Path   := True;
              Path_First := Fields (Index).Value_First;
              Path_Last  := Fields (Index).Value_Last;
            elsif NAME = ":authority" and then not Has_Authority then
              Has_Authority := True;
              Host_First    := Fields (Index).Value_First;
              Host_Last     := Fields (Index).Value_Last;
            else
              Rejected := True;
              exit;
            end if;
          else
            Regular_Seen := True;
            if not (for all Symbol of Name => Is_Name_Character (Symbol))
              or else Is_Connection_Specific (NAME)
              or else (NAME = "te" and then VALUE /= "trailers")
            then
              Rejected := True;
              exit;
            end if;
            if NAME = "host" then
              if Has_Host or else (Has_Authority and then VALUE /= Text (Host_First..Host_Last)) then
                Rejected := True;
                exit;
              end if;
              Has_Host := True;
              if not Has_Authority then
                Host_First := Fields (Index).Value_First;
                Host_Last  := Fields (Index).Value_Last;
              end if;
            elsif NAME = "cookie" then
              if Cookies.Length > 0 then
                Append (Cookies, "; ");
              end if;
              Append (Cookies, VALUE);
            elsif NAME = "content-length" then
              declare
                Length : Long := 0;
              begin
                if VALUE'Length = 0 or else VALUE'Length > 18
                  or else not (for all Symbol of Value => Symbol in '0'..'9')
                  or else Item.Declared_Length >= 0
                then
                  Rejected := True;
                  exit;
                end if;
                for Symbol of VALUE loop
                  Length := Length * 10 + Long (Char'Pos (Symbol) - Char'Pos ('0'));
                  exit when Length >= 10 ** 17;
                end loop;
                Item.Declared_Length := Length;
              end;
              Line_Count := Line_Count + 1;
              Append (Lines, NAME & ": " & VALUE & CRLF);
            else
              Line_Count := Line_Count + 1;
              Append (Lines, NAME & ": " & VALUE & CRLF);
            end if;
          end if;
        end;
      end loop;

      if Rejected or else not (Has_Method and then Has_Scheme and then Has_Path) then
        Free (Lines);
        Free (Cookies);
        return;
      end if;
      Valid := True;

      Clear (Item.Head);
      Append (Item.Head, Text (Method_First..Method_Last));
      Append (Item.Head, ' ');
      Append (Item.Head, Text (Path_First..Path_Last));
      Append (Item.Head, " HTTP/1.1" & CRLF);
      if Host_Last >= Host_First then
        Append (Item.Head, "Host: ");
        Append (Item.Head, Text (Host_First..Host_Last));
        Append (Item.Head, CRLF);
      end if;
      Append (Item.Head, Content (Lines));
      if Cookies.Length > 0 then
        Line_Count := Line_Count + 1;
        Append (Item.Head, "Cookie: ");
        Append (Item.Head, Content (Cookies));
        Append (Item.Head, CRLF);
      end if;
      Free (Lines);
      Free (Cookies);
      Too_Large := Item.Head.Overflowed
                   or else Item.Head.Length > This.Limits.Max_Head_Length
                   or else Line_Count >= Parser.MAX_HEADERS;
    end;

  procedure Finish_Block (This : in out Session; Output : in out Buffer) is
    STREAM  : constant Stream_Id := This.Block_Stream;
    PLACE   : constant Natural := Find (This, STREAM);
    ROOM    : constant Positive := 2 * Positive'Min (This.Limits.Max_Head_Length, 2 ** 24);
    Text    : Str (1..ROOM);
    Fields  : Hpack.Field_Array (1..256);
    Count   : Natural;
    Last    : Natural;
    Result  : Hpack.Outcome;
    Ignored : Boolean := False;
    begin
      This.Block_Stream := 0;
      if This.Block_Ignored then
        Ignored := True;
        This.Block_Ignored := False;
      end if;
      declare
        LENGTH : constant Natural := This.Block.Length;
        BLOCK  : constant Str (1..LENGTH) := Content (This.Block);
      begin
        Hpack.Decode (This.Decoder, BLOCK, Text, Last, Fields, Count, Result);
      end;
      if Capacity (This.Block) > 65_536 then
        Free (This.Block);
      else
        Clear (This.Block);
      end if;
      if Result /= Hpack.Decoded then
        Fail (This, (if Result = Hpack.Malformed then COMPRESSION_ERROR else ENHANCE_YOUR_CALM), Output);
        return;
      end if;

      if PLACE = 0 or else Ignored then
        return;
      end if;

      if This.Block_Is_Trailer then
        for Index in 1..Count loop
          if Fields (Index).Name_Last >= Fields (Index).Name_First
            and then Text (Fields (Index).Name_First) = ':'
          then
            Reset_Stream (This, STREAM, PROTOCOL_ERROR, Output);
            return;
          end if;
        end loop;
        End_Request (This, PLACE, Output);
        return;
      end if;

      declare
        Valid, Too_Large : Boolean;
      begin
        Build_Head (This, PLACE, Text (1..Last), Fields, Count, Valid, Too_Large);
        if not Valid then
          Reset_Stream (This, STREAM, PROTOCOL_ERROR, Output);
          return;
        end if;
        if This.Block_Ends_Stream then
          This.Streams (PLACE).Handling := Buffered;
        end if;
        if Too_Large then
          Refuse (This, PLACE, HEADER_FIELDS_TOO_LARGE, Output);
          if This.Block_Ends_Stream then
            This.Streams (PLACE).Receiving := False;
          end if;
          return;
        end if;
        This.Streams (PLACE).Reported := True;
        if This.Block_Ends_Stream then
          End_Request (This, PLACE, Output);
        else
          Report (This, Head_Ready, PLACE, Output);
        end if;
      end;
    end;

  ------------
  -- Frames --
  ------------

  procedure Add_To_Block (This : in out Session; Fragment : Str; Output : in out Buffer) is
    begin
      if Long (Fragment'Length) > 2 * Long (This.Limits.Max_Head_Length) - Long (This.Block.Length) then
        Fail (This, ENHANCE_YOUR_CALM, Output);
        return;
      end if;
      Append (This.Block, Fragment);
    end;

  procedure On_Headers (This : in out Session; Stream : Stream_Id; Flags : Byte; Payload : Str; Output : in out Buffer) is
    First   : Natural := Payload'First;
    Last    : Natural := Payload'Last;
    Place   : Natural;
    Refusal : Error_Code := NO_ERROR;
    begin
      if Stream = 0 then
        Fail (This, PROTOCOL_ERROR, Output);
        return;
      end if;
      if (Flags and PADDED_FLAG) /= 0 then
        if Payload'Length = 0 or else Natural (Byte_At (Payload, First)) >= Payload'Length then
          Fail (This, PROTOCOL_ERROR, Output);
          return;
        end if;
        Last  := Last - Natural (Byte_At (Payload, First));
        First := First + 1;
      end if;
      if (Flags and PRIORITY_FLAG) /= 0 then
        if Last - First + 1 < 5 then
          Fail (This, PROTOCOL_ERROR, Output);
          return;
        end if;
        if Stream_Id (Number_At (Payload, First)) = Stream then
          Refusal := PROTOCOL_ERROR;
        end if;
        First := First + 5;
      end if;

      Place := Find (This, Stream);
      This.Block_Is_Trailer := False;
      if Place /= 0 then
        if not This.Streams (Place).Receiving then
          Refusal := STREAM_CLOSED;
        elsif (Flags and END_STREAM_FLAG) = 0 then
          Refusal := PROTOCOL_ERROR;
        else
          This.Block_Is_Trailer := True;
        end if;
      elsif Stream mod 2 = 0 then
        Fail (This, PROTOCOL_ERROR, Output);
        return;
      elsif Stream <= This.Last_Client_Stream then
        Fail (This, STREAM_CLOSED, Output);
        return;
      else
        This.Last_Client_Stream := Stream;
        if This.Going_Away or else This.Open_Count = MAX_STREAMS then
          Refusal := REFUSED_STREAM;
        elsif Refusal = NO_ERROR then
          for Free_Place in Lane loop
            if This.Streams (Free_Place).Id = 0 then
              This.Streams (Free_Place).Id             := Stream;
              This.Streams (Free_Place).Receiving      := (Flags and END_STREAM_FLAG) = 0;
              This.Streams (Free_Place).Sending        := True;
              This.Streams (Free_Place).Receive_Window := STREAM_WINDOW;
              This.Streams (Free_Place).Send_Window    := This.Peer_Initial;
              This.Open_Count := This.Open_Count + 1;
              exit;
            end if;
          end loop;
        end if;
      end if;

      This.Block_Stream      := Stream;
      This.Block_Ends_Stream := (Flags and END_STREAM_FLAG) /= 0;
      This.Block_Ignored     := Refusal /= NO_ERROR;
      if First <= Last then
        Add_To_Block (This, Payload (First..Last), Output);
      end if;
      if This.Failed then
        return;
      end if;
      if Refusal /= NO_ERROR then
        Reset_Stream (This, Stream, Refusal, Output);
      end if;
      if (Flags and END_HEADERS_FLAG) /= 0 then
        Finish_Block (This, Output);
      end if;
    end;

  procedure On_Data (This : in out Session; Stream : Stream_Id; Flags : Byte; Payload : Str; Output : in out Buffer) is
    First : Natural := Payload'First;
    Last  : Natural := Payload'Last;
    Place : Natural;
    begin
      if Stream = 0 then
        Fail (This, PROTOCOL_ERROR, Output);
        return;
      end if;

      if Payload'Length > This.Receive_Window then
        Fail (This, FLOW_CONTROL_ERROR, Output);
        return;
      end if;
      This.Receive_Window := This.Receive_Window - Payload'Length;
      declare
        CREDIT : constant Long := This.Receive_Credit + Payload'Length;
      begin
        if CREDIT >= CONNECTION_WINDOW / 2 then
          Append_Window_Update (Output, 0, Positive (CREDIT));
          This.Receive_Window := Long'Min (LARGEST_WINDOW, This.Receive_Window + CREDIT);
          This.Receive_Credit := 0;
        else
          This.Receive_Credit := CREDIT;
        end if;
      end;

      if (Flags and PADDED_FLAG) /= 0 then
        if Payload'Length = 0 or else Natural (Byte_At (Payload, First)) >= Payload'Length then
          Fail (This, PROTOCOL_ERROR, Output);
          return;
        end if;
        Last  := Last - Natural (Byte_At (Payload, First));
        First := First + 1;
      end if;

      Place := Find (This, Stream);
      if Place = 0 then
        if Stream > This.Last_Client_Stream then
          Fail (This, PROTOCOL_ERROR, Output);
        else
          Append_Reset (Output, Stream, STREAM_CLOSED);
        end if;
        return;
      end if;

      declare
        FOUND : constant Lane := Place;
        Item  : Stream_Record renames This.Streams (FOUND);
      begin
        if not Item.Receiving then
          Reset_Stream (This, Stream, STREAM_CLOSED, Output);
          return;
        end if;
        if Payload'Length > Item.Receive_Window then
          Reset_Stream (This, Stream, FLOW_CONTROL_ERROR, Output);
          return;
        end if;
        Item.Receive_Window := Item.Receive_Window - Payload'Length;
        if Item.Received_Total > Body_Total'Last - FRAME_SIZE then
          Reset_Stream (This, Stream, PROTOCOL_ERROR, Output);
          return;
        end if;
        Item.Received_Total := Item.Received_Total + Long (Last - First + 1);
        if Item.Declared_Length >= 0 and then Item.Received_Total > Item.Declared_Length then
          Reset_Stream (This, Stream, PROTOCOL_ERROR, Output);
          return;
        end if;

        if not Item.Discarding then
          case Item.Handling is
            when Buffered =>
              if Item.Received_Total > Long (This.Limits.Max_Body_Length) then
                Refuse (This, Place, PAYLOAD_TOO_LARGE, Output);
              else
                Append (Item.Content, Payload (First..Last));
                if (Flags and END_STREAM_FLAG) = 0 then
                  Credit_Stream (This, Place, Payload'Length, Output);
                end if;
              end if;
            when Undecided =>
              Append (Item.Content, Payload (First..Last));
            when Streamed =>
              if Item.Received_Total <= This.Limits.Max_Streamed_Length then
                Append (Item.Content, Payload (First..Last));
              end if;
              Report (This, Body_Ready, Place, Output);
          end case;
        end if;
      end;
      if (Flags and END_STREAM_FLAG) /= 0 and then Find (This, Stream) = Place then
        End_Request (This, Place, Output);
      end if;
    end;

  procedure On_Settings (This : in out Session; Flags : Byte; Payload : Str; Output : in out Buffer) is
    begin
      if (Flags and ACK_FLAG) /= 0 then
        if Payload'Length /= 0 then
          Fail (This, FRAME_SIZE_ERROR, Output);
        end if;
        return;
      end if;
      if Payload'Length mod 6 /= 0 then
        Fail (This, FRAME_SIZE_ERROR, Output);
        return;
      end if;
      for Entry_Index in 0..Payload'Length / 6 - 1 loop
        declare
          POSITION   : constant Positive := Payload'First + 6 * Entry_Index;
          IDENTIFIER : constant Natural :=
            Natural (Byte_At (Payload, POSITION)) * 256 + Natural (Byte_At (Payload, POSITION + 1));
          VALUE      : constant Unsigned_32 :=
            Shift_Left (Unsigned_32 (Byte_At (Payload, POSITION + 2)), 24)
              or Shift_Left (Unsigned_32 (Byte_At (Payload, POSITION + 3)), 16)
              or Shift_Left (Unsigned_32 (Byte_At (Payload, POSITION + 4)), 8)
              or Unsigned_32 (Byte_At (Payload, POSITION + 5));
        begin
          case IDENTIFIER is
            when SETTINGS_ENABLE_PUSH =>
              if VALUE > 1 then
                Fail (This, PROTOCOL_ERROR, Output);
                return;
              end if;
            when SETTINGS_INITIAL_WINDOW_SIZE =>
              if VALUE > LARGEST_WINDOW then
                Fail (This, FLOW_CONTROL_ERROR, Output);
                return;
              end if;
              declare
                DIFFERENCE : constant Long := Long (VALUE) - This.Peer_Initial;
              begin
                for Place in Lane loop
                  if This.Streams (Place).Id /= 0 then
                    if This.Streams (Place).Send_Window + DIFFERENCE not in Window_Size then
                      Fail (This, FLOW_CONTROL_ERROR, Output);
                      return;
                    end if;
                    This.Streams (Place).Send_Window := This.Streams (Place).Send_Window + DIFFERENCE;
                  end if;
                end loop;
                This.Peer_Initial := Long (VALUE);
              end;
            when SETTINGS_MAX_FRAME_SIZE =>
              if VALUE < 2 ** 14 or else VALUE > 2 ** 24 - 1 then
                Fail (This, PROTOCOL_ERROR, Output);
                return;
              end if;
            when others =>
              null;
          end case;
        end;
      end loop;
      This.Settings_Seen := True;
      Append_Frame_Head (Output, 0, SETTINGS_FRAME, ACK_FLAG, 0);
    end;

  procedure On_Window_Update (This : in out Session; Stream : Stream_Id; Payload : Str; Output : in out Buffer) is
    INCREMENT : constant Long := Long (Number_At (Payload, Payload'First));
    Place     : Natural;
    begin
      if Stream = 0 then
        if INCREMENT = 0 then
          Fail (This, PROTOCOL_ERROR, Output);
        elsif This.Send_Window + INCREMENT > LARGEST_WINDOW then
          Fail (This, FLOW_CONTROL_ERROR, Output);
        else
          This.Send_Window := This.Send_Window + INCREMENT;
        end if;
        return;
      end if;
      Place := Find (This, Stream);
      if Place = 0 then
        if Stream > This.Last_Client_Stream then
          Fail (This, PROTOCOL_ERROR, Output);
        end if;
        return;
      end if;
      if INCREMENT = 0 then
        Reset_Stream (This, Stream, PROTOCOL_ERROR, Output);
      elsif This.Streams (Place).Send_Window + INCREMENT > LARGEST_WINDOW then
        Reset_Stream (This, Stream, FLOW_CONTROL_ERROR, Output);
      else
        This.Streams (Place).Send_Window := This.Streams (Place).Send_Window + INCREMENT;
      end if;
    end;

  procedure On_Reset (This : in out Session; Stream : Stream_Id; Now : Times.Milliseconds; Output : in out Buffer) is
    use type Times.Milliseconds;
    PLACE : constant Natural := Find (This, Stream);
    begin
      if Stream = 0 or else (PLACE = 0 and then Stream > This.Last_Client_Stream) then
        Fail (This, PROTOCOL_ERROR, Output);
        return;
      end if;
      if PLACE = 0 then
        return;
      end if;
      if Now < This.Reset_Window_Start or else Now / 2 - This.Reset_Window_Start / 2 >= 500 then
        This.Reset_Window_Start := Now;
        This.Resets_In_Window   := 0;
      end if;
      This.Resets_In_Window := Natural'Min (This.Resets_In_Window + 1, MAX_RESETS_PER_SECOND + 1);
      Close_Lane (This, PLACE, Notify => True, Output => Output);
      if This.Resets_In_Window > MAX_RESETS_PER_SECOND then
        Fail (This, ENHANCE_YOUR_CALM, Output);
      end if;
    end;

  procedure Append_Setting (Output : in out Buffer; Identifier : Natural; Value : Unsigned_32) is
    begin
      Append (Output, Char'Val (Identifier / 256));
      Append (Output, Char'Val (Identifier mod 256));
      Append_Big_Endian (Output, Value);
    end;

  procedure Start (This : in out Session; Limits : Parser.Limits; Output : in out Buffer) is
    begin
      Free (This);
      This.Limits  := Limits;
      This.Decoder := Hpack.New_Decoder;
      Append_Frame_Head (Output, 24, SETTINGS_FRAME, 0, 0);
      Append_Setting (Output, SETTINGS_ENABLE_PUSH, 0);
      Append_Setting (Output, SETTINGS_MAX_CONCURRENT_STREAMS, MAX_STREAMS);
      Append_Setting (Output, SETTINGS_INITIAL_WINDOW_SIZE, STREAM_WINDOW);
      Append_Setting (Output, SETTINGS_MAX_HEADER_LIST_SIZE, Unsigned_32 (Limits.Max_Head_Length));
      Append_Window_Update (Output, 0, CONNECTION_WINDOW - DEFAULT_WINDOW);
      This.Receive_Window := CONNECTION_WINDOW;
    end;

  procedure Receive (This   : in out Session;
                     Input  : Str;
                     Now    : Times.Milliseconds;
                     Used   : in out Natural;
                     Output : in out Buffer) is
    Position : Natural := Input'First;
    begin
      Used := 0;
      if This.Failed then
        return;
      end if;
      if not This.Preface_Seen then
        if Input'Length < PREFACE'Length then
          if Input /= PREFACE (PREFACE'First..PREFACE'First + Input'Length - 1) then
            Fail (This, PROTOCOL_ERROR, Output);
          end if;
          return;
        elsif Input (Input'First..Input'First + PREFACE'Length - 1) /= PREFACE then
          Fail (This, PROTOCOL_ERROR, Output);
          return;
        end if;
        This.Preface_Seen := True;
        Position := Position + PREFACE'Length;
      end if;

      while not This.Failed and then Input'Last - Position + 1 >= 9 loop
        declare
          LENGTH : constant Natural :=
            Natural (Byte_At (Input, Position)) * 2 ** 16
              + Natural (Byte_At (Input, Position + 1)) * 2 ** 8
              + Natural (Byte_At (Input, Position + 2));
          KIND   : constant Byte := Byte_At (Input, Position + 3);
          FLAGS  : constant Byte := Byte_At (Input, Position + 4);
          STREAM : constant Stream_Id := Stream_Id (Number_At (Input, Position + 5));
        begin
          if LENGTH > FRAME_SIZE then
            Fail (This, FRAME_SIZE_ERROR, Output);
            exit;
          end if;
          exit when Input'Last - Position + 1 - 9 < LENGTH;
          declare
            FIRST   : constant Positive := Position + 9;
            LAST    : constant Natural := Position + 8 + LENGTH;
            Payload : Str renames Input (FIRST..LAST);
          begin
            if This.Block_Stream /= 0 and then (KIND /= CONTINUATION_FRAME or else STREAM /= This.Block_Stream) then
              Fail (This, PROTOCOL_ERROR, Output);
            elsif not This.Settings_Seen and then KIND /= SETTINGS_FRAME then
              Fail (This, PROTOCOL_ERROR, Output);
            else
              case KIND is
                when DATA_FRAME =>
                  On_Data (This, STREAM, FLAGS, Payload, Output);
                when HEADERS_FRAME =>
                  On_Headers (This, STREAM, FLAGS, Payload, Output);
                when PRIORITY_FRAME =>
                  if STREAM = 0 then
                    Fail (This, PROTOCOL_ERROR, Output);
                  elsif LENGTH /= 5 then
                    Reset_Stream (This, STREAM, FRAME_SIZE_ERROR, Output);
                  elsif Stream_Id (Number_At (Payload, Payload'First)) = STREAM then
                    Reset_Stream (This, STREAM, PROTOCOL_ERROR, Output);
                  end if;
                when RESET_FRAME =>
                  if LENGTH /= 4 then
                    Fail (This, FRAME_SIZE_ERROR, Output);
                  else
                    On_Reset (This, STREAM, Now, Output);
                  end if;
                when SETTINGS_FRAME =>
                  if STREAM /= 0 then
                    Fail (This, PROTOCOL_ERROR, Output);
                  else
                    On_Settings (This, FLAGS, Payload, Output);
                  end if;
                when PUSH_PROMISE_FRAME =>
                  Fail (This, PROTOCOL_ERROR, Output);
                when PING_FRAME =>
                  if LENGTH /= 8 then
                    Fail (This, FRAME_SIZE_ERROR, Output);
                  elsif STREAM /= 0 then
                    Fail (This, PROTOCOL_ERROR, Output);
                  elsif (FLAGS and ACK_FLAG) = 0 then
                    Append_Frame_Head (Output, 8, PING_FRAME, ACK_FLAG, 0);
                    Append (Output, Payload);
                  end if;
                when GOAWAY_FRAME =>
                  if STREAM /= 0 then
                    Fail (This, PROTOCOL_ERROR, Output);
                  elsif LENGTH < 8 then
                    Fail (This, FRAME_SIZE_ERROR, Output);
                  else
                    This.Going_Away := True;
                  end if;
                when WINDOW_UPDATE_FRAME =>
                  if LENGTH /= 4 then
                    Fail (This, FRAME_SIZE_ERROR, Output);
                  else
                    On_Window_Update (This, STREAM, Payload, Output);
                  end if;
                when CONTINUATION_FRAME =>
                  if This.Block_Stream = 0 then
                    Fail (This, PROTOCOL_ERROR, Output);
                  else
                    Add_To_Block (This, Payload, Output);
                    if not This.Failed and then (FLAGS and END_HEADERS_FLAG) /= 0 then
                      Finish_Block (This, Output);
                    end if;
                  end if;
                when others =>
                  null;
              end case;
            end if;
          end;
          Position := Position + 9 + LENGTH;
        end;
      end loop;
      Used := Position - Input'First;
    end;

  function Failed       (This : Session) return Boolean is (This.Failed);
  function Going_Away   (This : Session) return Boolean is (This.Going_Away);
  function Open_Streams (This : Session) return Natural is (This.Open_Count);

  procedure Next_Event (This : in out Session; Item : in out Event) is
    begin
      if This.Event_Count = 0 then
        Item := (others => <>);
        return;
      end if;
      Item := This.Events (This.First_Event);
      This.First_Event := This.First_Event + 1;
      This.Event_Count := This.Event_Count - 1;
    end;

  function Head (This : Session; Place : Lane) return Str is (Content (This.Streams (Place).Head));

  procedure Buffer_Body (This : in out Session; Place : Lane; Output : in out Buffer) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      Item.Handling := Buffered;
      if Item.Declared_Length > Long (This.Limits.Max_Body_Length)
        or else Item.Received_Total > Long (This.Limits.Max_Body_Length)
      then
        Refuse (This, Place, PAYLOAD_TOO_LARGE, Output);
        if not Item.Receiving and then not Item.Sending then
          Close_Lane (This, Place, Notify => False, Output => Output);
        end if;
        return;
      end if;
      if Item.Receiving then
        Credit_Stream (This, Place, Item.Content.Length, Output);
      else
        Report (This, Request_Ready, Place, Output);
      end if;
    end;

  procedure Stream_Body (This : in out Session; Place : Lane) is
    begin
      This.Streams (Place).Handling := Streamed;
    end;

  procedure Take_Request (This : in out Session; Place : Lane; Into : in out Buffer) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      Clear (Into);
      Reserve (Into, Natural (Long'Min (MAX_CAPACITY, Long (Item.Head.Length) + 40 + Long (Item.Content.Length))));
      Append (Into, Content (Item.Head));
      if Item.Content.Length > 0 or else Item.Declared_Length >= 0 then
        Append (Into, "Content-Length: ");
        Append_Integer (Into, Long (Item.Content.Length));
        Append (Into, CRLF);
      end if;
      Append (Into, CRLF);
      Append (Into, Content (Item.Content));
      Free (Item.Content);
      Free (Item.Head);
    end;

  function Received (This : Session; Place : Lane) return Str is (Content (This.Streams (Place).Content));

  procedure Take_Body (This : in out Session; Place : Lane; Count : Natural; Output : in out Buffer) is
    begin
      Consume (This.Streams (Place).Content, Count);
      Credit_Stream (This, Place, Count, Output);
    end;

  function Body_Ended (This : Session; Place : Lane) return Boolean is
    (not This.Streams (Place).Receiving and then This.Streams (Place).Content.Length = 0);

  function Body_Too_Long (This : Session; Place : Lane) return Boolean is
    (This.Streams (Place).Received_Total > This.Limits.Max_Streamed_Length);

  -------------
  -- Answers --
  -------------

  procedure Encode_Lines (Into : in out Buffer; Header_Lines : Str) is
    Line_First : Positive := Header_Lines'First;
    begin
      while Line_First <= Header_Lines'Last loop
        declare
          Line_Last : Natural := Line_First;
          Colon     : Natural := 0;
        begin
          while Line_Last <= Header_Lines'Last and then Header_Lines (Line_Last) /= CR loop
            if Colon = 0 and then Header_Lines (Line_Last) = ':' then
              Colon := Line_Last;
            end if;
            Line_Last := Line_Last + 1;
          end loop;
          if Colon > Line_First then
            declare
              NAME_FIRST  : constant Positive := Line_First;
              NAME_LAST   : constant Natural := Colon - 1;
              Name        : Str (1..NAME_LAST - NAME_FIRST + 1) := Header_Lines (NAME_FIRST..NAME_LAST);
              Value_First : Natural := Colon + 1;
            begin
              for Symbol of Name loop
                if Symbol in 'A'..'Z' then
                  Symbol := Char'Val (Char'Pos (Symbol) + 32);
                end if;
              end loop;
              while Value_First < Line_Last and then Header_Lines (Value_First) = ' ' loop
                Value_First := Value_First + 1;
              end loop;
              if not Is_Connection_Specific (Name) and then Name'Length <= 2 ** 20
                and then Line_Last - Value_First <= 2 ** 20
              then
                Hpack.Encode_Field (Into, Name, Header_Lines (Value_First..Line_Last - 1));
              end if;
            end;
          end if;
          Line_First := Line_Last + 2;
        end;
      end loop;
    end;

  procedure Respond (This           : in out Session;
                     Place          : Lane;
                     Status         : Status_Code;
                     Header_Lines   : Str;
                     Content        : in out Buffer;
                     Content_Length : Long;
                     Finished       : Boolean;
                     Output         : in out Buffer) is
    Item  : Stream_Record renames This.Streams (Place);
    Block : Held_Buffer;
    ENDS  : constant Boolean := Finished and then Content.Length = 0;
    begin
      if Item.Id = 0 or else Item.Responded then
        Free (Content);
        return;
      end if;
      Item.Responded := True;
      Hpack.Encode_Status (Block, Status);
      Encode_Lines (Block, Header_Lines);
      if Content_Length >= 0 then
        declare
          Digits_Of : Held_Buffer;
        begin
          Append_Integer (Digits_Of, Content_Length);
          if Digits_Of.Length <= 20 then
            Hpack.Encode_Field (Block, "content-length", Sparrow.Buffers.Content (Digits_Of));
          end if;
          Free (Digits_Of);
        end;
      end if;

      declare
        Sent : Natural := 0;
        Size : Natural;
      begin
        loop
          Size := Natural'Min (FRAME_SIZE, Block.Length - Sent);
          Append_Frame_Head (Output,
                             Size,
                             (if Sent = 0 then HEADERS_FRAME else CONTINUATION_FRAME),
                             (if Sent + Size = Block.Length then END_HEADERS_FLAG else 0)
                               or (if Sent = 0 and then ENDS then END_STREAM_FLAG else 0),
                             Item.Id);
          if Size > 0 then
            Append (Output, Block.Data (Sent + 1..Sent + Size));
          end if;
          Sent := Sent + Size;
          exit when Sent >= Block.Length;
        end loop;
      end;
      Free (Block);

      if ENDS then
        Free (Content);
        Response_Done (This, Place, Output);
      else
        Free (Item.Output);
        Item.Output      := Content;
        Content          := (others => <>);
        Item.Output_Sent := 0;
        Item.End_After   := Finished;
      end if;
    end;

  procedure Push (This : in out Session; Place : Lane; Data : Str) is
    Item : Stream_Record renames This.Streams (Place);
    begin
      if Item.Id /= 0 and then Item.Responded and then not Item.End_After then
        if Item.Output_Sent = Item.Output.Length then
          Clear (Item.Output);
          Item.Output_Sent := 0;
        end if;
        Append (Item.Output, Data);
      end if;
    end;

  procedure Finish (This : in out Session; Place : Lane) is
    begin
      if This.Streams (Place).Id /= 0 and then This.Streams (Place).Responded then
        This.Streams (Place).End_After := True;
      end if;
    end;

  function Pending_Data (This : Session) return Natural is
    Total : Natural := 0;
    begin
      for Item of This.Streams loop
        if Item.Id /= 0 and then Item.Output.Length > Item.Output_Sent then
          Total := Natural (Long'Min (Long (Total) + Long (Item.Output.Length - Item.Output_Sent), Long (Natural'Last / 2)));
        end if;
      end loop;
      return Total;
    end;

  procedure Fill (This : in out Session; Output : in out Buffer; Limit : Natural) is
    Progress : Boolean := True;
    begin
      while Progress and then Output.Length < Limit loop
        Progress := False;
        for Turn in 0..MAX_STREAMS - 1 loop
          exit when Output.Length >= Limit;
          declare
            PLACE : constant Lane := (This.Next_Lane - 1 + Turn) mod MAX_STREAMS + 1;
            Item  : Stream_Record renames This.Streams (PLACE);
          begin
            if Item.Id /= 0 and then Item.Responded and then Item.Sending
              and then Item.Output_Sent <= Item.Output.Length
            then
              declare
                WAITING : constant Natural := Item.Output.Length - Item.Output_Sent;
                SIZE    : constant Natural :=
                  Natural (Long'Min (Long (Natural'Min (FRAME_SIZE, WAITING)),
                                     Long'Max (0, Long'Min (Item.Send_Window, This.Send_Window))));
                LAST    : constant Boolean := Item.End_After and then SIZE = WAITING;
              begin
                if SIZE > 0 or else LAST then
                  Append_Frame_Head (Output, SIZE, DATA_FRAME, (if LAST then END_STREAM_FLAG else 0), Item.Id);
                  if SIZE > 0 then
                    Append (Output, Item.Output.Data (Item.Output_Sent + 1..Item.Output_Sent + SIZE));
                  end if;
                  Item.Output_Sent := Item.Output_Sent + SIZE;
                  Item.Send_Window := Item.Send_Window - Long (SIZE);
                  This.Send_Window := This.Send_Window - Long (SIZE);
                  Progress := True;
                  if LAST then
                    Response_Done (This, PLACE, Output);
                  elsif Item.Output_Sent = Item.Output.Length then
                    Clear (Item.Output);
                    Item.Output_Sent := 0;
                  end if;
                  This.Next_Lane := PLACE mod MAX_STREAMS + 1;
                end if;
              end;
            end if;
          end;
        end loop;
      end loop;
    end;

  procedure Go_Away (This : in out Session; Output : in out Buffer) is
    begin
      if not This.Going_Away and then not This.Failed then
        Append_Goaway (Output, This.Last_Client_Stream, NO_ERROR);
      end if;
      This.Going_Away := True;
    end;

  procedure Free (This : in out Session) is
    begin
      for Item of This.Streams loop
        Free (Item.Head);
        Free (Item.Content);
        Free (Item.Output);
        Item := (others => <>);
      end loop;
      Free (This.Block);
      This.Open_Count         := 0;
      This.Event_Count        := 0;
      This.First_Event        := 0;
      This.Preface_Seen       := False;
      This.Settings_Seen      := False;
      This.Failed             := False;
      This.Going_Away         := False;
      This.Last_Client_Stream := 0;
      This.Block_Stream       := 0;
      This.Receive_Window     := DEFAULT_WINDOW;
      This.Receive_Credit     := 0;
      This.Send_Window        := DEFAULT_WINDOW;
      This.Peer_Initial       := DEFAULT_WINDOW;
      This.Next_Lane          := 1;
      This.Resets_In_Window   := 0;
      This.Reset_Window_Start := 0;
    end;

end;
