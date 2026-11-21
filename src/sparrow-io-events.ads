with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;   use Sparrow.Times;

package Sparrow.IO.Events is

  ------------
  -- Events --
  ------------

  type Interest is record
      Readable : Boolean := True;
      Writable : Boolean := False;
    end record;

  type Event is record
      Item     : Descriptor := NO_DESCRIPTOR;
      Readable : Boolean    := False;
      Writable : Boolean    := False;
      Closed   : Boolean    := False;
    end record;

  type Event_Array is array (Positive range <>) of Event;

  function Reports_Changes return Boolean;

  ------------
  -- Poller --
  ------------

  type Poller is limited private;

  function  Is_Open (This : Poller) return Boolean;
  procedure Open    (This : in out Poller; Failure : in out Error);
  procedure Close   (This : in out Poller);
  procedure Watch   (This : in out Poller; Item : Descriptor; Wanted : Interest := (others => <>));
  procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest);
  procedure Unwatch (This : in out Poller; Item : Descriptor);
  procedure Wait    (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural);

  -----------
  -- Waker --
  -----------

  type Waker is limited private;

  function  Is_Open               (This : Waker) return Boolean;
  function  Watched_End           (This : Waker) return Descriptor;
  procedure Open                  (This : in out Waker; Failure : in out Error);
  procedure Close                 (This : in out Waker);
  procedure Signal                (This : Waker);
  procedure Drain                 (This : Waker);
  procedure Signal_On_Termination (This : Waker);

private

  type Watch_List;
  type Watch_List_Access is access Watch_List;

  type Poller is limited record
      Handle  : Descriptor := NO_DESCRIPTOR;
      Watched : Watch_List_Access;
      Open    : Boolean    := False;
    end record;

  type Waker is limited record
      Read_End  : Descriptor := NO_DESCRIPTOR;
      Write_End : Descriptor := NO_DESCRIPTOR;
    end record;

  function Is_Open     (This : Poller) return Boolean    is (This.Open);
  function Is_Open     (This : Waker)  return Boolean    is (This.Read_End /= NO_DESCRIPTOR);
  function Watched_End (This : Waker)  return Descriptor is (This.Read_End);

end;
