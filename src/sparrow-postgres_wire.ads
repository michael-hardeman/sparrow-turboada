with Interfaces;      use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Postgres_Wire is

  NULL_LENGTH       : constant := -1;
  MAX_BUFFER_LENGTH : constant := 2 ** 30;

  type Field is record
      Position : Positive                                := 1;
      Length   : Integer range NULL_LENGTH..Integer'Last := NULL_LENGTH;
    end record;

  NULL_FIELD : constant Field := (Position => 1, Length => NULL_LENGTH);

  function Framed  (Data : Str)               return Boolean is (Data'First = 1 and then Data'Last in 0..MAX_BUFFER_LENGTH);
  function Is_Null (Item : Field)             return Boolean is (Item.Length = NULL_LENGTH);
  function Inside  (Data : Str; Item : Field) return Boolean is
    (Item.Length >= 0 and then Item.Position >= Data'First and then Item.Length <= Data'Last - Item.Position + 1);

  -----------
  -- Frame --
  -----------

  function Word  (Data : Str; Position : Positive) return Unsigned_32;
  function Short (Data : Str; Position : Positive) return Natural;

  procedure Next_Column (Data     : Str;
                         Last     : Natural;
                         Position : in out Positive;
                         Item     : in out Field;
                         Valid    : in out Boolean);

  function Error_Field (Data : Str; First : Positive; Last : Natural; Code : Char) return Str;

  ------------
  -- Values --
  ------------

  function Text          (Data : Str; Item : Field)                    return Str;
  function Integer_Value (Data : Str; Item : Field)                    return Long;
  function Boolean_Value (Data : Str; Item : Field)                    return Boolean;
  function Float_Value   (Data : Str; Item : Field)                    return Long_Float;
  function Element_Count (Data : Str; Item : Field)                    return Natural;
  function Element       (Data : Str; Item : Field; Index : Positive) return Field;

end;
