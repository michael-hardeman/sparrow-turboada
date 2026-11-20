--  Decoding Postgres protocol bytes (binary format) held in a receive buffer. Every length the server sends is
--  checked against the bytes around it once, when a row is framed; the value accessors are total, so a field
--  that does not fit reads as NULL, 0 or "" instead of reaching outside the buffer.
--
--  Sparrow.Postgres is the interface to use; this unit is its decoder, kept apart so it can be proved alone.
--
--  SPARK: free of run-time errors, whatever bytes arrive.
with Interfaces; use Interfaces;

package Sparrow.Postgres_Wire is

   Null_Length : constant := -1;

   Max_Buffer_Length : constant := 2 ** 30;

   --  A receive buffer as the decoder sees it.
   function Framed (Data : String) return Boolean is (Data'First = 1 and then Data'Last in 0 .. Max_Buffer_Length);

   --  A value inside the buffer: Length bytes from Position, or SQL NULL.
   type Field is record
      Position : Positive := 1;
      Length   : Integer range Null_Length .. Integer'Last := Null_Length;
   end record;

   Null_Field : constant Field := (Position => 1, Length => Null_Length);

   function Is_Null (Item : Field) return Boolean is (Item.Length = Null_Length);

   --  Whether Item is a value whose bytes lie inside Data.
   function Inside (Data : String; Item : Field) return Boolean is
     (Item.Length >= 0 and then Item.Position >= Data'First and then Item.Length <= Data'Last - Item.Position + 1);

   --  Big-endian integers at Position.
   function Word (Data : String; Position : Positive) return Unsigned_32;

   function Short (Data : String; Position : Positive) return Natural;

   --  The next column of a DataRow at Position: a signed length (-1 for NULL), then the bytes. Valid when the
   --  length is -1 or more and the bytes end by Last; Position then moves past them.
   procedure Next_Column
     (Data     : String;
      Last     : Natural;
      Position : in out Positive;
      Item     : out Field;
      Valid    : out Boolean);

   --  Field Code ('C' the SQLSTATE, 'M' the message) of an ErrorResponse whose fields are Data (First .. Last).
   function Error_Field (Data : String; First : Positive; Last : Natural; Code : Character) return String;

   --  Values: total over any field.
   function Text (Data : String; Item : Field) return String;

   --  int2, int4 or int8 by the field's length; 0 for any other length.
   function Integer_Value (Data : String; Item : Field) return Long_Long_Integer;

   function Boolean_Value (Data : String; Item : Field) return Boolean;

   --  float4 or float8 by the field's length; 0.0 for any other length or a value that is not finite.
   function Float_Value (Data : String; Item : Field) return Long_Float;

   --  Binary arrays (one dimension): dimensions, has-nulls flag, element type, then length and lower bound, then
   --  each element as a length and its bytes.
   function Element_Count (Data : String; Item : Field) return Natural;

   --  Element Index (from 1); a NULL field when the array has no such element or its framing is broken.
   function Element (Data : String; Item : Field; Index : Positive) return Field;

end Sparrow.Postgres_Wire;
