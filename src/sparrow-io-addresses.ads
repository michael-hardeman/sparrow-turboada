with Interfaces;      use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.IO.Addresses is

  type Address_Family is (Version_4, Version_6);
  type Byte_Array     is array (Positive range <>) of Unsigned_8;
  type IP_Address     is private;

  ANY_IPV4      : constant IP_Address;
  ANY_IPV6      : constant IP_Address;
  LOOPBACK      : constant IP_Address;
  LOOPBACK_IPV6 : constant IP_Address;

  function Family_Of  (Address : IP_Address)                        return Address_Family;
  function IPv4       (First, Second, Third, Fourth : Unsigned_8)   return IP_Address;
  function Bytes      (Address : IP_Address)                        return Byte_Array;
  function From_Bytes (Raw : Byte_Array)                            return IP_Address;
  function Is_Any     (Address : IP_Address)                        return Boolean;
  function Unmapped   (Address : IP_Address)                        return IP_Address;
  function Image      (Address : IP_Address)                        return Str;

  procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean);

private

  subtype Sixteen_Bytes is Byte_Array (1..16);

  type IP_Address is record
      Family : Address_Family := Version_4;
      Raw    : Sixteen_Bytes  := (others => 0);
    end record;

  ANY_IPV4      : constant IP_Address := (Family => Version_4, Raw => (others => 0));
  ANY_IPV6      : constant IP_Address := (Family => Version_6, Raw => (others => 0));
  LOOPBACK      : constant IP_Address := (Family => Version_4, Raw => (1 => 127, 4 => 1, others => 0));
  LOOPBACK_IPV6 : constant IP_Address := (Family => Version_6, Raw => (16 => 1, others => 0));

  function Family_Of (Address : IP_Address) return Address_Family is (Address.Family);

end;
