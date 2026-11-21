with Sparrow.IO.Addresses;
with Sparrow.Strings;      use Sparrow.Strings;
with Sparrow.Times;        use Sparrow.Times;

package Sparrow.IO.Sockets is

  ---------------
  -- Addresses --
  ---------------

  subtype IP_Address     is Addresses.IP_Address;
  subtype Address_Family is Addresses.Address_Family;

  type Port_Number  is range 0..65_535;
  type Address_List is array (Positive range <>) of IP_Address;

  VERSION_4     : constant Address_Family := Addresses.Version_4;
  VERSION_6     : constant Address_Family := Addresses.Version_6;
  ANY_IPV4      : constant IP_Address     := Addresses.ANY_IPV4;
  ANY_IPV6      : constant IP_Address     := Addresses.ANY_IPV6;
  LOOPBACK      : constant IP_Address     := Addresses.LOOPBACK;
  LOOPBACK_IPV6 : constant IP_Address     := Addresses.LOOPBACK_IPV6;

  function "="       (Left, Right : IP_Address)     return Boolean        is (Addresses."=" (Left, Right));
  function "="       (Left, Right : Address_Family) return Boolean        is (Addresses."=" (Left, Right));
  function Image     (Address : IP_Address)         return Str            is (Addresses.Image (Address));
  function Family_Of (Address : IP_Address)         return Address_Family is (Addresses.Family_Of (Address));

  procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean);
  procedure Resolve       (Host : Str; Address : in out IP_Address; Found : in out Boolean);
  procedure Resolve_All   (Host : Str; Addresses : in out Address_List; Count : in out Natural);

  -------------
  -- Servers --
  -------------

  function Shares_Ports return Boolean;

  procedure Open_Listener (Address    : IP_Address;
                           Port       : Port_Number;
                           Listener   : in out Descriptor;
                           Failure    : in out Error;
                           Share_Port : Boolean  := True;
                           Backlog    : Positive := 4096);

  procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Failure : in out Error);
  procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Peer : in out IP_Address; Failure : in out Error);

  -------------
  -- Clients --
  -------------

  procedure Connect (Address : IP_Address;
                     Port    : Port_Number;
                     Socket  : in out Descriptor;
                     Failure : in out Error;
                     Timeout : Milliseconds := 0);

  procedure Set_Timeout (Socket : Descriptor; Timeout : Milliseconds);

  -------------------
  -- Reads, Writes --
  -------------------

  procedure Receive   (Socket : Descriptor; Into : in out Str;  Count : in out Integer; Failure : in out Error);
  procedure Send      (Socket : Descriptor; From : Str;         Count : in out Integer; Failure : in out Error);
  procedure Send_Pair (Socket : Descriptor; Head, Content : Str; Count : in out Integer; Failure : in out Error);

end;
