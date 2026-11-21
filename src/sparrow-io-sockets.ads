--  TCP sockets over IPv4 and IPv6: listeners, blocking client connections, and the reads and writes both use.
--
--  SPARK spec, system-call bodies (see Sparrow.IO).
with Sparrow.IO.Addresses;
with Sparrow.Times; use Sparrow.Times;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.IO.Sockets is

   --  Addresses (Sparrow.IO.Addresses), named here too so that users of sockets need only this package.
   subtype IP_Address is Addresses.IP_Address;
   subtype Address_Family is Addresses.Address_Family;
   Version_4 : constant Address_Family := Addresses.Version_4;
   Version_6 : constant Address_Family := Addresses.Version_6;
   function "=" (Left, Right : IP_Address) return Boolean is (Addresses."=" (Left, Right));
   function "=" (Left, Right : Address_Family) return Boolean is (Addresses."=" (Left, Right));

   Any_IPv4      : constant IP_Address := Addresses.Any_IPv4;
   Any_IPv6      : constant IP_Address := Addresses.Any_IPv6;
   Loopback      : constant IP_Address := Addresses.Loopback;
   Loopback_IPv6 : constant IP_Address := Addresses.Loopback_IPv6;

   procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean);
   function Image (Address : IP_Address) return Str is (Addresses.Image (Address));
   function Family_Of (Address : IP_Address) return Address_Family is (Addresses.Family_Of (Address));

   type Port_Number is range 0 .. 65_535;

   --  An address, or a host name looked up for either family, the system's preferred answer first (this may
   --  block on DNS; call it at start-up or on a worker).
   procedure Resolve (Host : Str; Address : in out IP_Address; Found : in out Boolean);

   type Address_List is array (Positive range <>) of IP_Address;

   --  Every address Host stands for (as many as Addresses holds), the system's preferred first; Count is 0 when
   --  it stands for none. A client tries them in turn, so that "localhost" reaches a server on 127.0.0.1 as
   --  well as one on ::1.
   procedure Resolve_All (Host : Str; Addresses : in out Address_List; Count : in out Natural);

   ---------------------------------------------------------------------------------------------------------------
   --  servers

   --  Whether several listeners on one port have connections spread over them by the system (Linux). Where
   --  they do, a server opens one listener per reactor; elsewhere it opens one and every reactor watches it.
   function Shares_Ports return Boolean;

   --  A non-blocking listening socket, or No_Descriptor with Failure. Share_Port asks for the sharing above
   --  and is ignored where there is none. On Any_IPv6 the listener takes clients of both families (dual stack);
   --  where the system has no IPv6, it falls back to Any_IPv4.
   procedure Open_Listener
     (Address    : IP_Address;
      Port       : Port_Number;
      Listener   : in out Descriptor;
      Failure    : in out Error;
      Share_Port : Boolean := True;
      Backlog    : Positive := 4096);

   --  A non-blocking accept: the new connection (itself non-blocking, with Nagle's algorithm off), or
   --  No_Descriptor with Failure (Would_Block when no connection is waiting, which is also what a reactor
   --  sees when another one took the connection first).
   procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Failure : in out Error);

   --  The same, also telling the client's address. An IPv4 client of a dual-stack listener is reported as
   --  IPv4 ("192.0.2.1", not "::ffff:192.0.2.1").
   procedure Accept_Client
     (Listener : Descriptor; Socket : in out Descriptor; Peer : in out IP_Address; Failure : in out Error);

   ---------------------------------------------------------------------------------------------------------------
   --  clients

   --  A blocking TCP connection with Nagle's algorithm off, or No_Descriptor with Failure. Timeout bounds the
   --  connect and every later read and write on the socket (0: no bound).
   procedure Connect
     (Address : IP_Address;
      Port    : Port_Number;
      Socket  : in out Descriptor;
      Failure : in out Error;
      Timeout : Milliseconds := 0);

   --  Bound every later read and write on a blocking Socket by Timeout (0: no bound). A read or write that
   --  runs out of time fails with Would_Block or Timed_Out, as the system reports it.
   procedure Set_Timeout (Socket : Descriptor; Timeout : Milliseconds);

   ---------------------------------------------------------------------------------------------------------------
   --  Reads and writes. None of them raises a signal for a closed peer.

   --  A read into Into (Into'First .. Into'First + Count - 1). Count is 0 at end of stream, and -1 on a
   --  failure, which Failure then describes (Would_Block on a non-blocking socket with nothing to read).
   procedure Receive (Socket : Descriptor; Into : in out Str; Count : in out Integer; Failure : in out Error);

   --  A send of a prefix of From: Count bytes, or -1 with Failure.
   procedure Send (Socket : Descriptor; From : Str; Count : in out Integer; Failure : in out Error);

   --  One gathered send of Head then Content (a response's head and its body).
   procedure Send_Pair (Socket : Descriptor; Head, Content : Str; Count : in out Integer; Failure : in out Error);

end Sparrow.IO.Sockets;
