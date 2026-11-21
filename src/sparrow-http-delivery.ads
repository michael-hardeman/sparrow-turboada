with System;
with Sparrow.Buffers;        use Sparrow.Buffers;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Http.Routers;
with Sparrow.IO.Events;
with Sparrow.Strings;        use Sparrow.Strings;

package Sparrow.Http.Delivery is

  MAX_ENDPOINTS : constant             := 64;
  PIPE_CAPACITY : constant             := 65_536;
  CLIENT_CLOSED : constant Status_Code := 499;
  MAX_LANES     : constant             := 100;

  subtype Reactor_Index is Positive;

  ----------
  -- Jobs --
  ----------

  type Job_Kind is (Handle_Request, Push_Data, Push_Close, Socket_Message, Socket_Closed, Body_Wanted);

  type Job;
  type Job_Access is access Job;

  type Job is limited record
      Kind       : Job_Kind      := Handle_Request;
      Request    : Requests.Request;
      Response   : Responses.Response;
      Action     : Routers.Route_Handler_Access;
      Data       : Buffer;
      Binary     : Boolean       := False;
      Endpoint   : Natural       := 0;
      Reactor    : Reactor_Index := 1;
      Slot       : Positive      := 1;
      Generation : Natural       := 0;
      Stream     : Natural       := 0;
      Trace      : Trace_Context := NO_TRACE;
      Next       : Job_Access;
    end record;

  procedure Free  (Item : in out Job_Access);
  procedure Post  (Item : in out Job_Access);
  function  Id_Of (Item : Job) return Connection_Id;

  protected type Mailbox is
      procedure Push     (Item : in out Job_Access);
      procedure Take_All (Chain : in out Job_Access);
    private
      First, Last : Job_Access;
    end;

  type Mailbox_Array        is array (Reactor_Index range <>) of Mailbox;
  type Mailbox_Array_Access is access Mailbox_Array;
  type Waker_Array          is array (Reactor_Index range <>) of IO.Events.Waker;
  type Waker_Array_Access   is access Waker_Array;

  function New_Mailboxes (Count : Reactor_Index) return Mailbox_Array_Access;

  Mailboxes : Mailbox_Array_Access;
  Wakers    : Waker_Array_Access;

  ----------
  -- Live --
  ----------

  type Live_Value        is new Natural with Atomic;
  type Live_Array        is array (Positive range <>) of Live_Value;
  type Live_Array_Access is access Live_Array;
  type Live_Table        is array (Reactor_Index range <>) of Live_Array_Access;
  type Live_Table_Access is access Live_Table;

  Live : Live_Table_Access;

  function Is_Live (Id : Connection_Id) return Boolean;

  ---------------
  -- Endpoints --
  ---------------

  type Message_Action is access procedure (State   : System.Address;
                                           Socket  : Connection_Id;
                                           Message : Str;
                                           Binary  : Boolean;
                                           Context : Call_Context);

  type Close_Action is access procedure (State : System.Address; Socket : Connection_Id);

  type Endpoint_Entry is record
      State       : System.Address    := System.Null_Address;
      On_Message  : Message_Action;
      On_Close    : Close_Action;
      Run         : Routers.Placement := Routers.On_Worker;
      Max_Message : Positive          := 1;
    end record;

  type Endpoint_Table is array (1..MAX_ENDPOINTS) of Endpoint_Entry;

  Endpoints      : Endpoint_Table;
  Endpoint_Total : Natural := 0;

  function Register (Item : Endpoint_Entry) return Positive;

  -----------
  -- Pipes --
  -----------

  type Pipe_State is (Flowing, Finished, Broken);

  protected type Body_Pipe is
      procedure Open   (Generation : Natural; Stream : Natural := 0);
      procedure Put    (Data : Str; Taken : in out Natural);
      procedure Finish;
      procedure Break  (Status : Status_Code);

      entry Take (Generation  : Natural;
                  Stream      : Natural;
                  Into        : in out Str;
                  Last        : in out Natural;
                  State       : in out Pipe_State;
                  Status      : in out Status_Code;
                  Wanted_More : in out Boolean);
    private
      Ring         : Str (1..PIPE_CAPACITY);
      First        : Positive    := 1;
      Length       : Natural     := 0;
      Current      : Pipe_State  := Broken;
      Why          : Status_Code := CLIENT_CLOSED;
      Owner        : Natural     := 0;
      Owner_Stream : Natural     := 0;
      Waiting      : Boolean     := False;
    end;

  type Pipe_Access       is access Body_Pipe;
  type Pipe_Array        is array (Positive range <>) of Pipe_Access;
  type Pipe_Array_Access is access Pipe_Array;
  type Pipe_Table        is array (Reactor_Index range <>) of Pipe_Array_Access;
  type Pipe_Table_Access is access Pipe_Table;

  function New_Pipe return Pipe_Access;

  Pipes : Pipe_Table_Access;

  -----------
  -- Lanes --
  -----------

  type Lane_Stream       is new Natural with Atomic;
  type Lane_Stream_Array is array (1..MAX_LANES) of Lane_Stream;
  type Lane_Pipe_Array   is array (1..MAX_LANES) of Pipe_Access with Atomic_Components;

  type Lane_Record is limited record
      Streams : Lane_Stream_Array := (others => 0);
      Pipes   : Lane_Pipe_Array   := (others => null);
    end record;

  type Lane_Access       is access Lane_Record;
  type Lane_Slots        is array (Positive range <>) of Lane_Access with Atomic_Components;
  type Lane_Slots_Access is access Lane_Slots;
  type Lane_Table        is array (Reactor_Index range <>) of Lane_Slots_Access;
  type Lane_Table_Access is access Lane_Table;

  Lanes : Lane_Table_Access;

  function Lane_Of (Id : Connection_Id) return Natural;

end;
