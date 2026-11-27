-- Sparrow.IO on POSIX systems: Linux, macOS and FreeBSD. Sparrow_Platform (src/os/<system>) holds the numbers and
-- layouts that differ between them, and the Poll subunit (src/os/linux or src/os/bsd) the readiness polling.

with Unchecked_Conversion;
-- TODO: BUG-21: the root spec's with of System does not count for an address clause here.
with System;
with Sparrow_Platform; use Sparrow_Platform;

separate (Sparrow)
package body IO is

   use Interfaces.C;

   type Address_Word is mod 2 ** 64;

   function To_Address is new Unchecked_Conversion (Address_Word, System.Address);
   function To_Word    is new Unchecked_Conversion (System.Address, Address_Word);

   function Terminated   (Item : Str)                             return Str            is (Item & NUL);
   function Address_Plus (Item : System.Address; By : Natural)    return System.Address
      is (To_Address (To_Word (Item) + Address_Word (By)));

   -----------
   -- POSIX --
   -----------

   SIGINT  : constant := 2;
   SIGPIPE : constant := 13;
   SIGTERM : constant := 15;

   F_SETFD    : constant := 2;
   F_GETFL    : constant := 3;
   F_SETFL    : constant := 4;
   FD_CLOEXEC : constant := 1;

   STANDARD_ERROR : constant := 2;

   -- TODO: BUG-1: paths and names are addresses; a C import of an unconstrained array also passes its bounds.
   function C_Read      (File : int; Into : System.Address; Count : size_t)                   return long
      with Import, Convention => C, External_Name => "read";
   function C_Write     (File : int; From : System.Address; Count : size_t)                   return long
      with Import, Convention => C, External_Name => "write";
   function C_Pread     (File : int; Into : System.Address; Count : size_t; Offset : long)    return long
      with Import, Convention => C, External_Name => "pread";
   function C_Close     (File : int)                                                          return int
      with Import, Convention => C, External_Name => "close";
   function C_Open      (Path : System.Address; Flags : int; Mode : int)                      return int
      with Import, Convention => C_Variadic_2, External_Name => "open";
   function C_Pipe      (Ends : System.Address)                                               return int
      with Import, Convention => C, External_Name => "pipe";
   function C_Signal    (Signal_Number : int; Handler : System.Address)                       return System.Address
      with Import, Convention => C, External_Name => "signal";
   function C_Fcntl     (File : int; Command : int; Argument : int)                           return int
      with Import, Convention => C_Variadic_2, External_Name => "fcntl";
   function C_Getenv    (Name : System.Address)                                               return System.Address
      with Import, Convention => C, External_Name => "getenv";
   function C_Strerror  (Code : int)                                                          return System.Address
      with Import, Convention => C, External_Name => "strerror";
   function C_Sysconf   (Name : int)                                                          return long
      with Import, Convention => C, External_Name => "sysconf";
   function C_Unlink    (Path : System.Address)                                               return int
      with Import, Convention => C, External_Name => "unlink";
   function C_Mkdir     (Path : System.Address; Mode : int)                                   return int
      with Import, Convention => C, External_Name => "mkdir";
   function C_Rename    (From, To : System.Address)                                           return int
      with Import, Convention => C, External_Name => "rename";
   function C_Closedir  (Directory : System.Address)                                          return int
      with Import, Convention => C, External_Name => "closedir";
   procedure C_Exit     (Code : int)
      with Import, Convention => C, External_Name => "_exit";

   function Last_Errno return int is (Errno_Location.all);

   function Classify (Code : int) return Error
      is ((Kind => (case Code is
                      when EAGAIN                                       => Would_Block,
                      when EINTR                                        => Interrupted,
                      when EPIPE | ECONNABORTED | ECONNRESET | ENOTCONN => Connection_Closed,
                      when ECONNREFUSED                                 => Connection_Refused,
                      when ETIMEDOUT | EINPROGRESS                      => Timed_Out,
                      when EADDRINUSE                                   => Address_In_Use,
                      when EPERM | EACCES                               => Not_Permitted,
                      when ENFILE | EMFILE                              => Out_Of_Descriptors,
                      when ENOMEM | ENOBUFS                             => Out_Of_Memory,
                      when others                                       => Other),
           Code => Integer (Code)));

   -- The last error, never None: a call that failed without setting errno is reported as Other.
   function Last_Failure return Error
      is (declare
            RESULT : constant Error := Classify (Last_Errno);
          begin
            (if RESULT.Kind = None then (Kind => Other, Code => RESULT.Code) else RESULT));

   function C_Setsockopt (Socket : int; Level, Name : int; Value : System.Address; Length : unsigned) return int
      with Import, Convention => C, External_Name => "setsockopt";

   -- Close-on-exec, optionally non-blocking, and no SIGPIPE where the system has a socket option for it.
   function Prepare_Descriptor (File : int; Non_Blocking : Boolean) return Boolean is
      FLAGS   : constant int := C_Fcntl (File, F_GETFL, 0);
      Enabled : aliased int  := 1;
      begin
         if FLAGS < 0 or else C_Fcntl (File, F_SETFD, FD_CLOEXEC) < 0 then return False; end if;
         if Non_Blocking and then (FLAGS / O_NONBLOCK) mod 2 = 0 and then C_Fcntl (File, F_SETFL, FLAGS + O_NONBLOCK) < 0 then
            return False;
         end if;
         if SO_NOSIGPIPE /= 0 and then C_Setsockopt (File, SOL_SOCKET, SO_NOSIGPIPE, Enabled'Address, int'Size / 8) < 0 then
            null;
         end if;
         return True;
      end;

   ----------------
   -- Descriptor --
   ----------------

   MAX_MESSAGE : constant := 200;

   function Error_Message (Code : Integer) return Str is (From_C (C_Strerror (int (Code))));

   function Message (Result : Error) return Str
      is (declare
            TEXT : constant Str := Error_Message (Result.Code);
          begin
            (if TEXT'Length <= MAX_MESSAGE then TEXT else Str'(TEXT (TEXT'First..TEXT'First + MAX_MESSAGE - 1))));

   procedure Close (Item : Descriptor) is
      begin
         if Item /= NO_DESCRIPTOR and then C_Close (int (Item)) /= 0 then null; end if;
      end;

   --------------------
   -- Socket Storage --
   --------------------

   -- A sockaddr_in or sockaddr_in6 as bytes. Linux starts it with a 16-bit family; the BSDs with a length byte, then
   -- an 8-bit family.

   AF_INET      : constant := 2;
   INET_LENGTH  : constant := 16;
   INET6_LENGTH : constant := 28;
   INET_FIRST   : constant := 5;
   INET6_FIRST  : constant := 9;

   subtype Storage is Byte_Array (1..128);

   function Family_Code (Address : IP_Address) return Unsigned_8
      is (if Family_Of (Address) = Version_4 then AF_INET else AF_INET6);

   procedure Encode (Address : IP_Address; Port : Unsigned_16; Into : in out Storage; Length : in out Positive) is
      RAW    : constant Byte_Array := Bytes (Address);
      FIRST  : constant Positive   := (if RAW'Length = 4 then INET_FIRST else INET6_FIRST);
      FAMILY : constant Unsigned_8 := Family_Code (Address);
      begin
         Length                               := (if RAW'Length = 4 then INET_LENGTH else INET6_LENGTH);
         Into                                 := (others => 0);
         -- TODO: BUG-9: qualify each branch; a positional aggregate in a conditional is not slid onto a slice.
         Into (1..2)                          := (if SOCKADDR_LENGTH_BYTE then Byte_Array'(Unsigned_8 (Length), FAMILY)
                                                  else Byte_Array'(FAMILY, 0));
         Into (3..4)                          := (Unsigned_8 (Shift_Right (Port, 8)), Unsigned_8 (Port and 255));
         Into (FIRST..FIRST + RAW'Length - 1) := RAW;
      end;

   procedure Decode (From : Storage; Address : in out IP_Address; Port : in out Unsigned_16; Known : in out Boolean) is
      FAMILY : constant Unsigned_8 := (if SOCKADDR_LENGTH_BYTE then From (2) else From (1));
      WIDE   : constant Boolean    := not SOCKADDR_LENGTH_BYTE and then From (2) /= 0;
      begin
         Known   := not WIDE and then (FAMILY = AF_INET or else FAMILY = AF_INET6);
         Port    := (if Known then Unsigned_16 (From (3)) * 256 + Unsigned_16 (From (4)) else 0);
         Address := (if not Known          then ANY_IPV4
                     elsif FAMILY = AF_INET then From_Bytes (From (INET_FIRST..INET_FIRST + 3))
                     else                       From_Bytes (From (INET6_FIRST..INET6_FIRST + 15)));
      end;

   -------------
   -- Sockets --
   -------------

   AF_UNSPEC    : constant := 0;
   SOCK_STREAM  : constant := 1;
   IPPROTO_TCP  : constant := 6;
   TCP_NODELAY  : constant := 1;
   IPPROTO_IPV6 : constant := 41;
   MAX_BACKLOG  : constant := 65_535;
   MIN_ADDRESS  : constant := 16;
   INT_BYTES    : constant unsigned := int'Size / 8;

   type IO_Vector is record
         Base   : System.Address;
         Length : size_t;
      end record with Convention => C;

   type Time_Value is record
         Seconds      : long;
         Microseconds : long;
      end record with Convention => C;

   type Raw_Address is record
         Bytes  : aliased Storage  := (others => 0);
         Length : aliased unsigned := Storage'Length;
      end record;
   for Raw_Address'Alignment use 8;

   function  C_Socket       (Domain, Kind, Protocol : int)                             return int
      with Import, Convention => C, External_Name => "socket";
   function  C_Bind         (Socket : int; Address : System.Address; Length : unsigned) return int
      with Import, Convention => C, External_Name => "bind";
   function  C_Listen       (Socket : int; Backlog : int)                               return int
      with Import, Convention => C, External_Name => "listen";
   function  C_Accept       (Socket : int; Address, Length : System.Address)            return int
      with Import, Convention => C, External_Name => "accept";
   function  C_Connect      (Socket : int; Address : System.Address; Length : unsigned) return int
      with Import, Convention => C, External_Name => "connect";
   function  C_Writev       (Socket : int; Vectors : System.Address; Count : int)       return long
      with Import, Convention => C, External_Name => "writev";
   function  C_Getaddrinfo  (Node, Service, Hints, Result : System.Address)             return int
      with Import, Convention => C, External_Name => "getaddrinfo";
   procedure C_Freeaddrinfo (Result : Address_Info_Access)
      with Import, Convention => C, External_Name => "freeaddrinfo";

   function To_Raw (Address : IP_Address; Port : Port_Number) return Raw_Address is
      Result : Raw_Address;
      Length : Positive;
      begin
         Encode (Address, Unsigned_16 (Port), Result.Bytes, Length);
         Result.Length := unsigned (Length);
         return Result;
      end;

   procedure Set (Socket : int; Level, Name : int; Value : int) is
      Option : aliased int := Value;
      begin
         if C_Setsockopt (Socket, Level, Name, Option'Address, INT_BYTES) /= 0 then null; end if;
      end;

   procedure Fail (Socket : int; Failure : in out Error) is
      begin
         Failure := Last_Failure;
         if C_Close (Socket) /= 0 then null; end if;
      end;

   procedure Resolve_All (Host : Str; Addresses : in out Address_List; Count : in out Natural) is
      C_HOST    : aliased constant Str := Terminated (Host);
      Hints     : aliased Address_Info := (Family => AF_UNSPEC, Socket_Type => SOCK_STREAM, others => <>);
      Result    : aliased Address_Info_Access;
      Entry_Now : Address_Info_Access;
      Found     : Boolean;
      begin
         Addresses := (others => LOOPBACK);
         Count     := 0;
         Parse_Address (Host, Addresses (Addresses'First), Found);
         if Found then Count := 1; return; end if;
         if Host'Length = 0 or else Index (Host, NUL) /= 0 then return; end if;
         -- TODO: BUG-6: Result'Access raises CONSTRAINT_ERROR when Result is null, so the pointer is passed by address.
         if C_Getaddrinfo (C_HOST'Address, System.Null_Address, Hints'Address, Result'Address) /= 0 or else Result = null then
            return;
         end if;
         Entry_Now := Result;
         while Entry_Now /= null and then Count < Addresses'Length loop
            if Entry_Now.Address /= System.Null_Address and then Entry_Now.Address_Length in MIN_ADDRESS..Storage'Length then
               declare
                  Given   : Byte_Array (1..Natural (Entry_Now.Address_Length)) with Import, Address => Entry_Now.Address;
                  Where   : Storage := (others => 0);
                  Port    : Unsigned_16;
                  Decoded : IP_Address;
               begin
                  Where (Given'Range) := Given;
                  Decode (Where, Decoded, Port, Found);
                  if Found and then (for all I in 1..Count => Addresses (Addresses'First - 1 + I) /= Decoded) then
                     Count                                   := Count + 1;
                     Addresses (Addresses'First - 1 + Count) := Decoded;
                  end if;
               end;
            end if;
            Entry_Now := Entry_Now.Next;
         end loop;
         C_Freeaddrinfo (Result);
      end;

   procedure Resolve (Host : Str; Address : in out IP_Address; Found : in out Boolean) is
      First : Address_List (1..1);
      Count : Natural;
      begin
         Resolve_All (Host, First, Count);
         Address := First (1);
         Found   := Count = 1;
      end;

   function Shares_Ports return Boolean is (BALANCES_PORTS);

   procedure Open_Listener (Address    : IP_Address;
                            Port       : Port_Number;
                            Listener   : in out Descriptor;
                            Failure    : in out Error;
                            Share_Port : Boolean  := True;
                            Backlog    : Positive := 4096) is
      SOCKET : constant int        := C_Socket (int (Family_Code (Address)), SOCK_STREAM, 0);
      Where  : aliased Raw_Address := To_Raw (Address, Port);
      begin
         Listener := NO_DESCRIPTOR;
         if SOCKET < 0 then
            Failure := Last_Failure;
            if Address = ANY_IPV6 then Open_Listener (ANY_IPV4, Port, Listener, Failure, Share_Port, Backlog); end if;
            return;
         end if;
         Set (SOCKET, SOL_SOCKET, SO_REUSEADDR, 1);
         if Share_Port and then BALANCES_PORTS then Set (SOCKET, SOL_SOCKET, SO_SHARE_PORT, 1); end if;
         if Address = ANY_IPV6                 then Set (SOCKET, IPPROTO_IPV6, IPV6_V6ONLY, 0);  end if;
         if not Prepare_Descriptor (SOCKET, Non_Blocking => True)
            or else C_Bind (SOCKET, Where.Bytes'Address, Where.Length) /= 0
            or else C_Listen (SOCKET, int (Integer'Min (Backlog, MAX_BACKLOG))) /= 0
         then
            Fail (SOCKET, Failure);
            return;
         end if;
         Listener := Descriptor (SOCKET);
         Failure  := NO_ERROR;
      end;

   procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Peer : in out IP_Address;
                            Failure  : in out Error) is
      Where    : aliased Raw_Address;
      ACCEPTED : constant int := C_Accept (int (Listener), Where.Bytes'Address, Where.Length'Address);
      Port     : Unsigned_16;
      Known    : Boolean;
      Decoded  : IP_Address;
      begin
         Socket := NO_DESCRIPTOR;
         Peer   := ANY_IPV4;
         if ACCEPTED < 0 then Failure := Last_Failure; return; end if;
         if not Prepare_Descriptor (ACCEPTED, Non_Blocking => True) then Fail (ACCEPTED, Failure); return; end if;
         Set (ACCEPTED, IPPROTO_TCP, TCP_NODELAY, 1);
         Decode (Where.Bytes, Decoded, Port, Known);
         Socket  := Descriptor (ACCEPTED);
         Peer    := (if Known then Unmapped (Decoded) else ANY_IPV4);
         Failure := NO_ERROR;
      end;

   procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Failure : in out Error) is
      Peer : IP_Address;
      begin
         Accept_Client (Listener, Socket, Peer, Failure);
      end;

   procedure Bound_Waits (Socket : int; Timeout : Milliseconds) is
      Bound : aliased Time_Value := (long (Timeout / 1000), long (Timeout mod 1000) * 1000);
      begin
         if C_Setsockopt (Socket, SOL_SOCKET, SO_RCVTIMEO, Bound'Address, Time_Value'Size / 8) /= 0
            or else C_Setsockopt (Socket, SOL_SOCKET, SO_SNDTIMEO, Bound'Address, Time_Value'Size / 8) /= 0
         then
            null;
         end if;
      end;

   procedure Set_Timeout (Socket : Descriptor; Timeout : Milliseconds) is begin Bound_Waits (int (Socket), Timeout); end;

   procedure Connect (Address : IP_Address;
                      Port    : Port_Number;
                      Socket  : in out Descriptor;
                      Failure : in out Error;
                      Timeout : Milliseconds := 0) is
      OPENED : constant int        := C_Socket (int (Family_Code (Address)), SOCK_STREAM, 0);
      Where  : aliased Raw_Address := To_Raw (Address, Port);
      begin
         Socket := NO_DESCRIPTOR;
         if OPENED < 0 then Failure := Last_Failure; return; end if;
         if not Prepare_Descriptor (OPENED, Non_Blocking => False) then Fail (OPENED, Failure); return; end if;
         if Timeout > 0 then Bound_Waits (OPENED, Timeout); end if;
         if C_Connect (OPENED, Where.Bytes'Address, Where.Length) /= 0 then Fail (OPENED, Failure); return; end if;
         Set (OPENED, IPPROTO_TCP, TCP_NODELAY, 1);
         Socket  := Descriptor (OPENED);
         Failure := NO_ERROR;
      end;

   procedure Report (Got : long; Limit : Natural; Count : in out Integer; Failure : in out Error) is
      begin
         if Got < 0 or else Got > long (Limit) then
            Count   := -1;
            Failure := Last_Failure;
         else
            Count   := Integer (Got);
            Failure := NO_ERROR;
         end if;
      end;

   procedure Receive (Socket : Descriptor; Into : in out Str; Count : in out Integer; Failure : in out Error) is
      begin
         Report (C_Read (int (Socket), Into (Into'First)'Address, size_t (Into'Length)), Into'Length, Count, Failure);
      end;

   procedure Send (Socket : Descriptor; From : Str; Count : in out Integer; Failure : in out Error) is
      begin
         Report (C_Write (int (Socket), From (From'First)'Address, size_t (From'Length)), From'Length, Count, Failure);
      end;

   procedure Send_Pair (Socket : Descriptor; Head, Content : Str; Count : in out Integer; Failure : in out Error) is
      EMPTY   : constant Boolean := Content'Length = 0;
      Vectors : aliased array (1..2) of IO_Vector :=
         ((Head (Head'First)'Address, size_t (Head'Length)),
          ((if EMPTY then System.Null_Address else Content (Content'First)'Address), size_t (Content'Length)));
      begin
         Report (C_Writev (int (Socket), Vectors'Address, (if EMPTY then 1 else 2)), Head'Length + Content'Length, Count, Failure);
      end;

   ------------
   -- Events --
   ------------

   -- epoll and kqueue keep the watch list in the kernel.
   type Watch_List is null record;

   package Poll is
      function  Reports_Changes                                                                       return Boolean;
      procedure Open_Poller   (This : in out Poller; Failure : in out Error);
      procedure Close_Poller  (This : in out Poller);
      procedure Watch         (This : in out Poller; Item : Descriptor; Wanted : Interest);
      procedure Rewatch       (This : in out Poller; Item : Descriptor; Wanted : Interest);
      procedure Unwatch       (This : in out Poller; Item : Descriptor);
      procedure Wait          (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural);
      procedure Open_Waker    (This : in out Waker; Failure : in out Error);
      procedure Close_Waker   (This : in out Waker);
      procedure Signal        (This : Waker);
      procedure Drain         (This : Waker);
      procedure Signal_On_Termination (This : Waker);
   end;

   package body Poll is separate;

   function  Reports_Changes return Boolean renames Poll.Reports_Changes;

   procedure Open    (This : in out Poller; Failure : in out Error)             renames Poll.Open_Poller;
   procedure Close   (This : in out Poller)                                     renames Poll.Close_Poller;
   procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest) renames Poll.Rewatch;
   procedure Unwatch (This : in out Poller; Item : Descriptor)                  renames Poll.Unwatch;
   procedure Wait    (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural)
      renames Poll.Wait;

   procedure Watch (This : in out Poller; Item : Descriptor; Wanted : Interest := (others => <>)) is
      begin
         Poll.Watch (This, Item, Wanted);
      end;

   procedure Open                  (This : in out Waker; Failure : in out Error) renames Poll.Open_Waker;
   procedure Close                 (This : in out Waker)                         renames Poll.Close_Waker;
   procedure Signal                (This : Waker)                                renames Poll.Signal;
   procedure Drain                 (This : Waker)                                renames Poll.Drain;
   procedure Signal_On_Termination (This : Waker)                                renames Poll.Signal_On_Termination;

   -------------
   -- Process --
   -------------

   SIG_IGN       : constant := 1;
   DEFAULT_LIMIT : constant := 1024;

   type Resource_Limit is record
         Current, Maximum : Unsigned_64;
      end record with Convention => C;

   function C_Getrlimit (Resource : int; Limit : access Resource_Limit) return int
      with Import, Convention => C, External_Name => "getrlimit";
   function C_Setrlimit (Resource : int; Limit : access Resource_Limit) return int
      with Import, Convention => C, External_Name => "setrlimit";

   -- A peer that closes its end must not kill the process with SIGPIPE.
   procedure Prepare_Networking (Ready : in out Boolean) is
      PREVIOUS : constant System.Address := C_Signal (SIGPIPE, To_Address (SIG_IGN));
      begin
         Ready := True;
      end;

   procedure Raise_Descriptor_Limit (Limit : in out Natural) is
      Now : aliased Resource_Limit;
      begin
         Limit := DEFAULT_LIMIT;
         if C_Getrlimit (RLIMIT_NOFILE, Now'Access) /= 0 then return; end if;
         declare
            WANTED : constant Unsigned_64 := Unsigned_64'Min (Now.Maximum, MAX_DESCRIPTOR_LIMIT);
         begin
            if Now.Current < WANTED then
               Now.Current := WANTED;
               if C_Setrlimit (RLIMIT_NOFILE, Now'Access) /= 0 or else C_Getrlimit (RLIMIT_NOFILE, Now'Access) /= 0 then null; end if;
            end if;
         end;
         Limit := Natural (Unsigned_64'Min (Now.Current, MAX_DESCRIPTOR_LIMIT));
      end;

   function Write_All (File : int; Item : Str) return Boolean is
      Done : Natural := 0;
      Sent : long;
      begin
         while Done < Item'Length loop
            Sent := C_Write (File, Item (Item'First + Done)'Address, size_t (Item'Length - Done));
            if Sent <= 0 and then not (Sent < 0 and then Last_Errno = EINTR) then return False; end if;
            if Sent > 0 then Done := Done + Natural (Sent); end if;
         end loop;
         return True;
      end;

   function Write_Standard_Error (Item : Str) return Boolean is (Write_All (STANDARD_ERROR, Item));

   procedure Log (Message : Str) is
      begin
         if not Write_Standard_Error (Message & LF) then null; end if;
      end;

   function Environment_Value (Name : Str) return Str is
      C_NAME : aliased constant Str := Terminated (Name);
      begin
         return From_C (C_Getenv (C_NAME'Address));
      end;

   function Processor_Count return Positive is (Positive (long'Max (1, C_Sysconf (SC_NPROCESSORS_ONLN))));

   procedure Quit (Code : Integer) is begin C_Exit (int (Code)); end;

   ------------
   -- Clocks --
   ------------

   type Timespec is record
         Seconds     : long := 0;
         Nanoseconds : long := 0;
      end record with Convention => C;

   function C_Clock_Gettime (Clock : int; Into : access Timespec) return int
      with Import, Convention => C, External_Name => "clock_gettime";

   function Nanoseconds_Of (Clock : int) return Long is
      Time : aliased Timespec;
      begin
         if C_Clock_Gettime (Clock, Time'Access) /= 0 then return 0; end if;
         return Long (Time.Seconds) * 1_000_000_000 + Long (Time.Nanoseconds);
      end;

   function Realtime_Nanoseconds  (Precise : Boolean) return Long
      is (Nanoseconds_Of (if Precise then CLOCK_REALTIME else CLOCK_REALTIME_FAST));
   function Monotonic_Nanoseconds (Precise : Boolean) return Long
      is (Nanoseconds_Of (if Precise then CLOCK_MONOTONIC else CLOCK_MONOTONIC_FAST));

   -----------
   -- Files --
   -----------

   MODE_DIRECTORY : constant := 4;
   MODE_FILE      : constant := 8;
   TYPE_UNKNOWN   : constant := 0;
   TYPE_FILE      : constant := 8;

   type Stat_Bytes is array (0..STAT_SIZE - 1) of Interfaces.C.unsigned_char;

   -- A little-endian unsigned integer of Width bytes at Offset.
   function Word_At (Data : Stat_Bytes; Offset, Width : Natural) return Long
      is (if Width = 0 then 0 else Word_At (Data, Offset + 1, Width - 1) * 256 + Long (Data (Offset)));

   function Status_Of (Path : Str) return File_Status is
      C_PATH : aliased constant Str := Terminated (Path);
      Data   : aliased Stat_Bytes;
      begin
         if C_Stat (C_PATH'Address, Data'Address) /= 0 then return (others => <>); end if;
         declare
            MODE : constant Long := Word_At (Data, STAT_MODE_OFFSET, STAT_MODE_WIDTH) / 8#10000# mod 16;
         begin
            return (Kind     => (case MODE is
                                   when MODE_DIRECTORY => Directory,
                                   when MODE_FILE      => Regular,
                                   when others         => Other),
                    Size     => Word_At (Data, STAT_SIZE_OFFSET, 8),
                    Modified => Word_At (Data, STAT_MTIME_OFFSET, 8));
         end;
      end;

   function Rename (From, To : Str) return Boolean is
      C_FROM : aliased constant Str := Terminated (From);
      C_TO   : aliased constant Str := Terminated (To);
      begin
         return C_Rename (C_FROM'Address, C_TO'Address) = 0;
      end;

   function Delete (Path : Str) return Boolean is
      C_PATH : aliased constant Str := Terminated (Path);
      begin
         return C_Unlink (C_PATH'Address) = 0;
      end;

   function Make_Directory (Path : Str) return Boolean is
      C_PATH : aliased constant Str := Terminated (Path);
      begin
         return C_Mkdir (C_PATH'Address, 8#755#) = 0;
      end;

   function Open_File (Path : Str; Create : Boolean) return Integer is
      C_PATH : aliased constant Str := Terminated (Path);
      begin
         return Integer (C_Open (C_PATH'Address, (if Create then O_WRONLY_CREATE else O_RDONLY), 8#644#));
      end;

   function Read_File (File : Integer; Into : System.Address; Count : Natural) return Integer
      is (Integer (C_Read (int (File), Into, size_t (Count))));

   function Write_File (File : Integer; Data : Str) return Boolean is (Write_All (int (File), Data));
   function Close_File (File : Integer)             return Boolean is (C_Close (int (File)) = 0);

   function Read_At (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Integer is
      FILE : constant Integer := Open_File (Path, Create => False);
      Done : Natural          := 0;
      Got  : long;
      begin
         if FILE < 0 then return -1; end if;
         while Done < Count loop
            Got := C_Pread (int (FILE), Address_Plus (Into, Done), size_t (Count - Done), long (Offset) + long (Done));
            exit when Got = 0;
            if Got < 0 then
               if not Close_File (FILE) then null; end if;
               return -1;
            end if;
            Done := Done + Natural (Got);
         end loop;
         if not Close_File (FILE) then null; end if;
         return Done;
      end;

   procedure List_Files (Directory : Str; Names : in out Str_Unbound; Opened : in out Boolean) is
      C_PATH   : aliased constant Str := Terminated (Directory);
      HANDLE   : constant System.Address := C_Opendir (C_PATH'Address);
      Entry_At : System.Address;
      begin
         Names  := NULL_STR_UNBOUND;
         Opened := HANDLE /= System.Null_Address;
         if not Opened then return; end if;
         loop
            Entry_At := C_Readdir (HANDLE);
            exit when Entry_At = System.Null_Address;
            declare
               KIND : constant Natural := Char'Pos (From_C (Address_Plus (Entry_At, DIRENT_TYPE_OFFSET), 1) (1));
               NAME : constant Str     := From_C (Address_Plus (Entry_At, DIRENT_NAME_OFFSET));
            begin
               if KIND = TYPE_FILE
                  or else (KIND = TYPE_UNKNOWN and then Status_Of (Compose (Directory, NAME)).Kind = Regular)
               then
                  Append (Names, NAME & NUL);
               end if;
            end;
         end loop;
         if C_Closedir (HANDLE) /= 0 then null; end if;
      end;

end;
