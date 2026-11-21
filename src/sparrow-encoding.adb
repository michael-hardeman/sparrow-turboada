with Interfaces; use Interfaces;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Encoding is

   -----------
   -- Slice --
   -----------

   function Slice (Source : Str; Item : Span) return Str is
     (if Length (Item) = 0 then "" else Str'(Source (Item.First .. Item.Last)));

   ----------------
   -- Valid_Utf8 --
   ----------------

   function Valid_Utf8 (Source : Str) return Boolean is
      Next : Natural := 0;   --  offset of the next sequence

      function Byte (Offset : Natural) return Natural is (Char'Pos (Source (Source'First + Offset)));

      --  Whether the byte at Offset exists and is a continuation byte (10xxxxxx).
      function Continues (Offset : Natural) return Boolean is
        (Offset < Source'Length and then Byte (Offset) in 16#80# .. 16#BF#);
   begin
      while Next < Source'Length loop

         declare
            Lead : constant Natural := Byte (Next);
         begin
            case Lead is
               when 16#00# .. 16#7F# =>
                  Next := Next + 1;
               when 16#C2# .. 16#DF# =>
                  if not Continues (Next + 1) then
                     return False;
                  end if;
                  Next := Next + 2;
               when 16#E0# .. 16#EF# =>
                  if not (Continues (Next + 1) and then Continues (Next + 2))
                    or else (Lead = 16#E0# and then Byte (Next + 1) < 16#A0#)   --  overlong
                    or else (Lead = 16#ED# and then Byte (Next + 1) > 16#9F#)   --  surrogate
                  then
                     return False;
                  end if;
                  Next := Next + 3;
               when 16#F0# .. 16#F4# =>
                  if not (Continues (Next + 1) and then Continues (Next + 2) and then Continues (Next + 3))
                    or else (Lead = 16#F0# and then Byte (Next + 1) < 16#90#)   --  overlong
                    or else (Lead = 16#F4# and then Byte (Next + 1) > 16#8F#)   --  above U+10FFFF
                  then
                     return False;
                  end if;
                  Next := Next + 4;
               when others =>
                  return False;
            end case;
         end;
      end loop;

      return True;
   end Valid_Utf8;

   -------------
   -- To_UTF8 --
   -------------

   --  The bare conversion is sound here: the precondition is Valid_Utf8 (Source).
   function To_UTF8 (Source : Str) return Str_UTF8 is (Str_UTF8 (Source));

   --------------
   -- To_Bytes --
   --------------

   function To_Bytes (Source : Str_UTF8) return Str is (Str (Source));

   ------------------
   -- From_Unicode --
   ------------------

   function From_Unicode (Source : Code_Points) return Str_UTF8 is
      Result : Str (1 .. 4 * Source'Length) := (others => ' ');
      Last   : Natural := 0;

      procedure Put (Code : Natural)
      is begin
         Last          := Last + 1;
         Result (Last) := Char'Val (Code);
      end Put;
   begin
      for Index in Source'Range loop
         declare
            Raw   : constant Natural := Source (Index);
            Point : constant Natural :=
              (if Raw in 16#D800# .. 16#DFFF# or else Raw > 16#10_FFFF# then 16#FFFD# else Raw);
         begin
            case Point is
               when 0 .. 16#7F# =>
                  Put (Point);
               when 16#80# .. 16#7FF# =>
                  Put (16#C0# + Point / 64);
                  Put (16#80# + Point mod 64);
               when 16#800# .. 16#FFFF# =>
                  Put (16#E0# + Point / 4096);
                  Put (16#80# + Point / 64 mod 64);
                  Put (16#80# + Point mod 64);
               when others =>
                  Put (16#F0# + Point / 262_144);
                  Put (16#80# + Point / 4096 mod 64);
                  Put (16#80# + Point / 64 mod 64);
                  Put (16#80# + Point mod 64);
            end case;
         end;
      end loop;

      --  Sound: each code point was written as its well-formed UTF-8 sequence.
      return Str_UTF8 (Result (1 .. Last));
   end From_Unicode;

   --------------------
   -- Encode_Latin_1 --
   --------------------

   function Encode_Latin_1 (Source : Str) return Str_UTF8 is
      Result : Str (1 .. 2 * Source'Length) := (others => ' ');
      Last   : Natural := 0;
   begin
      for Index in Source'Range loop
         declare
            Code : constant Natural := Char'Pos (Source (Index));
         begin
            if Code < 16#80# then
               Last          := Last + 1;
               Result (Last) := Source (Index);
            else
               Result (Last + 1) := Char'Val (16#C0# + Code / 64);
               Result (Last + 2) := Char'Val (16#80# + Code mod 64);
               Last              := Last + 2;
            end if;
         end;
      end loop;

      --  Sound: every character was written as ASCII or as a well-formed two-byte sequence.
      return Str_UTF8 (Result (1 .. Last));
   end Encode_Latin_1;

   --------------------
   -- Decode_Latin_1 --
   --------------------

   procedure Decode_Latin_1 (Source : Str_UTF8; Into : in out Str; Last : in out Natural; Valid : in out Boolean) is
      Next : Integer := Source'First;
   begin
      Into  := (others => ' ');
      Last  := Into'First - 1;
      Valid := False;
      if Source'Last = Integer'Last then
         return;   --  no index past the end to step to; no real string ends there
      end if;

      while Next <= Source'Last loop

         if Last >= Into'Last then
            return;
         end if;

         declare
            Lead : constant Natural := Char'Pos (Source (Next));
         begin
            if Lead < 16#80# then
               Last        := Last + 1;
               Into (Last) := Char'Val (Lead);
               Next        := Next + 1;
            elsif Lead in 16#C2# .. 16#C3#
              and then Next < Source'Last
              and then Char'Pos (Source (Next + 1)) in 16#80# .. 16#BF#
            then
               Last        := Last + 1;
               Into (Last) := Char'Val ((Lead - 16#C0#) * 64 + Char'Pos (Source (Next + 1)) - 16#80#);
               Next        := Next + 2;
            else
               return;   --  past U+00FF
            end if;
         end;
      end loop;

      Valid := True;
   end Decode_Latin_1;

   -------------------
   -- Decimal_Image --
   -------------------

   --  Item, indexed from 1.
   function From_One (Item : Str) return Str
   is
      Result : constant Str (1 .. Item'Length) := Item;
   begin
      return Result;
   end From_One;

   function Decimal_Image (Value : Long) return Str is
      Text      : Str (1 .. 20) := (others => '0');
      First     : Positive;
      Magnitude : Unsigned_64 := (if Value < 0 then Unsigned_64 (-(Value + 1)) + 1 else Unsigned_64 (Value));
   begin
      for Count in 1 .. 20 loop   --  2 ** 64 has 20 digits
         First        := Text'Last + 1 - Count;
         Text (First) := Char'Val (Char'Pos ('0') + Natural (Magnitude mod 10));
         Magnitude    := Magnitude / 10;
         exit when Magnitude = 0;
      end loop;

      if Value < 0 then
         if First = 1 then
            First := 2;   --  unreachable: a negative 64-bit value has at most 19 digits
         end if;
         First        := First - 1;
         Text (First) := '-';
      end if;

      return From_One (Text (First .. Text'Last));
   end Decimal_Image;

   -------------------
   -- Parse_Decimal --
   -------------------

   procedure Parse_Decimal (Source : Str; Value : in out Long; Valid : in out Boolean) is
      Negative  : constant Boolean := Source'Length > 1 and then Source (Source'First) = '-';
      First     : constant Integer := (if Negative then Source'First + 1 else Source'First);
      Limit     : constant Unsigned_64 := (if Negative then 2 ** 63 else 2 ** 63 - 1);
      Magnitude : Unsigned_64 := 0;
   begin
      Value := 0;
      Valid := False;
      if First > Source'Last then
         return;
      end if;

      for Index in First .. Source'Last loop
         if Source (Index) not in '0' .. '9' then
            return;
         end if;

         declare
            Digit : constant Unsigned_64 := Char'Pos (Source (Index)) - Char'Pos ('0');
         begin
            if Magnitude > (Limit - Digit) / 10 then
               return;   --  overflow
            end if;
            Magnitude := Magnitude * 10 + Digit;
         end;
      end loop;

      if Negative then
         Value := (if Magnitude = 2 ** 63 then Long'First else -Long (Magnitude));
      else
         Value := Long (Magnitude);
      end if;
      Valid := True;
   end Parse_Decimal;

   -------------------------
   -- Equal_Ignoring_Case --
   -------------------------

   function Equal_Ignoring_Case (Left, Right : Str) return Boolean is

      function Lower (Symbol : Char) return Char is
        (if Symbol in 'A' .. 'Z' then Char'Val (Char'Pos (Symbol) + 32) else Symbol);
   begin
      if Left'Length /= Right'Length then
         return False;
      end if;

      for Offset in 0 .. Left'Length - 1 loop
         if Lower (Left (Left'First + Offset)) /= Lower (Right (Right'First + Offset)) then
            return False;
         end if;
      end loop;

      return True;
   end Equal_Ignoring_Case;

   --------------------
   -- Percent_Decode --
   --------------------

   procedure Percent_Decode
     (Source        : Str;
      Into          : in out Str;
      Last          : in out Natural;
      Valid         : in out Boolean;
      Plus_Is_Space : Boolean := False)
   is
      Next : Integer := Source'First;

      function Hex (Symbol : Char) return Integer is
        (case Symbol is
            when '0' .. '9' => Char'Pos (Symbol) - Char'Pos ('0'),
            when 'a' .. 'f' => Char'Pos (Symbol) - Char'Pos ('a') + 10,
            when 'A' .. 'F' => Char'Pos (Symbol) - Char'Pos ('A') + 10,
            when others     => -1);
   begin
      Into  := (others => ' ');
      Last  := Into'First - 1;
      Valid := False;
      if Source'Last = Integer'Last then
         return;   --  no index past the end to step to; no real string ends there
      end if;

      while Next <= Source'Last loop

         if Last >= Into'Last then
            return;   --  Into is too short
         end if;

         Last := Last + 1;
         if Source (Next) = '%' then
            if Next > Source'Last - 2 or else Hex (Source (Next + 1)) < 0 or else Hex (Source (Next + 2)) < 0 then
               return;
            end if;
            Into (Last) := Char'Val (Hex (Source (Next + 1)) * 16 + Hex (Source (Next + 2)));
            Next        := Next + 3;
         else
            Into (Last) := (if Plus_Is_Space and then Source (Next) = '+' then ' ' else Source (Next));
            Next        := Next + 1;
         end if;
      end loop;

      Valid := True;
   end Percent_Decode;

   -----------------
   -- Query_Value --
   -----------------

   function Query_Value (Query : Str; Name : Str) return Span is
      Start : Integer := Query'First;   --  of the pair being looked at
   begin
      if Query'Last = Integer'Last then
         return Empty;
      end if;

      while Start <= Query'Last loop

         declare
            Stop   : Integer := Start;   --  the '&' ending the pair, or one past the end
            Equals : Integer := 0;       --  the pair's first '=', 0 when it has none
         begin
            while Stop <= Query'Last and then Query (Stop) /= '&' loop
               if Equals = 0 and then Query (Stop) = '=' then
                  Equals := Stop;
               end if;
               Stop := Stop + 1;
            end loop;

            if Equals = 0 then
               if Stop > Start and then Query (Start .. Stop - 1) = Name then
                  return (First => Start, Last => Start - 1);   --  present, without a value
               end if;
            elsif Query (Start .. Equals - 1) = Name then
               return (First => Equals + 1, Last => Stop - 1);
            end if;

            exit when Stop > Query'Last;
            Start := Stop + 1;
         end;
      end loop;

      return Empty;
   end Query_Value;

end Sparrow.Encoding;
