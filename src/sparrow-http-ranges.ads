with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Ranges is

  ----------------
  -- Byte_Range --
  ----------------

  subtype Byte_Count is Long range 0..2 ** 62;

  type Range_Kind is (Whole, Part, Unsatisfiable);

  type Byte_Range is record
      Kind  : Range_Kind := Whole;
      First : Byte_Count := 0;
      Last  : Byte_Count := 0;
    end record;

  -----------
  -- Parse --
  -----------

  function Parse (Header : Str; Size : Byte_Count) return Byte_Range;

end;
