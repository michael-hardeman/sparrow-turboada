with Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package body Sparrow.IO.Addresses is

  GROUP_TOTAL : constant := 8;
  NO_OCTET    : constant := 256;
  NO_GROUP    : constant := 16#1_0000#;
  MAPPED_LAST : constant := 12;
  HEX_DIGITS  : constant Str := "0123456789abcdef";

  subtype Four_Bytes  is Byte_Array (1..4);
  subtype Group_Count is Natural range 0..GROUP_TOTAL;

  type Group_Array is array (1..GROUP_TOTAL) of Unsigned_16;

  type Quad is record
      Valid : Boolean    := False;
      Raw   : Four_Bytes := (others => 0);
    end record;

  type Run is record
      Valid  : Boolean     := False;
      Count  : Group_Count := 0;
      Groups : Group_Array := (others => 0);
    end record;

  EMPTY_RUN : constant Run := (Valid => True, others => <>);

  -------------
  -- Address --
  -------------

  function IPv4 (First, Second, Third, Fourth : Unsigned_8) return IP_Address is
    ((Family => Version_4, Raw => (1 => First, 2 => Second, 3 => Third, 4 => Fourth, others => 0)));

  function Bytes (Address : IP_Address) return Byte_Array is
    (if Address.Family = Version_4 then Byte_Array'(Address.Raw (1..4)) else Address.Raw);

  function From_Bytes (Raw : Byte_Array) return IP_Address is
    ((Family => (if Raw'Length = 4 then Version_4 else Version_6),
      Raw    => (for I in Sixteen_Bytes'Range => (if I <= Raw'Length then Raw (Raw'First + I - 1) else 0))));

  function Is_Any (Address : IP_Address) return Boolean is (for all Byte of Address.Raw => Byte = 0);

  function Is_Mapped (Address : IP_Address) return Boolean is
    (Address.Family = Version_6
     and then (for all I in 1..MAPPED_LAST - 2 => Address.Raw (I) = 0)
     and then Address.Raw (MAPPED_LAST - 1..MAPPED_LAST) = (255, 255));

  function Unmapped (Address : IP_Address) return IP_Address is
    (if Is_Mapped (Address) then From_Bytes (Address.Raw (MAPPED_LAST + 1..16)) else Address);

  -------------
  -- Reading --
  -------------

  function Octet (Part : Str) return Natural is
    (if Part'Length not in 1..3
        or else not (for all Symbol of Part => Symbol in '0'..'9')
        or else (Part'Length > 1 and then Part (Part'First) = '0')
     then NO_OCTET
     else Natural'Min (Natural (Value (Part)), NO_OCTET));

  function Hex_Group (Part : Str) return Natural is
    (if Part'Length not in 1..4 or else (for some Symbol of Part => Encoding.Hex_Value (Symbol) = Encoding.NOT_HEX)
     then NO_GROUP
     elsif Part'Length = 1 then Encoding.Hex_Value (Part (Part'First))
     else Hex_Group (Part (Part'First..Part'Last - 1)) * 16 + Encoding.Hex_Value (Part (Part'Last)));

  function Dot_After (Text : Str; From : Natural) return Natural is
    (if From = 0 or else From >= Text'Last then 0 else Index (Text (From + 1..Text'Last), '.'));

  function Parse_Quad (Text : Str) return Quad is
    (declare
       FIRST  : constant Natural := Index (Text, '.');
       SECOND : constant Natural := Dot_After (Text, FIRST);
       THIRD  : constant Natural := Dot_After (Text, SECOND);
       PARTS  : constant array (1..4) of Natural :=
         (if THIRD = 0 or else Dot_After (Text, THIRD) /= 0 then (others => NO_OCTET)
          else (Octet (Text (Text'First..FIRST - 1)),
                Octet (Text (FIRST + 1..SECOND - 1)),
                Octet (Text (SECOND + 1..THIRD - 1)),
                Octet (Text (THIRD + 1..Text'Last))));
     begin
       (if (for some Part of PARTS => Part = NO_OCTET) then (others => <>)
        else (Valid => True, Raw => (for I in Four_Bytes'Range => Unsigned_8 (PARTS (I))))));

  function Added (Into : Run; Group : Natural) return Run is
    (if Into.Count = GROUP_TOTAL then (others => <>)
     else (Valid  => True,
           Count  => Into.Count + 1,
           Groups => (for I in Group_Array'Range => (if I = Into.Count + 1 then Unsigned_16 (Group) else Into.Groups (I)))));

  function Quad_Added (Into : Run; Part : Str) return Run is
    (declare
       FOUND : constant Quad := Parse_Quad (Part);
       RAW   : Four_Bytes renames FOUND.Raw;
     begin
       (if not FOUND.Valid or else Into.Count > GROUP_TOTAL - 2 then (others => <>)
        else Added (Added (Into, Natural (RAW (1)) * 256 + Natural (RAW (2))), Natural (RAW (3)) * 256 + Natural (RAW (4)))));

  function Run_Of (Text : Str; Quad_Last : Boolean; Into : Run := EMPTY_RUN) return Run is
    (declare
       COLON : constant Natural := Index (Text, ':');
       STOP  : constant Integer := (if COLON = 0 then Text'Last else COLON - 1);
       PART  : Str renames Text (Text'First..STOP);
       DOTS  : constant Boolean := Index (PART, '.') /= 0;
       NEXT  : constant Run     :=
         (if DOTS then (if COLON = 0 and then Quad_Last then Quad_Added (Into, PART) else (others => <>))
          else (declare
                  GROUP : constant Natural := Hex_Group (PART);
                begin
                  (if GROUP = NO_GROUP then (others => <>) else Added (Into, GROUP))));
     begin
       (if not NEXT.Valid or else COLON = 0 then NEXT
        elsif COLON = Text'Last then (others => <>)
        else Run_Of (Text (COLON + 1..Text'Last), Quad_Last, NEXT)));

  function Side_Of (Text : Str; Quad_Last : Boolean) return Run is
    (if Text'Length = 0 then EMPTY_RUN else Run_Of (Text, Quad_Last));

  function Parse_Six (Text : Str) return Run is
    (declare
       GAP   : constant Natural := (if Text'Length < 2 then 0 else Index (Text, "::"));
       LEFT  : constant Run     := (if GAP = 0 then Run_Of (Text, True) else Side_Of (Text (Text'First..GAP - 1), False));
       RIGHT : constant Run     := (if GAP = 0 then EMPTY_RUN else Side_Of (Text (GAP + 2..Text'Last), True));
     begin
       (if Text'Length < 2 or else not LEFT.Valid or else not RIGHT.Valid then (others => <>)
        elsif GAP = 0 then (if LEFT.Count = GROUP_TOTAL then LEFT else (others => <>))
        elsif LEFT.Count + RIGHT.Count >= GROUP_TOTAL then (others => <>)
        else (Valid  => True,
              Count  => GROUP_TOTAL,
              Groups => (for I in Group_Array'Range =>
                           (if    I <= LEFT.Count                then LEFT.Groups (I)
                            elsif I >  GROUP_TOTAL - RIGHT.Count      then RIGHT.Groups (I - (GROUP_TOTAL - RIGHT.Count))
                            else  0)))));

  function Six_Address (Found : Run) return IP_Address is
    ((Family => Version_6,
      Raw    => (for I in Sixteen_Bytes'Range =>
                   (if I mod 2 = 1 then Unsigned_8 (Shift_Right (Found.Groups ((I + 1) / 2), 8))
                    else Unsigned_8 (Found.Groups (I / 2) and 255)))));

  procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean) is
    BRACKETED : constant Boolean := Text'Length > 0 and then Text (Text'First) = '[';
    begin
      Address := ANY_IPV4;
      Valid   := False;
      if Text'Length = 0 or else Text'Last = Positive'Last then return; end if;
      if BRACKETED or else Index (Text, ':') /= 0 then
        declare
          INSIDE : constant Boolean := not BRACKETED or else (Text'Length >= 4 and then Text (Text'Last) = ']');
          FOUND  : constant Run     :=
            (if not INSIDE then (others => <>)
             elsif BRACKETED then Parse_Six (Text (Text'First + 1..Text'Last - 1))
             else Parse_Six (Text));
        begin
          if FOUND.Valid then Address := Six_Address (FOUND); Valid := True; end if;
        end;
      else
        declare
          FOUND : constant Quad := Parse_Quad (Text);
        begin
          if FOUND.Valid then Address := From_Bytes (FOUND.Raw); Valid := True; end if;
        end;
      end if;
    end;

  -------------
  -- Writing --
  -------------

  function Group_Image (Value : Unsigned_16) return Str is
    (if Value < 16 then (1 => HEX_DIGITS (Natural (Value) + 1))
     else Group_Image (Value / 16) & HEX_DIGITS (Natural (Value mod 16) + 1));

  function Quad_Image (Raw : Byte_Array) return Str is
    (Slid (Encoding.Decimal_Image (Long (Raw (Raw'First)))     & "." & Encoding.Decimal_Image (Long (Raw (Raw'First + 1))) & "."
           & Encoding.Decimal_Image (Long (Raw (Raw'First + 2))) & "." & Encoding.Decimal_Image (Long (Raw (Raw'First + 3)))));

  function Zero_Run (Groups : Group_Array; From : Positive) return Natural is
    (if From > GROUP_TOTAL or else Groups (From) /= 0 then 0 else 1 + Zero_Run (Groups, From + 1));

  function Longest_From (Groups : Group_Array; From : Positive) return Positive is
    (if From = GROUP_TOTAL then From
     else (declare
             LATER : constant Positive := Longest_From (Groups, From + 1);
           begin
             (if Zero_Run (Groups, From) >= Zero_Run (Groups, LATER) then From else LATER)));

  function Joined (Groups : Group_Array; First, Last : Natural) return Str is
    (if First > Last then ""
     elsif First = Last then Group_Image (Groups (First))
     else Group_Image (Groups (First)) & ":" & Joined (Groups, First + 1, Last));

  function Six_Image (Groups : Group_Array) return Str is
    (declare
       START  : constant Positive := Longest_From (Groups, 1);
       LENGTH : constant Natural  := Zero_Run (Groups, START);
     begin
       (if LENGTH < 2 then Joined (Groups, 1, GROUP_TOTAL)
        else Joined (Groups, 1, START - 1) & "::" & Joined (Groups, START + LENGTH, GROUP_TOTAL)));

  function Image (Address : IP_Address) return Str is
    (if Address.Family = Version_4 then Quad_Image (Address.Raw (1..4))
     elsif Is_Mapped (Address)      then Slid ("::ffff:" & Quad_Image (Address.Raw (MAPPED_LAST + 1..16)))
     else Six_Image ((for G in Group_Array'Range =>
                        Unsigned_16 (Address.Raw (2 * G - 1)) * 256 + Unsigned_16 (Address.Raw (2 * G)))));

end;
