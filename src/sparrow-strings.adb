with Unchecked_Deallocation;
with Interfaces.C;

package body Sparrow.Strings is

  use type Ada.Containers.Hash_Type;

  procedure Free is new Unchecked_Deallocation (Str, Ptr_Str);

  ------------
  -- To_Str --
  ------------

  function To_Str (Item : String) return Str is
    Result : Str (1..Item'Length);
    begin
      for I in Item'Range loop
        Result (I - Item'First + 1) := Char'Val (Character'Pos (Item (I)));
      end loop;
      return Result;
    end;

  ---------------
  -- To_String --
  ---------------

  function To_String (Item : Str) return String is
    Result : String (1..Item'Length);
    begin
      for I in Item'Range loop
        Result (I - Item'First + 1) := (if Char'Pos (Item (I)) < 128 then Character'Val (Char'Pos (Item (I))) else '?');
      end loop;
      return Result;
    end;

  -----------
  -- Image --
  -----------

  function Image (Item : Long) return Str is
    Text : constant String := Long'Image (Item);
    begin
      return To_Str (if Text (Text'First) = ' ' then String'(Text (Text'First + 1..Text'Last)) else Text);
    end;

  function Image (Item : Integer) return Str is (Image (Long (Item)));

  -----------
  -- Value --
  -----------

  function Value (Item : Str) return Long is (Long'Value (To_String (Item)));

  ---------------
  -- C Strings --
  ---------------

  function C_Strlen (Item : System.Address) return Interfaces.C.size_t;
  procedure C_Memcpy (Target, Source : System.Address; Count : Interfaces.C.size_t);
  pragma Import (C, C_Strlen, "strlen");
  pragma Import (C, C_Memcpy, "memcpy");

  function To_C (Item : Str) return Str is (Item & NUL);

  function Slid (Item : Str) return Str is
    Result : constant Str (1 .. Item'Length) := Item;
    begin
      return Result;
    end;

  function From_C (Item : System.Address; Length : Natural) return Str is
    use type System.Address;
    Result : Str (1..Length);
    begin
      if Item = System.Null_Address or Length = 0 then return ""; end if;
      C_Memcpy (Result'Address, Item, Interfaces.C.size_t (Length));
      return Result;
    end;

  function From_C (Item : System.Address) return Str is
    use type System.Address;
    begin
      return (if Item = System.Null_Address then "" else From_C (Item, Natural (C_Strlen (Item))));
    end;

  --------------
  -- To_Lower --
  --------------

  function To_Lower (Item : Char) return Char is (if Is_Upper (Item) then Char'Val (Char'Pos (Item) + 32) else Item);
  function To_Upper (Item : Char) return Char is (if Is_Lower (Item) then Char'Val (Char'Pos (Item) - 32) else Item);

  function To_Lower (Item : Str) return Str is
    Result : Str (Item'Range);
    begin
      for I in Item'Range loop Result (I) := To_Lower (Item (I)); end loop;
      return Result;
    end;

  function To_Upper (Item : Str) return Str is
    Result : Str (Item'Range);
    begin
      for I in Item'Range loop Result (I) := To_Upper (Item (I)); end loop;
      return Result;
    end;

  -----------
  -- Index --
  -----------

  function Index (Source : Str; Pattern : Str; Going : Direction_Kind := Forward) return Natural is
    begin
      if Pattern'Length = 0 then raise Constraint_Error; end if;
      if Going = Forward then
        for I in Source'First..Source'Last - Pattern'Length + 1 loop
          if Source (I..I + Pattern'Length - 1) = Pattern then return I; end if;
        end loop;
      else
        for I in reverse Source'First..Source'Last - Pattern'Length + 1 loop
          if Source (I..I + Pattern'Length - 1) = Pattern then return I; end if;
        end loop;
      end if;
      return 0;
    end;

  function Index (Source : Str; Pattern : Str; From : Positive; Going : Direction_Kind := Forward) return Natural is
    begin
      if Source'Length = 0 then return 0; end if;
      if From not in Source'Range then raise Constraint_Error; end if;
      return (if Going = Forward then Index (Source (From..Source'Last), Pattern, Forward)
              else Index (Source (Source'First..From), Pattern, Backward));
    end;

  function Index (Source : Str; Item : Char; Going : Direction_Kind := Forward) return Natural is
    begin
      if Going = Forward then
        for I in Source'Range loop
          if Source (I) = Item then return I; end if;
        end loop;
      else
        for I in reverse Source'Range loop
          if Source (I) = Item then return I; end if;
        end loop;
      end if;
      return 0;
    end;

  -----------
  -- Count --
  -----------

  function Count (Source : Str; Pattern : Str) return Natural is
    Result : Natural := 0;
    Pos    : Natural := Source'First;
    begin
      if Pattern'Length = 0 then raise Constraint_Error; end if;
      while Pos <= Source'Last - Pattern'Length + 1 loop
        if Source (Pos..Pos + Pattern'Length - 1) = Pattern then
          Result := Result + 1;
          Pos    := Pos + Pattern'Length;
        else
          Pos := Pos + 1;
        end if;
      end loop;
      return Result;
    end;

  ----------
  -- Trim --
  ----------

  function Trim (Source : Str; Side : Trim_Kind) return Str is
    First : Positive := Source'First;
    Last  : Natural  := Source'Last;
    begin
      if Side /= Right then
        while First <= Last and then Source (First) = ' ' loop First := First + 1; end loop;
      end if;
      if Side /= Left then
        while Last >= First and then Source (Last) = ' ' loop Last := Last - 1; end loop;
      end if;
      return Result : constant Str (1..Last - First + 1) := Source (First..Last);
    end;

  ----------
  -- Head --
  ----------

  function Head (Source : Str; Count : Natural; Pad : Char := ' ') return Str is
    Result : Str (1..Count) := (others => Pad);
    Taken  : constant Natural := Natural'Min (Count, Source'Length);
    begin
      Result (1..Taken) := Source (Source'First..Source'First + Taken - 1);
      return Result;
    end;

  ----------
  -- Tail --
  ----------

  function Tail (Source : Str; Count : Natural; Pad : Char := ' ') return Str is
    Result : Str (1..Count) := (others => Pad);
    Taken  : constant Natural := Natural'Min (Count, Source'Length);
    begin
      Result (Count - Taken + 1..Count) := Source (Source'Last - Taken + 1..Source'Last);
      return Result;
    end;

  ----------
  -- Hash --
  ----------

  -- FNV-1a over the bytes
  function Hash (Key : Str) return Ada.Containers.Hash_Type is
    Result : Ada.Containers.Hash_Type := 16#811C_9DC5#;
    begin
      for Item of Key loop
        Result := (Result xor Ada.Containers.Hash_Type (Char'Pos (Item))) * 16#0100_0193#;
      end loop;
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
      if Old = null or else Capacity > Old'Length then
        Item.Data := new Str (1..Natural'Max (Capacity, 2 * (if Old = null then 8 else Old'Length)));
        if Old /= null then
          Item.Data (1..Item.Last) := Old (1..Item.Last);
          Free (Old);
        end if;
      end if;
    end;

  procedure Adjust (Item : in out Str_Unbound) is
    begin
      Item.Data := (if Item.Last = 0 then null else new Str'(Item.Data (1..Item.Last)));
    end;

  procedure Finalize (Item : in out Str_Unbound) is
    begin
      Free (Item.Data);
      Item.Last := 0;
    end;

  function To_Str (Item : Str_Unbound) return Str is (if Item.Data = null then "" else Str'(Item.Data (1..Item.Last)));
  function Length (Item : Str_Unbound) return Natural is (Item.Last);

  function To_Str_Unbound (Item : Str) return Str_Unbound is
    Result : Str_Unbound;
    begin
      Append (Result, Item);
      return Result;
    end;

  function Element (Item : Str_Unbound; Pos : Positive) return Char is
    begin
      if Pos > Item.Last then raise Constraint_Error; end if;
      return Item.Data (Pos);
    end;

  function Slice (Item : Str_Unbound; Low : Positive; High : Natural) return Str is
    begin
      if High > Item.Last then raise Constraint_Error; end if;
      return Result : constant Str (1..Natural'Max (0, High - Low + 1)) := To_Str (Item) (Low..High);
    end;

  function Index (Item : Str_Unbound; Pattern : Str; From : Positive := 1) return Natural is
    (if Item.Last = 0 then 0 else Index (To_Str (Item), Pattern, From));

  function "&" (Left, Right : Str_Unbound)       return Str_Unbound is (To_Str_Unbound (To_Str (Left) & To_Str (Right)));
  function "&" (Left : Str_Unbound; Right : Str) return Str_Unbound is (To_Str_Unbound (To_Str (Left) & Right));
  function "&" (Left : Str; Right : Str_Unbound) return Str_Unbound is (To_Str_Unbound (Left & To_Str (Right)));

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

  procedure Append (Item : in out Str_Unbound; Tail : Char) is
    begin
      Reserve (Item, Item.Last + 1);
      Item.Last             := Item.Last + 1;
      Item.Data (Item.Last) := Tail;
    end;

  procedure Append (Item : in out Str_Unbound; Tail : Str_Unbound) is
    begin
      Append (Item, To_Str (Tail));
    end;

  procedure Set (Item : in out Str_Unbound; Val : Str) is
    begin
      Item := To_Str_Unbound (Val);
    end;

  procedure Replace_Element (Item : in out Str_Unbound; Pos : Positive; Val : Char) is
    begin
      if Pos > Item.Last then raise Constraint_Error; end if;
      Item.Data (Pos) := Val;
    end;

  procedure Delete (Item : in out Str_Unbound; From : Positive; Through : Natural) is
    begin
      if Through < From then return; end if;
      if Through > Item.Last then raise Constraint_Error; end if;
      Item := To_Str_Unbound (To_Str (Item) (1..From - 1) & To_Str (Item) (Through + 1..Item.Last));
    end;

  procedure Insert (Item : in out Str_Unbound; Before : Positive; Val : Str) is
    begin
      if Before > Item.Last + 1 then raise Constraint_Error; end if;
      Item := To_Str_Unbound (To_Str (Item) (1..Before - 1) & Val & To_Str (Item) (Before..Item.Last));
    end;

  function Hash (Key : Str_Unbound) return Ada.Containers.Hash_Type is (Hash (To_Str (Key)));

end;
