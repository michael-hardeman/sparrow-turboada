with Interfaces;                use Interfaces;
with Interfaces.C;
with System;
with Sparrow.IO.Addresses;      use Sparrow.IO.Addresses;
with Sparrow.IO.Platform;       use Sparrow.IO.Platform;
with Sparrow.IO.Posix;          use Sparrow.IO.Posix;
with Sparrow.IO.Socket_Storage;
with Sparrow.Strings;           use Sparrow.Strings;

package body Sparrow.IO.Sockets is

  use Interfaces.C;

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
      Bytes  : aliased Socket_Storage.Storage := (others => 0);
      Length : aliased unsigned               := Socket_Storage.Storage'Length;
    end record;
  for Raw_Address'Alignment use 8;

  function  C_Socket       (Domain, Kind, Protocol : int)                                              return int
    with Import, Convention => C, External_Name => "socket";
  function  C_Setsockopt   (Socket : int; Level, Name : int; Value : System.Address; Length : unsigned) return int
    with Import, Convention => C, External_Name => "setsockopt";
  function  C_Bind         (Socket : int; Address : System.Address; Length : unsigned)                  return int
    with Import, Convention => C, External_Name => "bind";
  function  C_Listen       (Socket : int; Backlog : int)                                                return int
    with Import, Convention => C, External_Name => "listen";
  function  C_Accept       (Socket : int; Address, Length : System.Address)                             return int
    with Import, Convention => C, External_Name => "accept";
  function  C_Connect      (Socket : int; Address : System.Address; Length : unsigned)                  return int
    with Import, Convention => C, External_Name => "connect";
  function  C_Writev       (Socket : int; Vectors : System.Address; Count : int)                        return long
    with Import, Convention => C, External_Name => "writev";
  function  C_Getaddrinfo  (Node, Service, Hints, Result : System.Address)                              return int
    with Import, Convention => C, External_Name => "getaddrinfo";
  procedure C_Freeaddrinfo (Result : Address_Info_Access)
    with Import, Convention => C, External_Name => "freeaddrinfo";

  -------------
  -- Helpers --
  -------------

  function To_Raw (Address : IP_Address; Port : Port_Number) return Raw_Address is
    Result : Raw_Address;
    Length : Positive;
    begin
      Socket_Storage.Encode (Address, Unsigned_16 (Port), STORAGE_LAYOUT, Result.Bytes, Length);
      Result.Length := unsigned (Length);
      return Result;
    end;

  function Family_Code (Address : IP_Address) return int is (int (Socket_Storage.Family_Code (Address, STORAGE_LAYOUT)));

  procedure Set (Socket : int; Level, Name : int; Value : int) is
    Option : aliased int := Value;
    begin
      if C_Setsockopt (Socket, Level, Name, Option'Address, INT_BYTES) /= 0 then null; end if;
    end;

  procedure Close_Quietly (Socket : int) is
    begin
      if C_Close (Socket) /= 0 then null; end if;
    end;

  procedure Fail (Socket : int; Failure : in out Error) is
    begin
      Failure := Last_Failure;
      Close_Quietly (Socket);
    end;

  -------------
  -- Resolve --
  -------------

  procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean) is
    begin
      Addresses.Parse_Address (Text, Address, Valid);
    end;

  procedure Resolve_All (Host : Str; Addresses : in out Address_List; Count : in out Natural) is
    use type System.Address;
    C_HOST    : aliased constant Str := To_C (Host);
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
      if C_Getaddrinfo (C_HOST'Address, System.Null_Address, Hints'Address, Result'Address) /= 0 or else Result = null then
        return;
      end if;
      Entry_Now := Result;
      while Entry_Now /= null and then Count < Addresses'Length loop
        if Entry_Now.Address /= System.Null_Address
          and then Entry_Now.Address_Length in MIN_ADDRESS..Socket_Storage.Storage'Length
        then
          declare
            Given   : Byte_Array (1..Natural (Entry_Now.Address_Length)) with Import, Address => Entry_Now.Address;
            Where   : Socket_Storage.Storage := (others => 0);
            Port    : Unsigned_16;
            Decoded : IP_Address;
          begin
            Where (Given'Range) := Given;
            Socket_Storage.Decode (Where, STORAGE_LAYOUT, Decoded, Port, Found);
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

  -------------
  -- Servers --
  -------------

  function Shares_Ports return Boolean is (BALANCES_PORTS);

  procedure Open_Listener (Address    : IP_Address;
                           Port       : Port_Number;
                           Listener   : in out Descriptor;
                           Failure    : in out Error;
                           Share_Port : Boolean  := True;
                           Backlog    : Positive := 4096) is
    SOCKET : constant int        := C_Socket (Family_Code (Address), SOCK_STREAM, 0);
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

  procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Peer : in out IP_Address; Failure : in out Error) is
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
      Socket_Storage.Decode (Where.Bytes, STORAGE_LAYOUT, Decoded, Port, Known);
      Socket  := Descriptor (ACCEPTED);
      Peer    := (if Known then Unmapped (Decoded) else ANY_IPV4);
      Failure := NO_ERROR;
    end;

  procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Failure : in out Error) is
    Peer : IP_Address;
    begin
      Accept_Client (Listener, Socket, Peer, Failure);
    end;

  -------------
  -- Clients --
  -------------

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
    OPENED : constant int        := C_Socket (Family_Code (Address), SOCK_STREAM, 0);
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

  -------------------
  -- Reads, Writes --
  -------------------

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

end;
