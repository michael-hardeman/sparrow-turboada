-- Readiness on macOS and FreeBSD: kqueue. EV_CLEAR makes each filter report changes, as EPOLLET does on Linux.
-- A pipe is the Waker.
--
-- UNTESTED: written from the systems' headers and type-checked, never run (no BSD machine was at hand).

separate (Sparrow.IO)
package body Poll is

   EVFILT_READ  : constant Unsigned_16 := 16#FFFF#;   -- -1
   EVFILT_WRITE : constant Unsigned_16 := 16#FFFE#;   -- -2
   EV_ADD       : constant Unsigned_16 := 16#0001#;
   EV_DELETE    : constant Unsigned_16 := 16#0002#;
   EV_CLEAR     : constant Unsigned_16 := 16#0020#;
   EV_ERROR     : constant Unsigned_16 := 16#4000#;
   EV_EOF       : constant Unsigned_16 := 16#8000#;
   DRAIN_BYTES  : constant             := 256;

   -- struct kevent as 64-bit words: ident; filter, flags and fflags (little-endian, low to high); data; udata; and
   -- on FreeBSD 12+ four words of ext.
   STRIDE : constant Positive := KEVENT_WORDS;

   type Word_Array is array (Natural range <>) of aliased Unsigned_64 with Convention => C;

   type Time_Spec is record
         Seconds     : long;
         Nanoseconds : long;
      end record with Convention => C;

   function C_Kqueue return int with Import, Convention => C, External_Name => "kqueue";
   function C_Kevent (Queue        : int;
                      Changes      : System.Address;
                      Change_Count : int;
                      Events       : System.Address;
                      Event_Count  : int;
                      Timeout      : System.Address) return int
      with Import, Convention => C, External_Name => "kevent";

   -- TODO: BUG-24: the IO body's imports of these are not declared in this subunit's module, so it has its own.
   function C_Read   (File : int; Into : System.Address; Count : size_t) return long
      with Import, Convention => C, External_Name => "read";
   function C_Write  (File : int; From : System.Address; Count : size_t) return long
      with Import, Convention => C, External_Name => "write";
   function C_Pipe   (Ends : System.Address)                             return int
      with Import, Convention => C, External_Name => "pipe";
   function C_Signal (Signal_Number : int; Handler : System.Address)     return System.Address
      with Import, Convention => C, External_Name => "signal";

   function Reports_Changes return Boolean is (True);

   ------------
   -- Poller --
   ------------

   procedure Open_Poller (This : in out Poller; Failure : in out Error) is
      HANDLE : constant int := C_Kqueue;
      begin
         if HANDLE < 0 then Failure := Last_Failure; return; end if;
         if not Prepare_Descriptor (HANDLE, Non_Blocking => False) then
            Failure := Last_Failure;
            Close (Descriptor (HANDLE));
            return;
         end if;
         This.Handle := Descriptor (HANDLE);
         This.Open   := True;
         Failure     := NO_ERROR;
      end;

   procedure Close_Poller (This : in out Poller) is
      begin
         Close (This.Handle);
         This.Handle := NO_DESCRIPTOR;
         This.Open   := False;
      end;

   -- One change on its own: kevent stops at the first change that fails, and deleting a filter never added fails.
   -- A descriptor that cannot be watched is never reported; its owner times it out.
   procedure Change (This : Poller; Item : Descriptor; Filter, Flags : Unsigned_16) is
      Words : aliased Word_Array (0..STRIDE - 1) := (others => 0);
      begin
         Words (0) := Unsigned_64 (Item);
         Words (1) := Unsigned_64 (Filter) or Shift_Left (Unsigned_64 (Flags), 16);
         if C_Kevent (int (This.Handle), Words'Address, 1, System.Null_Address, 0, System.Null_Address) < 0 then
            null;
         end if;
      end;

   procedure Apply (This : Poller; Item : Descriptor; Wanted : Interest) is
      begin
         Change (This, Item, EVFILT_READ,  (if Wanted.Readable then EV_ADD or EV_CLEAR else EV_DELETE));
         Change (This, Item, EVFILT_WRITE, (if Wanted.Writable then EV_ADD or EV_CLEAR else EV_DELETE));
      end;

   procedure Watch   (This : in out Poller; Item : Descriptor; Wanted : Interest) is begin Apply (This, Item, Wanted); end;
   procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest) is begin Apply (This, Item, Wanted); end;
   procedure Unwatch (This : in out Poller; Item : Descriptor) is
      begin
         Apply (This, Item, (Readable => False, Writable => False));
      end;

   procedure Wait (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural) is
      Raw   : aliased Word_Array (0..Into'Length * STRIDE - 1);
      WAIT  : constant Milliseconds := Milliseconds'Max (0, Timeout);
      Bound : aliased Time_Spec     := (long (WAIT / 1000), long (WAIT mod 1000) * 1_000_000);
      GOT   : constant int          := C_Kevent (int (This.Handle), System.Null_Address, 0, Raw'Address, int (Into'Length),
                                                 (if Timeout < 0 then System.Null_Address else Bound'Address));
      begin
         Count := (if GOT < 0 then 0 else Natural'Min (Natural (GOT), Into'Length));   -- EINTR: an empty round
         for I in 0..Count - 1 loop
            declare
               FILTER : constant Unsigned_16 := Unsigned_16 (Raw (I * STRIDE + 1) and 16#FFFF#);
               FLAGS  : constant Unsigned_16 := Unsigned_16 (Shift_Right (Raw (I * STRIDE + 1), 16) and 16#FFFF#);
            begin
               Into (Into'First + I) := (Item     => Descriptor (Raw (I * STRIDE) and 16#7FFF_FFFF_FFFF_FFFF#),
                                         Readable => FILTER = EVFILT_READ,
                                         Writable => FILTER = EVFILT_WRITE,
                                         Closed   => (FLAGS and (EV_EOF or EV_ERROR)) /= 0);
            end;
         end loop;
      end;

   -----------
   -- Waker --
   -----------

   procedure Open_Waker (This : in out Waker; Failure : in out Error) is
      Ends : aliased array (1..2) of int := (-1, -1);
      begin
         if C_Pipe (Ends'Address) /= 0 then Failure := Last_Failure; return; end if;
         if not Prepare_Descriptor (Ends (1), Non_Blocking => True)
            or else not Prepare_Descriptor (Ends (2), Non_Blocking => True)
         then
            Failure := Last_Failure;
            Close (Descriptor (Ends (1)));
            Close (Descriptor (Ends (2)));
            return;
         end if;
         This.Read_End  := Descriptor (Ends (1));
         This.Write_End := Descriptor (Ends (2));
         Failure        := NO_ERROR;
      end;

   procedure Close_Waker (This : in out Waker) is
      begin
         Close (This.Read_End);
         Close (This.Write_End);
         This.Read_End  := NO_DESCRIPTOR;
         This.Write_End := NO_DESCRIPTOR;
      end;

   -- One byte into the pipe; all it needs is the descriptor, so a signal handler can call it. A full pipe is
   -- already signalled.
   procedure Poke (File : int) is
      Byte    : aliased Char := 'w';
      WRITTEN : constant long := C_Write (File, Byte'Address, 1);
      begin
         null;
      end;

   procedure Signal (This : Waker) is begin Poke (int (This.Write_End)); end;

   procedure Drain (This : Waker) is
      Bytes : aliased Str (1..DRAIN_BYTES);
      begin
         while C_Read (int (This.Read_End), Bytes'Address, DRAIN_BYTES) > 0 loop null; end loop;
      end;

   Termination_File : int := -1 with Atomic;

   procedure On_Termination (Signal_Number : int) with Convention => C;

   procedure On_Termination (Signal_Number : int) is
      FILE : constant int := Termination_File;
      begin
         if FILE >= 0 then Poke (FILE); end if;
      end;

   procedure Signal_On_Termination (This : Waker) is
      begin
         Termination_File := int (This.Write_End);
         declare
            OLD_INTERRUPT : constant System.Address := C_Signal (SIGINT,  On_Termination'Address);
            OLD_TERMINATE : constant System.Address := C_Signal (SIGTERM, On_Termination'Address);
         begin
            null;
         end;
      end;

end;
