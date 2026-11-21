with Unchecked_Deallocation;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Delivery is

  procedure Deallocate is new Unchecked_Deallocation (Job, Job_Access);

  ----------
  -- Jobs --
  ----------

  procedure Free (Item : in out Job_Access) is
    begin
      if Item /= null then
        Requests.Free (Item.Request);
        Responses.Free (Item.Response);
        Free (Item.Data);
        Deallocate (Item);
      end if;
    end;

  function Id_Of (Item : Job) return Connection_Id is
    ((Reactor => Item.Reactor, Slot => Item.Slot, Generation => Item.Generation, Stream => Item.Stream));

  protected body Mailbox is

    procedure Push (Item : in out Job_Access) is
      begin
        Item.Next := null;
        if Last = null then First     := Item;
        else                Last.Next := Item;
        end if;
        Last := Item;
        Item := null;
      end;

    procedure Take_All (Chain : in out Job_Access) is
      begin
        Chain := First;
        First := null;
        Last  := null;
      end;

  end;

  function New_Mailboxes (Count : Reactor_Index) return Mailbox_Array_Access is (new Mailbox_Array (1..Count));

  procedure Post (Item : in out Job_Access) is
    BOXES  : constant Mailbox_Array_Access := Mailboxes;
    ALARMS : constant Waker_Array_Access   := Wakers;
    begin
      if BOXES = null or else ALARMS = null or else Item.Reactor not in BOXES'Range then
        Free (Item);
      else
        declare
          REACTOR : constant Reactor_Index := Item.Reactor;
        begin
          BOXES (REACTOR).Push (Item);
          if IO.Events.Is_Open (ALARMS (REACTOR)) then IO.Events.Signal (ALARMS (REACTOR)); end if;
        end;
      end if;
    end;

  ----------
  -- Live --
  ----------

  function Lane_Of (Id : Connection_Id) return Natural is
    TABLE : constant Lane_Table_Access := Lanes;
    Slots : Lane_Slots_Access;
    Found : Lane_Access;
    begin
      if Id.Stream = 0 or else TABLE = null or else Id.Reactor not in TABLE'Range then return 0; end if;
      Slots := TABLE (Id.Reactor);
      if Slots = null or else Id.Slot not in Slots'Range then return 0; end if;
      Found := Slots (Id.Slot);
      if Found = null then return 0; end if;
      for Place in Found.Streams'Range loop
        if Natural (Found.Streams (Place)) = Id.Stream then return Place; end if;
      end loop;
      return 0;
    end;

  function Is_Live (Id : Connection_Id) return Boolean is
    (declare
       TABLE : constant Live_Table_Access := Live;
     begin
       TABLE /= null and then Id.Reactor in TABLE'Range and then TABLE (Id.Reactor) /= null
         and then Id.Slot in TABLE (Id.Reactor)'Range
         and then Natural (TABLE (Id.Reactor) (Id.Slot)) = Id.Generation + 1
         and then (Id.Stream = 0 or else Lane_Of (Id) /= 0));

  ---------------
  -- Endpoints --
  ---------------

  function Register (Item : Endpoint_Entry) return Positive is
    begin
      if Endpoint_Total = MAX_ENDPOINTS then
        raise Program_Error with To_String ("more than " & Image (Integer'(MAX_ENDPOINTS)) & " WebSocket endpoints");
      end if;
      Endpoint_Total             := Endpoint_Total + 1;
      Endpoints (Endpoint_Total) := Item;
      return Endpoint_Total;
    end;

  -----------
  -- Pipes --
  -----------

  protected body Body_Pipe is

    procedure Open (Generation : Natural; Stream : Natural := 0) is
      begin
        First        := 1;
        Length       := 0;
        Current      := Flowing;
        Why          := CLIENT_CLOSED;
        Owner        := Generation;
        Owner_Stream := Stream;
        Waiting      := False;
      end;

    procedure Put (Data : Str; Taken : in out Natural) is
      START : constant Positive := (First - 1 + Length) mod PIPE_CAPACITY + 1;
      TAKES : constant Natural  := Natural'Min (PIPE_CAPACITY - Length, Data'Length);
      UPTO  : constant Natural  := Natural'Min (TAKES, PIPE_CAPACITY - START + 1);
      begin
        Ring (START..START + UPTO - 1) := Data (Data'First..Data'First + UPTO - 1);
        Ring (1..TAKES - UPTO)         := Data (Data'First + UPTO..Data'First + TAKES - 1);
        Taken   := TAKES;
        Length  := Length + TAKES;
        Waiting := Waiting or else TAKES < Data'Length;
      end;

    procedure Finish is
      begin
        if Current = Flowing then Current := Finished; end if;
      end;

    procedure Break (Status : Status_Code) is
      begin
        if Current = Flowing then
          Current := Broken;
          Why     := Status;
        end if;
      end;

    entry Take (Generation  : Natural;
                Stream      : Natural;
                Into        : in out Str;
                Last        : in out Natural;
                State       : in out Pipe_State;
                Status      : in out Status_Code;
                Wanted_More : in out Boolean) when Length > 0 or else Current /= Flowing is
      STRANGER : constant Boolean := Generation /= Owner or else Stream /= Owner_Stream;
      COUNT    : constant Natural := Natural'Min (Length, Into'Length);
      UPTO     : constant Natural := Natural'Min (COUNT, PIPE_CAPACITY - First + 1);
      begin
        Wanted_More := False;
        Status      := (if STRANGER then CLIENT_CLOSED else Why);
        if STRANGER or else (Current = Broken and then Length = 0) then
          Last  := Into'First - 1;
          State := Broken;
        else
          Into (Into'First..Into'First + UPTO - 1)        := Ring (First..First + UPTO - 1);
          Into (Into'First + UPTO..Into'First + COUNT - 1) := Ring (1..COUNT - UPTO);
          First  := (First - 1 + COUNT) mod PIPE_CAPACITY + 1;
          Length := Length - COUNT;
          Last   := Into'First + COUNT - 1;
          State  := (if COUNT = 0 then Current else Flowing);
          if Waiting and then Length <= PIPE_CAPACITY / 2 then
            Waiting     := False;
            Wanted_More := True;
          end if;
        end if;
      end;

  end;

  function New_Pipe return Pipe_Access is (new Body_Pipe);

end;
