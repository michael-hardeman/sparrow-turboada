with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Base64 is

  subtype Sextet is Natural range 0..63;

  NO_SEXTET : constant := -1;

  type Character_Table is array (Sextet) of Char;
  type Value_Table     is array (Char) of Integer range NO_SEXTET..Sextet'Last;

  CHARACTERS : constant array (Alphabet) of Character_Table :=
    (Standard => "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
     Url_Safe => "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_");

  ------------
  -- Encode --
  ------------

  function Byte (Data : Str; Offset : Natural) return Natural is
    (if Offset < Data'Length then Char'Pos (Data (Data'First + Offset)) else 0);

  function Sextet_At (Data : Str; Place : Natural) return Sextet is
    (declare
       BASE   : constant Natural := Place / 4 * 3;
       FIRST  : constant Natural := Byte (Data, BASE);
       SECOND : constant Natural := Byte (Data, BASE + 1);
       THIRD  : constant Natural := Byte (Data, BASE + 2);
     begin
       (case Place mod 4 is
          when 0      => FIRST / 4,
          when 1      => FIRST mod 4 * 16 + SECOND / 16,
          when 2      => SECOND mod 16 * 4 + THIRD / 64,
          when others => THIRD mod 64));

  function Encode (Data : Str; Using : Alphabet := Standard) return Str is
    (declare
       GROUPS     : constant Natural := Data'Length / 3;
       MEANINGFUL : constant Natural := GROUPS * 4 + (case Data'Length mod 3 is when 0 => 0, when 1 => 2, when others => 3);
       LENGTH     : constant Natural := (if Using = Standard and then MEANINGFUL mod 4 /= 0 then GROUPS * 4 + 4 else MEANINGFUL);
     begin
       Str'(for Place in 1..LENGTH => (if Place <= MEANINGFUL then CHARACTERS (Using) (Sextet_At (Data, Place - 1)) else '=')));

  ------------
  -- Decode --
  ------------

  function Values_Of (Table : Character_Table) return Value_Table is
    Result : Value_Table := (others => NO_SEXTET);
    begin
      for Value in Table'Range loop Result (Table (Value)) := Value; end loop;
      return Result;
    end;

  VALUES : constant array (Alphabet) of Value_Table :=
    (Standard => Values_Of (CHARACTERS (Standard)),
     Url_Safe => Values_Of (CHARACTERS (Url_Safe)));

  function Unpadded_Length (Text : Str) return Natural is
    Length : Natural := Text'Length;
    begin
      while Length > 0 and then Text (Text'First + Length - 1) = '=' loop Length := Length - 1; end loop;
      return Length;
    end;

  procedure Decode (Text  : Str;
                    Data  : in out Str;
                    Last  : in out Natural;
                    Valid : in out Boolean;
                    Using : Alphabet := Standard) is
    TABLE   : Value_Table renames VALUES (Using);
    LENGTH  : constant Natural := Unpadded_Length (Text);
    Pending : Natural          := 0;
    Bits    : Natural range 0..6 := 0;
    begin
      Data  := (others => NUL);
      Last  := Data'First - 1;
      Valid := False;
      if LENGTH mod 4 = 1 then return; end if;
      for Symbol of Text (Text'First..Text'First + LENGTH - 1) loop
        declare
          VALUE : constant Integer := TABLE (Symbol);
        begin
          if VALUE = NO_SEXTET then return; end if;
          if Bits = 0 then
            Pending := VALUE;
            Bits    := 6;
          else
            if Last >= Data'Last then return; end if;
            Last        := Last + 1;
            Data (Last) := Char'Val (Pending * 2 ** (8 - Bits) + VALUE / 2 ** (Bits - 2));
            Pending     := VALUE mod 2 ** (Bits - 2);
            Bits        := Bits - 2;
          end if;
        end;
      end loop;
      Valid := True;
    end;

end;
