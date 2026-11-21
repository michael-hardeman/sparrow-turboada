with Interfaces;           use Interfaces;
with Sparrow.IO.Addresses; use Sparrow.IO.Addresses;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.IO.Socket_Storage is

  AF_INET : constant := 2;

  type Layout is record
      Inet6_Family : Unsigned_8;
      Length_Byte  : Boolean;
    end record;

  subtype Storage is Byte_Array (1..128);

  procedure Encode (Address : IP_Address; Port : Unsigned_16; Using : Layout; Into : in out Storage;
                    Length  : in out Positive);
  procedure Decode (From : Storage; Using : Layout; Address : in out IP_Address; Port : in out Unsigned_16;
                    Known : in out Boolean);

  function Family_Code (Address : IP_Address; Using : Layout) return Unsigned_8 is
    (if Family_Of (Address) = Version_4 then AF_INET else Using.Inet6_Family);

end;
