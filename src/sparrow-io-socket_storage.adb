with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.IO.Socket_Storage is

  INET_LENGTH  : constant := 16;
  INET6_LENGTH : constant := 28;
  INET_FIRST   : constant := 5;
  INET6_FIRST  : constant := 9;

  procedure Encode (Address : IP_Address; Port : Unsigned_16; Using : Layout; Into : in out Storage;
                    Length  : in out Positive) is
    RAW    : constant Byte_Array := Bytes (Address);
    FIRST  : constant Positive   := (if RAW'Length = 4 then INET_FIRST  else INET6_FIRST);
    FAMILY : constant Unsigned_8 := Family_Code (Address, Using);
    begin
      Length                               := (if RAW'Length = 4 then INET_LENGTH else INET6_LENGTH);
      Into                                 := (others => 0);
      Into (1..2)                          := (if Using.Length_Byte then Byte_Array'(Unsigned_8 (Length), FAMILY)
                                               else Byte_Array'(FAMILY, 0));
      Into (3..4)                          := (Unsigned_8 (Shift_Right (Port, 8)), Unsigned_8 (Port and 255));
      Into (FIRST..FIRST + RAW'Length - 1) := RAW;
    end;

  procedure Decode (From : Storage; Using : Layout; Address : in out IP_Address; Port : in out Unsigned_16;
                    Known : in out Boolean) is
    FAMILY : constant Unsigned_8 := (if Using.Length_Byte then From (2) else From (1));
    WIDE   : constant Boolean    := not Using.Length_Byte and then From (2) /= 0;
    begin
      Known   := not WIDE and then (FAMILY = AF_INET or else FAMILY = Using.Inet6_Family);
      Port    := (if Known then Unsigned_16 (From (3)) * 256 + Unsigned_16 (From (4)) else 0);
      Address := (if not Known          then ANY_IPV4
                  elsif FAMILY = AF_INET then From_Bytes (From (INET_FIRST..INET_FIRST + 3))
                  else                       From_Bytes (From (INET6_FIRST..INET6_FIRST + 15)));
    end;

end;
