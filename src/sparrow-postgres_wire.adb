with Unchecked_Conversion;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Postgres_Wire is

  ARRAY_HEADER : constant := 20;

  function To_Float      is new Unchecked_Conversion (Unsigned_32, Float);
  function To_Long_Float is new Unchecked_Conversion (Unsigned_64, Long_Float);

  -----------
  -- Frame --
  -----------

  function Byte (Data : Str; Position : Positive) return Unsigned_32 is (Unsigned_32 (Char'Pos (Data (Position))));

  function Word (Data : Str; Position : Positive) return Unsigned_32 is
    (Shift_Left (Byte (Data, Position), 24) or Shift_Left (Byte (Data, Position + 1), 16)
       or Shift_Left (Byte (Data, Position + 2), 8) or Byte (Data, Position + 3));

  function Double_Word (Data : Str; Position : Positive) return Unsigned_64 is
    (Shift_Left (Unsigned_64 (Word (Data, Position)), 32) or Unsigned_64 (Word (Data, Position + 4)));

  function Short (Data : Str; Position : Positive) return Natural is
    (Natural (Byte (Data, Position)) * 256 + Natural (Byte (Data, Position + 1)));

  function Signed_Word (Data : Str; Position : Positive) return Long is
    (declare
       VALUE : constant Unsigned_32 := Word (Data, Position);
     begin
       Long (VALUE) - (if VALUE >= 2 ** 31 then 2 ** 32 else 0));

  procedure Next_Column (Data     : Str;
                         Last     : Natural;
                         Position : in out Positive;
                         Item     : in out Field;
                         Valid    : in out Boolean) is
    begin
      Item  := NULL_FIELD;
      Valid := False;
      if Last >= 4 and then Position <= Last - 3 then
        declare
          LENGTH : constant Long := Signed_Word (Data, Position);
        begin
          if LENGTH >= NULL_LENGTH and then LENGTH <= Long (Last - (Position + 4) + 1) then
            Item     := (Position => Position + 4, Length => Integer (LENGTH));
            Position := Position + 4 + Integer'Max (Item.Length, 0);
            Valid    := True;
          end if;
        end;
      end if;
    end;

  function Error_Field (Data : Str; First : Positive; Last : Natural; Code : Char) return Str is
    Position : Positive := First;
    begin
      while Position <= Last and then Data (Position) /= NUL loop
        declare
          Terminator : Positive := Position + 1;
        begin
          while Terminator <= Last and then Data (Terminator) /= NUL loop Terminator := Terminator + 1; end loop;
          if Data (Position) = Code then return Data (Position + 1..Terminator - 1); end if;
          exit when Terminator >= Last;
          Position := Terminator + 1;
        end;
      end loop;
      return "";
    end;

  ------------
  -- Values --
  ------------

  function Text (Data : Str; Item : Field) return Str is
    (if Inside (Data, Item) then Str'(Data (Item.Position..Item.Position + Item.Length - 1)) else "");

  function Integer_Value (Data : Str; Item : Field) return Long is
    (if not Inside (Data, Item) then 0
     else (case Item.Length is
             when 2      => (declare
                               VALUE : constant Natural := Short (Data, Item.Position);
                             begin
                               Long (VALUE) - (if VALUE >= 2 ** 15 then 2 ** 16 else 0)),
             when 4      => Signed_Word (Data, Item.Position),
             when 8      => (declare
                               BITS : constant Unsigned_64 := Double_Word (Data, Item.Position);
                             begin
                               (if BITS >= 2 ** 63 then -Long (not BITS) - 1 else Long (BITS))),
             when others => 0));

  function Boolean_Value (Data : Str; Item : Field) return Boolean is
    (Inside (Data, Item) and then Item.Length >= 1 and then Data (Item.Position) /= NUL);

  function Float_Value (Data : Str; Item : Field) return Long_Float is
    begin
      if not Inside (Data, Item) then return 0.0; end if;
      case Item.Length is
        when 4 =>
          declare
            VALUE : constant Float := To_Float (Word (Data, Item.Position));
          begin
            return (if VALUE'Valid then Long_Float (VALUE) else 0.0);
          end;
        when 8 =>
          declare
            VALUE : constant Long_Float := To_Long_Float (Double_Word (Data, Item.Position));
          begin
            return (if VALUE'Valid then VALUE else 0.0);
          end;
        when others => return 0.0;
      end case;
    end;

  ------------
  -- Arrays --
  ------------

  function Element_Count (Data : Str; Item : Field) return Natural is
    (if not Inside (Data, Item) or else Item.Length < ARRAY_HEADER or else Word (Data, Item.Position) = 0 then 0
     else Natural (Unsigned_32'Min (Word (Data, Item.Position + 12), Unsigned_32 (Natural'Last))));

  function Element (Data : Str; Item : Field; Index : Positive) return Field is
    Position : Positive;
    Current  : Field;
    Valid    : Boolean;
    begin
      if not Inside (Data, Item) or else Item.Length < ARRAY_HEADER then return NULL_FIELD; end if;
      Position := Item.Position + ARRAY_HEADER;
      for Count in 1..Index loop
        Next_Column (Data, Item.Position + Item.Length - 1, Position, Current, Valid);
        if not Valid then return NULL_FIELD; end if;
      end loop;
      return Current;
    end;

end;
