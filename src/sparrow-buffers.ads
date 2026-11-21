with Interfaces;      use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Buffers is

  -------------
  -- Strings --
  -------------

  type Ptr_Str            is access Str;
  type String_List        is array (Positive range <>) of Ptr_Str;
  type String_List_Access is access String_List;

  procedure Free (Text : in out Ptr_Str);
  procedure Free (List : in out String_List_Access);

  ------------
  -- Buffer --
  ------------

  MAX_CAPACITY : constant := 2 ** 30;

  type Buffer is record
      Data       : Ptr_Str;
      Length     : Natural := 0;
      Overflowed : Boolean := False;
    end record;

  function Valid    (This : Buffer) return Boolean is
    (if This.Data = null then This.Length = 0
     else This.Data'First = 1 and then This.Data'Last <= MAX_CAPACITY and then This.Length <= This.Data'Last);
  function Capacity (This : Buffer) return Natural is (if This.Data = null then 0 else This.Data'Last);
  function Content  (This : Buffer) return Str     is (if This.Data = null then "" else Str'(This.Data (1..This.Length)));

  procedure Allocate (Into : in out Buffer; Capacity : Positive);
  procedure Free     (This : in out Buffer);
  procedure Clear    (This : in out Buffer);
  procedure Reserve  (This : in out Buffer; Extra : Natural);
  procedure Extend   (This : in out Buffer; Count : Natural);
  procedure Truncate (This : in out Buffer; Length : Natural);
  procedure Consume  (This : in out Buffer; Count : Natural);

  procedure Append         (To : in out Buffer; Text : Str);
  procedure Append_Text    (To : in out Buffer; Text : Str_UTF8);
  procedure Append         (To : in out Buffer; Byte : Char);
  procedure Append_Integer (To : in out Buffer; Value : Long);

  ----------------
  -- Big_Endian --
  ----------------

  procedure Append_Big_Endian    (To : in out Buffer; Value : Unsigned_16);
  procedure Append_Big_Endian    (To : in out Buffer; Value : Unsigned_32);
  procedure Append_Big_Endian    (To : in out Buffer; Value : Unsigned_64);
  procedure Overwrite_Big_Endian (This : in out Buffer; Position : Positive; Value : Unsigned_32);

end;
