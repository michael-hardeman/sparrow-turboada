with Ada.Containers.Hashed_Maps;
with Interfaces; use Interfaces;
with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Chunked;
with Sparrow.Encoding;
with Sparrow.Http.Compression;
with Sparrow.Http.Delivery; use Sparrow.Http.Delivery;
with Sparrow.Http.Frames;
with Sparrow.Http.Http_2;
with Sparrow.Http.Log;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Http.Spans;
with Sparrow.IO;
with Sparrow.IO.Addresses;
with Sparrow.IO.Events; use Sparrow.IO.Events;
with Sparrow.IO.Process;
with Sparrow.Logs;
with Sparrow.Metrics;
with Sparrow.OS;
with Sparrow.Strings; use Sparrow.Strings;
with System;
with Unchecked_Conversion;
with Unchecked_Deallocation;

package body Sparrow.Http.Servers is

  use Sparrow.IO;
  use Sparrow.IO.Sockets;
  use type Times.Milliseconds;
  use type Parser.Parse_Outcome;
  use type Chunked.Decoder_State;
  use type Routers.Body_Handling;
  use type Routers.Route_Handler_Access;
  use type Routers.Placement;
  use type Tls.Outcome;
  use type Responses.Response_Mode;
  use type Logs.Fields;
  use type Spans.Unix_Nanoseconds;
  use type Http_2.Event_Kind;
  use type Http_2.Stream_Id;

  STREAM  : constant Responses.Response_Mode := Responses.Stream;
  UPGRADE : constant Responses.Response_Mode := Responses.Upgrade;

  subtype Milliseconds is Times.Milliseconds;

  FIRST_INPUT_CAPACITY  : constant              := 4096;
  STREAM_INPUT_CAPACITY : constant              := 65_536;
  KEEP_OUTPUT_CAPACITY  : constant              := 65_536;
  MAX_PENDING_OUTPUT    : constant              := 8 * 1024 * 1024;
  SHUTDOWN_GRACE        : constant Milliseconds := 30_000;
  SWEEP_INTERVAL        : constant Milliseconds := 1_000;
  PAUSE_ON_EXHAUSTION   : constant Milliseconds := 100;

  type Router_Access  is access constant Routers.Router;
  type Context_Access is access constant Tls.Context;
  function To_Router  is new Unchecked_Conversion (System.Address, Router_Access);
  function To_Context is new Unchecked_Conversion (System.Address, Context_Access);

  ------------------
  -- Shared State --
  ------------------

  Active_Settings : Configuration;
  Active_Routes   : Router_Access;
  Active_Hooks    : Worker_Hooks;
  Active_Security : Context_Access;
  Stopping        : Boolean := False with Atomic;
  Parse_Limits    : Parser.Limits;
  Route_Bodies    : Boolean := False;

  Termination : Waker;

  -------------
  -- Metrics --
  -------------

  type Class_Counters is array (1..5) of Metrics.Counter;

  type Route_Metrics is record
      Requests : Class_Counters;
      Latency  : Metrics.Histogram;
    end record;

  type Route_Metrics_Array is array (Natural range <>) of Route_Metrics;
  type Route_Metrics_Access is access Route_Metrics_Array;
  procedure Free is new Unchecked_Deallocation (Route_Metrics_Array, Route_Metrics_Access);

  By_Route     : Route_Metrics_Access;
  Queue_Depth  : Metrics.Gauge;
  Rejected     : Metrics.Counter;
  Refused      : Metrics.Counter;
  Slow_Dropped : Metrics.Counter;
  Messages_In  : Metrics.Counter;
  Messages_Out : Metrics.Counter;

  ----------
  -- Jobs --
  ----------

  protected Work_Queue is
    procedure Reset;
    procedure Push (Item : in out Job_Access; Accepted : in out Boolean);
    entry Take (Item : in out Job_Access);
    procedure Close;
  private
    First, Last : Job_Access;
    Count       : Natural := 0;
    Closed      : Boolean := False;
  end;

  protected body Work_Queue is

    procedure Reset is
      begin
        First  := null;
        Last   := null;
        Count  := 0;
        Closed := False;
      end;

    procedure Push (Item : in out Job_Access; Accepted : in out Boolean) is
      begin
        Accepted := not Closed and then Count < Active_Settings.Queue_Limit;
        if Accepted then
          Item.Next := null;
          if Last = null then
            First := Item;
          else
            Last.Next := Item;
          end if;
          Last  := Item;
          Count := Count + 1;
          Item  := null;
          Metrics.Set (Queue_Depth, Long (Count));
        end if;
      end;

    entry Take (Item : in out Job_Access) when Count > 0 or else Closed is
      begin
        Item := First;
        if Item /= null then
          First     := Item.Next;
          Item.Next := null;
          Count     := Count - 1;
          Metrics.Set (Queue_Depth, Long (Count));
          if First = null then
            Last := null;
          end if;
        end if;
      end;

    procedure Close is
      begin
        Closed := True;
      end;
  end;

  protected Startup is
    procedure Reset (Expected : Natural);
    procedure Report (Started : Boolean);
    entry Wait (All_Started : in out Boolean);
  private
    Waiting : Natural := 0;
    Failed  : Boolean := False;
  end;

  protected body Startup is

    procedure Reset (Expected : Natural) is
      begin
        Waiting := Expected;
        Failed  := False;
      end;

    procedure Report (Started : Boolean) is
      begin
        Failed  := Failed or else not Started;
        Waiting := (if Waiting > 0 then Waiting - 1 else 0);
      end;

    entry Wait (All_Started : in out Boolean) when Waiting = 0 is
      begin
        All_Started := not Failed;
      end;
  end;

  --------------
  -- Handlers --
  --------------

  procedure Log_Failure (Where      : Str;
                         Occurrence : Exception_Occurrence;
                         Trace      : Trace_Context := NO_TRACE;
                         Details    : Logs.Fields := Logs.NO_FIELDS) is
    begin
      Logs.Error (Where & " failed",
                  Log.Trace_Fields (Trace) & Details
                  & Logs.Field ("exception", To_Str (Exception_Name (Occurrence)))
                  & Logs.Field ("error", To_Str (Exception_Message (Occurrence)))
                  & Logs.Field ("detail", To_Str (Exception_Information (Occurrence))));
    end;

  procedure Call (Action   : not null Routers.Route_Handler_Access;
                  Request  : in out Requests.Request;
                  Response : in out Responses.Response;
                  Worker   : Worker_Count;
                  Client   : Connection_Id;
                  Trace    : Trace_Context) is
    Now : Times.Unix_Seconds;
    begin
      IO.Process.Read_Clock (Now);
      Requests.Set_Context (Request, (Worker => Worker, Now => Now, Connection => Client, Trace => Trace));
      Action.Handle (Request, Response);
      if Active_Settings.Compression then
        begin
          Compression.Apply (Request, Response);
        exception
          when Occurrence : others =>
            Log_Failure ("compression", Occurrence, Trace, Logs.Field ("path", Requests.Path (Request)));
        end;
      end if;
    exception
      when Occurrence : others =>
        Log_Failure ("handler", Occurrence, Trace, Logs.Field ("path", Requests.Path (Request)));
        Responses.Clear (Response);
        Responses.Fail (Response, INTERNAL_SERVER_ERROR);
    end;

  function Context_For (Worker : Worker_Count; Client : Connection_Id; Trace : Trace_Context) return Call_Context is
    Now : Times.Unix_Seconds;
    begin
      IO.Process.Read_Clock (Now);
      return (Worker => Worker, Now => Now, Connection => Client, Trace => Trace);
    end;

  function Deliver_Message (Item : Job; Worker : Worker_Count) return Boolean is
    begin
      Endpoints (Item.Endpoint).On_Message (Endpoints (Item.Endpoint).State,
                                            Id_Of (Item),
                                            Content (Item.Data),
                                            Item.Binary,
                                            Context_For (Worker, Id_Of (Item), Item.Trace));
      return True;
    exception
      when Occurrence : others =>
        Log_Failure ("WebSocket message handler", Occurrence, Item.Trace);
        return False;
    end;

  procedure Deliver_Close (Endpoint : Positive; Client : Connection_Id) is
    begin
      Endpoints (Endpoint).On_Close (Endpoints (Endpoint).State, Client);
    exception
      when Occurrence : others =>
        Log_Failure ("WebSocket close handler", Occurrence);
    end;

  -------------
  -- Workers --
  -------------

  task type Worker is
    entry Start (Id : Worker_Id);
  end;

  task body Worker is
    Self    : Worker_Id;
    Started : Boolean := True;
    Go      : Boolean;
    Item    : Job_Access;
    begin
      accept Start (Id : Worker_Id) do
        Self := Id;
      end;

      if Active_Hooks.On_Start /= null then
        begin
          Active_Hooks.On_Start (Self);
        exception
          when Occurrence : others =>
            Log_Failure ("worker " & Image (Long (Self)) & " did not start", Occurrence);
            Started := False;
        end;
      end if;
      Startup.Report (Started);
      Startup.Wait (Go);

      if Go then
        loop
          Work_Queue.Take (Item);
          exit when Item = null;
          case Item.Kind is
            when Handle_Request =>
              Call (Item.Action, Item.Request, Item.Response, Self, Id_Of (Item.all), Item.Trace);
              Post (Item);
            when Socket_Message =>
              Item.Binary := not Deliver_Message (Item.all, Self);
              Post (Item);
            when Socket_Closed =>
              Deliver_Close (Item.Endpoint, Id_Of (Item.all));
              Free (Item);
            when Push_Data | Push_Close | Body_Wanted =>
              Free (Item);
          end case;
        end loop;
      end if;

      if Started and then Active_Hooks.On_Stop /= null then
        begin
          Active_Hooks.On_Stop (Self);
        exception
          when Occurrence : others =>
            Log_Failure ("worker " & Image (Long (Self)) & " On_Stop", Occurrence);
        end;
      end if;
    exception
      when Occurrence : others =>
        Log_Failure ("worker", Occurrence);
        Stop;
    end;

  --------------
  -- Reactors --
  --------------

  type Connection_Mode is (Http_Mode, Stream_Mode, Socket_Mode, Http_2_Mode);

  type Exchange is record
      Trace         : Trace_Context          := NO_TRACE;
      Pending_Log   : Boolean                := False;
      Parsed        : Boolean                := False;
      Log_Verb      : Method                 := Get;
      Log_Path      : Str (1..200)           := (others => ' ');
      Path_Length   : Natural                := 0;
      Client        : Str (1..45)            := (others => ' ');
      Client_Length : Natural                := 0;
      Started       : Duration               := 0.0;
      Route_Index   : Natural                := 0;
      Span_Started  : Spans.Unix_Nanoseconds := 0;
      Link_Reactor  : Natural                := 0;
      Link_Number   : Natural                := 0;
      Requests_Seen : Natural                := 0;
    end record;

  type Lane_State is record
      Stream      : Http_2.Stream_Id := 0;
      Log         : Exchange;
      Busy        : Boolean          := False;
      Is_Head     : Boolean          := False;
      Streaming   : Boolean          := False;
      Heartbeat   : Boolean          := False;
      Last_Output : Milliseconds     := 0;
      Body_Open   : Boolean          := False;
      Held_First  : Job_Access;
      Held_Last   : Job_Access;
    end record;

  type Lane_State_Array is array (Http_2.Lane) of Lane_State;

  type Http_2_State is limited record
      Session : Http_2.Session;
      Lanes   : Lane_State_Array;
    end record;

  type Http_2_Access is access Http_2_State;
  procedure Free is new Unchecked_Deallocation (Http_2_State, Http_2_Access);

  type Connection is limited record
      Socket        : Descriptor       := NO_DESCRIPTOR;
      Open          : Boolean          := False;
      Fresh         : Boolean          := False;
      Busy          : Boolean          := False;
      Close_After   : Boolean          := False;
      Peer_Done     : Boolean          := False;
      Handshaking   : Boolean          := False;
      Wants_Write   : Boolean          := False;
      Continue_Sent : Boolean          := False;
      Streaming     : Boolean          := False;
      Body_Blocked  : Boolean          := False;
      Body_Left     : Parser.Body_Size := 0;
      Body_Routed   : Boolean          := False;
      Decoding      : Boolean          := False;
      Chunk         : Chunked.Decoder;
      Chunk_Kept    : Natural          := 0;
      Watched       : Interest         := (Readable => True, Writable => False);
      Generation    : Natural          := 0;
      Channel       : Tls.Session;
      Input         : Buffer;
      Output        : Buffer;
      Output_Sent   : Natural          := 0;
      Opened_At     : Milliseconds     := 0;
      Last_Activity : Milliseconds     := 0;
      Mode          : Connection_Mode  := Http_Mode;
      Heartbeat     : Boolean          := False;
      Endpoint      : Natural          := 0;
      Last_Output   : Milliseconds     := 0;
      Ping_Sent     : Boolean          := False;
      Held_First    : Job_Access;
      Held_Last     : Job_Access;
      Message       : Buffer;
      Message_Open  : Boolean          := False;
      Message_Kind  : Boolean          := False;
      Peer          : IP_Address       := ANY_IPV4;
      Current       : Exchange;
      Link          : Http_2_Access;
    end record;

  Open_Connections : array (Connection_Mode) of Metrics.Gauge;

  procedure Change_Mode (This : in out Connection; To_Mode : Connection_Mode) is
    begin
      Metrics.Add (Open_Connections (This.Mode), -1);
      Metrics.Add (Open_Connections (To_Mode), 1);
      This.Mode := To_Mode;
    end;

  function Output_Pending (This : Connection) return Boolean is (This.Output_Sent < This.Output.Length);

  type Connection_Access is access Connection;
  type Connection_Array is array (Positive range <>) of Connection_Access;
  type Connection_Array_Access is access Connection_Array;
  type Slot_Array is array (Positive range <>) of Natural;
  type Slot_Array_Access is access Slot_Array;

  function Hash (Item : Descriptor) return Ada.Containers.Hash_Type is (Ada.Containers.Hash_Type'Mod (Item));

  package Slot_Maps is new Ada.Containers.Hashed_Maps
    (Key_Type => Descriptor, Element_Type => Positive, Hash => Hash, Equivalent_Keys => "=");

  procedure Free is new Unchecked_Deallocation (Connection_Array, Connection_Array_Access);
  procedure Free is new Unchecked_Deallocation (Connection, Connection_Access);

  SLOT_TABLE_BYTES : constant := (64 + Integer'Size + Live_Value'Size) / 8;
  procedure Free is new Unchecked_Deallocation (Slot_Array, Slot_Array_Access);

  type Listener_Array is array (Reactor_Index range <>) of Descriptor;
  type Listener_Array_Access is access Listener_Array;
  Listeners : Listener_Array_Access;

  type Reactor_State is limited record
      Id           : Reactor_Index := 1;
      Events       : Poller;
      Listener     : Descriptor    := NO_DESCRIPTOR;
      Listening    : Boolean       := False;
      Paused_Until : Milliseconds  := 0;
      Slots        : Connection_Array_Access;
      Free_Slots   : Slot_Array_Access;
      Free_Total   : Natural       := 0;
      By_Socket    : Slot_Maps.Map;
      Active       : Natural       := 0;
      Accepted     : Natural       := 0;
      Now          : Milliseconds  := 0;
    end record;

  EDGE_TRIGGERED : constant Boolean := Reports_Changes;

  procedure Update_Interest (Owner : in out Reactor_State; This : in out Connection) is
    Wanted : Interest;
    begin
      if EDGE_TRIGGERED or else not This.Open then
        return;
      end if;
      Wanted := (Readable => This.Handshaking or else not (This.Busy or else Output_Pending (This))
                 or else (This.Streaming and then not This.Body_Blocked),
                 Writable => This.Wants_Write);
      if Wanted /= This.Watched then
        Rewatch (Owner.Events, This.Socket, Wanted);
        This.Watched := Wanted;
      end if;
    end;

  -------------
  -- Tracing --
  -------------

  function Method_Name (Verb : Method) return Str is
    (case Verb is
     when Get => "GET", when Head => "HEAD", when Post => "POST", when Put => "PUT", when Patch => "PATCH",
     when Delete => "DELETE", when Options => "OPTIONS", when Other => "OTHER");

  function Link_Name (Reactor, Number : Natural) return Str is
    (Image (Long (Reactor)) & "-" & Image (Long (Number)));

  function Total_Open return Long is
    (Metrics.Value (Open_Connections (Http_Mode)) + Metrics.Value (Open_Connections (Stream_Mode))
     + Metrics.Value (Open_Connections (Socket_Mode)) + Metrics.Value (Open_Connections (Http_2_Mode)));

  procedure Set_Client (This : in out Exchange; Text : Str) is
    begin
      This.Client_Length := Natural'Min (Text'Length, This.Client'Length);
      This.Client (1..This.Client_Length) := Text (Text'First..Text'First + This.Client_Length - 1);
    end;

  function Forwarded_Client (Header : Str) return Str is
    First : Positive := Header'First;
    Last  : Natural  := Header'Last;
    begin
      for Index in reverse Header'Range loop
        if Header (Index) = ',' then
          First := Index + 1;
          exit;
        end if;
      end loop;
      while First <= Last and then Header (First) = ' ' loop
        First := First + 1;
      end loop;
      while Last >= First and then Header (Last) = ' ' loop
        Last := Last - 1;
      end loop;
      if Last - First + 1 not in 2..64 then
        return "";
      end if;
      declare
        Candidate : Str renames Header (First..Last);
        Address   : IP_Address;
        Valid     : Boolean;
        Colon     : Natural := 0;
        Colons    : Natural := 0;
      begin
        IO.Addresses.Parse_Address (Candidate, Address, Valid);
        if not Valid then
          for Index in Candidate'Range loop
            if Candidate (Index) = ':' then
              Colon  := Index;
              Colons := Colons + 1;
            end if;
          end loop;
          if Colon > Candidate'First + 1 and then Candidate (Candidate'First) = '['
            and then Candidate (Colon - 1) = ']'
          then
            IO.Addresses.Parse_Address (Candidate (Candidate'First..Colon - 1), Address, Valid);
          elsif Colons = 1 and then Colon > Candidate'First then
            IO.Addresses.Parse_Address (Candidate (Candidate'First..Colon - 1), Address, Valid);
            Valid := Valid and then IO.Addresses."=" (IO.Addresses.Family_Of (Address), IO.Addresses.Version_4);
          end if;
        end if;
        return (if Valid then IO.Addresses.Image (IO.Addresses.Unmapped (Address)) else "");
      end;
    end;

  procedure Begin_Request (This : in out Exchange; Peer : IP_Address; Request : Requests.Request) is
    PATH : constant Str := Requests.Path (Request);
    begin
      This.Trace := Log.Start_Trace (Requests.Header (Request, "X-Request-Id"),
                                     Requests.Header (Request, "traceparent"),
                                     Trust_Callers => Active_Settings.Trust_Trace);
      This.Pending_Log := True;
      This.Parsed      := True;
      This.Route_Index := 0;
      This.Requests_Seen := (if This.Requests_Seen = Natural'Last then 1 else This.Requests_Seen + 1);
      This.Log_Verb    := Requests.Verb (Request);
      This.Path_Length := Natural'Min (PATH'Length, This.Log_Path'Length);
      This.Log_Path (1..This.Path_Length) := PATH (PATH'First..PATH'First + This.Path_Length - 1);
      This.Started     := OS.Monotonic;
      This.Span_Started := (if Spans.Recording (This.Trace) then Spans.Now else 0);
      Set_Client (This, IO.Addresses.Image (Peer));
      if Active_Settings.Behind_Proxy then
        declare
          FORWARDED : constant Str := Forwarded_Client (Requests.Header (Request, "X-Forwarded-For"));
        begin
          if FORWARDED'Length > 0 then
            Set_Client (This, FORWARDED);
          end if;
        end;
      end if;
    end;

  procedure Begin_Unparsed (This : in out Exchange; Peer : IP_Address) is
    begin
      This.Trace       := Log.Start_Trace ("", "", Trust_Callers => False);
      This.Pending_Log := True;
      This.Parsed      := False;
      This.Path_Length := 0;
      This.Route_Index := 0;
      This.Started     := OS.Monotonic;
      This.Span_Started := (if Spans.Recording (This.Trace) then Spans.Now else 0);
      Set_Client (This, IO.Addresses.Image (Peer));
    end;

  procedure Record_Request (This : in out Exchange; Status : Status_Code; Elapsed : Duration) is
    ROUTES : constant Route_Metrics_Access := By_Route;
    begin
      if ROUTES /= null and then This.Route_Index in ROUTES'Range then
        Metrics.Add (ROUTES (This.Route_Index).Requests (Natural (Status) / 100));
        Metrics.Observe (ROUTES (This.Route_Index).Latency, Elapsed);
      end if;
      if This.Span_Started /= 0 then
        declare
          Item : Spans.Finished_Span;
          ROUTE : constant Str :=
            (if This.Route_Index > 0 and then Active_Routes /= null
             then Routers.Pattern (Active_Routes.all, This.Route_Index) else "");
          VERB : constant Str := (if This.Parsed then Method_Name (This.Log_Verb) else "HTTP");
        begin
          Item.Trace   := This.Trace;
          Item.Kind    := Spans.Server;
          Item.Started := This.Span_Started;
          Item.Ended   := This.Span_Started + Spans.Unix_Nanoseconds (Long_Float (Elapsed) * 1.0E9);
          Item.Failed  := Status >= 500;
          Item.Verb    := This.Log_Verb;
          Item.Status  := Natural (Status);
          Spans.Put (Item.Name, Item.Name_Length, (if ROUTE'Length > 0 then VERB & " " & ROUTE else VERB));
          Spans.Put (Item.Route, Item.Route_Length, ROUTE);
          Spans.Put (Item.Path, Item.Path_Length, This.Log_Path (1..This.Path_Length));
          This.Span_Started := 0;
          Spans.Finish (Item);
        end;
      end if;
    end;

  procedure Access_Log (This : in out Exchange; Status : Status_Code; Bytes : Natural; Kind : Str := "") is
    ELAPSED : constant Duration   := OS.Monotonic - This.Started;
    LEVEL   : constant Logs.Level := (if Status >= 500 then Logs.Error_Level else Logs.Info_Level);
    begin
      This.Pending_Log := False;
      Record_Request (This, Status, ELAPSED);
      if not Active_Settings.Access_Log or else not Logs.Enabled (LEVEL) then
        return;
      end if;
      declare
        Line       : Logs.Line_Builder (Capacity => 2048);
        REQUEST_ID : constant Str := Log.Request_Id (This.Trace);
      begin
        Logs.Start (Line, LEVEL, "request");
        if REQUEST_ID'Length > 0 then
          Logs.Add (Line, "request_id", REQUEST_ID);
          if REQUEST_ID /= Log.Trace_Id (This.Trace) then
            Logs.Add (Line, "trace_id", Log.Trace_Id (This.Trace));
          end if;
        end if;
        Logs.Add (Line, "method", (if This.Parsed then Method_Name (This.Log_Verb) else "-"));
        Logs.Add (Line, "path", (if This.Parsed then Str'(This.Log_Path (1..This.Path_Length)) else "-"));
        Logs.Add (Line, "status", Long (Status));
        Logs.Add (Line, "bytes", Long (Bytes));
        Logs.Add (Line, "ms", ELAPSED);
        Logs.Add (Line, "client", This.Client (1..This.Client_Length));
        if Kind'Length > 0 then
          Logs.Add (Line, "kind", Kind);
        end if;
        if This.Link_Number > 0 and then Logs.Enabled (Logs.Debug_Level) then
          Logs.Add (Line, "connection", Link_Name (This.Link_Reactor, This.Link_Number));
          Logs.Add (Line, "nth", Long (This.Requests_Seen));
        end if;
        Logs.Write (Line);
      end;
    end;

  procedure Drop_Held (This : in out Connection) is
    Item : Job_Access := This.Held_First;
    Next : Job_Access;
    begin
      while Item /= null loop
        Next := Item.Next;
        Free (Item);
        Item := Next;
      end loop;
      This.Held_First := null;
      This.Held_Last  := null;
    end;

  procedure Set_Live (Owner : Reactor_State; Slot : Positive; Live_Now : Boolean) is
    begin
      Live (Owner.Id) (Slot) := Live_Value (if Live_Now then Owner.Slots (Slot).Generation + 1 else 0);
    end;

  ------------------
  -- HTTP/2 Lanes --
  ------------------

  HTTP_2_FILL : constant := 65_536;

  procedure Set_Lane_Live (Owner : Reactor_State; Slot : Positive; Place : Http_2.Lane; Stream : Http_2.Stream_Id) is
    begin
      Lanes (Owner.Id) (Slot).Streams (Place) := Lane_Stream (Stream);
    end;

  procedure Drop_Held (Item : in out Lane_State) is
    Held : Job_Access := Item.Held_First;
    Next : Job_Access;
    begin
      while Held /= null loop
        Next := Held.Next;
        Free (Held);
        Held := Next;
      end loop;
      Item.Held_First := null;
      Item.Held_Last  := null;
    end;

  procedure End_Lane (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Abandoned : Boolean) is
    Item : Lane_State renames Owner.Slots (Slot).Link.Lanes (Place);
    begin
      if Abandoned and then Item.Log.Pending_Log then
        Access_Log (Item.Log, CLIENT_CLOSED, 0, "abandoned");
      end if;
      if Item.Body_Open then
        Lanes (Owner.Id) (Slot).Pipes (Place).Break (CLIENT_CLOSED);
      end if;
      Drop_Held (Item);
      Set_Lane_Live (Owner, Slot, Place, 0);
      Item.Stream          := 0;
      Item.Busy            := False;
      Item.Streaming       := False;
      Item.Heartbeat       := False;
      Item.Body_Open       := False;
      Item.Log.Pending_Log := False;
    end;

  procedure Close_Connection (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if not This.Open then
        return;
      end if;
      if This.Mode = Http_2_Mode then
        for Place in Http_2.Lane loop
          if This.Link.Lanes (Place).Stream /= 0 then
            End_Lane (Owner, Slot, Place, Abandoned => True);
          end if;
        end loop;
        Http_2.Free (This.Link.Session);
      end if;
      This.Fresh := False;
      Set_Live (Owner, Slot, False);
      if This.Current.Pending_Log then
        Access_Log (This.Current, CLIENT_CLOSED, 0, "abandoned");
      end if;
      if This.Mode = Socket_Mode and then This.Endpoint > 0 then
        declare
          CLIENT : constant Connection_Id :=
            (Reactor => Owner.Id, Slot => Slot, Generation => This.Generation, Stream => 0);
        begin
          if Endpoints (This.Endpoint).Run = Routers.On_Reactor then
            Deliver_Close (This.Endpoint, CLIENT);
          else
            declare
              Item     : Job_Access := new Job;
              Accepted : Boolean;
            begin
              Item.Kind       := Socket_Closed;
              Item.Endpoint   := This.Endpoint;
              Item.Reactor    := Owner.Id;
              Item.Slot       := Slot;
              Item.Generation := This.Generation;
              Work_Queue.Push (Item, Accepted);
              if not Accepted then
                Deliver_Close (Item.Endpoint, CLIENT);
                Free (Item);
              end if;
            end;
          end if;
        end;
      end if;
      if This.Streaming then
        Pipes (Owner.Id) (Slot).Break (CLIENT_CLOSED);
      end if;
      This.Streaming    := False;
      This.Decoding     := False;
      This.Body_Routed  := False;
      This.Body_Blocked := False;
      Metrics.Add (Open_Connections (This.Mode), -1);
      if Logs.Enabled (Logs.Debug_Level) then
        declare
          Line : Logs.Line_Builder (Capacity => 512);
        begin
          Logs.Start (Line, Logs.Debug_Level, "connection closed");
          Logs.Add (Line, "connection", Link_Name (This.Current.Link_Reactor, This.Current.Link_Number));
          Logs.Add (Line, "mode", (case This.Mode is
                                   when Http_Mode   => "http",      when Stream_Mode => "event stream",
                                   when Socket_Mode => "websocket", when Http_2_Mode => "http/2"));
          Logs.Add (Line, "by", (if This.Peer_Done then "client"
                                 elsif Owner.Now - This.Last_Activity >= Active_Settings.Idle_Timeout then "idle"
                                 else "server"));
          Logs.Add (Line, "requests", Long (This.Current.Requests_Seen));
          Logs.Add (Line, "open_ms", Long (Owner.Now - This.Opened_At));
          Logs.Add (Line, "open", Total_Open);
          Logs.Add (Line, "streams", Metrics.Value (Open_Connections (Stream_Mode)));
          Logs.Write (Line);
        end;
      end if;
      This.Mode         := Http_Mode;
      This.Endpoint     := 0;
      This.Heartbeat    := False;
      This.Message_Open := False;
      Free (This.Message);
      Drop_Held (This);
      Unwatch (Owner.Events, This.Socket);
      Tls.Free (This.Channel);
      Close (This.Socket);
      Owner.By_Socket.Exclude (This.Socket);
      This.Socket      := NO_DESCRIPTOR;
      This.Open        := False;
      This.Busy        := False;
      This.Generation  := This.Generation + 1;
      This.Output_Sent := 0;
      Free (This.Input);
      Free (This.Output);
      Owner.Free_Total := Owner.Free_Total + 1;
      Owner.Free_Slots (Owner.Free_Total) := Slot;
      Owner.Active := Owner.Active - 1;
    end;

  procedure Flush_Output (Owner : in out Reactor_State; Slot : Positive) is
    This    : Connection renames Owner.Slots (Slot).all;
    Count   : Integer;
    Done    : Natural;
    Result  : Tls.Outcome;
    Failure : Error;
    begin
      This.Wants_Write := False;
      <<Refill>>
      while This.Open and then Output_Pending (This) loop
        declare
          Rest : Str renames This.Output.Data (This.Output_Sent + 1..This.Output.Length);
        begin
          if Tls.Is_Active (This.Channel) then
            Tls.Send (This.Channel, Rest, Done, Result);
            case Result is
              when Tls.Done =>
                This.Output_Sent := This.Output_Sent + Done;
              when Tls.Want_Write | Tls.Want_Read =>
                This.Wants_Write := Result = Tls.Want_Write;
                exit;
              when Tls.Closed | Tls.Failed =>
                Close_Connection (Owner, Slot);
                return;
            end case;
          else
            Send (This.Socket, Rest, Count, Failure);
            if Count >= 0 then
              This.Output_Sent := This.Output_Sent + Count;
            elsif Failure.Kind = Would_Block then
              This.Wants_Write := True;
              exit;
            elsif Failure.Kind /= Interrupted then
              Close_Connection (Owner, Slot);
              return;
            end if;
          end if;
        end;
      end loop;

      if not Output_Pending (This) then
        This.Output_Sent := 0;
        if Capacity (This.Output) > KEEP_OUTPUT_CAPACITY then
          Free (This.Output);
        else
          Clear (This.Output);
        end if;
        if This.Mode = Http_2_Mode and then not This.Close_After then
          Http_2.Fill (This.Link.Session, This.Output, HTTP_2_FILL);
          if This.Output.Length > 0 then
            goto Refill;
          end if;
        end if;
        if This.Close_After and then not This.Busy then
          Close_Connection (Owner, Slot);
          return;
        end if;
      end if;
      Update_Interest (Owner, This);
    end;

  -------------
  -- Framing --
  -------------

  function Hex_Image (Value : Natural) return Str is
    DIGITS_OF : constant Str := "0123456789abcdef";
    Result    : Str (1..16);
    First     : Positive     := Result'Last + 1;
    Rest      : Natural      := Value;
    begin
      loop
        First := First - 1;
        Result (First) := DIGITS_OF (Rest mod 16 + 1);
        Rest := Rest / 16;
        exit when Rest = 0;
      end loop;
      return Result (First..Result'Last);
    end;

  procedure Append_Chunk (Into : in out Buffer; Data : Str) is
    begin
      if Data'Length > 0 then
        Append (Into, Hex_Image (Data'Length) & CRLF);
        Append (Into, Data);
        Append (Into, CRLF);
      end if;
    end;

  procedure Append_Frame (Into : in out Buffer; Opcode : Natural; Data : Str) is
    LENGTH : constant Natural := Data'Length;
    begin
      Append (Into, Char'Val (16#80# + Opcode));
      if LENGTH < 126 then
        Append (Into, Char'Val (LENGTH));
      elsif LENGTH < 65_536 then
        Append (Into, Char'Val (126));
        Append_Big_Endian (Into, Unsigned_16 (LENGTH));
      else
        Append (Into, Char'Val (127));
        Append_Big_Endian (Into, Unsigned_64 (LENGTH));
      end if;
      Append (Into, Data);
    end;

  function Close_Payload (Code : Natural) return Str is
    (Char'Val (Code / 256), Char'Val (Code mod 256));

  procedure Close_Socket (Owner : in out Reactor_State; Slot : Positive; Code : Natural) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if not This.Close_After then
        Append_Frame (This.Output, Frames.CLOSE, Close_Payload (Code));
        This.Close_After := True;
        Set_Live (Owner, Slot, False);
      end if;
      Flush_Output (Owner, Slot);
    end;

  procedure End_Stream (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if not This.Close_After then
        Append (This.Output, "0" & CRLF & CRLF);
        This.Close_After := True;
        Set_Live (Owner, Slot, False);
      end if;
      Flush_Output (Owner, Slot);
    end;

  procedure Deliver_Push (Owner : in out Reactor_State; Slot : Positive; Item : Job) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if not This.Open or else This.Close_After then
        return;
      end if;
      case This.Mode is
        when Http_Mode | Http_2_Mode =>
          null;
        when Stream_Mode =>
          if Item.Kind = Push_Close then
            End_Stream (Owner, Slot);
            return;
          end if;
          Append_Chunk (This.Output, Content (Item.Data));
        when Socket_Mode =>
          if Item.Kind = Push_Close then
            Close_Socket (Owner, Slot, 1000);
            return;
          end if;
          Append_Frame (This.Output, (if Item.Binary then Frames.BINARY else Frames.TEXT), Content (Item.Data));
          Metrics.Add (Messages_Out);
      end case;
      if This.Output.Overflowed or else This.Output.Length - This.Output_Sent > MAX_PENDING_OUTPUT then
        Metrics.Add (Slow_Dropped);
        Close_Connection (Owner, Slot);
        return;
      end if;
      This.Last_Output := Owner.Now;
      Flush_Output (Owner, Slot);
    end;

  procedure Respond (Owner      : in out Reactor_State;
                     Slot       : Positive;
                     Response   : in out Responses.Response;
                     Keep_Alive : Boolean;
                     Is_Head    : Boolean) is
    This   : Connection renames Owner.Slots (Slot).all;
    Now    : Times.Unix_Seconds;
    Status : Status_Code := Response.Status;
    Bytes  : Natural     := (if Is_Head then 0 else Response.Content.Length);
    KIND   : constant Str :=
      (if Response.Mode = STREAM and then not Is_Head then "stream"
       elsif Response.Mode = UPGRADE and then Response.Status = 101 then "websocket" else "");
    begin
      if This.Current.Pending_Log and then This.Current.Trace.Id_Length > 0 and then Responses.Valid (Response) then
        Responses.Set_Header (Response, "X-Request-Id", Log.Request_Id (This.Current.Trace));
      end if;
      This.Close_After := This.Close_After or else not Keep_Alive or else Response.Close or else Stopping
                    or else not Responses.Valid (Response);
      IO.Process.Read_Clock (Now);
      if not Responses.Valid (Response) or else Response.Headers.Overflowed or else Response.Content.Overflowed then
        declare
          Failed : Responses.Response;
        begin
          Responses.Fail (Failed, INTERNAL_SERVER_ERROR);
          Responses.Write_Head (Failed, This.Output, Now, Keep_Alive => False);
          Append (This.Output, Content (Failed.Content));
          Status := INTERNAL_SERVER_ERROR;
          Bytes  := Failed.Content.Length;
          Responses.Free (Failed);
        end;
        Logs.Error ("a response was too large or malformed", Log.Trace_Fields (This.Current.Trace));
        Set_Live (Owner, Slot, False);
      elsif Response.Mode = STREAM and then not Is_Head then
        Responses.Write_Head (Response, This.Output, Now, Keep_Alive => True);
        Append_Chunk (This.Output, Content (Response.Content));
        Change_Mode (This, Stream_Mode);
        if Logs.Enabled (Logs.Debug_Level) then
          declare
            Line : Logs.Line_Builder (Capacity => 512);
          begin
            Logs.Start (Line, Logs.Debug_Level, "event stream opened");
            Logs.Add (Line, "connection", Link_Name (This.Current.Link_Reactor, This.Current.Link_Number));
            Logs.Add (Line, "open", Total_Open);
            Logs.Add (Line, "streams", Metrics.Value (Open_Connections (Stream_Mode)));
            Logs.Write (Line);
          end;
        end if;
        This.Heartbeat   := Response.Heartbeat;
        This.Close_After := False;
        Set_Live (Owner, Slot, True);
      elsif Response.Mode = UPGRADE and then Response.Status = 101
        and then Response.Endpoint in 1..Endpoint_Total
      then
        Responses.Write_Head (Response, This.Output, Now, Keep_Alive => True);
        Change_Mode (This, Socket_Mode);
        This.Endpoint    := Response.Endpoint;
        This.Close_After := False;
        This.Ping_Sent   := False;
        Set_Live (Owner, Slot, True);
      else
        Responses.Write_Head (Response, This.Output, Now, Keep_Alive => not This.Close_After);
        if not Is_Head then
          Append (This.Output, Content (Response.Content));
        end if;
        if This.Mode = Http_Mode then
          Set_Live (Owner, Slot, False);
        end if;
      end if;

      if This.Current.Pending_Log then
        Access_Log (This.Current, Status, Bytes, KIND);
      end if;
      if This.Output.Overflowed then
        Close_Connection (Owner, Slot);
        return;
      end if;
      This.Last_Activity := Owner.Now;
      This.Last_Output   := Owner.Now;

      declare
        Item : Job_Access := This.Held_First;
        Next : Job_Access;
      begin
        This.Held_First := null;
        This.Held_Last  := null;
        while Item /= null loop
          Next := Item.Next;
          if This.Open and then This.Mode /= Http_Mode then
            Deliver_Push (Owner, Slot, Item.all);
          end if;
          Free (Item);
          Item := Next;
        end loop;
      end;
      if This.Open then
        Flush_Output (Owner, Slot);
      end if;
    end;

  procedure Respond_Status (Owner : in out Reactor_State; Slot : Positive; Status : Status_Code; Close : Boolean) is
    Answer : Responses.Response;
    begin
      Responses.Fail (Answer, Status);
      Answer.Close := Close;
      Respond (Owner, Slot, Answer, Keep_Alive => not Close, Is_Head => False);
      Responses.Free (Answer);
    end;

  ------------------------
  -- HTTP/2 Connections --
  ------------------------

  procedure Begin_Http_2 (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if This.Link = null then
        This.Link := new Http_2_State;
      end if;
      if Lanes (Owner.Id) = null then
        Lanes (Owner.Id) := new Lane_Slots'(Owner.Slots'Range => null);
      end if;
      if Lanes (Owner.Id) (Slot) = null then
        Lanes (Owner.Id) (Slot) := new Lane_Record;
      end if;
      This.Fresh := False;
      Change_Mode (This, Http_2_Mode);
      Set_Live (Owner, Slot, True);
      Http_2.Start (This.Link.Session, Parse_Limits, This.Output);
    end;

  function Lane_Pipe (Owner : Reactor_State; Slot : Positive; Place : Http_2.Lane) return Pipe_Access is
    Lane_Pipes : Lane_Record renames Lanes (Owner.Id) (Slot).all;
    begin
      if Lane_Pipes.Pipes (Place) = null then
        Lane_Pipes.Pipes (Place) := New_Pipe;
      end if;
      return Lane_Pipes.Pipes (Place);
    end;

  procedure Deliver_Lane_Push (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Item : Job) is
    This : Connection renames Owner.Slots (Slot).all;
    Lane : Lane_State renames This.Link.Lanes (Place);
    begin
      if not Lane.Streaming then
        return;
      end if;
      if Item.Kind = Push_Close then
        Http_2.Finish (This.Link.Session, Place);
        End_Lane (Owner, Slot, Place, Abandoned => False);
        return;
      end if;
      Http_2.Push (This.Link.Session, Place, Content (Item.Data));
      Lane.Last_Output := Owner.Now;
      if Http_2.Pending_Data (This.Link.Session) > MAX_PENDING_OUTPUT then
        Metrics.Add (Slow_Dropped);
        Close_Connection (Owner, Slot);
      end if;
    end;

  procedure Respond_Http_2 (Owner    : in out Reactor_State;
                            Slot     : Positive;
                            Place    : Http_2.Lane;
                            Response : in out Responses.Response) is
    This      : Connection renames Owner.Slots (Slot).all;
    Lane      : Lane_State renames This.Link.Lanes (Place);
    Now       : Times.Unix_Seconds;
    Status    : Status_Code := Response.Status;
    Streaming : Boolean     := Response.Mode = STREAM and then not Lane.Is_Head;
    Lines     : Buffer;
    Length    : Long;
    Bytes     : Natural;
    begin
      if Lane.Log.Pending_Log and then Lane.Log.Trace.Id_Length > 0 and then Responses.Valid (Response) then
        Responses.Set_Header (Response, "X-Request-Id", Log.Request_Id (Lane.Log.Trace));
      end if;
      if not Responses.Valid (Response) or else Response.Headers.Overflowed or else Response.Content.Overflowed
        or else (Response.Mode = UPGRADE and then Response.Status = 101)
      then
        Logs.Error ("a response was too large or malformed, or an upgrade over HTTP/2",
                    Log.Trace_Fields (Lane.Log.Trace));
        Responses.Free (Response);
        Responses.Fail (Response, INTERNAL_SERVER_ERROR);
        Status    := INTERNAL_SERVER_ERROR;
        Streaming := False;
      end if;

      IO.Process.Read_Clock (Now);
      Append (Lines, "Date: ");
      Append (Lines, Times.Http_Date (Now));
      Append (Lines, CRLF);
      Append (Lines, Content (Response.Headers));
      Bytes  := (if Lane.Is_Head then 0 else Response.Content.Length);
      Length := (if Streaming or else Status < 200 or else Status in NO_CONTENT | NOT_MODIFIED then -1
                 else Long (Response.Content.Length));
      if Lane.Is_Head then
        Clear (Response.Content);
      end if;
      Http_2.Respond (This.Link.Session, Place, Status, Content (Lines), Response.Content, Length,
                      Finished => not Streaming, Output => This.Output);
      Free (Lines);
      if Lane.Log.Pending_Log then
        Access_Log (Lane.Log, Status, Bytes, (if Streaming then "stream" else ""));
      end if;
      This.Last_Activity := Owner.Now;
      Lane.Busy := False;

      if Streaming then
        Lane.Streaming   := True;
        Lane.Heartbeat   := Response.Heartbeat;
        Lane.Last_Output := Owner.Now;
        declare
          Held : Job_Access := Lane.Held_First;
          Next : Job_Access;
        begin
          Lane.Held_First := null;
          Lane.Held_Last  := null;
          while Held /= null loop
            Next := Held.Next;
            if This.Open and then Lane.Streaming then
              Deliver_Lane_Push (Owner, Slot, Place, Held.all);
            end if;
            Free (Held);
            Held := Next;
          end loop;
        end;
      else
        End_Lane (Owner, Slot, Place, Abandoned => False);
      end if;
    end;

  procedure Respond_Http_2_Status (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Status : Status_Code) is
    Answer : Responses.Response;
    begin
      Responses.Fail (Answer, Status);
      Respond_Http_2 (Owner, Slot, Place, Answer);
      Responses.Free (Answer);
    end;

  procedure Feed_Lane (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane) is
    This  : Connection renames Owner.Slots (Slot).all;
    Lane  : Lane_State renames This.Link.Lanes (Place);
    Pipe  : Body_Pipe renames Lanes (Owner.Id) (Slot).Pipes (Place).all;
    Taken : Natural;
    begin
      declare
        DATA : constant Str := Http_2.Received (This.Link.Session, Place);
      begin
        if DATA'Length > 0 then
          Pipe.Put (DATA, Taken);
          Http_2.Take_Body (This.Link.Session, Place, Taken, This.Output);
        end if;
      end;
      if Http_2.Body_Too_Long (This.Link.Session, Place) then
        Pipe.Break (PAYLOAD_TOO_LARGE);
        Lane.Body_Open := False;
      elsif Http_2.Body_Ended (This.Link.Session, Place) then
        Pipe.Finish;
        Lane.Body_Open := False;
      end if;
    end;

  procedure Start_Lane (This    : in out Connection;
                        Place   : Http_2.Lane;
                        Stream  : Http_2.Stream_Id;
                        Request : in out Requests.Request) is
    Lane : Lane_State renames This.Link.Lanes (Place);
    begin
      Lane.Stream  := Stream;
      Lane.Is_Head := Requests.Verb (Request) = Head;
      Begin_Request (Lane.Log, This.Peer, Request);
      Requests.Set_Client_Address (Request, Lane.Log.Client (1..Lane.Log.Client_Length));
    end;

  procedure Run_Lane (Owner : in out Reactor_State;
                      Slot  : Positive;
                      Place : Http_2.Lane;
                      Item  : in out Job_Access;
                      Route : Routers.Route_Match) is
    This : Connection renames Owner.Slots (Slot).all;
    Lane : Lane_State renames This.Link.Lanes (Place);
    CLIENT   : constant Connection_Id :=
      (Reactor => Owner.Id, Slot => Slot, Generation => This.Generation, Stream => Natural (Lane.Stream));
    Accepted : Boolean;
    begin
      Lane.Busy := True;
      Set_Lane_Live (Owner, Slot, Place, Lane.Stream);
      if Route.Run = Routers.On_Reactor then
        Call (Route.Action, Item.Request, Item.Response, REACTOR_TASK, CLIENT, Lane.Log.Trace);
        Respond_Http_2 (Owner, Slot, Place, Item.Response);
        Free (Item);
        return;
      end if;
      Item.Action     := Route.Action;
      Item.Reactor    := Owner.Id;
      Item.Slot       := Slot;
      Item.Generation := This.Generation;
      Item.Stream     := Natural (Lane.Stream);
      Item.Trace      := Lane.Log.Trace;
      Work_Queue.Push (Item, Accepted);
      if not Accepted then
        Free (Item);
        Metrics.Add (Rejected);
        Respond_Http_2_Status (Owner, Slot, Place, SERVICE_UNAVAILABLE);
      end if;
    end;

  procedure Dispatch_Http_2 (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Stream : Http_2.Stream_Id) is
    This  : Connection renames Owner.Slots (Slot).all;
    Lane  : Lane_State renames This.Link.Lanes (Place);
    Item  : Job_Access := new Job;
    Bytes : Buffer;
    Valid : Boolean;
    Route : Routers.Route_Match;
    begin
      Lane := (others => <>);
      Lane.Stream := Stream;
      Http_2.Take_Request (This.Link.Session, Place, Bytes);
      Requests.Load (Item.Request, Bytes, Valid);
      Free (Bytes);
      if not Valid then
        Free (Item);
        Begin_Unparsed (Lane.Log, This.Peer);
        Respond_Http_2_Status (Owner, Slot, Place, BAD_REQUEST);
        return;
      end if;
      Start_Lane (This, Place, Stream, Item.Request);
      Routers.Find (Active_Routes.all, Item.Request, Route);
      Lane.Log.Route_Index := Route.Index;
      if Route.Action = null then
        Free (Item);
        Respond_Http_2_Status (Owner, Slot, Place, (if Route.Path_Matched then METHOD_NOT_ALLOWED else NOT_FOUND));
        return;
      end if;
      if Route.Body_Mode = Routers.Streamed then
        Requests.Set_Streamed (Item.Request);
        declare
          PIPE : constant Pipe_Access := Lane_Pipe (Owner, Slot, Place);
        begin
          PIPE.Open (This.Generation, Natural (Stream));
          PIPE.Finish;
        end;
      end if;
      Run_Lane (Owner, Slot, Place, Item, Route);
    end;

  procedure Route_Http_2_Body (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Stream : Http_2.Stream_Id) is
    This  : Connection renames Owner.Slots (Slot).all;
    Lane  : Lane_State renames This.Link.Lanes (Place);
    Item  : Job_Access := new Job;
    Bytes : Buffer;
    Valid : Boolean;
    Route : Routers.Route_Match;
    begin
      Append (Bytes, Http_2.Head (This.Link.Session, Place));
      Append (Bytes, CRLF);
      Requests.Load_Head (Item.Request, Bytes, Valid);
      Free (Bytes);
      if Valid then
        Routers.Find (Active_Routes.all, Item.Request, Route);
      end if;
      if not Valid or else Route.Action = null or else Route.Body_Mode = Routers.Buffered then
        Free (Item);
        Http_2.Buffer_Body (This.Link.Session, Place, This.Output);
        return;
      end if;

      Http_2.Stream_Body (This.Link.Session, Place);
      Lane := (others => <>);
      Start_Lane (This, Place, Stream, Item.Request);
      Lane.Log.Route_Index := Route.Index;
      Lane_Pipe (Owner, Slot, Place).Open (This.Generation, Natural (Stream));
      Lane.Body_Open := True;
      Route.Run := Routers.On_Worker;
      Run_Lane (Owner, Slot, Place, Item, Route);
      if This.Open and then Lane.Body_Open and then Http_2.Holds (This.Link.Session, Place, Stream) then
        Feed_Lane (Owner, Slot, Place);
      end if;
    end;

  procedure Handle_Http_2_Events (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    Item : Http_2.Event;
    begin
      while This.Open loop
        Http_2.Next_Event (This.Link.Session, Item);
        exit when Item.Kind = Http_2.No_Event;
        declare
          Lane : Lane_State renames This.Link.Lanes (Item.Place);
          HELD : constant Boolean := Http_2.Holds (This.Link.Session, Item.Place, Item.Stream);
        begin
          case Item.Kind is
            when Http_2.No_Event =>
              null;
            when Http_2.Head_Ready =>
              if HELD then
                if Route_Bodies then
                  Route_Http_2_Body (Owner, Slot, Item.Place, Item.Stream);
                else
                  Http_2.Buffer_Body (This.Link.Session, Item.Place, This.Output);
                end if;
              end if;
            when Http_2.Request_Ready =>
              if HELD then
                Dispatch_Http_2 (Owner, Slot, Item.Place, Item.Stream);
              end if;
            when Http_2.Refused =>
              if HELD then
                Lane := (others => <>);
                Lane.Stream := Item.Stream;
                Begin_Unparsed (Lane.Log, This.Peer);
                Respond_Http_2_Status (Owner, Slot, Item.Place, Item.Status);
              end if;
            when Http_2.Body_Ready =>
              if HELD and then Lane.Stream = Item.Stream and then Lane.Body_Open then
                Feed_Lane (Owner, Slot, Item.Place);
              end if;
            when Http_2.Stream_Reset =>
              if Lane.Stream = Item.Stream then
                End_Lane (Owner, Slot, Item.Place, Abandoned => True);
              end if;
          end case;
        end;
      end loop;
    end;

  procedure Settle_Http_2 (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if not This.Open then
        return;
      end if;
      if Http_2.Failed (This.Link.Session) then
        This.Close_After := True;
        Clear (This.Input);
      elsif This.Peer_Done
        or else (Http_2.Going_Away (This.Link.Session) and then Http_2.Open_Streams (This.Link.Session) = 0)
      then
        This.Close_After := True;
      end if;
      Flush_Output (Owner, Slot);
    end;

  procedure Process_Http_2 (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    Used : Natural;
    begin
      if This.Input.Length > 0 and then not This.Close_After then
        Http_2.Receive (This.Link.Session, This.Input.Data (1..This.Input.Length), Owner.Now, Used, This.Output);
        if Used > 0 then
          Consume (This.Input, Used);
          This.Last_Activity := Owner.Now;
        end if;
      end if;
      Handle_Http_2_Events (Owner, Slot);
      Settle_Http_2 (Owner, Slot);
    end;

  procedure Dispatch_Message (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    Item : Job_Access := new Job;
    begin
      Item.Kind       := Socket_Message;
      Item.Endpoint   := This.Endpoint;
      Item.Binary     := This.Message_Kind;
      Item.Data       := This.Message;
      This.Message    := (others => <>);
      Item.Reactor    := Owner.Id;
      Item.Slot       := Slot;
      Item.Generation := This.Generation;
      Item.Trace      := This.Current.Trace;
      Metrics.Add (Messages_In);
      if Endpoints (This.Endpoint).Run = Routers.On_Reactor then
        if not Deliver_Message (Item.all, REACTOR_TASK) then
          Close_Socket (Owner, Slot, 1011);
        end if;
        Free (Item);
      else
        declare
          Accepted : Boolean;
        begin
          Work_Queue.Push (Item, Accepted);
          if Accepted then
            This.Busy := True;
            Update_Interest (Owner, This);
          else
            Free (Item);
            Metrics.Add (Rejected);
            Close_Socket (Owner, Slot, 1013);
          end if;
        end;
      end if;
    end;

  procedure Process_Frames (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    LARGEST : constant Natural :=
      Natural'Min (Endpoints (This.Endpoint).Max_Message,
                   Active_Settings.Limits.Max_Head_Length + Active_Settings.Limits.Max_Body_Length - 14);
    begin
      while This.Open and then not This.Busy and then not This.Close_After and then This.Input.Length >= 2 loop
        declare
          Data : Str renames This.Input.Data (1..This.Input.Length);
          HEAD : constant Frames.Frame_Head := Frames.Read_Head (Data, LARGEST);
        begin
          case HEAD.Outcome is
            when Frames.Short =>
              exit;
            when Frames.Refused =>
              Close_Socket (Owner, Slot, HEAD.Close_Code);
              return;
            when Frames.Whole_Head =>
              null;
          end case;
          if This.Message_Open and then HEAD.Kind = Frames.CONTINUATION
            and then Long (This.Message.Length) + Long (HEAD.Payload_Length)
                  > Long (LARGEST)
          then
            Close_Socket (Owner, Slot, 1009);
            return;
          end if;

          declare
            TOTAL  : constant Positive := Frames.Total_Length (HEAD);
            FINAL  : constant Boolean  := HEAD.Final;
            OPCODE : constant Natural  := HEAD.Kind;
          begin
            if Data'Length < TOTAL then
              Reserve (This.Input, TOTAL - This.Input.Length);
              exit;
            end if;
            declare
              PAYLOAD : constant Str := Frames.Unmasked (Data, HEAD);
            begin
              Consume (This.Input, TOTAL);
              This.Last_Activity := Owner.Now;
              This.Ping_Sent     := False;

              case OPCODE is
                when Frames.CONTINUATION | Frames.TEXT | Frames.BINARY =>
                  if (OPCODE = 0) /= This.Message_Open then
                    Close_Socket (Owner, Slot, 1002);
                    return;
                  end if;
                  if OPCODE /= 0 then
                    This.Message_Open := True;
                    This.Message_Kind := OPCODE = Frames.BINARY;
                    Clear (This.Message);
                  end if;
                  Append (This.Message, PAYLOAD);
                  if FINAL then
                    This.Message_Open := False;
                    if not This.Message_Kind and then not Encoding.Valid_Utf8 (Content (This.Message)) then
                      Close_Socket (Owner, Slot, 1007);
                      return;
                    end if;
                    Dispatch_Message (Owner, Slot);
                  end if;
                when Frames.CLOSE =>
                  Close_Socket (Owner, Slot, (if PAYLOAD'Length >= 2 then Char'Pos (PAYLOAD (1)) * 256 + Char'Pos (PAYLOAD (2))
                                              else 1000));
                  return;
                when Frames.PING =>
                  Append_Frame (This.Output, Frames.PONG, PAYLOAD);
                  Flush_Output (Owner, Slot);
                when Frames.PONG =>
                  null;
                when others =>
                  Close_Socket (Owner, Slot, 1002);
                  return;
              end case;
            end;
          end;
        end;
      end loop;
    end;

  --------------------
  -- Request Bodies --
  --------------------

  function Framing_For (Limit : Parser.Body_Size) return Natural is
    (Natural (Parser.Body_Size'Min (Parser.Body_Size (Natural'Last / 2),
                                    Parser.Body_Size (Active_Settings.Limits.Max_Head_Length) + Limit / 16)));

  procedure Decode_Chunks (This : in out Connection) is
    Scan     : Positive := This.Chunk_Kept + 1;
    Consumed : Natural;
    Content  : Encoding.Span;
    Size     : Natural;
    begin
      while Scan <= This.Input.Length and then This.Chunk.State not in Chunked.Done | Chunked.Failed loop
        Chunked.Decode (This.Chunk, This.Input.Data (Scan..This.Input.Length), Consumed, Content);
        Size := Encoding.Length (Content);
        if Size > 0 then
          This.Input.Data (This.Chunk_Kept + 1..This.Chunk_Kept + Size) :=
            This.Input.Data (Content.First..Content.Last);
          This.Chunk_Kept := This.Chunk_Kept + Size;
        end if;
        Scan := Scan + Consumed;
      end loop;
      if Scan > This.Chunk_Kept + 1 then
        declare
          REST : constant Natural := This.Input.Length - Scan + 1;
        begin
          This.Input.Data (This.Chunk_Kept + 1..This.Chunk_Kept + REST) :=
            This.Input.Data (Scan..This.Input.Length);
          Truncate (This.Input, This.Chunk_Kept + REST);
        end;
      end if;
    end;

  procedure Send_Continue (Owner : in out Reactor_State; Slot : Positive; Head : Parser.Request_Head) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if not This.Continue_Sent
        and then Encoding.Equal_Ignoring_Case
               (Encoding.Slice (This.Input.Data (1..This.Input.Length),
                                Parser.Header_Value (This.Input.Data (1..This.Input.Length), Head, "Expect")),
                "100-continue")
      then
        This.Continue_Sent := True;
        Append (This.Output, "HTTP/1.1 100 Continue" & CRLF & CRLF);
        Flush_Output (Owner, Slot);
      end if;
    end;

  procedure Open_Pipe (Owner : in out Reactor_State; Slot : Positive) is
    begin
      if Pipes (Owner.Id) = null then
        Pipes (Owner.Id) := new Pipe_Array'(Owner.Slots'Range => null);
      end if;
      if Pipes (Owner.Id) (Slot) = null then
        Pipes (Owner.Id) (Slot) := New_Pipe;
      end if;
      Pipes (Owner.Id) (Slot).Open (Owner.Slots (Slot).Generation);
    end;

  procedure Hand_To_Worker (Owner      : in out Reactor_State;
                            Slot       : Positive;
                            Item       : in out Job_Access;
                            Route      : Routers.Route_Match;
                            Keep_Alive : Boolean;
                            Accepted   : in out Boolean) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      Item.Action      := Route.Action;
      Item.Reactor     := Owner.Id;
      Item.Slot        := Slot;
      Item.Generation  := This.Generation;
      Item.Trace       := This.Current.Trace;
      This.Close_After := not Keep_Alive;
      Set_Live (Owner, Slot, True);
      Work_Queue.Push (Item, Accepted);
      if Accepted then
        This.Busy := True;
        Update_Interest (Owner, This);
      else
        Free (Item);
        Metrics.Add (Rejected);
      end if;
    end;

  procedure Feed_Body (Owner : in out Reactor_State; Slot : Positive) is
    This  : Connection renames Owner.Slots (Slot).all;
    Pipe  : Body_Pipe renames Pipes (Owner.Id) (Slot).all;
    Ready : Natural;
    Taken : Natural := 0;
    begin
      if This.Decoding then
        Decode_Chunks (This);
        Ready := This.Chunk_Kept;
      else
        Ready := Natural (Parser.Body_Size'Min (This.Body_Left, Parser.Body_Size (This.Input.Length)));
      end if;
      if Ready > 0 then
        Pipe.Put (This.Input.Data (1..Ready), Taken);
        Consume (This.Input, Taken);
        This.Last_Activity := Owner.Now;
        if This.Decoding then
          This.Chunk_Kept := This.Chunk_Kept - Taken;
        else
          This.Body_Left := This.Body_Left - Parser.Body_Size (Taken);
        end if;
      end if;
      This.Body_Blocked := Taken < Ready;

      if This.Decoding and then This.Chunk.State = Chunked.Failed then
        Pipe.Break (if This.Chunk.Too_Large then PAYLOAD_TOO_LARGE else BAD_REQUEST);
        This.Close_After := True;
        Clear (This.Input);
      elsif (if This.Decoding then This.Chunk.State = Chunked.Done and then This.Chunk_Kept = 0
             else This.Body_Left = 0)
      then
        Pipe.Finish;
      elsif This.Peer_Done then
        Pipe.Break (CLIENT_CLOSED);
        This.Close_After := True;
      else
        return;
      end if;
      This.Streaming    := False;
      This.Decoding     := False;
      This.Body_Blocked := False;
    end;

  procedure Route_Body (Owner   : in out Reactor_State;
                        Slot    : Positive;
                        Head    : Parser.Request_Head;
                        Handled : in out Boolean) is
    This     : Connection renames Owner.Slots (Slot).all;
    Bytes    : Buffer;
    Item     : Job_Access := new Job;
    Valid    : Boolean;
    Route    : Routers.Route_Match;
    Accepted : Boolean;
    begin
      Handled := False;
      Allocate (Bytes, Head.Head_Length);
      Append (Bytes, This.Input.Data (1..Head.Head_Length));
      Requests.Load_Head (Item.Request, Bytes, Valid);
      if Valid then
        Routers.Find (Active_Routes.all, Item.Request, Route);
      end if;
      if not Valid or else Route.Action = null or else Route.Body_Mode = Routers.Buffered then
        Free (Item);
        This.Body_Routed := True;
        if not Head.Chunked
          and then Head.Body_Length > Parser.Body_Size (Active_Settings.Limits.Max_Body_Length)
        then
          Handled := True;
          Begin_Unparsed (This.Current, This.Peer);
          Respond_Status (Owner, Slot, PAYLOAD_TOO_LARGE, Close => True);
        end if;
        return;
      end if;

      Handled := True;
      Begin_Request (This.Current, This.Peer, Item.Request);
      Requests.Set_Client_Address (Item.Request, This.Current.Client (1..This.Current.Client_Length));
      This.Current.Route_Index := Route.Index;
      Send_Continue (Owner, Slot, Head);
      if not This.Open then
        Free (Item);
        return;
      end if;
      Open_Pipe (Owner, Slot);
      Consume (This.Input, Head.Head_Length);
      if Capacity (This.Input) < STREAM_INPUT_CAPACITY then
        Reserve (This.Input, STREAM_INPUT_CAPACITY - This.Input.Length);
      end if;
      This.Continue_Sent := False;
      This.Streaming     := True;
      This.Body_Blocked  := False;
      This.Decoding      := Head.Chunked;
      This.Chunk_Kept    := 0;
      if Head.Chunked then
        declare
          LIMIT : constant Parser.Body_Size :=
            Parser.Body_Size'Min (Chunked.LARGEST_BODY,
                                  Parser.Body_Size'Max (Parser.Body_Size (Active_Settings.Limits.Max_Body_Length),
                                                        Active_Settings.Limits.Max_Streamed_Length));
        begin
          This.Chunk := Chunked.New_Decoder (LIMIT, Framing_For (LIMIT));
        end;
      else
        This.Body_Left := Head.Body_Length;
      end if;

      Hand_To_Worker (Owner, Slot, Item, Route, Head.Keep_Alive, Accepted);
      if Accepted then
        Feed_Body (Owner, Slot);
      else
        This.Streaming := False;
        This.Decoding  := False;
        Respond_Status (Owner, Slot, SERVICE_UNAVAILABLE, Close => True);
      end if;
    end;

  procedure Process (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      case This.Mode is
        when Socket_Mode =>
          Process_Frames (Owner, Slot);
          return;
        when Stream_Mode =>
          Clear (This.Input);
          if This.Peer_Done then
            Close_Connection (Owner, Slot);
          end if;
          return;
        when Http_2_Mode =>
          Process_Http_2 (Owner, Slot);
          return;
        when Http_Mode =>
          if This.Streaming then
            Feed_Body (Owner, Slot);
            return;
          end if;
          if This.Fresh and then This.Input.Length > 0 then
            declare
              SEEN : constant Natural := Natural'Min (This.Input.Length, Http_2.PREFACE'Length);
            begin
              if Active_Settings.Http_2
                and then This.Input.Data (1..SEEN) = Http_2.PREFACE (1..SEEN)
              then
                if SEEN < Http_2.PREFACE'Length then
                  return;
                end if;
                Begin_Http_2 (Owner, Slot);
                Process_Http_2 (Owner, Slot);
                return;
              end if;
              This.Fresh := False;
            end;
          end if;
      end case;

      while This.Open and then not This.Busy and then not Output_Pending (This) and then This.Input.Length > 0
        and then not This.Close_After and then This.Mode = Http_Mode
      loop
        declare
          HEAD  : constant Parser.Request_Head :=
            Parser.Parse_Head (This.Input.Data (1..This.Input.Length), Parse_Limits);
          Total : Positive;
        begin
          case HEAD.Outcome is
            when Parser.Incomplete =>
              return;
            when Parser.Invalid =>
              Begin_Unparsed (This.Current, This.Peer);
              Respond_Status (Owner, Slot, HEAD.Status, Close => True);
              return;
            when Parser.Complete =>
              null;
          end case;

          if Route_Bodies and then not This.Body_Routed and then (HEAD.Chunked or else HEAD.Body_Length > 0) then
            declare
              Handled : Boolean;
            begin
              Route_Body (Owner, Slot, HEAD, Handled);
              if Handled then
                return;
              end if;
            end;
          end if;

          if HEAD.Chunked then
            if not This.Decoding then
              This.Decoding   := True;
              This.Chunk_Kept := HEAD.Head_Length;
              This.Chunk      :=
                Chunked.New_Decoder (Parser.Body_Size (Active_Settings.Limits.Max_Body_Length),
                                     Framing_For (Parser.Body_Size (Active_Settings.Limits.Max_Body_Length)));
              Send_Continue (Owner, Slot, HEAD);
              if not This.Open then
                return;
              end if;
            end if;
            Decode_Chunks (This);
            case This.Chunk.State is
              when Chunked.Done =>
                This.Decoding := False;
                Total         := This.Chunk_Kept;
              when Chunked.Failed =>
                This.Decoding := False;
                Begin_Unparsed (This.Current, This.Peer);
                Respond_Status (Owner, Slot, (if This.Chunk.Too_Large then PAYLOAD_TOO_LARGE else BAD_REQUEST),
                                Close => True);
                return;
              when others =>
                return;
            end case;
          elsif HEAD.Body_Length > Parser.Body_Size (This.Input.Length - HEAD.Head_Length) then
            Send_Continue (Owner, Slot, HEAD);
            if This.Open then
              Reserve (This.Input, Natural (HEAD.Body_Length) - (This.Input.Length - HEAD.Head_Length));
            end if;
            return;
          else
            Total := HEAD.Head_Length + Natural (HEAD.Body_Length);
          end if;

          declare
            Bytes      : Buffer;
            Item       : Job_Access       := new Job;
            Valid      : Boolean;
            Route      : Routers.Route_Match;
            KEEP_ALIVE : constant Boolean := HEAD.Keep_Alive;
            IS_HEAD    : constant Boolean := HEAD.Verb = Http.Head;
            Accepted   : Boolean;
          begin
            This.Continue_Sent := False;
            This.Body_Routed   := False;
            Allocate (Bytes, Total);
            Append (Bytes, This.Input.Data (1..Total));
            Consume (This.Input, Total);
            if This.Input.Length = 0 then
              Free (This.Input);
            end if;

            Requests.Load (Item.Request, Bytes, Valid);
            if not Valid then
              Free (Item);
              Begin_Unparsed (This.Current, This.Peer);
              Respond_Status (Owner, Slot, INTERNAL_SERVER_ERROR, Close => True);
              return;
            end if;

            Begin_Request (This.Current, This.Peer, Item.Request);
            Requests.Set_Client_Address (Item.Request, This.Current.Client (1..This.Current.Client_Length));
            Routers.Find (Active_Routes.all, Item.Request, Route);
            This.Current.Route_Index := Route.Index;
            if Route.Action /= null and then Route.Body_Mode = Routers.Streamed then
              Requests.Set_Streamed (Item.Request);
              Open_Pipe (Owner, Slot);
              Pipes (Owner.Id) (Slot).Finish;
            end if;
            if Route.Action = null then
              Free (Item);
              Respond_Status (Owner, Slot, (if Route.Path_Matched then METHOD_NOT_ALLOWED else NOT_FOUND),
                              Close => not KEEP_ALIVE);
            elsif Route.Run = Routers.On_Reactor then
              Set_Live (Owner, Slot, True);
              Call (Route.Action, Item.Request, Item.Response, REACTOR_TASK,
                    (Reactor => Owner.Id, Slot => Slot, Generation => This.Generation, Stream => 0),
                    This.Current.Trace);
              Respond (Owner, Slot, Item.Response, KEEP_ALIVE, IS_HEAD);
              Free (Item);
            else
              Hand_To_Worker (Owner, Slot, Item, Route, KEEP_ALIVE, Accepted);
              if not Accepted then
                Respond_Status (Owner, Slot, SERVICE_UNAVAILABLE, Close => not KEEP_ALIVE);
              end if;
            end if;
          end;
        end;
      end loop;

      if This.Open and then This.Peer_Done and then not This.Busy and then not Output_Pending (This) then
        Close_Connection (Owner, Slot);
      end if;
    end;

  procedure Read_Input (Owner : in out Reactor_State; Slot : Positive) is
    This : Connection renames Owner.Slots (Slot).all;
    MAX_INPUT : constant Natural :=
      Natural'Min (Buffers.MAX_CAPACITY,
                   Active_Settings.Limits.Max_Head_Length + Active_Settings.Limits.Max_Body_Length + 64);
    Got     : Integer;
    Count   : Natural;
    Result  : Tls.Outcome;
    Failure : Error;
    begin
      while This.Open and then not This.Peer_Done loop
        if Capacity (This.Input) = 0 then
          Allocate (This.Input, FIRST_INPUT_CAPACITY);
        elsif This.Input.Length = Capacity (This.Input) then
          if This.Streaming then
            Feed_Body (Owner, Slot);
          end if;
        end if;
        if This.Input.Length < Capacity (This.Input) then
          null;
        elsif This.Streaming and then not This.Body_Blocked and then Capacity (This.Input) < STREAM_INPUT_CAPACITY
        then
          Reserve (This.Input, STREAM_INPUT_CAPACITY - Capacity (This.Input));
        else
          exit when This.Busy or else Output_Pending (This);
          if Capacity (This.Input) >= MAX_INPUT then
            Process (Owner, Slot);
            exit;
          end if;
          Reserve (This.Input, Natural'Min (Capacity (This.Input), MAX_INPUT - Capacity (This.Input)));
        end if;
        exit when This.Input.Length >= Capacity (This.Input);

        declare
          Into : Str renames This.Input.Data (This.Input.Length + 1..Capacity (This.Input));
        begin
          if Tls.Is_Active (This.Channel) then
            Tls.Receive (This.Channel, Into, Count, Result);
            case Result is
              when Tls.Done                       => Got := Count;
              when Tls.Want_Read | Tls.Want_Write => exit;
              when Tls.Closed                     => Got := 0;
              when Tls.Failed                     => Got := -1;
            end case;
            Failure := (Kind => (if Got < 0 then Other else None), Code => 0);
          else
            Receive (This.Socket, Into, Got, Failure);
          end if;
        end;

        if Got > 0 then
          Extend (This.Input, Got);
          Process (Owner, Slot);
        elsif Got = 0 then
          This.Peer_Done := True;
        elsif Failure.Kind = Would_Block then
          exit;
        elsif Failure.Kind /= Interrupted then
          Close_Connection (Owner, Slot);
          return;
        end if;
      end loop;

      if This.Open then
        Process (Owner, Slot);
      end if;
      if This.Open then
        if This.Input.Length = 0 then
          Free (This.Input);
        end if;
        Update_Interest (Owner, This);
      end if;
    end;

  procedure Advance_Handshake (Owner : in out Reactor_State; Slot : Positive) is
    This   : Connection renames Owner.Slots (Slot).all;
    Result : Tls.Outcome;
    begin
      Tls.Handshake (This.Channel, Result);
      case Result is
        when Tls.Done =>
          This.Handshaking := False;
          This.Wants_Write := False;
          This.Last_Activity := Owner.Now;
          if Tls.Negotiated_Protocol (This.Channel) = "h2" then
            Begin_Http_2 (Owner, Slot);
          end if;
        when Tls.Want_Read | Tls.Want_Write =>
          This.Wants_Write := Result = Tls.Want_Write;
        when Tls.Closed | Tls.Failed =>
          Close_Connection (Owner, Slot);
          return;
      end case;
      Update_Interest (Owner, This);
    end;

  procedure On_Client_Event (Owner : in out Reactor_State; Slot : Positive; Item : Event) is
    This : Connection renames Owner.Slots (Slot).all;
    begin
      if This.Handshaking then
        Advance_Handshake (Owner, Slot);
        if not This.Open or else This.Handshaking then
          return;
        end if;
      end if;

      if Output_Pending (This) then
        Flush_Output (Owner, Slot);
      end if;
      if This.Open and then not Output_Pending (This) then
        Read_Input (Owner, Slot);
      end if;

      if This.Open and then Item.Closed and then not Item.Readable and then not This.Busy then
        Close_Connection (Owner, Slot);
      end if;
    end;

  procedure On_Mail (Owner : in out Reactor_State) is
    Item : Job_Access;
    Next : Job_Access;
    begin
      Mailboxes (Owner.Id).Take_All (Item);
      while Item /= null loop
        Next      := Item.Next;
        Item.Next := null;
        declare
          SLOT    : constant Positive := Item.Slot;
          This    : Connection renames Owner.Slots (SLOT).all;
          CURRENT : constant Boolean  := This.Open and then This.Generation = Item.Generation;
        begin
          case Item.Kind is
            when Handle_Request =>
              if CURRENT and then This.Mode = Http_2_Mode then
                declare
                  Stream : constant Http_2.Stream_Id := Http_2.Stream_Id (Item.Stream);
                  PLACE  : constant Natural          := Http_2.Place_Of (This.Link.Session, Stream);
                begin
                  if PLACE /= 0 and then This.Link.Lanes (PLACE).Stream = Stream
                    and then This.Link.Lanes (PLACE).Busy
                  then
                    Respond_Http_2 (Owner, SLOT, PLACE, Item.Response);
                    Settle_Http_2 (Owner, SLOT);
                  end if;
                end;
              elsif CURRENT and then This.Busy then
                This.Busy := False;
                if This.Streaming then
                  Pipes (Owner.Id) (SLOT).Break (CLIENT_CLOSED);
                  This.Streaming    := False;
                  This.Decoding     := False;
                  This.Body_Blocked := False;
                  This.Close_After  := True;
                  Clear (This.Input);
                end if;
                Respond (Owner, SLOT, Item.Response, Keep_Alive => not This.Close_After,
                         Is_Head => Requests.Verb (Item.Request) = Head);
                if This.Open and then not Output_Pending (This) then
                  Read_Input (Owner, SLOT);
                end if;
              end if;
            when Socket_Message =>
              if CURRENT and then This.Busy then
                This.Busy := False;
                if Item.Binary then
                  Close_Socket (Owner, SLOT, 1011);
                elsif This.Close_After then
                  Flush_Output (Owner, SLOT);
                elsif This.Open and then not Output_Pending (This) then
                  Read_Input (Owner, SLOT);
                end if;
              end if;
            when Push_Data | Push_Close =>
              if CURRENT and then This.Mode = Http_2_Mode then
                declare
                  Stream : constant Http_2.Stream_Id := Http_2.Stream_Id (Item.Stream);
                  PLACE  : constant Natural          := Http_2.Place_Of (This.Link.Session, Stream);
                begin
                  if Stream /= 0 and then PLACE /= 0 and then This.Link.Lanes (PLACE).Stream = Stream then
                    declare
                      Lane : Lane_State renames This.Link.Lanes (PLACE);
                    begin
                      if Lane.Busy then
                        if Lane.Held_Last = null then
                          Lane.Held_First := Item;
                        else
                          Lane.Held_Last.Next := Item;
                        end if;
                        Lane.Held_Last := Item;
                        Item := null;
                      else
                        Deliver_Lane_Push (Owner, SLOT, PLACE, Item.all);
                        Settle_Http_2 (Owner, SLOT);
                      end if;
                    end;
                  end if;
                end;
              elsif CURRENT and then This.Mode = Http_Mode and then This.Busy then
                if This.Held_Last = null then
                  This.Held_First := Item;
                else
                  This.Held_Last.Next := Item;
                end if;
                This.Held_Last := Item;
                Item := null;
              elsif CURRENT then
                Deliver_Push (Owner, SLOT, Item.all);
              end if;
            when Body_Wanted =>
              if CURRENT and then This.Mode = Http_2_Mode then
                declare
                  PLACE : constant Natural :=
                    Http_2.Place_Of (This.Link.Session, Http_2.Stream_Id (Item.Stream));
                begin
                  if PLACE /= 0 and then This.Link.Lanes (PLACE).Body_Open then
                    Feed_Lane (Owner, SLOT, PLACE);
                    Settle_Http_2 (Owner, SLOT);
                  end if;
                end;
              elsif CURRENT and then This.Streaming then
                This.Body_Blocked  := False;
                This.Last_Activity := Owner.Now;
                Feed_Body (Owner, SLOT);
                if This.Open and then not This.Body_Blocked then
                  Read_Input (Owner, SLOT);
                else
                  Update_Interest (Owner, This);
                end if;
              end if;
            when Socket_Closed =>
              null;
          end case;
        end;
        Free (Item);
        Item := Next;
      end loop;
    end;

  procedure Accept_All (Owner : in out Reactor_State) is
    Socket  : Descriptor;
    Peer    : IP_Address;
    Failure : Error;
    Slot    : Positive;
    begin
      loop
        Accept_Client (Owner.Listener, Socket, Peer, Failure);
        if Socket = NO_DESCRIPTOR then
          if Failure.Kind in Out_Of_Descriptors | Out_Of_Memory then
            Unwatch (Owner.Events, Owner.Listener);
            Owner.Listening    := False;
            Owner.Paused_Until := Owner.Now + PAUSE_ON_EXHAUSTION;
          end if;
          return;
        elsif Owner.Free_Total = 0 then
          Close (Socket);
          Metrics.Add (Refused);
        else
          Slot             := Owner.Free_Slots (Owner.Free_Total);
          Owner.Free_Total := Owner.Free_Total - 1;
          Owner.Active     := Owner.Active + 1;
          if Owner.Slots (Slot) = null then
            Owner.Slots (Slot) := new Connection;
          end if;
          declare
            This : Connection renames Owner.Slots (Slot).all;
          begin
            This.Socket        := Socket;
            This.Open          := True;
            This.Fresh         := True;
            This.Busy          := False;
            This.Close_After   := False;
            This.Peer_Done     := False;
            This.Wants_Write   := False;
            This.Continue_Sent := False;
            This.Streaming     := False;
            This.Decoding      := False;
            This.Body_Routed   := False;
            This.Body_Blocked  := False;
            This.Output_Sent   := 0;
            This.Mode          := Http_Mode;
            Metrics.Add (Open_Connections (Http_Mode), 1);
            This.Peer          := Peer;
            This.Current.Trace         := NO_TRACE;
            This.Current.Pending_Log   := False;
            Owner.Accepted := (if Owner.Accepted = Natural'Last then 1 else Owner.Accepted + 1);
            This.Current.Link_Reactor  := Natural (Owner.Id);
            This.Current.Link_Number   := Owner.Accepted;
            This.Current.Requests_Seen := 0;
            if Logs.Enabled (Logs.Debug_Level) then
              declare
                Line : Logs.Line_Builder (Capacity => 512);
              begin
                Logs.Start (Line, Logs.Debug_Level, "connection opened");
                Logs.Add (Line, "connection", Link_Name (Natural (Owner.Id), Owner.Accepted));
                Logs.Add (Line, "client", IO.Addresses.Image (Peer));
                Logs.Add (Line, "open", Total_Open);
                Logs.Add (Line, "streams", Metrics.Value (Open_Connections (Stream_Mode)));
                Logs.Write (Line);
              end;
            end if;
            This.Opened_At     := Owner.Now;
            This.Last_Activity := Owner.Now;
            This.Handshaking   := Active_Security /= null;
            This.Watched       := (Readable => True, Writable => EDGE_TRIGGERED);
            Owner.By_Socket.Include (Socket, Slot);
            Watch (Owner.Events, Socket, This.Watched);
            if This.Handshaking then
              Tls.Start_Server (This.Channel, Active_Security.all, Tls.Socket_Handle (Socket));
              if not Tls.Is_Active (This.Channel) then
                Close_Connection (Owner, Slot);
              else
                Advance_Handshake (Owner, Slot);
              end if;
            end if;
          end;
        end if;
      end loop;
    end;

  procedure Sweep (Owner : in out Reactor_State) is
    begin
      for Slot in Owner.Slots'Range loop
        exit when Owner.Slots (Slot) = null;
        declare
          This : Connection renames Owner.Slots (Slot).all;
          IDLE : constant Milliseconds := Owner.Now - This.Last_Activity;
        begin
          if This.Open and then This.Streaming and then not This.Body_Blocked
            and then IDLE > Active_Settings.Idle_Timeout
          then
            Close_Connection (Owner, Slot);
          elsif This.Open and then not This.Busy then
            case This.Mode is
              when Http_Mode =>
                if (This.Handshaking and then Owner.Now - This.Opened_At > Active_Settings.Handshake_Timeout)
                  or else IDLE > Active_Settings.Idle_Timeout
                  or else (Stopping and then not Output_Pending (This))
                then
                  Close_Connection (Owner, Slot);
                end if;
              when Stream_Mode =>
                if Stopping then
                  End_Stream (Owner, Slot);
                elsif This.Heartbeat and then Owner.Now - This.Last_Output > Active_Settings.Idle_Timeout / 2
                then
                  Append_Chunk (This.Output, Str'(":") & LF & LF);
                  This.Last_Output := Owner.Now;
                  Flush_Output (Owner, Slot);
                end if;
              when Http_2_Mode =>
                declare
                  Link : Http_2_State renames This.Link.all;
                begin
                  if Stopping
                    or else (Http_2.Open_Streams (Link.Session) = 0 and then IDLE > Active_Settings.Idle_Timeout)
                  then
                    Http_2.Go_Away (Link.Session, This.Output);
                  end if;
                  for Place in Http_2.Lane loop
                    declare
                      Lane : Lane_State renames Link.Lanes (Place);
                    begin
                      if Lane.Streaming and then Stopping then
                        Http_2.Finish (Link.Session, Place);
                        End_Lane (Owner, Slot, Place, Abandoned => False);
                      elsif Lane.Streaming and then Lane.Heartbeat
                        and then Owner.Now - Lane.Last_Output > Active_Settings.Idle_Timeout / 2
                      then
                        Http_2.Push (Link.Session, Place, Str'(":") & LF & LF);
                        Lane.Last_Output := Owner.Now;
                      end if;
                    end;
                  end loop;
                  Settle_Http_2 (Owner, Slot);
                end;
              when Socket_Mode =>
                if Stopping then
                  Close_Socket (Owner, Slot, 1001);
                elsif IDLE > Active_Settings.Idle_Timeout then
                  Close_Connection (Owner, Slot);
                elsif IDLE > Active_Settings.Idle_Timeout / 2 and then not This.Ping_Sent then
                  This.Ping_Sent := True;
                  Append_Frame (This.Output, Frames.PING, "");
                  Flush_Output (Owner, Slot);
                end if;
            end case;
          end if;
        end;
      end loop;
    end;

  task type Reactor is
    entry Start (Id : Reactor_Index);
  end;

  task body Reactor is
    Owner      : Reactor_State;
    Found      : Event_Array (1..256);
    Count      : Natural;
    Failure    : Error;
    Next_Sweep : Milliseconds      := 0;
    Deadline   : Milliseconds      := 0;
    MAX        : constant Positive := Active_Settings.Max_Connections;
    begin
      accept Start (Id : Reactor_Index) do
        Owner.Id := Id;
      end;

      Owner.Listener   := Listeners (Owner.Id);
      Owner.Slots      := new Connection_Array'(1..Max => null);
      Owner.Free_Slots := new Slot_Array'(1..Max => 0);
      for Slot in 1..MAX loop
        Owner.Free_Slots (Slot) := MAX - Slot + 1;
      end loop;
      Owner.Free_Total := MAX;

      Open (Owner.Events, Failure);
      if not Succeeded (Failure) then
        raise Program_Error with To_String ("cannot open a poller: " & Message (Failure));
      end if;
      Watch (Owner.Events, Owner.Listener);
      Owner.Listening := True;
      Watch (Owner.Events, Watched_End (Wakers (Owner.Id)));
      if Owner.Id = 1 and then Is_Open (Termination) then
        Watch (Owner.Events, Watched_End (Termination));
      end if;

      loop
        Wait (Owner.Events, Found, (if Owner.Paused_Until > 0 or else Stopping then 100 else 1000), Count);
        IO.Process.Read_Monotonic (Owner.Now);

        for Index in 1..Count loop
          declare
            ITEM : constant Event := Found (Index);
          begin
            if ITEM.Item = Owner.Listener then
              if Owner.Listening and then not Stopping then
                Accept_All (Owner);
              end if;
            elsif ITEM.Item = Watched_End (Wakers (Owner.Id)) then
              Drain (Wakers (Owner.Id));
              On_Mail (Owner);
            elsif Is_Open (Termination) and then ITEM.Item = Watched_End (Termination) then
              Drain (Termination);
              Stop;
            else
              declare
                POSITION : constant Slot_Maps.Cursor := Owner.By_Socket.Find (ITEM.Item);
              begin
                if Slot_Maps.Has_Element (POSITION) then
                  On_Client_Event (Owner, Slot_Maps.Element (POSITION), ITEM);
                end if;
              end;
            end if;
          end;
        end loop;

        if Owner.Paused_Until > 0 and then Owner.Now >= Owner.Paused_Until and then not Stopping then
          Owner.Paused_Until := 0;
          Watch (Owner.Events, Owner.Listener);
          Owner.Listening := True;
          Accept_All (Owner);
        end if;

        if Stopping then
          if Deadline = 0 then
            Deadline := Owner.Now + SHUTDOWN_GRACE;
            if Owner.Listening then
              Unwatch (Owner.Events, Owner.Listener);
              Owner.Listening := False;
            end if;
            On_Mail (Owner);
            Sweep (Owner);
          end if;
          Sweep (Owner);
          exit when Owner.Active = 0 or else Owner.Now >= Deadline;
        elsif Owner.Now >= Next_Sweep then
          Next_Sweep := Owner.Now + SWEEP_INTERVAL;
          Sweep (Owner);
        end if;
      end loop;

      for Slot in Owner.Slots'Range loop
        exit when Owner.Slots (Slot) = null;
        Close_Connection (Owner, Slot);
        Free (Owner.Slots (Slot).Link);
        Free (Owner.Slots (Slot));
      end loop;
      Close (Owner.Events);
      Free (Owner.Slots);
      Free (Owner.Free_Slots);
    exception
      when Occurrence : others =>
        Log_Failure ("reactor " & Image (Long (Owner.Id)), Occurrence);
        Stop;
    end;

  ---------
  -- Run --
  ---------

  procedure Free is new Unchecked_Deallocation (Waker_Array, Waker_Array_Access);
  procedure Free is new Unchecked_Deallocation (Mailbox_Array, Mailbox_Array_Access);
  procedure Free is new Unchecked_Deallocation (Listener_Array, Listener_Array_Access);
  procedure Free is new Unchecked_Deallocation (Body_Pipe, Pipe_Access);
  procedure Free is new Unchecked_Deallocation (Pipe_Array, Pipe_Array_Access);
  procedure Free is new Unchecked_Deallocation (Pipe_Table, Pipe_Table_Access);

  procedure Declare_Metrics (Routes : Routers.Router) is
    use Metrics;
    CLASS_NAMES : constant array (Class_Counters'Range) of Str (1..3) := ("1xx", "2xx", "3xx", "4xx", "5xx");
    TABLE       : constant Route_Metrics_Access                       := new Route_Metrics_Array (0..Routers.Route_Count (Routes));
    begin
      for Index in TABLE'Range loop
        declare
          ROUTE : constant Labels :=
            (if Index = 0 then Label ("method", "") & Label ("route", "")
             else Label ("method", Method_Name (Routers.Verb (Routes, Index)))
             & Label ("route", Routers.Pattern (Routes, Index)));
        begin
          for Class in Class_Counters'Range loop
            TABLE (Index).Requests (Class) :=
              New_Counter ("sparrow_http_requests_total", "Requests answered, by route and status class.",
                           ROUTE & Label ("status", CLASS_NAMES (Class)));
          end loop;
          TABLE (Index).Latency :=
            New_Histogram ("sparrow_http_request_duration_seconds",
                           "Time from a request's last byte to its response's first, by route.",
                           With_Labels => ROUTE);
        end;
      end loop;
      Open_Connections :=
        (Http_Mode   => New_Gauge ("sparrow_http_connections", "Open connections, by mode.", Label ("mode", "http")),
         Stream_Mode => New_Gauge ("sparrow_http_connections", "Open connections, by mode.", Label ("mode", "stream")),
         Socket_Mode => New_Gauge ("sparrow_http_connections", "Open connections, by mode.",
                                   Label ("mode", "websocket")),
         Http_2_Mode => New_Gauge ("sparrow_http_connections", "Open connections, by mode.", Label ("mode", "http2")));
      Queue_Depth  := New_Gauge ("sparrow_http_queue_depth", "Requests and messages waiting for a worker.");
      Rejected     := New_Counter ("sparrow_http_rejected_total",
                                   "Requests (503) and WebSocket messages (1013) refused: the queue was full.");
      Refused      := New_Counter ("sparrow_http_refused_connections_total",
                                   "Connections refused: every connection slot was taken.");
      Slow_Dropped := New_Counter ("sparrow_http_slow_clients_dropped_total",
                                   "Streams and WebSockets closed for falling too far behind.");
      Messages_In  := New_Counter ("sparrow_http_websocket_messages_total", "WebSocket messages, by direction.",
                                   Label ("direction", "in"));
      Messages_Out := New_Counter ("sparrow_http_websocket_messages_total", "WebSocket messages, by direction.",
                                   Label ("direction", "out"));
      By_Route := TABLE;
    end;

  procedure Run (Settings : Configuration;
                 Routes   : Routers.Router;
                 Hooks    : Worker_Hooks := NO_HOOKS;
                 Security : access constant Tls.Context := null) is
    REACTOR_TOTAL : constant Positive :=
      (if Settings.Reactors = 0 then IO.Process.Processor_Count else Settings.Reactors);
    SHARED      : constant Boolean := REACTOR_TOTAL = 1 or else not Shares_Ports;
    Failure     : Error;
    Ready       : Boolean;
    All_Started : Boolean;

    procedure Release is
      begin
        if Listeners /= null then
          for Index in Listeners'Range loop
            if Listeners (Index) /= NO_DESCRIPTOR and then (not SHARED or else Index = Listeners'First) then
              Close (Listeners (Index));
            end if;
          end loop;
          Free (Listeners);
        end if;
        if Wakers /= null then
          for Item of Wakers.all loop
            Close (Item);
          end loop;
          Free (Wakers);
        end if;
        if Is_Open (Termination) then
          Close (Termination);
        end if;
        Live := null;
        Lanes := null;
        Free (Mailboxes);
        if Pipes /= null then
          for Each of Pipes.all loop
            if Each /= null then
              for Pipe of Each.all loop
                Free (Pipe);
              end loop;
              Free (Each);
            end if;
          end loop;
          Free (Pipes);
        end if;
      end;

    begin
      if Security /= null and then not Tls.Is_Open (Security.all) then
        raise Start_Error with "the TLS context is not open";
      end if;

      Active_Settings := Settings;
      Route_Bodies    := Routers.Has_Streamed_Body (Routes);
      Parse_Limits    := Settings.Limits;
      if not Route_Bodies then
        Parse_Limits.Max_Streamed_Length := 0;
      end if;
      Active_Routes   := To_Router (Routes'Address);
      Active_Hooks    := Hooks;
      Active_Security := (if Security = null then null else To_Context (Security.all'Address));
      Stopping        := False;
      Declare_Metrics (Routes);
      Work_Queue.Reset;

      IO.Process.Prepare_Networking (Ready);
      if not Ready then
        raise Start_Error with "the system's networking cannot be started";
      end if;

      Listeners := new Listener_Array'(1..Reactor_Total => NO_DESCRIPTOR);
      for Index in Listeners'Range loop
        if SHARED and then Index > 1 then
          Listeners (Index) := Listeners (1);
        else
          Open_Listener (Settings.Address, Settings.Port, Listeners (Index), Failure, Share_Port => not SHARED);
          if not Succeeded (Failure) then
            Release;
            raise Start_Error with To_String ("cannot listen on port " & Image (Long (Settings.Port)) & ": " & Message (Failure));
          end if;
        end if;
      end loop;

      Wakers    := new Waker_Array (1..REACTOR_TOTAL);
      Mailboxes := New_Mailboxes (REACTOR_TOTAL);
      Live      := new Live_Table (1..REACTOR_TOTAL);
      Pipes     := new Pipe_Table'(1..Reactor_Total => null);
      Lanes     := new Lane_Table'(1..Reactor_Total => null);
      for Index in Live'Range loop
        Live (Index) := new Live_Array'(1..Settings.Max_Connections => 0);
      end loop;
      for Item of Wakers.all loop
        Open (Item, Failure);
        if not Succeeded (Failure) then
          Release;
          raise Start_Error with To_String ("cannot open a waker: " & Message (Failure));
        end if;
      end loop;
      if Settings.Catch_Signals then
        Open (Termination, Failure);
        if Succeeded (Failure) then
          Signal_On_Termination (Termination);
        end if;
      end if;

      Startup.Reset (Natural (Settings.Workers));
      declare
        type Worker_Access is access Worker;
        Worker_Tasks : array (1..Settings.Workers) of Worker_Access;
      begin
        for Id in Worker_Tasks'Range loop
          Worker_Tasks (Id) := new Worker;
          Worker_Tasks (Id).Start (Id);
        end loop;
        Startup.Wait (All_Started);

        if All_Started then
          Logs.Info ("server started",
                     Logs.Field ("address", IO.Addresses.Image (Settings.Address)),
                     Logs.Field ("port", Long (Settings.Port)),
                     Logs.Field ("reactors", Long (REACTOR_TOTAL)),
                     Logs.Field ("workers", Long (Settings.Workers)),
                     Logs.Field ("max_connections", Long (REACTOR_TOTAL * Settings.Max_Connections)),
                     Logs.Field ("slot_tables_kb",
                                 Long (REACTOR_TOTAL) * Long (Settings.Max_Connections) * SLOT_TABLE_BYTES / 1024)
                     & Logs.Field ("bytes_per_connection", Long (Connection'Size / 8)));
          declare
            type Reactor_Access is access Reactor;
            Reactor_Tasks : array (1..REACTOR_TOTAL) of Reactor_Access;
          begin
            for Id in Reactor_Tasks'Range loop
              Reactor_Tasks (Id) := new Reactor;
              Reactor_Tasks (Id).Start (Id);
            end loop;
          end;
        end if;
        Work_Queue.Close;
      end;

      for Item of Mailboxes.all loop
        declare
          Chain, Next : Job_Access;
        begin
          Item.Take_All (Chain);
          while Chain /= null loop
            Next := Chain.Next;
            Free (Chain);
            Chain := Next;
          end loop;
        end;
      end loop;
      Release;
      Active_Routes   := null;
      Active_Security := null;
      declare
        Done : Route_Metrics_Access := By_Route;
      begin
        By_Route := null;
        Free (Done);
      end;
      Logs.Flush;

      if not All_Started then
        raise Start_Error with "a worker's On_Start failed";
      end if;
    end;

  ----------
  -- Stop --
  ----------

  function Is_Stopping return Boolean is (Stopping);

  procedure Stop is
    CURRENT : constant Waker_Array_Access := Wakers;
    begin
      Stopping := True;
      if CURRENT /= null then
        for Item of CURRENT.all loop
          if Is_Open (Item) then
            Signal (Item);
          end if;
        end loop;
      end if;
    end;

  ----------------------
  -- From_Environment --
  ----------------------

  function From_Environment (Defaults : Configuration := (others => <>)) return Configuration is
    Result : Configuration := Defaults;

    function Number (Name : Str; Low, High : Long; Default : Long) return Long is
      Value : Long;
      Valid : Boolean;
      begin
        Encoding.Parse_Decimal (IO.Process.Environment (Name), Value, Valid);
        return (if Valid and then Value in Low..High then Value else Default);
      end;

    function Switch (Name : Str; Default : Boolean) return Boolean is
      VALUE : constant Str := To_Lower (IO.Process.Environment (Name));
      begin
        return (if VALUE in "on" | "true" | "yes" | "1" then True
                elsif VALUE in "off" | "false" | "no" | "0" then False
                else Default);
      end;

    Address : IP_Address;
    Valid   : Boolean;
    begin
      IO.Addresses.Parse_Address (IO.Process.Environment ("HOST"), Address, Valid);
      if Valid then
        Result.Address := Address;
      end if;
      Result.Port     := Port_Number (Number ("PORT", 1, 65_535, Long (Defaults.Port)));
      Result.Reactors := Natural (Number ("REACTORS", 0, 1024, Long (Defaults.Reactors)));
      Result.Workers  := Worker_Id (Number ("WORKERS", 1, Long (Worker_Id'Last),
                                            Long (Defaults.Workers)));
      Result.Access_Log   := Switch ("ACCESS_LOG", Defaults.Access_Log);
      Result.Trust_Trace  := Switch ("TRUST_TRACE", Defaults.Trust_Trace);
      Result.Behind_Proxy := Switch ("BEHIND_PROXY", Defaults.Behind_Proxy);
      Result.Http_2       := Switch ("HTTP_2", Defaults.Http_2);
      Result.Compression  := Switch ("COMPRESSION", Defaults.Compression);
      return Result;
    end;
end;
