-- Readiness on Linux: epoll, edge-triggered, and an eventfd as the Waker.

separate (Sparrow.IO)
package body Poll is

   EPOLLIN       : constant := 16#001#;
   EPOLLOUT      : constant := 16#004#;
   EPOLLERR      : constant := 16#008#;
   EPOLLHUP      : constant := 16#010#;
   EPOLLRDHUP    : constant := 16#2000#;
   EPOLLET       : constant := 16#8000_0000#;
   EPOLL_CLOEXEC : constant := 8#2000000#;
   EPOLL_CTL_ADD : constant := 1;
   EPOLL_CTL_DEL : constant := 2;
   EPOLL_CTL_MOD : constant := 3;
   EFD_NONBLOCK  : constant := 8#4000#;
   EFD_CLOEXEC   : constant := 8#2000000#;
   COUNTER_BYTES : constant := 8;
   STRIDE        : constant := 3;           -- struct epoll_event is packed: a 32-bit mask, then 64 bits of data
   DATA_WORD     : constant := 1;
   NOTHING       : constant Interest := (Readable => False, Writable => False);

   type Word_Array is array (Natural range <>) of aliased Unsigned_32 with Convention => C;

   function C_Epoll_Create1 (Flags : int)                                                    return int
      with Import, Convention => C, External_Name => "epoll_create1";
   function C_Epoll_Ctl     (Epoll : int; Operation : int; File : int; Event : System.Address) return int
      with Import, Convention => C, External_Name => "epoll_ctl";
   function C_Epoll_Wait    (Epoll : int; Events : System.Address; Max_Events, Timeout : int)  return int
      with Import, Convention => C, External_Name => "epoll_wait";
   function C_Eventfd       (Initial : unsigned; Flags : int)                                 return int
      with Import, Convention => C, External_Name => "eventfd";

   -- TODO: BUG-24: the IO body's imports of these are not declared in this subunit's module, so it has its own.
   function C_Read   (File : int; Into : System.Address; Count : size_t) return long
      with Import, Convention => C, External_Name => "read";
   function C_Write  (File : int; From : System.Address; Count : size_t) return long
      with Import, Convention => C, External_Name => "write";
   function C_Signal (Signal_Number : int; Handler : System.Address)     return System.Address
      with Import, Convention => C, External_Name => "signal";

   function Reports_Changes return Boolean is (True);

   ------------
   -- Poller --
   ------------

   procedure Open_Poller (This : in out Poller; Failure : in out Error) is
      HANDLE : constant int := C_Epoll_Create1 (EPOLL_CLOEXEC);
      begin
         if HANDLE < 0 then Failure := Last_Failure; return; end if;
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

   procedure Control (This : Poller; Operation : int; Item : Descriptor; Wanted : Interest) is
      Event : aliased Word_Array (0..3) := (others => 0);
      begin
         Event (0)         := EPOLLET or EPOLLRDHUP or (if Wanted.Readable then EPOLLIN else 0)
                              or (if Wanted.Writable then EPOLLOUT else 0);
         Event (DATA_WORD) := Unsigned_32 (Item);
         if C_Epoll_Ctl (int (This.Handle), Operation, int (Item), Event'Address) /= 0 then null; end if;
      end;

   procedure Watch   (This : in out Poller; Item : Descriptor; Wanted : Interest) is
      begin Control (This, EPOLL_CTL_ADD, Item, Wanted);  end;
   procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest) is
      begin Control (This, EPOLL_CTL_MOD, Item, Wanted);  end;
   procedure Unwatch (This : in out Poller; Item : Descriptor) is
      begin Control (This, EPOLL_CTL_DEL, Item, NOTHING); end;

   procedure Wait (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural) is
      Raw      : aliased Word_Array (0..Into'Length * STRIDE - 1);
      WAIT_FOR : constant int := (if Timeout < 0 then -1 else int (Milliseconds'Min (Timeout, Milliseconds (int'Last))));
      GOT      : constant int := C_Epoll_Wait (int (This.Handle), Raw'Address, int (Into'Length), WAIT_FOR);
      begin
         Count := (if GOT < 0 then 0 else Natural'Min (Natural (GOT), Into'Length));
         for I in 0..Count - 1 loop
            declare
               MASK : constant Unsigned_32 := Raw (I * STRIDE);
            begin
               Into (Into'First + I) := (Item     => Descriptor (Raw (I * STRIDE + DATA_WORD)),
                                         Readable => (MASK and EPOLLIN) /= 0,
                                         Writable => (MASK and EPOLLOUT) /= 0,
                                         Closed   => (MASK and (EPOLLERR or EPOLLHUP or EPOLLRDHUP)) /= 0);
            end;
         end loop;
      end;

   -----------
   -- Waker --
   -----------

   procedure Open_Waker (This : in out Waker; Failure : in out Error) is
      HANDLE : constant int := C_Eventfd (0, EFD_NONBLOCK + EFD_CLOEXEC);
      begin
         if HANDLE < 0 then Failure := Last_Failure; return; end if;
         This.Read_End  := Descriptor (HANDLE);
         This.Write_End := Descriptor (HANDLE);
         Failure        := NO_ERROR;
      end;

   procedure Close_Waker (This : in out Waker) is
      begin
         Close (This.Read_End);
         This.Read_End  := NO_DESCRIPTOR;
         This.Write_End := NO_DESCRIPTOR;
      end;

   -- One write of the counter; all it needs is the descriptor, so a signal handler can call it.
   procedure Raise_Counter (File : int) is
      One     : aliased Unsigned_64 := 1;
      WRITTEN : constant long       := C_Write (File, One'Address, COUNTER_BYTES);
      begin
         null;
      end;

   procedure Signal (This : Waker) is begin Raise_Counter (int (This.Write_End)); end;

   procedure Drain (This : Waker) is
      Value : aliased Unsigned_64;
      GOT   : constant long := C_Read (int (This.Read_End), Value'Address, COUNTER_BYTES);
      begin
         null;
      end;

   Termination_File : int := -1 with Atomic;

   procedure On_Termination (Signal_Number : int) with Convention => C;

   procedure On_Termination (Signal_Number : int) is
      FILE : constant int := Termination_File;
      begin
         if FILE >= 0 then Raise_Counter (FILE); end if;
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
