-- Sparrow.IO on Windows (x86-64): Winsock 2 for sockets, WSAPoll for readiness, the C runtime for files and the
-- environment, and Win32 for the clocks. Every Descriptor here is a SOCKET, the Waker's included.
--
-- UNTESTED at run time: type-checked on Linux; the full build under Wine stops at the link (2026-11-27).
-- Windows is LLP64: a C long is 32 bits, so DWORD, ULONG and long parameters are Unsigned_32 or Integer_32 below.

with Unchecked_Conversion;
with Unchecked_Deallocation;

separate (Sparrow)
package body IO is

   use Interfaces.C;

   type Address_Word is mod 2 ** 64;

   function To_Address is new Unchecked_Conversion (Address_Word, System.Address);
   function To_Word    is new Unchecked_Conversion (System.Address, Address_Word);

   function Address_Plus (Item : System.Address; By : Natural) return System.Address
      is (To_Address (To_Word (Item) + Address_Word (By)));

   -------------
   -- Winsock --
   -------------

   type Socket_Handle is new Unsigned_64;   -- SOCKET (UINT_PTR)

   INVALID_SOCKET : constant Socket_Handle := Socket_Handle'Last;
   SOCKET_ERROR   : constant               := -1;

   function To_Handle     (Item : Descriptor)    return Socket_Handle is (Socket_Handle (Item));
   function To_Descriptor (Item : Socket_Handle) return Descriptor
      is (if Item = INVALID_SOCKET or else Item > Socket_Handle (Descriptor'Last) then NO_DESCRIPTOR else Descriptor (Item));

   AF_UNSPEC           : constant := 0;
   AF_INET             : constant := 2;
   AF_INET6            : constant := 23;
   SOCK_STREAM         : constant := 1;
   IPPROTO_TCP         : constant := 6;
   IPPROTO_IPV6        : constant := 41;
   TCP_NODELAY         : constant := 1;
   IPV6_V6ONLY         : constant := 27;
   SOL_SOCKET          : constant := 16#FFFF#;
   SO_SNDTIMEO         : constant := 16#1005#;
   SO_RCVTIMEO         : constant := 16#1006#;
   SO_EXCLUSIVEADDRUSE : constant := -5;              -- ~SO_REUSEADDR: no other socket may take the port
   FIONBIO             : constant := -2_147_195_266;  -- 0x8004667E as a 32-bit long
   MAX_BACKLOG         : constant := 65_535;
   MAX_CHUNK           : constant := 2 ** 30;         -- Winsock lengths are ints
   MIN_ADDRESS         : constant := 16;
   INT_BYTES           : constant int := int'Size / 8;

   WSAEINTR        : constant := 10_004;
   WSAEACCES       : constant := 10_013;
   WSAEMFILE       : constant := 10_024;
   WSAEWOULDBLOCK  : constant := 10_035;
   WSAEINPROGRESS  : constant := 10_036;
   WSAEADDRINUSE   : constant := 10_048;
   WSAECONNABORTED : constant := 10_053;
   WSAECONNRESET   : constant := 10_054;
   WSAENOBUFS      : constant := 10_055;
   WSAENOTCONN     : constant := 10_057;
   WSAESHUTDOWN    : constant := 10_058;
   WSAETIMEDOUT    : constant := 10_060;
   WSAECONNREFUSED : constant := 10_061;

   function C_Socket        (Domain, Kind, Protocol : int)                                          return Socket_Handle
      with Import, Convention => C, External_Name => "socket";
   function C_Closesocket   (Socket : Socket_Handle)                                                return int
      with Import, Convention => C, External_Name => "closesocket";
   function C_Ioctlsocket   (Socket : Socket_Handle; Command : Integer_32; Argument : System.Address) return int
      with Import, Convention => C, External_Name => "ioctlsocket";
   function C_Setsockopt    (Socket : Socket_Handle; Level, Name : int; Value : System.Address; Length : int) return int
      with Import, Convention => C, External_Name => "setsockopt";
   function C_Bind          (Socket : Socket_Handle; Address : System.Address; Length : int)         return int
      with Import, Convention => C, External_Name => "bind";
   function C_Listen        (Socket : Socket_Handle; Backlog : int)                                  return int
      with Import, Convention => C, External_Name => "listen";
   function C_Accept        (Socket : Socket_Handle; Address, Length : System.Address)               return Socket_Handle
      with Import, Convention => C, External_Name => "accept";
   function C_Connect       (Socket : Socket_Handle; Address : System.Address; Length : int)         return int
      with Import, Convention => C, External_Name => "connect";
   function C_Getsockname   (Socket : Socket_Handle; Address, Length : System.Address)               return int
      with Import, Convention => C, External_Name => "getsockname";
   function C_Recv          (Socket : Socket_Handle; Into : System.Address; Length, Flags : int)     return int
      with Import, Convention => C, External_Name => "recv";
   function C_Send          (Socket : Socket_Handle; From : System.Address; Length, Flags : int)     return int
      with Import, Convention => C, External_Name => "send";
   function C_WSASend       (Socket     : Socket_Handle;
                             Buffers    : System.Address;
                             Count      : Unsigned_32;
                             Sent       : System.Address;
                             Flags      : Unsigned_32;
                             Overlapped : System.Address;
                             Completion : System.Address)                                           return int
      with Import, Convention => C, External_Name => "WSASend";
   function C_WSAGetLastError                                                                       return int
      with Import, Convention => C, External_Name => "WSAGetLastError";
   function C_WSAStartup    (Version : Unsigned_16; Data : System.Address)                           return int
      with Import, Convention => C, External_Name => "WSAStartup";
   function C_WSAPoll       (Entries : System.Address; Count : Unsigned_32; Timeout : int)           return int
      with Import, Convention => C, External_Name => "WSAPoll";

   function Classify (Code : int) return Error
      is ((Kind => (case Code is
                      when 0                                                           => None,
                      when WSAEWOULDBLOCK                                              => Would_Block,
                      when WSAEINTR                                                    => Interrupted,
                      when WSAECONNABORTED | WSAECONNRESET | WSAENOTCONN | WSAESHUTDOWN => Connection_Closed,
                      when WSAECONNREFUSED                                             => Connection_Refused,
                      when WSAETIMEDOUT | WSAEINPROGRESS                               => Timed_Out,
                      when WSAEADDRINUSE                                               => Address_In_Use,
                      when WSAEACCES                                                   => Not_Permitted,
                      when WSAEMFILE                                                   => Out_Of_Descriptors,
                      when WSAENOBUFS                                                  => Out_Of_Memory,
                      when others                                                      => Other),
           Code => Integer (Code)));

   -- The calling thread's last Winsock error, never None.
   function Last_Failure return Error
      is (declare
            RESULT : constant Error := Classify (C_WSAGetLastError);
          begin
            (if RESULT.Kind = None then (Kind => Other, Code => RESULT.Code) else RESULT));

   function Set_Non_Blocking (Socket : Socket_Handle) return Boolean is
      Enabled : aliased Unsigned_32 := 1;
      begin
         return C_Ioctlsocket (Socket, FIONBIO, Enabled'Address) = 0;
      end;

   ----------------
   -- Descriptor --
   ----------------

   function Message (Result : Error) return Str
      is (case Result.Code is
            when 0               => "no error",
            when WSAEWOULDBLOCK  => "the operation would block",
            when WSAEINTR        => "interrupted",
            when WSAECONNABORTED => "connection aborted",
            when WSAECONNRESET   => "connection reset by peer",
            when WSAENOTCONN     => "not connected",
            when WSAESHUTDOWN    => "the socket was shut down",
            when WSAECONNREFUSED => "connection refused",
            when WSAETIMEDOUT    => "timed out",
            when WSAEADDRINUSE   => "address already in use",
            when WSAEACCES       => "permission denied",
            when WSAEMFILE       => "too many open sockets",
            when WSAENOBUFS      => "no buffer space available",
            when others          => "Winsock error" & Image (Result.Code));

   -- The socket is released even when closesocket reports an error.
   procedure Close (Item : Descriptor) is
      begin
         if Item /= NO_DESCRIPTOR and then C_Closesocket (To_Handle (Item)) /= 0 then null; end if;
      end;

   --------------------
   -- Socket Storage --
   --------------------

   -- A sockaddr_in or sockaddr_in6 as bytes: a 16-bit family, the port, then the address.

   INET_LENGTH  : constant := 16;
   INET6_LENGTH : constant := 28;
   INET_FIRST   : constant := 5;
   INET6_FIRST  : constant := 9;

   subtype Storage is Byte_Array (1..128);

   function Family_Code (Address : IP_Address) return Unsigned_8
      is (if Family_Of (Address) = Version_4 then AF_INET else AF_INET6);

   procedure Encode (Address : IP_Address; Port : Unsigned_16; Into : in out Storage; Length : in out Positive) is
      RAW   : constant Byte_Array := Bytes (Address);
      FIRST : constant Positive   := (if RAW'Length = 4 then INET_FIRST else INET6_FIRST);
      begin
         Length                               := (if RAW'Length = 4 then INET_LENGTH else INET6_LENGTH);
         Into                                 := (others => 0);
         Into (1..2)                          := (Family_Code (Address), 0);
         Into (3..4)                          := (Unsigned_8 (Shift_Right (Port, 8)), Unsigned_8 (Port and 255));
         Into (FIRST..FIRST + RAW'Length - 1) := RAW;
      end;

   procedure Decode (From : Storage; Address : in out IP_Address; Port : in out Unsigned_16; Known : in out Boolean) is
      begin
         Known   := From (2) = 0 and then (From (1) = AF_INET or else From (1) = AF_INET6);
         Port    := (if Known then Unsigned_16 (From (3)) * 256 + Unsigned_16 (From (4)) else 0);
         Address := (if not Known          then ANY_IPV4
                     elsif From (1) = AF_INET then From_Bytes (From (INET_FIRST..INET_FIRST + 3))
                     else                         From_Bytes (From (INET6_FIRST..INET6_FIRST + 15)));
      end;

   -------------
   -- Sockets --
   -------------

   -- struct addrinfo (ADDRINFOA): the address length is a size_t, and the canonical name comes first.
   type Address_Info;
   type Address_Info_Access is access all Address_Info with Convention => C;
   type Address_Info is record
         Flags          : int            := 0;
         Family         : int            := 0;
         Socket_Type    : int            := 0;
         Protocol       : int            := 0;
         Address_Length : size_t         := 0;
         Canonical_Name : System.Address := System.Null_Address;
         Address        : System.Address := System.Null_Address;
         Next           : Address_Info_Access;
      end record with Convention => C;

   function  C_Getaddrinfo  (Node    : Str;
                             Service : System.Address;
                             Hints   : access constant Address_Info;
                             Result  : access Address_Info_Access) return int
      with Import, Convention => C, External_Name => "getaddrinfo";
   procedure C_Freeaddrinfo (Result : Address_Info_Access)
      with Import, Convention => C, External_Name => "freeaddrinfo";

   -- WSABUF
   type Send_Buffer is record
         Length : Unsigned_32;
         Base   : System.Address;
      end record with Convention => C;

   type Raw_Address is record
         Bytes  : aliased Storage := (others => 0);
         Length : aliased int     := Storage'Length;
      end record;
   for Raw_Address'Alignment use 8;

   function To_Raw (Address : IP_Address; Port : Port_Number) return Raw_Address is
      Result : Raw_Address;
      Length : Positive;
      begin
         Encode (Address, Unsigned_16 (Port), Result.Bytes, Length);
         Result.Length := int (Length);
         return Result;
      end;

   -- An option refused only costs performance.
   procedure Set (Socket : Socket_Handle; Level, Name : int; Value : int) is
      Option : aliased int := Value;
      begin
         if C_Setsockopt (Socket, Level, Name, Option'Address, INT_BYTES) /= 0 then null; end if;
      end;

   procedure Fail (Socket : Socket_Handle; Failure : in out Error) is
      begin
         Failure := Last_Failure;
         if C_Closesocket (Socket) /= 0 then null; end if;
      end;

   procedure Resolve_All (Host : Str; Addresses : in out Address_List; Count : in out Natural) is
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
         if C_Getaddrinfo (Host & NUL, System.Null_Address, Hints'Access, Result'Access) /= 0 or else Result = null then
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

   -- Windows has no option that spreads one port's connections over several listeners.
   function Shares_Ports return Boolean is (False);

   procedure Open_Listener (Address    : IP_Address;
                            Port       : Port_Number;
                            Listener   : in out Descriptor;
                            Failure    : in out Error;
                            Share_Port : Boolean  := True;
                            Backlog    : Positive := 4096) is
      SOCKET : constant Socket_Handle := C_Socket (int (Family_Code (Address)), SOCK_STREAM, 0);
      Where  : aliased Raw_Address    := To_Raw (Address, Port);
      begin
         Listener := NO_DESCRIPTOR;
         if SOCKET = INVALID_SOCKET then
            Failure := Last_Failure;
            if Address = ANY_IPV6 then Open_Listener (ANY_IPV4, Port, Listener, Failure, Share_Port, Backlog); end if;
            return;
         end if;
         Set (SOCKET, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, 1);
         -- Dual stack: Windows makes IPv6 sockets IPv6-only unless told otherwise.
         if Address = ANY_IPV6 then Set (SOCKET, IPPROTO_IPV6, IPV6_V6ONLY, 0); end if;
         if not Set_Non_Blocking (SOCKET)
            or else C_Bind (SOCKET, Where.Bytes'Address, Where.Length) /= 0
            or else C_Listen (SOCKET, int (Integer'Min (Backlog, MAX_BACKLOG))) /= 0
         then
            Fail (SOCKET, Failure);
            return;
         end if;
         Listener := To_Descriptor (SOCKET);
         Failure  := NO_ERROR;
      end;

   procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Peer : in out IP_Address;
                            Failure  : in out Error) is
      Where    : aliased Raw_Address;
      ACCEPTED : constant Socket_Handle := C_Accept (To_Handle (Listener), Where.Bytes'Address, Where.Length'Address);
      Port     : Unsigned_16;
      Known    : Boolean;
      Decoded  : IP_Address;
      begin
         Socket := NO_DESCRIPTOR;
         Peer   := ANY_IPV4;
         if ACCEPTED = INVALID_SOCKET then Failure := Last_Failure; return; end if;
         if not Set_Non_Blocking (ACCEPTED) then Fail (ACCEPTED, Failure); return; end if;
         Set (ACCEPTED, IPPROTO_TCP, TCP_NODELAY, 1);
         Decode (Where.Bytes, Decoded, Port, Known);
         Socket  := To_Descriptor (ACCEPTED);
         Peer    := (if Known then Unmapped (Decoded) else ANY_IPV4);
         Failure := NO_ERROR;
      end;

   procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Failure : in out Error) is
      Peer : IP_Address;
      begin
         Accept_Client (Listener, Socket, Peer, Failure);
      end;

   -- A DWORD of milliseconds. Refused, the waits are unbounded (Winsock's connect is bounded by its own retries).
   procedure Bound_Waits (Socket : Socket_Handle; Timeout : Milliseconds) is
      Bound : aliased Unsigned_32 := Unsigned_32 (Milliseconds'Min (Timeout, Milliseconds (Unsigned_32'Last)));
      begin
         if C_Setsockopt (Socket, SOL_SOCKET, SO_RCVTIMEO, Bound'Address, Bound'Size / 8) /= 0
            or else C_Setsockopt (Socket, SOL_SOCKET, SO_SNDTIMEO, Bound'Address, Bound'Size / 8) /= 0
         then
            null;
         end if;
      end;

   procedure Set_Timeout (Socket : Descriptor; Timeout : Milliseconds) is
      begin
         Bound_Waits (To_Handle (Socket), Timeout);
      end;

   procedure Connect (Address : IP_Address;
                      Port    : Port_Number;
                      Socket  : in out Descriptor;
                      Failure : in out Error;
                      Timeout : Milliseconds := 0) is
      OPENED : constant Socket_Handle := C_Socket (int (Family_Code (Address)), SOCK_STREAM, 0);
      Where  : aliased Raw_Address    := To_Raw (Address, Port);
      begin
         Socket := NO_DESCRIPTOR;
         if OPENED = INVALID_SOCKET then Failure := Last_Failure; return; end if;
         if Timeout > 0 then Bound_Waits (OPENED, Timeout); end if;
         if C_Connect (OPENED, Where.Bytes'Address, Where.Length) /= 0 then Fail (OPENED, Failure); return; end if;
         Set (OPENED, IPPROTO_TCP, TCP_NODELAY, 1);
         Socket  := To_Descriptor (OPENED);
         Failure := NO_ERROR;
      end;

   procedure Report (Got : Long; Limit : Natural; Count : in out Integer; Failure : in out Error) is
      begin
         if Got < 0 or else Got > Long (Limit) then
            Count   := -1;
            Failure := Last_Failure;
         else
            Count   := Integer (Got);
            Failure := NO_ERROR;
         end if;
      end;

   procedure Receive (Socket : Descriptor; Into : in out Str; Count : in out Integer; Failure : in out Error) is
      LENGTH : constant Natural := Natural'Min (Into'Length, MAX_CHUNK);
      begin
         Report (Long (C_Recv (To_Handle (Socket), Into (Into'First)'Address, int (LENGTH), 0)), LENGTH, Count, Failure);
      end;

   procedure Send (Socket : Descriptor; From : Str; Count : in out Integer; Failure : in out Error) is
      LENGTH : constant Natural := Natural'Min (From'Length, MAX_CHUNK);
      begin
         Report (Long (C_Send (To_Handle (Socket), From (From'First)'Address, int (LENGTH), 0)), LENGTH, Count, Failure);
      end;

   procedure Send_Pair (Socket : Descriptor; Head, Content : Str; Count : in out Integer; Failure : in out Error) is
      EMPTY   : constant Boolean := Content'Length = 0;
      Buffers : aliased array (1..2) of Send_Buffer :=
         ((Unsigned_32 (Natural'Min (Head'Length, MAX_CHUNK)), Head (Head'First)'Address),
          (Unsigned_32 (Natural'Min (Content'Length, MAX_CHUNK)),
           (if EMPTY then System.Null_Address else Content (Content'First)'Address)));
      Sent    : aliased Unsigned_32 := 0;
      RESULT  : constant int        := C_WSASend (To_Handle (Socket), Buffers'Address, (if EMPTY then 1 else 2),
                                                  Sent'Address, 0, System.Null_Address, System.Null_Address);
      begin
         Report ((if RESULT = SOCKET_ERROR then -1 else Long (Sent)), Head'Length + Content'Length, Count, Failure);
      end;

   ------------
   -- Events --
   ------------

   -- WSAPoll: the poller keeps its own watch list and reports states (level-triggered).

   type Watch_Entry is record
         Item   : Descriptor := NO_DESCRIPTOR;
         Wanted : Interest   := (Readable => False, Writable => False);
      end record;

   type Watch_Array        is array (Positive range <>) of Watch_Entry;
   type Watch_Array_Access is access Watch_Array;

   type Watch_List is record
         Items  : Watch_Array_Access;
         Total  : Natural := 0;
         Cursor : Natural := 0;   -- where the next Wait starts reporting, so no descriptor is always last
      end record;

   procedure Free is new Unchecked_Deallocation (Watch_Array, Watch_Array_Access);
   procedure Free is new Unchecked_Deallocation (Watch_List,  Watch_List_Access);

   -- WSAPOLLFD
   type Poll_Entry is record
         Socket   : Socket_Handle;
         Events   : Unsigned_16;
         Returned : Unsigned_16;
      end record with Convention => C;

   type Poll_Array is array (Positive range <>) of Poll_Entry with Convention => C;

   POLLERR       : constant Unsigned_16 := 16#0001#;
   POLLHUP       : constant Unsigned_16 := 16#0002#;
   POLLNVAL      : constant Unsigned_16 := 16#0004#;
   POLLWRNORM    : constant Unsigned_16 := 16#0010#;
   POLLRDNORM    : constant Unsigned_16 := 16#0100#;
   FIRST_WATCHES : constant             := 64;
   IDLE_WAIT     : constant             := 1_000;

   function Reports_Changes return Boolean is (False);

   procedure Open (This : in out Poller; Failure : in out Error) is
      begin
         This.Watched := new Watch_List'(Items => new Watch_Array (1..FIRST_WATCHES), Total => 0, Cursor => 0);
         This.Open    := True;
         Failure      := NO_ERROR;
      end;

   procedure Close (This : in out Poller) is
      begin
         if This.Watched /= null then
            Free (This.Watched.Items);
            Free (This.Watched);
         end if;
         This.Open := False;
      end;

   function Position_Of (List : Watch_List; Item : Descriptor) return Natural is
      begin
         for I in 1..List.Total loop
            if List.Items (I).Item = Item then return I; end if;
         end loop;
         return 0;
      end;

   procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest) is
      POSITION : constant Natural := Position_Of (This.Watched.all, Item);
      begin
         if POSITION /= 0 then This.Watched.Items (POSITION).Wanted := Wanted; end if;
      end;

   procedure Watch (This : in out Poller; Item : Descriptor; Wanted : Interest := (others => <>)) is
      List : Watch_List renames This.Watched.all;
      begin
         if Position_Of (List, Item) /= 0 then Rewatch (This, Item, Wanted); return; end if;
         if List.Total = List.Items'Last then
            declare
               LARGER : constant Watch_Array_Access := new Watch_Array (1..2 * List.Items'Last);
            begin
               LARGER (1..List.Total) := List.Items (1..List.Total);
               Free (List.Items);
               List.Items := LARGER;
            end;
         end if;
         List.Total              := List.Total + 1;
         List.Items (List.Total) := (Item => Item, Wanted => Wanted);
      end;

   -- Order does not matter: the last entry takes the removed one's place.
   procedure Unwatch (This : in out Poller; Item : Descriptor) is
      List     : Watch_List renames This.Watched.all;
      POSITION : constant Natural := Position_Of (List, Item);
      begin
         if POSITION /= 0 then
            List.Items (POSITION) := List.Items (List.Total);
            List.Total            := List.Total - 1;
         end if;
      end;

   procedure Wait (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural) is
      List    : Watch_List renames This.Watched.all;
      Entries : aliased Poll_Array (1..Natural'Max (List.Total, 1));
      Used    : Natural := 0;
      Got     : int;
      begin
         Count := 0;
         -- Only what is wanted goes to WSAPoll: an entry asking for nothing is an error there.
         for I in 1..List.Total loop
            declare
               EACH   : constant Watch_Entry := List.Items (I);
               EVENTS : constant Unsigned_16 := (if EACH.Wanted.Readable then POLLRDNORM else 0)
                                                or (if EACH.Wanted.Writable then POLLWRNORM else 0);
            begin
               if EVENTS /= 0 then
                  Used           := Used + 1;
                  Entries (Used) := (Socket => To_Handle (EACH.Item), Events => EVENTS, Returned => 0);
               end if;
            end;
         end loop;
         -- Nothing to wait on: WSAPoll would fail at once.
         if Used = 0 then
            if Timeout /= 0 then delay Duration (Milliseconds'Min (Milliseconds'Max (Timeout, 0), IDLE_WAIT)) / 1000; end if;
            return;
         end if;
         Got := C_WSAPoll (Entries'Address, Unsigned_32 (Used),
                           (if Timeout < 0 then -1 else int (Milliseconds'Min (Timeout, Milliseconds (int'Last)))));
         -- Timed out, or failed (a closed socket in the list): an empty round either way.
         if Got <= 0 then return; end if;
         -- Report from the cursor on, wrapping, so that a busy descriptor early in the list cannot starve the rest.
         for Step in 0..Used - 1 loop
            exit when Count = Into'Length;
            declare
               POSITION : constant Positive    := (List.Cursor + Step) mod Used + 1;
               RETURNED : constant Unsigned_16 := Entries (POSITION).Returned;
            begin
               if RETURNED /= 0 then
                  Count                         := Count + 1;
                  Into (Into'First + Count - 1) := (Item     => To_Descriptor (Entries (POSITION).Socket),
                                                    Readable => (RETURNED and POLLRDNORM) /= 0,
                                                    Writable => (RETURNED and POLLWRNORM) /= 0,
                                                    Closed   => (RETURNED and (POLLERR or POLLHUP or POLLNVAL)) /= 0);
               end if;
            end;
         end loop;
         List.Cursor := (List.Cursor + 1) mod Natural'Max (Used, 1);
      end;

   -----------
   -- Waker --
   -----------

   -- Two connected loopback sockets; the console's Ctrl-C, Ctrl-Break and close events are termination requests.

   LOOPBACK_ADDRESS : constant Unsigned_32 := 16#0100_007F#;   -- 127.0.0.1 in network byte order
   DRAIN_BYTES      : constant             := 256;

   -- struct sockaddr_in
   type Socket_Address is record
         Family  : Unsigned_16 := AF_INET;
         Port    : Unsigned_16 := 0;
         Address : Unsigned_32 := 0;
         Padding : Unsigned_64 := 0;
      end record with Convention => C;

   procedure Open (This : in out Waker; Failure : in out Error) is
      LISTENER : constant Socket_Handle := C_Socket (AF_INET, SOCK_STREAM, 0);
      Where    : aliased Socket_Address := (Address => LOOPBACK_ADDRESS, others => <>);
      Length   : aliased int            := Socket_Address'Size / 8;
      Client   : Socket_Handle          := INVALID_SOCKET;
      Server   : Socket_Handle          := INVALID_SOCKET;
      begin
         if LISTENER = INVALID_SOCKET then Failure := Last_Failure; return; end if;
         if C_Bind (LISTENER, Where'Address, Length) = 0
            and then C_Listen (LISTENER, 1) = 0
            and then C_Getsockname (LISTENER, Where'Address, Length'Address) = 0
         then
            Client := C_Socket (AF_INET, SOCK_STREAM, 0);
            if Client /= INVALID_SOCKET and then C_Connect (Client, Where'Address, Socket_Address'Size / 8) = 0 then
               Server := C_Accept (LISTENER, System.Null_Address, System.Null_Address);
            end if;
         end if;
         Failure := (if Server = INVALID_SOCKET then Last_Failure else NO_ERROR);
         if C_Closesocket (LISTENER) /= 0 then null; end if;
         if Server = INVALID_SOCKET or else not Set_Non_Blocking (Server) or else not Set_Non_Blocking (Client) then
            if Succeeded (Failure) then Failure := Last_Failure; end if;
            Close (To_Descriptor (Client));
            Close (To_Descriptor (Server));
            return;
         end if;
         This.Read_End  := To_Descriptor (Server);
         This.Write_End := To_Descriptor (Client);
      end;

   procedure Close (This : in out Waker) is
      begin
         Close (This.Read_End);
         Close (This.Write_End);
         This.Read_End  := NO_DESCRIPTOR;
         This.Write_End := NO_DESCRIPTOR;
      end;

   -- A full socket buffer is already signalled.
   procedure Poke (Socket : Socket_Handle) is
      Byte : aliased Char := 'w';
      begin
         if C_Send (Socket, Byte'Address, 1, 0) < 0 then null; end if;
      end;

   procedure Signal (This : Waker) is begin Poke (To_Handle (This.Write_End)); end;

   procedure Drain (This : Waker) is
      Bytes : aliased Str (1..DRAIN_BYTES);
      begin
         while C_Recv (To_Handle (This.Read_End), Bytes'Address, DRAIN_BYTES, 0) > 0 loop null; end loop;
      end;

   Termination_Socket : Socket_Handle := INVALID_SOCKET with Atomic;

   -- Runs on a thread the system starts for the console event: Ctrl-C, Ctrl-Break, the window closing. Handled, the
   -- process is not ended for it.
   function On_Console_Event (Kind : Unsigned_32) return int with Convention => C;

   function On_Console_Event (Kind : Unsigned_32) return int is
      SOCKET : constant Socket_Handle := Termination_Socket;
      begin
         if Kind in 0..2 and then SOCKET /= INVALID_SOCKET then
            Poke (SOCKET);
            return 1;
         end if;
         return 0;
      end;

   function C_SetConsoleCtrlHandler (Handler : System.Address; Add : int) return int
      with Import, Convention => C, External_Name => "SetConsoleCtrlHandler";

   -- No console: nothing to catch.
   procedure Signal_On_Termination (This : Waker) is
      begin
         Termination_Socket := To_Handle (This.Write_End);
         if C_SetConsoleCtrlHandler (On_Console_Event'Address, 1) = 0 then null; end if;
      end;

   -------------
   -- Process --
   -------------

   WINSOCK_VERSION      : constant := 16#0202#;
   WSADATA_BYTES        : constant := 512;
   ALL_PROCESSOR_GROUPS : constant := 16#FFFF#;
   DESCRIPTOR_LIMIT     : constant := 1_000_000;   -- Winsock has no per-process limit on sockets to raise
   STANDARD_OUTPUT      : constant := 1;
   STANDARD_ERROR       : constant := 2;

   function  C_Write                  (File : int; From : System.Address; Count : Unsigned_32) return int
      with Import, Convention => C, External_Name => "_write";
   function  C_Getenv                 (Name : System.Address)                                 return System.Address
      with Import, Convention => C, External_Name => "getenv";
   function  C_Strerror               (Code : int)                                            return System.Address
      with Import, Convention => C, External_Name => "strerror";
   function  C_GetActiveProcessorCount (Group : Unsigned_16)                                  return Unsigned_32
      with Import, Convention => C, External_Name => "GetActiveProcessorCount";
   type Int_Access is access all int;

   function  C_Errno                                                                          return Int_Access
      with Import, Convention => C, External_Name => "_errno";
   procedure C_Exit                   (Code : int)
      with Import, Convention => C, External_Name => "_exit";

   -- WSADATA, which the call fills and nothing here reads.
   procedure Prepare_Networking (Ready : in out Boolean) is
      Data : aliased Str (1..WSADATA_BYTES);
      begin
         Ready := C_WSAStartup (WINSOCK_VERSION, Data'Address) = 0;
      end;

   procedure Raise_Descriptor_Limit (Limit : in out Natural) is begin Limit := DESCRIPTOR_LIMIT; end;

   function Write_All (File : int; Item : Str) return Boolean is
      Done : Natural := 0;
      Sent : int;
      begin
         while Done < Item'Length loop
            Sent := C_Write (File, Item (Item'First + Done)'Address, Unsigned_32 (Natural'Min (Item'Length - Done, MAX_CHUNK)));
            if Sent <= 0 then return False; end if;
            Done := Done + Natural (Sent);
         end loop;
         return True;
      end;

   function Write_Standard_Output (Item : Str) return Boolean is (Write_All (STANDARD_OUTPUT, Item));
   function Write_Standard_Error  (Item : Str) return Boolean is (Write_All (STANDARD_ERROR, Item));

   procedure Log (Message : Str) is
      begin
         if not Write_Standard_Error (Message & CR & LF) then null; end if;
      end;

   function Environment_Value (Name : Str) return Str is
      C_NAME : aliased constant Str := Name & NUL;
      begin
         return From_C (C_Getenv (C_NAME'Address));
      end;

   function Processor_Count return Positive
      is (Positive (Unsigned_32'Max (1, C_GetActiveProcessorCount (ALL_PROCESSOR_GROUPS))));

   function Last_Error return Integer is (Integer (C_Errno.all));

   -- Winsock's codes have their own text; the rest are the C runtime's errno values.
   function Error_Message (Code : Integer) return Str
      is (if Code >= WSAEINTR then Message ((Kind => Other, Code => Code)) else From_C (C_Strerror (int (Code))));

   procedure Quit (Code : Integer) is begin C_Exit (int (Code)); end;

   ------------
   -- Clocks --
   ------------

   UNIX_EPOCH_TICKS : constant := 116_444_736_000_000_000;   -- 100-nanosecond ticks from 1601 to 1970

   procedure C_GetSystemTimePreciseAsFileTime (Time : System.Address)
      with Import, Convention => C, External_Name => "GetSystemTimePreciseAsFileTime";
   procedure C_GetSystemTimeAsFileTime        (Time : System.Address)
      with Import, Convention => C, External_Name => "GetSystemTimeAsFileTime";
   function  C_QueryPerformanceCounter        (Count : System.Address) return int
      with Import, Convention => C, External_Name => "QueryPerformanceCounter";
   function  C_QueryPerformanceFrequency      (Rate : System.Address)  return int
      with Import, Convention => C, External_Name => "QueryPerformanceFrequency";
   function  C_GetTickCount64                                         return Unsigned_64
      with Import, Convention => C, External_Name => "GetTickCount64";

   function Realtime_Nanoseconds (Precise : Boolean) return Long is
      Ticks : aliased Unsigned_64 := 0;
      begin
         if Precise then C_GetSystemTimePreciseAsFileTime (Ticks'Address); else C_GetSystemTimeAsFileTime (Ticks'Address); end if;
         return (if Ticks < UNIX_EPOCH_TICKS then 0 else Long (Ticks - UNIX_EPOCH_TICKS) * 100);
      end;

   function Monotonic_Nanoseconds (Precise : Boolean) return Long is
      Count : aliased Long := 0;
      Rate  : aliased Long := 0;
      begin
         if not Precise
            or else C_QueryPerformanceCounter (Count'Address) = 0
            or else C_QueryPerformanceFrequency (Rate'Address) = 0
            or else Rate <= 0
         then
            return Long (C_GetTickCount64) * 1_000_000;
         end if;
         return (Count / Rate) * 1_000_000_000 + (Count mod Rate) * 1_000_000_000 / Rate;
      end;

   -----------
   -- Files --
   -----------

   -- The C runtime's files, always binary.
   O_RDONLY        : constant := 16#0000#;
   O_WRONLY_CREATE : constant := 16#0001# + 16#0100# + 16#0200#;   -- _O_WRONLY | _O_CREAT | _O_TRUNC
   O_BINARY        : constant := 16#8000#;
   READ_WRITE      : constant := 16#0180#;                         -- _S_IREAD | _S_IWRITE
   SEEK_SET        : constant := 0;
   MODE_DIRECTORY  : constant := 4;
   MODE_FILE       : constant := 8;
   ATTRIBUTE_SUBDIRECTORY : constant := 16#10#;

   -- struct _stat64: st_mode is 16 bits at 6, st_size 64 bits at 24, st_mtime 64 bits at 40.
   STAT_SIZE         : constant := 56;
   STAT_MODE_OFFSET  : constant := 6;
   STAT_SIZE_OFFSET  : constant := 24;
   STAT_MTIME_OFFSET : constant := 40;

   -- struct __finddata64_t: attrib at 0, name (260 bytes) at 40.
   FIND_SIZE         : constant := 304;
   FIND_NAME_OFFSET  : constant := 40;

   type Raw_Bytes is array (Natural range <>) of Interfaces.C.unsigned_char;

   function C_Open      (Path : System.Address; Flags : int; Mode : int)                return int
      with Import, Convention => C_Variadic_2, External_Name => "_open";
   function C_Read      (File : int; Into : System.Address; Count : Unsigned_32)        return int
      with Import, Convention => C, External_Name => "_read";
   function C_Close     (File : int)                                                    return int
      with Import, Convention => C, External_Name => "_close";
   function C_Lseek     (File : int; Offset : Long; Origin : int)                       return Long
      with Import, Convention => C, External_Name => "_lseeki64";
   function C_Stat      (Path : System.Address; Into : System.Address)                  return int
      with Import, Convention => C, External_Name => "_stat64";
   function C_Unlink    (Path : System.Address)                                         return int
      with Import, Convention => C, External_Name => "_unlink";
   function C_Mkdir     (Path : System.Address)                                         return int
      with Import, Convention => C, External_Name => "_mkdir";
   function C_Rename    (From, To : System.Address)                                     return int
      with Import, Convention => C, External_Name => "rename";
   function C_Findfirst (Pattern : System.Address; Into : System.Address)               return Long
      with Import, Convention => C, External_Name => "_findfirst64";
   function C_Findnext  (Handle : Long; Into : System.Address)                          return int
      with Import, Convention => C, External_Name => "_findnext64";
   function C_Findclose (Handle : Long)                                                 return int
      with Import, Convention => C, External_Name => "_findclose";

   -- A little-endian unsigned integer of Width bytes at Offset.
   function Word_At (Data : Raw_Bytes; Offset, Width : Natural) return Long
      is (if Width = 0 then 0 else Word_At (Data, Offset + 1, Width - 1) * 256 + Long (Data (Offset)));

   function Status_Of (Path : Str) return File_Status is
      C_PATH : aliased constant Str := Path & NUL;
      Data   : aliased Raw_Bytes (0..STAT_SIZE - 1);
      begin
         if C_Stat (C_PATH'Address, Data'Address) /= 0 then return (others => <>); end if;
         declare
            MODE : constant Long := Word_At (Data, STAT_MODE_OFFSET, 2) / 8#10000# mod 16;
         begin
            return (Kind     => (case MODE is
                                   when MODE_DIRECTORY => Directory,
                                   when MODE_FILE      => Regular,
                                   when others         => Other),
                    Size     => Word_At (Data, STAT_SIZE_OFFSET, 8),
                    Modified => Word_At (Data, STAT_MTIME_OFFSET, 8));
         end;
      end;

   -- The C runtime's rename fails when the target exists; POSIX replaces it, so the target goes first.
   function Rename (From, To : Str) return Boolean is
      C_FROM : aliased constant Str := From & NUL;
      C_TO   : aliased constant Str := To & NUL;
      begin
         if Status_Of (To).Kind = Regular and then C_Unlink (C_TO'Address) /= 0 then return False; end if;
         return C_Rename (C_FROM'Address, C_TO'Address) = 0;
      end;

   function Delete (Path : Str) return Boolean is
      C_PATH : aliased constant Str := Path & NUL;
      begin
         return C_Unlink (C_PATH'Address) = 0;
      end;

   function Make_Directory (Path : Str) return Boolean is
      C_PATH : aliased constant Str := Path & NUL;
      begin
         return C_Mkdir (C_PATH'Address) = 0;
      end;

   function Open_File (Path : Str; Create : Boolean) return Integer is
      C_PATH : aliased constant Str := Path & NUL;
      begin
         return Integer (C_Open (C_PATH'Address, (if Create then O_WRONLY_CREATE else O_RDONLY) + O_BINARY, READ_WRITE));
      end;

   function Read_File (File : Integer; Into : System.Address; Count : Natural) return Integer
      is (Integer (C_Read (int (File), Into, Unsigned_32 (Natural'Min (Count, MAX_CHUNK)))));

   function Write_File (File : Integer; Data : Str) return Boolean is (Write_All (int (File), Data));
   function Close_File (File : Integer)             return Boolean is (C_Close (int (File)) = 0);

   function Read_File_At (File : Integer; Offset : Long; Into : System.Address; Count : Natural) return Integer is
      Done : Natural := 0;
      Got  : Integer;
      begin
         if C_Lseek (int (File), Offset, SEEK_SET) /= Offset then return -1; end if;
         while Done < Count loop
            Got := Read_File (File, Address_Plus (Into, Done), Count - Done);
            exit when Got = 0;
            if Got < 0 then return -1; end if;
            Done := Done + Got;
         end loop;
         return Done;
      end;

   function Read_At (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Integer is
      FILE : constant Integer := Open_File (Path, Create => False);
      begin
         if FILE < 0 then return -1; end if;
         return GOT : constant Integer := Read_File_At (FILE, Offset, Into, Count) do
            if not Close_File (FILE) then null; end if;
         end return;
      end;

   procedure List_Files (Directory : Str; Names : in out Str_Unbound; Opened : in out Boolean) is
      PATTERN : aliased constant Str := Compose (Directory, "*") & NUL;
      Data    : aliased Raw_Bytes (0..FIND_SIZE - 1);
      HANDLE  : constant Long := C_Findfirst (PATTERN'Address, Data'Address);
      begin
         Names  := NULL_STR_UNBOUND;
         Opened := HANDLE /= -1;
         if not Opened then return; end if;
         loop
            if (Word_At (Data, 0, 4) / ATTRIBUTE_SUBDIRECTORY) mod 2 = 0 then
               Append (Names, From_C (Data (FIND_NAME_OFFSET)'Address) & NUL);
            end if;
            exit when C_Findnext (HANDLE, Data'Address) /= 0;
         end loop;
         if C_Findclose (HANDLE) /= 0 then null; end if;
      end;

end;
