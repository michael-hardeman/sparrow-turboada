--  Readiness events: a Poller watches descriptors and reports which can be read or written; a Waker lets
--  another task interrupt a Poller's wait.
--
--     Linux            epoll, eventfd                       reports changes
--     macOS, BSDs      kqueue, a pipe                       reports changes
--     Windows          WSAPoll, a loopback socket pair      reports states
--
--  The two kinds of report differ, and code written as below is right under both:
--    * after an event, read (or write) until Would_Block before waiting again;
--    * tolerate an event with nothing behind it;
--    * where Reports_Changes is False, a descriptor is reported for as long as it stays ready: Rewatch it
--      without Readable while its input is not wanted, and with Writable only while output is pending.
--      Where it is True those calls are unnecessary and can be skipped.
--
--  SPARK spec, system-call bodies (see Sparrow.IO).
with Sparrow.Times; use Sparrow.Times;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.IO.Events is

   --  True: a descriptor is reported once each time it becomes ready (edge-triggered). False: on every Wait
   --  while it is ready (level-triggered). Fixed for a platform, so a test of it costs nothing.
   function Reports_Changes return Boolean;

   type Interest is record
      Readable : Boolean := True;
      Writable : Boolean := False;
   end record;

   type Event is record
      Item     : Descriptor := No_Descriptor;
      Readable : Boolean := False;
      Writable : Boolean := False;
      Closed   : Boolean := False;   --  the peer hung up, or the descriptor is in error
   end record;

   type Event_Array is array (Positive range <>) of Event;

   ---------------------------------------------------------------------------------------------------------------
   --  A Poller belongs to one task.

   type Poller is limited private;

   function Is_Open (This : Poller) return Boolean;

   procedure Open (This : in out Poller; Failure : in out Error);

   procedure Close (This : in out Poller);

   procedure Watch (This : in out Poller; Item : Descriptor; Wanted : Interest := (others => <>));

   --  Change what a watched descriptor is watched for.
   procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest);

   --  Call it before closing the descriptor.
   procedure Unwatch (This : in out Poller; Item : Descriptor);

   --  Wait for events into Into (Into'First .. Into'First + Count - 1). Timeout < 0 waits forever, 0 only
   --  polls. Count is 0 on a timeout or an interrupted wait.
   procedure Wait (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural);

   ---------------------------------------------------------------------------------------------------------------
   --  A Waker is watched by one Poller and signalled by any task.

   type Waker is limited private;

   function Is_Open (This : Waker) return Boolean;

   procedure Open (This : in out Waker; Failure : in out Error);

   procedure Close (This : in out Waker);

   --  What to Watch; it becomes readable when signalled.
   function Watched_End (This : Waker) return Descriptor;

   procedure Signal (This : Waker);

   --  Make it unreadable again (after the event was seen, before looking at whatever it announced).
   procedure Drain (This : Waker);

   --  From now on the system's requests to end the process (SIGINT and SIGTERM; Ctrl-C, Ctrl-Break and a
   --  closed console on Windows) signal This instead of ending it. One Waker per process; call it before
   --  starting tasks.
   procedure Signal_On_Termination (This : Waker);

private

   --  Where the system keeps the watch list itself (epoll, kqueue), Handle is all there is. Where it does not
   --  (WSAPoll), the body keeps the list in storage Watched points to.
   type Watch_List;
   type Watch_List_Access is access Watch_List;

   type Poller is limited record
      Handle  : Descriptor := No_Descriptor;
      Watched : Watch_List_Access;
      Open    : Boolean := False;
   end record;

   type Waker is limited record
      Read_End  : Descriptor := No_Descriptor;
      Write_End : Descriptor := No_Descriptor;   --  the same descriptor where one serves both ends
   end record;

   function Is_Open (This : Poller) return Boolean is (This.Open);
   function Is_Open (This : Waker) return Boolean is (This.Read_End /= No_Descriptor);
   function Watched_End (This : Waker) return Descriptor is (This.Read_End);

end Sparrow.IO.Events;
