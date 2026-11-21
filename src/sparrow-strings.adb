with Unchecked_Deallocation;
with Interfaces.C;

package body Sparrow.Strings is

  use type Ada.Containers.Hash_Type;
  use type System.Address;

  procedure Free is new Unchecked_Deallocation (Str, Ptr_Str);

  FNV_OFFSET : constant Ada.Containers.Hash_Type := 16#811C_9DC5#;
  FNV_PRIME  : constant Ada.Containers.Hash_Type := 16#0100_0193#;

  -----------------
  -- Conversions --
  -----------------

  function To_Str    (Item : String) return Str    is
    (Str'(for I in 1..Item'Length => Char'Val (Character'Pos (Item (Item'First + I - 1)))));
  function To_String (Item : Str)    return String is
    (String'(for I in 1..Item'Length =>
               (declare CODE : constant Natural := Char'Pos (Item (Item'First + I - 1));
                begin (if CODE < 128 then Character'Val (CODE) else '?'))));

  function Image (Item : Long) return Str is
    (declare
       TEXT : constant String := Long'Image (Item);
     begin
       To_Str (if TEXT (TEXT'First) = ' ' then String'(TEXT (TEXT'First + 1..TEXT'Last)) else TEXT));

  function Image (Item : Integer) return Str  is (Image (Long (Item)));
  function Value (Item : Str)     return Long is (Long'Value (To_String (Item)));
  function Slid  (Item : Str)     return Str  is (Str'(for I in 1..Item'Length => Item (Item'First + I - 1)));

  ---------------
  -- C Strings --
  ---------------

  function C_Strlen (Item : System.Address) return Interfaces.C.size_t;
  procedure C_Memcpy (Target, Source : System.Address; Count : Interfaces.C.size_t);
  pragma Import (C, C_Strlen, "strlen");
  pragma Import (C, C_Memcpy, "memcpy");

  function To_C (Item : Str) return Str is (Item & NUL);

  function From_C (Item : System.Address; Length : Natural) return Str is
    Result : Str (1..Length);
    begin
      if Item = System.Null_Address or Length = 0 then return ""; end if;
      C_Memcpy (Result'Address, Item, Interfaces.C.size_t (Length));
      return Result;
    end;

  function From_C (Item : System.Address) return Str is
    (if Item = System.Null_Address then "" else From_C (Item, Natural (C_Strlen (Item))));

  ----------------
  -- Characters --
  ----------------

  CASE_GAP : constant := Char'Pos ('a') - Char'Pos ('A');

  function To_Lower (Item : Char) return Char is (if Is_Upper (Item) then Char'Val (Char'Pos (Item) + CASE_GAP) else Item);
  function To_Upper (Item : Char) return Char is (if Is_Lower (Item) then Char'Val (Char'Pos (Item) - CASE_GAP) else Item);
  function To_Lower (Item : Str)  return Str  is (Str'(for I in Item'Range => To_Lower (Item (I))));
  function To_Upper (Item : Str)  return Str  is (Str'(for I in Item'Range => To_Upper (Item (I))));

  -----------
  -- Fixed --
  -----------

  function Is_At (Source, Pattern : Str; Place : Positive) return Boolean is
    (Source (Place..Place + Pattern'Length - 1) = Pattern);

  function Index (Source : Str; Pattern : Str; Going : Direction_Kind := Forward) return Natural is
    LAST : constant Integer := Source'Last - Pattern'Length + 1;
    begin
      if Pattern'Length = 0 then raise Constraint_Error; end if;
      case Going is
        when Forward  => for I in         Source'First..LAST loop if Is_At (Source, Pattern, I) then return I; end if; end loop;
        when Backward => for I in reverse Source'First..LAST loop if Is_At (Source, Pattern, I) then return I; end if; end loop;
      end case;
      return 0;
    end;

  function Index (Source : Str; Pattern : Str; From : Positive; Going : Direction_Kind := Forward) return Natural is
    begin
      if Source'Length = 0 then return 0; end if;
      if From not in Source'Range then raise Constraint_Error; end if;
      return (case Going is
                when Forward  => Index (Source (From..Source'Last),  Pattern, Forward),
                when Backward => Index (Source (Source'First..From), Pattern, Backward));
    end;

  function Index (Source : Str; Item : Char; Going : Direction_Kind := Forward) return Natural is
    begin
      case Going is
        when Forward  => for I in         Source'Range loop if Source (I) = Item then return I; end if; end loop;
        when Backward => for I in reverse Source'Range loop if Source (I) = Item then return I; end if; end loop;
      end case;
      return 0;
    end;

  function Count (Source : Str; Pattern : Str) return Natural is
    Total : Natural := 0;
    Place : Natural := Source'First;
    begin
      if Pattern'Length = 0 then raise Constraint_Error; end if;
      while Place <= Source'Last - Pattern'Length + 1 loop
        if Is_At (Source, Pattern, Place) then Total := Total + 1; Place := Place + Pattern'Length;
        else Place := Place + 1;
        end if;
      end loop;
      return Total;
    end;

  function Trim (Source : Str; Side : Trim_Kind) return Str is
    First : Positive := Source'First;
    Last  : Natural  := Source'Last;
    begin
      if Side /= Right then while First <= Last and then Source (First) = ' ' loop First := First + 1; end loop; end if;
      if Side /= Left  then while Last >= First and then Source (Last)  = ' ' loop Last  := Last  - 1; end loop; end if;
      return Slid (Source (First..Last));
    end;

  function Head (Source : Str; Count : Natural; Pad : Char := ' ') return Str is
    (Str'(for I in 1..Count => (if I <= Source'Length then Source (Source'First + I - 1) else Pad)));
  function Tail (Source : Str; Count : Natural; Pad : Char := ' ') return Str is
    (Str'(for I in 1..Count => (if Count - I < Source'Length then Source (Source'Last - (Count - I)) else Pad)));

  ----------
  -- Hash --
  ----------

  function Hash (Key : Str) return Ada.Containers.Hash_Type is
    Result : Ada.Containers.Hash_Type := FNV_OFFSET;
    begin
      for Item of Key loop Result := (Result xor Ada.Containers.Hash_Type (Char'Pos (Item))) * FNV_PRIME; end loop;
      return Result;
    end;

  function Hash_Case_Insensitive  (Key : Str)         return Ada.Containers.Hash_Type is (Hash (To_Lower (Key)));
  function Equal_Case_Insensitive (Left, Right : Str) return Boolean                  is (To_Lower (Left) = To_Lower (Right));

  ---------------
  -- Unbounded --
  ---------------

  procedure Reserve (Item : in out Str_Unbound; Capacity : Natural) is
    Old : Ptr_Str := Item.Data;
    begin
      if Old /= null and then Capacity <= Old'Length then return; end if;
      Item.Data := new Str (1..Natural'Max (Capacity, 2 * (if Old = null then 8 else Old'Length)));
      if Old /= null then Item.Data (1..Item.Last) := Old (1..Item.Last); Free (Old); end if;
    end;

  procedure Adjust (Item : in out Str_Unbound) is
    begin
      Item.Data := (if Item.Last = 0 then null else new Str'(Item.Data (1..Item.Last)));
    end;

  procedure Finalize (Item : in out Str_Unbound) is begin Free (Item.Data); Item.Last := 0; end;

  function To_Str (Item : Str_Unbound) return Str     is (if Item.Data = null then "" else Str'(Item.Data (1..Item.Last)));
  function Length (Item : Str_Unbound) return Natural is (Item.Last);

  function To_Str_Unbound (Item : Str) return Str_Unbound is
    Result : Str_Unbound;
    begin
      Append (Result, Item);
      return Result;
    end;

  function Element (Item : Str_Unbound; Pos : Positive) return Char is
    (if Pos > Item.Last then raise Constraint_Error else Item.Data (Pos));
  function Slice (Item : Str_Unbound; Low : Positive; High : Natural) return Str is
    (if High > Item.Last then raise Constraint_Error else Slid (Item.Data (Low..High)));
  function Index (Item : Str_Unbound; Pattern : Str; From : Positive := 1) return Natural is
    (if Item.Last = 0 then 0 else Index (To_Str (Item), Pattern, From));

  function "&" (Left, Right : Str_Unbound)        return Str_Unbound is (To_Str_Unbound (To_Str (Left) & To_Str (Right)));
  function "&" (Left : Str_Unbound; Right : Str)  return Str_Unbound is (To_Str_Unbound (To_Str (Left) & Right));
  function "&" (Left : Str; Right : Str_Unbound)  return Str_Unbound is (To_Str_Unbound (Left & To_Str (Right)));

  function "&" (Left : Str_Unbound; Right : Char) return Str_Unbound is
    Result : Str_Unbound := Left;
    begin
      Append (Result, Right);
      return Result;
    end;

  function "=" (Left, Right : Str_Unbound)       return Boolean is (To_Str (Left) = To_Str (Right));
  function "=" (Left : Str_Unbound; Right : Str) return Boolean is (To_Str (Left) = Right);
  function "<" (Left, Right : Str_Unbound)       return Boolean is (To_Str (Left) < To_Str (Right));

  procedure Append (Item : in out Str_Unbound; Tail : Str) is
    begin
      Reserve (Item, Item.Last + Tail'Length);
      Item.Data (Item.Last + 1..Item.Last + Tail'Length) := Tail;
      Item.Last := Item.Last + Tail'Length;
    end;

  procedure Append (Item : in out Str_Unbound; Tail : Char)        is begin Append (Item, Str'(1 => Tail)); end;
  procedure Append (Item : in out Str_Unbound; Tail : Str_Unbound) is begin Append (Item, To_Str (Tail));   end;
  procedure Set    (Item : in out Str_Unbound; Val : Str)          is begin Item := To_Str_Unbound (Val);    end;

  procedure Replace_Element (Item : in out Str_Unbound; Pos : Positive; Val : Char) is
    begin
      if Pos > Item.Last then raise Constraint_Error; end if;
      Item.Data (Pos) := Val;
    end;

  procedure Delete (Item : in out Str_Unbound; From : Positive; Through : Natural) is
    begin
      if Through < From then return; end if;
      if Through > Item.Last then raise Constraint_Error; end if;
      Item := To_Str_Unbound (Item.Data (1..From - 1) & Item.Data (Through + 1..Item.Last));
    end;

  procedure Insert (Item : in out Str_Unbound; Before : Positive; Val : Str) is
    begin
      if Before > Item.Last + 1 then raise Constraint_Error; end if;
      Item := To_Str_Unbound (To_Str (Item) (1..Before - 1) & Val & To_Str (Item) (Before..Item.Last));
    end;

  function Hash (Key : Str_Unbound) return Ada.Containers.Hash_Type is (Hash (To_Str (Key)));

end;
