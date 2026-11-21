with Unchecked_Deallocation;
with Sparrow.Encoding;
with Sparrow.Strings;        use Sparrow.Strings;

package body Sparrow.Buffers is

  MIN_CAPACITY : constant := 256;

  procedure Deallocate is new Unchecked_Deallocation (Str,         Ptr_Str);
  procedure Deallocate is new Unchecked_Deallocation (String_List, String_List_Access);

  -------------
  -- Strings --
  -------------

  procedure Free (Text : in out Ptr_Str) is begin if Text /= null then Deallocate (Text); end if; end;

  procedure Free (List : in out String_List_Access) is
    begin
      if List = null then return; end if;
      for Item of List.all loop Free (Item); end loop;
      Deallocate (List);
    end;

  ------------
  -- Buffer --
  ------------

  procedure Clear (This : in out Buffer) is begin This.Length := 0; This.Overflowed := False; end;
  procedure Free  (This : in out Buffer) is begin Free (This.Data); Clear (This);              end;

  procedure Allocate (Into : in out Buffer; Capacity : Positive) is
    begin
      if Buffers.Capacity (Into) < Capacity then
        Free (Into.Data);
        Into.Data := new Str'(1..Capacity => ' ');
      end if;
      Clear (Into);
    end;

  function Grown (Current, Needed : Positive) return Positive is
    (if    Current >= Needed           then Current
     elsif Current > MAX_CAPACITY / 2  then MAX_CAPACITY
     else Grown (Current * 2, Needed));

  procedure Grow (This : in out Buffer; Needed : Positive) is
    SIZE   : constant Positive := Positive'Min (Grown (Positive'Max (Capacity (This), MIN_CAPACITY), Needed), MAX_CAPACITY);
    LARGER : constant Ptr_Str  := new Str'(1..SIZE => ' ');
    begin
      if This.Data /= null then
        LARGER (1..This.Length) := This.Data (1..This.Length);
        Deallocate (This.Data);
      end if;
      This.Data := LARGER;
    end;

  procedure Reserve (This : in out Buffer; Extra : Natural) is
    begin
      if Extra <= MAX_CAPACITY - This.Length and then This.Length + Extra > Capacity (This) then
        Grow (This, This.Length + Extra);
      end if;
    end;

  procedure Extend   (This : in out Buffer; Count : Natural)  is begin This.Length := This.Length + Count; end;
  procedure Truncate (This : in out Buffer; Length : Natural) is begin This.Length := Length;               end;

  procedure Consume (This : in out Buffer; Count : Natural) is
    REMAINING : constant Natural := This.Length - Count;
    begin
      if REMAINING > 0 then This.Data (1..REMAINING) := This.Data (Count + 1..This.Length); end if;
      This.Length := REMAINING;
    end;

  procedure Append (To : in out Buffer; Text : Str) is
    begin
      if Text'Length = 0 then return; end if;
      Reserve (To, Text'Length);
      if Text'Length > Capacity (To) - To.Length then To.Overflowed := True; return; end if;
      To.Data (To.Length + 1..To.Length + Text'Length) := Text;
      To.Length := To.Length + Text'Length;
    end;

  procedure Append (To : in out Buffer; Byte : Char) is
    begin
      Reserve (To, 1);
      if Capacity (To) = To.Length then To.Overflowed := True; return; end if;
      To.Length           := To.Length + 1;
      To.Data (To.Length) := Byte;
    end;

  procedure Append_Text    (To : in out Buffer; Text : Str_UTF8) is begin Append (To, Str (Text));                     end;
  procedure Append_Integer (To : in out Buffer; Value : Long)    is begin Append (To, Encoding.Decimal_Image (Value)); end;

  ----------------
  -- Big_Endian --
  ----------------

  function Big_Endian (Value : Unsigned_64; Width : Positive) return Str is
    (Str'(for I in 1..Width => Char'Val (Shift_Right (Value, 8 * (Width - I)) and 255)));

  procedure Append_Big_Endian (To : in out Buffer; Value : Unsigned_16) is
    begin
      Append (To, Big_Endian (Unsigned_64 (Value), 2));
    end;

  procedure Append_Big_Endian (To : in out Buffer; Value : Unsigned_32) is
    begin
      Append (To, Big_Endian (Unsigned_64 (Value), 4));
    end;

  procedure Append_Big_Endian (To : in out Buffer; Value : Unsigned_64) is
    begin
      Append (To, Big_Endian (Value, 8));
    end;

  procedure Overwrite_Big_Endian (This : in out Buffer; Position : Positive; Value : Unsigned_32) is
    begin
      This.Data (Position..Position + 3) := Big_Endian (Unsigned_64 (Value), 4);
    end;

end;
