with Unchecked_Conversion;
with Unchecked_Deallocation;
with Interfaces; use Interfaces;
with Interfaces.C;

package body Sparrow is

   use type Ada.Containers.Hash_Type;
   use type System.Address;
   use type Interfaces.C.int;
   use type Interfaces.C.long;

   subtype int    is Interfaces.C.int;
   subtype C_long is Interfaces.C.long;
   subtype size_t is Interfaces.C.size_t;

   procedure Deallocate is new Unchecked_Deallocation (Str,         Ptr_Str);
   procedure Deallocate is new Unchecked_Deallocation (String_List, String_List_Access);

   -----------------
   -- Conversions --
   -----------------

   function To_Str    (Item : String) return Str
      is (Str'(for I in 1..Item'Length => Char'Val (Character'Pos (Item (Item'First + I - 1)))));
   function To_String (Item : Str)    return String
      is (String'(for I in 1..Item'Length =>
                    (declare CODE : constant Natural := Char'Pos (Item (Item'First + I - 1));
                     begin (if CODE < 128 then Character'Val (CODE) else '?'))));

   function Slid  (Item : Str)     return Str  is (Str'(for I in 1..Item'Length => Item (Item'First + I - 1)));

   function Image (Item : Long) return Str is
      Text      : Str (1..20);
      First     : Positive    := Text'Last + 1;
      Magnitude : Unsigned_64 := (if Item < 0 then Unsigned_64 (-(Item + 1)) + 1 else Unsigned_64 (Item));
      begin
         loop
            First        := First - 1;
            Text (First) := Char'Val (Char'Pos ('0') + Natural (Magnitude mod 10));
            Magnitude    := Magnitude / 10;
            exit when Magnitude = 0;
         end loop;
         return (if Item < 0 then '-' & Slid (Text (First..Text'Last)) else Slid (Text (First..Text'Last)));
      end;

   function Image (Item : Integer) return Str  is (Image (Long (Item)));
   function Value (Item : Str)     return Long is (Long'Value (To_String (Item)));

   procedure Parse_Decimal (Source : Str; Value : in out Long; Valid : in out Boolean) is
      NEGATIVE  : constant Boolean     := Source'Length > 1 and then Source (Source'First) = '-';
      FIRST     : constant Integer     := (if NEGATIVE then Source'First + 1 else Source'First);
      LIMIT     : constant Unsigned_64 := (if NEGATIVE then 2 ** 63 else 2 ** 63 - 1);
      Magnitude : Unsigned_64          := 0;
      begin
         Value := 0;
         Valid := False;
         if FIRST > Source'Last then return; end if;
         for Symbol of Source (FIRST..Source'Last) loop
            if Symbol not in '0'..'9' then return; end if;
            declare
               DIGIT : constant Unsigned_64 := Char'Pos (Symbol) - Char'Pos ('0');
            begin
               if Magnitude > (LIMIT - DIGIT) / 10 then return; end if;
               Magnitude := Magnitude * 10 + DIGIT;
            end;
         end loop;
         Value := (if not NEGATIVE then Long (Magnitude) elsif Magnitude = 2 ** 63 then Long'First else -Long (Magnitude));
         Valid := True;
      end;

   ---------------
   -- C Strings --
   ---------------

   function C_Strlen (Item : System.Address) return size_t;
   procedure C_Memcpy (Target, Source : System.Address; Count : size_t);
   pragma Import (C, C_Strlen, "strlen");
   pragma Import (C, C_Memcpy, "memcpy");

   function To_C (Item : Str) return Str is (Item & NUL);

   function From_C (Item : System.Address; Length : Natural) return Str is
      Result : Str (1..Length);
      begin
         if Item = System.Null_Address or Length = 0 then return ""; end if;
         C_Memcpy (Result'Address, Item, size_t (Length));
         return Result;
      end;

   function From_C (Item : System.Address) return Str
      is (if Item = System.Null_Address then "" else From_C (Item, Natural (C_Strlen (Item))));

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

   function Is_At (Source, Pattern : Str; Place : Positive) return Boolean
      is (Source (Place..Place + Pattern'Length - 1) = Pattern);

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

   function Trim (Source : Str_UTF8; Side : Trim_Kind) return Str_UTF8 is (Str_UTF8 (Str'(Trim (Str (Source), Side))));

   function Head (Source : Str; Count : Natural; Pad : Char := ' ') return Str
      is (Str'(for I in 1..Count => (if I <= Source'Length then Source (Source'First + I - 1) else Pad)));
   function Tail (Source : Str; Count : Natural; Pad : Char := ' ') return Str
      is (Str'(for I in 1..Count => (if Count - I < Source'Length then Source (Source'Last - (Count - I)) else Pad)));

   function Slice (Source : Str; Item : Span) return Str
      is (if Length (Item) = 0 then "" else Str'(Source (Item.First..Item.Last)));

   function Next_Line (Text : Str; Cursor : in out Positive) return Span is
      FIRST : constant Positive := Cursor;
      Break : Natural;
      begin
         if FIRST > Text'Last then return EMPTY; end if;
         Break  := Index (Text (FIRST..Text'Last), LF);
         Cursor := (if Break = 0 then Text'Last else Break) + 1;
         if Break = 0 then return (First => FIRST, Last => Text'Last); end if;
         return (First => FIRST, Last => (if Break > FIRST and then Text (Break - 1) = CR then Break - 2 else Break - 1));
      end;

   ----------
   -- Hash --
   ----------

   FNV_OFFSET : constant Ada.Containers.Hash_Type := 16#811C_9DC5#;
   FNV_PRIME  : constant Ada.Containers.Hash_Type := 16#0100_0193#;

   function Hash (Key : Str) return Ada.Containers.Hash_Type is
      Result : Ada.Containers.Hash_Type := FNV_OFFSET;
      begin
         for Item of Key loop Result := (Result xor Ada.Containers.Hash_Type (Char'Pos (Item))) * FNV_PRIME; end loop;
         return Result;
      end;

   function Hash_Case_Insensitive  (Key : Str)         return Ada.Containers.Hash_Type is (Hash (To_Lower (Key)));
   function Equal_Case_Insensitive (Left, Right : Str) return Boolean
      is (Left'Length = Right'Length
            and then (for all Offset in 0..Left'Length - 1 =>
                        To_Lower (Left (Left'First + Offset)) = To_Lower (Right (Right'First + Offset))));

   ---------------
   -- Unbounded --
   ---------------

   procedure Reserve (Item : in out Str_Unbound; Capacity : Natural) is
      Old : Ptr_Str := Item.Data;
      begin
         if Old /= null and then Capacity <= Old'Length then return; end if;
         Item.Data := new Str (1..Natural'Max (Capacity, 2 * (if Old = null then 8 else Old'Length)));
         if Old /= null then Item.Data (1..Item.Last) := Old (1..Item.Last); Deallocate (Old); end if;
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

   function Element (Item : Str_Unbound; Pos : Positive) return Char
      is (if Pos > Item.Last then raise Constraint_Error else Item.Data (Pos));
   function Slice (Item : Str_Unbound; Low : Positive; High : Natural) return Str
      is (if High > Item.Last then raise Constraint_Error else Slid (Item.Data (Low..High)));
   function Index (Item : Str_Unbound; Pattern : Str; From : Positive := 1) return Natural
      is (if Item.Last = 0 then 0 else Index (To_Str (Item), Pattern, From));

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

   -----------
   -- UTF-8 --
   -----------

   REPLACEMENT : constant Code_Point := 16#FFFD#;

   function Valid_Utf8 (Source : Str) return Boolean is

      function Byte      (Offset : Natural) return Natural
         is (if Offset < Source'Length then Char'Pos (Source (Source'First + Offset)) else 0);
      function Continues (Offset : Natural) return Boolean is (Byte (Offset) in 16#80#..16#BF#);

      function Sequence_Length (Offset : Natural) return Natural
         is (declare
               LEAD   : constant Natural := Byte (Offset);
               SECOND : constant Natural := Byte (Offset + 1);
               TWO    : constant Boolean := Continues (Offset + 1);
               THREE  : constant Boolean := TWO and then Continues (Offset + 2);
               FOUR   : constant Boolean := THREE and then Continues (Offset + 3);
             begin
               (case LEAD is
                  when 16#00#..16#7F#                   => 1,
                  when 16#C2#..16#DF#                   => (if TWO then 2 else 0),
                  when 16#E0#                           => (if THREE and then SECOND >= 16#A0# then 3 else 0),
                  when 16#ED#                           => (if THREE and then SECOND <= 16#9F# then 3 else 0),
                  when 16#E1#..16#EC# | 16#EE#..16#EF# => (if THREE then 3 else 0),
                  when 16#F0#                           => (if FOUR and then SECOND >= 16#90# then 4 else 0),
                  when 16#F4#                           => (if FOUR and then SECOND <= 16#8F# then 4 else 0),
                  when 16#F1#..16#F3#                   => (if FOUR then 4 else 0),
                  when others                           => 0));

      Next : Natural := 0;
      begin
         while Next < Source'Length loop
            declare
               STEP : constant Natural := Sequence_Length (Next);
            begin
               if STEP = 0 then return False; end if;
               Next := Next + STEP;
            end;
         end loop;
         return True;
      end;

   function To_UTF8  (Source : Str)      return Str_UTF8 is (Str_UTF8 (Source));
   function To_Bytes (Source : Str_UTF8) return Str      is (Str (Source));

   function Following (Point : Natural) return Char is (Char'Val (16#80# + Point mod 64));

   function Utf8_Of (Point : Code_Point) return Str
      is (case Point is
            when 0..16#7F#         => Str'(1 => Char'Val (Point)),
            when 16#80#..16#7FF#   => Str'(Char'Val (16#C0# + Point / 64), Following (Point)),
            when 16#800#..16#FFFF# => Str'(Char'Val (16#E0# + Point / 4096), Following (Point / 64), Following (Point)),
            when others            => Str'(Char'Val (16#F0# + Point / 262_144), Following (Point / 4096), Following (Point / 64),
                                           Following (Point)));

   function From_Unicode (Source : Code_Points) return Str_UTF8 is
      Result : Str_Unbound;
      begin
         for Raw of Source loop
            Append (Result, Utf8_Of (if Raw in 16#D800#..16#DFFF# or else Raw > Code_Point'Last then REPLACEMENT else Raw));
         end loop;
         return Str_UTF8 (To_Str (Result));
      end;

   function Encode_Latin_1 (Source : Str) return Str_UTF8 is
      Result : Str_Unbound;
      begin
         for Symbol of Source loop Append (Result, Utf8_Of (Char'Pos (Symbol))); end loop;
         return Str_UTF8 (To_Str (Result));
      end;

   procedure Decode_Latin_1 (Source : Str_UTF8; Into : in out Str; Last : in out Natural; Valid : in out Boolean) is
      Next : Integer := Source'First;
      begin
         Into  := (others => ' ');
         Last  := Into'First - 1;
         Valid := False;
         if Source'Last = Integer'Last then return; end if;
         while Next <= Source'Last loop
            if Last >= Into'Last then return; end if;
            declare
               LEAD : constant Natural := Char'Pos (Source (Next));
               TAIL : constant Natural := (if Next < Source'Last then Char'Pos (Source (Next + 1)) else 0);
            begin
               if LEAD < 16#80# then
                  Into (Last + 1) := Char'Val (LEAD);
                  Next            := Next + 1;
               elsif LEAD in 16#C2#..16#C3# and then TAIL in 16#80#..16#BF# then
                  Into (Last + 1) := Char'Val ((LEAD - 16#C0#) * 64 + TAIL - 16#80#);
                  Next            := Next + 2;
               else
                  return;
               end if;
               Last := Last + 1;
            end;
         end loop;
         Valid := True;
      end;

   ----------------------
   -- Percent_Encoding --
   ----------------------

   function Percent_Encode (Text : Str; Keep_Slash : Boolean := False) return Str is
      HEX    : constant Str := "0123456789ABCDEF";
      Result : Str (1..Text'Length * 3);
      Last   : Natural := 0;
      begin
         for Symbol of Text loop
            if Symbol in 'A'..'Z' | 'a'..'z' | '0'..'9' | '-' | '.' | '_' | '~' or else (Keep_Slash and then Symbol = '/') then
               Last          := Last + 1;
               Result (Last) := Symbol;
            else
               Result (Last + 1..Last + 3) := ('%', HEX (Char'Pos (Symbol) / 16 + 1), HEX (Char'Pos (Symbol) mod 16 + 1));
               Last                        := Last + 3;
            end if;
         end loop;
         return Result (1..Last);
      end;

   procedure Percent_Decode (Source        : Str;
                             Into          : in out Str;
                             Last          : in out Natural;
                             Valid         : in out Boolean;
                             Plus_Is_Space : Boolean := False) is
      Next : Integer := Source'First;
      begin
         Into  := (others => ' ');
         Last  := Into'First - 1;
         Valid := False;
         if Source'Last = Integer'Last then return; end if;
         while Next <= Source'Last loop
            if Last >= Into'Last then return; end if;
            Last := Last + 1;
            if Source (Next) = '%' then
               if Next > Source'Last - 2 or else Hex_Value (Source (Next + 1)) < 0 or else Hex_Value (Source (Next + 2)) < 0 then
                  return;
               end if;
               Into (Last) := Char'Val (Hex_Value (Source (Next + 1)) * 16 + Hex_Value (Source (Next + 2)));
               Next        := Next + 3;
            else
               Into (Last) := (if Plus_Is_Space and then Source (Next) = '+' then ' ' else Source (Next));
               Next        := Next + 1;
            end if;
         end loop;
         Valid := True;
      end;

   function Query_Value (Query : Str; Name : Str) return Span is
      Start : Positive := Query'First;
      begin
         if Query'Last = Integer'Last then return EMPTY; end if;
         while Start <= Query'Last loop
            declare
               AMPERSAND : constant Natural  := Index (Query (Start..Query'Last), '&');
               STOP      : constant Positive := (if AMPERSAND = 0 then Query'Last + 1 else AMPERSAND);
               EQUALS    : constant Natural  := Index (Query (Start..STOP - 1), '=');
            begin
               if EQUALS = 0 and then STOP > Start and then Query (Start..STOP - 1) = Name then
                  return (First => Start, Last => Start - 1);
               elsif EQUALS > 0 and then Query (Start..EQUALS - 1) = Name then
                  return (First => EQUALS + 1, Last => STOP - 1);
               end if;
               Start := STOP + 1;
            end;
         end loop;
         return EMPTY;
      end;

   ------------
   -- Base64 --
   ------------

   subtype Sextet is Natural range 0..63;

   NO_SEXTET : constant := -1;

   type Character_Table is array (Sextet) of Char;
   type Value_Table     is array (Char) of Integer range NO_SEXTET..Sextet'Last;

   CHARACTERS : constant array (Base64_Alphabet) of Character_Table :=
      (Base64_Standard => "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
       Base64_Url_Safe => "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_");

   function Byte_At (Data : Str; Offset : Natural) return Natural
      is (if Offset < Data'Length then Char'Pos (Data (Data'First + Offset)) else 0);

   function Sextet_At (Data : Str; Place : Natural) return Sextet
      is (declare
            BASE   : constant Natural := Place / 4 * 3;
            FIRST  : constant Natural := Byte_At (Data, BASE);
            SECOND : constant Natural := Byte_At (Data, BASE + 1);
            THIRD  : constant Natural := Byte_At (Data, BASE + 2);
          begin
            (case Place mod 4 is
               when 0      => FIRST / 4,
               when 1      => FIRST mod 4 * 16 + SECOND / 16,
               when 2      => SECOND mod 16 * 4 + THIRD / 64,
               when others => THIRD mod 64));

   function Base64_Encode (Data : Str; Using : Base64_Alphabet := Base64_Standard) return Str
      is (declare
            GROUPS     : constant Natural := Data'Length / 3;
            MEANINGFUL : constant Natural := GROUPS * 4 + (case Data'Length mod 3 is when 0 => 0, when 1 => 2, when others => 3);
            LENGTH     : constant Natural :=
              (if Using = Base64_Standard and then MEANINGFUL mod 4 /= 0 then GROUPS * 4 + 4 else MEANINGFUL);
          begin
            Str'(for Place in 1..LENGTH => (if Place <= MEANINGFUL then CHARACTERS (Using) (Sextet_At (Data, Place - 1)) else '=')));

   function Values_Of (Table : Character_Table) return Value_Table is
      Result : Value_Table := (others => NO_SEXTET);
      begin
         for Value in Table'Range loop Result (Table (Value)) := Value; end loop;
         return Result;
      end;

   VALUES : constant array (Base64_Alphabet) of Value_Table :=
      (Base64_Standard => Values_Of (CHARACTERS (Base64_Standard)),
       Base64_Url_Safe => Values_Of (CHARACTERS (Base64_Url_Safe)));

   function Unpadded_Length (Text : Str) return Natural is
      Length : Natural := Text'Length;
      begin
         while Length > 0 and then Text (Text'First + Length - 1) = '=' loop Length := Length - 1; end loop;
         return Length;
      end;

   procedure Base64_Decode
      (Text  : Str;
       Data  : in out Str;
       Last  : in out Natural;
       Valid : in out Boolean;
       Using : Base64_Alphabet := Base64_Standard)
   is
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

   ------------------
   -- String_Lists --
   ------------------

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

   MIN_BUFFER_CAPACITY : constant := 256;

   procedure Clear (This : in out Buffer) is begin This.Length := 0; This.Overflowed := False; end;
   procedure Free  (This : in out Buffer) is begin Free (This.Data); Clear (This);              end;

   procedure Allocate (Into : in out Buffer; Capacity : Positive) is
      begin
         if Sparrow.Capacity (Into) < Capacity then
            Free (Into.Data);
            Into.Data := new Str'(1..Capacity => ' ');
         end if;
         Clear (Into);
      end;

   function Grown (Current, Needed : Positive) return Positive
      is (if    Current >= Needed                 then Current
          elsif Current > MAX_BUFFER_CAPACITY / 2 then MAX_BUFFER_CAPACITY
          else Grown (Current * 2, Needed));

   procedure Grow (This : in out Buffer; Needed : Positive) is
      SIZE   : constant Positive :=
         Positive'Min (Grown (Positive'Max (Capacity (This), MIN_BUFFER_CAPACITY), Needed), MAX_BUFFER_CAPACITY);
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
         if Extra <= MAX_BUFFER_CAPACITY - This.Length and then This.Length + Extra > Capacity (This) then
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

   procedure Append_Text    (To : in out Buffer; Text : Str_UTF8) is begin Append (To, Str (Text));  end;
   procedure Append_Integer (To : in out Buffer; Value : Long)    is begin Append (To, Image (Value)); end;

   function Big_Endian (Value : Unsigned_64; Width : Positive) return Str
      is (Str'(for I in 1..Width => Char'Val (Shift_Right (Value, 8 * (Width - I)) and 255)));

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

   -----------
   -- Times --
   -----------

   subtype Wide is Long;

   TIME_LIMIT  : constant := 10 ** 17;
   DAY_LIMIT   : constant := 10 ** 14;
   DAY_NAMES   : constant Str := "ThuFriSatSunMonTueWed";
   MONTH_NAMES : constant Str := "JanFebMarAprMayJunJulAugSepOctNovDec";

   function Floor_Divide (Left, Right : Wide) return Wide is (if Left >= 0 then Left / Right else -((-(Left + 1)) / Right) - 1);
   function Clamp        (Item, Bound : Wide) return Wide is (Wide'Max (-Bound, Wide'Min (Bound, Item)));

   type Civil_Date is record
         Year  : Wide;
         Month : Wide range 1..12;
         Day   : Wide range 1..31;
      end record;

   function To_Civil (Day : Wide) return Civil_Date
      is (declare
            SHIFTED      : constant Wide := Day + 719_468;
            ERA          : constant Wide := Floor_Divide (SHIFTED, 146_097);
            DAY_OF_ERA   : constant Wide := SHIFTED - ERA * 146_097;
            YEAR_OF_ERA  : constant Wide := (DAY_OF_ERA - DAY_OF_ERA / 1460 + DAY_OF_ERA / 36_524 - DAY_OF_ERA / 146_096) / 365;
            DAY_OF_YEAR  : constant Wide := DAY_OF_ERA - (365 * YEAR_OF_ERA + YEAR_OF_ERA / 4 - YEAR_OF_ERA / 100);
            MARCH_MONTH  : constant Wide := (5 * DAY_OF_YEAR + 2) / 153;
            DAY_OF_MONTH : constant Wide := DAY_OF_YEAR - (153 * MARCH_MONTH + 2) / 5 + 1;
            MONTH        : constant Wide := (if MARCH_MONTH < 10 then MARCH_MONTH + 3 else MARCH_MONTH - 9);
          begin
            (Year  => YEAR_OF_ERA + ERA * 400 + (if MONTH <= 2 then 1 else 0),
             Month => Wide'Max (1, Wide'Min (12, MONTH)),
             Day   => Wide'Max (1, Wide'Min (31, DAY_OF_MONTH))));

   function From_Civil (Year, Month, Day : Wide) return Wide
      is (declare
            SHIFTED_YEAR : constant Wide := (if Month <= 2 then Year - 1 else Year);
            ERA          : constant Wide := Floor_Divide (SHIFTED_YEAR, 400);
            YEAR_OF_ERA  : constant Wide := SHIFTED_YEAR - ERA * 400;
            DAY_OF_YEAR  : constant Wide := (153 * (if Month > 2 then Month - 3 else Month + 9) + 2) / 5 + Day - 1;
            DAY_OF_ERA   : constant Wide := YEAR_OF_ERA * 365 + YEAR_OF_ERA / 4 - YEAR_OF_ERA / 100 + DAY_OF_YEAR;
          begin
            ERA * 146_097 + DAY_OF_ERA - 719_468);

   function Days_In (Year, Month : Wide) return Wide
      is (case Month is
            when 4 | 6 | 9 | 11 => 30,
            when 2              => (if Year mod 4 = 0 and then (Year mod 100 /= 0 or else Year mod 400 = 0) then 29 else 28),
            when others         => 31);

   function To_Seconds      (Time : Unix_Microseconds) return Unix_Seconds
      is (Unix_Seconds (Floor_Divide (Wide (Time), 1_000_000)));
   function To_Microseconds (Time : Unix_Seconds)      return Unix_Microseconds is (Unix_Microseconds (Wide (Time) * 1_000_000));

   function Digits_Of (Value : Wide; Width : Positive) return Str
      is (Str'(for Place in 1..Width => Char'Val (Char'Pos ('0') + Natural (abs (Value / 10 ** (Width - Place) rem 10)))));

   function Clock_Of (Hour, Minute, Second : Wide) return Str
      is (Digits_Of (Hour, 2) & ':' & Digits_Of (Minute, 2) & ':' & Digits_Of (Second, 2));

   function Rfc3339 (Time : Unix_Microseconds) return Rfc3339_Text
      is (declare
            TOTAL_MS : constant Wide       := Floor_Divide (Wide (Time), 1000);
            DAY      : constant Wide       := Floor_Divide (TOTAL_MS, 86_400_000);
            OF_DAY   : constant Wide       := TOTAL_MS - DAY * 86_400_000;
            DATE     : constant Civil_Date := To_Civil (Clamp (DAY, DAY_LIMIT));
          begin
            Digits_Of (DATE.Year, 4) & '-' & Digits_Of (DATE.Month, 2) & '-' & Digits_Of (DATE.Day, 2) & 'T'
            & Clock_Of (OF_DAY / 3_600_000, OF_DAY / 60_000 mod 60, OF_DAY / 1000 mod 60) & '.' & Digits_Of (OF_DAY mod 1000, 3) & 'Z');

   function Http_Date (Time : Unix_Seconds) return Http_Date_Text
      is (declare
            CLAMPED : constant Wide       := Clamp (Wide (Time), TIME_LIMIT);
            DAY     : constant Wide       := Floor_Divide (CLAMPED, 86_400);
            OF_DAY  : constant Wide       := CLAMPED - DAY * 86_400;
            DATE    : constant Civil_Date := To_Civil (DAY);
            WEEKDAY : constant Natural    := Natural (DAY - Floor_Divide (DAY, 7) * 7);
            MONTH   : constant Natural    := Natural (DATE.Month);
          begin
            Slid (DAY_NAMES (WEEKDAY * 3 + 1..WEEKDAY * 3 + 3)) & ", " & Digits_Of (DATE.Day, 2) & ' '
            & MONTH_NAMES (MONTH * 3 - 2..MONTH * 3) & ' ' & Digits_Of (DATE.Year, 4) & ' '
            & Clock_Of (OF_DAY / 3600, OF_DAY / 60 mod 60, OF_DAY mod 60) & " GMT");

   function Digit_Run (Source : Str; From : Natural) return Natural
      is (if From < Source'Length and then Source (Source'First + From) in '0'..'9' then Digit_Run (Source, From + 1) else From);

   function Number_At (Source : Str; From, Width : Natural) return Wide
      is (if Digit_Run (Source, From) < From + Width then -1
          else Wide (Value (Str'(Source (Source'First + From..Source'First + From + Width - 1)))));

   procedure Parse_Rfc3339 (Source : Str; Time : in out Unix_Microseconds; Valid : in out Boolean) is
      function Symbol (Offset : Natural)        return Char
         is (if Offset < Source'Length then Source (Source'First + Offset) else NUL);
      function Number (Offset, Width : Natural) return Wide is (Number_At (Source, Offset, Width));

      FITS          : constant Boolean := Source'Length in 20..40 and then Source'Last < Integer'Last;
      YEAR          : constant Wide    := (if FITS then Number (0, 4)  else -1);
      MONTH         : constant Wide    := (if FITS then Number (5, 2)  else -1);
      DAY           : constant Wide    := (if FITS then Number (8, 2)  else -1);
      HOUR          : constant Wide    := (if FITS then Number (11, 2) else -1);
      MINUTE        : constant Wide    := (if FITS then Number (14, 2) else -1);
      SECOND        : constant Wide    := (if FITS then Number (17, 2) else -1);
      HAS_FRACTION  : constant Boolean := FITS and then Symbol (19) = '.';
      ZONE_AT       : constant Natural := (if HAS_FRACTION then Digit_Run (Source, 20) else 19);
      PLACES        : constant Natural := (if HAS_FRACTION then Natural'Min (6, ZONE_AT - 20) else 0);
      MICROS        : constant Wide    := (if PLACES = 0 then 0 else Number (20, PLACES) * 10 ** (6 - PLACES));
      ZONE          : constant Char    := Symbol (ZONE_AT);
      IS_UTC        : constant Boolean := ZONE in 'Z' | 'z';
      OFFSET_HOUR   : constant Wide    := (if IS_UTC then 0 else Number (ZONE_AT + 1, 2));
      OFFSET_MINUTE : constant Wide    := (if IS_UTC then 0 else Number (ZONE_AT + 4, 2));
      OFFSET        : constant Wide    := (if ZONE = '-' then -1 else 1) * (OFFSET_HOUR * 60 + OFFSET_MINUTE);
      STOP          : constant Natural := (if IS_UTC then ZONE_AT + 1 else ZONE_AT + 6);

      WELL_FORMED : constant Boolean :=
         FITS
           and then Symbol (4) = '-' and then Symbol (7) = '-' and then Symbol (10) in 'T' | 't' | ' '
           and then Symbol (13) = ':' and then Symbol (16) = ':'
           and then YEAR >= 0 and then HOUR in 0..23 and then MINUTE in 0..59 and then SECOND in 0..60
           and then MONTH in 1..12 and then DAY in 1..31 and then DAY <= Days_In (YEAR, MONTH)
           and then (not HAS_FRACTION or else PLACES > 0)
           and then (IS_UTC or else (ZONE in '+' | '-' and then Symbol (ZONE_AT + 3) = ':'
                                     and then OFFSET_HOUR in 0..23 and then OFFSET_MINUTE in 0..59))
           and then STOP = Source'Length;
      begin
         Valid := WELL_FORMED;
         Time  := (if not WELL_FORMED then 0
                   else Unix_Microseconds ((From_Civil (YEAR, MONTH, DAY) * 86_400 + HOUR * 3600 + MINUTE * 60 + SECOND - OFFSET * 60)
                                           * 1_000_000 + MICROS));
      end;

   --------
   -- IO --
   --------

   package body IO is separate;

   use type IO.File_Kind;

   MAX_ENVIRONMENT  : constant                   := 65_536;
   MAX_SLEEP        : constant Milliseconds      := 86_400_000;
   MAX_SECONDS      : constant Unix_Seconds      := 10 ** 15;
   MAX_MICROSECONDS : constant Unix_Microseconds := 10 ** 18;
   MAX_MILLISECONDS : constant Milliseconds      := 2 ** 62;
   CHUNK_SIZE       : constant                   := 65_536;

   ------------
   -- Clocks --
   ------------

   procedure Read_Clock (Now : in out Unix_Seconds) is
      begin
         Now := Unix_Seconds'Max (0, Unix_Seconds'Min (MAX_SECONDS, Unix_Seconds (IO.Realtime_Nanoseconds (False) / 1_000_000_000)));
      end;

   procedure Read_Clock (Now : in out Unix_Microseconds) is
      begin
         Now := Unix_Microseconds'Max
                  (0, Unix_Microseconds'Min (MAX_MICROSECONDS, Unix_Microseconds (IO.Realtime_Nanoseconds (False) / 1000)));
      end;

   procedure Read_Monotonic (Now : in out Milliseconds) is
      begin
         Now := Milliseconds'Max
                  (0, Milliseconds'Min (MAX_MILLISECONDS, Milliseconds (IO.Monotonic_Nanoseconds (False) / 1_000_000)));
      end;

   procedure Sleep (Time : Milliseconds) is
      begin
         if Time > 0 then delay Duration (Milliseconds'Min (Time, MAX_SLEEP)) / 1000; end if;
      end;

   function Monotonic return Duration
      is (declare
            NANOSECONDS : constant Long := IO.Monotonic_Nanoseconds (True);
          begin
            Duration (NANOSECONDS / 1_000_000_000) + Duration (NANOSECONDS mod 1_000_000_000) / 1_000_000_000);
   function Now_Nanoseconds return Long     is (IO.Realtime_Nanoseconds (True));

   -------------
   -- Process --
   -------------

   function Environment (Name : Str; Default : Str := "") return Str
      is (declare
            FOUND : constant Str := (if Name'Length = 0 or else Index (Name, NUL) /= 0 then "" else IO.Environment_Value (Name));
            KEPT  : constant Str := (if FOUND'Length = 0 then Default else FOUND);
          begin
            Slid (KEPT (KEPT'First..KEPT'First + Natural'Min (KEPT'Length, MAX_ENVIRONMENT) - 1)));

   function Processor_Count                 return Positive is (IO.Processor_Count);
   function Error_Message   (Code : Integer) return Str      is (IO.Error_Message (Code));

   procedure Write_Output (Item : Str)     is begin if not IO.Write_Standard_Output (Item) then null; end if; end;
   procedure Write_Line   (Item : Str)     is begin Write_Output (Item & LF); end;
   procedure Write_Error  (Item : Str)     is begin if not IO.Write_Standard_Error (Item) then null; end if; end;
   procedure Quit         (Code : Integer) is begin IO.Quit (Code); end;

   -----------
   -- Files --
   -----------

   -- Use_Error's message. Code's default reads the system's error at the call, before another call can replace it.
   function Failure (Action : Str; Path : Str := ""; Code : Integer := IO.Last_Error) return String
      is (To_String ("cannot " & Action & Str'(if Path'Length = 0 then "" else " ") & Path & ": " & IO.Error_Message (Code)));

   function Status_Found (Path : Str) return IO.File_Status
      is (declare
            STATUS : constant IO.File_Status := IO.Status_Of (Path);
          begin
            (if STATUS.Kind = IO.Missing then raise Use_Error with Failure ("find", Path) else STATUS));

   function Exists       (Path : Str) return Boolean is (IO.Status_Of (Path).Kind /= IO.Missing);
   function Is_Directory (Path : Str) return Boolean is (IO.Status_Of (Path).Kind = IO.Directory);
   function Is_File      (Path : Str) return Boolean is (IO.Status_Of (Path).Kind = IO.Regular);
   function Size         (Path : Str) return Long    is (Status_Found (Path).Size);
   function Modified     (Path : Str) return Long    is (Status_Found (Path).Modified);

   function Compose (Directory, Name : Str) return Str
      is (if    Directory'Length = 0                then Name
          elsif Directory (Directory'Last) = '/'   then Directory & Name
          else Directory & '/' & Name);

   function Rename (From, To : Str) return Boolean is (IO.Rename (From, To));

   procedure Delete_File (Path : Str) is
      begin
         if not IO.Delete (Path) then raise Use_Error with Failure ("delete", Path); end if;
      end;

   -- Another task or program may create it first, so a failure counts only if there is still no directory.
   procedure Make_Directory (Path : Str) is
      Code : Integer;
      begin
         if Is_Directory (Path) or else IO.Make_Directory (Path) then return; end if;
         Code := IO.Last_Error;
         if not Is_Directory (Path) then raise Use_Error with Failure ("create directory", Path, Code); end if;
      end;

   procedure Create_Path (Path : Str) is
      begin
         for Last in Path'Range loop
            if    Last = Path'Last and Path (Last) /= '/'   then Make_Directory (Path);
            elsif Path (Last) = '/' and Last > Path'First then Make_Directory (Path (Path'First..Last - 1));
            end if;
         end loop;
      end;

   function File_Names (Directory : Str) return Str is
      Names  : Str_Unbound;
      Opened : Boolean := False;
      begin
         IO.List_Files (Directory, Names, Opened);
         if not Opened then raise Use_Error with Failure ("list directory", Directory); end if;
         return To_Str (Names);
      end;

   function Read_Part (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Natural
      is (declare
            GOT : constant Integer := IO.Read_At (Path, Offset, Into, Count);
          begin
            (if GOT < 0 then raise Use_Error with Failure ("read", Path) else GOT));

   procedure Copy_File (From, To : Str) is
      SOURCE : constant Integer := IO.Open_File (From, Create => False);
      Target : Integer          := -1;
      Chunk  : Str (1..CHUNK_SIZE);
      Got    : Integer          := 0;
      Failed : Boolean          := False;
      Code   : Integer          := 0;

      -- Keeps the first failure's error code.
      procedure Expect (Worked : Boolean) is
         begin
            if not Worked and then not Failed then Code := IO.Last_Error; Failed := True; end if;
         end;
      begin
         if SOURCE < 0 then raise Use_Error with Failure ("open", From); end if;
         Target := IO.Open_File (To, Create => True);
         Expect (Target >= 0);
         while not Failed loop
            Got := IO.Read_File (SOURCE, Chunk'Address, Chunk'Length);
            Expect (Got >= 0);
            exit when Got <= 0;
            Expect (IO.Write_File (Target, Chunk (1..Got)));
         end loop;
         Expect (IO.Close_File (SOURCE));
         if Target >= 0 then Expect (IO.Close_File (Target)); end if;
         if Failed then raise Use_Error with Failure ("copy", From & " to " & To, Code); end if;
      end;

   function Create_File (Path : Str) return File_Handle
      is (declare
            FILE : constant Integer := IO.Open_File (Path, Create => True);
          begin
            (if FILE < 0 then raise Use_Error with Failure ("create", Path) else (Descriptor => FILE)));

   function Open_File (Path : Str) return File_Handle
      is (declare
            FILE : constant Integer := IO.Open_File (Path, Create => False);
          begin
            (if FILE < 0 then raise Use_Error with Failure ("open", Path) else (Descriptor => FILE)));

   function Read_Part (Handle : File_Handle; Offset : Long; Into : System.Address; Count : Natural) return Natural
      is (declare
            GOT : constant Integer := IO.Read_File_At (Handle.Descriptor, Offset, Into, Count);
          begin
            (if GOT < 0 then raise Use_Error with Failure ("read an open file") else GOT));

   function Is_Open (Handle : File_Handle) return Boolean is (Handle.Descriptor >= 0);

   procedure Write_File (Handle : File_Handle; Data : Str) is
      begin
         if not IO.Write_File (Handle.Descriptor, Data) then raise Use_Error with Failure ("write to an open file"); end if;
      end;

   procedure Close_File (Handle : in out File_Handle) is
      FILE : constant Integer := Handle.Descriptor;
      begin
         if FILE < 0 then return; end if;
         Handle := NO_FILE;
         if not IO.Close_File (FILE) then raise Use_Error with Failure ("close a file"); end if;
      end;

   ------------------
   -- Atomic_Count --
   ------------------

   protected Counter_Lock is
         procedure Atomic_Add   (Item : access Atomic_Count; Amount : Long; Before : in out Long);
         procedure Atomic_Store (Item : access Atomic_Count; Val : Long);
         function  Atomic_Load  (Item : access Atomic_Count) return Long;
      end;

   protected body Counter_Lock is
         procedure Atomic_Add   (Item : access Atomic_Count; Amount : Long; Before : in out Long) is
            begin
               Before   := Long (Item.all);
               Item.all := Item.all + Atomic_Count (Amount);
            end;
         procedure Atomic_Store (Item : access Atomic_Count; Val : Long) is begin Item.all := Atomic_Count (Val); end;
         function  Atomic_Load  (Item : access Atomic_Count) return Long is (Long (Item.all));
      end;

   function Atomic_Fetch_Add (Item : access Atomic_Count; Amount : Long) return Long is
      Before : Long;
      begin
         Counter_Lock.Atomic_Add (Item, Amount, Before);
         return Before;
      end;

   function Atomic_Load (Item : access Atomic_Count) return Long is (Counter_Lock.Atomic_Load (Item));

   procedure Atomic_Add (Item : access Atomic_Count; Amount : Long) is
      Before : Long;
      begin
         Counter_Lock.Atomic_Add (Item, Amount, Before);
      end;

   procedure Atomic_Store (Item : access Atomic_Count; Val : Long) is begin Counter_Lock.Atomic_Store (Item, Val); end;

   -------------
   -- Network --
   -------------

   package Addresses is
      function IPv4       (First, Second, Third, Fourth : Unsigned_8) return IP_Address;
      function Bytes      (Address : IP_Address)                      return Byte_Array;
      function From_Bytes (Raw : Byte_Array)                          return IP_Address;
      function Is_Any     (Address : IP_Address)                      return Boolean;
      function Unmapped   (Address : IP_Address)                      return IP_Address;
      function Image      (Address : IP_Address)                      return Str;
      procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean);
   end;

   package body Addresses is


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

      function IPv4 (First, Second, Third, Fourth : Unsigned_8) return IP_Address
         is ((Family => Version_4, Raw => (1 => First, 2 => Second, 3 => Third, 4 => Fourth, others => 0)));

      function Bytes (Address : IP_Address) return Byte_Array
         is (if Address.Family = Version_4 then Byte_Array'(Address.Raw (1..4)) else Address.Raw);

      function From_Bytes (Raw : Byte_Array) return IP_Address
         is ((Family => (if Raw'Length = 4 then Version_4 else Version_6),
              Raw    => (for I in Sixteen_Bytes'Range => (if I <= Raw'Length then Raw (Raw'First + I - 1) else 0))));

      function Is_Any (Address : IP_Address) return Boolean is (for all Byte of Address.Raw => Byte = 0);

      function Is_Mapped (Address : IP_Address) return Boolean
         is (Address.Family = Version_6
             and then (for all I in 1..MAPPED_LAST - 2 => Address.Raw (I) = 0)
             and then Address.Raw (MAPPED_LAST - 1..MAPPED_LAST) = (255, 255));

      function Unmapped (Address : IP_Address) return IP_Address
         is (if Is_Mapped (Address) then From_Bytes (Address.Raw (MAPPED_LAST + 1..16)) else Address);

      -------------
      -- Reading --
      -------------

      function Octet (Part : Str) return Natural
         is (if Part'Length not in 1..3
                or else not (for all Symbol of Part => Symbol in '0'..'9')
                or else (Part'Length > 1 and then Part (Part'First) = '0')
             then NO_OCTET
             else Natural'Min (Natural (Value (Part)), NO_OCTET));

      function Hex_Group (Part : Str) return Natural
         is (if Part'Length not in 1..4 or else (for some Symbol of Part => Sparrow.Hex_Value (Symbol) = Sparrow.NOT_HEX)
             then NO_GROUP
             elsif Part'Length = 1 then Sparrow.Hex_Value (Part (Part'First))
             else Hex_Group (Part (Part'First..Part'Last - 1)) * 16 + Sparrow.Hex_Value (Part (Part'Last)));

      function Dot_After (Text : Str; From : Natural) return Natural
         is (if From = 0 or else From >= Text'Last then 0 else Index (Text (From + 1..Text'Last), '.'));

      function Parse_Quad (Text : Str) return Quad
         is (declare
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

      function Added (Into : Run; Group : Natural) return Run
         is (if Into.Count = GROUP_TOTAL then (others => <>)
             else (Valid  => True,
                   Count  => Into.Count + 1,
                   Groups => (for I in Group_Array'Range => (if I = Into.Count + 1 then Unsigned_16 (Group) else Into.Groups (I)))));

      function Quad_Added (Into : Run; Part : Str) return Run
         is (declare
               FOUND : constant Quad := Parse_Quad (Part);
               RAW   : Four_Bytes renames FOUND.Raw;
             begin
               (if not FOUND.Valid or else Into.Count > GROUP_TOTAL - 2 then (others => <>)
                else Added (Added (Into, Natural (RAW (1)) * 256 + Natural (RAW (2))), Natural (RAW (3)) * 256 + Natural (RAW (4)))));

      function Run_Of (Text : Str; Quad_Last : Boolean; Into : Run := EMPTY_RUN) return Run
         is (declare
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

      function Side_Of (Text : Str; Quad_Last : Boolean) return Run
         is (if Text'Length = 0 then EMPTY_RUN else Run_Of (Text, Quad_Last));

      function Parse_Six (Text : Str) return Run
         is (declare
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

      function Six_Address (Found : Run) return IP_Address
         is ((Family => Version_6,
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

      function Group_Image (Value : Unsigned_16) return Str
         is (if Value < 16 then (1 => HEX_DIGITS (Natural (Value) + 1))
             else Group_Image (Value / 16) & HEX_DIGITS (Natural (Value mod 16) + 1));

      -- TODO: BUG-8: a slice passed to a constrained array parameter is not slid, so Quad_Image takes Byte_Array.
      function Quad_Image (Raw : Byte_Array) return Str
         is (Slid (Sparrow.Image (Long (Raw (Raw'First)))     & "." & Sparrow.Image (Long (Raw (Raw'First + 1))) & "."
                   & Sparrow.Image (Long (Raw (Raw'First + 2))) & "." & Sparrow.Image (Long (Raw (Raw'First + 3)))));

      function Zero_Run (Groups : Group_Array; From : Positive) return Natural
         is (if From > GROUP_TOTAL or else Groups (From) /= 0 then 0 else 1 + Zero_Run (Groups, From + 1));

      function Longest_From (Groups : Group_Array; From : Positive) return Positive
         is (if From = GROUP_TOTAL then From
             else (declare
                     LATER : constant Positive := Longest_From (Groups, From + 1);
                   begin
                     (if Zero_Run (Groups, From) >= Zero_Run (Groups, LATER) then From else LATER)));

      function Joined (Groups : Group_Array; First, Last : Natural) return Str
         is (if First > Last then ""
             elsif First = Last then Group_Image (Groups (First))
             else Group_Image (Groups (First)) & ":" & Joined (Groups, First + 1, Last));

      function Six_Image (Groups : Group_Array) return Str
         is (declare
               START  : constant Positive := Longest_From (Groups, 1);
               LENGTH : constant Natural  := Zero_Run (Groups, START);
             begin
               (if LENGTH < 2 then Joined (Groups, 1, GROUP_TOTAL)
                else Joined (Groups, 1, START - 1) & "::" & Joined (Groups, START + LENGTH, GROUP_TOTAL)));

      function Image (Address : IP_Address) return Str
         is (if Address.Family = Version_4 then Quad_Image (Address.Raw (1..4))
             elsif Is_Mapped (Address)      then Slid ("::ffff:" & Quad_Image (Address.Raw (MAPPED_LAST + 1..16)))
             else Six_Image ((for G in Group_Array'Range =>
                                Unsigned_16 (Address.Raw (2 * G - 1)) * 256 + Unsigned_16 (Address.Raw (2 * G)))));
   end;

   function Image (Address : IP_Address) return Str is (Addresses.Image (Address));

   procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean) is
      begin
         Addresses.Parse_Address (Text, Address, Valid);
      end;

   function IPv4       (First, Second, Third, Fourth : Unsigned_8) return IP_Address renames Addresses.IPv4;
   function Bytes      (Address : IP_Address)                      return Byte_Array renames Addresses.Bytes;
   function From_Bytes (Raw : Byte_Array)                          return IP_Address renames Addresses.From_Bytes;
   function Is_Any     (Address : IP_Address)                      return Boolean    renames Addresses.Is_Any;
   function Unmapped   (Address : IP_Address)                      return IP_Address renames Addresses.Unmapped;


   ---------
   -- Tls --
   ---------

   package body Tls is

      use Interfaces.C;

      SSL_FILETYPE_PEM               : constant := 1;
      SSL_VERIFY_NONE                : constant := 0;
      SSL_VERIFY_PEER                : constant := 1;
      SSL_CTRL_MODE                  : constant := 33;
      SSL_CTRL_SET_TLSEXT_HOSTNAME   : constant := 55;
      SSL_CTRL_SET_MIN_PROTO_VERSION : constant := 123;
      SSL_MODE_PARTIAL_WRITE         : constant := 1;
      SSL_MODE_MOVING_WRITE_BUFFER   : constant := 2;
      SSL_OP_IGNORE_UNEXPECTED_EOF   : constant := 2 ** 7;
      TLS1_2_VERSION                 : constant := 16#0303#;
      TLS1_3_VERSION                 : constant := 16#0304#;
      SSL_ERROR_WANT_READ            : constant := 2;
      SSL_ERROR_WANT_WRITE           : constant := 3;
      SSL_ERROR_ZERO_RETURN          : constant := 6;
      SSL_TLSEXT_ERR_OK              : constant := 0;
      SSL_TLSEXT_ERR_NOACK           : constant := 3;
      OPENSSL_NPN_NEGOTIATED         : constant := 1;
      DETAIL_LENGTH                  : constant := 160;
      MAX_FILE_NAME                  : constant := 4096;
      MAX_PROTOCOL                   : constant := 255;
      NEVER_STARTED                  : constant Str := "the TLS session was never started";

      SERVER_PROTOCOLS : aliased constant Str := (char'Val (2), 'h', '2', char'Val (8), 'h', 't', 't', 'p', '/', '1', '.', '1');

      type Alpn_Callback is access function (Session        : System.Address;
                                             Chosen         : access System.Address;
                                             Chosen_Length  : access unsigned_char;
                                             Offered        : System.Address;
                                             Offered_Length : unsigned;
                                             Argument       : System.Address) return int with Convention => C;

      -------------
      -- Imports --
      -------------

      function TLS_Server_Method return System.Address with Import, Convention => C, External_Name => "TLS_server_method";
      function TLS_Client_Method return System.Address with Import, Convention => C, External_Name => "TLS_client_method";
      function ERR_Get_Error     return unsigned_long  with Import, Convention => C, External_Name => "ERR_get_error";

      function SSL_CTX_New                      (Context : System.Address) return System.Address
         with Import, Convention => C, External_Name => "SSL_CTX_new";
      function SSL_CTX_Check_Private_Key        (Context : System.Address) return int
         with Import, Convention => C, External_Name => "SSL_CTX_check_private_key";
      function SSL_CTX_Set_Default_Verify_Paths (Context : System.Address) return int
         with Import, Convention => C, External_Name => "SSL_CTX_set_default_verify_paths";
      function SSL_CTX_Set_Options              (Context : System.Address; Options : Unsigned_64) return Unsigned_64
         with Import, Convention => C, External_Name => "SSL_CTX_set_options";
      function SSL_CTX_Ctrl                     (Context : System.Address; Command : int; Number : long; Pointer : System.Address)
                                                 return long
         with Import, Convention => C, External_Name => "SSL_CTX_ctrl";
      function SSL_CTX_Use_Chain_File           (Context : System.Address; File : Str)                        return int
         with Import, Convention => C, External_Name => "SSL_CTX_use_certificate_chain_file";
      function SSL_CTX_Use_Key_File             (Context : System.Address; File : Str; Kind : int)            return int
         with Import, Convention => C, External_Name => "SSL_CTX_use_PrivateKey_file";
      function SSL_CTX_Load_Verify_Locations    (Context : System.Address; File : Str; Path : System.Address) return int
         with Import, Convention => C, External_Name => "SSL_CTX_load_verify_locations";

      function SSL_New          (Context : System.Address)                                                   return System.Address
         with Import, Convention => C, External_Name => "SSL_new";
      function SSL_Do_Handshake (Session : System.Address)                                                   return int
         with Import, Convention => C, External_Name => "SSL_do_handshake";
      function SSL_Shutdown     (Session : System.Address)                                                   return int
         with Import, Convention => C, External_Name => "SSL_shutdown";
      function SSL_Pending      (Session : System.Address)                                                   return int
         with Import, Convention => C, External_Name => "SSL_pending";
      function SSL_Version      (Session : System.Address)                                                   return int
         with Import, Convention => C, External_Name => "SSL_version";
      function SSL_Set_Fd       (Session : System.Address; Socket : int)                                     return int
         with Import, Convention => C, External_Name => "SSL_set_fd";
      function SSL_Get_Error    (Session : System.Address; Returned : int)                                   return int
         with Import, Convention => C, External_Name => "SSL_get_error";
      -- Deprecated in OpenSSL 4.0, but its replacements (SSL_set1_dnsname, SSL_set1_ipaddr) do not exist in 3.
      function SSL_Set1_Host    (Session : System.Address; Name : Str)                                       return int
         with Import, Convention => C, External_Name => "SSL_set1_host";
      function SSL_Read         (Session : System.Address; Into : System.Address; Count : int)               return int
         with Import, Convention => C, External_Name => "SSL_read";
      function SSL_Write        (Session : System.Address; From : System.Address; Count : int)               return int
         with Import, Convention => C, External_Name => "SSL_write";
      function SSL_Ctrl         (Session : System.Address; Command : int; Number : long; Pointer : System.Address) return long
         with Import, Convention => C, External_Name => "SSL_ctrl";

      function SSL_Select_Next_Proto (Chosen        : access System.Address;
                                      Chosen_Length : access unsigned_char;
                                      Server        : System.Address;
                                      Server_Length : unsigned;
                                      Client        : System.Address;
                                      Client_Length : unsigned) return int
         with Import, Convention => C, External_Name => "SSL_select_next_proto";

      procedure SSL_CTX_Free               (Context : System.Address)
         with Import, Convention => C, External_Name => "SSL_CTX_free";
      procedure SSL_CTX_Set_Verify         (Context : System.Address; Mode : int; Callback : System.Address)
         with Import, Convention => C, External_Name => "SSL_CTX_set_verify";
      procedure SSL_CTX_Set_Alpn_Select_Cb (Context : System.Address; Callback : Alpn_Callback; Argument : System.Address)
         with Import, Convention => C, External_Name => "SSL_CTX_set_alpn_select_cb";
      procedure SSL_Free                   (Session : System.Address)
         with Import, Convention => C, External_Name => "SSL_free";
      procedure SSL_Set_Accept_State       (Session : System.Address)
         with Import, Convention => C, External_Name => "SSL_set_accept_state";
      procedure SSL_Set_Connect_State      (Session : System.Address)
         with Import, Convention => C, External_Name => "SSL_set_connect_state";
      procedure SSL_Get0_Alpn_Selected     (Session : System.Address; Data : in out System.Address; Length : in out unsigned)
         with Import, Convention => C, External_Name => "SSL_get0_alpn_selected";
      procedure ERR_Error_String_N         (Code : unsigned_long; Into : System.Address; Length : size_t)
         with Import, Convention => C, External_Name => "ERR_error_string_n";
      procedure ERR_Clear_Error
         with Import, Convention => C, External_Name => "ERR_clear_error";

      -------------
      -- Helpers --
      -------------

      function Version_Number (Version : Protocol_Version) return long
         is (case Version is
               when Tls_1_2 => TLS1_2_VERSION,
               when Tls_1_3 => TLS1_3_VERSION);

      function Usable (File : Str) return Boolean
         is (File'Length in 1..MAX_FILE_NAME and then (for all Symbol of File => Symbol /= NUL));

      procedure Record_Failure (Text : Str; Into : in out Failure_Text; Length : in out Natural) is
         begin
            Into             := (others => ' ');
            Length           := Natural'Min (Text'Length, Into'Length);
            Into (1..Length) := Text (Text'First..Text'First + Length - 1);
         end;

      procedure Describe (What : Str; Into : in out Failure_Text; Length : in out Natural) is
         CODE   : constant unsigned_long := ERR_Get_Error;
         Detail : aliased Str (1..DETAIL_LENGTH) := (others => NUL);
         begin
            if CODE /= 0 then ERR_Error_String_N (CODE, Detail'Address, Detail'Length); end if;
            ERR_Clear_Error;
            Record_Failure (What & (if CODE = 0 then "" else ": " & From_C (Detail'Address)), Into, Length);
         end;

      function Select_Protocol (Session        : System.Address;
                                Chosen         : access System.Address;
                                Chosen_Length  : access unsigned_char;
                                Offered        : System.Address;
                                Offered_Length : unsigned;
                                Argument       : System.Address) return int with Convention => C
         is (if SSL_Select_Next_Proto (Chosen, Chosen_Length, SERVER_PROTOCOLS'Address, SERVER_PROTOCOLS'Length,
                                       Offered, Offered_Length) = OPENSSL_NPN_NEGOTIATED
             then SSL_TLSEXT_ERR_OK
             else SSL_TLSEXT_ERR_NOACK);

      --------------
      -- Contexts --
      --------------

      function New_Context (This : in out Context; Method : System.Address; Minimum : Protocol_Version) return System.Address is
         HANDLE  : constant System.Address := SSL_CTX_New (Method);
         Ignored : long;
         Options : Unsigned_64;
         begin
            This.Failure_Length := 0;
            if HANDLE = System.Null_Address then
               Describe ("cannot create a TLS context", This.Failure, This.Failure_Length);
               return System.Null_Address;
            elsif SSL_CTX_Ctrl (HANDLE, SSL_CTRL_SET_MIN_PROTO_VERSION, Version_Number (Minimum), System.Null_Address) /= 1 then
               Describe ("cannot set the minimum TLS version", This.Failure, This.Failure_Length);
               SSL_CTX_Free (HANDLE);
               return System.Null_Address;
            end if;
            Ignored := SSL_CTX_Ctrl (HANDLE, SSL_CTRL_MODE, SSL_MODE_PARTIAL_WRITE + SSL_MODE_MOVING_WRITE_BUFFER,
                                     System.Null_Address);
            Options := SSL_CTX_Set_Options (HANDLE, SSL_OP_IGNORE_UNEXPECTED_EOF);
            return HANDLE;
         end;

      procedure Open_Server (This             : in out Context;
                             Certificate_File : Str;
                             Key_File         : Str;
                             Minimum_Version  : Protocol_Version := Tls_1_2;
                             Offer_Http_2     : Boolean          := True) is
         Handle : System.Address;
         begin
            if not Usable (Certificate_File) or else not Usable (Key_File) then
               Describe ("the certificate and key file names are not usable", This.Failure, This.Failure_Length);
               return;
            end if;
            Handle := New_Context (This, TLS_Server_Method, Minimum_Version);
            if Handle = System.Null_Address then return; end if;
            if SSL_CTX_Use_Chain_File (Handle, To_C (Certificate_File)) /= 1 then
               Describe ("cannot load the certificate " & Certificate_File, This.Failure, This.Failure_Length);
            elsif SSL_CTX_Use_Key_File (Handle, To_C (Key_File), SSL_FILETYPE_PEM) /= 1 then
               Describe ("cannot load the private key " & Key_File, This.Failure, This.Failure_Length);
            elsif SSL_CTX_Check_Private_Key (Handle) /= 1 then
               Describe ("the private key does not match the certificate", This.Failure, This.Failure_Length);
            else
               if Offer_Http_2 then SSL_CTX_Set_Alpn_Select_Cb (Handle, Select_Protocol'Access, System.Null_Address); end if;
               This.Handle := Handle;
               return;
            end if;
            SSL_CTX_Free (Handle);
         end;

      procedure Open_Client (This            : in out Context;
                             Verify          : Verification     := Full;
                             Trust_File      : Str              := "";
                             Minimum_Version : Protocol_Version := Tls_1_2) is
         Handle : System.Address;
         begin
            if Trust_File'Length > 0 and then not Usable (Trust_File) then
               Describe ("the trust file name is not usable", This.Failure, This.Failure_Length);
               return;
            end if;
            Handle := New_Context (This, TLS_Client_Method, Minimum_Version);
            if Handle = System.Null_Address then return; end if;
            if Verify = Nothing then
               SSL_CTX_Set_Verify (Handle, SSL_VERIFY_NONE, System.Null_Address);
            else
               SSL_CTX_Set_Verify (Handle, SSL_VERIFY_PEER, System.Null_Address);
               if (if Trust_File'Length = 0 then SSL_CTX_Set_Default_Verify_Paths (Handle)
                  else SSL_CTX_Load_Verify_Locations (Handle, To_C (Trust_File), System.Null_Address)) /= 1
               then
                  Describe ("cannot load the trusted roots", This.Failure, This.Failure_Length);
                  SSL_CTX_Free (Handle);
                  return;
               end if;
            end if;
            This.Verify := Verify;
            This.Handle := Handle;
         end;

      procedure Close (This : in out Context) is
         begin
            if This.Handle /= System.Null_Address then
               SSL_CTX_Free (This.Handle);
               This.Handle := System.Null_Address;
            end if;
         end;

      function Last_Failure (This : Context) return Str is (This.Failure (1..This.Failure_Length));
      function Last_Failure (This : Session) return Str is (This.Failure (1..This.Failure_Length));

      --------------
      -- Sessions --
      --------------

      procedure Start (This : in out Session; Using : Context; Socket : Socket_Handle) is
         HANDLE : constant System.Address := SSL_New (Using.Handle);
         begin
            This.Failure_Length := 0;
            if HANDLE = System.Null_Address then
               Describe ("cannot create a TLS session", This.Failure, This.Failure_Length);
            elsif Socket not in 0..Socket_Handle (int'Last) or else SSL_Set_Fd (HANDLE, int (Socket)) /= 1 then
               Describe ("cannot attach the TLS session to its socket", This.Failure, This.Failure_Length);
               SSL_Free (HANDLE);
            else
               This.Handle := HANDLE;
            end if;
         end;

      procedure Start_Server (This : in out Session; Using : Context; Socket : Socket_Handle) is
         begin
            Start (This, Using, Socket);
            if This.Handle /= System.Null_Address then SSL_Set_Accept_State (This.Handle); end if;
         end;

      procedure Start_Client (This : in out Session; Using : Context; Socket : Socket_Handle; Host_Name : Str) is
         NAMED : constant Boolean := Host_Name'Length > 0 and then (for all Symbol of Host_Name => Symbol /= NUL);
         NAME  : aliased Str      := To_C (if NAMED then Host_Name else "");
         begin
            Start (This, Using, Socket);
            if This.Handle = System.Null_Address then
               return;
            elsif Using.Verify = Full and then (not NAMED or else SSL_Set1_Host (This.Handle, NAME) /= 1) then
               Describe ("no usable host name to verify the certificate against", This.Failure, This.Failure_Length);
               SSL_Free (This.Handle);
               This.Handle := System.Null_Address;
               return;
            end if;
            if NAMED and then SSL_Ctrl (This.Handle, SSL_CTRL_SET_TLSEXT_HOSTNAME, 0, NAME'Address) /= 1 then
               ERR_Clear_Error;
            end if;
            SSL_Set_Connect_State (This.Handle);
         end;

      function Started (This : in out Session) return Boolean is
         begin
            if This.Handle = System.Null_Address then
               Record_Failure (NEVER_STARTED, This.Failure, This.Failure_Length);
               return False;
            end if;
            ERR_Clear_Error;
            return True;
         end;

      procedure Classify (This : in out Session; Returned : int; What : Str; Result : in out Outcome) is
         CODE : constant int := SSL_Get_Error (This.Handle, Returned);
         begin
            case CODE is
               when SSL_ERROR_WANT_READ   => Result := Want_Read;
               when SSL_ERROR_WANT_WRITE  => Result := Want_Write;
               when SSL_ERROR_ZERO_RETURN => Result := Closed;
               when others                =>
                  Describe (What, This.Failure, This.Failure_Length);
                  Result := Failed;
            end case;
            if Result /= Failed then ERR_Clear_Error; end if;
         end;

      procedure Finish (This     : in out Session;
                        Returned : int;
                        Limit    : Natural;
                        What     : Str;
                        Count    : in out Natural;
                        Result   : in out Outcome) is
         begin
            if Returned > 0 and then Natural (Returned) <= Limit then
               Count  := Natural (Returned);
               Result := Done;
            else
               Classify (This, Returned, What, Result);
            end if;
         end;

      procedure Handshake (This : in out Session; Result : in out Outcome) is
         Returned : int;
         begin
            if not Started (This) then
               Result := Failed;
            else
               Returned := SSL_Do_Handshake (This.Handle);
               if Returned = 1 then Result := Done; else Classify (This, Returned, "TLS handshake failed", Result); end if;
            end if;
         end;

      procedure Receive (This : in out Session; Into : in out Str; Count : in out Natural; Result : in out Outcome) is
         begin
            Count := 0;
            if not Started (This) then
               Result := Failed;
            else
               Finish (This, SSL_Read (This.Handle, Into (Into'First)'Address, int (Into'Length)), Into'Length,
                       "TLS read failed", Count, Result);
            end if;
         end;

      procedure Send (This : in out Session; From : Str; Count : in out Natural; Result : in out Outcome) is
         begin
            Count := 0;
            if not Started (This) then
               Result := Failed;
            else
               Finish (This, SSL_Write (This.Handle, From (From'First)'Address, int (From'Length)), From'Length,
                       "TLS write failed", Count, Result);
            end if;
         end;

      procedure Shut_Down (This : in out Session; Result : in out Outcome) is
         Returned : int;
         begin
            if not Started (This) then
               Result := Failed;
            else
               Returned := SSL_Shutdown (This.Handle);
               if Returned >= 0 then Result := Done; else Classify (This, Returned, "TLS shutdown failed", Result); end if;
            end if;
         end;

      procedure Free (This : in out Session) is
         begin
            if This.Handle /= System.Null_Address then
               SSL_Free (This.Handle);
               This.Handle := System.Null_Address;
            end if;
         end;

      function Has_Pending (This : Session) return Boolean
         is (This.Handle /= System.Null_Address and then SSL_Pending (This.Handle) > 0);

      function Negotiated_Version (This : Session) return Protocol_Version
         is (if SSL_Version (This.Handle) >= TLS1_3_VERSION then Tls_1_3 else Tls_1_2);

      function Negotiated_Protocol (This : Session) return Str is
         Data   : System.Address;
         Length : unsigned;
         begin
            SSL_Get0_Alpn_Selected (This.Handle, Data, Length);
            if Data = System.Null_Address or else Length = 0 or else Length > MAX_PROTOCOL then return ""; end if;
            declare
               NAME : Str (1..Natural (Length)) with Import, Address => Data;
            begin
               return NAME;
            end;
         end;

   end;

end;
