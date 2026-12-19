with Ada.Containers.Hashed_Maps;
with Unchecked_Conversion;
with Unchecked_Deallocation;
with Interfaces;
with System;
with Sparrow.Crypto;
with Sparrow.Telemetry;

package body Sparrow.Http is

   use Interfaces;

   -----------------
   -- Compression --
   -----------------

   -- Deflate (RFC 1951) and its gzip framing (RFC 1952), for compressed responses.
   package body Deflate is

      MIN_MATCH    : constant := 3;
      MAX_MATCH    : constant := 258;
      MAX_CHAIN    : constant := 8;
      NICE_LENGTH  : constant := 64;
      LAZY_LIMIT   : constant := 16;
      MAX_ALPHABET : constant := 320;
      MAX_STORED   : constant := 65_535;
      FAR_STEP     : constant := 128;
      NEAR_LIMIT   : constant := 256;
      LITLEN_BITS  : constant := 15;
      LENGTHS_BITS : constant := 7;
      HASH_FACTOR  : constant := 2_654_435_761;

      subtype Code_Length        is Natural range 0..15;
      subtype Litlen_Symbol      is Natural range 0..285;
      subtype Distance_Symbol    is Natural range 0..29;
      subtype Length_Symbol      is Natural range 0..28;
      subtype Code_Length_Symbol is Natural range 0..18;
      subtype Match_Length       is Natural range MIN_MATCH..MAX_MATCH;
      subtype Match_Distance     is Natural range 1..WINDOW_SIZE;
      subtype Hash_Width         is Natural range 8..HASH_BITS;

      type Count_Array         is array (Natural range <>) of Unsigned_32;
      type Length_Array        is array (Natural range <>) of Code_Length;
      type Code_Array          is array (Natural range <>) of Unsigned_32;
      type Length_Code_Table   is array (Match_Length) of Length_Symbol;
      type Distance_Code_Table is array (0..255) of Distance_Symbol;
      type Block_Kind          is (Stored, Fixed, Dynamic);

      type Writer is record
            Bits  : Unsigned_64          := 0;
            Count : Natural range 0..7   := 0;
            Next  : Positive             := 1;
            Full  : Boolean              := False;
         end record;

      END_OF_BLOCK : constant Litlen_Symbol := 256;

      ------------
      -- Tables --
      ------------

      LENGTH_BASE : constant array (Length_Symbol) of Match_Length :=
         (3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258);

      LENGTH_EXTRA : constant array (Length_Symbol) of Natural range 0..5 :=
         (0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0);

      DISTANCE_BASE : constant array (Distance_Symbol) of Match_Distance :=
         (1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193,
          12289, 16385, 24577);

      DISTANCE_EXTRA : constant array (Distance_Symbol) of Natural range 0..13 :=
         (0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13);

      CODE_LENGTH_ORDER : constant array (Code_Length_Symbol) of Code_Length_Symbol :=
         (16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15);

      function Make_Length_Codes return Length_Code_Table is
         Result : Length_Code_Table := (others => 0);
         begin
            for Length in Match_Length loop
               for Symbol in Length_Symbol loop
                  if LENGTH_BASE (Symbol) <= Length then Result (Length) := Symbol; end if;
               end loop;
            end loop;
            return Result;
         end;

      function Symbol_Of_Distance (Distance : Match_Distance) return Distance_Symbol is
         Result : Distance_Symbol := 0;
         begin
            for Symbol in Distance_Symbol loop
               if DISTANCE_BASE (Symbol) <= Distance then Result := Symbol; end if;
            end loop;
            return Result;
         end;

      function Make_Distance_Codes (Step : Positive) return Distance_Code_Table is
         Result : Distance_Code_Table;
         begin
            for I in Result'Range loop Result (I) := Symbol_Of_Distance (I * Step + 1); end loop;
            return Result;
         end;

      LENGTH_CODE : constant Length_Code_Table   := Make_Length_Codes;
      NEAR_CODE   : constant Distance_Code_Table := Make_Distance_Codes (1);
      FAR_CODE    : constant Distance_Code_Table := Make_Distance_Codes (FAR_STEP);

      function Distance_Code (Distance : Match_Distance) return Distance_Symbol
         is (if Distance <= NEAR_LIMIT then NEAR_CODE (Distance - 1) else FAR_CODE ((Distance - 1) / FAR_STEP));

      function Match_Of (Length : Unsigned_16) return Match_Length
         is (Natural'Max (MIN_MATCH, Natural'Min (Natural (Length), MAX_MATCH)));

      function Distance_Of (Value : Unsigned_16) return Match_Distance
         is (Natural'Max (1, Natural'Min (Natural (Value), WINDOW_SIZE)));

      -------------------
      -- Huffman Codes --
      -------------------

      function Reversed (Code : Unsigned_32; Width : Code_Length) return Unsigned_32 is
         Rest   : Unsigned_32 := Code;
         Result : Unsigned_32 := 0;
         begin
            for Bit in 1..Width loop
               Result := Shift_Left (Result, 1) or (Rest and 1);
               Rest   := Shift_Right (Rest, 1);
            end loop;
            return Result;
         end;

      procedure Make_Codes (Lengths : Length_Array; Codes : in out Code_Array) is
         Count : array (Code_Length) of Unsigned_32 := (others => 0);
         Next  : array (Code_Length) of Unsigned_32 := (others => 0);
         Code  : Unsigned_32                        := 0;
         begin
            Codes := (others => 0);
            for Length of Lengths loop Count (Length) := Count (Length) + 1; end loop;
            Count (0) := 0;
            for Bits in 1..Code_Length'Last loop
               Code        := Shift_Left (Code + Count (Bits - 1), 1);
               Next (Bits) := Code;
            end loop;
            for Symbol in Lengths'Range loop
               if Lengths (Symbol) > 0 then
                  Codes (Symbol)          := Reversed (Next (Lengths (Symbol)), Lengths (Symbol));
                  Next (Lengths (Symbol)) := Next (Lengths (Symbol)) + 1;
               end if;
            end loop;
         end;

      procedure Build_Lengths (Frequency : Count_Array; Limit : Code_Length; Lengths : in out Length_Array) is
         subtype Node is Positive range 1..2 * MAX_ALPHABET;
         Weights : array (Node) of Unsigned_64                  := (others => 0);
         Parent  : array (Node) of Node                         := (others => 1);
         Depth   : array (Node) of Natural range 0..2 * MAX_ALPHABET := (others => 0);
         Sorted  : array (1..MAX_ALPHABET) of Natural           := (others => 0);
         Counts  : array (Code_Length) of Unsigned_32           := (others => 0);
         Used    : Natural range 0..MAX_ALPHABET                := 0;
         Wanted  : Count_Array                                  := Frequency;
         Extra   : Natural                                      := 0;
         Total   : Unsigned_64                                  := 0;
         Next    : Natural;
         begin
            Lengths := (others => 0);
            for Symbol in Wanted'Range loop
               if Wanted (Symbol) > 0 then Extra := Extra + (if Extra < 2 then 1 else 0); end if;
            end loop;
            for Symbol in Wanted'Range loop
               exit when Extra >= 2;
               if Wanted (Symbol) = 0 then
                  Wanted (Symbol) := 1;
                  Extra           := Extra + 1;
               end if;
            end loop;
            for Symbol in Wanted'Range loop
               if Wanted (Symbol) > 0 and then Used < MAX_ALPHABET then
                  declare
                     Place : Positive := Used + 1;
                  begin
                     while Place > 1 and then Wanted (Sorted (Place - 1)) > Wanted (Symbol) loop
                        Sorted (Place) := Sorted (Place - 1);
                        Place          := Place - 1;
                     end loop;
                     Sorted (Place) := Symbol;
                     Used           := Used + 1;
                  end;
               end if;
            end loop;
            if Used < 2 then return; end if;
            for Leaf in 1..Used loop Weights (Leaf) := Unsigned_64 (Wanted (Sorted (Leaf))); end loop;
            declare
               Leaf  : Positive := 1;
               Inner : Positive := Used + 1;
               Child : Node;
            begin
               for Made in Used + 1..2 * Used - 1 loop
                  for Pick in 1..2 loop
                     if Leaf <= Used and then (Inner >= Made or else Weights (Leaf) <= Weights (Inner)) then
                        Child := Leaf;
                        Leaf  := Leaf + 1;
                     elsif Inner < Made then
                        Child := Inner;
                        Inner := Inner + 1;
                     else
                        return;
                     end if;
                     Parent (Child) := Made;
                     Weights (Made) := Weights (Made) + Weights (Child);
                  end loop;
               end loop;
            end;
            Depth (2 * Used - 1) := 0;
            for Item in reverse 1..2 * Used - 2 loop
               Depth (Item) := Natural'Min (Depth (Parent (Item)), 2 * MAX_ALPHABET - 1) + 1;
            end loop;
            for Leaf in 1..Used loop
               Counts (Natural'Min (Depth (Leaf), Limit)) := Counts (Natural'Min (Depth (Leaf), Limit)) + 1;
            end loop;
            for Length in 1..Limit loop Total := Total + Shift_Left (Unsigned_64 (Counts (Length)), Limit - Length); end loop;
            for Round in 1..2 * MAX_ALPHABET loop
               exit when Total <= Shift_Left (1, Limit) or else Counts (Limit) = 0;
               Counts (Limit) := Counts (Limit) - 1;
               for Length in reverse 1..Limit - 1 loop
                  if Counts (Length) > 0 then
                     Counts (Length)     := Counts (Length) - 1;
                     Counts (Length + 1) := Counts (Length + 1) + 2;
                     exit;
                  end if;
               end loop;
               Total := Total - 1;
            end loop;
            Next := Used;
            for Length in 1..Limit loop
               for Times in 1..Counts (Length) loop
                  exit when Next = 0;
                  Lengths (Sorted (Next)) := Length;
                  Next                    := Next - 1;
               end loop;
            end loop;
         end;

      function Codes_Of (Lengths : Length_Array) return Code_Array is
         Result : Code_Array (Lengths'Range);
         begin
            Make_Codes (Lengths, Result);
            return Result;
         end;

      FIXED_LITLEN_LENGTH : constant Length_Array (0..287) :=
         (for Symbol in 0..287 => (if Symbol <= 143 then 8 elsif Symbol <= 255 then 9 elsif Symbol <= 279 then 7 else 8));

      FIXED_DISTANCE_LENGTH : constant Length_Array (Distance_Symbol) := (others => 5);
      FIXED_LITLEN_CODE     : constant Code_Array (0..287)            := Codes_Of (FIXED_LITLEN_LENGTH);
      FIXED_DISTANCE_CODE   : constant Code_Array (Distance_Symbol)   := Codes_Of (FIXED_DISTANCE_LENGTH);

      ----------------
      -- Bit Stream --
      ----------------

      procedure Put (Into : in out Writer; Output : in out Str; Value : Unsigned_32; Width : Natural) is
         Pending : Natural := Into.Count + Width;
         begin
            Into.Bits := Into.Bits or Shift_Left (Unsigned_64 (Value), Into.Count);
            while Pending >= 8 loop
               if Into.Next <= Output'Last then
                  Output (Into.Next) := Char'Val (Into.Bits and 16#FF#);
                  Into.Next          := Into.Next + 1;
               else
                  Into.Full := True;
               end if;
               Into.Bits := Shift_Right (Into.Bits, 8);
               Pending   := Pending - 8;
            end loop;
            Into.Count := Pending;
         end;

      procedure Align (Into : in out Writer; Output : in out Str) is
         begin
            if Into.Count > 0 then Put (Into, Output, 0, 8 - Into.Count); end if;
         end;

      procedure Put_Header (Into : in out Writer; Output : in out Str; Final : Boolean; Kind : Block_Kind) is
         begin
            Put (Into, Output, (if Final then 1 else 0), 1);
            Put (Into, Output, Block_Kind'Pos (Kind), 2);
         end;

      ------------
      -- Blocks --
      ------------

      procedure Put_Stored (Into : in out Writer; Output : in out Str; Data : Str; Final : Boolean) is
         Start : Positive := Data'First;
         begin
            loop
               declare
                  SIZE : constant Natural := Natural'Min (Data'Last - Start + 1, MAX_STORED);
                  LAST : constant Boolean := SIZE = Data'Last - Start + 1;
               begin
                  Put_Header (Into, Output, Final and then LAST, Stored);
                  Align (Into, Output);
                  Put (Into, Output, Unsigned_32 (SIZE), 16);
                  Put (Into, Output, Unsigned_32 (SIZE) xor 16#FFFF#, 16);
                  for I in Start..Start + SIZE - 1 loop
                     exit when Into.Full;
                     Put (Into, Output, Char'Pos (Data (I)), 8);
                  end loop;
                  exit when LAST or else Into.Full;
                  Start := Start + SIZE;
               end;
            end loop;
         end;

      procedure Put_Block (Work : State; Count : Natural; Data : Str; Final : Boolean; Into : in out Writer; Output : in out Str) is
         MAX_RUNS : constant := 286 + 30;
         Litlen_Count     : Count_Array (Litlen_Symbol)           := (others => 0);
         Distance_Count   : Count_Array (Distance_Symbol)         := (others => 0);
         Lengths_Count    : Count_Array (Code_Length_Symbol)      := (others => 0);
         Run_Symbol       : array (1..MAX_RUNS) of Code_Length_Symbol := (others => 0);
         Run_Extra        : array (1..MAX_RUNS) of Unsigned_32    := (others => 0);
         Runs             : Natural range 0..MAX_RUNS             := 0;
         Litlen_Total     : Positive range 257..286               := 286;
         Distance_Total   : Positive range 1..30                  := 30;
         Order_Total      : Positive range 4..19                  := 19;
         Litlen_Length    : Length_Array (Litlen_Symbol);
         Distance_Length  : Length_Array (Distance_Symbol);
         Lengths_Length   : Length_Array (Code_Length_Symbol);
         Litlen_Code      : Code_Array (Litlen_Symbol);
         Distance_Code_Of : Code_Array (Distance_Symbol);
         Lengths_Code     : Code_Array (Code_Length_Symbol);
         Kind             : Block_Kind;

         function Data_Cost (Litlens : Length_Array; Distances : Length_Array) return Unsigned_64 is
            Result : Unsigned_64 := 0;
            begin
               for Symbol in Litlen_Symbol loop
                  Result := Result + Unsigned_64 (Litlen_Count (Symbol)) * Unsigned_64 (Litlens (Symbol));
               end loop;
               for Symbol in Length_Symbol loop
                  Result := Result + Unsigned_64 (Litlen_Count (257 + Symbol)) * Unsigned_64 (LENGTH_EXTRA (Symbol));
               end loop;
               for Symbol in Distance_Symbol loop
                  Result := Result
                            + Unsigned_64 (Distance_Count (Symbol)) * Unsigned_64 (Distances (Symbol) + DISTANCE_EXTRA (Symbol));
               end loop;
               return Result;
            end;

         procedure Add_Run (Symbol : Code_Length_Symbol; Extra : Unsigned_32) is
            begin
               if Runs < MAX_RUNS then
                  Runs                   := Runs + 1;
                  Run_Symbol (Runs)      := Symbol;
                  Run_Extra (Runs)       := Extra;
                  Lengths_Count (Symbol) := Lengths_Count (Symbol) + 1;
               end if;
            end;

         procedure Put_Symbols (Litlens         : Code_Array;
                                Litlen_Widths   : Length_Array;
                                Distances       : Code_Array;
                                Distance_Widths : Length_Array) is
            begin
               for I in 1..Count loop
                  exit when Into.Full;
                  if Work.Lengths (I) = 0 then
                     declare
                        BYTE : constant Natural := Natural (Work.Values (I) and 16#FF#);
                     begin
                        Put (Into, Output, Litlens (BYTE), Litlen_Widths (BYTE));
                     end;
                  else
                     declare
                        MATCH    : constant Match_Length    := Match_Of (Work.Lengths (I));
                        SYMBOL   : constant Length_Symbol   := LENGTH_CODE (MATCH);
                        DISTANCE : constant Match_Distance  := Distance_Of (Work.Values (I));
                        FAR      : constant Distance_Symbol := Distance_Code (DISTANCE);
                     begin
                        Put (Into, Output, Litlens (257 + SYMBOL), Litlen_Widths (257 + SYMBOL));
                        Put (Into, Output, Unsigned_32 (MATCH) - Unsigned_32 (LENGTH_BASE (SYMBOL)), LENGTH_EXTRA (SYMBOL));
                        Put (Into, Output, Distances (FAR), Distance_Widths (FAR));
                        Put (Into, Output, Unsigned_32 (DISTANCE) - Unsigned_32 (DISTANCE_BASE (FAR)), DISTANCE_EXTRA (FAR));
                     end;
                  end if;
               end loop;
               Put (Into, Output, Litlens (END_OF_BLOCK), Litlen_Widths (END_OF_BLOCK));
            end;

         begin
            for I in 1..Count loop
               if Work.Lengths (I) = 0 then
                  Litlen_Count (Natural (Work.Values (I) and 16#FF#)) := Litlen_Count (Natural (Work.Values (I) and 16#FF#)) + 1;
               else
                  declare
                     SYMBOL : constant Litlen_Symbol   := 257 + LENGTH_CODE (Match_Of (Work.Lengths (I)));
                     FAR    : constant Distance_Symbol := Distance_Code (Distance_Of (Work.Values (I)));
                  begin
                     Litlen_Count (SYMBOL) := Litlen_Count (SYMBOL) + 1;
                     Distance_Count (FAR)  := Distance_Count (FAR) + 1;
                  end;
               end if;
            end loop;
            Litlen_Count (END_OF_BLOCK) := 1;
            Build_Lengths (Litlen_Count, LITLEN_BITS, Litlen_Length);
            Build_Lengths (Distance_Count, LITLEN_BITS, Distance_Length);
            while Litlen_Total > 257 and then Litlen_Length (Litlen_Total - 1) = 0 loop Litlen_Total := Litlen_Total - 1; end loop;
            while Distance_Total > 1 and then Distance_Length (Distance_Total - 1) = 0 loop
               Distance_Total := Distance_Total - 1;
            end loop;
            declare
               TOTAL : constant Positive := Litlen_Total + Distance_Total;
               function Length_At (I : Natural) return Code_Length
                  is (if I < Litlen_Total then Litlen_Length (I)
                      elsif I - Litlen_Total in Distance_Symbol then Distance_Length (I - Litlen_Total)
                      else 0);
               Index : Natural := 0;
            begin
               while Index < TOTAL loop
                  declare
                     LENGTH : constant Code_Length := Length_At (Index);
                     Run    : Positive             := 1;
                  begin
                     while Index + Run < TOTAL
                        and then Length_At (Index + Run) = LENGTH
                        and then Run < (if LENGTH = 0 then 138 else 7)
                     loop
                        Run := Run + 1;
                     end loop;
                     if LENGTH = 0 and then Run >= 11 then
                        Add_Run (18, Unsigned_32 (Run - 11));
                     elsif LENGTH = 0 and then Run >= 3 then
                        Add_Run (17, Unsigned_32 (Run - 3));
                     elsif LENGTH /= 0 and then Run >= 4 then
                        Add_Run (LENGTH, 0);
                        Add_Run (16, Unsigned_32 (Run - 4));
                     else
                        for Times in 1..Run loop Add_Run (LENGTH, 0); end loop;
                     end if;
                     Index := Index + Run;
                  end;
               end loop;
            end;
            Build_Lengths (Lengths_Count, LENGTHS_BITS, Lengths_Length);
            while Order_Total > 4 and then Lengths_Length (CODE_LENGTH_ORDER (Order_Total - 1)) = 0 loop
               Order_Total := Order_Total - 1;
            end loop;
            declare
               FIXED_COST   : constant Unsigned_64 := 3 + Data_Cost (FIXED_LITLEN_LENGTH, FIXED_DISTANCE_LENGTH);
               STORED_COST  : constant Unsigned_64 :=
                  (Unsigned_64 (Data'Length) / MAX_STORED + 1) * 48 + 8 * Unsigned_64 (Data'Length);
               Dynamic_Cost : Unsigned_64          := 3 + 14 + 3 * Unsigned_64 (Order_Total)
                                                      + Data_Cost (Litlen_Length, Distance_Length)
                                                      + 2 * Unsigned_64 (Lengths_Count (16))
                                                      + 3 * Unsigned_64 (Lengths_Count (17))
                                                      + 7 * Unsigned_64 (Lengths_Count (18));
            begin
               for Symbol in Code_Length_Symbol loop
                  Dynamic_Cost := Dynamic_Cost + Unsigned_64 (Lengths_Count (Symbol)) * Unsigned_64 (Lengths_Length (Symbol));
               end loop;
               Kind := (if STORED_COST < FIXED_COST and then STORED_COST < Dynamic_Cost then Stored
                        elsif FIXED_COST <= Dynamic_Cost then Fixed
                        else Dynamic);
            end;
            case Kind is
               when Stored =>
                  Put_Stored (Into, Output, Data, Final);
               when Fixed =>
                  Put_Header (Into, Output, Final, Fixed);
                  Put_Symbols (FIXED_LITLEN_CODE, FIXED_LITLEN_LENGTH, FIXED_DISTANCE_CODE, FIXED_DISTANCE_LENGTH);
               when Dynamic =>
                  Make_Codes (Litlen_Length, Litlen_Code);
                  Make_Codes (Distance_Length, Distance_Code_Of);
                  Make_Codes (Lengths_Length, Lengths_Code);
                  Put_Header (Into, Output, Final, Dynamic);
                  Put (Into, Output, Unsigned_32 (Litlen_Total - 257), 5);
                  Put (Into, Output, Unsigned_32 (Distance_Total - 1), 5);
                  Put (Into, Output, Unsigned_32 (Order_Total - 4), 4);
                  for I in 0..Order_Total - 1 loop Put (Into, Output, Unsigned_32 (Lengths_Length (CODE_LENGTH_ORDER (I))), 3); end loop;
                  for I in 1..Runs loop
                     Put (Into, Output, Lengths_Code (Run_Symbol (I)), Lengths_Length (Run_Symbol (I)));
                     case Run_Symbol (I) is
                        when 16     => Put (Into, Output, Run_Extra (I) and 3, 2);
                        when 17     => Put (Into, Output, Run_Extra (I) and 7, 3);
                        when 18     => Put (Into, Output, Run_Extra (I) and 127, 7);
                        when others => null;
                     end case;
                  end loop;
                  Put_Symbols (Litlen_Code, Litlen_Length, Distance_Code_Of, Distance_Length);
            end case;
         end;

      --------------
      -- Matching --
      --------------

      function Hash_At (Input : Str; Position : Positive; Width : Hash_Width) return Hash_Index is
         VALUE : constant Unsigned_32 := Unsigned_32 (Char'Pos (Input (Position)))
                                         or Shift_Left (Unsigned_32 (Char'Pos (Input (Position + 1))), 8)
                                         or Shift_Left (Unsigned_32 (Char'Pos (Input (Position + 2))), 16);
         begin
            return Hash_Index (Shift_Right (VALUE * HASH_FACTOR, 32 - Width));
         end;

      function Offset_Of (Input : Str; Position : Positive) return Unsigned_32 is (Unsigned_32 (Position - Input'First + 1));

      procedure Insert (Work : in out State; Input : Str; Position : Positive; Hash : Hash_Index) is
         OFFSET : constant Unsigned_32 := Offset_Of (Input, Position);
         LATEST : constant Unsigned_32 := Work.Head (Hash);
         begin
            Work.Chain (Window_Index ((OFFSET - 1) mod WINDOW_SIZE)) :=
               (if LATEST /= 0 and then LATEST < OFFSET and then OFFSET - LATEST <= WINDOW_SIZE - 1
                then Unsigned_16 (OFFSET - LATEST)
                else 0);
            Work.Head (Hash) := OFFSET;
         end;

      procedure Find (Work     : State;
                      Input    : Str;
                      Position : Positive;
                      Hash     : Hash_Index;
                      Length   : in out Natural;
                      Distance : in out Natural) is
         ROOM      : constant Natural     := Natural'Min (MAX_MATCH, Input'Last - Position + 1);
         OFFSET    : constant Unsigned_32 := Offset_Of (Input, Position);
         Candidate : Unsigned_32          := Work.Head (Hash);
         Best      : Natural              := MIN_MATCH - 1;
         begin
            Length   := 0;
            Distance := 0;
            for Tries in 1..MAX_CHAIN loop
               exit when Candidate = 0 or else Candidate >= OFFSET or else OFFSET - Candidate >= WINDOW_SIZE or else Best >= ROOM;
               declare
                  START : constant Positive := Input'First + Natural (Candidate) - 1;
                  Run   : Natural           := 0;
               begin
                  if Input (START + Best) = Input (Position + Best) then
                     while Run < ROOM and then Input (START + Run) = Input (Position + Run) loop Run := Run + 1; end loop;
                     if Run > Best then
                        Best     := Run;
                        Length   := Run;
                        Distance := Position - START;
                        exit when Run >= NICE_LENGTH;
                     end if;
                  end if;
               end;
               declare
                  STEP : constant Unsigned_16 := Work.Chain (Window_Index ((Candidate - 1) mod WINDOW_SIZE));
               begin
                  exit when STEP = 0 or else Unsigned_32 (STEP) >= Candidate;
                  Candidate := Candidate - Unsigned_32 (STEP);
               end;
            end loop;
         end;

      --------------
      -- Compress --
      --------------

      procedure Compress (Work : in out State; Input : Str; Output : in out Str; Last : in out Natural; Fits : in out Boolean) is
         TOP : constant array (Hash_Width) of Hash_Index :=
            (8 => 255, 9 => 511, 10 => 1023, 11 => 2047, 12 => 4095, 13 => 8191, 14 => 16383, 15 => 32767);
         Into          : Writer                          := (Bits => 0, Count => 0, Next => Output'First, Full => False);
         Count         : Natural range 0..BLOCK_SYMBOLS := 0;
         Block_Start   : Positive                        := Input'First;
         Position      : Positive                        := Input'First;
         Pending       : Boolean                         := False;
         Held_Length   : Natural                         := 0;
         Held_Distance : Natural                         := 0;
         Width         : Hash_Width                      := Hash_Width'First;

         procedure Flush (Next : Positive; Final : Boolean) with Inline is
            begin
               Put_Block (Work, Count, Input (Block_Start..Next - 1), Final, Into, Output);
               Count       := 0;
               Block_Start := Next;
            end;

         procedure Add (Length : Natural; Value : Natural; Next : Positive) with Inline is
            begin
               Count                := Count + 1;
               Work.Lengths (Count) := Unsigned_16 (Length);
               Work.Values (Count)  := Unsigned_16 (Value);
               if Count = BLOCK_SYMBOLS then Flush (Next, Final => False); end if;
            end;

         begin
            while Width < HASH_BITS and then 2 ** Width < Input'Length loop Width := Width + 1; end loop;
            Work.Head (0..TOP (Width)) := (others => 0);
            while Position <= Input'Last loop
               exit when Into.Full;
               declare
                  Length   : Natural := 0;
                  Distance : Natural := 0;
               begin
                  if Input'Length >= 3 and then Position <= Input'Last - 2 then
                     declare
                        HASH : constant Hash_Index := Hash_At (Input, Position, Width);
                     begin
                        if not Pending or else Held_Length < LAZY_LIMIT then Find (Work, Input, Position, HASH, Length, Distance); end if;
                        Insert (Work, Input, Position, HASH);
                     end;
                  end if;
                  if Pending and then Held_Length > 0 and then Length <= Held_Length then
                     Add (Held_Length, Held_Distance, Position - 1 + Held_Length);
                     for Covered in Position + 1..Position - 2 + Held_Length loop
                        if Input'Length >= 3 and then Covered <= Input'Last - 2 then
                           Insert (Work, Input, Covered, Hash_At (Input, Covered, Width));
                        end if;
                     end loop;
                     Position    := Position - 1 + Held_Length;
                     Pending     := False;
                     Held_Length := 0;
                  else
                     if Pending then Add (0, Char'Pos (Input (Position - 1)), Position); end if;
                     Pending       := True;
                     Held_Length   := Length;
                     Held_Distance := Distance;
                     Position      := Position + 1;
                  end if;
               end;
            end loop;
            if not Into.Full then
               if Pending and then Held_Length > 0 then
                  Add (Held_Length, Held_Distance, Input'Last + 1);
               elsif Pending then
                  Add (0, Char'Pos (Input (Input'Last)), Input'Last + 1);
               end if;
               Flush (Input'Last + 1, Final => True);
               Align (Into, Output);
            end if;
            Fits := not Into.Full;
            Last := Into.Next - 1;
         end;

   end;

   package body Gzip is

      POLYNOMIAL   : constant Unsigned_32 := 16#EDB8_8320#;
      HEAD_LENGTH  : constant             := 10;
      TRAILER      : constant             := 8;
      PAD_SYMBOL   : constant Char        := 'x';
      FNAME        : constant             := 8;
      UNKNOWN_OS   : constant             := 255;
      DEFLATED     : constant             := 8;

      type Crc_Table is array (Unsigned_8) of Unsigned_32;

      function Crc_Bits (Value : Unsigned_32; Count : Natural := 8) return Unsigned_32
         is (if Count = 0 then Value
             else Crc_Bits ((if (Value and 1) = 1 then Shift_Right (Value, 1) xor POLYNOMIAL else Shift_Right (Value, 1)), Count - 1));

      TABLE : constant Crc_Table := (for Byte in Unsigned_8 => Crc_Bits (Unsigned_32 (Byte)));

      function Crc_32 (Data : Str; Previous : Unsigned_32 := 0) return Unsigned_32 is
         Value : Unsigned_32 := not Previous;
         begin
            for Item of Data loop
               Value := TABLE (Unsigned_8 (Value and 16#FF#) xor Unsigned_8 (Char'Pos (Item))) xor Shift_Right (Value, 8);
            end loop;
            return not Value;
         end;

      function Little_Endian (Value : Unsigned_32) return Str
         is (Str'(for I in 1..4 => Char'Val (Shift_Right (Value, 8 * (I - 1)) and 16#FF#)));

      function Header (Padding : Natural) return Str
         is (Str'(Char'Val (16#1F#), Char'Val (16#8B#), Char'Val (DEFLATED), Char'Val (if Padding > 0 then FNAME else 0),
                  NUL, NUL, NUL, NUL, NUL, Char'Val (UNKNOWN_OS))
             & (if Padding > 0 then Str'(1..Padding => PAD_SYMBOL) & NUL else ""));

      procedure Compress (Work    : in out Deflate.State;
                          Input   : Str;
                          Output  : in out Str;
                          Last    : in out Natural;
                          Fits    : in out Boolean;
                          Padding : Natural := 0) is
         LENGTH    : constant Natural := HEAD_LENGTH + (if Padding > 0 then Padding + 1 else 0);
         Data_Last : Natural;
         begin
            Last := Output'First - 1;
            Fits := False;
            if Output'Length < LENGTH + TRAILER then return; end if;
            Output (Output'First..Output'First + LENGTH - 1) := Header (Padding);
            Deflate.Compress (Work, Input, Output (Output'First + LENGTH..Output'Last - TRAILER), Data_Last, Fits);
            if not Fits then return; end if;
            Output (Data_Last + 1..Data_Last + TRAILER) :=
               Little_Endian (Crc_32 (Input)) & Little_Endian (Unsigned_32 (Input'Length mod 2 ** 32));
            Last := Data_Last + TRAILER;
         end;

   end;

   -- The internal packages are declared in the private part (some at the end of this file's private part, for the
   -- tests' child units); their bodies are at the end of this file.

   -- The server engine behind Sparrow.Http.Run: reactors, workers, HTTP/1.1 and HTTP/2 connections.
   package Servers is

      procedure Run (Settings : Configuration;
                     Routes   : Router;
                     Hooks    : Worker_Hooks                := NO_HOOKS;
                     Security : access constant Tls.Context := null);

      procedure Stop;
      function  Is_Stopping                                                  return Boolean;
      function  From_Environment (Defaults : Configuration := (others => <>)) return Configuration;

   end;

   use Delivery;

   use type Telemetry.Fields;

   ----------
   -- Base --
   ----------
   function Reason_Phrase (Status : Status_Code) return Str
      is (case Status is
            when 100 => "Continue",
            when 101 => "Switching Protocols",
            when 200 => "OK",
            when 201 => "Created",
            when 202 => "Accepted",
            when 204 => "No Content",
            when 206 => "Partial Content",
            when 301 => "Moved Permanently",
            when 302 => "Found",
            when 303 => "See Other",
            when 304 => "Not Modified",
            when 307 => "Temporary Redirect",
            when 308 => "Permanent Redirect",
            when 400 => "Bad Request",
            when 401 => "Unauthorized",
            when 403 => "Forbidden",
            when 404 => "Not Found",
            when 405 => "Method Not Allowed",
            when 406 => "Not Acceptable",
            when 408 => "Request Timeout",
            when 409 => "Conflict",
            when 410 => "Gone",
            when 411 => "Length Required",
            when 412 => "Precondition Failed",
            when 413 => "Content Too Large",
            when 414 => "URI Too Long",
            when 415 => "Unsupported Media Type",
            when 416 => "Range Not Satisfiable",
            when 422 => "Unprocessable Content",
            when 426 => "Upgrade Required",
            when 428 => "Precondition Required",
            when 429 => "Too Many Requests",
            when 431 => "Request Header Fields Too Large",
            when 500 => "Internal Server Error",
            when 501 => "Not Implemented",
            when 502 => "Bad Gateway",
            when 503 => "Service Unavailable",
            when 504 => "Gateway Timeout",
            when others => "Unknown");

   ------------
   -- Parser --
   ------------
   NO_SPAN : constant Span := (1, 0);

   type Length_Field (Valid : Boolean := False) is record
         case Valid is
            when True  => Value  : Body_Size;
            when False => Status : Status_Code;
         end case;
      end record;

   function Invalid (Status : Status_Code) return Request_Head is (Outcome => Invalid, Status => Status);

   function Lower (Symbol : Char) return Char is (if Symbol in 'A'..'Z' then Char'Val (Char'Pos (Symbol) + 32) else Symbol);

   function Same_Name (Text : Str; Name : Str) return Boolean
      is (Text'Length = Name'Length
            and then (for all Offset in 0..Text'Length - 1 => Lower (Text (Text'First + Offset)) = Name (Name'First + Offset)));

   function Is_Token_Character (Symbol : Char) return Boolean
      is (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`'
                  | '|' | '~');

   function Is_Token       (Text : Str) return Boolean
      is (Text'Length > 0 and then (for all Symbol of Text => Is_Token_Character (Symbol)));
   function Is_Target      (Text : Str) return Boolean
      is (Text'Length > 0 and then (for all Symbol of Text => Symbol in '!'..'~'));
   function Is_Field_Value (Text : Str) return Boolean
      is (for all Symbol of Text => Symbol = HT or else (Symbol >= ' ' and then Symbol /= DEL));

   function Verb_Of (Text : Str) return Method
      is (if    Text = "GET"     then Get
          elsif Text = "HEAD"    then Head
          elsif Text = "POST"    then Post
          elsif Text = "PUT"     then Put
          elsif Text = "PATCH"   then Patch
          elsif Text = "DELETE"  then Delete
          elsif Text = "OPTIONS" then Options
          else Other);

   function Find (Text : Str; Symbol : Char; From, Before : Positive) return Positive is
      Position : Positive := From;
      begin
         while Position < Before and then Text (Position) /= Symbol loop Position := Position + 1; end loop;
         return Position;
      end;

   function Trimmed (Text : Str; First : Positive; Last : Natural) return Span is
      Low  : Positive := First;
      High : Natural  := Last;
      begin
         while Low <= High and then Text (Low) in ' ' | HT  loop Low  := Low + 1;  end loop;
         while High >= Low and then Text (High) in ' ' | HT loop High := High - 1; end loop;
         return (Low, High);
      end;

   function Contains_Token (Text : Str; Token : Str) return Boolean is
      First : Integer := Text'First;
      begin
         while First <= Text'Last loop
            declare
               LAST    : constant Positive := Find (Text, ',', First, Text'Last + 1);
               ELEMENT : constant Span     := Trimmed (Text, First, LAST - 1);
            begin
               if Same_Name (Text (ELEMENT.First..ELEMENT.Last), Token) then return True; end if;
               exit when LAST >= Text'Last;
               First := LAST + 1;
            end;
         end loop;
         return False;
      end;

   function Body_Length_Of (Text : Str; Limit : Body_Size) return Length_Field is
      Value : Body_Size := 0;
      begin
         if Text'Length = 0 or else (for some Symbol of Text => Symbol not in '0'..'9') then
            return (Valid => False, Status => BAD_REQUEST);
         end if;
         for Symbol of Text loop
            if Value > (Body_Size'Last - 9) / 10 then return (Valid => False, Status => PAYLOAD_TOO_LARGE); end if;
            Value := Value * 10 + (Char'Pos (Symbol) - Char'Pos ('0'));
            if Value > Limit then return (Valid => False, Status => PAYLOAD_TOO_LARGE); end if;
         end loop;
         return (Valid => True, Value => Value);
      end;

   ----------------
   -- Parse_Head --
   ----------------

   function Head_End_Of (Request : Str; Max_Head_Length : Positive) return Natural is
      SEARCH_LAST : constant Integer :=
         (if Request'Length > Max_Head_Length then Request'First + Max_Head_Length - 1 else Request'Last);
      begin
         if Request'Length >= 4 and then SEARCH_LAST >= Request'First + 3 then
            for Position in Request'First..SEARCH_LAST - 3 loop
               if Request (Position..Position + 3) = CRLF & CRLF then return Position + 3; end if;
            end loop;
         end if;
         return 0;
      end;

   function Has_Bare_Line_Feed (Request : Str; Last : Positive) return Boolean
      is (for some Position in Request'First..Last =>
            Request (Position) = LF and then (Position = Request'First or else Request (Position - 1) /= CR));

   function Parse_Head (Request : Str; Within_Limits : Request_Limits := DEFAULT_LIMITS) return Request_Head is
      HEAD_END     : constant Natural := Head_End_Of (Request, Within_Limits.Max_Head_Length);
      LENGTH_LIMIT : constant Body_Size :=
         Body_Size'Max (Body_Size (Within_Limits.Max_Body_Length), Within_Limits.Max_Streamed_Length);
      Line_End     : Positive;
      First_Space  : Positive;
      Second_Space : Positive;
      Question     : Positive;
      Line_First   : Positive;
      Http_1_0     : Boolean;
      Has_Host     : Boolean := False;
      Has_Length   : Boolean := False;
      Wants_Alive  : Boolean := False;
      Result       : Request_Head (Complete);
      begin
         if HEAD_END = 0 then
            return (if Request'Length >= Within_Limits.Max_Head_Length then Invalid (HEADER_FIELDS_TOO_LARGE)
                    else (Outcome => Incomplete));
         elsif Has_Bare_Line_Feed (Request, HEAD_END) then
            return Invalid (BAD_REQUEST);
         end if;
         Line_End    := Find (Request, CR, Request'First, HEAD_END);
         First_Space := Find (Request, ' ', Request'First, Line_End);
         if First_Space >= Line_End or else First_Space = Request'First then return Invalid (BAD_REQUEST); end if;
         Second_Space := Find (Request, ' ', First_Space + 1, Line_End);
         if Second_Space >= Line_End or else Second_Space = First_Space + 1 then return Invalid (BAD_REQUEST); end if;
         if    Request (Second_Space + 1..Line_End - 1) = "HTTP/1.1" then Http_1_0 := False;
         elsif Request (Second_Space + 1..Line_End - 1) = "HTTP/1.0" then Http_1_0 := True;
         else return Invalid (BAD_REQUEST);
         end if;
         if not Is_Token (Request (Request'First..First_Space - 1))
            or else not Is_Target (Request (First_Space + 1..Second_Space - 1))
            or else (Request (First_Space + 1) /= '/'
                       and then not (Request (First_Space + 1..Second_Space - 1) = "*"
                                       and then Request (Request'First..First_Space - 1) = "OPTIONS"))
         then
            return Invalid (BAD_REQUEST);
         end if;
         Question := Find (Request, '?', First_Space + 1, Second_Space);
         Result   := (Outcome      => Complete,
                      Verb         => Verb_Of (Request (Request'First..First_Space - 1)),
                      Verb_Text    => (Request'First, First_Space - 1),
                      Path         => (First_Space + 1, Question - 1),
                      Query        => (if Question < Second_Space then (Question + 1, Second_Space - 1) else NO_SPAN),
                      Headers      => (others => (Name => NO_SPAN, Value => NO_SPAN)),
                      Header_Total => 0,
                      Head_Length  => HEAD_END - Request'First + 1,
                      Body_Length  => 0,
                      Chunked      => False,
                      Keep_Alive   => not Http_1_0);
         Line_First := Line_End + 2;
         while Line_First < HEAD_END - 1 loop
            declare
               NEXT_LINE_END : constant Positive := Find (Request, CR, Line_First, HEAD_END);
               COLON         : constant Positive := Find (Request, ':', Line_First, NEXT_LINE_END);
               VALUE         : constant Span     := Trimmed (Request, COLON + 1, NEXT_LINE_END - 1);
            begin
               if COLON >= NEXT_LINE_END or else not Is_Token (Request (Line_First..COLON - 1)) then
                  return Invalid (BAD_REQUEST);
               elsif Result.Header_Total = MAX_HEADERS then
                  return Invalid (HEADER_FIELDS_TOO_LARGE);
               end if;
               declare
                  NAME : Str renames Request (Line_First..COLON - 1);
                  TEXT : Str renames Request (VALUE.First..VALUE.Last);
               begin
                  if not Is_Field_Value (TEXT) then return Invalid (BAD_REQUEST); end if;
                  if Same_Name (NAME, "content-length") then
                     declare
                        FIELD : constant Length_Field := Body_Length_Of (TEXT, LENGTH_LIMIT);
                     begin
                        if    not FIELD.Valid                                         then return Invalid (FIELD.Status);
                        elsif Result.Chunked                                          then return Invalid (BAD_REQUEST);
                        elsif Has_Length and then FIELD.Value /= Result.Body_Length then return Invalid (BAD_REQUEST);
                        end if;
                        Has_Length         := True;
                        Result.Body_Length := FIELD.Value;
                     end;
                  elsif Same_Name (NAME, "transfer-encoding") then
                     if    not Same_Name (TEXT, "chunked")        then return Invalid (NOT_IMPLEMENTED);
                     elsif Has_Length or else Result.Chunked then return Invalid (BAD_REQUEST);
                     end if;
                     Result.Chunked := True;
                  elsif Same_Name (NAME, "host") then
                     if Has_Host then return Invalid (BAD_REQUEST); end if;
                     Has_Host := True;
                  elsif Same_Name (NAME, "connection") then
                     if Contains_Token (TEXT, "close") then
                        Result.Keep_Alive := False;
                        Wants_Alive       := False;
                     elsif Http_1_0 and then Contains_Token (TEXT, "keep-alive") then
                        Wants_Alive := True;
                     end if;
                  end if;
               end;
               Result.Header_Total                  := Result.Header_Total + 1;
               Result.Headers (Result.Header_Total) := (Name => (Line_First, COLON - 1), Value => VALUE);
               Line_First                           := NEXT_LINE_END + 2;
            end;
         end loop;
         if not Has_Host and then not Http_1_0 then return Invalid (BAD_REQUEST); end if;
         Result.Keep_Alive := Result.Keep_Alive or else (Http_1_0 and then Wants_Alive);
         return Result;
      end;

   function Header_Value (Request : Str; Head : Request_Head; Name : Str) return Span is
      begin
         for I in 1..Head.Header_Total loop
            declare
               ITEM : constant Header_Field := Head.Headers (I);
            begin
               if Length (ITEM.Name) = Name'Length and then Sparrow.Equal_Case_Insensitive (Slice (Request, ITEM.Name), Name) then
                  return ITEM.Value;
               end if;
            end;
         end loop;
         return NO_SPAN;
      end;

   --------------
   -- Requests --
   --------------
   use type Http.Parse_Outcome;

   ----------
   -- Text --
   ----------

   function Bytes (This : Http_Request) return Str is (if Sparrow.Valid (This.Bytes) then Sparrow.Content (This.Bytes) else "");

   function Loaded (This : Http_Request) return Boolean
      is (This.Head.Outcome = Http.Complete and then Http.Consistent (This.Head, Bytes (This)));

   function Decoded (Source : Str; Item : Span; Plus_Is_Space : Boolean) return Str is
      Into  : Str (1..Length (Item));
      Last  : Natural;
      Valid : Boolean;
      begin
         if Length (Item) = 0 or else not Within (Item, Source) then return ""; end if;
         Percent_Decode (Slice (Source, Item), Into, Last, Valid, Plus_Is_Space);
         return (if Valid then Str'(Into (1..Last)) else "");
      end;

   function Item_End (Source : Str; First : Integer; Separator : Char) return Natural is
      Last : Natural := First;
      begin
         while Last <= Source'Last and then Source (Last) /= Separator loop Last := Last + 1; end loop;
         return Last;
      end;

   function Checked (Value : Str; Default : Str_UTF8) return Str_UTF8 is (if Valid_Utf8 (Value) then To_UTF8 (Value) else Default);

   function Integer_Of (Value : Str; Default : Long) return Long is
      Result : Long;
      Valid  : Boolean;
      begin
         Parse_Decimal (Value, Result, Valid);
         return (if Valid then Result else Default);
      end;

   -----------
   -- Reads --
   -----------

   function Verb  (This : Http_Request) return Method is (if Loaded (This) then This.Head.Verb else Other);
   function Path  (This : Http_Request) return Str    is (if Loaded (This) then Slice (Bytes (This), This.Head.Path) else "");
   function Query (This : Http_Request) return Str    is (if Loaded (This) then Slice (Bytes (This), This.Head.Query) else "");

   function Header (This : Http_Request; Name : Str) return Str
      is (if Loaded (This) then Slice (Bytes (This), Http.Header_Value (Bytes (This), This.Head, Name)) else "");

   function Has_Header (This : Http_Request; Name : Str) return Boolean
      is (Loaded (This)
            and then (for some I in 1..This.Head.Header_Total =>
                        Sparrow.Equal_Case_Insensitive (Slice (Bytes (This), This.Head.Headers (I).Name), Name)));

   function Content (This : Http_Request) return Str
      is (if Loaded (This) and then Sparrow.Valid (This.Bytes) and then This.Bytes.Data /= null
               and then This.Head.Head_Length < This.Bytes.Length
          then Str'(This.Bytes.Data (This.Head.Head_Length + 1..This.Bytes.Length))
          else "");

   function Has_Content_Type (This : Http_Request; Media_Type : Str) return Boolean is
      VALUE : constant Str := Header (This, "Content-Type");
      begin
         for I in VALUE'Range loop
            if VALUE (I) in ';' | ' ' | HT then return Sparrow.Equal_Case_Insensitive (VALUE (VALUE'First..I - 1), Media_Type); end if;
         end loop;
         return Sparrow.Equal_Case_Insensitive (VALUE, Media_Type);
      end;

   function Parameter (This : Http_Request; Name : Str) return Str is
      begin
         for I in 1..This.Parameter_Total loop
            declare
               ITEM : constant Captured := This.Parameters (I);
            begin
               if ITEM.Name (1..ITEM.Name_Length) = Name then
                  return Decoded (Bytes (This), ITEM.Value, Plus_Is_Space => False);
               end if;
            end;
         end loop;
         return "";
      end;

   function Query_Value (This : Http_Request; Name : Str) return Str
      is (declare
            SOURCE : constant Str := Query (This);
          begin
            Decoded (SOURCE, Sparrow.Query_Value (SOURCE, Name), Plus_Is_Space => True));

   function Form_Value (This : Http_Request; Name : Str) return Str
      is (declare
            SOURCE : constant Str := Content (This);
          begin
            Decoded (SOURCE, Sparrow.Query_Value (SOURCE, Name), Plus_Is_Space => True));

   function Names (Source : Str; Name : Str) return Boolean is
      First : Integer := Source'First;
      begin
         if Name'Length = 0 or else Source'Last = Integer'Last then return False; end if;
         while First <= Source'Last loop
            declare
               LAST   : constant Natural := Item_End (Source, First, '&');
               EQUALS : constant Natural := Item_End (Source (First..LAST - 1), First, '=');
            begin
               if Source (First..EQUALS - 1) = Name then return True; end if;
               exit when LAST > Source'Last;
               First := LAST + 1;
            end;
         end loop;
         return False;
      end;

   function Has_Query_Value (This : Http_Request; Name : Str) return Boolean is (Names (Query (This), Name));

   function Cookie (This : Http_Request; Name : Str) return Str is
      SOURCE : constant Str := Header (This, "Cookie");
      First  : Integer      := SOURCE'First;
      begin
         if Name'Length = 0 or else SOURCE'Last = Integer'Last then return ""; end if;
         while First <= SOURCE'Last loop
            while First <= SOURCE'Last and then SOURCE (First) = ' ' loop First := First + 1; end loop;
            exit when First > SOURCE'Last;
            declare
               LAST : constant Natural := Item_End (SOURCE, First, ';');
            begin
               if LAST - First > Name'Length
                  and then SOURCE (First..First + Name'Length - 1) = Name
                  and then SOURCE (First + Name'Length) = '='
               then
                  declare
                     VALUE : Str renames SOURCE (First + Name'Length + 1..LAST - 1);
                  begin
                     return (if VALUE'Length >= 2 and then VALUE (VALUE'First) = '"' and then VALUE (VALUE'Last) = '"'
                             then Str'(VALUE (VALUE'First + 1..VALUE'Last - 1))
                             else VALUE);
                  end;
               end if;
               exit when LAST > SOURCE'Last;
               First := LAST + 1;
            end;
         end loop;
         return "";
      end;

   function Parameter_Text    (This : Http_Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8
      is (Checked (Parameter (This, Name), Default));
   function Query_Text        (This : Http_Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8
      is (Checked (Query_Value (This, Name), Default));
   function Form_Text         (This : Http_Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8
      is (Checked (Form_Value (This, Name), Default));
   function Integer_Parameter (This : Http_Request; Name : Str; Default : Long := 0)      return Long
      is (Integer_Of (Parameter (This, Name), Default));
   function Integer_Query     (This : Http_Request; Name : Str; Default : Long := 0)      return Long
      is (Integer_Of (Query_Value (This, Name), Default));

   ----------
   -- JSON --
   ----------

   function Json_Nodes (This : Http_Request) return Json.Node_Index is
      Nodes : Long := 1;
      begin
         for Symbol of Content (This) loop
            if Symbol in ',' | '[' | '{' then Nodes := Nodes + 1; end if;
         end loop;
         return Json.Node_Index (Long'Min (Nodes, Long (Json.Node_Index'Last)));
      end;

   function Json_Text (This : Http_Request) return Positive is (Positive'Max (1, Content (This)'Length));

   procedure Parse_Json (This    : Http_Request;
                         Into    : in out Json.Document;
                         Options : Json.Parse_Options := Json.DEFAULT_OPTIONS) is
      SOURCE : constant Str := Content (This);
      Valid  : Boolean      := False;
      begin
         if SOURCE'Length > 0 and then SOURCE'Last < Positive'Last then Json.Parse (Into, SOURCE, Valid, Options); end if;
      end;

   ------------
   -- Server --
   ------------

   procedure Take (This : in out Http_Request; Bytes : in out Buffer) is
      begin
         Free (This);
         This.Bytes := Bytes;
         Bytes      := (Data => null, Length => 0, Overflowed => False);
      end;

   procedure Load (This : in out Http_Request; Bytes : in out Buffer; Valid : in out Boolean) is
      begin
         Take (This, Bytes);
         declare
            HEAD : constant Http.Request_Head :=
               Http.Parse_Head (Http.Bytes (This), (Max_Head_Length     => Positive'Last / 2,
                                                          Max_Body_Length     => Natural'Last / 2,
                                                          Max_Streamed_Length => 0));
         begin
            Valid := HEAD.Outcome = Http.Complete
                       and then HEAD.Head_Length <= This.Bytes.Length
                       and then (HEAD.Chunked
                                   or else HEAD.Body_Length = Http.Body_Size (This.Bytes.Length - HEAD.Head_Length));
            if Valid then This.Head := HEAD; end if;
         end;
      end;

   procedure Load_Head (This : in out Http_Request; Bytes : in out Buffer; Valid : in out Boolean) is
      begin
         Take (This, Bytes);
         declare
            HEAD : constant Http.Request_Head :=
               Http.Parse_Head (Http.Bytes (This), (Max_Head_Length     => Positive'Last / 2,
                                                          Max_Body_Length     => 0,
                                                          Max_Streamed_Length => Http.Body_Size'Last));
         begin
            Valid := HEAD.Outcome = Http.Complete and then HEAD.Head_Length = This.Bytes.Length;
            if Valid then
               This.Head     := HEAD;
               This.Streamed := True;
            end if;
         end;
      end;

   procedure Set_Client_Address (This : in out Http_Request; Address : Str) is
      begin
         This.Client_Length              := Address'Length;
         This.Client (1..Address'Length) := Address;
      end;

   procedure Set_Streamed (This : in out Http_Request) is
      begin
         This.Streamed := True;
      end;

   procedure Set_Context (This : in out Http_Request; To : Call_Context) is
      begin
         This.Called := To;
      end;

   procedure Add_Parameter (This : in out Http_Request; Name : Str; Value : Span) is
      begin
         if This.Parameter_Total < MAX_PARAMETERS and then Name'Length <= Parameter_Name'Length then
            This.Parameter_Total                                         := This.Parameter_Total + 1;
            This.Parameters (This.Parameter_Total)                       :=
               (Name => (others => ' '), Name_Length => Name'Length, Value => Value);
            This.Parameters (This.Parameter_Total).Name (1..Name'Length) := Name;
         end if;
      end;

   function Path_First (This : Http_Request) return Positive
      is (if This.Head.Outcome = Http.Complete then This.Head.Path.First else 1);

   procedure Free (This : in out Http_Request) is
      begin
         Sparrow.Free (This.Bytes);
         This.Head            := (Outcome => Http.Incomplete);
         This.Parameter_Total := 0;
         This.Streamed        := False;
      end;

   ---------------
   -- Responses --
   ---------------
   MAX_COOKIE_PART : constant := 4096;

   function Fits_Line (Text : Str) return Boolean
      is (for all Symbol of Text => Symbol = HT or else (Symbol >= ' ' and then Symbol /= DEL));

   function Is_Name (Text : Str) return Boolean
      is (Text'Length > 0
            and then (for all Symbol of Text =>
                        Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '_' | '.' | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+'
                                | '^' | '`' | '|' | '~'));

   function Cookie_Safe (Text : Str) return Boolean
      is (Text'Length <= MAX_COOKIE_PART
            and then (for all Symbol of Text => Symbol in '!' | '#'..'+' | '-'..':' | '<'..'[' | ']'..'~'));

   -------------
   -- Headers --
   -------------

   function Line_End (Text : Str; Start : Positive) return Positive is
      begin
         for I in Start..Text'Last - 1 loop
            if Text (I) = CR and then Text (I + 1) = LF then return I; end if;
         end loop;
         return Text'Last + 1;
      end;

   function Named (Text : Str; Start, Stop : Positive; Name : Str) return Natural is
      begin
         for I in Start..Stop - 1 loop
            if Text (I) = ':' then return (if Sparrow.Equal_Case_Insensitive (Text (Start..I - 1), Name) then I else 0); end if;
         end loop;
         return 0;
      end;

   function Trimmed (Text : Str; First : Positive; Last : Natural) return Str is (Sparrow.Slice (Text, Trimmed (Text, First, Last)));
   function Trimmed (Text : Str)                                   return Str is (Trimmed (Text, Text'First, Text'Last));

   procedure Set_Header (This : in out Http_Response; Name, Value : Str) is
      begin
         if Is_Name (Name) and then Fits_Line (Value) then
            Append (This.Headers, Name);
            Append (This.Headers, ": ");
            Append (This.Headers, Value);
            Append (This.Headers, CRLF);
         end if;
      end;

   procedure Set_Content_Type (This : in out Http_Response; Media_Type : Str) is
      begin
         Remove_Header (This, "Content-Type");
         Set_Header (This, "Content-Type", Media_Type);
      end;

   function Header (This : Http_Response; Name : Str) return Str is
      TEXT  : constant Str := Content (This.Headers);
      Start : Positive     := 1;
      begin
         while Start <= TEXT'Last loop
            declare
               STOP  : constant Positive := Line_End (TEXT, Start);
               COLON : constant Natural  := Named (TEXT, Start, STOP, Name);
            begin
               if COLON > 0 then return Trimmed (TEXT, COLON + 1, STOP - 1); end if;
               exit when STOP > TEXT'Last - 2;
               Start := STOP + 2;
            end;
         end loop;
         return "";
      end;

   procedure Remove_Header (This : in out Http_Response; Name : Str) is
      TEXT  : constant Str := Content (This.Headers);
      Start : Positive     := 1;
      begin
         Clear (This.Headers);
         while Start <= TEXT'Last loop
            declare
               STOP : constant Positive := Line_End (TEXT, Start);
            begin
               if Named (TEXT, Start, STOP, Name) = 0 then
                  Append (This.Headers, TEXT (Start..STOP - 1));
                  Append (This.Headers, CRLF);
               end if;
               exit when STOP > TEXT'Last - 2;
               Start := STOP + 2;
            end;
         end loop;
      end;

   procedure Set_Cookie (This      : in out Http_Response;
                         Name      : Str;
                         Value     : Str;
                         Max_Age   : Integer          := 0;
                         Path      : Str              := "/";
                         Http_Only : Boolean          := True;
                         Secure    : Boolean          := True;
                         Same_Site : Same_Site_Policy := Lax) is
      begin
         if Is_Name (Name) and then Name'Length <= MAX_COOKIE_PART and then Cookie_Safe (Value) and then Cookie_Safe (Path) then
            Set_Header (This, "Set-Cookie",
                        Slid (Name) & "=" & Value & "; Path=" & Path
                        & (if    Max_Age > 0 then "; Max-Age=" & Sparrow.Image (Long (Max_Age))
                           elsif Max_Age < 0 then "; Max-Age=0"
                           else "")
                        & (if Http_Only then "; HttpOnly" else "")
                        & (if Secure or else Same_Site = None then "; Secure" else "")
                        & "; SameSite=" & (case Same_Site is when Strict => "Strict", when Lax => "Lax", when None => "None"));
         end if;
      end;

   ------------
   -- Bodies --
   ------------

   procedure Close_Quietly (Handle : in out File_Handle) is
      begin
         if Sparrow.Is_Open (Handle) then Sparrow.Close_File (Handle); end if;
      exception when Sparrow.Use_Error => null; end;

   procedure Drop_File (This : in out Http_Response) is
      begin
         Close_Quietly (This.File);
         This.File_From := 0;
         This.File_Left := 0;
      end;

   procedure Begin_Content (This : in out Http_Response; Status : Status_Code; Media_Type : Str) is
      begin
         Drop_File (This);
         This.Status := Status;
         Set_Content_Type (This, Media_Type);
         Sparrow.Clear (This.Content);
      end;

   procedure Send (This : in out Http_Response; Status : Status_Code; Text : Str_UTF8; Media_Type : Str := TEXT_PLAIN) is
      begin
         Begin_Content (This, Status, Media_Type);
         Append_Text (This.Content, Text);
      end;

   procedure Send_Bytes (This : in out Http_Response; Status : Status_Code; Content : Str; Media_Type : Str) is
      begin
         Begin_Content (This, Status, Media_Type);
         Append (This.Content, Content);
      end;

   procedure Begin_Stream (This : in out Http_Response; Media_Type : Str; Status : Status_Code := OK) is
      begin
         Begin_Content (This, Status, Media_Type);
         This.Mode := Stream;
      end;

   procedure Fail (This : in out Http_Response; Status : Status_Code) is
      begin
         Send (This, Status, Str_UTF8 (Reason_Phrase (Status)) & Str_UTF8'(1 => LF));
      end;

   procedure Fail_Json (This : in out Http_Response; Status : Status_Code; Message : Str_UTF8) is
      Writer : Json.Builder (This.Content'Access);
      begin
         Begin_Content (This, Status, APPLICATION_JSON);
         Json.Begin_Object (Writer);
         Json.Member (Writer, "error", Message);
         Json.End_Object (Writer);
      end;

   procedure Redirect (This : in out Http_Response; Location : Str; Status : Status_Code := SEE_OTHER) is
      begin
         if Fits_Line (Location) then
            Drop_File (This);
            This.Status := Status;
            Set_Header (This, "Location", Location);
            Sparrow.Clear (This.Content);
         else
            Fail (This, INTERNAL_SERVER_ERROR);
         end if;
      end;

   procedure Reset (This : in out Http_Response) is
      begin
         Drop_File (This);
         This.Status    := OK;
         This.Close     := False;
         This.Mode      := Whole;
         This.Heartbeat := False;
         This.Endpoint  := 0;
      end;

   procedure Clear (This : in out Http_Response) is
      begin
         Reset (This);
         Sparrow.Clear (This.Headers);
         Sparrow.Clear (This.Content);
      end;

   procedure Free (This : in out Http_Response) is
      begin
         Reset (This);
         Sparrow.Free (This.Headers);
         Sparrow.Free (This.Content);
      end;

   ----------
   -- Head --
   ----------

   procedure Write_Head (This : Http_Response; Into : in out Buffer; Now : Sparrow.Unix_Seconds; Keep_Alive : Boolean) is
      begin
         Append (Into, "HTTP/1.1 ");
         Append (Into, Sparrow.Image (Long (This.Status)));
         Append (Into, ' ');
         Append (Into, Reason_Phrase (This.Status));
         Append (Into, CRLF);
         Append (Into, "Date: ");
         Append (Into, Sparrow.Http_Date (Now));
         Append (Into, CRLF);
         if This.Mode = Stream then
            Append (Into, "Transfer-Encoding: chunked" & CRLF);
         elsif This.Status >= 200 and then This.Status not in NO_CONTENT | NOT_MODIFIED then
            Append (Into, "Content-Length: ");
            Append_Integer (Into, Long (This.Content.Length) + This.File_Left);
            Append (Into, CRLF);
         end if;
         if not Keep_Alive then Append (Into, "Connection: close" & CRLF); end if;
         Append (Into, Content (This.Headers));
         Append (Into, CRLF);
      end;

   -------------
   -- Routers --
   -------------
   type Owned_Route is access Route_Handler;

   procedure Release  is new Unchecked_Deallocation (Route_Handler, Owned_Route);
   function  To_Owned is new Unchecked_Conversion (Route_Handler_Access, Owned_Route);

   --------------
   -- Handlers --
   --------------

   procedure Handle (This : Route_Handler; Request : Http_Request; Response : in out Http_Response) is
      begin
         if This.Action /= null then This.Action (Request, Response);
         else                        This.Run (This.Context, Request, Response);
         end if;
      end;

   package body Object_Routes is

      type Ptr_State is access all State;

      function To_State is new Unchecked_Conversion (System.Address, Ptr_State);

      function Route (This : State) return Route_Handler is
         COPY : constant Ptr_State := new State'(This);
         begin
            return (Action => null, Run => Run'Access, Context => COPY.all'Address);
         end;

      procedure Run (Context : System.Address; Request : Http_Request; Response : in out Http_Response) is
         begin
            Answer (To_State (Context).all, Request, Response);
         end;

   end;

   function Keep (Action : Route_Handler) return Route_Handler_Access is
      COPY : constant Owned_Route := new Route_Handler'(Action);
      begin
         return Route_Handler_Access (COPY);
      end;

   -------------
   -- Routers --
   -------------

   procedure Check_Pattern (Pattern : Str) is
      use Route_Patterns;
      FOUND : constant Problem := (if Pattern'Last > MAX_INDEX then No_Leading_Slash else Check (Pattern));
      begin
         if FOUND /= None then
            raise Invalid_Pattern with To_String ((case FOUND is
                                                     when No_Leading_Slash  => "a route pattern starts with '/': ",
                                                     when Bad_Capture_Name  => "a capture needs a name of 1 .. 32 characters: ",
                                                     when Star_Not_Last     => "a '*' capture must be the last segment: ",
                                                     when Too_Many_Captures => "too many captures: ",
                                                     when others            => "a capture name is repeated: ") & Pattern);
         end if;
      end;

   procedure Add (This      : in out Router;
                  Verb      : Method;
                  Pattern   : Str;
                  Action    : Route_Handler;
                  Run       : Placement     := On_Worker;
                  Body_Mode : Body_Handling := Buffered) is
      begin
         Check_Pattern (Pattern);
         if Body_Mode = Streamed and then Run = On_Reactor then
            raise Program_Error with To_String (Pattern & ": a streamed body is read on a worker, which may wait for it");
         elsif This.Route_Total = This.Capacity then
            raise Too_Many_Routes with To_String ("the router holds " & Image (This.Capacity) & " routes");
         end if;
         This.Route_Total               := This.Route_Total + 1;
         This.Routes (This.Route_Total) :=
            (Verb => Verb, Pattern => new Str'(Pattern), Action => Keep (Action), Run => Run, Mode => Body_Mode);
         This.Any_Streamed              := This.Any_Streamed or else Body_Mode = Streamed;
      end;

   procedure Add (This      : in out Router;
                  Verb      : Method;
                  Pattern   : Str;
                  Action    : not null Handler;
                  Run       : Placement     := On_Worker;
                  Body_Mode : Body_Handling := Buffered) is
      begin
         Add (This, Verb, Pattern, Route_Handler'(Action => Action, others => <>), Run, Body_Mode);
      end;

   procedure Set_Fallback (This : in out Router; Action : Route_Handler; Run : Placement := On_Reactor) is
      begin
         This.Fallback     := Keep (Action);
         This.Fallback_Run := Run;
      end;

   procedure Set_Fallback (This : in out Router; Action : not null Handler; Run : Placement := On_Reactor) is
      begin
         Set_Fallback (This, Route_Handler'(Action => Action, others => <>), Run);
      end;

   procedure Free (This : in out Router) is
      Owned : Owned_Route;
      begin
         for Item of This.Routes (1..This.Route_Total) loop
            Sparrow.Free (Item.Pattern);
            Owned := To_Owned (Item.Action);
            Release (Owned);
            Item.Action := null;
         end loop;
         Owned := To_Owned (This.Fallback);
         Release (Owned);
         This.Fallback    := null;
         This.Route_Total := 0;
      end;

   ------------
   -- Server --
   ------------

   procedure Capture (Pattern : Str; Path : Str; Path_Offset : Integer; Request : in out Http.Http_Request) is
      Captures : Route_Patterns.Capture_List;
      Count    : Natural;
      begin
         Route_Patterns.Find_Captures (Pattern, Path, Captures, Count);
         for Item of Captures (1..Count) loop
            Http.Add_Parameter (Request, Slice (Pattern, Item.Name),
                                    (First => Item.Value.First + Path_Offset, Last => Item.Value.Last + Path_Offset));
         end loop;
      end;

   procedure Find (This : Router; Request : in out Http.Http_Request; Result : in out Route_Match) is
      PATH : constant Str    := Http.Path (Request);
      VERB : constant Method := Http.Verb (Request);
      begin
         Result :=
            (Action => This.Fallback, Run => This.Fallback_Run, Path_Matched => False, Index => 0, Body_Mode => Buffered);
         if PATH'First < 1 or else PATH'Last > Route_Patterns.MAX_INDEX then return; end if;
         for I in 1..This.Route_Total loop
            declare
               ITEM : Route renames This.Routes (I);
            begin
               if Route_Patterns.Matches (ITEM.Pattern.all, PATH) then
                  if ITEM.Verb = VERB or else (VERB = Head and then ITEM.Verb = Get) then
                     Result :=
                        (Action => ITEM.Action, Run => ITEM.Run, Path_Matched => True, Index => I, Body_Mode => ITEM.Mode);
                     Capture (ITEM.Pattern.all, PATH, Http.Path_First (Request) - PATH'First, Request);
                     return;
                  end if;
                  Result.Path_Matched := True;
               end if;
            end;
         end loop;
      end;

   function Has_Streamed_Body (This : Router)                   return Boolean is (This.Any_Streamed);
   function Route_Count       (This : Router)                   return Natural is (This.Route_Total);
   function Pattern           (This : Router; Index : Positive) return Str     is (This.Routes (Index).Pattern.all);
   function Verb              (This : Router; Index : Positive) return Method  is (This.Routes (Index).Verb);

   ------------
   -- Static --
   ------------
   OCTET_STREAM : constant Str := "application/octet-stream";

   function Image (Item : Long) return Str renames Sparrow.Image;

   --------------------
   -- Extension_Kind --
   --------------------

   type Extension_Kind is (Unknown, Html, Htm,  Css,  Js,   Mjs,   Json, Map,  Txt, Csv, Xml,  Svg,  Png,
                           Jpg,     Jpeg, Gif,  Webp, Avif, Ico,   Woff2, Woff, Wasm, Pdf, Mp4,  Webm, Mp3);

   function Is_Spelled   (Kind : Extension_Kind; Word : Str) return Boolean
      is (Sparrow.Equal_Case_Insensitive (To_Str (Extension_Kind'Image (Kind)), Word));
   function Extension_Of (Word : Str) return Extension_Kind
      is (if (for some Kind in Extension_Kind => Is_Spelled (Kind, Word)) then Extension_Kind'Value (To_String (Word))
          else Unknown);

   -------------------
   -- Media_Type_Of --
   -------------------

   function Media_Type_Of (File_Name : Str) return Str
      is (declare
            DOT   : constant Natural        := Index (File_Name, '.', Backward);
            SLASH : constant Natural        := Index (File_Name, '/', Backward);
            KIND  : constant Extension_Kind :=
              (if DOT > SLASH then Extension_Of (Str'(File_Name (DOT + 1..File_Name'Last))) else Unknown);
          begin
            (case KIND is
               when Html | Htm => TEXT_HTML,
               when Css        => "text/css; charset=utf-8",
               when Js | Mjs   => "text/javascript; charset=utf-8",
               when Json | Map => APPLICATION_JSON,
               when Txt        => TEXT_PLAIN,
               when Csv        => "text/csv; charset=utf-8",
               when Xml        => "application/xml",
               when Svg        => "image/svg+xml",
               when Png        => "image/png",
               when Jpg | Jpeg => "image/jpeg",
               when Gif        => "image/gif",
               when Webp       => "image/webp",
               when Avif       => "image/avif",
               when Ico        => "image/x-icon",
               when Woff2      => "font/woff2",
               when Woff       => "font/woff",
               when Wasm       => "application/wasm",
               when Pdf        => "application/pdf",
               when Mp4        => "video/mp4",
               when Webm       => "video/webm",
               when Mp3        => "audio/mpeg",
               when Unknown    => OCTET_STREAM));

   ------------------
   -- Is_Safe_Path --
   ------------------

   function Has_Safe_Segments (Relative : Str) return Boolean
      is (declare
            SLASH : constant Natural := Index (Relative, '/');
            LAST  : constant Natural := (if SLASH = 0 then Relative'Last else SLASH - 1);
          begin
            LAST >= Relative'First
              and then Relative (Relative'First) /= '.'
              and then (SLASH = 0 or else Has_Safe_Segments (Str'(Relative (SLASH + 1..Relative'Last)))));

   function Is_Safe_Path (Relative : Str) return Boolean
      is (Relative'Length > 0
            and then Relative'Last < Positive'Last
            and then (for all Symbol of Relative => Symbol not in NUL..US | DEL | '\' | ':')
            and then Has_Safe_Segments (Relative));

   ----------------
   -- Place_Kind --
   ----------------

   type Place_Kind is (Nowhere, Elsewhere, Here);

   function Place_Of (Full : Str; Is_Safe, Wants_Index : Boolean) return Place_Kind
      is (if not Is_Safe or else not Sparrow.Exists (Full) then Nowhere
          elsif Sparrow.Is_Directory (Full)                 then (if Wants_Index then Nowhere else Elsewhere)
          elsif Sparrow.Is_File (Full)                      then Here
          else Nowhere);

   -----------------
   -- Answer_Kind --
   -----------------

   type Answer_Kind is (Send_Unchanged, Send_Unsatisfiable, Send_Part, Send_Gzip, Send_Whole);

   ----------
   -- Read --
   ----------

   -- Small files are read whole, so that compression can take them; larger ones are sent as the client reads.
   MAX_BUFFERED_FILE : constant := 1_048_576;

   procedure Read (Response : in out Http.Http_Response; Path : Str; From : Long; Count : Long) is
      begin
         Sparrow.Clear (Response.Content);
         if Count = 0 then
            return;
         elsif Count <= MAX_BUFFERED_FILE then
            Sparrow.Reserve (Response.Content, Natural (Count));
            Sparrow.Extend (Response.Content,
                            Sparrow.Read_Part (Path, From, Response.Content.Data (1)'Address, Natural (Count)));
         else
            Response.File      := Sparrow.Open_File (Path);
            Response.File_From := From;
            Response.File_Left := Count;
         end if;
      end;

   --------------------
   -- Serve_Existing --
   --------------------

   procedure Serve_Existing (Request  : Http.Http_Request;
                             Response : in out Http.Http_Response;
                             Full     : Str;
                             Max_Age  : Natural) is
      LENGTH     : constant Long                       := Sparrow.Size (Full);
      MODIFIED   : constant Sparrow.Unix_Seconds := Sparrow.Unix_Seconds (Sparrow.Modified (Full));
      TAG        : constant Str                        := '"' & Image (LENGTH) & '-' & Image (Long (MODIFIED)) & '"';
      DATE       : constant Str                        := Sparrow.Http_Date (MODIFIED);
      MATCHES    : constant Str                        := Http.Header (Request, "If-None-Match");
      ASKED      : constant Str                        := Http.Header (Request, "Range");
      IF_RANGE   : constant Str                        := Http.Header (Request, "If-Range");
      MEDIA_TYPE : constant Str                        := Media_Type_Of (Full);
      SHRINKS    : constant Boolean                    := Compression.Compressible (MEDIA_TYPE);
      GZIPPED    : constant Str                        := Full & ".gz";

      IS_FRESH : constant Boolean :=
         (MATCHES'Length > 0 and then (Index (MATCHES, TAG) > 0 or else MATCHES = "*"))
         or else (MATCHES'Length = 0 and then Http.Header (Request, "If-Modified-Since") = DATE);

      HAS_GZIP : constant Boolean :=
         SHRINKS
         and then Compression.Accepts_Gzip (Http.Header (Request, "Accept-Encoding"))
         and then Sparrow.Is_File (GZIPPED);

      WANTED : constant Ranges.Byte_Range :=
         (if ASKED'Length > 0
             and then Http.Verb (Request) in Get | Head
             and then (IF_RANGE'Length = 0 or else IF_RANGE = TAG or else IF_RANGE = DATE)
          then Ranges.Parse (ASKED, Ranges.Byte_Count (Long'Min (LENGTH, 2 ** 62)))
          else (others => <>));

      ANSWER : constant Answer_Kind :=
         (if IS_FRESH then Send_Unchanged
          else
            (case WANTED.Kind is
               when Ranges.Unsatisfiable => Send_Unsatisfiable,
               when Ranges.Part          => Send_Part,
               when Ranges.Whole         =>
                 (if HAS_GZIP then Send_Gzip else Send_Whole)));

      procedure Set_Tag (Item : Str) is
         begin
            Http.Remove_Header (Response, "ETag");
            Http.Set_Header    (Response, "ETag", Item);
         end;

      procedure Set_Body (Status : Status_Code; Path : Str; From : Long; Count : Long) is
         begin
            Response.Status := Status;
            Http.Set_Content_Type (Response, MEDIA_TYPE);
            Read (Response, Path, From, Count);
         end;

      begin
         Http.Set_Header (Response, "ETag",                   TAG);
         Http.Set_Header (Response, "Last-Modified",          DATE);
         Http.Set_Header (Response, "X-Content-Type-Options", "nosniff");
         Http.Set_Header (Response, "Accept-Ranges",          "bytes");
         Http.Set_Header (Response, "Cache-Control",
                               (if Max_Age = 0 then "no-cache" else "public, max-age=" & Image (Long (Max_Age))));
         if SHRINKS then Http.Set_Header (Response, "Vary", "Accept-Encoding"); end if;
         case ANSWER is
            when Send_Unchanged =>
               Response.Status := NOT_MODIFIED;
               Sparrow.Clear (Response.Content);
               if Index (MATCHES, "W/" & TAG) > 0 then Set_Tag ("W/" & TAG); end if;
            when Send_Unsatisfiable =>
               Http.Fail (Response, RANGE_NOT_SATISFIABLE);
               Http.Set_Header (Response, "Content-Range", "bytes */" & Image (LENGTH));
            when Send_Part =>
               Http.Set_Header (Response, "Content-Range",
                                     "bytes " & Image (WANTED.First) & "-" & Image (WANTED.Last) & "/" & Image (LENGTH));
               Set_Body (PARTIAL_CONTENT, Full, WANTED.First, WANTED.Last - WANTED.First + 1);
            when Send_Gzip =>
               Http.Set_Header (Response, "Content-Encoding", "gzip");
               Set_Tag ("W/" & TAG);
               Set_Body (OK, GZIPPED, 0, Sparrow.Size (GZIPPED));
            when Send_Whole =>
               Set_Body (OK, Full, 0, LENGTH);
         end case;
      end;

   ----------------
   -- Serve_File --
   ----------------

   procedure Serve_File (Request  : Http.Http_Request;
                         Response : in out Http.Http_Response;
                         Root     : Str;
                         Relative : Str;
                         Max_Age  : Natural := 0) is
      WANTS_INDEX : constant Boolean := Relative'Length = 0 or else Relative (Relative'Last) = '/';
      NAME        : constant Str     := (if WANTS_INDEX then Relative & "index.html" else Relative);
      FULL        : constant Str     := (if Root'Length = 0 then NAME else Root & "/" & NAME);
      begin
         case Place_Of (FULL, Is_Safe_Path (NAME), WANTS_INDEX) is
            when Nowhere   => Http.Fail (Response, NOT_FOUND);
            when Elsewhere => Http.Redirect (Response, Http.Path (Request) & "/", MOVED_PERMANENTLY);
            when Here      => Serve_Existing (Request, Response, FULL, Max_Age);
         end case;
      exception when Sparrow.Use_Error => Http.Clear (Response); Http.Fail (Response, NOT_FOUND); end;

   ------------
   -- Folder --
   ------------

   type Folder_State is record
         Root    : Sparrow.Ptr_Str;
         Capture : Sparrow.Ptr_Str;
         Max_Age : Natural := 0;
      end record;

   procedure Answer (Item : Folder_State; Request : Http.Http_Request; Response : in out Http.Http_Response) is
      begin
         Serve_File (Request, Response, Item.Root.all, Http.Parameter (Request, Item.Capture.all), Item.Max_Age);
      end;

   package Folder_Routes is new Http.Object_Routes (Folder_State, Answer);

   function Folder (Root : Str; Capture : Str := "file"; Max_Age : Natural := 0) return Http.Route_Handler
      is (Folder_Routes.Route ((Root => new Str'(Root), Capture => new Str'(Capture), Max_Age => Max_Age)));

   --------------
   -- Sessions --
   --------------
   package Envelope renames Session_Envelope;

   use type Session_Table_Access;
   use type Value_Maps.Cursor;

   MAX_COOKIE      : constant     := 4000;
   NONCE_LENGTH    : constant     := 12;
   TOKEN_BYTES     : constant     := 18;
   SECRET_LENGTH   : constant     := 32;
   ID_BYTES        : constant     := 32;
   SWEEP_EVERY     : constant     := 1024;
   CLOCK_SKEW      : constant     := 300;
   GENERATION_NAME : constant Str := "sparrow.generation";

   type Ptr_Guarded_Sessions is access Guarded_Sessions;

   function To_Guard is new Unchecked_Conversion (System.Address, Ptr_Guarded_Sessions);

   function Image (Value : Long) return Str renames Sparrow.Image;

   function Clock return Long is
      Now : Sparrow.Unix_Seconds;
      begin
         Sparrow.Read_Clock (Now);
         return Long (Now);
      end;

   function Random_Bytes (Length : Positive) return Str is
      begin
         return Result : Str (1..Length) do
            Crypto.Fill_Random (Result);
         end return;
      end;

   function Random_Secret return Str        is (Random_Bytes (SECRET_LENGTH));
   function New_Id        return Session_Id is (Sparrow.Base64_Encode (Random_Bytes (ID_BYTES), Sparrow.Base64_Url_Safe));

   -- A table session with no values has no row: its cookie's id alone must give back its CSRF token.
   function Token_Of (Id : Session_Id) return Str
      is (declare
            DIGEST : constant Str := Crypto.Hash (Crypto.Sha256, "sparrow csrf " & Id);
          begin
            Sparrow.Base64_Encode (DIGEST (DIGEST'First..DIGEST'First + TOKEN_BYTES - 1), Sparrow.Base64_Url_Safe));

   function Fresh return Session is
      begin
         return Result : Session do
            Result.Id      := New_Id;
            Result.Token   := Token_Of (Result.Id);
            Result.Changed := True;
         end return;
      end;

   ------------
   -- Values --
   ------------

   function Get (This : Session; Name : Str; Default : Str_UTF8 := "") return Str_UTF8
      is (declare
            POSITION : constant Value_Maps.Cursor := This.Values.Find (Name);
          begin
            (if POSITION = Value_Maps.No_Element then Default else Str_UTF8 (Value_Maps.Element (POSITION))));

   function Has (This : Session; Name : Str) return Boolean is (This.Values.Contains (Name));

   procedure Set (This : in out Session; Name : Str; Value : Str_UTF8) is
      begin
         if not This.Values.Contains (Name) or else This.Values.Element (Name) /= Str (Value) then
            This.Values.Include (Name, Str (Value));
            This.Changed := True;
         end if;
      end;

   procedure Remove (This : in out Session; Name : Str) is
      begin
         if This.Values.Contains (Name) then
            This.Values.Delete (Name);
            This.Changed := True;
         end if;
      end;

   procedure Renew (This : in out Session) is
      begin
         if This.Stored and then not This.Drop_Old then
            This.Old_Id   := This.Id;
            This.Drop_Old := True;
         end if;
         This.Id      := New_Id;
         This.Token   := Token_Of (This.Id);
         This.Stored  := False;
         This.Changed := True;
      end;

   procedure Clear (This : in out Session) is
      begin
         This.Values.Clear;
         Renew (This);
      end;

   procedure Set_Generation (This : in out Session; Generation : Natural) is
      begin
         Set (This, GENERATION_NAME, Str_UTF8 (Image (Long (Generation))));
      end;

   function Generation (This : Session) return Natural is
      Value : Long;
      Done  : Boolean;
      begin
         Sparrow.Parse_Decimal (Str (Get (This, GENERATION_NAME, "0")), Value, Done);
         return (if Done and then Value in 0..Long (Natural'Last) then Natural (Value) else 0);
      end;

   procedure Check_Generation (This : in out Session; Current : Natural) is
      begin
         if Generation (This) /= Current then Clear (This); end if;
      end;

   ----------
   -- CSRF --
   ----------

   function Csrf_Token (This : Session) return Str is (This.Token);

   function Csrf_Field (This : Session) return Str is ("<input type=""hidden"" name=""csrf_token"" value=""" & This.Token & """>");

   function Csrf_Valid (This : Session; Request : Http.Http_Request) return Boolean
      is (declare
            SENT : constant Str := (if Http.Has_Header (Request, "X-CSRF-Token") then Http.Header (Request, "X-CSRF-Token")
                                    else Http.Form_Value (Request, "csrf_token"));
          begin
            SENT'Length = This.Token'Length and then Crypto.Constant_Time_Equal (SENT, This.Token));

   -------------------
   -- Serialization --
   -------------------

   function Serialize (This : Session) return Str is
      Text     : Str_Unbound       := To_Str_Unbound (Image (This.Issued) & LF & This.Token);
      Position : Value_Maps.Cursor := This.Values.First;
      begin
         while Value_Maps.Has_Element (Position) loop
            declare
               NAME  : constant Str := Value_Maps.Key (Position);
               VALUE : constant Str := Value_Maps.Element (Position);
            begin
               Append (Text, Image (Long (NAME'Length)) & ":" & NAME & Image (Long (VALUE'Length)) & ":" & VALUE);
            end;
            Position := Value_Maps.Next (Position);
         end loop;
         return To_Str (Text);
      end;

   procedure Deserialize (Text : Str; Into : in out Session; Valid : in out Boolean) is
      Token    : Sparrow.Span;
      Position : Positive;
      begin
         Into  := (others => <>);
         Valid := False;
         if Text'Length = 0 or else Text'Last > Envelope.MAX_INDEX then return; end if;
         Envelope.Read_Head (Text, Into.Issued, Token, Position, Valid);
         if not Valid then return; end if;
         Into.Token := Sparrow.Slice (Text, Token);
         while Position <= Text'Last loop
            declare
               Name, Value : Sparrow.Span;
            begin
               Envelope.Read_Field (Text, Position, Name, Valid);
               Valid := Valid and then Position <= Text'Last;
               if Valid then Envelope.Read_Field (Text, Position, Value, Valid); end if;
               if not Valid then
                  Into := (others => <>);
                  return;
               end if;
               Into.Values.Include (Sparrow.Slice (Text, Name), Sparrow.Slice (Text, Value));
            end;
         end loop;
         Into.Changed := False;
         Valid        := True;
      end;

   ------------
   -- Stores --
   ------------

   function Read_Session        (This : Session_Table; Id : Str) return Str is (This.On_Read (This.Context, Id));
   procedure Delete_Session      (This : Session_Table; Id : Str)             is begin This.On_Delete      (This.Context, Id);   end;
   procedure Delete_User_Sessions (This : Session_Table; User : Str)           is begin This.On_Delete_User (This.Context, User); end;

   procedure Write_Session (This : Session_Table; Id, User, Data : Str; Expires : Long) is
      begin
         This.On_Write (This.Context, Id, User, Data, Expires);
      end;

   procedure Take_From_Bucket (This        : Bucket_Store;
                   Key         : Str;
                   Rate        : Long_Float;
                   Burst       : Positive;
                   Allowed     : in out Boolean;
                   Retry_After : in out Natural) is
      begin
         This.On_Take (This.Context, Key, Rate, Burst, Allowed, Retry_After);
      end;

   function Key_Of (Secret, Cookie_Name : Str) return Crypto.Key_Bytes
      is (Crypto.Hkdf (Crypto.Sha256, Secret, Salt => "", Info => "sparrow session " & Cookie_Name, Length => 32));

   function Cookie_Store (Secret          : Str;
                          Cookie_Name     : Str                        := "session";
                          Max_Age         : Positive                   := DEFAULT_MAX_AGE;
                          Secure          : Boolean                    := True;
                          Same_Site       : Http.Same_Site_Policy := Http.Lax;
                          Previous_Secret : Str                        := "") return Store is
      begin
         if Secret'Length < SECRET_LENGTH or else Previous_Secret'Length in 1..SECRET_LENGTH - 1 then
            raise Program_Error with "a session secret needs at least 32 bytes";
         end if;
         return (Key         => Key_Of (Secret, Cookie_Name),
                 Old_Key     => (if Previous_Secret = "" then (others => NUL) else Key_Of (Previous_Secret, Cookie_Name)),
                 Has_Old_Key => Previous_Secret /= "",
                 Table       => null,
                 Cookie_Name => new Str'(Cookie_Name),
                 Max_Age     => Max_Age,
                 Secure      => Secure,
                 Same_Site   => Same_Site);
      end;

   function Table_Store (Table       : not null Session_Table_Access;
                         Cookie_Name : Str                        := "session";
                         Max_Age     : Positive                   := DEFAULT_MAX_AGE;
                         Secure      : Boolean                    := True;
                         Same_Site   : Http.Same_Site_Policy := Http.Lax) return Store
      is ((Key         => (others => NUL),
           Old_Key     => (others => NUL),
           Has_Old_Key => False,
           Table       => Table,
           Cookie_Name => new Str'(Cookie_Name),
           Max_Age     => Max_Age,
           Secure      => Secure,
           Same_Site   => Same_Site));

   procedure Revoke_User (This : Store; User : Str) is
      begin
         if This.Table = null then
            raise Program_Error with "a cookie session cannot be revoked from the server: use Set_Generation";
         end if;
         Delete_User_Sessions (This.Table.all, User);
      end;

   function Expired (This : Store; Item : Session) return Boolean is (Clock - Item.Issued > Long (This.Max_Age));

   function Load_From_Table (This : Store; Request : Http.Http_Request) return Session is
      ID : constant Str := Http.Cookie (Request, This.Cookie_Name.all);
      begin
         if ID'Length /= Session_Id'Length then return Fresh; end if;
         declare
            DATA  : constant Str := Read_Session (This.Table.all, ID);
            Found : Session;
            Valid : Boolean;
         begin
            if DATA = "" then
               return (Id => ID, Token => Token_Of (ID), Issued => Clock, Changed => False, others => <>);
            end if;
            Deserialize (DATA, Found, Valid);
            if not Valid or else Expired (This, Found) then return Fresh; end if;
            Found.Id     := ID;
            Found.Stored := True;
            return Found;
         end;
      end;

   function Load_From_Cookie (This : Store; Request : Http.Http_Request) return Session is
      TEXT  : constant Str := Http.Cookie (Request, This.Cookie_Name.all);
      Bytes : Str (1..Base64_Decoded_Length (TEXT'Length));
      Last  : Natural;
      Valid : Boolean;
      begin
         if TEXT'Length = 0 or else TEXT'Length > MAX_COOKIE then return Fresh; end if;
         Sparrow.Base64_Decode (TEXT, Bytes, Last, Valid, Sparrow.Base64_Url_Safe);
         if not Valid or else Last < NONCE_LENGTH + Crypto.TAG_LENGTH then return Fresh; end if;
         declare
            Plain        : Str (1..Last - NONCE_LENGTH - Crypto.TAG_LENGTH);
            Used         : Natural;
            Found        : Session;
            Old_Key_Used : Boolean := False;

            procedure Open (Key : Crypto.Key_Bytes) is
               begin
                  Crypto.Open (Crypto.Aes_256_Gcm, Key, Bytes (1..NONCE_LENGTH), Bytes (NONCE_LENGTH + 1..Last),
                                Plain, Used, Valid, Associated => This.Cookie_Name.all);
               end;

         begin
            Open (This.Key);
            if not Valid and then This.Has_Old_Key then
               Open (This.Old_Key);
               Old_Key_Used := Valid;
            end if;
            if Valid then
               Deserialize (Plain (1..Used), Found, Valid);
               Found.Changed := Old_Key_Used;
            end if;
            return (if not Valid or else Expired (This, Found) or else Found.Issued > Clock + CLOCK_SKEW then Fresh else Found);
         end;
      end;

   function Load (This : Store; Request : Http.Http_Request) return Session
      is (if This.Table /= null then Load_From_Table (This, Request) else Load_From_Cookie (This, Request));

   procedure Set_Cookie (This : Store; Response : in out Http.Http_Response; Value : Str) is
      begin
         Http.Set_Cookie (Response, This.Cookie_Name.all, Value,
                               Max_Age => This.Max_Age, Secure => This.Secure, Same_Site => This.Same_Site);
      end;

   procedure Save_To_Table (This : Store; Item : in out Session; Response : in out Http.Http_Response; Now : Long) is
      begin
         if Item.Drop_Old then
            Delete_Session (This.Table.all, Item.Old_Id);
            Item.Drop_Old := False;
         end if;
         if not Item.Values.Is_Empty then
            Write_Session (This.Table.all, Item.Id, Str (Get (Item, "user")), Serialize (Item),
                          Expires => Now + Long (This.Max_Age));
            Item.Stored := True;
         elsif Item.Stored then
            Delete_Session (This.Table.all, Item.Id);
            Item.Stored := False;
         end if;
         Set_Cookie (This, Response, Item.Id);
      end;

   procedure Save_To_Cookie (This : Store; Item : Session; Response : in out Http.Http_Response) is
      NONCE : constant Crypto.Nonce_Bytes := Random_Bytes (NONCE_LENGTH);
      VALUE : constant Str                 :=
         Sparrow.Base64_Encode (NONCE & Crypto.Seal (Crypto.Aes_256_Gcm, This.Key, NONCE, Serialize (Item),
                                              Associated => This.Cookie_Name.all),
                       Sparrow.Base64_Url_Safe);
      begin
         if VALUE'Length > MAX_COOKIE then
            raise Too_Large with "the session's cookie would be" & Integer'Image (VALUE'Length) & " bytes";
         end if;
         Set_Cookie (This, Response, VALUE);
      end;

   procedure Save (This : Store; Item : in out Session; Response : in out Http.Http_Response) is
      NOW : constant Long := Clock;
      begin
         if Item.Changed or else NOW - Item.Issued >= Long (This.Max_Age / 2) then
            Item.Issued := NOW;
            if This.Table /= null then Save_To_Table (This, Item, Response, NOW); else Save_To_Cookie (This, Item, Response); end if;
            Item.Changed := False;
         end if;
      end;

   ------------------
   -- Memory Table --
   ------------------

   protected body Guarded_Sessions is

      procedure Delete_Matching (User : Str; Expired_Before : Long) is
         Next : Saved_Maps.Cursor := Sessions.First;
         Here : Saved_Maps.Cursor;
         begin
            while Saved_Maps.Has_Element (Next) loop
               Here := Next;
               Next := Saved_Maps.Next (Next);
               declare
                  ITEM : constant Saved := Saved_Maps.Element (Here);
               begin
                  if ITEM.Expires < Expired_Before or else (User /= "" and then ITEM.User = User) then
                     Sessions.Delete (Here);
                  end if;
               end;
            end loop;
         end;

      procedure Write (Id : Str; Item : Saved; Now : Long) is
         begin
            Sessions.Include (Id, Item);
            Writes := Writes + 1;
            if Writes >= SWEEP_EVERY then
               Writes := 0;
               Delete_Matching ("", Expired_Before => Now);
            end if;
         end;

      procedure Delete (Id : Str) is
         begin
            Sessions.Exclude (Id);
         end;

      procedure Delete_User (User : Str) is
         begin
            Delete_Matching (User, Expired_Before => Long'First);
         end;

      function Read (Id : Str; Now : Long) return Str
         is (declare
               POSITION : constant Saved_Maps.Cursor := Sessions.Find (Id);
             begin
               (if not Saved_Maps.Has_Element (POSITION) or else Saved_Maps.Element (POSITION).Expires < Now then ""
                else Saved_Maps.Element (POSITION).Data));

      function Count return Natural is (Natural (Sessions.Length));

   end;

   function Read_Memory (Context : System.Address; Id : Str) return Str is (To_Guard (Context).Read (Id, Clock));

   procedure Write_Memory (Context : System.Address; Id, User, Data : Str; Expires : Long) is
      begin
         To_Guard (Context).Write (Id, (User_Length => User'Length, Data_Length => Data'Length,
                                        User        => User,         Data        => Data,
                                        Expires     => Expires), Clock);
      end;

   procedure Delete_Memory (Context : System.Address; Id : Str) is
      begin
         To_Guard (Context).Delete (Id);
      end;

   procedure Delete_Memory_User (Context : System.Address; User : Str) is
      begin
         if User /= "" then To_Guard (Context).Delete_User (User); end if;
      end;

   function Memory_Table return Session_Table_Access is
      GUARD : constant Ptr_Guarded_Sessions := new Guarded_Sessions;
      begin
         return new Session_Table'(Context        => GUARD.all'Address,
                                   On_Read        => Read_Memory'Access,
                                   On_Write       => Write_Memory'Access,
                                   On_Delete      => Delete_Memory'Access,
                                   On_Delete_User => Delete_Memory_User'Access);
      end;

   function Count (Table : Session_Table_Access) return Natural is (To_Guard (Table.Context).Count);

   -------------
   -- Streams --
   -------------
   ----------------
   -- Connection --
   ----------------

   procedure Post (Target : Connection_Id; Kind : Job_Kind; Data : Str; Binary : Boolean) is
      Item : Job_Access;
      begin
         if not Is_Live (Target) then return; end if;
         Item            := new Job;
         Item.Kind       := Kind;
         Item.Binary     := Binary;
         Item.Reactor    := Target.Reactor;
         Item.Slot       := Target.Slot;
         Item.Generation := Target.Generation;
         Item.Stream     := Target.Stream;
         if Data'Length > 0 then
            Allocate (Item.Data, Data'Length);
            Append (Item.Data, Data);
         end if;
         Delivery.Post (Item);
      end;

   procedure Send       (Target : Connection_Id; Text : Str_UTF8) is
      begin Post (Target, Push_Data, Str (Text), Binary => False); end;
   procedure Send_Bytes (Target : Connection_Id; Data : Str) is
      begin Post (Target, Push_Data, Data, Binary => True); end;
   procedure Close      (Target : Connection_Id) is
      begin Post (Target, Push_Close, "", Binary => False); end;

   function Is_Open (Target : Connection_Id) return Boolean is (Is_Live (Target));

   -----------
   -- Group --
   -----------

   protected body Group is

      procedure Add (Member : Connection_Id; Added : in out Boolean) is
         begin
            Prune;
            if (for some I in 1..Total => Items (I) = Member) then Added := True; return; end if;
            Added := Total < Capacity;
            if not Added then return; end if;
            Total         := Total + 1;
            Items (Total) := Member;
         end;

      procedure Remove (Member : Connection_Id) is
         begin
            for I in 1..Total loop
               if Items (I) = Member then
                  Items (I) := Items (Total);
                  Total     := Total - 1;
                  return;
               end if;
            end loop;
         end;

      procedure Prune is
         Index : Positive := 1;
         begin
            while Index <= Total loop
               if Is_Live (Items (Index)) then
                  Index := Index + 1;
               else
                  Items (Index) := Items (Total);
                  Total         := Total - 1;
               end if;
            end loop;
         end;

      function Members return Member_Array is (Items (1..Total));

   end;

   procedure Add    (This : in out Group; Member : Connection_Id; Added : in out Boolean) is begin This.Add (Member, Added); end;
   procedure Remove (This : in out Group; Member : Connection_Id)                         is begin This.Remove (Member);     end;

   procedure Add (This : in out Group; Member : Connection_Id) is
      Added : Boolean;
      begin
         This.Add (Member, Added);
      end;

   procedure Send (This : in out Group; Text : Str_UTF8) is
      begin
         This.Prune;
         for Member of This.Members loop Send (Member, Text); end loop;
      end;

   procedure Send_Bytes (This : in out Group; Data : Str) is
      begin
         This.Prune;
         for Member of This.Members loop Send_Bytes (Member, Data); end loop;
      end;

   function Count (This : Group) return Natural is
      MEMBERS : constant Member_Array := This.Members;
      begin
         return Result : Natural := 0 do
            for Member of MEMBERS loop
               if Is_Live (Member) then Result := Result + 1; end if;
            end loop;
         end return;
      end;

   -------------------
   -- Event_Streams --
   -------------------
   procedure Begin_Events (Response : in out Http.Http_Response; Retry : Natural := 0) is
      begin
         Http.Begin_Stream (Response, "text/event-stream; charset=utf-8");
         Http.Set_Header   (Response, "Cache-Control",     "no-store");
         Http.Set_Header   (Response, "X-Accel-Buffering", "no");
         Response.Heartbeat := True;
         if Retry > 0 then Append (Response.Content, "retry: " & Sparrow.Image (Long (Retry)) & LF & LF); end if;
      end;

   function Single_Line (Text : Str) return Str is
      Result : Str (1..Text'Length);
      Last   : Natural := 0;
      begin
         for Symbol of Text loop
            if Symbol not in LF | CR then
               Last          := Last + 1;
               Result (Last) := Symbol;
            end if;
         end loop;
         return Result (1..Last);
      end;

   function Field (Name, Value : Str) return Str
      is (if Value'Length = 0 then "" else Name & ": " & Single_Line (Value) & LF);

   function Event (Data : Str_UTF8; Name : Str := ""; Id : Str := "") return Str_UTF8 is
      Into  : Buffer;
      Start : Positive := Data'First;
      begin
         Append (Into, Field ("event", Name) & Field ("id", Id));
         for I in Data'Range loop
            if Data (I) in LF | CR then
               if not (Data (I) = LF and then I > Data'First and then Data (I - 1) = CR) then
                  Append (Into, "data: " & Str (Data (Start..I - 1)) & LF);
               end if;
               Start := I + 1;
            end if;
         end loop;
         Append (Into, "data: " & Str (Data (Start..Data'Last)) & LF & LF);
         return Result : constant Str_UTF8 := Str_UTF8 (Content (Into)) do Free (Into); end return;
      end;

   procedure Send_Event (Target : Connection_Id; Data : Str_UTF8; Name : Str := ""; Id : Str := "") is
      begin Http.Send (Target, Event (Data, Name, Id)); end;

   procedure Send_Event (Audience : in out Http.Group; Data : Str_UTF8; Name : Str := ""; Id : Str := "") is
      begin Http.Send (Audience, Event (Data, Name, Id)); end;

   ----------------
   -- Websockets --
   ----------------
   HANDSHAKE_GUID : constant Str := "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
   KEY_LENGTH     : constant     := 24;
   WEBSOCKET_VERSION : constant Str := "13";
   SCHEME_MARK    : constant Str := "://";

   type Ptr_Endpoint is access all Endpoint;

   function To_Endpoint is new Unchecked_Conversion (System.Address, Ptr_Endpoint);

   function Accept_Key (Key : Str) return Str
      is (Sparrow.Base64_Encode (Crypto.Hash (Crypto.Sha1, Key & HANDSHAKE_GUID)));

   function Has_Item (List : Str; Separator : Char; Wanted : Str; Trimmed : Boolean) return Boolean is
      Start : Positive := List'First;
      begin
         for I in List'First..List'Last + 1 loop
            if I > List'Last or else List (I) = Separator then
               declare
                  ITEM : constant Str := (if Trimmed then Trim (List (Start..I - 1), Both) else Str'(List (Start..I - 1)));
               begin
                  if ITEM'Length > 0 and then Sparrow.Equal_Case_Insensitive (ITEM, Wanted) then return True; end if;
               end;
               Start := I + 1;
            end if;
         end loop;
         return False;
      end;

   function Has_Token (Value, Token : Str) return Boolean is (Has_Item (Value, ',', Token, Trimmed => True));

   function Origin_Allowed (Origin, Host, Allowed : Str) return Boolean
      is (declare
            MARK : constant Natural := Index (Origin, SCHEME_MARK);
          begin
            (if Origin'Length = 0 or else Allowed = "*" then True
             elsif Allowed'Length = 0
             then MARK > 0 and then Sparrow.Equal_Case_Insensitive (Origin (MARK + SCHEME_MARK'Length..Origin'Last), Host)
             else Has_Item (Allowed, ' ', Origin, Trimmed => False)));

   ---------------
   -- Endpoints --
   ---------------

   procedure Forward_Message (State   : System.Address;
                              Socket  : Connection_Id;
                              Message : Str;
                              Binary  : Boolean;
                              Context : Handler_Context) is
      TARGET : Endpoint renames To_Endpoint (State).all;
      begin
         TARGET.On_Message (TARGET.State, Socket, Message, Binary, Context);
      end;

   procedure Forward_Close (State : System.Address; Socket : Connection_Id) is
      TARGET : Endpoint renames To_Endpoint (State).all;
      begin
         if TARGET.On_Close /= null then TARGET.On_Close (TARGET.State, Socket); end if;
      end;

   procedure Answer (This : Socket_Upgrade; Request : Http_Request; Response : in out Http_Response) is
      KEY : constant Str := Http.Header (Request, "Sec-WebSocket-Key");
      begin
         if not Has_Token (Http.Header (Request, "Upgrade"), "websocket")
            or else not Has_Token (Http.Header (Request, "Connection"), "upgrade")
            or else KEY'Length /= KEY_LENGTH
         then
            Http.Send (Response, BAD_REQUEST, "A WebSocket handshake was expected.");
         elsif Http.Header (Request, "Sec-WebSocket-Version") /= WEBSOCKET_VERSION then
            Http.Set_Header (Response, "Sec-WebSocket-Version", WEBSOCKET_VERSION);
            Http.Fail (Response, UPGRADE_REQUIRED);
         elsif not Origin_Allowed (Http.Header (Request, "Origin"), Http.Header (Request, "Host"), This.Allowed_Origins.all)
         then
            Http.Fail (Response, FORBIDDEN);
         else
            Http.Clear (Response);
            Response.Status   := SWITCHING_PROTOCOLS;
            Response.Mode     := Http.Upgrade;
            Response.Endpoint := This.Number;
            Http.Set_Header (Response, "Upgrade",              "websocket");
            Http.Set_Header (Response, "Connection",           "Upgrade");
            Http.Set_Header (Response, "Sec-WebSocket-Accept", Accept_Key (KEY));
            if This.Handlers.On_Open /= null then
               This.Handlers.On_Open (This.Handlers.State, Http.Connection_Of (Request), Request);
            end if;
         end if;
      end;

   package Upgrade_Routes is new Object_Routes (Socket_Upgrade, Answer);

   function Serve (Handlers        : not null Endpoint_Access;
                   Run             : Placement := On_Worker;
                   Max_Message     : Positive  := 1_048_576;
                   Allowed_Origins : Str       := "") return Route_Handler is
      NUMBER : constant Positive := Delivery.Register ((State       => Handlers.all'Address,
                                                        On_Message  => Forward_Message'Access,
                                                        On_Close    => Forward_Close'Access,
                                                        Run         => Run,
                                                        Max_Message => Max_Message));
      begin
         return Upgrade_Routes.Route ((Handlers => Handlers, Number => NUMBER, Allowed_Origins => new Str'(Allowed_Origins)));
      end;

   ---------------
   -- Multipart --
   ---------------
   package Scanning renames Multipart_Scanning;

   MEDIA_TYPE      : constant Str := "multipart/form-data";
   MAX_BOUNDARY    : constant     := 70;
   MAX_HEAD        : constant     := 16_384;
   MAX_MARKER_LINE : constant     := 256;
   PIECE_LENGTH    : constant     := 65_536;
   BOUNDARY_TOKEN_BYTES     : constant     := 18;
   BOUNDARY_TOKEN_LENGTH    : constant     := 24;

   function Text_At (Text : Str; Item : Sparrow.Span) return Str renames Sparrow.Slice;

   function Boundary_Of (Content_Type : Str) return Str
      is (if Content_Type'Last > Scanning.MAX_INDEX then "" else Text_At (Content_Type, Scanning.Parameter (Content_Type, "boundary")));

   function Accepts (Request : Http.Http_Request; Boundary : Str) return Boolean
      is (Http.Has_Content_Type (Request, MEDIA_TYPE) and then Boundary'Length in 1..MAX_BOUNDARY);

   -----------
   -- Parts --
   -----------

   function Part_Of (Head : Str; Content : Str := ""; Path : Str := ""; Size : Long := 0) return Part
      is (declare
            FOUND     : constant Scanning.Part_Head := Scanning.Read_Head (Head);
            NAME      : constant Str                := Text_At (Head, FOUND.Name);
            FILE_NAME : constant Str                := Text_At (Head, FOUND.File_Name);
            KIND      : constant Str                := Text_At (Head, FOUND.Kind);
          begin
            (Name_Length => NAME'Length, File_Length => FILE_NAME'Length, Type_Length => KIND'Length,
             Content_Length => Content'Length, Path_Length => Path'Length, Name => NAME, File_Name => FILE_NAME,
             Content_Type => KIND, Content => Content, Path => Path, Size => Size));

   function Completed (Item : Part; Content : Str := ""; Path : Str := ""; Size : Long := 0) return Part
      is (Name_Length => Item.Name_Length, File_Length => Item.File_Length, Type_Length => Item.Type_Length,
          Content_Length => Content'Length, Path_Length => Path'Length, Name => Item.Name, File_Name => Item.File_Name,
          Content_Type => Item.Content_Type, Content => Content, Path => Path, Size => Size);

   procedure Parse (Request : Http.Http_Request; Into : in out Form; Valid : in out Boolean) is
      BOUNDARY : constant Str := Boundary_Of (Http.Header (Request, "Content-Type"));
      DATA     : constant Str := Http.Content (Request);
      MARKER   : constant Str := "--" & BOUNDARY;
      Position : Natural;
      begin
         Into  := (others => <>);
         Valid := False;
         if not Accepts (Request, BOUNDARY) or else DATA'Last > Scanning.MAX_INDEX then return; end if;
         Position := Scanning.Find (DATA, MARKER);
         if Position = 0 then return; end if;
         loop
            declare
               NEXT : constant Scanning.Step := Scanning.Next_Part (DATA, MARKER, Position);
            begin
               case NEXT.Kind is
                  when Scanning.Closed     => Valid := True; return;
                  when Scanning.Malformed  => return;
                  when Scanning.Part_Found =>
                     declare
                        CONTENT : constant Str  := Text_At (DATA, NEXT.Content);
                        ITEM    : constant Part := Part_Of (Text_At (DATA, NEXT.Head), CONTENT, Size => CONTENT'Length);
                     begin
                        if ITEM.Name'Length = 0 then return; end if;
                        Into.Parts.Append (ITEM);
                     end;
                     Position := NEXT.Next;
               end case;
            end;
         end loop;
      end;

   function Part_Count   (This : Form)                   return Natural is (Natural (This.Parts.Length));
   function Name         (This : Form; Index : Positive) return Str     is (This.Parts (Index).Name);
   function File_Name    (This : Form; Index : Positive) return Str     is (This.Parts (Index).File_Name);
   function Content_Type (This : Form; Index : Positive) return Str     is (This.Parts (Index).Content_Type);
   function Content      (This : Form; Index : Positive) return Str     is (This.Parts (Index).Content);
   function Saved_Path   (This : Form; Index : Positive) return Str     is (This.Parts (Index).Path);
   function Saved_Size   (This : Form; Index : Positive) return Long    is (This.Parts (Index).Size);

   function Find (This : Form; Name : Str) return Natural is
      begin
         for I in 1..Part_Count (This) loop
            if This.Parts (I).Name = Name then return I; end if;
         end loop;
         return 0;
      end;

   function Is_File (This : Form; Index : Natural) return Boolean is (Index > 0 and then This.Parts (Index).File_Name'Length > 0);

   function Has_File (This : Form; Name : Str) return Boolean is (Is_File (This, Find (This, Name)));

   function Field (This : Form; Name : Str; Default : Str_UTF8 := "") return Str_UTF8
      is (declare
            INDEX : constant Natural := Find (This, Name);
          begin
            (if INDEX = 0 or else Is_File (This, INDEX) or else not Sparrow.Valid_Utf8 (This.Parts (INDEX).Content) then Default
             else Str_UTF8 (This.Parts (INDEX).Content)));

   procedure Save (This : Form; Name : Str; Path : Str) is
      INDEX : constant Natural := Find (This, Name);
      File  : Sparrow.File_Handle;
      begin
         if INDEX = 0 then raise Name_Error with To_String ("no part named " & Name); end if;
         if This.Parts (INDEX).Path_Length > 0 then
            declare
               SAVED : constant Str := This.Parts (INDEX).Path;
            begin
               if Sparrow.Exists (Path) then Sparrow.Delete_File (Path); end if;
               if not Sparrow.Rename (SAVED, Path) then
                  Sparrow.Copy_File (SAVED, Path);
                  Sparrow.Delete_File (SAVED);
               end if;
            end;
         else
            File := Sparrow.Create_File (Path);
            Sparrow.Write_File (File, This.Parts (INDEX).Content);
            Sparrow.Close_File (File);
         end if;
      exception
         when others =>
            Sparrow.Close_File (File);
            raise;
      end;

   procedure Discard (This : Form) is
      begin
         for Item of This.Parts loop
            if Item.Path_Length > 0 and then Sparrow.Exists (Item.Path) then Sparrow.Delete_File (Item.Path); end if;
         end loop;
      end;

   ---------------
   -- Streaming --
   ---------------

   procedure Save_Stream (Request          : Http.Http_Request;
                          Directory        : Str;
                          Into             : in out Form;
                          Valid            : in out Boolean;
                          Max_Field_Length : Positive := 65_536;
                          Max_Parts        : Positive := 100) is

      type Stage       is (Preamble, After_Marker, Part_Head, Part_Content, Epilogue);
      type Part_Access is access Part;

      procedure Free is new Unchecked_Deallocation (Part, Part_Access);

      Field_Too_Long : exception;

      BOUNDARY  : constant Str := Boundary_Of (Http.Header (Request, "Content-Type"));
      MARKER    : constant Str := "--" & BOUNDARY;
      DELIMITER : constant Str := CRLF & MARKER;
      Window    : Buffer;
      At_End    : Boolean := False;
      Current   : Stage   := Preamble;
      Head      : Part_Access;
      Field     : Buffer;
      File      : Sparrow.File_Handle;
      Size      : Long    := 0;
      Path      : Sparrow.Ptr_Str;
      Found     : Natural;

      procedure Read_More is
         Piece : Str (1..PIECE_LENGTH);
         Last  : Natural;
         begin
            Bodies.Read (Request, Piece, Last);
            if Last < Piece'First then At_End := True; else Append (Window, Piece (1..Last)); end if;
         end;

      function New_Path return Str is
         Token : Str (1..BOUNDARY_TOKEN_LENGTH);
         Last  : Natural;
         begin
            Crypto.Random_Token (BOUNDARY_TOKEN_BYTES, Token, Last);
            return Sparrow.Compose (Directory, "upload-" & Token (1..Last));
         end;

      procedure Take_Content (Bytes : Str) is
         begin
            if Sparrow.Is_Open (File) then
               Sparrow.Write_File (File, Bytes);
               Size := Size + Bytes'Length;
            elsif Field.Length + Bytes'Length > Max_Field_Length then
               raise Field_Too_Long;
            else
               Append (Field, Bytes);
            end if;
         end;

      procedure End_Part is
         begin
            if Sparrow.Is_Open (File) then
               Sparrow.Close_File (File);
               Into.Parts.Append (Completed (Head.all, Path => Path.all, Size => Size));
               Free (Path);
            else
               Into.Parts.Append (Completed (Head.all, Content (Field), Size => Long (Field.Length)));
               Clear (Field);
            end if;
         end;

      procedure Release is
         begin
            Free (Window);
            Free (Field);
            Free (Head);
         end;

      procedure Clean_Up is
         begin
            Sparrow.Close_File (File);
            if Path /= null then
               if Sparrow.Exists (Path.all) then Sparrow.Delete_File (Path.all); end if;
               Free (Path);
            end if;
            Discard (Into);
            Into := (others => <>);
            Release;
         end;

      function Starts_With (Text : Str) return Boolean is (Window.Length >= 2 and then Window.Data (1..2) = Text);

      begin
         Into  := (others => <>);
         Valid := False;
         if not Accepts (Request, BOUNDARY) then return; end if;
         loop
            case Current is
               when Preamble =>
                  Found := Scanning.Find (Content (Window), MARKER);
                  if Found > 0 then
                     Consume (Window, Found - 1 + MARKER'Length);
                     Current := After_Marker;
                  elsif At_End then
                     exit;
                  else
                     if Window.Length > MARKER'Length then Consume (Window, Window.Length - MARKER'Length); end if;
                     Read_More;
                  end if;
               when After_Marker =>
                  Found := Scanning.Find (Content (Window), CRLF);
                  if Starts_With ("--") then
                     Current := Epilogue;
                  elsif Found > 0 then
                     exit when (for some Symbol of Window.Data (1..Found - 1) => Symbol not in ' ' | HT);
                     Consume (Window, Found + 1);
                     Current := Part_Head;
                  elsif At_End or else Window.Length > MAX_MARKER_LINE then
                     exit;
                  else
                     Read_More;
                  end if;
               when Part_Head =>
                  Found := (if Starts_With (CRLF) then 1 else Scanning.Find (Content (Window), CRLF & CRLF));
                  Found := (if Found <= 1 then Found else Found + 2);
                  if Found > 0 then
                     exit when Natural (Into.Parts.Length) = Max_Parts;
                     declare
                        ITEM : constant Part := Part_Of (Window.Data (1..Found - 1 - (if Found = 1 then 0 else 2)));
                     begin
                        exit when ITEM.Name'Length = 0;
                        Free (Head);
                        Head := new Part'(ITEM);
                     end;
                     Consume (Window, Found + 1);
                     if Head.File_Length > 0 then
                        Path := new Str'(New_Path);
                        File := Sparrow.Create_File (Path.all);
                        Size := 0;
                     end if;
                     Current := Part_Content;
                  elsif At_End or else Window.Length > MAX_HEAD then
                     exit;
                  else
                     Read_More;
                  end if;
               when Part_Content =>
                  Found := Scanning.Find (Content (Window), DELIMITER);
                  if Found > 0 then
                     Take_Content (Window.Data (1..Found - 1));
                     Consume (Window, Found - 1 + DELIMITER'Length);
                     End_Part;
                     Current := After_Marker;
                  elsif At_End then
                     exit;
                  else
                     if Window.Length >= DELIMITER'Length then
                        Take_Content (Window.Data (1..Window.Length - DELIMITER'Length + 1));
                        Consume (Window, Window.Length - DELIMITER'Length + 1);
                     end if;
                     Read_More;
                  end if;
               when Epilogue =>
                  Clear (Window);
                  if At_End then
                     Valid := True;
                     Release;
                     return;
                  end if;
                  Read_More;
            end case;
         end loop;
         Clean_Up;
      exception
         when Field_Too_Long =>
            Clean_Up;
         when others =>
            Clean_Up;
            raise;
      end;

   ----------
   -- Cors --
   ----------
   function Listed_In (Origin, Allowed : Str) return Boolean
      is (declare
            SPACE : constant Natural := Index (Allowed, ' ');
            LAST  : constant Natural := (if SPACE = 0 then Allowed'Last else SPACE - 1);
          begin
            Allowed (Allowed'First..LAST) = Origin
              or else (SPACE /= 0 and then Listed_In (Origin, Allowed (SPACE + 1..Allowed'Last))));

   function Listed (Origin, Allowed : Str) return Boolean
      is (Origin'Length > 0 and then (Allowed = "*" or else Listed_In (Origin, Allowed)));

   function Allow (Origins     : Str;
                   Methods     : Str     := "GET, POST, PUT, PATCH, DELETE";
                   Headers     : Str     := "Content-Type, Authorization";
                   Exposed     : Str     := "";
                   Credentials : Boolean := False;
                   Max_Age     : Natural := 600) return Policy
      is (if Credentials and then Origins = "*"
          then raise Program_Error with "CORS: credentials cannot be allowed to every origin"
          else (Origins     => new Str'(Origins),
                Methods     => new Str'(Methods),
                Headers     => new Str'(Headers),
                Exposed     => new Str'(Exposed),
                Credentials => Credentials,
                Max_Age     => Max_Age));

   procedure Apply (This : Policy; Request : Http_Request; Response : in out Http_Response) is
      ORIGIN : constant Str := Http.Header (Request, "Origin");
      begin
         Http.Set_Header (Response, "Vary", "Origin");
         if not Listed (ORIGIN, This.Origins.all) then return; end if;
         Http.Set_Header (Response, "Access-Control-Allow-Origin",
                               (if This.Origins.all = "*" and then not This.Credentials then "*" else ORIGIN));
         if This.Credentials then Http.Set_Header (Response, "Access-Control-Allow-Credentials", "true"); end if;
         if This.Exposed'Length > 0 then
            Http.Set_Header (Response, "Access-Control-Expose-Headers", This.Exposed.all);
         end if;
      end;

   procedure Answer_Preflight (Rules : Policy; Request : Http_Request; Response : in out Http_Response) is
      begin
         Http.Clear (Response);
         Response.Status := NO_CONTENT;
         Apply (Rules, Request, Response);
         if not Listed (Http.Header (Request, "Origin"), Rules.Origins.all) then return; end if;
         Http.Set_Header (Response, "Access-Control-Allow-Methods", Rules.Methods.all);
         Http.Set_Header (Response, "Access-Control-Allow-Headers", Rules.Headers.all);
         Http.Set_Header (Response, "Access-Control-Max-Age",       Sparrow.Image (Long (Rules.Max_Age)));
      end;

   procedure Answer_Shared (This : Shared_Route; Request : Http_Request; Response : in out Http_Response) is
      begin
         This.Action (Request, Response);
         Apply (This.Rules, Request, Response);
      end;

   package Preflight_Routes is new Object_Routes (Policy,       Answer_Preflight);
   package Shared_Routes    is new Object_Routes (Shared_Route, Answer_Shared);

   function Preflight (This : Policy)                            return Route_Handler is (Preflight_Routes.Route (This));
   function Share     (This : Policy; Action : not null Handler) return Route_Handler
      is (Shared_Routes.Route ((Rules => This, Action => Action)));

   ------------
   -- Limits --
   ------------
   use type Bucket_Store_Access;

   type Ptr_Bucket_Shards is access all Bucket_Shards;

   function To_Shards is new Unchecked_Conversion (System.Address, Ptr_Bucket_Shards);

   RATE_LIMITED : constant Telemetry.Counter :=
      Telemetry.New_Counter ("sparrow_http_rate_limited_total", "Requests answered 429 by a rate limit");

   -----------
   -- Shard --
   -----------

   protected body Shard is

      procedure Take (Key         : Str;
                      Rate        : Long_Float;
                      Burst       : Positive;
                      Max_Keys    : Natural;
                      Allowed     : in out Boolean;
                      Retry_After : in out Natural) is
         use Bucket_Maps;
         NOW      : constant Duration   := Sparrow.Monotonic;
         FULL     : constant Long_Float := Long_Float (Burst);
         POSITION : constant Cursor     := Buckets.Find (Key);

         function Refilled (Item : Bucket) return Long_Float
            is (Long_Float'Min (FULL, Item.Tokens + Rate * Long_Float (NOW - Item.Updated)));

         procedure Make_Room is
            Next   : Cursor := Buckets.First;
            Oldest : Cursor := No_Element;
            Here   : Cursor;
            begin
               while Has_Element (Next) loop
                  Here := Next;
                  Next := Bucket_Maps.Next (Next);
                  if Refilled (Element (Here)) >= FULL then
                     Buckets.Delete (Here);
                  elsif Oldest = No_Element or else Element (Here).Updated < Element (Oldest).Updated then
                     Oldest := Here;
                  end if;
               end loop;
               if Natural (Buckets.Length) >= Max_Keys and then Oldest /= No_Element then Buckets.Delete (Oldest); end if;
            end;

         FOUND   : constant Boolean    := POSITION /= No_Element;
         TOKENS  : constant Long_Float := (if FOUND then Refilled (Element (POSITION)) else FULL);
         CURRENT : constant Bucket     := (Tokens => (if TOKENS >= 1.0 then TOKENS - 1.0 else TOKENS), Updated => NOW);
         begin
            Allowed     := TOKENS >= 1.0;
            Retry_After := (if Allowed then 0 else Natural'Max (1, Natural (Ceiling ((1.0 - TOKENS) / Rate))));
            if FOUND then
               Buckets.Replace_Element (POSITION, CURRENT);
            else
               if Natural (Buckets.Length) >= Max_Keys then Make_Room; end if;
               Buckets.Insert (Key, CURRENT);
            end if;
         end;

   end;

   procedure Take_From_Shards (Context     : System.Address;
                               Key         : Str;
                               Rate        : Long_Float;
                               Burst       : Positive;
                               Allowed     : in out Boolean;
                               Retry_After : in out Natural) is
      use type Ada.Containers.Hash_Type;
      THIS : Bucket_Shards renames To_Shards (Context).all;
      begin
         THIS.Shards (Natural (Hash (Key) mod SHARD_COUNT)).Take
            (Key, Rate, Burst, (THIS.Max_Keys + SHARD_COUNT - 1) / SHARD_COUNT, Allowed, Retry_After);
      end;

   ------------
   -- Limits --
   ------------

   function Client_Key (Request : Http_Request) return Str is (Http.Client_Address (Request));

   function Memory_Buckets (Max_Keys : Positive) return Bucket_Store_Access is
      SHARDS : constant Ptr_Bucket_Shards := new Bucket_Shards (Max_Keys);
      begin
         return new Bucket_Store'(Context => SHARDS.all'Address, On_Take => Take_From_Shards'Access);
      end;

   function Per_Key (Rate     : Long_Float;
                     Burst    : Positive;
                     Key      : not null Key_Function;
                     Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                     Store    : Bucket_Store_Access := null) return Limit
      is ((Rate => Rate, Burst => Burst, Key => Key, Store => (if Store = null then Memory_Buckets (Max_Keys) else Store)));

   function Per_Client (Rate     : Long_Float;
                        Burst    : Positive;
                        Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                        Store    : Bucket_Store_Access := null) return Limit
      is (Per_Key (Rate, Burst, Client_Key'Access, Max_Keys, Store));

   procedure Take (This : Limit; Key : Str; Allowed : in out Boolean; Retry_After : in out Natural) is
      begin
         if This.Store = null then raise Program_Error with To_String ("a limit made without Per_Key or Per_Client"); end if;
         Take_From_Bucket (This.Store.all, Key, This.Rate, This.Burst, Allowed, Retry_After);
      end;

   procedure Check (This : Limit; Request : Http_Request; Response : in out Http_Response; Allowed : in out Boolean) is
      KEY         : constant Str := This.Key (Request);
      Retry_After : Natural;
      begin
         Allowed := True;
         if KEY /= "" then
            Take (This, KEY, Allowed, Retry_After);
            if not Allowed then
               Telemetry.Add (RATE_LIMITED);
               Http.Set_Header (Response, "Retry-After", Image (Retry_After));
               Http.Send (Response, TOO_MANY_REQUESTS, "too many requests: try again later");
            end if;
         end if;
      end;

   ------------
   -- Routes --
   ------------

   procedure Answer (This : Limited_Route; Request : Http_Request; Response : in out Http_Response) is
      Allowed : Boolean;
      begin
         Check (This.Rule, Request, Response, Allowed);
         if Allowed then Handle (This.Action, Request, Response); end if;
      end;

   package Limited_Routes is new Object_Routes (Limited_Route, Answer);

   function Wrap (This : Limit; Action : Route_Handler)    return Route_Handler
      is (Limited_Routes.Route ((Rule => This, Action => Action)));
   function Wrap (This : Limit; Action : not null Handler) return Route_Handler
      is (Wrap (This, Route_Handler'(Action => Action, others => <>)));

   ------------
   -- Health --
   ------------
   type Readiness_State is record
         Check : Readiness_Check;
      end record;

   type Ptr_Readiness_State is access all Readiness_State;

   function To_State is new Unchecked_Conversion (System.Address, Ptr_Readiness_State);

   procedure Uncached (Response : in out Http_Response) is
      begin
         Http.Set_Header (Response, "Cache-Control", "no-store");
      end;

   procedure Liveness (Request : Http_Request; Response : in out Http_Response) is
      begin
         Http.Send (Response, OK, "ok");
         Uncached (Response);
      end;

   procedure Metrics_Page (Request : Http_Request; Response : in out Http_Response) is
      begin
         Http.Begin_Content (Response, OK, Telemetry.METRICS_MEDIA_TYPE);
         Telemetry.Write_Metrics (Response.Content);
         Uncached (Response);
      end;

   function Passes (Check : Readiness_Check; Request : Http_Request) return Boolean is
      begin
         return Check = null or else Check (Request);
      exception when others =>
         return False;
      end;

   procedure Answer_Readiness (Context : System.Address; Request : Http_Request; Response : in out Http_Response) is
      begin
         if not Http.Is_Stopping and then Passes (To_State (Context).Check, Request)
         then Http.Send (Response, OK, "ready");
         else Http.Send (Response, SERVICE_UNAVAILABLE, "not ready");
         end if;
         Uncached (Response);
      end;

   function Readiness (Check : Readiness_Check) return Route_Handler
      is ((Run     => Answer_Readiness'Access,
           Context => Ptr_Readiness_State'(new Readiness_State'(Check => Check)).all'Address,
           others  => <>));

   procedure Add_Health_Routes (Routes : in out Router; Check : Readiness_Check := null) is
      begin
         Http.Add (Routes, Get, "/healthz", Liveness'Access,       Run => On_Reactor);
         Http.Add (Routes, Get, "/readyz",  Readiness (Check), Run => (if Check = null then On_Reactor else On_Worker));
         Http.Add (Routes, Get, "/metrics", Metrics_Page'Access,    Run => On_Reactor);
      end;

   ---------
   -- Log --
   ---------
   TRACEPARENT_LENGTH : constant := 55;
   TRACE_FIRST        : constant := 3;
   PARENT_FIRST       : constant := 36;
   FLAGS_FIRST        : constant := 53;
   SPAN_BYTES         : constant := 8;
   TRACE_BYTES        : constant := 16;

   ------------
   -- Traces --
   ------------

   function Request_Id (Trace : Trace_Context)     return Str is (Trace.Id (1..Trace.Id_Length));
   function Request_Id (Context : Handler_Context) return Str is (Request_Id (Context.Trace));
   function Request_Id (Request : Http_Request)    return Str is (Request_Id (Http.Trace (Request)));
   function Trace_Id   (Trace : Trace_Context)     return Str is (Trace.Trace_Id);
   function Span_Id    (Trace : Trace_Context)     return Str is (Trace.Span_Id);
   function Parent_Id  (Trace : Trace_Context)     return Str is (Trace.Parent_Id);

   function Trace_Fields (Trace : Trace_Context) return Telemetry.Fields
      is (if Trace.Id_Length = 0 then Telemetry.NO_FIELDS
          elsif Request_Id (Trace) = Trace.Trace_Id then Telemetry.Field ("request_id", Request_Id (Trace))
          else Telemetry.Field ("request_id", Request_Id (Trace)) & Telemetry.Field ("trace_id", Trace.Trace_Id));

   function Is_Hex    (Text : Str) return Boolean is (for all Symbol of Text => Symbol in '0'..'9' | 'a'..'f');
   function All_Zeros (Text : Str) return Boolean is (for all Symbol of Text => Symbol = '0');

   function Text_Part (Text : Str; From, Length : Natural) return Str
      is (Text (Text'First + From..Text'First + From + Length - 1));

   function Valid_Traceparent (Text : Str) return Boolean
      is (Text'Length = TRACEPARENT_LENGTH
            and then Text_Part (Text, 0, 3) = "00-"
            and then Text (Text'First + PARENT_FIRST - 1) = '-' and then Text (Text'First + FLAGS_FIRST - 1) = '-'
            and then Is_Hex (Text_Part (Text, TRACE_FIRST, 32)) and then not All_Zeros (Text_Part (Text, TRACE_FIRST, 32))
            and then Is_Hex (Text_Part (Text, PARENT_FIRST, 16)) and then not All_Zeros (Text_Part (Text, PARENT_FIRST, 16))
            and then Is_Hex (Text_Part (Text, FLAGS_FIRST, 2)));

   function Valid_Request_Id (Text : Str) return Boolean
      is (Text'Length in 1..Request_Id_Text'Length
            and then (for all Symbol of Text => Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '_' | '.' | ':' | '@' | '/'));

   function Random_Hex (Byte_Count : Positive) return Str is
      Bytes : Str (1..Byte_Count);
      begin
         Crypto.Fill_Random (Bytes);
         return Crypto.To_Hex (Bytes);
      end;

   function Start_Trace (Request_Id_Header, Traceparent_Header : Str; Trust_Callers : Boolean := True) return Trace_Context is
      CALLED : constant Boolean := Trust_Callers and then Valid_Traceparent (Traceparent_Header);
      Result : Trace_Context;
      begin
         Result.Span_Id := Random_Hex (SPAN_BYTES);
         if CALLED then
            Result.Trace_Id  := Text_Part (Traceparent_Header, TRACE_FIRST, 32);
            Result.Parent_Id := Text_Part (Traceparent_Header, PARENT_FIRST, 16);
            Result.Sampled   :=
               Traceparent_Header (Traceparent_Header'First + FLAGS_FIRST + 1) in '1' | '3' | '5' | '7' | '9' | 'b' | 'd' | 'f';
         else
            Result.Trace_Id := Random_Hex (TRACE_BYTES);
            Result.Sampled  := Http.Sampled_By_Ratio (Result.Trace_Id);
         end if;
         declare
            ID : constant Str :=
               (if Trust_Callers and then Valid_Request_Id (Request_Id_Header) then Request_Id_Header else Result.Trace_Id);
         begin
            Result.Id_Length                := ID'Length;
            Result.Id (1..Result.Id_Length) := ID;
         end;
         return Result;
      end;

   function Trace_Headers (Request : Http_Request) return Str is (Trace_Headers (Http.Context (Request)));

   function Trace_Headers (Context : Handler_Context) return Str
      is (declare
            TRACE : Trace_Context renames Context.Trace;
          begin
            (if TRACE.Id_Length = 0 then ""
             else "traceparent: 00-" & TRACE.Trace_Id & "-" & TRACE.Span_Id & "-" & (if TRACE.Sampled then "01" else "00")
                  & LF & "X-Request-Id: " & Request_Id (TRACE)));

   -----------
   -- Lines --
   -----------

   procedure Write (Level   : Telemetry.Log_Level;
                    Context : Handler_Context;
                    Message : Str;
                    First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields) is
      begin
         if Telemetry.Log_Enabled (Level) then
            Telemetry.Log (Level, Message, Trace_Fields (Context.Trace) & First & Second & Third & Fourth & Fifth & Sixth);
         end if;
      end;

   procedure Log_Debug   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Debug_Level,   Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;
   procedure Log_Info    (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Info_Level,    Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;
   procedure Log_Warning (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Warning_Level, Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;
   procedure Log_Error   (Context : Handler_Context; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Error_Level,   Context, Message, First, Second, Third, Fourth, Fifth, Sixth); end;

   procedure Log_Debug   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Debug_Level,   Http.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;
   procedure Log_Info    (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Info_Level,    Http.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;
   procedure Log_Warning (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Warning_Level, Http.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;
   procedure Log_Error   (Request : Http_Request; Message : Str; First, Second, Third, Fourth, Fifth, Sixth : Telemetry.Fields := Telemetry.NO_FIELDS) is
      begin Write (Telemetry.Error_Level,   Http.Context (Request), Message, First, Second, Third, Fourth, Fifth, Sixth); end;

   -----------
   -- Spans --
   -----------
   FULL_RANGE    : constant := 2 ** 56;
   SAMPLE_DIGITS : constant := 14;

   Active_Exporter : Exporter    := null;
   Threshold       : Unsigned_64 := 0 with Atomic;

   function Now return Unix_Nanoseconds is (Unix_Nanoseconds (Sparrow.Now_Nanoseconds));

   procedure Set_Exporter (Export : Exporter; Sample_Ratio : Long_Float := 1.0) is
      begin
         Threshold       := Unsigned_64 (Floor (Sample_Ratio * Long_Float (FULL_RANGE)));
         Active_Exporter := Export;
      end;

   function Recording (Trace : Trace_Context) return Boolean is (Trace.Sampled and then Active_Exporter /= null);

   function Hex_Number (Text : Str) return Unsigned_64
      is (if Text'Length = 0 then 0
          else Hex_Number (Text (Text'First..Text'Last - 1)) * 16
               + Unsigned_64 (Integer'Max (0, Sparrow.Hex_Value (Text (Text'Last)))));

   function Sampled_By_Ratio (Trace_Id : Str) return Boolean
      is (Threshold /= 0 and then Trace_Id'Length >= SAMPLE_DIGITS
            and then Hex_Number (Trace_Id (Trace_Id'Last - SAMPLE_DIGITS + 1..Trace_Id'Last)) < Threshold);

   procedure Finish (Item : Finished_Span) is
      EXPORT : constant Exporter := Active_Exporter;
      begin
         if EXPORT /= null and then Item.Trace.Sampled then EXPORT (Item); end if;
      end;

   procedure Put_Text (Into : in out Str; Length : in out Natural; Text : Str) is
      begin
         Length                                    := Natural'Min (Text'Length, Into'Length);
         Into                                      := (others => ' ');
         Into (Into'First..Into'First + Length - 1) := Text (Text'First..Text'First + Length - 1);
      end;

   ----------
   -- Span --
   ----------

   function Start_Span (Context : Handler_Context; Name : Str) return Trace_Span is
      begin
         return Result : Trace_Span do
            Result.Within := Context;
            if Recording (Context.Trace) then
               declare
                  Bytes : Str (1..SPAN_BYTES);
               begin
                  Crypto.Fill_Random (Bytes);
                  Result.Within.Trace.Parent_Id := Context.Trace.Span_Id;
                  Result.Within.Trace.Span_Id   := Crypto.To_Hex (Bytes);
               end;
               Result.Records      := True;
               Result.Item.Trace   := Result.Within.Trace;
               Result.Item.Kind    := Internal;
               Put_Text (Result.Item.Name, Result.Item.Name_Length, Name);
               Result.Item.Started := Now;
            end if;
         end return;
      end;

   function  Start_Span   (Request : Http_Request; Name : Str) return Trace_Span is (Start_Span (Http.Context (Request), Name));
   function  Context (This : Trace_Span) return Handler_Context            is (This.Within);
   procedure Fail    (This : in out Trace_Span)                            is begin This.Item.Failed := True; end;

   procedure Finalize (This : in out Trace_Span) is
      begin
         if not This.Records then return; end if;
         This.Records    := False;
         This.Item.Ended := Now;
         Finish (This.Item);
      end;

   ------------
   -- Server --
   ------------

   procedure Run (Settings : Configuration;
                  Routes   : Router;
                  Hooks    : Worker_Hooks                := NO_HOOKS;
                  Security : access constant Tls_Context := null) is
      begin
         Servers.Run (Settings, Routes, Hooks, (if Security = null then null else Security.Inner'Access));
      end;

   procedure Stop                                                               is begin Servers.Stop; end;
   function  Is_Stopping                                         return Boolean is (Servers.Is_Stopping);
   function  From_Environment (Defaults : Configuration := (others => <>)) return Configuration
      is (Servers.From_Environment (Defaults));

   -----------------------------
   -- Internal Package Bodies --
   -----------------------------

   package body Hpack is
      use Interfaces;
      use Hpack_Tables;

      LARGEST_INTEGER : constant := 2 ** 28;
      ENTRY_OVERHEAD  : constant := 32;
      MAX_CODE_BITS   : constant := 30;
      STATUS_ENTRY    : constant := 8;
      INDEXED         : constant := 128;
      INCREMENTAL     : constant := 64;
      SIZE_UPDATE     : constant := 32;

      -------------------
      -- Dynamic Table --
      -------------------

      function Entry_At (This : Decoder; Offset : Natural) return Table_Entry
         is (This.Entries (This.Newest - Entry_Position'Mod (Offset)));

      procedure Evict_Oldest (This : in out Decoder) is
         OLDEST : constant Table_Entry := Entry_At (This, This.Count - 1);
         FREED  : constant Natural     := OLDEST.Name_Length + OLDEST.Value_Length + ENTRY_OVERHEAD;
         begin
            This.Count := This.Count - 1;
            This.Size  := (if This.Count = 0 or else This.Size < FREED then 0 else This.Size - FREED);
         end;

      procedure Make_Room (This : in out Decoder; Needed : Natural) is
         begin
            while This.Count > 0 and then This.Size > This.Max_Size - Natural'Min (Needed, This.Max_Size) loop
               Evict_Oldest (This);
            end loop;
            if This.Count = 0 then This.Size := 0; end if;
         end;

      procedure Insert (This : in out Decoder; Name, Value : Str) is
         procedure Put (Text : Str) is
            begin
               for Item of Text loop
                  This.Bytes (This.Next_Byte) := Item;
                  This.Next_Byte              := This.Next_Byte + 1;
               end loop;
            end;
         begin
            if Name'Length > TABLE_CAPACITY
               or else Value'Length > TABLE_CAPACITY - Name'Length
               or else Name'Length + Value'Length + ENTRY_OVERHEAD > This.Max_Size
            then
               This.Count := 0;
               This.Size  := 0;
               return;
            end if;
            declare
               NEEDED : constant Table_Size := Name'Length + Value'Length + ENTRY_OVERHEAD;
            begin
               Make_Room (This, NEEDED);
               if This.Count = MAX_ENTRIES then Evict_Oldest (This); end if;
               This.Newest                := This.Newest + 1;
               This.Entries (This.Newest) := (Start => This.Next_Byte, Name_Length => Name'Length, Value_Length => Value'Length);
               Put (Name);
               Put (Value);
               This.Count := This.Count + 1;
               This.Size  := Table_Size'Min (This.Size + Natural'Min (NEEDED, TABLE_CAPACITY - This.Size), TABLE_CAPACITY);
            end;
         end;

      --------------
      -- Encoding --
      --------------

      procedure Encode_Integer (Into : in out Buffer; Value : Natural; Prefix_Bits : Positive; Flags : Natural) is
         LIMIT : constant Natural := 2 ** Prefix_Bits - 1;
         Rest  : Natural          := Value - Natural'Min (Value, LIMIT);
         begin
            if Value < LIMIT then
               Append (Into, Char'Val ((Flags + Value) mod 256));
            else
               Append (Into, Char'Val ((Flags + LIMIT) mod 256));
               while Rest >= 128 loop
                  Append (Into, Char'Val (Rest mod 128 + 128));
                  Rest := Rest / 128;
               end loop;
               Append (Into, Char'Val (Rest));
            end if;
         end;

      procedure Encode_String (Into : in out Buffer; Text : Str) is
         begin
            Encode_Integer (Into, Text'Length, 7, 0);
            Append (Into, Text);
         end;

      function Static_Name (Index : Static_Index) return Str
         is (STATIC_TEXT (STATIC_ENTRIES (Index).Name_First..STATIC_ENTRIES (Index).Name_Last));

      function Numeral (Value : Natural) return Char is (Char'Val (Char'Pos ('0') + Value mod 10));

      procedure Encode_Status (Into : in out Buffer; Status : Status_Code) is
         INDEX : constant Natural :=
            (case Status is
               when 200    => 8,
               when 204    => 9,
               when 206    => 10,
               when 304    => 11,
               when 400    => 12,
               when 404    => 13,
               when 500    => 14,
               when others => 0);
         CODE  : constant Natural := Natural (Status);
         begin
            if INDEX > 0 then
               Encode_Integer (Into, INDEX, 7, INDEXED);
            else
               Encode_Integer (Into, STATUS_ENTRY, 4, 0);
               Append (Into, Str'(Char'Val (3), Numeral (CODE / 100), Numeral (CODE / 10), Numeral (CODE)));
            end if;
         end;

      procedure Encode_Field (Into : in out Buffer; Name, Value : Str) is
         Index : Natural := 0;
         begin
            for Candidate in Static_Index loop
               if STATIC_ENTRIES (Candidate).Name_First in STATIC_TEXT'Range
                  and then STATIC_ENTRIES (Candidate).Name_Last in STATIC_TEXT'Range
                  and then Static_Name (Candidate) = Name
               then
                  Index := Natural (Candidate);
                  exit;
               end if;
            end loop;
            Encode_Integer (Into, Index, 4, 0);
            if Index = 0 then Encode_String (Into, Name); end if;
            Encode_String (Into, Value);
         end;

      --------------
      -- Decoding --
      --------------

      procedure Decode_Huffman (Source : Str; Text : in out Str; Last : in out Natural; Result : in out Outcome) is
         Code   : Unsigned_32 := 0;
         Length : Natural     := 0;
         begin
            Result := Decoded;
            for Byte of Source loop
               for Bit in reverse 0..7 loop
                  Code   := Code * 2 + Unsigned_32 (Char'Pos (Byte) / 2 ** Bit mod 2);
                  Length := Length + 1;
                  if Length >= Code_Length'First
                     and then Code >= Unsigned_32 (FIRST_CODE (Length))
                     and then Code - Unsigned_32 (FIRST_CODE (Length)) < Unsigned_32 (CODE_COUNT (Length))
                  then
                     declare
                        POSITION : constant Natural := FIRST_SYMBOL (Length) + Natural (Code - Unsigned_32 (FIRST_CODE (Length)));
                     begin
                        if POSITION > Symbol'Last or else BY_CODE (POSITION) = END_OF_STRING then
                           Result := Malformed;
                           return;
                        elsif Last = Text'Last then
                           Result := Too_Large;
                           return;
                        end if;
                        Last        := Last + 1;
                        Text (Last) := Char'Val (BY_CODE (POSITION));
                        Code        := 0;
                        Length      := 0;
                     end;
                  elsif Length = MAX_CODE_BITS then
                     Result := Malformed;
                     return;
                  end if;
               end loop;
            end loop;
            if Length > 7 or else Code /= Shift_Left (1, Length) - 1 then Result := Malformed; end if;
         end;

      procedure Decode (This      : in out Decoder;
                        Block     : Str;
                        Text      : in out Str;
                        Text_Last : in out Natural;
                        Fields    : in out Field_Array;
                        Count     : in out Natural;
                        Result    : in out Outcome) is
         SCALE    : constant array (0..3) of Natural := (1, 2 ** 7, 2 ** 14, 2 ** 21);
         Position : Natural := Block'First;
         Seen     : Boolean := False;
         Prefix   : Natural;
         Index    : Natural;
         Valid    : Boolean;
         Current  : Field;

         procedure Read_Integer (Prefix_Bits : Positive; Value : in out Natural; Valid : in out Boolean) is
            LIMIT : constant Natural := 2 ** Prefix_Bits - 1;
            Step  : Natural range 0..3 := 0;
            Byte  : Natural;
            begin
               Value    := Char'Pos (Block (Position)) mod (LIMIT + 1);
               Position := Position + 1;
               Valid    := True;
               if Value < LIMIT then return; end if;
               loop
                  Valid := Position <= Block'Last;
                  if not Valid then return; end if;
                  Byte     := Char'Pos (Block (Position));
                  Position := Position + 1;
                  Valid    := Byte mod 128 * SCALE (Step) <= LARGEST_INTEGER - Value;
                  if not Valid then return; end if;
                  Value := Value + Byte mod 128 * SCALE (Step);
                  exit when Byte < 128;
                  Valid := Step < 3;
                  if not Valid then return; end if;
                  Step := Step + 1;
               end loop;
            end;

         procedure Append_Text (Source : Str; Status : in out Outcome) with Inline is
            begin
               if Source'Length > Text'Last - Text_Last then
                  Status := Too_Large;
               else
                  Text (Text_Last + 1..Text_Last + Source'Length) := Source;
                  Text_Last                                       := Text_Last + Source'Length;
                  Status                                          := Decoded;
               end if;
            end;

         procedure Read_String (Status : in out Outcome) is
            HUFFMAN : constant Boolean := Char'Pos (Block (Position)) >= 128;
            Length  : Natural;
            Valid   : Boolean;
            begin
               Read_Integer (7, Length, Valid);
               if not Valid or else Length > Block'Last + 1 - Position then
                  Status := Malformed;
                  return;
               end if;
               declare
                  FIRST : constant Positive := Position;
                  LAST  : constant Natural  := Position + Length - 1;
               begin
                  Position := Position + Length;
                  if HUFFMAN then
                     Decode_Huffman (Block (FIRST..LAST), Text, Text_Last, Status);
                  else
                     Append_Text (Block (FIRST..LAST), Status);
                  end if;
               end;
            end;

         procedure Copy_Entry (Index : Positive; Value_Part : Boolean; Status : in out Outcome) is
            begin
               if Index <= STATIC_SIZE then
                  declare
                     ITEM  : constant Static_Entry := STATIC_ENTRIES (Static_Index (Index));
                     FIRST : constant Natural      := (if Value_Part then ITEM.Value_First else ITEM.Name_First);
                     LAST  : constant Natural      := (if Value_Part then ITEM.Value_Last else ITEM.Name_Last);
                  begin
                     if LAST < FIRST then
                        Status := Decoded;
                     elsif FIRST not in STATIC_TEXT'Range or else LAST not in STATIC_TEXT'Range then
                        Status := Malformed;
                     else
                        Append_Text (STATIC_TEXT (FIRST..LAST), Status);
                     end if;
                  end;
               elsif Index - STATIC_SIZE > This.Count then
                  Status := Malformed;
               else
                  declare
                     ITEM   : constant Table_Entry   := Entry_At (This, Index - STATIC_SIZE - 1);
                     START  : constant Ring_Position :=
                        (if Value_Part then ITEM.Start + Ring_Position'Mod (ITEM.Name_Length) else ITEM.Start);
                     LENGTH : constant Table_Size    := (if Value_Part then ITEM.Value_Length else ITEM.Name_Length);
                  begin
                     if LENGTH > Text'Last - Text_Last then
                        Status := Too_Large;
                        return;
                     end if;
                     for Offset in 0..LENGTH - 1 loop
                        Text_Last        := Text_Last + 1;
                        Text (Text_Last) := This.Bytes (START + Ring_Position'Mod (Offset));
                     end loop;
                     Status := Decoded;
                  end;
               end if;
            end;

         procedure Read_Part (Indexed : Boolean; Value_Part : Boolean; First : in out Positive; Last : in out Natural) with Inline is
            begin
               First := Text_Last + 1;
               if Indexed then
                  Copy_Entry (Index, Value_Part, Result);
               elsif Position > Block'Last then
                  Result := Malformed;
               else
                  Read_String (Result);
               end if;
               Last := Text_Last;
            end;

         begin
            Text      := (others => ' ');
            Text_Last := 0;
            Fields    := (others => (others => <>));
            Count     := 0;
            Result    := Decoded;
            while Position in Block'Range loop
               Prefix := Char'Pos (Block (Position));
               if Prefix in SIZE_UPDATE..INCREMENTAL - 1 then
                  Read_Integer (5, Index, Valid);
                  if Seen or else not Valid or else Index > TABLE_CAPACITY then
                     Result := Malformed;
                     return;
                  end if;
                  This.Max_Size := Index;
                  Make_Room (This, 0);
               else
                  if Count = Fields'Last then
                     Result := Too_Large;
                     return;
                  end if;
                  Seen := True;
                  Read_Integer ((if Prefix >= INDEXED then 7 elsif Prefix >= INCREMENTAL then 6 else 4), Index, Valid);
                  if not Valid or else (Prefix >= INDEXED and then Index = 0) then
                     Result := Malformed;
                     return;
                  end if;
                  Read_Part (Index > 0, Value_Part => False, First => Current.Name_First, Last => Current.Name_Last);
                  if Result /= Decoded then return; end if;
                  Read_Part (Prefix >= INDEXED, Value_Part => True, First => Current.Value_First, Last => Current.Value_Last);
                  if Result /= Decoded then return; end if;
                  Count          := Count + 1;
                  Fields (Count) := Current;
                  if Prefix in INCREMENTAL..INDEXED - 1 then
                     Insert (This, Text (Current.Name_First..Current.Name_Last), Text (Current.Value_First..Current.Value_Last));
                  end if;
               end if;
            end loop;
         end;

   end;

   package body Frames is
      use Interfaces;

      PROTOCOL_ERROR  : constant := 1002;
      TOO_BIG         : constant := 1009;
      MASK_LENGTH     : constant := 4;
      MAX_CONTROL     : constant := 125;
      SHORT_LENGTH    : constant := 126;
      WIDE_LENGTH     : constant := 127;
      SHORT_FRAME     : constant Frame_Head := (Outcome => Short);
      REFUSED_FRAME   : constant Frame_Head := (Outcome => Refused, Close_Code => PROTOCOL_ERROR);
      TOO_BIG_FRAME   : constant Frame_Head := (Outcome => Refused, Close_Code => TOO_BIG);

      function Byte (Data : Str; Offset : Natural) return Natural is (Char'Pos (Data (Data'First + Offset)));

      function Extended_Length (Data : Str; Largest : Natural; Offset : Natural := 2; Sum : Unsigned_64 := 0)
         return Unsigned_64
         is (if Offset = 10 or else Sum > Unsigned_64 (Largest) then Sum
             else Extended_Length (Data, Largest, Offset + 1, Sum * 256 + Unsigned_64 (Byte (Data, Offset))));

      function Read_Head (Data : Str; Largest : Natural) return Frame_Head
         is (if Data'Length < 2 then SHORT_FRAME
             else (declare
                     FIRST  : constant Natural := Byte (Data, 0);
                     SECOND : constant Natural := Byte (Data, 1);
                     FINAL  : constant Boolean := FIRST >= 16#80#;
                     KIND   : constant Opcode  := FIRST mod 16;
                     SHORT  : constant Natural := SECOND mod 128;
                     HEADER : constant Natural :=
                       (case SHORT is when SHORT_LENGTH => 4, when WIDE_LENGTH => 10, when others => 2);
                   begin
                     (if FIRST / 16 mod 8 /= 0 or else SECOND < 16#80# then REFUSED_FRAME
                      elsif Data'Length < HEADER then SHORT_FRAME
                      else (declare
                              WIDE   : constant Unsigned_64 :=
                                (case SHORT is
                                   when SHORT_LENGTH => Unsigned_64 (Byte (Data, 2) * 256 + Byte (Data, 3)),
                                   when WIDE_LENGTH  => Extended_Length (Data, Largest),
                                   when others       => Unsigned_64 (SHORT));
                            begin
                              (if WIDE > Unsigned_64 (Largest) then TOO_BIG_FRAME
                               elsif KIND >= CLOSE and then (WIDE > MAX_CONTROL or else not FINAL) then REFUSED_FRAME
                               else (Outcome        => Whole_Head,
                                     Final          => FINAL,
                                     Kind           => KIND,
                                     Payload_First  => Data'First + HEADER + MASK_LENGTH,
                                     Payload_Length => Natural (WIDE)))))));

      function Unmasked (Data : Str; Head : Frame_Head) return Str
         is (declare
               MASK : constant Positive := Head.Payload_First - MASK_LENGTH;
             begin
               Str'(for I in 1..Head.Payload_Length =>
                      Char'Val (Unsigned_8 (Char'Pos (Data (Head.Payload_First - 1 + I)))
                                 xor Unsigned_8 (Char'Pos (Data (MASK + (I - 1) mod MASK_LENGTH))))));

   end;

   package body Http_2 is
      use Interfaces;

      use type Hpack.Outcome;

      CRLF : constant Str := CR & LF;

      DATA_FRAME          : constant := 0;
      HEADERS_FRAME       : constant := 1;
      PRIORITY_FRAME      : constant := 2;
      RESET_FRAME         : constant := 3;
      SETTINGS_FRAME      : constant := 4;
      PUSH_PROMISE_FRAME  : constant := 5;
      PING_FRAME          : constant := 6;
      GOAWAY_FRAME        : constant := 7;
      WINDOW_UPDATE_FRAME : constant := 8;
      CONTINUATION_FRAME  : constant := 9;

      END_STREAM_FLAG  : constant := 16#01#;
      ACK_FLAG         : constant := 16#01#;
      END_HEADERS_FLAG : constant := 16#04#;
      PADDED_FLAG      : constant := 16#08#;
      PRIORITY_FLAG    : constant := 16#20#;

      type Error_Code is new Unsigned_32;
      NO_ERROR            : constant Error_Code := 16#0#;
      PROTOCOL_ERROR      : constant Error_Code := 16#1#;
      FLOW_CONTROL_ERROR  : constant Error_Code := 16#3#;
      STREAM_CLOSED       : constant Error_Code := 16#5#;
      FRAME_SIZE_ERROR    : constant Error_Code := 16#6#;
      REFUSED_STREAM      : constant Error_Code := 16#7#;
      COMPRESSION_ERROR   : constant Error_Code := 16#9#;
      ENHANCE_YOUR_CALM   : constant Error_Code := 16#B#;

      SETTINGS_ENABLE_PUSH            : constant := 2;
      SETTINGS_MAX_CONCURRENT_STREAMS : constant := 3;
      SETTINGS_INITIAL_WINDOW_SIZE    : constant := 4;
      SETTINGS_MAX_FRAME_SIZE         : constant := 5;
      SETTINGS_MAX_HEADER_LIST_SIZE   : constant := 6;

      STREAM_WINDOW  : constant := 262_144;
      DEFAULT_WINDOW : constant := 65_535;

      MAX_RESETS_PER_SECOND : constant := 200;

      type Byte is mod 256;

      function Byte_At (Text : Str; Position : Positive) return Byte is (Char'Pos (Text (Position)));

      function Number_At (Text : Str; Position : Positive) return Unsigned_32
         is (Shift_Left (Unsigned_32 (Byte_At (Text, Position)) and 16#7F#, 24)
               or Shift_Left (Unsigned_32 (Byte_At (Text, Position + 1)), 16)
               or Shift_Left (Unsigned_32 (Byte_At (Text, Position + 2)), 8)
               or Unsigned_32 (Byte_At (Text, Position + 3)));

      --------------------
      -- Writing Frames --
      --------------------

      procedure Append_Frame_Head (Output : in out Buffer; Length : Natural; Kind : Byte; Flags : Byte; Stream : Stream_Id) is
         begin
            Append (Output, Char'Val (Length / 2 ** 16));
            Append (Output, Char'Val (Length / 2 ** 8 mod 256));
            Append (Output, Char'Val (Length mod 256));
            Append (Output, Char'Val (Kind));
            Append (Output, Char'Val (Flags));
            Append_Big_Endian (Output, Unsigned_32 (Stream));
         end;

      procedure Append_Reset (Output : in out Buffer; Stream : Stream_Id; Code : Error_Code) is
         begin
            Append_Frame_Head (Output, 4, RESET_FRAME, 0, Stream);
            Append_Big_Endian (Output, Unsigned_32 (Code));
         end;

      procedure Append_Window_Update (Output : in out Buffer; Stream : Stream_Id; Increment : Positive) is
         begin
            Append_Frame_Head (Output, 4, WINDOW_UPDATE_FRAME, 0, Stream);
            Append_Big_Endian (Output, Unsigned_32 (Increment));
         end;

      procedure Append_Goaway (Output : in out Buffer; Last_Stream : Stream_Id; Code : Error_Code) is
         begin
            Append_Frame_Head (Output, 8, GOAWAY_FRAME, 0, 0);
            Append_Big_Endian (Output, Unsigned_32 (Last_Stream));
            Append_Big_Endian (Output, Unsigned_32 (Code));
         end;

      ----------------------
      -- Lanes And Events --
      ----------------------

      procedure Push_Event (This : in out Session; Item : Event; Output : in out Buffer);

      procedure Fail (This : in out Session; Code : Error_Code; Output : in out Buffer) is
         begin
            if not This.Failed then
               Append_Goaway (Output, This.Last_Client_Stream, Code);
            end if;
            This.Failed := True;
         end;

      procedure Push_Event (This : in out Session; Item : Event; Output : in out Buffer) is
         begin
            if This.Event_Count = MAX_EVENTS then
               Fail (This, ENHANCE_YOUR_CALM, Output);
               return;
            end if;
            This.Events (This.First_Event + Event_Position'Mod (This.Event_Count)) := Item;
            This.Event_Count := This.Event_Count + 1;
         end;

      procedure Report (This : in out Session; Kind : Event_Kind; Place : Lane; Output : in out Buffer) is
         begin
            Push_Event (This, (Kind => Kind, Place => Place, Stream => This.Streams (Place).Id, Status => OK), Output);
         end;

      function Find (This : Session; Stream : Stream_Id) return Natural is
         begin
            if Stream = 0 then
               return 0;
            end if;
            for Place in Lane loop
               if This.Streams (Place).Id = Stream then
                  return Place;
               end if;
            end loop;
            return 0;
         end;

      function Place_Of (This : Session; Stream : Stream_Id) return Natural is (Find (This, Stream));

      function Holds (This : Session; Place : Lane; Stream : Stream_Id) return Boolean
         is (Stream /= 0 and then This.Streams (Place).Id = Stream);

      procedure Close_Lane (This : in out Session; Place : Lane; Notify : Boolean; Output : in out Buffer) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            if Item.Id = 0 then
               return;
            end if;
            if Notify and then Item.Reported then
               Report (This, Stream_Reset, Place, Output);
            end if;
            Free (Item.Head);
            Free (Item.Content);
            Free (Item.Output);
            Item := (others => <>);
            if This.Open_Count > 0 then
               This.Open_Count := This.Open_Count - 1;
            end if;
         end;

      procedure Reset_Stream (This : in out Session; Stream : Stream_Id; Code : Error_Code; Output : in out Buffer) is
         PLACE : constant Natural := Find (This, Stream);
         begin
            Append_Reset (Output, Stream, Code);
            if PLACE /= 0 then
               Close_Lane (This, PLACE, Notify => True, Output => Output);
            end if;
         end;

      procedure Response_Done (This : in out Session; Place : Lane; Output : in out Buffer) is
         begin
            This.Streams (Place).Sending := False;
            if This.Streams (Place).Receiving then
               Append_Reset (Output, This.Streams (Place).Id, NO_ERROR);
            end if;
            Close_Lane (This, Place, Notify => False, Output => Output);
         end;

      procedure Refuse (This : in out Session; Place : Lane; Status : Status_Code; Output : in out Buffer) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            Item.Discarding := True;
            Item.Reported   := True;
            Free (Item.Content);
            Push_Event (This, (Kind => Refused, Place => Place, Stream => Item.Id, Status => Status), Output);
         end;

      procedure Credit_Stream (This : in out Session; Place : Lane; Count : Natural; Output : in out Buffer) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            if Count > 0 and then Item.Receiving
               and then Item.Receive_Window <= LARGEST_WINDOW - Long (Count)
            then
               Item.Receive_Window := Item.Receive_Window + Long (Count);
               Append_Window_Update (Output, Item.Id, Count);
            end if;
         end;

      procedure End_Request (This : in out Session; Place : Lane; Output : in out Buffer) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            Item.Receiving := False;
            if Item.Declared_Length >= 0 and then Item.Declared_Length /= Item.Received_Total then
               Reset_Stream (This, Item.Id, PROTOCOL_ERROR, Output);
               return;
            end if;
            if Item.Discarding then
               if not Item.Sending then
                  Close_Lane (This, Place, Notify => False, Output => Output);
               end if;
               return;
            end if;
            case Item.Handling is
               when Buffered  => Report (This, Request_Ready, Place, Output);
               when Streamed  => Report (This, Body_Ready, Place, Output);
               when Undecided => null;
            end case;
         end;

      -------------------
      -- Request Heads --
      -------------------

      function Is_Name_Character (Item : Char) return Boolean
         is (Item in 'a'..'z' | '0'..'9' | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~');

      function Is_Connection_Specific (Name : Str) return Boolean
         is (Name = "connection"
               or else Name = "keep-alive"
               or else Name = "proxy-connection"
               or else Name = "transfer-encoding"
               or else Name = "upgrade");

      function Is_Clean_Value (Value : Str) return Boolean
         is ((for all Item of Value => Item not in NUL | CR | LF)
               and then (Value'Length = 0 or else (Value (Value'First) not in ' ' | HT and then Value (Value'Last) not in ' ' | HT)));

      procedure Build_Head (This      : in out Session;
                            Place     : Lane;
                            Text      : Str;
                            Fields    : Hpack.Field_Array;
                            Count     : Natural;
                            Valid     : in out Boolean;
                            Too_Large : in out Boolean) is
         Item          : Stream_Record renames This.Streams (Place);
         Method_First  : Positive := 1;
         Method_Last   : Natural := 0;
         Path_First    : Positive := 1;
         Path_Last     : Natural := 0;
         Host_First    : Positive := 1;
         Host_Last     : Natural := 0;
         Has_Method    : Boolean := False;
         Has_Scheme    : Boolean := False;
         Has_Path      : Boolean := False;
         Has_Authority : Boolean := False;
         Has_Host      : Boolean := False;
         Regular_Seen  : Boolean := False;
         Lines         : Held_Buffer;
         Cookies       : Held_Buffer;
         Line_Count    : Natural := 0;
         Rejected      : Boolean := False;
         begin
            Valid     := False;
            Too_Large := False;
            for Index in 1..Count loop
               declare
                  NAME  : constant Str := Text (Fields (Index).Name_First..Fields (Index).Name_Last);
                  VALUE : constant Str := Text (Fields (Index).Value_First..Fields (Index).Value_Last);
               begin
                  if NAME'Length = 0 or else not Is_Clean_Value (VALUE) then
                     Rejected := True;
                     exit;
                  end if;
                  if NAME (NAME'First) = ':' then
                     if Regular_Seen then
                        Rejected := True;
                        exit;
                     end if;
                     if NAME = ":method" and then not Has_Method and then VALUE'Length > 0 then
                        Has_Method   := True;
                        Method_First := Fields (Index).Value_First;
                        Method_Last  := Fields (Index).Value_Last;
                     elsif NAME = ":scheme" and then not Has_Scheme then
                        Has_Scheme := True;
                     elsif NAME = ":path" and then not Has_Path and then VALUE'Length > 0 then
                        Has_Path   := True;
                        Path_First := Fields (Index).Value_First;
                        Path_Last  := Fields (Index).Value_Last;
                     elsif NAME = ":authority" and then not Has_Authority then
                        Has_Authority := True;
                        Host_First    := Fields (Index).Value_First;
                        Host_Last     := Fields (Index).Value_Last;
                     else
                        Rejected := True;
                        exit;
                     end if;
                  else
                     Regular_Seen := True;
                     if not (for all Symbol of Name => Is_Name_Character (Symbol))
                        or else Is_Connection_Specific (NAME)
                        or else (NAME = "te" and then VALUE /= "trailers")
                     then
                        Rejected := True;
                        exit;
                     end if;
                     if NAME = "host" then
                        if Has_Host or else (Has_Authority and then VALUE /= Text (Host_First..Host_Last)) then
                           Rejected := True;
                           exit;
                        end if;
                        Has_Host := True;
                        if not Has_Authority then
                           Host_First := Fields (Index).Value_First;
                           Host_Last  := Fields (Index).Value_Last;
                        end if;
                     elsif NAME = "cookie" then
                        if Cookies.Length > 0 then
                           Append (Cookies, "; ");
                        end if;
                        Append (Cookies, VALUE);
                     elsif NAME = "content-length" then
                        declare
                           Length : Long := 0;
                        begin
                           if VALUE'Length = 0 or else VALUE'Length > 18
                              or else not (for all Symbol of Value => Symbol in '0'..'9')
                              or else Item.Declared_Length >= 0
                           then
                              Rejected := True;
                              exit;
                           end if;
                           for Symbol of VALUE loop
                              Length := Length * 10 + Long (Char'Pos (Symbol) - Char'Pos ('0'));
                              exit when Length >= 10 ** 17;
                           end loop;
                           Item.Declared_Length := Length;
                        end;
                        Line_Count := Line_Count + 1;
                        Append (Lines, NAME & ": " & VALUE & CRLF);
                     else
                        Line_Count := Line_Count + 1;
                        Append (Lines, NAME & ": " & VALUE & CRLF);
                     end if;
                  end if;
               end;
            end loop;

            if Rejected or else not (Has_Method and then Has_Scheme and then Has_Path) then
               Free (Lines);
               Free (Cookies);
               return;
            end if;
            Valid := True;

            Clear (Item.Head);
            Append (Item.Head, Text (Method_First..Method_Last));
            Append (Item.Head, ' ');
            Append (Item.Head, Text (Path_First..Path_Last));
            Append (Item.Head, " HTTP/1.1" & CRLF);
            if Host_Last >= Host_First then
               Append (Item.Head, "Host: ");
               Append (Item.Head, Text (Host_First..Host_Last));
               Append (Item.Head, CRLF);
            end if;
            Append (Item.Head, Content (Lines));
            if Cookies.Length > 0 then
               Line_Count := Line_Count + 1;
               Append (Item.Head, "Cookie: ");
               Append (Item.Head, Content (Cookies));
               Append (Item.Head, CRLF);
            end if;
            Free (Lines);
            Free (Cookies);
            Too_Large := Item.Head.Overflowed
                         or else Item.Head.Length > This.Limits.Max_Head_Length
                         or else Line_Count >= Http.MAX_HEADERS;
         end;

      procedure Finish_Block (This : in out Session; Output : in out Buffer) is
         STREAM  : constant Stream_Id := This.Block_Stream;
         PLACE   : constant Natural := Find (This, STREAM);
         ROOM    : constant Positive := 2 * Positive'Min (This.Limits.Max_Head_Length, 2 ** 24);
         Text    : Str (1..ROOM);
         Fields  : Hpack.Field_Array (1..256);
         Count   : Natural;
         Last    : Natural;
         Result  : Hpack.Outcome;
         Ignored : Boolean := False;
         begin
            This.Block_Stream := 0;
            if This.Block_Ignored then
               Ignored := True;
               This.Block_Ignored := False;
            end if;
            declare
               LENGTH : constant Natural := This.Block.Length;
               BLOCK  : constant Str (1..LENGTH) := Content (This.Block);
            begin
               Hpack.Decode (This.Decoder, BLOCK, Text, Last, Fields, Count, Result);
            end;
            if Capacity (This.Block) > 65_536 then
               Free (This.Block);
            else
               Clear (This.Block);
            end if;
            if Result /= Hpack.Decoded then
               Fail (This, (if Result = Hpack.Malformed then COMPRESSION_ERROR else ENHANCE_YOUR_CALM), Output);
               return;
            end if;

            if PLACE = 0 or else Ignored then
               return;
            end if;

            if This.Block_Is_Trailer then
               for Index in 1..Count loop
                  if Fields (Index).Name_Last >= Fields (Index).Name_First
                     and then Text (Fields (Index).Name_First) = ':'
                  then
                     Reset_Stream (This, STREAM, PROTOCOL_ERROR, Output);
                     return;
                  end if;
               end loop;
               End_Request (This, PLACE, Output);
               return;
            end if;

            declare
               Valid, Too_Large : Boolean;
            begin
               Build_Head (This, PLACE, Text (1..Last), Fields, Count, Valid, Too_Large);
               if not Valid then
                  Reset_Stream (This, STREAM, PROTOCOL_ERROR, Output);
                  return;
               end if;
               if This.Block_Ends_Stream then
                  This.Streams (PLACE).Handling := Buffered;
               end if;
               if Too_Large then
                  Refuse (This, PLACE, HEADER_FIELDS_TOO_LARGE, Output);
                  if This.Block_Ends_Stream then
                     This.Streams (PLACE).Receiving := False;
                  end if;
                  return;
               end if;
               This.Streams (PLACE).Reported := True;
               if This.Block_Ends_Stream then
                  End_Request (This, PLACE, Output);
               else
                  Report (This, Head_Ready, PLACE, Output);
               end if;
            end;
         end;

      ------------
      -- Frames --
      ------------

      procedure Add_To_Block (This : in out Session; Fragment : Str; Output : in out Buffer) is
         begin
            if Long (Fragment'Length) > 2 * Long (This.Limits.Max_Head_Length) - Long (This.Block.Length) then
               Fail (This, ENHANCE_YOUR_CALM, Output);
               return;
            end if;
            Append (This.Block, Fragment);
         end;

      procedure On_Headers (This : in out Session; Stream : Stream_Id; Flags : Byte; Payload : Str; Output : in out Buffer) is
         First   : Natural := Payload'First;
         Last    : Natural := Payload'Last;
         Place   : Natural;
         Refusal : Error_Code := NO_ERROR;
         begin
            if Stream = 0 then
               Fail (This, PROTOCOL_ERROR, Output);
               return;
            end if;
            if (Flags and PADDED_FLAG) /= 0 then
               if Payload'Length = 0 or else Natural (Byte_At (Payload, First)) >= Payload'Length then
                  Fail (This, PROTOCOL_ERROR, Output);
                  return;
               end if;
               Last  := Last - Natural (Byte_At (Payload, First));
               First := First + 1;
            end if;
            if (Flags and PRIORITY_FLAG) /= 0 then
               if Last - First + 1 < 5 then
                  Fail (This, PROTOCOL_ERROR, Output);
                  return;
               end if;
               if Stream_Id (Number_At (Payload, First)) = Stream then
                  Refusal := PROTOCOL_ERROR;
               end if;
               First := First + 5;
            end if;

            Place := Find (This, Stream);
            This.Block_Is_Trailer := False;
            if Place /= 0 then
               if not This.Streams (Place).Receiving then
                  Refusal := STREAM_CLOSED;
               elsif (Flags and END_STREAM_FLAG) = 0 then
                  Refusal := PROTOCOL_ERROR;
               else
                  This.Block_Is_Trailer := True;
               end if;
            elsif Stream mod 2 = 0 then
               Fail (This, PROTOCOL_ERROR, Output);
               return;
            elsif Stream <= This.Last_Client_Stream then
               Fail (This, STREAM_CLOSED, Output);
               return;
            else
               This.Last_Client_Stream := Stream;
               if This.Going_Away or else This.Open_Count = MAX_STREAMS then
                  Refusal := REFUSED_STREAM;
               elsif Refusal = NO_ERROR then
                  for Free_Place in Lane loop
                     if This.Streams (Free_Place).Id = 0 then
                        This.Streams (Free_Place).Id             := Stream;
                        This.Streams (Free_Place).Receiving      := (Flags and END_STREAM_FLAG) = 0;
                        This.Streams (Free_Place).Sending        := True;
                        This.Streams (Free_Place).Receive_Window := STREAM_WINDOW;
                        This.Streams (Free_Place).Send_Window    := This.Peer_Initial;
                        This.Open_Count := This.Open_Count + 1;
                        exit;
                     end if;
                  end loop;
               end if;
            end if;

            This.Block_Stream      := Stream;
            This.Block_Ends_Stream := (Flags and END_STREAM_FLAG) /= 0;
            This.Block_Ignored     := Refusal /= NO_ERROR;
            if First <= Last then
               Add_To_Block (This, Payload (First..Last), Output);
            end if;
            if This.Failed then
               return;
            end if;
            if Refusal /= NO_ERROR then
               Reset_Stream (This, Stream, Refusal, Output);
            end if;
            if (Flags and END_HEADERS_FLAG) /= 0 then
               Finish_Block (This, Output);
            end if;
         end;

      procedure On_Data (This : in out Session; Stream : Stream_Id; Flags : Byte; Payload : Str; Output : in out Buffer) is
         First : Natural := Payload'First;
         Last  : Natural := Payload'Last;
         Place : Natural;
         begin
            if Stream = 0 then
               Fail (This, PROTOCOL_ERROR, Output);
               return;
            end if;

            if Payload'Length > This.Receive_Window then
               Fail (This, FLOW_CONTROL_ERROR, Output);
               return;
            end if;
            This.Receive_Window := This.Receive_Window - Payload'Length;
            declare
               CREDIT : constant Long := This.Receive_Credit + Payload'Length;
            begin
               if CREDIT >= CONNECTION_WINDOW / 2 then
                  Append_Window_Update (Output, 0, Positive (CREDIT));
                  This.Receive_Window := Long'Min (LARGEST_WINDOW, This.Receive_Window + CREDIT);
                  This.Receive_Credit := 0;
               else
                  This.Receive_Credit := CREDIT;
               end if;
            end;

            if (Flags and PADDED_FLAG) /= 0 then
               if Payload'Length = 0 or else Natural (Byte_At (Payload, First)) >= Payload'Length then
                  Fail (This, PROTOCOL_ERROR, Output);
                  return;
               end if;
               Last  := Last - Natural (Byte_At (Payload, First));
               First := First + 1;
            end if;

            Place := Find (This, Stream);
            if Place = 0 then
               if Stream > This.Last_Client_Stream then
                  Fail (This, PROTOCOL_ERROR, Output);
               else
                  Append_Reset (Output, Stream, STREAM_CLOSED);
               end if;
               return;
            end if;

            declare
               FOUND : constant Lane := Place;
               Item  : Stream_Record renames This.Streams (FOUND);
            begin
               if not Item.Receiving then
                  Reset_Stream (This, Stream, STREAM_CLOSED, Output);
                  return;
               end if;
               if Payload'Length > Item.Receive_Window then
                  Reset_Stream (This, Stream, FLOW_CONTROL_ERROR, Output);
                  return;
               end if;
               Item.Receive_Window := Item.Receive_Window - Payload'Length;
               if Item.Received_Total > Body_Total'Last - FRAME_SIZE then
                  Reset_Stream (This, Stream, PROTOCOL_ERROR, Output);
                  return;
               end if;
               Item.Received_Total := Item.Received_Total + Long (Last - First + 1);
               if Item.Declared_Length >= 0 and then Item.Received_Total > Item.Declared_Length then
                  Reset_Stream (This, Stream, PROTOCOL_ERROR, Output);
                  return;
               end if;

               if not Item.Discarding then
                  case Item.Handling is
                     when Buffered =>
                        if Item.Received_Total > Long (This.Limits.Max_Body_Length) then
                           Refuse (This, Place, PAYLOAD_TOO_LARGE, Output);
                        else
                           Append (Item.Content, Payload (First..Last));
                           if (Flags and END_STREAM_FLAG) = 0 then
                              Credit_Stream (This, Place, Payload'Length, Output);
                           end if;
                        end if;
                     when Undecided =>
                        Append (Item.Content, Payload (First..Last));
                     when Streamed =>
                        if Item.Received_Total <= This.Limits.Max_Streamed_Length then
                           Append (Item.Content, Payload (First..Last));
                        end if;
                        Report (This, Body_Ready, Place, Output);
                  end case;
               end if;
            end;
            if (Flags and END_STREAM_FLAG) /= 0 and then Find (This, Stream) = Place then
               End_Request (This, Place, Output);
            end if;
         end;

      procedure On_Settings (This : in out Session; Flags : Byte; Payload : Str; Output : in out Buffer) is
         begin
            if (Flags and ACK_FLAG) /= 0 then
               if Payload'Length /= 0 then
                  Fail (This, FRAME_SIZE_ERROR, Output);
               end if;
               return;
            end if;
            if Payload'Length mod 6 /= 0 then
               Fail (This, FRAME_SIZE_ERROR, Output);
               return;
            end if;
            for Entry_Index in 0..Payload'Length / 6 - 1 loop
               declare
                  POSITION   : constant Positive := Payload'First + 6 * Entry_Index;
                  IDENTIFIER : constant Natural :=
                     Natural (Byte_At (Payload, POSITION)) * 256 + Natural (Byte_At (Payload, POSITION + 1));
                  VALUE      : constant Unsigned_32 :=
                     Shift_Left (Unsigned_32 (Byte_At (Payload, POSITION + 2)), 24)
                       or Shift_Left (Unsigned_32 (Byte_At (Payload, POSITION + 3)), 16)
                       or Shift_Left (Unsigned_32 (Byte_At (Payload, POSITION + 4)), 8)
                       or Unsigned_32 (Byte_At (Payload, POSITION + 5));
               begin
                  case IDENTIFIER is
                     when SETTINGS_ENABLE_PUSH =>
                        if VALUE > 1 then
                           Fail (This, PROTOCOL_ERROR, Output);
                           return;
                        end if;
                     when SETTINGS_INITIAL_WINDOW_SIZE =>
                        if VALUE > LARGEST_WINDOW then
                           Fail (This, FLOW_CONTROL_ERROR, Output);
                           return;
                        end if;
                        declare
                           DIFFERENCE : constant Long := Long (VALUE) - This.Peer_Initial;
                        begin
                           for Place in Lane loop
                              if This.Streams (Place).Id /= 0 then
                                 if This.Streams (Place).Send_Window + DIFFERENCE not in Window_Size then
                                    Fail (This, FLOW_CONTROL_ERROR, Output);
                                    return;
                                 end if;
                                 This.Streams (Place).Send_Window := This.Streams (Place).Send_Window + DIFFERENCE;
                              end if;
                           end loop;
                           This.Peer_Initial := Long (VALUE);
                        end;
                     when SETTINGS_MAX_FRAME_SIZE =>
                        if VALUE < 2 ** 14 or else VALUE > 2 ** 24 - 1 then
                           Fail (This, PROTOCOL_ERROR, Output);
                           return;
                        end if;
                     when others =>
                        null;
                  end case;
               end;
            end loop;
            This.Settings_Seen := True;
            Append_Frame_Head (Output, 0, SETTINGS_FRAME, ACK_FLAG, 0);
         end;

      procedure On_Window_Update (This : in out Session; Stream : Stream_Id; Payload : Str; Output : in out Buffer) is
         INCREMENT : constant Long := Long (Number_At (Payload, Payload'First));
         Place     : Natural;
         begin
            if Stream = 0 then
               if INCREMENT = 0 then
                  Fail (This, PROTOCOL_ERROR, Output);
               elsif This.Send_Window + INCREMENT > LARGEST_WINDOW then
                  Fail (This, FLOW_CONTROL_ERROR, Output);
               else
                  This.Send_Window := This.Send_Window + INCREMENT;
               end if;
               return;
            end if;
            Place := Find (This, Stream);
            if Place = 0 then
               if Stream > This.Last_Client_Stream then
                  Fail (This, PROTOCOL_ERROR, Output);
               end if;
               return;
            end if;
            if INCREMENT = 0 then
               Reset_Stream (This, Stream, PROTOCOL_ERROR, Output);
            elsif This.Streams (Place).Send_Window + INCREMENT > LARGEST_WINDOW then
               Reset_Stream (This, Stream, FLOW_CONTROL_ERROR, Output);
            else
               This.Streams (Place).Send_Window := This.Streams (Place).Send_Window + INCREMENT;
            end if;
         end;

      procedure On_Reset (This : in out Session; Stream : Stream_Id; Now : Sparrow.Milliseconds; Output : in out Buffer) is
         PLACE : constant Natural := Find (This, Stream);
         begin
            if Stream = 0 or else (PLACE = 0 and then Stream > This.Last_Client_Stream) then
               Fail (This, PROTOCOL_ERROR, Output);
               return;
            end if;
            if PLACE = 0 then
               return;
            end if;
            if Now < This.Reset_Window_Start or else Now / 2 - This.Reset_Window_Start / 2 >= 500 then
               This.Reset_Window_Start := Now;
               This.Resets_In_Window   := 0;
            end if;
            This.Resets_In_Window := Natural'Min (This.Resets_In_Window + 1, MAX_RESETS_PER_SECOND + 1);
            Close_Lane (This, PLACE, Notify => True, Output => Output);
            if This.Resets_In_Window > MAX_RESETS_PER_SECOND then
               Fail (This, ENHANCE_YOUR_CALM, Output);
            end if;
         end;

      procedure Append_Setting (Output : in out Buffer; Identifier : Natural; Value : Unsigned_32) is
         begin
            Append (Output, Char'Val (Identifier / 256));
            Append (Output, Char'Val (Identifier mod 256));
            Append_Big_Endian (Output, Value);
         end;

      procedure Start (This : in out Session; Limits : Http.Request_Limits; Output : in out Buffer) is
         begin
            Free (This);
            This.Limits  := Limits;
            This.Decoder := Hpack.New_Decoder;
            Append_Frame_Head (Output, 24, SETTINGS_FRAME, 0, 0);
            Append_Setting (Output, SETTINGS_ENABLE_PUSH, 0);
            Append_Setting (Output, SETTINGS_MAX_CONCURRENT_STREAMS, MAX_STREAMS);
            Append_Setting (Output, SETTINGS_INITIAL_WINDOW_SIZE, STREAM_WINDOW);
            Append_Setting (Output, SETTINGS_MAX_HEADER_LIST_SIZE, Unsigned_32 (Limits.Max_Head_Length));
            Append_Window_Update (Output, 0, CONNECTION_WINDOW - DEFAULT_WINDOW);
            This.Receive_Window := CONNECTION_WINDOW;
         end;

      procedure Receive (This   : in out Session;
                         Input  : Str;
                         Now    : Sparrow.Milliseconds;
                         Used   : in out Natural;
                         Output : in out Buffer) is
         Position : Natural := Input'First;
         begin
            Used := 0;
            if This.Failed then
               return;
            end if;
            if not This.Preface_Seen then
               if Input'Length < PREFACE'Length then
                  if Input /= PREFACE (PREFACE'First..PREFACE'First + Input'Length - 1) then
                     Fail (This, PROTOCOL_ERROR, Output);
                  end if;
                  return;
               elsif Input (Input'First..Input'First + PREFACE'Length - 1) /= PREFACE then
                  Fail (This, PROTOCOL_ERROR, Output);
                  return;
               end if;
               This.Preface_Seen := True;
               Position := Position + PREFACE'Length;
            end if;

            while not This.Failed and then Input'Last - Position + 1 >= 9 loop
               declare
                  LENGTH : constant Natural :=
                     Natural (Byte_At (Input, Position)) * 2 ** 16
                       + Natural (Byte_At (Input, Position + 1)) * 2 ** 8
                       + Natural (Byte_At (Input, Position + 2));
                  KIND   : constant Byte := Byte_At (Input, Position + 3);
                  FLAGS  : constant Byte := Byte_At (Input, Position + 4);
                  STREAM : constant Stream_Id := Stream_Id (Number_At (Input, Position + 5));
               begin
                  if LENGTH > FRAME_SIZE then
                     Fail (This, FRAME_SIZE_ERROR, Output);
                     exit;
                  end if;
                  exit when Input'Last - Position + 1 - 9 < LENGTH;
                  declare
                     FIRST   : constant Positive := Position + 9;
                     LAST    : constant Natural := Position + 8 + LENGTH;
                     Payload : Str renames Input (FIRST..LAST);
                  begin
                     if This.Block_Stream /= 0 and then (KIND /= CONTINUATION_FRAME or else STREAM /= This.Block_Stream) then
                        Fail (This, PROTOCOL_ERROR, Output);
                     elsif not This.Settings_Seen and then KIND /= SETTINGS_FRAME then
                        Fail (This, PROTOCOL_ERROR, Output);
                     else
                        case KIND is
                           when DATA_FRAME =>
                              On_Data (This, STREAM, FLAGS, Payload, Output);
                           when HEADERS_FRAME =>
                              On_Headers (This, STREAM, FLAGS, Payload, Output);
                           when PRIORITY_FRAME =>
                              if STREAM = 0 then
                                 Fail (This, PROTOCOL_ERROR, Output);
                              elsif LENGTH /= 5 then
                                 Reset_Stream (This, STREAM, FRAME_SIZE_ERROR, Output);
                              elsif Stream_Id (Number_At (Payload, Payload'First)) = STREAM then
                                 Reset_Stream (This, STREAM, PROTOCOL_ERROR, Output);
                              end if;
                           when RESET_FRAME =>
                              if LENGTH /= 4 then
                                 Fail (This, FRAME_SIZE_ERROR, Output);
                              else
                                 On_Reset (This, STREAM, Now, Output);
                              end if;
                           when SETTINGS_FRAME =>
                              if STREAM /= 0 then
                                 Fail (This, PROTOCOL_ERROR, Output);
                              else
                                 On_Settings (This, FLAGS, Payload, Output);
                              end if;
                           when PUSH_PROMISE_FRAME =>
                              Fail (This, PROTOCOL_ERROR, Output);
                           when PING_FRAME =>
                              if LENGTH /= 8 then
                                 Fail (This, FRAME_SIZE_ERROR, Output);
                              elsif STREAM /= 0 then
                                 Fail (This, PROTOCOL_ERROR, Output);
                              elsif (FLAGS and ACK_FLAG) = 0 then
                                 Append_Frame_Head (Output, 8, PING_FRAME, ACK_FLAG, 0);
                                 Append (Output, Payload);
                              end if;
                           when GOAWAY_FRAME =>
                              if STREAM /= 0 then
                                 Fail (This, PROTOCOL_ERROR, Output);
                              elsif LENGTH < 8 then
                                 Fail (This, FRAME_SIZE_ERROR, Output);
                              else
                                 This.Going_Away := True;
                              end if;
                           when WINDOW_UPDATE_FRAME =>
                              if LENGTH /= 4 then
                                 Fail (This, FRAME_SIZE_ERROR, Output);
                              else
                                 On_Window_Update (This, STREAM, Payload, Output);
                              end if;
                           when CONTINUATION_FRAME =>
                              if This.Block_Stream = 0 then
                                 Fail (This, PROTOCOL_ERROR, Output);
                              else
                                 Add_To_Block (This, Payload, Output);
                                 if not This.Failed and then (FLAGS and END_HEADERS_FLAG) /= 0 then
                                    Finish_Block (This, Output);
                                 end if;
                              end if;
                           when others =>
                              null;
                        end case;
                     end if;
                  end;
                  Position := Position + 9 + LENGTH;
               end;
            end loop;
            Used := Position - Input'First;
         end;

      function Failed       (This : Session) return Boolean is (This.Failed);
      function Going_Away   (This : Session) return Boolean is (This.Going_Away);
      function Open_Streams (This : Session) return Natural is (This.Open_Count);

      procedure Next_Event (This : in out Session; Item : in out Event) is
         begin
            if This.Event_Count = 0 then
               Item := (others => <>);
               return;
            end if;
            Item := This.Events (This.First_Event);
            This.First_Event := This.First_Event + 1;
            This.Event_Count := This.Event_Count - 1;
         end;

      function Head (This : Session; Place : Lane) return Str is (Content (This.Streams (Place).Head));

      procedure Buffer_Body (This : in out Session; Place : Lane; Output : in out Buffer) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            Item.Handling := Buffered;
            if Item.Declared_Length > Long (This.Limits.Max_Body_Length)
               or else Item.Received_Total > Long (This.Limits.Max_Body_Length)
            then
               Refuse (This, Place, PAYLOAD_TOO_LARGE, Output);
               if not Item.Receiving and then not Item.Sending then
                  Close_Lane (This, Place, Notify => False, Output => Output);
               end if;
               return;
            end if;
            if Item.Receiving then
               Credit_Stream (This, Place, Item.Content.Length, Output);
            else
               Report (This, Request_Ready, Place, Output);
            end if;
         end;

      procedure Stream_Body (This : in out Session; Place : Lane) is
         begin
            This.Streams (Place).Handling := Streamed;
         end;

      procedure Take_Request (This : in out Session; Place : Lane; Into : in out Buffer) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            Clear (Into);
            Reserve (Into, Natural (Long'Min (MAX_BUFFER_CAPACITY, Long (Item.Head.Length) + 40 + Long (Item.Content.Length))));
            Append (Into, Content (Item.Head));
            if Item.Content.Length > 0 or else Item.Declared_Length >= 0 then
               Append (Into, "Content-Length: ");
               Append_Integer (Into, Long (Item.Content.Length));
               Append (Into, CRLF);
            end if;
            Append (Into, CRLF);
            Append (Into, Content (Item.Content));
            Free (Item.Content);
            Free (Item.Head);
         end;

      function Received (This : Session; Place : Lane) return Str is (Content (This.Streams (Place).Content));

      procedure Take_Body (This : in out Session; Place : Lane; Count : Natural; Output : in out Buffer) is
         begin
            Consume (This.Streams (Place).Content, Count);
            Credit_Stream (This, Place, Count, Output);
         end;

      function Body_Ended (This : Session; Place : Lane) return Boolean
         is (not This.Streams (Place).Receiving and then This.Streams (Place).Content.Length = 0);

      function Body_Too_Long (This : Session; Place : Lane) return Boolean
         is (This.Streams (Place).Received_Total > This.Limits.Max_Streamed_Length);

      -------------
      -- Answers --
      -------------

      procedure Encode_Lines (Into : in out Buffer; Header_Lines : Str) is
         Line_First : Positive := Header_Lines'First;
         begin
            while Line_First <= Header_Lines'Last loop
               declare
                  Line_Last : Natural := Line_First;
                  Colon     : Natural := 0;
               begin
                  while Line_Last <= Header_Lines'Last and then Header_Lines (Line_Last) /= CR loop
                     if Colon = 0 and then Header_Lines (Line_Last) = ':' then
                        Colon := Line_Last;
                     end if;
                     Line_Last := Line_Last + 1;
                  end loop;
                  if Colon > Line_First then
                     declare
                        NAME_FIRST  : constant Positive := Line_First;
                        NAME_LAST   : constant Natural := Colon - 1;
                        Name        : Str (1..NAME_LAST - NAME_FIRST + 1) := Header_Lines (NAME_FIRST..NAME_LAST);
                        Value_First : Natural := Colon + 1;
                     begin
                        for Symbol of Name loop
                           if Symbol in 'A'..'Z' then
                              Symbol := Char'Val (Char'Pos (Symbol) + 32);
                           end if;
                        end loop;
                        while Value_First < Line_Last and then Header_Lines (Value_First) = ' ' loop
                           Value_First := Value_First + 1;
                        end loop;
                        if not Is_Connection_Specific (Name) and then Name'Length <= 2 ** 20
                           and then Line_Last - Value_First <= 2 ** 20
                        then
                           Hpack.Encode_Field (Into, Name, Header_Lines (Value_First..Line_Last - 1));
                        end if;
                     end;
                  end if;
                  Line_First := Line_Last + 2;
               end;
            end loop;
         end;

      procedure Respond (This           : in out Session;
                         Place          : Lane;
                         Status         : Status_Code;
                         Header_Lines   : Str;
                         Content        : in out Buffer;
                         Content_Length : Long;
                         Finished       : Boolean;
                         Output         : in out Buffer) is
         Item  : Stream_Record renames This.Streams (Place);
         Block : Held_Buffer;
         ENDS  : constant Boolean := Finished and then Content.Length = 0;
         begin
            if Item.Id = 0 or else Item.Responded then
               Free (Content);
               return;
            end if;
            Item.Responded := True;
            Hpack.Encode_Status (Block, Status);
            Encode_Lines (Block, Header_Lines);
            if Content_Length >= 0 then
               declare
                  Digits_Of : Held_Buffer;
               begin
                  Append_Integer (Digits_Of, Content_Length);
                  if Digits_Of.Length <= 20 then
                     Hpack.Encode_Field (Block, "content-length", Sparrow.Content (Digits_Of));
                  end if;
                  Free (Digits_Of);
               end;
            end if;

            declare
               Sent : Natural := 0;
               Size : Natural;
            begin
               loop
                  Size := Natural'Min (FRAME_SIZE, Block.Length - Sent);
                  Append_Frame_Head (Output,
                                     Size,
                                     (if Sent = 0 then HEADERS_FRAME else CONTINUATION_FRAME),
                                     (if Sent + Size = Block.Length then END_HEADERS_FLAG else 0)
                                       or (if Sent = 0 and then ENDS then END_STREAM_FLAG else 0),
                                     Item.Id);
                  if Size > 0 then
                     Append (Output, Block.Data (Sent + 1..Sent + Size));
                  end if;
                  Sent := Sent + Size;
                  exit when Sent >= Block.Length;
               end loop;
            end;
            Free (Block);

            if ENDS then
               Free (Content);
               Response_Done (This, Place, Output);
            else
               Free (Item.Output);
               Item.Output      := Content;
               Content          := (others => <>);
               Item.Output_Sent := 0;
               Item.End_After   := Finished;
            end if;
         end;

      procedure Push (This : in out Session; Place : Lane; Data : Str) is
         Item : Stream_Record renames This.Streams (Place);
         begin
            if Item.Id /= 0 and then Item.Responded and then not Item.End_After then
               if Item.Output_Sent = Item.Output.Length then
                  Clear (Item.Output);
                  Item.Output_Sent := 0;
               end if;
               Append (Item.Output, Data);
            end if;
         end;

      function Takes_Push (This : Session; Place : Lane) return Boolean
         is (This.Streams (Place).Id /= 0 and then This.Streams (Place).Responded and then not This.Streams (Place).End_After);

      function Unsent (This : Session; Place : Lane) return Natural
         is (This.Streams (Place).Output.Length - This.Streams (Place).Output_Sent);

      procedure Finish (This : in out Session; Place : Lane) is
         begin
            if This.Streams (Place).Id /= 0 and then This.Streams (Place).Responded then
               This.Streams (Place).End_After := True;
            end if;
         end;

      function Pending_Data (This : Session) return Natural is
         Total : Natural := 0;
         begin
            for Item of This.Streams loop
               if Item.Id /= 0 and then Item.Output.Length > Item.Output_Sent then
                  Total := Natural (Long'Min (Long (Total) + Long (Item.Output.Length - Item.Output_Sent), Long (Natural'Last / 2)));
               end if;
            end loop;
            return Total;
         end;

      procedure Fill (This : in out Session; Output : in out Buffer; Limit : Natural) is
         Progress : Boolean := True;
         begin
            while Progress and then Output.Length < Limit loop
               Progress := False;
               for Turn in 0..MAX_STREAMS - 1 loop
                  exit when Output.Length >= Limit;
                  declare
                     PLACE : constant Lane := (This.Next_Lane - 1 + Turn) mod MAX_STREAMS + 1;
                     Item  : Stream_Record renames This.Streams (PLACE);
                  begin
                     if Item.Id /= 0 and then Item.Responded and then Item.Sending
                        and then Item.Output_Sent <= Item.Output.Length
                     then
                        declare
                           WAITING : constant Natural := Item.Output.Length - Item.Output_Sent;
                           SIZE    : constant Natural :=
                              Natural (Long'Min (Long (Natural'Min (FRAME_SIZE, WAITING)),
                                                 Long'Max (0, Long'Min (Item.Send_Window, This.Send_Window))));
                           LAST    : constant Boolean := Item.End_After and then SIZE = WAITING;
                        begin
                           if SIZE > 0 or else LAST then
                              Append_Frame_Head (Output, SIZE, DATA_FRAME, (if LAST then END_STREAM_FLAG else 0), Item.Id);
                              if SIZE > 0 then
                                 Append (Output, Item.Output.Data (Item.Output_Sent + 1..Item.Output_Sent + SIZE));
                              end if;
                              Item.Output_Sent := Item.Output_Sent + SIZE;
                              Item.Send_Window := Item.Send_Window - Long (SIZE);
                              This.Send_Window := This.Send_Window - Long (SIZE);
                              Progress := True;
                              if LAST then
                                 Response_Done (This, PLACE, Output);
                              elsif Item.Output_Sent = Item.Output.Length then
                                 Clear (Item.Output);
                                 Item.Output_Sent := 0;
                              end if;
                              This.Next_Lane := PLACE mod MAX_STREAMS + 1;
                           end if;
                        end;
                     end if;
                  end;
               end loop;
            end loop;
         end;

      procedure Go_Away (This : in out Session; Output : in out Buffer) is
         begin
            if not This.Going_Away and then not This.Failed then
               Append_Goaway (Output, This.Last_Client_Stream, NO_ERROR);
            end if;
            This.Going_Away := True;
         end;

      procedure Free (This : in out Session) is
         begin
            for Item of This.Streams loop
               Free (Item.Head);
               Free (Item.Content);
               Free (Item.Output);
               Item := (others => <>);
            end loop;
            Free (This.Block);
            This.Open_Count         := 0;
            This.Event_Count        := 0;
            This.First_Event        := 0;
            This.Preface_Seen       := False;
            This.Settings_Seen      := False;
            This.Failed             := False;
            This.Going_Away         := False;
            This.Last_Client_Stream := 0;
            This.Block_Stream       := 0;
            This.Receive_Window     := DEFAULT_WINDOW;
            This.Receive_Credit     := 0;
            This.Send_Window        := DEFAULT_WINDOW;
            This.Peer_Initial       := DEFAULT_WINDOW;
            This.Next_Lane          := 1;
            This.Resets_In_Window   := 0;
            This.Reset_Window_Start := 0;
         end;

   end;

   package body Delivery is

      procedure Deallocate is new Unchecked_Deallocation (Job, Job_Access);

      ----------
      -- Jobs --
      ----------

      procedure Free (Item : in out Job_Access) is
         begin
            if Item /= null then
               Http.Free (Item.Request);
               Http.Free (Item.Response);
               Free (Item.Data);
               Deallocate (Item);
            end if;
         end;

      function Id_Of (Item : Job) return Connection_Id
         is ((Reactor => Item.Reactor, Slot => Item.Slot, Generation => Item.Generation, Stream => Item.Stream));

      protected body Mailbox is

         procedure Push (Item : in out Job_Access) is
            begin
               Item.Next := null;
               if Last = null then First     := Item;
               else                Last.Next := Item;
               end if;
               Last := Item;
               Item := null;
            end;

         procedure Take_All (Chain : in out Job_Access) is
            begin
               Chain := First;
               First := null;
               Last  := null;
            end;

      end;

      procedure Post (Item : in out Job_Access) is
         BOXES  : constant Mailbox_Array_Access := Mailboxes;
         ALARMS : constant Waker_Array_Access   := Wakers;
         begin
            if BOXES = null or else ALARMS = null or else Item.Reactor not in BOXES'Range then
               Free (Item);
            else
               declare
                  REACTOR : constant Reactor_Index := Item.Reactor;
               begin
                  BOXES (REACTOR).Push (Item);
                  if IO.Is_Open (ALARMS (REACTOR)) then IO.Signal (ALARMS (REACTOR)); end if;
               end;
            end if;
         end;

      ----------
      -- Live --
      ----------

      function Lane_Of (Id : Connection_Id) return Natural is
         TABLE : constant Lane_Table_Access := Lanes;
         Slots : Lane_Slots_Access;
         Found : Lane_Access;
         begin
            if Id.Stream = 0 or else TABLE = null or else Id.Reactor not in TABLE'Range then return 0; end if;
            Slots := TABLE (Id.Reactor);
            if Slots = null or else Id.Slot not in Slots'Range then return 0; end if;
            Found := Slots (Id.Slot);
            if Found = null then return 0; end if;
            for Place in Found.Streams'Range loop
               if Natural (Found.Streams (Place)) = Id.Stream then return Place; end if;
            end loop;
            return 0;
         end;

      function Is_Live (Id : Connection_Id) return Boolean
         is (declare
               TABLE : constant Live_Table_Access := Live;
             begin
               TABLE /= null and then Id.Reactor in TABLE'Range and then TABLE (Id.Reactor) /= null
                 and then Id.Slot in TABLE (Id.Reactor)'Range
                 and then Natural (TABLE (Id.Reactor) (Id.Slot)) = Id.Generation + 1
                 and then (Id.Stream = 0 or else Lane_Of (Id) /= 0));

      ---------------
      -- Endpoints --
      ---------------

      function Register (Item : Endpoint_Entry) return Positive is
         begin
            if Endpoint_Total = MAX_ENDPOINTS then
               raise Program_Error with To_String ("more than " & Image (Integer'(MAX_ENDPOINTS)) & " WebSocket endpoints");
            end if;
            Endpoint_Total             := Endpoint_Total + 1;
            Endpoints (Endpoint_Total) := Item;
            return Endpoint_Total;
         end;

      -----------
      -- Pipes --
      -----------

      protected body Body_Pipe is

         procedure Open (Generation : Natural; Stream : Natural := 0) is
            begin
               First        := 1;
               Length       := 0;
               Current      := Flowing;
               Why          := CLIENT_CLOSED;
               Owner        := Generation;
               Owner_Stream := Stream;
               Waiting      := False;
            end;

         procedure Put (Data : Str; Taken : in out Natural) is
            START : constant Positive := (First - 1 + Length) mod PIPE_CAPACITY + 1;
            TAKES : constant Natural  := Natural'Min (PIPE_CAPACITY - Length, Data'Length);
            UPTO  : constant Natural  := Natural'Min (TAKES, PIPE_CAPACITY - START + 1);
            begin
               Ring (START..START + UPTO - 1) := Data (Data'First..Data'First + UPTO - 1);
               Ring (1..TAKES - UPTO)         := Data (Data'First + UPTO..Data'First + TAKES - 1);
               Taken   := TAKES;
               Length  := Length + TAKES;
               Waiting := Waiting or else TAKES < Data'Length;
            end;

         procedure Finish is
            begin
               if Current = Flowing then Current := Finished; end if;
            end;

         procedure Break (Status : Status_Code) is
            begin
               if Current = Flowing then
                  Current := Broken;
                  Why     := Status;
               end if;
            end;

         entry Take (Generation  : Natural;
                     Stream      : Natural;
                     Into        : in out Str;
                     Last        : in out Natural;
                     State       : in out Pipe_State;
                     Status      : in out Status_Code;
                     Wanted_More : in out Boolean) when Length > 0 or else Current /= Flowing is
            STRANGER : constant Boolean := Generation /= Owner or else Stream /= Owner_Stream;
            COUNT    : constant Natural := Natural'Min (Length, Into'Length);
            UPTO     : constant Natural := Natural'Min (COUNT, PIPE_CAPACITY - First + 1);
            begin
               Wanted_More := False;
               Status      := (if STRANGER then CLIENT_CLOSED else Why);
               if STRANGER or else (Current = Broken and then Length = 0) then
                  Last  := Into'First - 1;
                  State := Broken;
               else
                  Into (Into'First..Into'First + UPTO - 1)        := Ring (First..First + UPTO - 1);
                  Into (Into'First + UPTO..Into'First + COUNT - 1) := Ring (1..COUNT - UPTO);
                  First  := (First - 1 + COUNT) mod PIPE_CAPACITY + 1;
                  Length := Length - COUNT;
                  Last   := Into'First + COUNT - 1;
                  State  := (if COUNT = 0 then Current else Flowing);
                  if Waiting and then Length <= PIPE_CAPACITY / 2 then
                     Waiting     := False;
                     Wanted_More := True;
                  end if;
               end if;
            end;

      end;

   end;

   package body Bodies is
      use Delivery;

      PART_LENGTH : constant := 16_384;

      function Pipe_Of (Id : Connection_Id) return Pipe_Access
         is (if Id.Stream /= 0 then
               (declare
                  PLACE : constant Natural := Lane_Of (Id);
                begin
                  (if PLACE = 0 then null else Lanes (Id.Reactor) (Id.Slot).Pipes (PLACE)))
             elsif Pipes /= null and then Id.Reactor in Pipes'Range and then Pipes (Id.Reactor) /= null
                   and then Id.Slot in Pipes (Id.Reactor)'Range
             then Pipes (Id.Reactor) (Id.Slot)
             else null);

      function Broken_Message (Status : Status_Code) return Str
         is (case Status is
               when BAD_REQUEST       => "the client sent a malformed chunked body",
               when PAYLOAD_TOO_LARGE => "the body is longer than Limits.Max_Streamed_Length",
               when others            => "the client left before sending the whole body");

      procedure Read (Request : Http.Http_Request; Into : in out Str; Last : in out Natural) is
         ID          : constant Connection_Id := Http.Connection_Of (Request);
         PIPE        : constant Pipe_Access   := Pipe_Of (ID);
         State       : Pipe_State;
         Status      : Status_Code;
         Wanted_More : Boolean;
         begin
            if not Http.Body_Streamed (Request) then
               raise Program_Error with "the route's body is not streamed: add it with Body_Mode => Streamed";
            end if;
            if PIPE = null then raise Body_Error with "no server is reading this request's body"; end if;
            PIPE.Take (ID.Generation, ID.Stream, Into, Last, State, Status, Wanted_More);
            if Wanted_More then
               declare
                  Item : Job_Access := new Job;
               begin
                  Item.Kind       := Body_Wanted;
                  Item.Reactor    := ID.Reactor;
                  Item.Slot       := ID.Slot;
                  Item.Generation := ID.Generation;
                  Item.Stream     := ID.Stream;
                  Post (Item);
               end;
            end if;
            if State = Broken then raise Body_Error with To_String (Broken_Message (Status)); end if;
         end;

      function Read_All (Request : Http.Http_Request; Max_Length : Positive) return Str is
         Whole : Buffer;
         Part  : Str (1..PART_LENGTH);
         Last  : Natural;
         begin
            loop
               Read (Request, Part, Last);
               exit when Last < Part'First;
               if Whole.Length + Last > Max_Length then
                  raise Body_Error with To_String ("the body is longer than " & Image (Long (Max_Length)) & " bytes");
               end if;
               Append (Whole, Part (1..Last));
            end loop;
            return Result : constant Str := Content (Whole) do Free (Whole); end return;
         exception when Body_Error =>
            Free (Whole);
            raise;
         end;

      function Declared_Length (Request : Http.Http_Request) return Long
         is (declare
               TEXT : constant Str := Http.Header (Request, "Content-Length");
             begin
               (if Http.Header (Request, "Transfer-Encoding") /= "" then -1
                elsif TEXT = "" then 0
                else Value (TEXT)));

   end;

   procedure Read_Body (Request : Http_Request; Into : in out Str; Last : in out Natural) is
      begin
         Bodies.Read (Request, Into, Last);
      end;

   function Read_Whole_Body (Request : Http_Request; Max_Length : Positive) return Str
      is (Bodies.Read_All (Request, Max_Length));

   function Declared_Length (Request : Http_Request) return Long is (Bodies.Declared_Length (Request));

   package body Compression is
      package Pool is
         use Interfaces;

         type Compressor is record
               Work   : Deflate.State;
               Output : Ptr_Str;
               Seed   : Unsigned_64 := 0;
            end record;

         type Compressor_Access is access Compressor;

         procedure Take         (Item : in out Compressor_Access);
         procedure Give         (Item : in out Compressor_Access);
         procedure Discard      (Item : in out Compressor_Access);
         procedure Draw_Padding (Item : in out Compressor; Padding : in out Natural);

      end;

      package body Pool is

         CAPACITY    : constant := 256;
         SEED_BYTES  : constant := 8;
         MAX_PADDING : constant := 32;

         type Compressor_List is array (1..CAPACITY) of Compressor_Access;

         procedure Free is new Unchecked_Deallocation (Compressor, Compressor_Access);

         protected Kept is
            procedure Take (Item : in out Compressor_Access);
            procedure Give (Item : in out Compressor_Access);
         private
            Items : Compressor_List;
            Count : Natural range 0..CAPACITY := 0;
         end;

         protected body Kept is

            procedure Take (Item : in out Compressor_Access) is
               begin
                  if Count = 0 then Item := null; return; end if;
                  Item          := Items (Count);
                  Items (Count) := null;
                  Count         := Count - 1;
               end;

            procedure Give (Item : in out Compressor_Access) is
               begin
                  if Count = CAPACITY then return; end if;
                  Count         := Count + 1;
                  Items (Count) := Item;
                  Item          := null;
               end;

         end;

         function Fresh_Seed return Unsigned_64 is
            Bytes : Str (1..SEED_BYTES);
            Seed  : Unsigned_64 := 0;
            begin
               Crypto.Fill_Random (Bytes);
               for Byte of Bytes loop Seed := Shift_Left (Seed, 8) or Char'Pos (Byte); end loop;
               return Seed or 1;
            end;

         procedure Take (Item : in out Compressor_Access) is
            begin
               Kept.Take (Item);
               if Item = null then
                  Item      := new Compressor;
                  Item.Seed := Fresh_Seed;
               end if;
            end;

         procedure Discard (Item : in out Compressor_Access) is
            begin
               if Item = null then return; end if;
               Free (Item.Output);
               Free (Item);
            end;

         procedure Give (Item : in out Compressor_Access) is
            begin
               if Item = null then return; end if;
               Kept.Give (Item);
               Discard (Item);
            end;

         function Xorshift (Seed : Unsigned_64) return Unsigned_64
            is (declare
                  A : constant Unsigned_64 := Seed xor Shift_Left (Seed, 13);
                  B : constant Unsigned_64 := A xor Shift_Right (A, 7);
                begin
                  B xor Shift_Left (B, 17));

         procedure Draw_Padding (Item : in out Compressor; Padding : in out Natural) is
            begin
               Item.Seed := Xorshift (Item.Seed);
               Padding   := 1 + Natural (Item.Seed mod MAX_PADDING);
            end;

      end;

      use Pool;

      NOT_LISTED : constant := -1;
      REFUSED    : constant := 0;
      TAKEN      : constant := 1;

      function Before (Text : Str; Symbol : Char) return Str
         is (declare
               AT_SYMBOL : constant Natural := Index (Text, Symbol);
             begin
               (if AT_SYMBOL = 0 then Text else Str'(Text (Text'First..AT_SYMBOL - 1))));

      ------------------
      -- Accepts_Gzip --
      ------------------

      function Is_Zero (Text : Str) return Boolean
         is (Text'Length in 1..5 and then Text'Last < Positive'Last and then Text (Text'First) = '0'
               and then (Text'Length = 1
                           or else (Text (Text'First + 1) = '.' and then (for all I in Text'First + 2..Text'Last => Text (I) = '0'))));

      function Weight_Of (Parameters : Str) return Integer
         is (declare
               ITEM : constant Str := Trimmed (Parameters);
             begin
               (if ITEM'Length < 2 or else ITEM (ITEM'First) not in 'q' | 'Q' then TAKEN
                else (declare
                        VALUE : constant Str := Trimmed (ITEM (ITEM'First + 1..ITEM'Last));
                      begin
                        (if VALUE'Length > 0 and then VALUE (VALUE'First) = '='
                              and then Is_Zero (Trimmed (VALUE (VALUE'First + 1..VALUE'Last)))
                         then REFUSED
                         else TAKEN))));

      function Accepts_Gzip (Accept_Encoding : Str) return Boolean is
         Gzip_Weight : Integer  := NOT_LISTED;
         Any_Weight  : Integer  := NOT_LISTED;
         Start       : Positive := Accept_Encoding'First;
         begin
            if Accept_Encoding'Length = 0 or else Accept_Encoding'Last = Positive'Last then return False; end if;
            loop
               declare
                  ELEMENT   : constant Str     := Before (Accept_Encoding (Start..Accept_Encoding'Last), ',');
                  STOP      : constant Natural := ELEMENT'Last;
                  SEMICOLON : constant Natural := Index (ELEMENT, ';');
                  NAME      : constant Str     := Trimmed (Before (ELEMENT, ';'));
                  WEIGHT    : constant Integer := (if SEMICOLON = 0 then TAKEN else Weight_Of (ELEMENT (SEMICOLON + 1..STOP)));
               begin
                  if Sparrow.Equal_Case_Insensitive (NAME, "gzip") or else Sparrow.Equal_Case_Insensitive (NAME, "x-gzip") then
                     Gzip_Weight := WEIGHT;
                  elsif NAME = "*" then
                     Any_Weight := WEIGHT;
                  end if;
                  exit when STOP >= Accept_Encoding'Last - 1;
                  Start := STOP + 2;
               end;
            end loop;
            return (if Gzip_Weight /= NOT_LISTED then Gzip_Weight = TAKEN else Any_Weight = TAKEN);
         end;

      ------------------
      -- Compressible --
      ------------------

      function Compressible (Media_Type : Str) return Boolean
         is (Media_Type'Length > 0 and then Media_Type'Last < Positive'Last
               and then (declare
                           KIND : constant Str := Trimmed (Before (Media_Type, ';'));

                           function Named (Name : Str) return Boolean is (Sparrow.Equal_Case_Insensitive (KIND, Name));

                         begin
                           (Starts_With (KIND, "text/", Fold_Case => True)
                                            and then not Named ("text/event-stream"))
                             or else Named ("application/json")         or else Named ("application/javascript")
                             or else Named ("application/x-javascript") or else Named ("application/xml")
                             or else Named ("application/wasm")         or else Named ("image/svg+xml")
                             or else Named ("image/x-icon")             or else Named ("font/ttf")
                             or else Named ("font/otf")                 or else Ends_With (KIND, "+json", Fold_Case => True)
                             or else Ends_With (KIND, "+xml", Fold_Case => True)));

      -----------
      -- Apply --
      -----------

      function Contains_Folded (Text, Part : Str) return Boolean
         is (for some Start in Text'First..Text'Last - Part'Length + 1 =>
               Sparrow.Equal_Case_Insensitive (Text (Start..Start + Part'Length - 1), Part));

      procedure Add_Vary (Response : in out Http.Http_Response) is
         VARY : constant Str := Http.Header (Response, "Vary");
         begin
            if VARY = "" then
               Http.Set_Header (Response, "Vary", "Accept-Encoding");
            elsif VARY /= "*" and then not Contains_Folded (VARY, "accept-encoding") then
               Http.Remove_Header (Response, "Vary");
               Http.Set_Header (Response, "Vary", VARY & ", Accept-Encoding");
            end if;
         end;

      procedure Weaken_Tag (Response : in out Http.Http_Response) is
         TAG : constant Str := Http.Header (Response, "ETag");
         begin
            if TAG'Length > 0 and then TAG (TAG'First) = '"' then
               Http.Remove_Header (Response, "ETag");
               Http.Set_Header (Response, "ETag", "W/" & TAG);
            end if;
         end;

      procedure Compress (Response : in out Http.Http_Response) is
         LENGTH  : constant Natural := Response.Content.Length;
         Item    : Compressor_Access;
         Last    : Natural;
         Fits    : Boolean;
         Padding : Natural;
         begin
            Take (Item);
            if Item.Output = null or else Item.Output'Length < LENGTH then
               Free (Item.Output);
               Item.Output := new Str (1..LENGTH);
            end if;
            Draw_Padding (Item.all, Padding);
            Gzip.Compress (Item.Work, Response.Content.Data (1..LENGTH), Item.Output (1..LENGTH - 1), Last, Fits, Padding);
            if Fits then
               Clear (Response.Content);
               Append (Response.Content, Item.Output (1..Last));
               Http.Set_Header (Response, "Content-Encoding", "gzip");
               Weaken_Tag (Response);
            end if;
            Give (Item);
         exception
            when others =>
               Discard (Item);
               raise;
         end;

      procedure Apply (Request : Http.Http_Request; Response : in out Http.Http_Response) is
         begin
            if Http."=" (Response.Mode, Http.Whole)
               and then Response.Status in 200..299
               and then Response.Status not in NO_CONTENT | PARTIAL_CONTENT
               and then Response.Content.Length >= MINIMUM_LENGTH
               and then Compressible (Http.Header (Response, "Content-Type"))
               and then Http.Header (Response, "Content-Encoding") = ""
               and then not Contains_Folded (Http.Header (Response, "Cache-Control"), "no-transform")
            then
               Add_Vary (Response);
               if Accepts_Gzip (Http.Header (Request, "Accept-Encoding")) then Compress (Response); end if;
            end if;
         end;

   end;

   package body Multipart_Scanning is

      CRLF      : constant Str  := CR & LF;
      BLANK     : constant Str  := CRLF & CRLF;
      BROKEN    : constant Step := (Kind => Malformed, others => <>);

      function Find (Text, Pattern : Str) return Natural is
         begin
            if Text'Length < Pattern'Length then return 0; end if;
            for Start in Text'First..Text'Last - Pattern'Length + 1 loop
               if Text (Start) = Pattern (Pattern'First) and then Text (Start..Start + Pattern'Length - 1) = Pattern then
                  return Start;
               end if;
            end loop;
            return 0;
         end;

      function Skip (Text : Str; From : Positive; Symbols : Str) return Positive is
         Position : Positive := From;
         begin
            while Position <= Text'Last and then Index (Symbols, Text (Position)) /= 0 loop Position := Position + 1; end loop;
            return Position;
         end;

      function Same_Folded (Text, Key : Str) return Boolean renames Sparrow.Equal_Case_Insensitive;

      ---------------
      -- Parameter --
      ---------------

      function Value_At (Value : Str; Equals : Positive) return Span
         is (if Equals < Value'Last and then Value (Equals + 1) = '"' then
               (declare
                  CLOSING : constant Natural := Find (Value (Equals + 2..Value'Last), """");
                begin
                  (if CLOSING = 0 then EMPTY else (First => Equals + 2, Last => CLOSING - 1)))
             else
               (declare
                  NEXT : constant Natural := Find (Value (Equals + 1..Value'Last), ";");
                begin
                  Trimmed (Value, Equals + 1, (if NEXT = 0 then Value'Last else NEXT - 1))));

      function Parameter (Value, Key : Str) return Span is
         Position : Positive := Value'First;
         begin
            while Position <= Value'Last loop
               declare
                  SEMICOLON : constant Natural  := Find (Value (Position..Value'Last), ";");
                  FIRST     : constant Positive :=
                     (if SEMICOLON = 0 then Value'Last + 1 else Skip (Value, SEMICOLON + 1, " "));
                  EQUALS    : constant Natural  := (if SEMICOLON = 0 then 0 else Find (Value (FIRST..Value'Last), "="));
               begin
                  exit when EQUALS = 0;
                  declare
                     NAME : constant Span := Trimmed (Value, FIRST, EQUALS - 1);
                  begin
                     if Same_Folded (Value (NAME.First..NAME.Last), Key) then return Value_At (Value, EQUALS); end if;
                  end;
                  Position := EQUALS + 1;
               end;
            end loop;
            return EMPTY;
         end;

      ----------
      -- Head --
      ----------

      function Base_Name (Text : Str; Item : Span) return Span is
         begin
            for I in reverse Item.First..Item.Last loop
               if Text (I) in '/' | '\' then return (First => I + 1, Last => Item.Last); end if;
            end loop;
            return Item;
         end;

      function Read_Head (Head : Str) return Part_Head is
         Disposition     : Span    := EMPTY;
         Has_Disposition : Boolean := False;
         Result          : Part_Head;
         Line_Start      : Positive := Head'First;
         begin
            while Line_Start <= Head'Last loop
               declare
                  BREAK    : constant Natural  := Find (Head (Line_Start..Head'Last), CRLF);
                  LINE_END : constant Positive := (if BREAK = 0 then Head'Last + 1 else BREAK);
                  COLON    : constant Natural  := Find (Head (Line_Start..LINE_END - 1), ":");
               begin
                  if COLON > 0 then
                     if Same_Folded (Head (Line_Start..COLON - 1), "content-disposition") then
                        Disposition     := Trimmed (Head, COLON + 1, LINE_END - 1);
                        Has_Disposition := True;
                     elsif Same_Folded (Head (Line_Start..COLON - 1), "content-type") then
                        Result.Kind := Trimmed (Head, COLON + 1, LINE_END - 1);
                     end if;
                  end if;
                  Line_Start := LINE_END + 2;
               end;
            end loop;
            if Has_Disposition and then Disposition.First <= Disposition.Last then
               declare
                  VALUE : Str renames Head (Disposition.First..Disposition.Last);
               begin
                  Result.Name      := Parameter (VALUE, "name");
                  Result.File_Name := Base_Name (Head, Parameter (VALUE, "filename"));
               end;
            end if;
            return Result;
         end;

      ---------------
      -- Next_Part --
      ---------------

      function Next_Part (Data, Marker : Str; Position : Positive) return Step
         is (declare
               AFTER : constant Positive := Position + Marker'Length;
               PLACE : constant Positive := Skip (Data, AFTER, Str'(' ', HT));
          begin
             (if AFTER < Data'Last and then Data (AFTER..AFTER + 1) = "--" then (Kind => Closed, others => <>)
              elsif PLACE >= Data'Last or else Data (PLACE..PLACE + 1) /= CRLF then BROKEN
              else (declare
                      START    : constant Positive := PLACE + 2;
                      BARE     : constant Boolean  := START < Data'Last and then Data (START..START + 1) = CRLF;
                      HEAD_END : constant Natural  := (if BARE then START else Find (Data (START..Data'Last), BLANK));
                    begin
                      (if HEAD_END = 0 then BROKEN
                       else (declare
                               CONTENT_FROM : constant Positive := (if BARE then START + 2 else HEAD_END + 4);
                               CONTENT_END  : constant Natural  := Find (Data (CONTENT_FROM..Data'Last), CRLF & Marker);
                             begin
                               (if CONTENT_END = 0 then BROKEN
                                else (Kind    => Part_Found,
                                      Head    => (First => START, Last => HEAD_END - 1),
                                      Content => (First => CONTENT_FROM, Last => CONTENT_END - 1),
                                      Next    => CONTENT_END + 2)))))));

   end;

   package body Ranges is

      NO_RANGE    : constant Byte_Range := (Kind => Whole,         others => 0);
      OUT_OF_SIZE : constant Byte_Range := (Kind => Unsatisfiable, others => 0);
      UNIT        : constant Str        := "bytes=";

      ------------
      -- Number --
      ------------

      function Is_Number (Text : Str) return Boolean is (Text'Length > 0 and then (for all Symbol of Text => Symbol in '0'..'9'));

      function Number_Of (Text : Str) return Byte_Count is
         Total : Byte_Count := 0;
         begin
            for Symbol of Text loop
               exit when Symbol not in '0'..'9';
               Total := (if Total > (Byte_Count'Last - 9) / 10 then Byte_Count'Last
                         else Total * 10 + (Char'Pos (Symbol) - Char'Pos ('0')));
            end loop;
            return Total;
         end;

      -------------
      -- Part_Of --
      -------------

      function Suffix_Of (Last_Text : Str; Size : Byte_Count) return Byte_Range
         is (declare
               COUNT : constant Byte_Count := Number_Of (Last_Text);
             begin
               (if not Is_Number (Last_Text)     then NO_RANGE
                elsif COUNT = 0 or else Size = 0 then OUT_OF_SIZE
                else (Kind => Part, First => (if COUNT >= Size then 0 else Size - COUNT), Last => Size - 1)));

      function Span_Of (First_Text, Last_Text : Str; Size : Byte_Count) return Byte_Range
         is (declare
               FIRST    : constant Byte_Count := Number_Of (First_Text);
               LAST     : constant Byte_Count := Number_Of (Last_Text);
               OPEN_END : constant Boolean    := Last_Text'Length = 0;
             begin
               (if not Is_Number (First_Text)
                   or else (not OPEN_END and then (not Is_Number (Last_Text) or else LAST < FIRST))
                then NO_RANGE
                elsif FIRST >= Size then OUT_OF_SIZE
                else (Kind => Part, First => FIRST, Last => (if OPEN_END or else LAST >= Size then Size - 1 else LAST))));

      function Part_Of (First_Text, Last_Text : Str; Size : Byte_Count) return Byte_Range
         is (if First_Text'Length = 0 then Suffix_Of (Last_Text, Size) else Span_Of (First_Text, Last_Text, Size));

      -----------
      -- Parse --
      -----------

      function Parse (Header : Str; Size : Byte_Count) return Byte_Range
         is (declare
               TEXT    : constant Str     := Trim (Header, Both);
               IS_UNIT : constant Boolean :=
                 TEXT'Length > UNIT'Length
                   and then TEXT'Last < Positive'Last
                   and then Sparrow.Equal_Case_Insensitive (Str'(TEXT (TEXT'First..TEXT'First + UNIT'Length - 1)), UNIT);
               SPEC    : constant Str     := (if IS_UNIT then Str'(TEXT (TEXT'First + UNIT'Length..TEXT'Last)) else "");
               DASH    : constant Natural := Index (SPEC, '-');
             begin
               (if DASH = 0 or else Index (SPEC, ',') > 0 then NO_RANGE
                else Part_Of (Str'(SPEC (SPEC'First..DASH - 1)), Str'(SPEC (DASH + 1..SPEC'Last)), Size)));

   end;

   package body Route_Patterns is

      MAX_NAME : constant := 32;

      function Segment_End (Text : Str; First : Positive) return Natural is
         Last : Natural := First - 1;
         begin
            while Last < Text'Last and then Text (Last + 1) /= '/' loop Last := Last + 1; end loop;
            return Last;
         end;

      function Is_Capture (Text : Str; First : Positive; Last : Natural) return Boolean
         is (Last >= First and then Text (First) in ':' | '*');

      -----------
      -- Check --
      -----------

      function Check (Pattern : Str) return Problem is
         Names : array (1..MAX_CAPTURES) of Span := (others => EMPTY);
         Count : Natural := 0;
         First : Positive;
         Last  : Natural;
         begin
            if Pattern'Length = 0 or else Pattern (Pattern'First) /= '/' then return No_Leading_Slash; end if;
            First := Pattern'First + 1;
            while First <= Pattern'Last loop
               Last := Segment_End (Pattern, First);
               if Is_Capture (Pattern, First, Last) then
                  declare
                     NAME  : Str renames Pattern (First + 1..Last);
                     FOUND : constant Problem :=
                        (if    NAME'Length not in 1..MAX_NAME                                then Bad_Capture_Name
                         elsif Pattern (First) = '*' and then Last /= Pattern'Last           then Star_Not_Last
                         elsif Count = MAX_CAPTURES                                          then Too_Many_Captures
                         elsif (for some I in 1..Count => Slice (Pattern, Names (I)) = NAME) then Repeated_Name
                         else  None);
                  begin
                     if FOUND /= None then return FOUND; end if;
                  end;
                  Count         := Count + 1;
                  Names (Count) := (First => First + 1, Last => Last);
               end if;
               First := Last + 2;
            end loop;
            return None;
         end;

      -------------
      -- Matches --
      -------------

      function Matches (Pattern, Path : Str) return Boolean is
         Pattern_First : Positive := Pattern'First;
         Path_First    : Positive := Path'First;
         Pattern_Last  : Natural;
         Path_Last     : Natural;
         begin
            loop
               if Pattern_First > Pattern'Last or else Path_First > Path'Last then
                  return Pattern_First > Pattern'Last and then Path_First > Path'Last;
               end if;
               if Path (Path_First) /= '/' or else Pattern (Pattern_First) /= '/' then return False; end if;
               Pattern_Last := Segment_End (Pattern, Pattern_First + 1);
               Path_Last    := Segment_End (Path, Path_First + 1);
               if Is_Capture (Pattern, Pattern_First + 1, Pattern_Last) then
                  if Pattern (Pattern_First + 1) = '*' then return True;  end if;
                  if Path_Last < Path_First + 1        then return False; end if;
               elsif Pattern (Pattern_First + 1..Pattern_Last) /= Path (Path_First + 1..Path_Last) then
                  return False;
               end if;
               Pattern_First := Pattern_Last + 1;
               Path_First    := Path_Last + 1;
            end loop;
         end;

      -------------------
      -- Find_Captures --
      -------------------

      procedure Find_Captures (Pattern, Path : Str; Captures : in out Capture_List; Count : in out Natural) is
         Pattern_First : Positive := Pattern'First;
         Path_First    : Positive := Path'First;
         Pattern_Last  : Natural;
         Path_Last     : Natural;
         begin
            Captures := (others => (Name => EMPTY, Value => EMPTY));
            Count    := 0;
            while Pattern_First <= Pattern'Last and then Path_First <= Path'Last loop
               Pattern_Last := Segment_End (Pattern, Pattern_First + 1);
               Path_Last    := Segment_End (Path, Path_First + 1);
               if Is_Capture (Pattern, Pattern_First + 1, Pattern_Last) then
                  if Pattern (Pattern_First + 1) = '*' then Path_Last := Path'Last; end if;
                  if Count < MAX_CAPTURES then
                     Count            := Count + 1;
                     Captures (Count) := (Name  => (First => Pattern_First + 2, Last => Pattern_Last),
                                          Value => (First => Path_First + 1,    Last => Path_Last));
                  end if;
               end if;
               Pattern_First := Pattern_Last + 1;
               Path_First    := Path_Last + 1;
            end loop;
         end;

   end;

   package body Session_Envelope is

      procedure Read_Head (Text : Str; Issued : in out Long; Token : in out Span; Next : in out Positive; Valid : in out Boolean) is
         LINE_END : constant Natural := Index (Text, LF);
         begin
            Issued := 0;
            Token  := EMPTY;
            Next   := Text'First;
            Valid  := False;
            if LINE_END = 0 or else Text'Last - LINE_END < TOKEN_LENGTH then return; end if;
            Parse_Decimal (Text (Text'First..LINE_END - 1), Issued, Valid);
            if not Valid or else Issued < 0 then
               Issued := 0;
               Valid  := False;
               return;
            end if;
            Token := (First => LINE_END + 1, Last => LINE_END + TOKEN_LENGTH);
            Next  := LINE_END + TOKEN_LENGTH + 1;
         end;

      MAX_DIGITS : constant := 18;

      function Digits_End (Text : Str; From : Positive; Left : Natural := MAX_DIGITS + 1) return Positive
         is (if Left > 0 and then From <= Text'Last and then Text (From) in '0'..'9' then Digits_End (Text, From + 1, Left - 1) else From);

      procedure Read_Field (Text : Str; Position : in out Positive; Field : in out Span; Valid : in out Boolean) is
         COLON  : constant Positive := Digits_End (Text, Position);
         LENGTH : constant Long     :=
            (if COLON - Position in 1..MAX_DIGITS then Value (Text (Position..COLON - 1)) else Long'Last);
         begin
            Field := EMPTY;
            Valid := False;
            if COLON = Position or else COLON > Text'Last or else Text (COLON) /= ':' or else LENGTH > Long (Text'Last - COLON)
            then
               return;
            end if;
            Field    := (First => COLON + 1, Last => COLON + Natural (LENGTH));
            Position := COLON + Natural (LENGTH) + 1;
            Valid    := True;
         end;

   end;

   function Default_Workers return Worker_Id
      is (Worker_Id (Long'Min (Long (Worker_Id'Last), Long'Max (8, 2 * Long (Sparrow.Processor_Count)))));

   package body Servers is
      use Interfaces;
      use Delivery;

      use Sparrow.IO;
      use type Chunked.Decoder_State;
      use type Tls.Outcome;
      use type Telemetry.Fields;
      use type Http_2.Event_Kind;
      use type Http_2.Stream_Id;

      STREAM  : constant Http.Response_Mode := Http.Stream;
      UPGRADE : constant Http.Response_Mode := Http.Upgrade;

      subtype Milliseconds is Sparrow.Milliseconds;

      FIRST_INPUT_CAPACITY  : constant              := 4096;
      STREAM_INPUT_CAPACITY : constant              := 65_536;
      KEEP_OUTPUT_CAPACITY  : constant              := 65_536;
      MAX_PENDING_OUTPUT    : constant              := 8 * 1024 * 1024;
      SHUTDOWN_GRACE        : constant Milliseconds := 30_000;
      SWEEP_INTERVAL        : constant Milliseconds := 1_000;
      PAUSE_ON_EXHAUSTION   : constant Milliseconds := 100;

      type Router_Access  is access constant Http.Router;
      type Context_Access is access constant Tls.Context;
      function To_Router  is new Unchecked_Conversion (System.Address, Router_Access);
      function To_Context is new Unchecked_Conversion (System.Address, Context_Access);

      ------------------
      -- Shared State --
      ------------------

      Active_Settings : Configuration;
      Active_Routes   : Router_Access;
      Active_Hooks    : Worker_Hooks;
      Active_Security : Context_Access;
      Stopping        : Boolean := False with Atomic;
      Parse_Limits    : Http.Request_Limits;
      Route_Bodies    : Boolean := False;

      Termination : Waker;

      -------------
      -- Metrics --
      -------------

      type Class_Counters is array (1..5) of Telemetry.Counter;

      type Route_Metrics is record
            Requests : Class_Counters;
            Latency  : Telemetry.Histogram;
         end record;

      type Route_Metrics_Array is array (Natural range <>) of Route_Metrics;
      type Route_Metrics_Access is access Route_Metrics_Array;
      procedure Free is new Unchecked_Deallocation (Route_Metrics_Array, Route_Metrics_Access);

      By_Route     : Route_Metrics_Access;
      Queue_Depth  : Telemetry.Gauge;
      Rejected     : Telemetry.Counter;
      Refused      : Telemetry.Counter;
      Slow_Dropped : Telemetry.Counter;
      Messages_In  : Telemetry.Counter;
      Messages_Out : Telemetry.Counter;

      ----------
      -- Jobs --
      ----------

      protected Work_Queue is
         procedure Reset;
         procedure Push (Item : in out Job_Access; Accepted : in out Boolean);
         entry Take (Item : in out Job_Access);
         procedure Close;
      private
         First, Last : Job_Access;
         Count       : Natural := 0;
         Closed      : Boolean := False;
      end;

      protected body Work_Queue is

         procedure Reset is
            begin
               First  := null;
               Last   := null;
               Count  := 0;
               Closed := False;
            end;

         procedure Push (Item : in out Job_Access; Accepted : in out Boolean) is
            begin
               Accepted := not Closed and then Count < Active_Settings.Queue_Limit;
               if Accepted then
                  Item.Next := null;
                  if Last = null then
                     First := Item;
                  else
                     Last.Next := Item;
                  end if;
                  Last  := Item;
                  Count := Count + 1;
                  Item  := null;
                  Telemetry.Set (Queue_Depth, Long (Count));
               end if;
            end;

         entry Take (Item : in out Job_Access) when Count > 0 or else Closed is
            begin
               Item := First;
               if Item /= null then
                  First     := Item.Next;
                  Item.Next := null;
                  Count     := Count - 1;
                  Telemetry.Set (Queue_Depth, Long (Count));
                  if First = null then
                     Last := null;
                  end if;
               end if;
            end;

         procedure Close is
            begin
               Closed := True;
            end;
      end;

      protected Startup is
         procedure Reset (Expected : Natural);
         procedure Report (Started : Boolean);
         entry Wait (All_Started : in out Boolean);
      private
         Waiting : Natural := 0;
         Failed  : Boolean := False;
      end;

      protected body Startup is

         procedure Reset (Expected : Natural) is
            begin
               Waiting := Expected;
               Failed  := False;
            end;

         procedure Report (Started : Boolean) is
            begin
               Failed  := Failed or else not Started;
               Waiting := (if Waiting > 0 then Waiting - 1 else 0);
            end;

         entry Wait (All_Started : in out Boolean) when Waiting = 0 is
            begin
               All_Started := not Failed;
            end;
      end;

      --------------
      -- Handlers --
      --------------

      procedure Log_Failure (Where      : Str;
                             Occurrence : Exception_Occurrence;
                             Trace      : Trace_Context := NO_TRACE;
                             Details    : Telemetry.Fields := Telemetry.NO_FIELDS) is
         begin
            Telemetry.Error (Where & " failed",
                        Http.Trace_Fields (Trace) & Details
                        & Telemetry.Field ("exception", To_Str (Exception_Name (Occurrence)))
                        & Telemetry.Field ("error", To_Str (Exception_Message (Occurrence)))
                        & Telemetry.Field ("detail", To_Str (Exception_Information (Occurrence))));
         end;

      procedure Call (Action   : not null Http.Route_Handler_Access;
                      Request  : in out Http.Http_Request;
                      Response : in out Http.Http_Response;
                      Worker   : Worker_Count;
                      Client   : Connection_Id;
                      Trace    : Trace_Context) is
         Now : Sparrow.Unix_Seconds;
         begin
            Sparrow.Read_Clock (Now);
            Http.Set_Context (Request, (Worker => Worker, Now => Now, Connection => Client, Trace => Trace));
            Action.Handle (Request, Response);
            if Active_Settings.Compression then
               begin
                  Compression.Apply (Request, Response);
               exception
                  when Occurrence : others =>
                     Log_Failure ("compression", Occurrence, Trace, Telemetry.Field ("path", Http.Path (Request)));
               end;
            end if;
         exception
            when Occurrence : others =>
               Log_Failure ("handler", Occurrence, Trace, Telemetry.Field ("path", Http.Path (Request)));
               Http.Clear (Response);
               Http.Fail (Response, INTERNAL_SERVER_ERROR);
         end;

      function Context_For (Worker : Worker_Count; Client : Connection_Id; Trace : Trace_Context) return Call_Context is
         Now : Sparrow.Unix_Seconds;
         begin
            Sparrow.Read_Clock (Now);
            return (Worker => Worker, Now => Now, Connection => Client, Trace => Trace);
         end;

      function Deliver_Message (Item : Job; Worker : Worker_Count) return Boolean is
         begin
            Endpoints (Item.Endpoint).On_Message (Endpoints (Item.Endpoint).State,
                                                  Id_Of (Item),
                                                  Content (Item.Data),
                                                  Item.Binary,
                                                  Context_For (Worker, Id_Of (Item), Item.Trace));
            return True;
         exception
            when Occurrence : others =>
               Log_Failure ("WebSocket message handler", Occurrence, Item.Trace);
               return False;
         end;

      procedure Deliver_Close (Endpoint : Positive; Client : Connection_Id) is
         begin
            Endpoints (Endpoint).On_Close (Endpoints (Endpoint).State, Client);
         exception
            when Occurrence : others =>
               Log_Failure ("WebSocket close handler", Occurrence);
         end;

      -------------
      -- Workers --
      -------------

      task type Worker is
         entry Start (Id : Worker_Id);
      end;

      task body Worker is
         Self    : Worker_Id;
         Started : Boolean := True;
         Go      : Boolean;
         Item    : Job_Access;
         begin
            accept Start (Id : Worker_Id) do
               Self := Id;
            end;

            if Active_Hooks.On_Start /= null then
               begin
                  Active_Hooks.On_Start (Self);
               exception
                  when Occurrence : others =>
                     Log_Failure ("worker " & Image (Long (Self)) & " did not start", Occurrence);
                     Started := False;
               end;
            end if;
            Startup.Report (Started);
            Startup.Wait (Go);

            if Go then
               loop
                  Work_Queue.Take (Item);
                  exit when Item = null;
                  case Item.Kind is
                     when Handle_Request =>
                        Call (Item.Action, Item.Request, Item.Response, Self, Id_Of (Item.all), Item.Trace);
                        Post (Item);
                     when Socket_Message =>
                        Item.Binary := not Deliver_Message (Item.all, Self);
                        Post (Item);
                     when Socket_Closed =>
                        Deliver_Close (Item.Endpoint, Id_Of (Item.all));
                        Free (Item);
                     when Push_Data | Push_Close | Body_Wanted =>
                        Free (Item);
                  end case;
               end loop;
            end if;

            if Started and then Active_Hooks.On_Stop /= null then
               begin
                  Active_Hooks.On_Stop (Self);
               exception
                  when Occurrence : others =>
                     Log_Failure ("worker " & Image (Long (Self)) & " On_Stop", Occurrence);
               end;
            end if;
         exception
            when Occurrence : others =>
               Log_Failure ("worker", Occurrence);
               Stop;
         end;

      --------------
      -- Reactors --
      --------------

      type Connection_Mode is (Http_Mode, Stream_Mode, Socket_Mode, Http_2_Mode);

      type Exchange is record
            Trace         : Trace_Context          := NO_TRACE;
            Pending_Log   : Boolean                := False;
            Parsed        : Boolean                := False;
            Log_Verb      : Method                 := Get;
            Log_Path      : Str (1..200)           := (others => ' ');
            Path_Length   : Natural                := 0;
            Client        : Str (1..45)            := (others => ' ');
            Client_Length : Natural                := 0;
            Started       : Duration               := 0.0;
            Route_Index   : Natural                := 0;
            Span_Started  : Sparrow.Unix_Nanoseconds := 0;
            Link_Reactor  : Natural                := 0;
            Link_Number   : Natural                := 0;
            Requests_Seen : Natural                := 0;
         end record;

      type Lane_State is record
            Stream      : Http_2.Stream_Id := 0;
            Log         : Exchange;
            Busy        : Boolean          := False;
            Is_Head     : Boolean          := False;
            Streaming   : Boolean          := False;
            Heartbeat   : Boolean          := False;
            Last_Output : Milliseconds     := 0;
            Body_Open   : Boolean          := False;
            Held_First  : Job_Access;
            Held_Last   : Job_Access;
            Source      : File_Handle      := NO_FILE;
            Source_From : Long             := 0;
            Source_Left : Long             := 0;
         end record;

      type Lane_State_Array is array (Http_2.Lane) of Lane_State;

      type Http_2_State is limited record
            Session : Http_2.Session;
            Lanes   : Lane_State_Array;
         end record;

      type Http_2_Access is access Http_2_State;
      procedure Free is new Unchecked_Deallocation (Http_2_State, Http_2_Access);

      type Connection is limited record
            Socket        : Descriptor       := NO_DESCRIPTOR;
            Open          : Boolean          := False;
            Fresh         : Boolean          := False;
            Busy          : Boolean          := False;
            Close_After   : Boolean          := False;
            Peer_Done     : Boolean          := False;
            Handshaking   : Boolean          := False;
            Wants_Write   : Boolean          := False;
            Continue_Sent : Boolean          := False;
            Streaming     : Boolean          := False;
            Body_Blocked  : Boolean          := False;
            Body_Left     : Http.Body_Size := 0;
            Body_Routed   : Boolean          := False;
            Decoding      : Boolean          := False;
            Chunk         : Chunked.Decoder;
            Chunk_Kept    : Natural          := 0;
            Watched       : Interest         := (Readable => True, Writable => False);
            Generation    : Natural          := 0;
            Channel       : Tls.Session;
            Input         : Buffer;
            Output        : Buffer;
            Output_Sent   : Natural          := 0;
            Opened_At     : Milliseconds     := 0;
            Last_Activity : Milliseconds     := 0;
            Mode          : Connection_Mode  := Http_Mode;
            Heartbeat     : Boolean          := False;
            Endpoint      : Natural          := 0;
            Last_Output   : Milliseconds     := 0;
            Ping_Sent     : Boolean          := False;
            Held_First    : Job_Access;
            Held_Last     : Job_Access;
            Message       : Buffer;
            Message_Open  : Boolean          := False;
            Message_Kind  : Boolean          := False;
            Peer          : IP_Address       := ANY_IPV4;
            Current       : Exchange;
            Link          : Http_2_Access;
            Source        : File_Handle      := NO_FILE;
            Source_From   : Long             := 0;
            Source_Left   : Long             := 0;
         end record;

      Open_Connections : array (Connection_Mode) of Telemetry.Gauge;

      procedure Change_Mode (This : in out Connection; To_Mode : Connection_Mode) is
         begin
            Telemetry.Add (Open_Connections (This.Mode), -1);
            Telemetry.Add (Open_Connections (To_Mode), 1);
            This.Mode := To_Mode;
         end;

      function Output_Pending (This : Connection) return Boolean is (This.Output_Sent < This.Output.Length);

      type Connection_Access is access Connection;
      type Connection_Array is array (Positive range <>) of Connection_Access;
      type Connection_Array_Access is access Connection_Array;
      type Slot_Array is array (Positive range <>) of Natural;
      type Slot_Array_Access is access Slot_Array;

      function Hash (Item : Descriptor) return Ada.Containers.Hash_Type is (Ada.Containers.Hash_Type'Mod (Item));

      package Slot_Maps is new Ada.Containers.Hashed_Maps
         (Key_Type => Descriptor, Element_Type => Positive, Hash => Hash, Equivalent_Keys => "=");

      procedure Free is new Unchecked_Deallocation (Connection_Array, Connection_Array_Access);
      procedure Free is new Unchecked_Deallocation (Connection, Connection_Access);

      SLOT_TABLE_BYTES : constant := (64 + Integer'Size + Live_Value'Size) / 8;
      procedure Free is new Unchecked_Deallocation (Slot_Array, Slot_Array_Access);

      type Listener_Array is array (Reactor_Index range <>) of Descriptor;
      type Listener_Array_Access is access Listener_Array;
      Listeners : Listener_Array_Access;

      type Reactor_State is limited record
            Id           : Reactor_Index := 1;
            Events       : Poller;
            Listener     : Descriptor    := NO_DESCRIPTOR;
            Listening    : Boolean       := False;
            Paused_Until : Milliseconds  := 0;
            Slots        : Connection_Array_Access;
            Free_Slots   : Slot_Array_Access;
            Free_Total   : Natural       := 0;
            By_Socket    : Slot_Maps.Map;
            Active       : Natural       := 0;
            Accepted     : Natural       := 0;
            Now          : Milliseconds  := 0;
            Piece        : Buffer;
         end record;

      EDGE_TRIGGERED : constant Boolean := Reports_Changes;

      procedure Update_Interest (Owner : in out Reactor_State; This : in out Connection) is
         Wanted : Interest;
         begin
            if EDGE_TRIGGERED or else not This.Open then
               return;
            end if;
            Wanted := (Readable => This.Handshaking or else not (This.Busy or else Output_Pending (This))
                       or else (This.Streaming and then not This.Body_Blocked),
                       Writable => This.Wants_Write);
            if Wanted /= This.Watched then
               Rewatch (Owner.Events, This.Socket, Wanted);
               This.Watched := Wanted;
            end if;
         end;

      -------------
      -- Tracing --
      -------------

      function Method_Name (Verb : Method) return Str
         is (case Verb is
             when Get => "GET", when Head => "HEAD", when Post => "POST", when Put => "PUT", when Patch => "PATCH",
             when Delete => "DELETE", when Options => "OPTIONS", when Other => "OTHER");

      function Link_Name (Reactor, Number : Natural) return Str
         is (Image (Long (Reactor)) & "-" & Image (Long (Number)));

      function Total_Open return Long
         is (Telemetry.Value (Open_Connections (Http_Mode)) + Telemetry.Value (Open_Connections (Stream_Mode))
             + Telemetry.Value (Open_Connections (Socket_Mode)) + Telemetry.Value (Open_Connections (Http_2_Mode)));

      procedure Set_Client (This : in out Exchange; Text : Str) is
         begin
            This.Client_Length := Natural'Min (Text'Length, This.Client'Length);
            This.Client (1..This.Client_Length) := Text (Text'First..Text'First + This.Client_Length - 1);
         end;

      function Forwarded_Client (Header : Str) return Str is
         First : Positive := Header'First;
         Last  : Natural  := Header'Last;
         begin
            for Index in reverse Header'Range loop
               if Header (Index) = ',' then
                  First := Index + 1;
                  exit;
               end if;
            end loop;
            while First <= Last and then Header (First) = ' ' loop
               First := First + 1;
            end loop;
            while Last >= First and then Header (Last) = ' ' loop
               Last := Last - 1;
            end loop;
            if Last - First + 1 not in 2..64 then
               return "";
            end if;
            declare
               Candidate : Str renames Header (First..Last);
               Address   : IP_Address;
               Valid     : Boolean;
               Colon     : Natural := 0;
               Colons    : Natural := 0;
            begin
               Parse_Address (Candidate, Address, Valid);
               if not Valid then
                  for Index in Candidate'Range loop
                     if Candidate (Index) = ':' then
                        Colon  := Index;
                        Colons := Colons + 1;
                     end if;
                  end loop;
                  if Colon > Candidate'First + 1 and then Candidate (Candidate'First) = '['
                     and then Candidate (Colon - 1) = ']'
                  then
                     Parse_Address (Candidate (Candidate'First..Colon - 1), Address, Valid);
                  elsif Colons = 1 and then Colon > Candidate'First then
                     Parse_Address (Candidate (Candidate'First..Colon - 1), Address, Valid);
                     Valid := Valid and then Family_Of (Address) = Version_4;
                  end if;
               end if;
               return (if Valid then Sparrow.Image (Sparrow.Unmapped (Address)) else "");
            end;
         end;

      -- Some proxies add a header of their own below the client's instead of extending it, so the last one counts.
      function Forwarded_For (Request : Http.Http_Request) return Str is
         begin
            if not Http.Loaded (Request) then return ""; end if;
            for I in reverse 1..Request.Head.Header_Total loop
               if Sparrow.Equal_Case_Insensitive (Sparrow.Slice (Request.Bytes.Data.all, Request.Head.Headers (I).Name),
                                                  "X-Forwarded-For")
               then
                  return Sparrow.Slice (Request.Bytes.Data.all, Request.Head.Headers (I).Value);
               end if;
            end loop;
            return "";
         end;

      procedure Begin_Request (This : in out Exchange; Peer : IP_Address; Request : Http.Http_Request) is
         PATH : constant Str := Http.Path (Request);
         begin
            This.Trace := Http.Start_Trace (Http.Header (Request, "X-Request-Id"),
                                           Http.Header (Request, "traceparent"),
                                           Trust_Callers => Active_Settings.Trust_Trace);
            This.Pending_Log := True;
            This.Parsed      := True;
            This.Route_Index := 0;
            This.Requests_Seen := (if This.Requests_Seen = Natural'Last then 1 else This.Requests_Seen + 1);
            This.Log_Verb    := Http.Verb (Request);
            This.Path_Length := Natural'Min (PATH'Length, This.Log_Path'Length);
            This.Log_Path (1..This.Path_Length) := PATH (PATH'First..PATH'First + This.Path_Length - 1);
            This.Started     := Sparrow.Monotonic;
            This.Span_Started := (if Http.Recording (This.Trace) then Http.Now else 0);
            Set_Client (This, Sparrow.Image (Peer));
            if Active_Settings.Behind_Proxy then
               declare
                  FORWARDED : constant Str := Forwarded_Client (Forwarded_For (Request));
               begin
                  if FORWARDED'Length > 0 then
                     Set_Client (This, FORWARDED);
                  end if;
               end;
            end if;
         end;

      procedure Begin_Unparsed (This : in out Exchange; Peer : IP_Address) is
         begin
            This.Trace       := Http.Start_Trace ("", "", Trust_Callers => False);
            This.Pending_Log := True;
            This.Parsed      := False;
            This.Path_Length := 0;
            This.Route_Index := 0;
            This.Started     := Sparrow.Monotonic;
            This.Span_Started := (if Http.Recording (This.Trace) then Http.Now else 0);
            Set_Client (This, Sparrow.Image (Peer));
         end;

      procedure Record_Request (This : in out Exchange; Status : Status_Code; Elapsed : Duration) is
         ROUTES : constant Route_Metrics_Access := By_Route;
         begin
            if ROUTES /= null and then This.Route_Index in ROUTES'Range then
               Telemetry.Add (ROUTES (This.Route_Index).Requests (Natural (Status) / 100));
               Telemetry.Observe (ROUTES (This.Route_Index).Latency, Elapsed);
            end if;
            if This.Span_Started /= 0 then
               declare
                  Item : Http.Finished_Span;
                  ROUTE : constant Str :=
                     (if This.Route_Index > 0 and then Active_Routes /= null
                      then Http.Pattern (Active_Routes.all, This.Route_Index) else "");
                  VERB : constant Str := (if This.Parsed then Method_Name (This.Log_Verb) else "HTTP");
               begin
                  Item.Trace   := This.Trace;
                  Item.Kind    := Http.Server;
                  Item.Started := This.Span_Started;
                  Item.Ended   := This.Span_Started + Sparrow.Unix_Nanoseconds (Long_Float (Elapsed) * 1.0E9);
                  Item.Failed  := Status >= 500;
                  Item.Verb    := This.Log_Verb;
                  Item.Status  := Natural (Status);
                  Http.Put_Text (Item.Name, Item.Name_Length, (if ROUTE'Length > 0 then VERB & " " & ROUTE else VERB));
                  Http.Put_Text (Item.Route, Item.Route_Length, ROUTE);
                  Http.Put_Text (Item.Path, Item.Path_Length, This.Log_Path (1..This.Path_Length));
                  This.Span_Started := 0;
                  Http.Finish (Item);
               end;
            end if;
         end;

      procedure Access_Log (This : in out Exchange; Status : Status_Code; Bytes : Natural; Kind : Str := "") is
         ELAPSED : constant Duration   := Sparrow.Monotonic - This.Started;
         LEVEL   : constant Telemetry.Log_Level := (if Status >= 500 then Telemetry.Error_Level else Telemetry.Info_Level);
         begin
            This.Pending_Log := False;
            Record_Request (This, Status, ELAPSED);
            if not Active_Settings.Access_Log or else not Telemetry.Log_Enabled (LEVEL) then
               return;
            end if;
            declare
               Line       : Telemetry.Line_Builder (Capacity => 2048);
               REQUEST_ID : constant Str := Http.Request_Id (This.Trace);
            begin
               Telemetry.Start (Line, LEVEL, "request");
               if REQUEST_ID'Length > 0 then
                  Telemetry.Add (Line, "request_id", REQUEST_ID);
                  if REQUEST_ID /= Http.Trace_Id (This.Trace) then
                     Telemetry.Add (Line, "trace_id", Http.Trace_Id (This.Trace));
                  end if;
               end if;
               Telemetry.Add (Line, "method", (if This.Parsed then Method_Name (This.Log_Verb) else "-"));
               Telemetry.Add (Line, "path", (if This.Parsed then Str'(This.Log_Path (1..This.Path_Length)) else "-"));
               Telemetry.Add (Line, "status", Long (Status));
               Telemetry.Add (Line, "bytes", Long (Bytes));
               Telemetry.Add (Line, "ms", ELAPSED);
               Telemetry.Add (Line, "client", This.Client (1..This.Client_Length));
               if Kind'Length > 0 then
                  Telemetry.Add (Line, "kind", Kind);
               end if;
               if This.Link_Number > 0 and then Telemetry.Log_Enabled (Telemetry.Debug_Level) then
                  Telemetry.Add (Line, "connection", Link_Name (This.Link_Reactor, This.Link_Number));
                  Telemetry.Add (Line, "nth", Long (This.Requests_Seen));
               end if;
               Telemetry.Write (Line);
            end;
         end;

      procedure Drop_Held (This : in out Connection) is
         Item : Job_Access := This.Held_First;
         Next : Job_Access;
         begin
            while Item /= null loop
               Next := Item.Next;
               Free (Item);
               Item := Next;
            end loop;
            This.Held_First := null;
            This.Held_Last  := null;
         end;

      procedure Set_Live (Owner : Reactor_State; Slot : Positive; Live_Now : Boolean) is
         begin
            Live (Owner.Id) (Slot) := Live_Value (if Live_Now then Owner.Slots (Slot).Generation + 1 else 0);
         end;

      ------------------
      -- HTTP/2 Lanes --
      ------------------

      HTTP_2_FILL : constant := 65_536;
      FILE_PIECE  : constant := 65_536;

      -- Appends the next piece of a file being sent; Read is False when the file failed or ended early.
      procedure Read_Source (Source : in out File_Handle; From, Left : in out Long; Into : in out Buffer; Read : out Boolean) is
         SIZE : constant Natural := Natural (Long'Min (Left, FILE_PIECE));
         Got  : Natural;
         begin
            Reserve (Into, SIZE);
            Got  := Sparrow.Read_Part (Source, From, Into.Data (Into.Length + 1)'Address, SIZE);
            Extend (Into, Got);
            From := From + Long (Got);
            Left := Left - Long (Got);
            Read := Got = SIZE;
            if Left = 0 or else not Read then
               Close_Quietly (Source);
               Left := 0;
            end if;
         exception
            when Sparrow.Use_Error =>
               Close_Quietly (Source);
               Left := 0;
               Read := False;
         end;

      procedure Set_Lane_Live (Owner : Reactor_State; Slot : Positive; Place : Http_2.Lane; Stream : Http_2.Stream_Id) is
         begin
            Lanes (Owner.Id) (Slot).Streams (Place) := Lane_Stream (Stream);
         end;

      procedure Drop_Held (Item : in out Lane_State) is
         Held : Job_Access := Item.Held_First;
         Next : Job_Access;
         begin
            while Held /= null loop
               Next := Held.Next;
               Free (Held);
               Held := Next;
            end loop;
            Item.Held_First := null;
            Item.Held_Last  := null;
         end;

      procedure End_Lane (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Abandoned : Boolean) is
         Item : Lane_State renames Owner.Slots (Slot).Link.Lanes (Place);
         begin
            if Abandoned and then Item.Log.Pending_Log then
               Access_Log (Item.Log, CLIENT_CLOSED, 0, "abandoned");
            end if;
            if Item.Body_Open then
               Lanes (Owner.Id) (Slot).Pipes (Place).Break (CLIENT_CLOSED);
            end if;
            Drop_Held (Item);
            Close_Quietly (Item.Source);
            Item.Source_Left := 0;
            Set_Lane_Live (Owner, Slot, Place, 0);
            Item.Stream          := 0;
            Item.Busy            := False;
            Item.Streaming       := False;
            Item.Heartbeat       := False;
            Item.Body_Open       := False;
            Item.Log.Pending_Log := False;
         end;

      procedure Close_Connection (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if not This.Open then
               return;
            end if;
            if This.Mode = Http_2_Mode then
               for Place in Http_2.Lane loop
                  if This.Link.Lanes (Place).Stream /= 0 then
                     End_Lane (Owner, Slot, Place, Abandoned => True);
                  end if;
               end loop;
               Http_2.Free (This.Link.Session);
            end if;
            This.Fresh := False;
            Set_Live (Owner, Slot, False);
            if This.Current.Pending_Log then
               Access_Log (This.Current, CLIENT_CLOSED, 0, "abandoned");
            end if;
            if This.Mode = Socket_Mode and then This.Endpoint > 0 then
               declare
                  CLIENT : constant Connection_Id :=
                     (Reactor => Owner.Id, Slot => Slot, Generation => This.Generation, Stream => 0);
               begin
                  if Endpoints (This.Endpoint).Run = Http.On_Reactor then
                     Deliver_Close (This.Endpoint, CLIENT);
                  else
                     declare
                        Item     : Job_Access := new Job;
                        Accepted : Boolean;
                     begin
                        Item.Kind       := Socket_Closed;
                        Item.Endpoint   := This.Endpoint;
                        Item.Reactor    := Owner.Id;
                        Item.Slot       := Slot;
                        Item.Generation := This.Generation;
                        Work_Queue.Push (Item, Accepted);
                        if not Accepted then
                           Deliver_Close (Item.Endpoint, CLIENT);
                           Free (Item);
                        end if;
                     end;
                  end if;
               end;
            end if;
            if This.Streaming then
               Pipes (Owner.Id) (Slot).Break (CLIENT_CLOSED);
            end if;
            This.Streaming    := False;
            This.Decoding     := False;
            This.Body_Routed  := False;
            This.Body_Blocked := False;
            Telemetry.Add (Open_Connections (This.Mode), -1);
            if Telemetry.Log_Enabled (Telemetry.Debug_Level) then
               declare
                  Line : Telemetry.Line_Builder (Capacity => 512);
               begin
                  Telemetry.Start (Line, Telemetry.Debug_Level, "connection closed");
                  Telemetry.Add (Line, "connection", Link_Name (This.Current.Link_Reactor, This.Current.Link_Number));
                  Telemetry.Add (Line, "mode", (case This.Mode is
                                           when Http_Mode   => "http",      when Stream_Mode => "event stream",
                                           when Socket_Mode => "websocket", when Http_2_Mode => "http/2"));
                  Telemetry.Add (Line, "by", (if This.Peer_Done then "client"
                                         elsif Owner.Now - This.Last_Activity >= Active_Settings.Idle_Timeout then "idle"
                                         else "server"));
                  Telemetry.Add (Line, "requests", Long (This.Current.Requests_Seen));
                  Telemetry.Add (Line, "open_ms", Long (Owner.Now - This.Opened_At));
                  Telemetry.Add (Line, "open", Total_Open);
                  Telemetry.Add (Line, "streams", Telemetry.Value (Open_Connections (Stream_Mode)));
                  Telemetry.Write (Line);
               end;
            end if;
            This.Mode         := Http_Mode;
            This.Endpoint     := 0;
            This.Heartbeat    := False;
            This.Message_Open := False;
            Free (This.Message);
            Drop_Held (This);
            Close_Quietly (This.Source);
            This.Source_Left := 0;
            Unwatch (Owner.Events, This.Socket);
            Tls.Free (This.Channel);
            Close (This.Socket);
            Owner.By_Socket.Exclude (This.Socket);
            This.Socket      := NO_DESCRIPTOR;
            This.Open        := False;
            This.Busy        := False;
            This.Generation  := This.Generation + 1;
            This.Output_Sent := 0;
            Free (This.Input);
            Free (This.Output);
            Owner.Free_Total := Owner.Free_Total + 1;
            Owner.Free_Slots (Owner.Free_Total) := Slot;
            Owner.Active := Owner.Active - 1;
         end;

      -- Tops up each HTTP/2 lane sending a file once the session has sent most of what it holds.
      procedure Feed_Files (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         Read : Boolean;
         begin
            for Place in Http_2.Lane loop
               declare
                  Lane : Lane_State renames This.Link.Lanes (Place);
               begin
                  if Lane.Source_Left > 0 and then Http_2.Unsent (This.Link.Session, Place) < FILE_PIECE then
                     if Http_2.Takes_Push (This.Link.Session, Place) then
                        Clear (Owner.Piece);
                        Read_Source (Lane.Source, Lane.Source_From, Lane.Source_Left, Owner.Piece, Read);
                        if not Read then
                           Close_Connection (Owner, Slot);
                           return;
                        end if;
                        Http_2.Push (This.Link.Session, Place, Owner.Piece.Data (1..Owner.Piece.Length));
                        Lane.Last_Output   := Owner.Now;
                        This.Last_Activity := Owner.Now;
                        if Lane.Source_Left = 0 then
                           Http_2.Finish (This.Link.Session, Place);
                           End_Lane (Owner, Slot, Place, Abandoned => False);
                        end if;
                     else
                        End_Lane (Owner, Slot, Place, Abandoned => True);
                     end if;
                  end if;
               end;
            end loop;
            if Capacity (Owner.Piece) > KEEP_OUTPUT_CAPACITY + FILE_PIECE then Free (Owner.Piece); end if;
         end;

      procedure Flush_Output (Owner : in out Reactor_State; Slot : Positive) is
         This    : Connection renames Owner.Slots (Slot).all;
         Read    : Boolean;
         Count   : Integer;
         Done    : Natural;
         Result  : Tls.Outcome;
         Failure : Error;
         begin
            This.Wants_Write := False;
            <<Refill>>
            while This.Open and then Output_Pending (This) loop
               declare
                  Rest : Str renames This.Output.Data (This.Output_Sent + 1..This.Output.Length);
               begin
                  if Tls.Is_Active (This.Channel) then
                     Tls.Send (This.Channel, Rest, Done, Result);
                     case Result is
                        when Tls.Done =>
                           This.Output_Sent := This.Output_Sent + Done;
                        when Tls.Want_Write | Tls.Want_Read =>
                           This.Wants_Write := Result = Tls.Want_Write;
                           exit;
                        when Tls.Closed | Tls.Failed =>
                           Close_Connection (Owner, Slot);
                           return;
                     end case;
                  else
                     Send (This.Socket, Rest, Count, Failure);
                     if Count >= 0 then
                        This.Output_Sent := This.Output_Sent + Count;
                     elsif Failure.Kind = Would_Block then
                        This.Wants_Write := True;
                        exit;
                     elsif Failure.Kind /= Interrupted then
                        Close_Connection (Owner, Slot);
                        return;
                     end if;
                  end if;
               end;
            end loop;

            if not Output_Pending (This) then
               This.Output_Sent := 0;
               if Capacity (This.Output) > KEEP_OUTPUT_CAPACITY + FILE_PIECE then
                  Free (This.Output);
               else
                  Clear (This.Output);
               end if;
               if This.Source_Left > 0 then
                  Read_Source (This.Source, This.Source_From, This.Source_Left, This.Output, Read);
                  if not Read then
                     Close_Connection (Owner, Slot);
                     return;
                  end if;
                  This.Last_Activity := Owner.Now;
                  goto Refill;
               end if;
               if This.Mode = Http_2_Mode and then not This.Close_After then
                  Feed_Files (Owner, Slot);
                  if not This.Open then
                     return;
                  end if;
                  Http_2.Fill (This.Link.Session, This.Output, HTTP_2_FILL);
                  if This.Output.Length > 0 then
                     goto Refill;
                  end if;
               end if;
               if This.Close_After and then not This.Busy then
                  Close_Connection (Owner, Slot);
                  return;
               end if;
            end if;
            Update_Interest (Owner, This);
         end;

      -------------
      -- Framing --
      -------------

      function Hex_Image (Value : Natural) return Str is
         DIGITS_OF : constant Str := "0123456789abcdef";
         Result    : Str (1..16);
         First     : Positive     := Result'Last + 1;
         Rest      : Natural      := Value;
         begin
            loop
               First := First - 1;
               Result (First) := DIGITS_OF (Rest mod 16 + 1);
               Rest := Rest / 16;
               exit when Rest = 0;
            end loop;
            return Result (First..Result'Last);
         end;

      procedure Append_Chunk (Into : in out Buffer; Data : Str) is
         begin
            if Data'Length > 0 then
               Append (Into, Hex_Image (Data'Length) & CRLF);
               Append (Into, Data);
               Append (Into, CRLF);
            end if;
         end;

      procedure Append_Frame (Into : in out Buffer; Opcode : Natural; Data : Str) is
         LENGTH : constant Natural := Data'Length;
         begin
            Append (Into, Char'Val (16#80# + Opcode));
            if LENGTH < 126 then
               Append (Into, Char'Val (LENGTH));
            elsif LENGTH < 65_536 then
               Append (Into, Char'Val (126));
               Append_Big_Endian (Into, Unsigned_16 (LENGTH));
            else
               Append (Into, Char'Val (127));
               Append_Big_Endian (Into, Unsigned_64 (LENGTH));
            end if;
            Append (Into, Data);
         end;

      function Close_Payload (Code : Natural) return Str
         is (Char'Val (Code / 256), Char'Val (Code mod 256));

      procedure Close_Socket (Owner : in out Reactor_State; Slot : Positive; Code : Natural) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if not This.Close_After then
               Append_Frame (This.Output, Frames.CLOSE, Close_Payload (Code));
               This.Close_After := True;
               Set_Live (Owner, Slot, False);
            end if;
            Flush_Output (Owner, Slot);
         end;

      procedure End_Stream (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if not This.Close_After then
               Append (This.Output, "0" & CRLF & CRLF);
               This.Close_After := True;
               Set_Live (Owner, Slot, False);
            end if;
            Flush_Output (Owner, Slot);
         end;

      procedure Deliver_Push (Owner : in out Reactor_State; Slot : Positive; Item : Job) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if not This.Open or else This.Close_After then
               return;
            end if;
            case This.Mode is
               when Http_Mode | Http_2_Mode =>
                  null;
               when Stream_Mode =>
                  if Item.Kind = Push_Close then
                     End_Stream (Owner, Slot);
                     return;
                  end if;
                  Append_Chunk (This.Output, Content (Item.Data));
               when Socket_Mode =>
                  if Item.Kind = Push_Close then
                     Close_Socket (Owner, Slot, 1000);
                     return;
                  end if;
                  Append_Frame (This.Output, (if Item.Binary then Frames.BINARY else Frames.TEXT), Content (Item.Data));
                  Telemetry.Add (Messages_Out);
            end case;
            if This.Output.Overflowed or else This.Output.Length - This.Output_Sent > MAX_PENDING_OUTPUT then
               Telemetry.Add (Slow_Dropped);
               Close_Connection (Owner, Slot);
               return;
            end if;
            This.Last_Output := Owner.Now;
            Flush_Output (Owner, Slot);
         end;

      procedure Respond (Owner      : in out Reactor_State;
                         Slot       : Positive;
                         Response   : in out Http.Http_Response;
                         Keep_Alive : Boolean;
                         Is_Head    : Boolean) is
         This   : Connection renames Owner.Slots (Slot).all;
         Now    : Sparrow.Unix_Seconds;
         Status : Status_Code := Response.Status;
         Bytes  : Natural     :=
            (if Is_Head then 0 else Natural (Long'Min (Long (Response.Content.Length) + Response.File_Left, Long (Natural'Last))));
         KIND   : constant Str :=
            (if Response.Mode = STREAM and then not Is_Head then "stream"
             elsif Response.Mode = UPGRADE and then Response.Status = 101 then "websocket" else "");
         begin
            if This.Current.Pending_Log and then This.Current.Trace.Id_Length > 0 and then Http.Valid (Response) then
               Http.Set_Header (Response, "X-Request-Id", Http.Request_Id (This.Current.Trace));
            end if;
            This.Close_After := This.Close_After or else not Keep_Alive or else Response.Close or else Stopping
                          or else not Http.Valid (Response);
            Sparrow.Read_Clock (Now);
            if not Http.Valid (Response) or else Response.Headers.Overflowed or else Response.Content.Overflowed then
               declare
                  Failed : Http.Http_Response;
               begin
                  Http.Fail (Failed, INTERNAL_SERVER_ERROR);
                  Http.Write_Head (Failed, This.Output, Now, Keep_Alive => False);
                  Append (This.Output, Content (Failed.Content));
                  Status := INTERNAL_SERVER_ERROR;
                  Bytes  := Failed.Content.Length;
                  Http.Free (Failed);
               end;
               Telemetry.Error ("a response was too large or malformed", Http.Trace_Fields (This.Current.Trace));
               Set_Live (Owner, Slot, False);
            elsif Response.Mode = STREAM and then not Is_Head then
               Http.Write_Head (Response, This.Output, Now, Keep_Alive => True);
               Append_Chunk (This.Output, Content (Response.Content));
               Change_Mode (This, Stream_Mode);
               if Telemetry.Log_Enabled (Telemetry.Debug_Level) then
                  declare
                     Line : Telemetry.Line_Builder (Capacity => 512);
                  begin
                     Telemetry.Start (Line, Telemetry.Debug_Level, "event stream opened");
                     Telemetry.Add (Line, "connection", Link_Name (This.Current.Link_Reactor, This.Current.Link_Number));
                     Telemetry.Add (Line, "open", Total_Open);
                     Telemetry.Add (Line, "streams", Telemetry.Value (Open_Connections (Stream_Mode)));
                     Telemetry.Write (Line);
                  end;
               end if;
               This.Heartbeat   := Response.Heartbeat;
               This.Close_After := False;
               Set_Live (Owner, Slot, True);
            elsif Response.Mode = UPGRADE and then Response.Status = 101
               and then Response.Endpoint in 1..Endpoint_Total
            then
               Http.Write_Head (Response, This.Output, Now, Keep_Alive => True);
               Change_Mode (This, Socket_Mode);
               This.Endpoint    := Response.Endpoint;
               This.Close_After := False;
               This.Ping_Sent   := False;
               Set_Live (Owner, Slot, True);
            else
               Http.Write_Head (Response, This.Output, Now, Keep_Alive => not This.Close_After);
               if not Is_Head then
                  Append (This.Output, Content (Response.Content));
                  This.Source      := Response.File;
                  This.Source_From := Response.File_From;
                  This.Source_Left := Response.File_Left;
                  Response.File    := NO_FILE;
               end if;
               if This.Mode = Http_Mode then
                  Set_Live (Owner, Slot, False);
               end if;
            end if;

            if This.Current.Pending_Log then
               Access_Log (This.Current, Status, Bytes, KIND);
            end if;
            if This.Output.Overflowed then
               Close_Connection (Owner, Slot);
               return;
            end if;
            This.Last_Activity := Owner.Now;
            This.Last_Output   := Owner.Now;

            declare
               Item : Job_Access := This.Held_First;
               Next : Job_Access;
            begin
               This.Held_First := null;
               This.Held_Last  := null;
               while Item /= null loop
                  Next := Item.Next;
                  if This.Open and then This.Mode /= Http_Mode then
                     Deliver_Push (Owner, Slot, Item.all);
                  end if;
                  Free (Item);
                  Item := Next;
               end loop;
            end;
            if This.Open then
               Flush_Output (Owner, Slot);
            end if;
         end;

      procedure Respond_Status (Owner : in out Reactor_State; Slot : Positive; Status : Status_Code; Close : Boolean) is
         Answer : Http.Http_Response;
         begin
            Http.Fail (Answer, Status);
            Answer.Close := Close;
            Respond (Owner, Slot, Answer, Keep_Alive => not Close, Is_Head => False);
            Http.Free (Answer);
         end;

      ------------------------
      -- HTTP/2 Connections --
      ------------------------

      procedure Begin_Http_2 (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if This.Link = null then
               This.Link := new Http_2_State;
            end if;
            if Lanes (Owner.Id) = null then
               Lanes (Owner.Id) := new Lane_Slots'(Owner.Slots'Range => null);
            end if;
            if Lanes (Owner.Id) (Slot) = null then
               Lanes (Owner.Id) (Slot) := new Lane_Record;
            end if;
            This.Fresh := False;
            Change_Mode (This, Http_2_Mode);
            Set_Live (Owner, Slot, True);
            Http_2.Start (This.Link.Session, Parse_Limits, This.Output);
         end;

      function Lane_Pipe (Owner : Reactor_State; Slot : Positive; Place : Http_2.Lane) return Pipe_Access is
         Lane_Pipes : Lane_Record renames Lanes (Owner.Id) (Slot).all;
         begin
            if Lane_Pipes.Pipes (Place) = null then
               Lane_Pipes.Pipes (Place) := new Body_Pipe;
            end if;
            return Lane_Pipes.Pipes (Place);
         end;

      procedure Deliver_Lane_Push (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Item : Job) is
         This : Connection renames Owner.Slots (Slot).all;
         Lane : Lane_State renames This.Link.Lanes (Place);
         begin
            if not Lane.Streaming then
               return;
            end if;
            if Item.Kind = Push_Close then
               Http_2.Finish (This.Link.Session, Place);
               End_Lane (Owner, Slot, Place, Abandoned => False);
               return;
            end if;
            Http_2.Push (This.Link.Session, Place, Content (Item.Data));
            Lane.Last_Output := Owner.Now;
            if Http_2.Pending_Data (This.Link.Session) > MAX_PENDING_OUTPUT then
               Telemetry.Add (Slow_Dropped);
               Close_Connection (Owner, Slot);
            end if;
         end;

      procedure Respond_Http_2 (Owner    : in out Reactor_State;
                                Slot     : Positive;
                                Place    : Http_2.Lane;
                                Response : in out Http.Http_Response) is
         This      : Connection renames Owner.Slots (Slot).all;
         Lane      : Lane_State renames This.Link.Lanes (Place);
         Now       : Sparrow.Unix_Seconds;
         Status    : Status_Code := Response.Status;
         Streaming : Boolean     := Response.Mode = STREAM and then not Lane.Is_Head;
         Sending   : Boolean     := Response.File_Left > 0 and then not Lane.Is_Head;
         Lines     : Buffer;
         Length    : Long;
         Bytes     : Natural;
         begin
            if Lane.Log.Pending_Log and then Lane.Log.Trace.Id_Length > 0 and then Http.Valid (Response) then
               Http.Set_Header (Response, "X-Request-Id", Http.Request_Id (Lane.Log.Trace));
            end if;
            if not Http.Valid (Response) or else Response.Headers.Overflowed or else Response.Content.Overflowed
               or else (Response.Mode = UPGRADE and then Response.Status = 101)
            then
               Telemetry.Error ("a response was too large or malformed, or an upgrade over HTTP/2",
                           Http.Trace_Fields (Lane.Log.Trace));
               Http.Free (Response);
               Http.Fail (Response, INTERNAL_SERVER_ERROR);
               Status    := INTERNAL_SERVER_ERROR;
               Streaming := False;
               Sending   := False;
            end if;

            Sparrow.Read_Clock (Now);
            Append (Lines, "Date: ");
            Append (Lines, Sparrow.Http_Date (Now));
            Append (Lines, CRLF);
            Append (Lines, Content (Response.Headers));
            Length := (if Streaming or else Status < 200 or else Status in NO_CONTENT | NOT_MODIFIED then -1
                       else Long (Response.Content.Length) + Response.File_Left);
            Bytes  := (if Lane.Is_Head then 0
                       else Natural (Long'Min (Long (Response.Content.Length) + Response.File_Left, Long (Natural'Last))));
            if Lane.Is_Head then
               Clear (Response.Content);
            end if;
            Http_2.Respond (This.Link.Session, Place, Status, Content (Lines), Response.Content, Length,
                            Finished => not (Streaming or else Sending), Output => This.Output);
            Free (Lines);
            if Lane.Log.Pending_Log then
               Access_Log (Lane.Log, Status, Bytes, (if Streaming then "stream" else ""));
            end if;
            This.Last_Activity := Owner.Now;
            Lane.Busy := False;

            if Sending then
               Lane.Source      := Response.File;
               Lane.Source_From := Response.File_From;
               Lane.Source_Left := Response.File_Left;
               Response.File    := NO_FILE;
            elsif Streaming then
               Lane.Streaming   := True;
               Lane.Heartbeat   := Response.Heartbeat;
               Lane.Last_Output := Owner.Now;
               declare
                  Held : Job_Access := Lane.Held_First;
                  Next : Job_Access;
               begin
                  Lane.Held_First := null;
                  Lane.Held_Last  := null;
                  while Held /= null loop
                     Next := Held.Next;
                     if This.Open and then Lane.Streaming then
                        Deliver_Lane_Push (Owner, Slot, Place, Held.all);
                     end if;
                     Free (Held);
                     Held := Next;
                  end loop;
               end;
            else
               End_Lane (Owner, Slot, Place, Abandoned => False);
            end if;
         end;

      procedure Respond_Http_2_Status (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Status : Status_Code) is
         Answer : Http.Http_Response;
         begin
            Http.Fail (Answer, Status);
            Respond_Http_2 (Owner, Slot, Place, Answer);
            Http.Free (Answer);
         end;

      procedure Feed_Lane (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane) is
         This  : Connection renames Owner.Slots (Slot).all;
         Lane  : Lane_State renames This.Link.Lanes (Place);
         Pipe  : Body_Pipe renames Lanes (Owner.Id) (Slot).Pipes (Place).all;
         Taken : Natural;
         begin
            declare
               DATA : constant Str := Http_2.Received (This.Link.Session, Place);
            begin
               if DATA'Length > 0 then
                  Pipe.Put (DATA, Taken);
                  Http_2.Take_Body (This.Link.Session, Place, Taken, This.Output);
               end if;
            end;
            if Http_2.Body_Too_Long (This.Link.Session, Place) then
               Pipe.Break (PAYLOAD_TOO_LARGE);
               Lane.Body_Open := False;
            elsif Http_2.Body_Ended (This.Link.Session, Place) then
               Pipe.Finish;
               Lane.Body_Open := False;
            end if;
         end;

      procedure Start_Lane (This    : in out Connection;
                            Place   : Http_2.Lane;
                            Stream  : Http_2.Stream_Id;
                            Request : in out Http.Http_Request) is
         Lane : Lane_State renames This.Link.Lanes (Place);
         begin
            Lane.Stream  := Stream;
            Lane.Is_Head := Http.Verb (Request) = Head;
            Begin_Request (Lane.Log, This.Peer, Request);
            Http.Set_Client_Address (Request, Lane.Log.Client (1..Lane.Log.Client_Length));
         end;

      procedure Run_Lane (Owner : in out Reactor_State;
                          Slot  : Positive;
                          Place : Http_2.Lane;
                          Item  : in out Job_Access;
                          Route : Http.Route_Match) is
         This : Connection renames Owner.Slots (Slot).all;
         Lane : Lane_State renames This.Link.Lanes (Place);
         CLIENT   : constant Connection_Id :=
            (Reactor => Owner.Id, Slot => Slot, Generation => This.Generation, Stream => Natural (Lane.Stream));
         Accepted : Boolean;
         begin
            Lane.Busy := True;
            Set_Lane_Live (Owner, Slot, Place, Lane.Stream);
            if Route.Run = Http.On_Reactor then
               Call (Route.Action, Item.Request, Item.Response, REACTOR_TASK, CLIENT, Lane.Log.Trace);
               Respond_Http_2 (Owner, Slot, Place, Item.Response);
               Free (Item);
               return;
            end if;
            Item.Action     := Route.Action;
            Item.Reactor    := Owner.Id;
            Item.Slot       := Slot;
            Item.Generation := This.Generation;
            Item.Stream     := Natural (Lane.Stream);
            Item.Trace      := Lane.Log.Trace;
            Work_Queue.Push (Item, Accepted);
            if not Accepted then
               Free (Item);
               Telemetry.Add (Rejected);
               Respond_Http_2_Status (Owner, Slot, Place, SERVICE_UNAVAILABLE);
            end if;
         end;

      procedure Dispatch_Http_2 (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Stream : Http_2.Stream_Id) is
         This  : Connection renames Owner.Slots (Slot).all;
         Lane  : Lane_State renames This.Link.Lanes (Place);
         Item  : Job_Access := new Job;
         Bytes : Buffer;
         Valid : Boolean;
         Route : Http.Route_Match;
         begin
            Lane := (others => <>);
            Lane.Stream := Stream;
            Http_2.Take_Request (This.Link.Session, Place, Bytes);
            Http.Load (Item.Request, Bytes, Valid);
            Free (Bytes);
            if not Valid then
               Free (Item);
               Begin_Unparsed (Lane.Log, This.Peer);
               Respond_Http_2_Status (Owner, Slot, Place, BAD_REQUEST);
               return;
            end if;
            Start_Lane (This, Place, Stream, Item.Request);
            Http.Find (Active_Routes.all, Item.Request, Route);
            Lane.Log.Route_Index := Route.Index;
            if Route.Action = null then
               Free (Item);
               Respond_Http_2_Status (Owner, Slot, Place, (if Route.Path_Matched then METHOD_NOT_ALLOWED else NOT_FOUND));
               return;
            end if;
            if Route.Body_Mode = Http.Streamed then
               Http.Set_Streamed (Item.Request);
               declare
                  PIPE : constant Pipe_Access := Lane_Pipe (Owner, Slot, Place);
               begin
                  PIPE.Open (This.Generation, Natural (Stream));
                  PIPE.Finish;
               end;
            end if;
            Run_Lane (Owner, Slot, Place, Item, Route);
         end;

      procedure Route_Http_2_Body (Owner : in out Reactor_State; Slot : Positive; Place : Http_2.Lane; Stream : Http_2.Stream_Id) is
         This  : Connection renames Owner.Slots (Slot).all;
         Lane  : Lane_State renames This.Link.Lanes (Place);
         Item  : Job_Access := new Job;
         Bytes : Buffer;
         Valid : Boolean;
         Route : Http.Route_Match;
         begin
            Append (Bytes, Http_2.Head (This.Link.Session, Place));
            Append (Bytes, CRLF);
            Http.Load_Head (Item.Request, Bytes, Valid);
            Free (Bytes);
            if Valid then
               Http.Find (Active_Routes.all, Item.Request, Route);
            end if;
            if not Valid or else Route.Action = null or else Route.Body_Mode = Http.Buffered then
               Free (Item);
               Http_2.Buffer_Body (This.Link.Session, Place, This.Output);
               return;
            end if;

            Http_2.Stream_Body (This.Link.Session, Place);
            Lane := (others => <>);
            Start_Lane (This, Place, Stream, Item.Request);
            Lane.Log.Route_Index := Route.Index;
            Lane_Pipe (Owner, Slot, Place).Open (This.Generation, Natural (Stream));
            Lane.Body_Open := True;
            Route.Run := Http.On_Worker;
            Run_Lane (Owner, Slot, Place, Item, Route);
            if This.Open and then Lane.Body_Open and then Http_2.Holds (This.Link.Session, Place, Stream) then
               Feed_Lane (Owner, Slot, Place);
            end if;
         end;

      procedure Handle_Http_2_Events (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         Item : Http_2.Event;
         begin
            while This.Open loop
               Http_2.Next_Event (This.Link.Session, Item);
               exit when Item.Kind = Http_2.No_Event;
               declare
                  Lane : Lane_State renames This.Link.Lanes (Item.Place);
                  HELD : constant Boolean := Http_2.Holds (This.Link.Session, Item.Place, Item.Stream);
               begin
                  case Item.Kind is
                     when Http_2.No_Event =>
                        null;
                     when Http_2.Head_Ready =>
                        if HELD then
                           if Route_Bodies then
                              Route_Http_2_Body (Owner, Slot, Item.Place, Item.Stream);
                           else
                              Http_2.Buffer_Body (This.Link.Session, Item.Place, This.Output);
                           end if;
                        end if;
                     when Http_2.Request_Ready =>
                        if HELD then
                           Dispatch_Http_2 (Owner, Slot, Item.Place, Item.Stream);
                        end if;
                     when Http_2.Refused =>
                        if HELD then
                           Lane := (others => <>);
                           Lane.Stream := Item.Stream;
                           Begin_Unparsed (Lane.Log, This.Peer);
                           Respond_Http_2_Status (Owner, Slot, Item.Place, Item.Status);
                        end if;
                     when Http_2.Body_Ready =>
                        if HELD and then Lane.Stream = Item.Stream and then Lane.Body_Open then
                           Feed_Lane (Owner, Slot, Item.Place);
                        end if;
                     when Http_2.Stream_Reset =>
                        if Lane.Stream = Item.Stream then
                           End_Lane (Owner, Slot, Item.Place, Abandoned => True);
                        end if;
                  end case;
               end;
            end loop;
         end;

      procedure Settle_Http_2 (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if not This.Open then
               return;
            end if;
            if Http_2.Failed (This.Link.Session) then
               This.Close_After := True;
               Clear (This.Input);
            elsif This.Peer_Done
               or else (Http_2.Going_Away (This.Link.Session) and then Http_2.Open_Streams (This.Link.Session) = 0)
            then
               This.Close_After := True;
            end if;
            Flush_Output (Owner, Slot);
         end;

      procedure Process_Http_2 (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         Used : Natural;
         begin
            if This.Input.Length > 0 and then not This.Close_After then
               Http_2.Receive (This.Link.Session, This.Input.Data (1..This.Input.Length), Owner.Now, Used, This.Output);
               if Used > 0 then
                  Consume (This.Input, Used);
                  This.Last_Activity := Owner.Now;
               end if;
            end if;
            Handle_Http_2_Events (Owner, Slot);
            Settle_Http_2 (Owner, Slot);
         end;

      procedure Dispatch_Message (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         Item : Job_Access := new Job;
         begin
            Item.Kind       := Socket_Message;
            Item.Endpoint   := This.Endpoint;
            Item.Binary     := This.Message_Kind;
            Item.Data       := This.Message;
            This.Message    := (others => <>);
            Item.Reactor    := Owner.Id;
            Item.Slot       := Slot;
            Item.Generation := This.Generation;
            Item.Trace      := This.Current.Trace;
            Telemetry.Add (Messages_In);
            if Endpoints (This.Endpoint).Run = Http.On_Reactor then
               if not Deliver_Message (Item.all, REACTOR_TASK) then
                  Close_Socket (Owner, Slot, 1011);
               end if;
               Free (Item);
            else
               declare
                  Accepted : Boolean;
               begin
                  Work_Queue.Push (Item, Accepted);
                  if Accepted then
                     This.Busy := True;
                     Update_Interest (Owner, This);
                  else
                     Free (Item);
                     Telemetry.Add (Rejected);
                     Close_Socket (Owner, Slot, 1013);
                  end if;
               end;
            end if;
         end;

      procedure Process_Frames (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         LARGEST : constant Natural :=
            Natural'Min (Endpoints (This.Endpoint).Max_Message,
                         Active_Settings.Limits.Max_Head_Length + Active_Settings.Limits.Max_Body_Length - 14);
         begin
            while This.Open and then not This.Busy and then not This.Close_After and then This.Input.Length >= 2 loop
               declare
                  Data : Str renames This.Input.Data (1..This.Input.Length);
                  HEAD : constant Frames.Frame_Head := Frames.Read_Head (Data, LARGEST);
               begin
                  case HEAD.Outcome is
                     when Frames.Short =>
                        exit;
                     when Frames.Refused =>
                        Close_Socket (Owner, Slot, HEAD.Close_Code);
                        return;
                     when Frames.Whole_Head =>
                        null;
                  end case;
                  if This.Message_Open and then HEAD.Kind = Frames.CONTINUATION
                     and then Long (This.Message.Length) + Long (HEAD.Payload_Length)
                           > Long (LARGEST)
                  then
                     Close_Socket (Owner, Slot, 1009);
                     return;
                  end if;

                  declare
                     TOTAL  : constant Positive := Frames.Total_Length (HEAD);
                     FINAL  : constant Boolean  := HEAD.Final;
                     OPCODE : constant Natural  := HEAD.Kind;
                  begin
                     if Data'Length < TOTAL then
                        Reserve (This.Input, TOTAL - This.Input.Length);
                        exit;
                     end if;
                     declare
                        PAYLOAD : constant Str := Frames.Unmasked (Data, HEAD);
                     begin
                        Consume (This.Input, TOTAL);
                        This.Last_Activity := Owner.Now;
                        This.Ping_Sent     := False;

                        case OPCODE is
                           when Frames.CONTINUATION | Frames.TEXT | Frames.BINARY =>
                              if (OPCODE = 0) /= This.Message_Open then
                                 Close_Socket (Owner, Slot, 1002);
                                 return;
                              end if;
                              if OPCODE /= 0 then
                                 This.Message_Open := True;
                                 This.Message_Kind := OPCODE = Frames.BINARY;
                                 Clear (This.Message);
                              end if;
                              Append (This.Message, PAYLOAD);
                              if FINAL then
                                 This.Message_Open := False;
                                 if not This.Message_Kind and then not Sparrow.Valid_Utf8 (Content (This.Message)) then
                                    Close_Socket (Owner, Slot, 1007);
                                    return;
                                 end if;
                                 Dispatch_Message (Owner, Slot);
                              end if;
                           when Frames.CLOSE =>
                              Close_Socket (Owner, Slot, (if PAYLOAD'Length >= 2 then Char'Pos (PAYLOAD (1)) * 256 + Char'Pos (PAYLOAD (2))
                                                          else 1000));
                              return;
                           when Frames.PING =>
                              Append_Frame (This.Output, Frames.PONG, PAYLOAD);
                              Flush_Output (Owner, Slot);
                           when Frames.PONG =>
                              null;
                           when others =>
                              Close_Socket (Owner, Slot, 1002);
                              return;
                        end case;
                     end;
                  end;
               end;
            end loop;
         end;

      --------------------
      -- Request Bodies --
      --------------------

      function Framing_For (Limit : Http.Body_Size) return Natural
         is (Natural (Http.Body_Size'Min (Http.Body_Size (Natural'Last / 2),
                                            Http.Body_Size (Active_Settings.Limits.Max_Head_Length) + Limit / 16)));

      procedure Decode_Chunks (This : in out Connection) is
         Scan     : Positive := This.Chunk_Kept + 1;
         Consumed : Natural;
         Content  : Sparrow.Span;
         Size     : Natural;
         begin
            while Scan <= This.Input.Length and then This.Chunk.State not in Chunked.Done | Chunked.Failed loop
               Chunked.Decode (This.Chunk, This.Input.Data (Scan..This.Input.Length), Consumed, Content);
               Size := Sparrow.Length (Content);
               if Size > 0 then
                  This.Input.Data (This.Chunk_Kept + 1..This.Chunk_Kept + Size) :=
                     This.Input.Data (Content.First..Content.Last);
                  This.Chunk_Kept := This.Chunk_Kept + Size;
               end if;
               Scan := Scan + Consumed;
            end loop;
            if Scan > This.Chunk_Kept + 1 then
               declare
                  REST : constant Natural := This.Input.Length - Scan + 1;
               begin
                  This.Input.Data (This.Chunk_Kept + 1..This.Chunk_Kept + REST) :=
                     This.Input.Data (Scan..This.Input.Length);
                  Truncate (This.Input, This.Chunk_Kept + REST);
               end;
            end if;
         end;

      procedure Send_Continue (Owner : in out Reactor_State; Slot : Positive; Head : Http.Request_Head) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if not This.Continue_Sent
               and then Sparrow.Equal_Case_Insensitive
                      (Sparrow.Slice (This.Input.Data (1..This.Input.Length),
                                       Http.Header_Value (This.Input.Data (1..This.Input.Length), Head, "Expect")),
                       "100-continue")
            then
               This.Continue_Sent := True;
               Append (This.Output, "HTTP/1.1 100 Continue" & CRLF & CRLF);
               Flush_Output (Owner, Slot);
            end if;
         end;

      procedure Open_Pipe (Owner : in out Reactor_State; Slot : Positive) is
         begin
            if Pipes (Owner.Id) = null then
               Pipes (Owner.Id) := new Pipe_Array'(Owner.Slots'Range => null);
            end if;
            if Pipes (Owner.Id) (Slot) = null then
               Pipes (Owner.Id) (Slot) := new Body_Pipe;
            end if;
            Pipes (Owner.Id) (Slot).Open (Owner.Slots (Slot).Generation);
         end;

      procedure Hand_To_Worker (Owner      : in out Reactor_State;
                                Slot       : Positive;
                                Item       : in out Job_Access;
                                Route      : Http.Route_Match;
                                Keep_Alive : Boolean;
                                Accepted   : in out Boolean) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            Item.Action      := Route.Action;
            Item.Reactor     := Owner.Id;
            Item.Slot        := Slot;
            Item.Generation  := This.Generation;
            Item.Trace       := This.Current.Trace;
            This.Close_After := not Keep_Alive;
            Set_Live (Owner, Slot, True);
            Work_Queue.Push (Item, Accepted);
            if Accepted then
               This.Busy := True;
               Update_Interest (Owner, This);
            else
               Free (Item);
               Telemetry.Add (Rejected);
            end if;
         end;

      procedure Feed_Body (Owner : in out Reactor_State; Slot : Positive) is
         This  : Connection renames Owner.Slots (Slot).all;
         Pipe  : Body_Pipe renames Pipes (Owner.Id) (Slot).all;
         Ready : Natural;
         Taken : Natural := 0;
         begin
            if This.Decoding then
               Decode_Chunks (This);
               Ready := This.Chunk_Kept;
            else
               Ready := Natural (Http.Body_Size'Min (This.Body_Left, Http.Body_Size (This.Input.Length)));
            end if;
            if Ready > 0 then
               Pipe.Put (This.Input.Data (1..Ready), Taken);
               Consume (This.Input, Taken);
               This.Last_Activity := Owner.Now;
               if This.Decoding then
                  This.Chunk_Kept := This.Chunk_Kept - Taken;
               else
                  This.Body_Left := This.Body_Left - Http.Body_Size (Taken);
               end if;
            end if;
            This.Body_Blocked := Taken < Ready;

            if This.Decoding and then This.Chunk.State = Chunked.Failed then
               Pipe.Break (if This.Chunk.Too_Large then PAYLOAD_TOO_LARGE else BAD_REQUEST);
               This.Close_After := True;
               Clear (This.Input);
            elsif (if This.Decoding then This.Chunk.State = Chunked.Done and then This.Chunk_Kept = 0
                   else This.Body_Left = 0)
            then
               Pipe.Finish;
            elsif This.Peer_Done then
               Pipe.Break (CLIENT_CLOSED);
               This.Close_After := True;
            else
               return;
            end if;
            This.Streaming    := False;
            This.Decoding     := False;
            This.Body_Blocked := False;
         end;

      procedure Route_Body (Owner   : in out Reactor_State;
                            Slot    : Positive;
                            Head    : Http.Request_Head;
                            Handled : in out Boolean) is
         This     : Connection renames Owner.Slots (Slot).all;
         Bytes    : Buffer;
         Item     : Job_Access := new Job;
         Valid    : Boolean;
         Route    : Http.Route_Match;
         Accepted : Boolean;
         begin
            Handled := False;
            Allocate (Bytes, Head.Head_Length);
            Append (Bytes, This.Input.Data (1..Head.Head_Length));
            Http.Load_Head (Item.Request, Bytes, Valid);
            if Valid then
               Http.Find (Active_Routes.all, Item.Request, Route);
            end if;
            if not Valid or else Route.Action = null or else Route.Body_Mode = Http.Buffered then
               Free (Item);
               This.Body_Routed := True;
               if not Head.Chunked
                  and then Head.Body_Length > Http.Body_Size (Active_Settings.Limits.Max_Body_Length)
               then
                  Handled := True;
                  Begin_Unparsed (This.Current, This.Peer);
                  Respond_Status (Owner, Slot, PAYLOAD_TOO_LARGE, Close => True);
               end if;
               return;
            end if;

            Handled := True;
            Begin_Request (This.Current, This.Peer, Item.Request);
            Http.Set_Client_Address (Item.Request, This.Current.Client (1..This.Current.Client_Length));
            This.Current.Route_Index := Route.Index;
            Send_Continue (Owner, Slot, Head);
            if not This.Open then
               Free (Item);
               return;
            end if;
            Open_Pipe (Owner, Slot);
            Consume (This.Input, Head.Head_Length);
            if Capacity (This.Input) < STREAM_INPUT_CAPACITY then
               Reserve (This.Input, STREAM_INPUT_CAPACITY - This.Input.Length);
            end if;
            This.Continue_Sent := False;
            This.Streaming     := True;
            This.Body_Blocked  := False;
            This.Decoding      := Head.Chunked;
            This.Chunk_Kept    := 0;
            if Head.Chunked then
               declare
                  LIMIT : constant Http.Body_Size :=
                     Http.Body_Size'Min (Chunked.LARGEST_BODY,
                                           Http.Body_Size'Max (Http.Body_Size (Active_Settings.Limits.Max_Body_Length),
                                                                 Active_Settings.Limits.Max_Streamed_Length));
               begin
                  This.Chunk := Chunked.New_Decoder (LIMIT, Framing_For (LIMIT));
               end;
            else
               This.Body_Left := Head.Body_Length;
            end if;

            Hand_To_Worker (Owner, Slot, Item, Route, Head.Keep_Alive, Accepted);
            if Accepted then
               Feed_Body (Owner, Slot);
            else
               This.Streaming := False;
               This.Decoding  := False;
               Respond_Status (Owner, Slot, SERVICE_UNAVAILABLE, Close => True);
            end if;
         end;

      procedure Process (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            case This.Mode is
               when Socket_Mode =>
                  Process_Frames (Owner, Slot);
                  return;
               when Stream_Mode =>
                  Clear (This.Input);
                  if This.Peer_Done then
                     Close_Connection (Owner, Slot);
                  end if;
                  return;
               when Http_2_Mode =>
                  Process_Http_2 (Owner, Slot);
                  return;
               when Http_Mode =>
                  if This.Streaming then
                     Feed_Body (Owner, Slot);
                     return;
                  end if;
                  if This.Fresh and then This.Input.Length > 0 then
                     declare
                        SEEN : constant Natural := Natural'Min (This.Input.Length, Http_2.PREFACE'Length);
                     begin
                        if Active_Settings.Http_2
                           and then This.Input.Data (1..SEEN) = Http_2.PREFACE (1..SEEN)
                        then
                           if SEEN < Http_2.PREFACE'Length then
                              return;
                           end if;
                           Begin_Http_2 (Owner, Slot);
                           Process_Http_2 (Owner, Slot);
                           return;
                        end if;
                        This.Fresh := False;
                     end;
                  end if;
            end case;

            while This.Open and then not This.Busy and then not Output_Pending (This) and then This.Input.Length > 0
               and then not This.Close_After and then This.Mode = Http_Mode
            loop
               declare
                  HEAD  : constant Http.Request_Head :=
                     Http.Parse_Head (This.Input.Data (1..This.Input.Length), Parse_Limits);
                  Total : Positive;
               begin
                  case HEAD.Outcome is
                     when Http.Incomplete =>
                        return;
                     when Http.Invalid =>
                        Begin_Unparsed (This.Current, This.Peer);
                        Respond_Status (Owner, Slot, HEAD.Status, Close => True);
                        return;
                     when Http.Complete =>
                        null;
                  end case;

                  if Route_Bodies and then not This.Body_Routed and then (HEAD.Chunked or else HEAD.Body_Length > 0) then
                     declare
                        Handled : Boolean;
                     begin
                        Route_Body (Owner, Slot, HEAD, Handled);
                        if Handled then
                           return;
                        end if;
                     end;
                  end if;

                  if HEAD.Chunked then
                     if not This.Decoding then
                        This.Decoding   := True;
                        This.Chunk_Kept := HEAD.Head_Length;
                        This.Chunk      :=
                           Chunked.New_Decoder (Http.Body_Size (Active_Settings.Limits.Max_Body_Length),
                                                Framing_For (Http.Body_Size (Active_Settings.Limits.Max_Body_Length)));
                        Send_Continue (Owner, Slot, HEAD);
                        if not This.Open then
                           return;
                        end if;
                     end if;
                     Decode_Chunks (This);
                     case This.Chunk.State is
                        when Chunked.Done =>
                           This.Decoding := False;
                           Total         := This.Chunk_Kept;
                        when Chunked.Failed =>
                           This.Decoding := False;
                           Begin_Unparsed (This.Current, This.Peer);
                           Respond_Status (Owner, Slot, (if This.Chunk.Too_Large then PAYLOAD_TOO_LARGE else BAD_REQUEST),
                                           Close => True);
                           return;
                        when others =>
                           return;
                     end case;
                  elsif HEAD.Body_Length > Http.Body_Size (This.Input.Length - HEAD.Head_Length) then
                     Send_Continue (Owner, Slot, HEAD);
                     if This.Open then
                        Reserve (This.Input, Natural (HEAD.Body_Length) - (This.Input.Length - HEAD.Head_Length));
                     end if;
                     return;
                  else
                     Total := HEAD.Head_Length + Natural (HEAD.Body_Length);
                  end if;

                  declare
                     Bytes      : Buffer;
                     Item       : Job_Access       := new Job;
                     Valid      : Boolean;
                     Route      : Http.Route_Match;
                     KEEP_ALIVE : constant Boolean := HEAD.Keep_Alive;
                     IS_HEAD    : constant Boolean := HEAD.Verb = Http.Head;
                     Accepted   : Boolean;
                  begin
                     This.Continue_Sent := False;
                     This.Body_Routed   := False;
                     Allocate (Bytes, Total);
                     Append (Bytes, This.Input.Data (1..Total));
                     Consume (This.Input, Total);
                     if This.Input.Length = 0 then
                        Free (This.Input);
                     end if;

                     Http.Load (Item.Request, Bytes, Valid);
                     if not Valid then
                        Free (Item);
                        Begin_Unparsed (This.Current, This.Peer);
                        Respond_Status (Owner, Slot, INTERNAL_SERVER_ERROR, Close => True);
                        return;
                     end if;

                     Begin_Request (This.Current, This.Peer, Item.Request);
                     Http.Set_Client_Address (Item.Request, This.Current.Client (1..This.Current.Client_Length));
                     Http.Find (Active_Routes.all, Item.Request, Route);
                     This.Current.Route_Index := Route.Index;
                     if Route.Action /= null and then Route.Body_Mode = Http.Streamed then
                        Http.Set_Streamed (Item.Request);
                        Open_Pipe (Owner, Slot);
                        Pipes (Owner.Id) (Slot).Finish;
                     end if;
                     if Route.Action = null then
                        Free (Item);
                        Respond_Status (Owner, Slot, (if Route.Path_Matched then METHOD_NOT_ALLOWED else NOT_FOUND),
                                        Close => not KEEP_ALIVE);
                     elsif Route.Run = Http.On_Reactor then
                        Set_Live (Owner, Slot, True);
                        Call (Route.Action, Item.Request, Item.Response, REACTOR_TASK,
                              (Reactor => Owner.Id, Slot => Slot, Generation => This.Generation, Stream => 0),
                              This.Current.Trace);
                        Respond (Owner, Slot, Item.Response, KEEP_ALIVE, IS_HEAD);
                        Free (Item);
                     else
                        Hand_To_Worker (Owner, Slot, Item, Route, KEEP_ALIVE, Accepted);
                        if not Accepted then
                           Respond_Status (Owner, Slot, SERVICE_UNAVAILABLE, Close => not KEEP_ALIVE);
                        end if;
                     end if;
                  end;
               end;
            end loop;

            if This.Open and then This.Peer_Done and then not This.Busy and then not Output_Pending (This) then
               Close_Connection (Owner, Slot);
            end if;
         end;

      procedure Read_Input (Owner : in out Reactor_State; Slot : Positive) is
         This : Connection renames Owner.Slots (Slot).all;
         MAX_INPUT : constant Natural :=
            Natural'Min (Sparrow.MAX_BUFFER_CAPACITY,
                         Active_Settings.Limits.Max_Head_Length + Active_Settings.Limits.Max_Body_Length + 64);
         Got     : Integer;
         Count   : Natural;
         Result  : Tls.Outcome;
         Failure : Error;
         begin
            while This.Open and then not This.Peer_Done loop
               if Capacity (This.Input) = 0 then
                  Allocate (This.Input, FIRST_INPUT_CAPACITY);
               elsif This.Input.Length = Capacity (This.Input) then
                  if This.Streaming then
                     Feed_Body (Owner, Slot);
                  end if;
               end if;
               if This.Input.Length < Capacity (This.Input) then
                  null;
               elsif This.Streaming and then not This.Body_Blocked and then Capacity (This.Input) < STREAM_INPUT_CAPACITY
               then
                  Reserve (This.Input, STREAM_INPUT_CAPACITY - Capacity (This.Input));
               else
                  exit when This.Busy or else Output_Pending (This);
                  if Capacity (This.Input) >= MAX_INPUT then
                     Process (Owner, Slot);
                     exit;
                  end if;
                  Reserve (This.Input, Natural'Min (Capacity (This.Input), MAX_INPUT - Capacity (This.Input)));
               end if;
               exit when This.Input.Length >= Capacity (This.Input);

               declare
                  Into : Str renames This.Input.Data (This.Input.Length + 1..Capacity (This.Input));
               begin
                  if Tls.Is_Active (This.Channel) then
                     Tls.Receive (This.Channel, Into, Count, Result);
                     case Result is
                        when Tls.Done                       => Got := Count;
                        when Tls.Want_Read | Tls.Want_Write => exit;
                        when Tls.Closed                     => Got := 0;
                        when Tls.Failed                     => Got := -1;
                     end case;
                     Failure := (Kind => (if Got < 0 then Other else None), Code => 0);
                  else
                     Receive (This.Socket, Into, Got, Failure);
                  end if;
               end;

               if Got > 0 then
                  Extend (This.Input, Got);
                  Process (Owner, Slot);
               elsif Got = 0 then
                  This.Peer_Done := True;
               elsif Failure.Kind = Would_Block then
                  exit;
               elsif Failure.Kind /= Interrupted then
                  Close_Connection (Owner, Slot);
                  return;
               end if;
            end loop;

            if This.Open then
               Process (Owner, Slot);
            end if;
            if This.Open then
               if This.Input.Length = 0 then
                  Free (This.Input);
               end if;
               Update_Interest (Owner, This);
            end if;
         end;

      procedure Advance_Handshake (Owner : in out Reactor_State; Slot : Positive) is
         This   : Connection renames Owner.Slots (Slot).all;
         Result : Tls.Outcome;
         begin
            Tls.Handshake (This.Channel, Result);
            case Result is
               when Tls.Done =>
                  This.Handshaking := False;
                  This.Wants_Write := False;
                  This.Last_Activity := Owner.Now;
                  if Tls.Negotiated_Protocol (This.Channel) = "h2" then
                     Begin_Http_2 (Owner, Slot);
                  end if;
               when Tls.Want_Read | Tls.Want_Write =>
                  This.Wants_Write := Result = Tls.Want_Write;
               when Tls.Closed | Tls.Failed =>
                  Close_Connection (Owner, Slot);
                  return;
            end case;
            Update_Interest (Owner, This);
         end;

      procedure On_Client_Event (Owner : in out Reactor_State; Slot : Positive; Item : IO.Event) is
         This : Connection renames Owner.Slots (Slot).all;
         begin
            if This.Handshaking then
               Advance_Handshake (Owner, Slot);
               if not This.Open or else This.Handshaking then
                  return;
               end if;
            end if;

            if Output_Pending (This) then
               Flush_Output (Owner, Slot);
            end if;
            if This.Open and then not Output_Pending (This) then
               Read_Input (Owner, Slot);
            end if;

            if This.Open and then Item.Closed and then not Item.Readable and then not This.Busy then
               Close_Connection (Owner, Slot);
            end if;
         end;

      procedure On_Mail (Owner : in out Reactor_State) is
         Item : Job_Access;
         Next : Job_Access;
         begin
            Mailboxes (Owner.Id).Take_All (Item);
            while Item /= null loop
               Next      := Item.Next;
               Item.Next := null;
               declare
                  SLOT    : constant Positive := Item.Slot;
                  This    : Connection renames Owner.Slots (SLOT).all;
                  CURRENT : constant Boolean  := This.Open and then This.Generation = Item.Generation;
               begin
                  case Item.Kind is
                     when Handle_Request =>
                        if CURRENT and then This.Mode = Http_2_Mode then
                           declare
                              Stream : constant Http_2.Stream_Id := Http_2.Stream_Id (Item.Stream);
                              PLACE  : constant Natural          := Http_2.Place_Of (This.Link.Session, Stream);
                           begin
                              if PLACE /= 0 and then This.Link.Lanes (PLACE).Stream = Stream
                                 and then This.Link.Lanes (PLACE).Busy
                              then
                                 Respond_Http_2 (Owner, SLOT, PLACE, Item.Response);
                                 Settle_Http_2 (Owner, SLOT);
                              end if;
                           end;
                        elsif CURRENT and then This.Busy then
                           This.Busy := False;
                           if This.Streaming then
                              Pipes (Owner.Id) (SLOT).Break (CLIENT_CLOSED);
                              This.Streaming    := False;
                              This.Decoding     := False;
                              This.Body_Blocked := False;
                              This.Close_After  := True;
                              Clear (This.Input);
                           end if;
                           Respond (Owner, SLOT, Item.Response, Keep_Alive => not This.Close_After,
                                    Is_Head => Http.Verb (Item.Request) = Head);
                           if This.Open and then not Output_Pending (This) then
                              Read_Input (Owner, SLOT);
                           end if;
                        end if;
                     when Socket_Message =>
                        if CURRENT and then This.Busy then
                           This.Busy := False;
                           if Item.Binary then
                              Close_Socket (Owner, SLOT, 1011);
                           elsif This.Close_After then
                              Flush_Output (Owner, SLOT);
                           elsif This.Open and then not Output_Pending (This) then
                              Read_Input (Owner, SLOT);
                           end if;
                        end if;
                     when Push_Data | Push_Close =>
                        if CURRENT and then This.Mode = Http_2_Mode then
                           declare
                              Stream : constant Http_2.Stream_Id := Http_2.Stream_Id (Item.Stream);
                              PLACE  : constant Natural          := Http_2.Place_Of (This.Link.Session, Stream);
                           begin
                              if Stream /= 0 and then PLACE /= 0 and then This.Link.Lanes (PLACE).Stream = Stream then
                                 declare
                                    Lane : Lane_State renames This.Link.Lanes (PLACE);
                                 begin
                                    if Lane.Busy then
                                       if Lane.Held_Last = null then
                                          Lane.Held_First := Item;
                                       else
                                          Lane.Held_Last.Next := Item;
                                       end if;
                                       Lane.Held_Last := Item;
                                       Item := null;
                                    else
                                       Deliver_Lane_Push (Owner, SLOT, PLACE, Item.all);
                                       Settle_Http_2 (Owner, SLOT);
                                    end if;
                                 end;
                              end if;
                           end;
                        elsif CURRENT and then This.Mode = Http_Mode and then This.Busy then
                           if This.Held_Last = null then
                              This.Held_First := Item;
                           else
                              This.Held_Last.Next := Item;
                           end if;
                           This.Held_Last := Item;
                           Item := null;
                        elsif CURRENT then
                           Deliver_Push (Owner, SLOT, Item.all);
                        end if;
                     when Body_Wanted =>
                        if CURRENT and then This.Mode = Http_2_Mode then
                           declare
                              PLACE : constant Natural :=
                                 Http_2.Place_Of (This.Link.Session, Http_2.Stream_Id (Item.Stream));
                           begin
                              if PLACE /= 0 and then This.Link.Lanes (PLACE).Body_Open then
                                 Feed_Lane (Owner, SLOT, PLACE);
                                 Settle_Http_2 (Owner, SLOT);
                              end if;
                           end;
                        elsif CURRENT and then This.Streaming then
                           This.Body_Blocked  := False;
                           This.Last_Activity := Owner.Now;
                           Feed_Body (Owner, SLOT);
                           if This.Open and then not This.Body_Blocked then
                              Read_Input (Owner, SLOT);
                           else
                              Update_Interest (Owner, This);
                           end if;
                        end if;
                     when Socket_Closed =>
                        null;
                  end case;
               end;
               Free (Item);
               Item := Next;
            end loop;
         end;

      procedure Accept_All (Owner : in out Reactor_State) is
         Socket  : Descriptor;
         Peer    : IP_Address;
         Failure : Error;
         Slot    : Positive;
         begin
            loop
               Accept_Client (Owner.Listener, Socket, Peer, Failure);
               if Socket = NO_DESCRIPTOR then
                  if Failure.Kind in Out_Of_Descriptors | Out_Of_Memory then
                     Unwatch (Owner.Events, Owner.Listener);
                     Owner.Listening    := False;
                     Owner.Paused_Until := Owner.Now + PAUSE_ON_EXHAUSTION;
                  end if;
                  return;
               elsif Owner.Free_Total = 0 then
                  Close (Socket);
                  Telemetry.Add (Refused);
               else
                  Slot             := Owner.Free_Slots (Owner.Free_Total);
                  Owner.Free_Total := Owner.Free_Total - 1;
                  Owner.Active     := Owner.Active + 1;
                  if Owner.Slots (Slot) = null then
                     Owner.Slots (Slot) := new Connection;
                  end if;
                  declare
                     This : Connection renames Owner.Slots (Slot).all;
                  begin
                     This.Socket        := Socket;
                     This.Open          := True;
                     This.Fresh         := True;
                     This.Busy          := False;
                     This.Close_After   := False;
                     This.Peer_Done     := False;
                     This.Wants_Write   := False;
                     This.Continue_Sent := False;
                     This.Streaming     := False;
                     This.Decoding      := False;
                     This.Body_Routed   := False;
                     This.Body_Blocked  := False;
                     This.Output_Sent   := 0;
                     This.Mode          := Http_Mode;
                     Telemetry.Add (Open_Connections (Http_Mode), 1);
                     This.Peer          := Peer;
                     This.Current.Trace         := NO_TRACE;
                     This.Current.Pending_Log   := False;
                     Owner.Accepted := (if Owner.Accepted = Natural'Last then 1 else Owner.Accepted + 1);
                     This.Current.Link_Reactor  := Natural (Owner.Id);
                     This.Current.Link_Number   := Owner.Accepted;
                     This.Current.Requests_Seen := 0;
                     if Telemetry.Log_Enabled (Telemetry.Debug_Level) then
                        declare
                           Line : Telemetry.Line_Builder (Capacity => 512);
                        begin
                           Telemetry.Start (Line, Telemetry.Debug_Level, "connection opened");
                           Telemetry.Add (Line, "connection", Link_Name (Natural (Owner.Id), Owner.Accepted));
                           Telemetry.Add (Line, "client", Sparrow.Image (Peer));
                           Telemetry.Add (Line, "open", Total_Open);
                           Telemetry.Add (Line, "streams", Telemetry.Value (Open_Connections (Stream_Mode)));
                           Telemetry.Write (Line);
                        end;
                     end if;
                     This.Opened_At     := Owner.Now;
                     This.Last_Activity := Owner.Now;
                     This.Handshaking   := Active_Security /= null;
                     This.Watched       := (Readable => True, Writable => EDGE_TRIGGERED);
                     Owner.By_Socket.Include (Socket, Slot);
                     Watch (Owner.Events, Socket, This.Watched);
                     if This.Handshaking then
                        Tls.Start_Server (This.Channel, Active_Security.all, Tls.Socket_Handle (Socket));
                        if not Tls.Is_Active (This.Channel) then
                           Close_Connection (Owner, Slot);
                        else
                           Advance_Handshake (Owner, Slot);
                        end if;
                     end if;
                  end;
               end if;
            end loop;
         end;

      procedure Sweep (Owner : in out Reactor_State) is
         begin
            for Slot in Owner.Slots'Range loop
               exit when Owner.Slots (Slot) = null;
               declare
                  This : Connection renames Owner.Slots (Slot).all;
                  IDLE : constant Milliseconds := Owner.Now - This.Last_Activity;
               begin
                  if This.Open and then This.Streaming and then not This.Body_Blocked
                     and then IDLE > Active_Settings.Idle_Timeout
                  then
                     Close_Connection (Owner, Slot);
                  elsif This.Open and then not This.Busy then
                     case This.Mode is
                        when Http_Mode =>
                           if (This.Handshaking and then Owner.Now - This.Opened_At > Active_Settings.Handshake_Timeout)
                              or else IDLE > Active_Settings.Idle_Timeout
                              or else (Stopping and then not Output_Pending (This))
                           then
                              Close_Connection (Owner, Slot);
                           end if;
                        when Stream_Mode =>
                           if Stopping then
                              End_Stream (Owner, Slot);
                           elsif This.Heartbeat and then Owner.Now - This.Last_Output > Active_Settings.Idle_Timeout / 2
                           then
                              Append_Chunk (This.Output, ":" & LF & LF);
                              This.Last_Output := Owner.Now;
                              Flush_Output (Owner, Slot);
                           end if;
                        when Http_2_Mode =>
                           declare
                              Link : Http_2_State renames This.Link.all;
                           begin
                              if Stopping
                                 or else (Http_2.Open_Streams (Link.Session) = 0 and then IDLE > Active_Settings.Idle_Timeout)
                              then
                                 Http_2.Go_Away (Link.Session, This.Output);
                              end if;
                              for Place in Http_2.Lane loop
                                 declare
                                    Lane : Lane_State renames Link.Lanes (Place);
                                 begin
                                    if Lane.Streaming and then Stopping then
                                       Http_2.Finish (Link.Session, Place);
                                       End_Lane (Owner, Slot, Place, Abandoned => False);
                                    elsif Lane.Streaming and then Lane.Heartbeat
                                       and then Owner.Now - Lane.Last_Output > Active_Settings.Idle_Timeout / 2
                                    then
                                       Http_2.Push (Link.Session, Place, ":" & LF & LF);
                                       Lane.Last_Output := Owner.Now;
                                    end if;
                                 end;
                              end loop;
                              Settle_Http_2 (Owner, Slot);
                           end;
                        when Socket_Mode =>
                           if Stopping then
                              Close_Socket (Owner, Slot, 1001);
                           elsif IDLE > Active_Settings.Idle_Timeout then
                              Close_Connection (Owner, Slot);
                           elsif IDLE > Active_Settings.Idle_Timeout / 2 and then not This.Ping_Sent then
                              This.Ping_Sent := True;
                              Append_Frame (This.Output, Frames.PING, "");
                              Flush_Output (Owner, Slot);
                           end if;
                     end case;
                  end if;
               end;
            end loop;
         end;

      task type Reactor is
         entry Start (Id : Reactor_Index);
      end;

      task body Reactor is
         Owner      : Reactor_State;
         Found      : Event_Array (1..256);
         Count      : Natural;
         Failure    : Error;
         Next_Sweep : Milliseconds      := 0;
         Deadline   : Milliseconds      := 0;
         MAX        : constant Positive := Active_Settings.Max_Connections;
         begin
            accept Start (Id : Reactor_Index) do
               Owner.Id := Id;
            end;

            Owner.Listener   := Listeners (Owner.Id);
            Owner.Slots      := new Connection_Array'(1..Max => null);
            Owner.Free_Slots := new Slot_Array'(1..Max => 0);
            for Slot in 1..MAX loop
               Owner.Free_Slots (Slot) := MAX - Slot + 1;
            end loop;
            Owner.Free_Total := MAX;

            Open (Owner.Events, Failure);
            if not Succeeded (Failure) then
               raise Program_Error with To_String ("cannot open a poller: " & Message (Failure));
            end if;
            Watch (Owner.Events, Owner.Listener);
            Owner.Listening := True;
            Watch (Owner.Events, Watched_End (Wakers (Owner.Id)));
            if Owner.Id = 1 and then Is_Open (Termination) then
               Watch (Owner.Events, Watched_End (Termination));
            end if;

            loop
               Wait (Owner.Events, Found, (if Owner.Paused_Until > 0 or else Stopping then 100 else 1000), Count);
               Sparrow.Read_Monotonic (Owner.Now);

               for Index in 1..Count loop
                  declare
                     ITEM : constant IO.Event := Found (Index);
                  begin
                     if ITEM.Item = Owner.Listener then
                        if Owner.Listening and then not Stopping then
                           Accept_All (Owner);
                        end if;
                     elsif ITEM.Item = Watched_End (Wakers (Owner.Id)) then
                        Drain (Wakers (Owner.Id));
                        On_Mail (Owner);
                     elsif Is_Open (Termination) and then ITEM.Item = Watched_End (Termination) then
                        Drain (Termination);
                        Stop;
                     else
                        declare
                           POSITION : constant Slot_Maps.Cursor := Owner.By_Socket.Find (ITEM.Item);
                        begin
                           if Slot_Maps.Has_Element (POSITION) then
                              On_Client_Event (Owner, Slot_Maps.Element (POSITION), ITEM);
                           end if;
                        end;
                     end if;
                  end;
               end loop;

               if Owner.Paused_Until > 0 and then Owner.Now >= Owner.Paused_Until and then not Stopping then
                  Owner.Paused_Until := 0;
                  Watch (Owner.Events, Owner.Listener);
                  Owner.Listening := True;
                  Accept_All (Owner);
               end if;

               if Stopping then
                  if Deadline = 0 then
                     Deadline := Owner.Now + SHUTDOWN_GRACE;
                     if Owner.Listening then
                        Unwatch (Owner.Events, Owner.Listener);
                        Owner.Listening := False;
                     end if;
                     On_Mail (Owner);
                     Sweep (Owner);
                  end if;
                  Sweep (Owner);
                  exit when Owner.Active = 0 or else Owner.Now >= Deadline;
               elsif Owner.Now >= Next_Sweep then
                  Next_Sweep := Owner.Now + SWEEP_INTERVAL;
                  Sweep (Owner);
               end if;
            end loop;

            for Slot in Owner.Slots'Range loop
               exit when Owner.Slots (Slot) = null;
               Close_Connection (Owner, Slot);
               Free (Owner.Slots (Slot).Link);
               Free (Owner.Slots (Slot));
            end loop;
            Close (Owner.Events);
            Free (Owner.Slots);
            Free (Owner.Free_Slots);
         exception
            when Occurrence : others =>
               Log_Failure ("reactor " & Image (Long (Owner.Id)), Occurrence);
               Stop;
         end;

      ---------
      -- Run --
      ---------

      procedure Free is new Unchecked_Deallocation (Waker_Array, Waker_Array_Access);
      procedure Free is new Unchecked_Deallocation (Mailbox_Array, Mailbox_Array_Access);
      procedure Free is new Unchecked_Deallocation (Listener_Array, Listener_Array_Access);
      procedure Free is new Unchecked_Deallocation (Body_Pipe, Pipe_Access);
      procedure Free is new Unchecked_Deallocation (Pipe_Array, Pipe_Array_Access);
      procedure Free is new Unchecked_Deallocation (Pipe_Table, Pipe_Table_Access);

      procedure Declare_Metrics (Routes : Http.Router) is
         use Telemetry;
         CLASS_NAMES : constant array (Class_Counters'Range) of Str (1..3) := ("1xx", "2xx", "3xx", "4xx", "5xx");
         TABLE       : constant Route_Metrics_Access                       := new Route_Metrics_Array (0..Http.Route_Count (Routes));
         begin
            for Index in TABLE'Range loop
               declare
                  ROUTE : constant Labels :=
                     (if Index = 0 then Label ("method", "") & Label ("route", "")
                      else Label ("method", Method_Name (Http.Verb (Routes, Index)))
                      & Label ("route", Http.Pattern (Routes, Index)));
               begin
                  for Class in Class_Counters'Range loop
                     TABLE (Index).Requests (Class) :=
                        New_Counter ("sparrow_http_requests_total", "Requests answered, by route and status class.",
                                     ROUTE & Label ("status", CLASS_NAMES (Class)));
                  end loop;
                  TABLE (Index).Latency :=
                     New_Histogram ("sparrow_http_request_duration_seconds",
                                    "Time from a request's last byte to its response's first, by route.",
                                    With_Labels => ROUTE);
               end;
            end loop;
            Open_Connections :=
               (Http_Mode   => New_Gauge ("sparrow_http_connections", "Open connections, by mode.", Label ("mode", "http")),
                Stream_Mode => New_Gauge ("sparrow_http_connections", "Open connections, by mode.", Label ("mode", "stream")),
                Socket_Mode => New_Gauge ("sparrow_http_connections", "Open connections, by mode.",
                                          Label ("mode", "websocket")),
                Http_2_Mode => New_Gauge ("sparrow_http_connections", "Open connections, by mode.", Label ("mode", "http2")));
            Queue_Depth  := New_Gauge ("sparrow_http_queue_depth", "Requests and messages waiting for a worker.");
            Rejected     := New_Counter ("sparrow_http_rejected_total",
                                         "Requests (503) and WebSocket messages (1013) refused: the queue was full.");
            Refused      := New_Counter ("sparrow_http_refused_connections_total",
                                         "Connections refused: every connection slot was taken.");
            Slow_Dropped := New_Counter ("sparrow_http_slow_clients_dropped_total",
                                         "Streams and WebSockets closed for falling too far behind.");
            Messages_In  := New_Counter ("sparrow_http_websocket_messages_total", "WebSocket messages, by direction.",
                                         Label ("direction", "in"));
            Messages_Out := New_Counter ("sparrow_http_websocket_messages_total", "WebSocket messages, by direction.",
                                         Label ("direction", "out"));
            By_Route := TABLE;
         end;

      procedure Run (Settings : Configuration;
                     Routes   : Http.Router;
                     Hooks    : Worker_Hooks := NO_HOOKS;
                     Security : access constant Tls.Context := null) is
         REACTOR_TOTAL : constant Positive :=
            (if Settings.Reactors = 0 then Sparrow.Processor_Count else Settings.Reactors);
         SHARED      : constant Boolean := REACTOR_TOTAL = 1 or else not Shares_Ports;
         Failure     : Error;
         Ready       : Boolean;
         All_Started : Boolean;

         procedure Release is
            begin
               if Listeners /= null then
                  for Index in Listeners'Range loop
                     if Listeners (Index) /= NO_DESCRIPTOR and then (not SHARED or else Index = Listeners'First) then
                        Close (Listeners (Index));
                     end if;
                  end loop;
                  Free (Listeners);
               end if;
               if Wakers /= null then
                  for Item of Wakers.all loop
                     Close (Item);
                  end loop;
                  Free (Wakers);
               end if;
               if Is_Open (Termination) then
                  Close (Termination);
               end if;
               Live := null;
               Lanes := null;
               Free (Mailboxes);
               if Pipes /= null then
                  for Each of Pipes.all loop
                     if Each /= null then
                        for Pipe of Each.all loop
                           Free (Pipe);
                        end loop;
                        Free (Each);
                     end if;
                  end loop;
                  Free (Pipes);
               end if;
            end;

         begin
            if Security /= null and then not Tls.Is_Open (Security.all) then
               raise Start_Error with "the TLS context is not open";
            end if;

            Active_Settings := Settings;
            Route_Bodies    := Http.Has_Streamed_Body (Routes);
            Parse_Limits    := Settings.Limits;
            if not Route_Bodies then
               Parse_Limits.Max_Streamed_Length := 0;
            end if;
            Active_Routes   := To_Router (Routes'Address);
            Active_Hooks    := Hooks;
            Active_Security := (if Security = null then null else To_Context (Security.all'Address));
            Stopping        := False;
            Declare_Metrics (Routes);
            Work_Queue.Reset;

            IO.Prepare_Networking (Ready);
            if not Ready then
               raise Start_Error with "the system's networking cannot be started";
            end if;

            Listeners := new Listener_Array'(1..Reactor_Total => NO_DESCRIPTOR);
            for Index in Listeners'Range loop
               if SHARED and then Index > 1 then
                  Listeners (Index) := Listeners (1);
               else
                  Open_Listener (Settings.Address, Settings.Port, Listeners (Index), Failure, Share_Port => not SHARED);
                  if not Succeeded (Failure) then
                     Release;
                     raise Start_Error with To_String ("cannot listen on port " & Image (Long (Settings.Port)) & ": " & Message (Failure));
                  end if;
               end if;
            end loop;

            Wakers    := new Waker_Array (1..REACTOR_TOTAL);
            Mailboxes := new Mailbox_Array (1..REACTOR_TOTAL);
            Live      := new Live_Table (1..REACTOR_TOTAL);
            Pipes     := new Pipe_Table'(1..Reactor_Total => null);
            Lanes     := new Lane_Table'(1..Reactor_Total => null);
            for Index in Live'Range loop
               Live (Index) := new Live_Array'(1..Settings.Max_Connections => 0);
            end loop;
            for Item of Wakers.all loop
               Open (Item, Failure);
               if not Succeeded (Failure) then
                  Release;
                  raise Start_Error with To_String ("cannot open a waker: " & Message (Failure));
               end if;
            end loop;
            if Settings.Catch_Signals then
               Open (Termination, Failure);
               if Succeeded (Failure) then
                  Signal_On_Termination (Termination);
               end if;
            end if;

            Startup.Reset (Natural (Settings.Workers));
            declare
               Worker_Tasks : array (1..Settings.Workers) of Worker;
            begin
               for Id in Worker_Tasks'Range loop
                  Worker_Tasks (Id).Start (Id);
               end loop;
               Startup.Wait (All_Started);

               if All_Started then
                  Telemetry.Info ("server started",
                             Telemetry.Field ("address", Sparrow.Image (Settings.Address)),
                             Telemetry.Field ("port", Long (Settings.Port)),
                             Telemetry.Field ("reactors", Long (REACTOR_TOTAL)),
                             Telemetry.Field ("workers", Long (Settings.Workers)),
                             Telemetry.Field ("max_connections", Long (REACTOR_TOTAL * Settings.Max_Connections)),
                             Telemetry.Field ("slot_tables_kb",
                                         Long (REACTOR_TOTAL) * Long (Settings.Max_Connections) * SLOT_TABLE_BYTES / 1024)
                             & Telemetry.Field ("bytes_per_connection", Long (Connection'Size / 8)));
                  declare
                     Reactor_Tasks : array (1..REACTOR_TOTAL) of Reactor;
                  begin
                     for Id in Reactor_Tasks'Range loop
                        Reactor_Tasks (Id).Start (Id);
                     end loop;
                  end;
               end if;
               Work_Queue.Close;
            end;

            for Item of Mailboxes.all loop
               declare
                  Chain, Next : Job_Access;
               begin
                  Item.Take_All (Chain);
                  while Chain /= null loop
                     Next := Chain.Next;
                     Free (Chain);
                     Chain := Next;
                  end loop;
               end;
            end loop;
            Release;
            Active_Routes   := null;
            Active_Security := null;
            declare
               Done : Route_Metrics_Access := By_Route;
            begin
               By_Route := null;
               Free (Done);
            end;
            Telemetry.Flush_Logs;

            if not All_Started then
               raise Start_Error with "a worker's On_Start failed";
            end if;
         end;

      ----------
      -- Stop --
      ----------

      function Is_Stopping return Boolean is (Stopping);

      procedure Stop is
         CURRENT : constant Waker_Array_Access := Wakers;
         begin
            Stopping := True;
            if CURRENT /= null then
               for Item of CURRENT.all loop
                  if Is_Open (Item) then
                     Signal (Item);
                  end if;
               end loop;
            end if;
         end;

      ----------------------
      -- From_Environment --
      ----------------------

      function From_Environment (Defaults : Configuration := (others => <>)) return Configuration is
         Result : Configuration := Defaults;

         function Number (Name : Str; Low, High : Long; Default : Long) return Long is
            Value : Long;
            Valid : Boolean;
            begin
               Sparrow.Parse_Decimal (Sparrow.Environment (Name), Value, Valid);
               return (if Valid and then Value in Low..High then Value else Default);
            end;

         function Switch (Name : Str; Default : Boolean) return Boolean is
            VALUE : constant Str := To_Lower (Sparrow.Environment (Name));
            begin
               return (if VALUE in "on" | "true" | "yes" | "1" then True
                       elsif VALUE in "off" | "false" | "no" | "0" then False
                       else Default);
            end;

         Address : IP_Address;
         Valid   : Boolean;
         begin
            Parse_Address (Sparrow.Environment ("HOST"), Address, Valid);
            if Valid then
               Result.Address := Address;
            end if;
            Result.Port     := Port_Number (Number ("PORT", 1, 65_535, Long (Defaults.Port)));
            Result.Reactors := Natural (Number ("REACTORS", 0, 1024, Long (Defaults.Reactors)));
            Result.Workers  := Worker_Id (Number ("WORKERS", 1, Long (Worker_Id'Last),
                                                  Long (Defaults.Workers)));
            Result.Access_Log   := Switch ("ACCESS_LOG", Defaults.Access_Log);
            Result.Trust_Trace  := Switch ("TRUST_TRACE", Defaults.Trust_Trace);
            Result.Behind_Proxy := Switch ("BEHIND_PROXY", Defaults.Behind_Proxy);
            Result.Http_2       := Switch ("HTTP_2", Defaults.Http_2);
            Result.Compression  := Switch ("COMPRESSION", Defaults.Compression);
            return Result;
         end;
   end;


   -------------
   -- Chunked --
   -------------

   package body Chunked is

      function Failing (This : Decoder; Too_Large : Boolean := False) return Decoder
         is ((This with delta State => Failed, Too_Large => Too_Large));

      function Moved (This : Decoder; To : Decoder_State) return Decoder
         is ((This with delta State => To));

      function Expect (This : Decoder; Symbol, Wanted : Char; To : Decoder_State) return Decoder
         is (if Symbol = Wanted then Moved (This, To) else Failing (This));

      function Line (This : Decoder; Symbol : Char; To : Decoder_State) return Decoder
         is (case Symbol is when CR => Moved (This, To), when LF => Failing (This), when others => This);

      function Sized (This : Decoder; Symbol : Char) return Decoder
         is (declare
               HEX : constant Integer := Hex_Value (Symbol);
             begin
               (if HEX /= NOT_HEX then
                  (if This.Remaining > This.Body_Limit / 16 then Failing (This, Too_Large => True)
                   else (This with delta Remaining => This.Remaining * 16 + Body_Size (HEX)))
                elsif Symbol not in ';' | ' ' | HT | CR then Failing (This)
                elsif This.Remaining > This.Body_Limit - This.Decoded then Failing (This, Too_Large => True)
                else Moved (This, (if Symbol = CR then Size_End else Extension))));

      function After (This : Decoder; Symbol : Char) return Decoder
         is (case This.State is
               when Size_Start       => (if Hex_Value (Symbol) = NOT_HEX then Failing (This)
                                         else (This with delta Remaining => Body_Size (Hex_Value (Symbol)), State => Size)),
               when Size             => Sized (This, Symbol),
               when Extension        => Line (This, Symbol, Size_End),
               when Size_End         => (if Symbol /= LF then Failing (This)
                                         else Moved (This, (if This.Remaining = 0 then Trailer_Start else Data))),
               when Data_End         => Expect (This, Symbol, CR, Data_End_Line),
               when Data_End_Line    => Expect (This, Symbol, LF, Size_Start),
               when Trailer_Start    => (case Symbol is
                                           when CR     => Moved (This, Final_Line_End),
                                           when LF     => Failing (This),
                                           when others => Moved (This, Trailer)),
               when Trailer          => Line (This, Symbol, Trailer_Line_End),
               when Trailer_Line_End => Expect (This, Symbol, LF, Trailer_Start),
               when Final_Line_End   => Expect (This, Symbol, LF, Done),
               when Data | Done | Failed => This);

      function Framed (This : Decoder; Symbol : Char) return Decoder
         is (if This.Framing = This.Framing_Limit then Failing (This, Too_Large => True)
             else After ((This with delta Framing => This.Framing + 1), Symbol));

      procedure Decode (This : in out Decoder; Received : Str; Consumed : in out Natural; Content : in out Span) is
         Position : Positive;
         begin
            Content  := EMPTY;
            Consumed := 0;
            if Received'Length = 0 or else This.State in Done | Failed then return; end if;
            Position := Received'First;
            loop
               if This.State = Data then
                  declare
                     RUN : constant Positive := Positive (Body_Size'Min (This.Remaining, Body_Size (Received'Last - Position + 1)));
                  begin
                     Content  := (First => Position, Last => Position + RUN - 1);
                     This     := (This with delta Remaining => This.Remaining - Body_Size (RUN),
                                                  Decoded   => This.Decoded + Body_Size (RUN),
                                                  State     => (if This.Remaining = Body_Size (RUN) then Data_End else Data));
                     Consumed := Content.Last - Received'First + 1;
                     return;
                  end;
               end if;
               This := Framed (This, Received (Position));
               exit when Position = Received'Last or else This.State in Done | Failed;
               Position := Position + 1;
            end loop;
            Consumed := Position - Received'First + (if This.State = Failed then 0 else 1);
         end;
   end;

   -----------------
   -- Client Wire --
   -----------------

   package body Client_Wire is

      HTTP_PORT     : constant := 80;
      HTTPS_PORT    : constant := 443;
      STATUS_LENGTH : constant := 12;
      REJECTED      : constant Url_Parts     := (Valid => False);
      INVALID_HEAD  : constant Response_Head := (Outcome => Invalid);

      function Digit (Symbol : Char) return Natural is (Char'Pos (Symbol) - Char'Pos ('0'));

      function Is_Token (Symbol : Char) return Boolean
         is (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9'
                     | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~');

      function Is_Host_Name (Symbol : Char) return Boolean is (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '.' | '_');
      function Is_Address   (Symbol : Char) return Boolean is (Is_Hexadecimal_Digit (Symbol) or else Symbol in ':' | '.');

      ----------
      -- URLs --
      ----------

      function Split_Url (Url : Str) return Url_Parts is
         SECURE         : constant Boolean  := Starts_With (Url, "https://", Fold_Case => True);
         REST           : constant Positive := Url'First + (if SECURE then 8 else 7);
         Authority_Last : Natural;
         Host_First     : Positive;
         Host_Last      : Natural;
         Bracketed      : Boolean     := False;
         Position       : Positive;
         Port           : Port_Number := (if SECURE then HTTPS_PORT else HTTP_PORT);
         Target_Last    : Natural;
         begin
            if not (SECURE or else Starts_With (Url, "http://", Fold_Case => True)) or else REST > Url'Last then return REJECTED; end if;
            Authority_Last := REST - 1;
            while Authority_Last < Url'Last and then Url (Authority_Last + 1) not in '/' | '?' | '#' loop
               if Url (Authority_Last + 1) = '@' then return REJECTED; end if;
               Authority_Last := Authority_Last + 1;
            end loop;
            if Authority_Last < REST then return REJECTED; end if;
            if Url (REST) = '[' then
               Position := REST + 1;
               while Position <= Authority_Last and then Url (Position) /= ']' loop
                  if not Is_Address (Url (Position)) then return REJECTED; end if;
                  Position := Position + 1;
               end loop;
               if Position > Authority_Last or else Position = REST + 1 then return REJECTED; end if;
               Host_First := REST + 1;
               Host_Last  := Position - 1;
               Bracketed  := True;
               Position   := Position + 1;
            else
               Position := REST;
               while Position <= Authority_Last and then Url (Position) /= ':' loop
                  if not Is_Host_Name (Url (Position)) then return REJECTED; end if;
                  Position := Position + 1;
               end loop;
               if Position = REST then return REJECTED; end if;
               Host_First := REST;
               Host_Last  := Position - 1;
            end if;
            if Host_Last - Host_First + 1 > MAX_HOST_LENGTH then return REJECTED; end if;
            if Position <= Authority_Last and then Url (Position) /= ':' then
               return REJECTED;
            elsif Position < Authority_Last then
               declare
                  Value : Natural := 0;
               begin
                  for I in Position + 1..Authority_Last loop
                     if not Is_Digit (Url (I)) then return REJECTED; end if;
                     Value := Value * 10 + Digit (Url (I));
                     if Value > Natural (Port_Number'Last) then return REJECTED; end if;
                  end loop;
                  if Value = 0 then return REJECTED; end if;
                  Port := Port_Number (Value);
               end;
            end if;
            Target_Last := Authority_Last;
            while Target_Last < Url'Last and then Url (Target_Last + 1) /= '#' loop
               if Is_Control (Url (Target_Last + 1)) or else Url (Target_Last + 1) = ' ' then return REJECTED; end if;
               Target_Last := Target_Last + 1;
            end loop;
            return (Valid     => True,
                    Secure    => SECURE,
                    Host      => (First => Host_First, Last => Host_Last),
                    Bracketed => Bracketed,
                    Port      => Port,
                    Target    => (if Target_Last > Authority_Last then (First => Authority_Last + 1, Last => Target_Last) else EMPTY));
         end;

      -----------
      -- Heads --
      -----------

      function Head_End (Answer : Str) return Natural is
         begin
            for I in Answer'Range loop
               if Answer (I) = LF
                  and then I > Answer'First
                  and then (Answer (I - 1) = LF or else (Answer (I - 1) = CR and then I - 1 > Answer'First and then Answer (I - 2) = LF))
               then
                  return I;
               end if;
            end loop;
            return 0;
         end;

      function Next_Line_Feed (Answer : Str; From, Last : Positive) return Positive is
         begin
            for I in From..Last loop
               if Answer (I) = LF then return I; end if;
            end loop;
            return Last;
         end;

      procedure Parse_Length (Answer : Str; Item : Span; Value : in out Body_Size; Valid : in out Boolean) is
         begin
            Value := 0;
            Valid := Length (Item) > 0;
            if Valid then
               for I in Item.First..Item.Last loop
                  if not Is_Digit (Answer (I)) or else Value > (Body_Size'Last - 9) / 10 then
                     Valid := False;
                     Value := 0;
                     return;
                  end if;
                  Value := Value * 10 + Body_Size (Digit (Answer (I)));
               end loop;
            end if;
         end;

      function Ends_Chunked (Answer : Str; Item : Span) return Boolean is
         First : Positive := Item.First;
         begin
            if Length (Item) = 0 then return False; end if;
            for I in Item.First..Item.Last loop
               if Answer (I) = ',' and then I < Item.Last then First := I + 1; end if;
            end loop;
            while First <= Item.Last and then Answer (First) in ' ' | HT loop First := First + 1; end loop;
            return First <= Item.Last and then Sparrow.Equal_Case_Insensitive (Answer (First..Item.Last), "chunked");
         end;

      function Is_Status_Line (Answer : Str; First, Last : Natural) return Boolean
         is (Last - First >= STATUS_LENGTH - 1
               and then Answer (First..First + 6) = "HTTP/1."
               and then Answer (First + 7) in '0' | '1'
               and then Answer (First + 8) = ' '
               and then Answer (First + 9) in '1'..'9'
               and then Is_Digit (Answer (First + 10))
               and then Is_Digit (Answer (First + 11))
               and then (Last - First = STATUS_LENGTH - 1 or else Answer (First + STATUS_LENGTH) = ' '));

      function Parse_Head (Answer : Str; Asked_Head : Boolean; Max_Head_Length : Positive) return Response_Head is
         LAST_FEED    : constant Natural := Head_End (Answer);
         Headers      : Header_List      := (others => (Name => EMPTY, Value => EMPTY));
         Header_Total : Header_Count     := 0;
         Status       : Status_Code      := 200;
         Minor        : Natural range 0..1 := 1;
         Position     : Positive;
         Feed         : Positive;
         Line_Last    : Natural;
         Status_Seen  : Boolean          := False;
         Blank_Feed   : Positive;
         begin
            if LAST_FEED = 0 then
               return (if Answer'Length >= Max_Head_Length then INVALID_HEAD else (Outcome => Incomplete));
            elsif LAST_FEED - Answer'First + 1 > Max_Head_Length then
               return INVALID_HEAD;
            end if;
            Position := Answer'First;
            loop
               Feed      := Next_Line_Feed (Answer, Position, LAST_FEED);
               Line_Last := (if Feed > Position and then Answer (Feed - 1) = CR then Feed - 2 else Feed - 1);
               if not Status_Seen then
                  if not Is_Status_Line (Answer, Position, Line_Last) then return INVALID_HEAD; end if;
                  Minor       := (if Answer (Position + 7) = '1' then 1 else 0);
                  Status      := Digit (Answer (Position + 9)) * 100 + Digit (Answer (Position + 10)) * 10
                                 + Digit (Answer (Position + 11));
                  Status_Seen := True;
               elsif Line_Last < Position then
                  Blank_Feed := Feed;
                  exit;
               else
                  if Answer (Position) in ' ' | HT or else Header_Total = MAX_HEADERS then return INVALID_HEAD; end if;
                  declare
                     Colon : Positive := Position;
                     First : Positive;
                     Last  : Natural  := Line_Last;
                  begin
                     while Colon <= Line_Last and then Answer (Colon) /= ':' loop
                        if not Is_Token (Answer (Colon)) then return INVALID_HEAD; end if;
                        Colon := Colon + 1;
                     end loop;
                     if Colon > Line_Last or else Colon = Position then return INVALID_HEAD; end if;
                     First := Colon + 1;
                     while First <= Last and then Answer (First) in ' ' | HT loop First := First + 1; end loop;
                     while Last >= First and then Answer (Last) in ' ' | HT  loop Last  := Last - 1;  end loop;
                     for I in First..Last loop
                        if Is_Control (Answer (I)) and then Answer (I) /= HT then return INVALID_HEAD; end if;
                     end loop;
                     Header_Total           := Header_Total + 1;
                     Headers (Header_Total) := (Name  => (First => Position, Last => Colon - 1),
                                                Value => (if Last >= First then (First => First, Last => Last) else EMPTY));
                  end;
               end if;
               if Feed = LAST_FEED then return INVALID_HEAD; end if;
               Position := Feed + 1;
            end loop;
            declare
               Framing     : Body_Framing := Until_Close;
               Body_Length : Body_Size    := 0;
               Has_Length  : Boolean      := False;
               Coding      : Span         := EMPTY;
               Has_Coding  : Boolean      := False;
               Value       : Body_Size;
               Valid       : Boolean;
            begin
               for I in 1..Header_Total loop
                  declare
                     NAME : constant Str := Slice (Answer, Headers (I).Name);
                  begin
                     if Sparrow.Equal_Case_Insensitive (NAME, "transfer-encoding") then
                        Has_Coding := True;
                        Coding     := Headers (I).Value;
                     elsif Sparrow.Equal_Case_Insensitive (NAME, "content-length") then
                        Parse_Length (Answer, Headers (I).Value, Value, Valid);
                        if not Valid or else (Has_Length and then Value /= Body_Length) then return INVALID_HEAD; end if;
                        Has_Length  := True;
                        Body_Length := Value;
                     end if;
                  end;
               end loop;
               if Asked_Head or else Status < 200 or else Status in 204 | 304 then
                  Framing     := No_Body;
                  Body_Length := 0;
               elsif Has_Coding then
                  Framing     := (if Ends_Chunked (Answer, Coding) then Chunks else Until_Close);
                  Body_Length := 0;
               elsif Has_Length then
                  Framing := Sized;
               end if;
               return (Outcome       => Complete,
                       Status        => Status,
                       Minor_Version => Minor,
                       Headers       => Headers,
                       Header_Total  => Header_Total,
                       Head_Length   => Blank_Feed - Answer'First + 1,
                       Framing       => Framing,
                       Body_Length   => Body_Length);
            end;
         end;

      function Header_Value (Answer : Str; Head : Response_Head; Name : Str) return Span is
         begin
            for I in 1..Head.Header_Total loop
               if Sparrow.Equal_Case_Insensitive (Slice (Answer, Head.Headers (I).Name), Name) then return Head.Headers (I).Value; end if;
            end loop;
            return EMPTY;
         end;
   end;

   ------------
   -- Client --
   ------------


   use Sparrow.IO;

   use type Client_Wire.Parse_Outcome;
   use type Client_Wire.Body_Framing;
   use type Client_Wire.Port_Number;
   use type Chunked.Decoder_State;
   use type Tls.Outcome;

   MAX_HEAD_LENGTH : constant := 65_536;
   READ_SIZE       : constant := 16_384;
   MAX_ADDRESSES   : constant := 8;
   LONGEST_WAIT    : constant := 3_600_000;
   CHUNK_FRAMING   : constant := 8;
   FRAMING_SLACK   : constant := 65_536;

   type Destination is record
         Secure : Boolean;
         Host   : Str_Unbound;
         Port   : Client_Wire.Port_Number;
         Target : Str_Unbound;
         Origin : Str_Unbound;
         Header : Str_Unbound;
      end record;

   type Connection is limited record
         Socket  : Descriptor := NO_DESCRIPTOR;
         Secure  : Boolean    := False;
         Session : Tls.Session;
      end record;

   System_Trust : Tls.Context;

   protected Trust_Opening is
      procedure Open (Opened : in out Boolean);
   end;

   protected body Trust_Opening is
      procedure Open (Opened : in out Boolean) is
         begin
            if not Tls.Is_Open (System_Trust) then Tls.Open_Client (System_Trust); end if;
            Opened := Tls.Is_Open (System_Trust);
         end;
   end;

   -------------
   -- Request --
   -------------

   function Is_Token (Symbol : Char) return Boolean
      is (Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9'
                  | '!' | '#' | '$' | '%' | '&' | ''' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~');

   function Is_Field_Text (Text : Str) return Boolean
      is (for all Symbol of Text => (Symbol >= ' ' or else Symbol = HT) and then Symbol /= Char'Val (127));

   function Is_Own_Header (Name : Str) return Boolean
      is (Sparrow.Equal_Case_Insensitive (Name, "host")
            or else Sparrow.Equal_Case_Insensitive (Name, "content-length")
            or else Sparrow.Equal_Case_Insensitive (Name, "transfer-encoding")
            or else Sparrow.Equal_Case_Insensitive (Name, "connection"));

   function Colon_In (Line : Str) return Natural is
      begin
         for I in Line'Range loop
            if Line (I) = ':' then return I; end if;
         end loop;
         return 0;
      end;

   function Checked_Line (Line : Str) return Str is
      COLON : constant Natural := Colon_In (Line);
      begin
         if COLON <= Line'First
            or else (for some Symbol of Line (Line'First..COLON - 1) => not Is_Token (Symbol))
            or else not Is_Field_Text (Line (COLON + 1..Line'Last))
         then
            raise Request_Error with To_String ("a malformed header line: " & Line);
         elsif Is_Own_Header (Line (Line'First..COLON - 1)) then
            raise Request_Error with To_String ("the client writes the " & Line (Line'First..COLON - 1) & " header itself");
         end if;
         return Line & CR & LF;
      end;

   function Checked_Headers (Headers : Str) return Str is
      Result : Str_Unbound;
      Start  : Positive := Headers'First;
      Last   : Natural;
      begin
         for I in Headers'First..Headers'Last + 1 loop
            if I > Headers'Last or else Headers (I) = LF then
               Last := I - 1;
               if Last >= Start and then Headers (Last) = CR then Last := Last - 1; end if;
               if Last >= Start then Append (Result, Checked_Line (Headers (Start..Last))); end if;
               Start := I + 1;
            end if;
         end loop;
         return To_Str (Result);
      end;

   function Has_Header (Lines : Str; Name : Str) return Boolean is
      Start : Positive := Lines'First;
      begin
         for I in Lines'Range loop
            if Lines (I) = LF then
               if I - Start > Name'Length
                  and then Lines (Start + Name'Length) = ':'
                  and then Sparrow.Equal_Case_Insensitive (Lines (Start..Start + Name'Length - 1), Name)
               then
                  return True;
               end if;
               Start := I + 1;
            end if;
         end loop;
         return False;
      end;

   function Image (Port : Client_Wire.Port_Number) return Str is
      TEXT : constant Str := ' ' & Image (Long (Port));
      begin
         return TEXT (TEXT'First + 1..TEXT'Last);
      end;

   function Destination_Of (Url : Str) return Destination is
      TEXT  : constant Str (1..Url'Length)  := Url;
      PARTS : constant Client_Wire.Url_Parts :=
         (if TEXT'Last < Positive'Last then Client_Wire.Split_Url (TEXT) else (Valid => False));
      begin
         if not PARTS.Valid then raise Request_Error with To_String ("not an http or https URL: " & Url); end if;
         declare
            HOST    : constant Str                     := Slice (TEXT, PARTS.Host);
            TARGET  : constant Str                     := Slice (TEXT, PARTS.Target);
            DEFAULT : constant Client_Wire.Port_Number := (if PARTS.Secure then 443 else 80);
            SHOWN   : constant Str                     := (if PARTS.Bracketed then "[" & HOST & "]" else HOST);
         begin
            return (Secure => PARTS.Secure,
                    Host   => To_Str_Unbound (HOST),
                    Port   => PARTS.Port,
                    Target => To_Str_Unbound
                                (if TARGET'Length = 0 then "/" elsif TARGET (TARGET'First) = '/' then TARGET else "/" & TARGET),
                    Origin => To_Str_Unbound ((if PARTS.Secure then "https://" else "http://") & SHOWN & ":" & Image (PARTS.Port)),
                    Header => To_Str_Unbound (SHOWN & (if PARTS.Port = DEFAULT then "" else ":" & Image (PARTS.Port))));
         end;
      end;

   function Resolve (Location : Str; Base : Destination) return Str is
      SCHEME    : constant Str := (if Base.Secure then "https:" else "http:");
      ORIGIN    : constant Str := SCHEME & "//" & To_Str (Base.Header);
      TARGET    : constant Str := To_Str (Base.Target);
      Path_Last : Natural      := TARGET'Last;
      Slash     : Natural      := TARGET'First;
      Colon     : Natural      := 0;
      begin
         for I in TARGET'Range loop
            if TARGET (I) = '?' then
               Path_Last := I - 1;
               exit;
            end if;
         end loop;
         for I in TARGET'First..Path_Last loop
            if TARGET (I) = '/' then Slash := I; end if;
         end loop;
         for I in Location'Range loop
            exit when Location (I) in '/' | '?' | '#';
            if Location (I) = ':' then
               Colon := I;
               exit;
            end if;
         end loop;
         if Colon > Location'First then
            return Location;
         elsif Location'Length >= 2 and then Location (Location'First..Location'First + 1) = "//" then
            return SCHEME & Location;
         elsif Location'Length > 0 and then Location (Location'First) = '/' then
            return ORIGIN & Location;
         elsif Location'Length > 0 and then Location (Location'First) = '?' then
            return ORIGIN & TARGET (TARGET'First..Path_Last) & Location;
         end if;
         return ORIGIN & TARGET (TARGET'First..Slash) & Location;
      end;

   ----------------
   -- Connection --
   ----------------

   procedure Refuse (Timed_Out : Boolean; Timeout_Message, Failure : Str) is
      begin
         raise Request_Error with To_String (if Timed_Out then Timeout_Message else Failure);
      end;

   procedure Close (This : in out Connection) is
      begin
         if Tls.Is_Active (This.Session) then Tls.Free (This.Session); end if;
         if This.Socket /= NO_DESCRIPTOR then
            IO.Close (This.Socket);
            This.Socket := NO_DESCRIPTOR;
         end if;
      end;

   function Time_Left (Deadline : Milliseconds; What : Str) return Milliseconds is
      Now : Milliseconds;
      begin
         Sparrow.Read_Monotonic (Now);
         if Now >= Deadline then raise Request_Error with To_String (What & ": the time ran out"); end if;
         return Milliseconds'Min (Deadline - Now, LONGEST_WAIT);
      end;

   procedure Open (This : in out Connection; Where : Destination; Trust : Tls.Context; Using : Client_Settings; Deadline : Milliseconds) is
      HOST      : constant Str          := To_Str (Where.Host);
      ORIGIN    : constant Str          := To_Str (Where.Origin);
      LIMIT     : constant Milliseconds := Milliseconds'Min (Milliseconds (Using.Connect_Timeout), Time_Left (Deadline, HOST));
      Addresses : IO.Address_List (1..MAX_ADDRESSES);
      Found     : Natural;
      Failure   : Error := NO_ERROR;
      Ready     : Boolean;
      Result    : Tls.Outcome;
      begin
         IO.Prepare_Networking (Ready);
         if not Ready then raise Request_Error with "the system's networking did not start"; end if;
         IO.Resolve_All (HOST, Addresses, Found);
         if Found = 0 then raise Request_Error with To_String (HOST & ": the host name does not resolve"); end if;
         for Address of Addresses (1..Found) loop
            IO.Connect (Address, Port_Number (Where.Port), This.Socket, Failure, Timeout => LIMIT);
            exit when This.Socket /= NO_DESCRIPTOR;
         end loop;
         if This.Socket = NO_DESCRIPTOR then raise Request_Error with To_String (ORIGIN & ": " & Message (Failure)); end if;
         This.Secure := Where.Secure;
         if Where.Secure then
            Tls.Start_Client (This.Session, Trust, Tls.Socket_Handle (This.Socket), HOST);
            if not Tls.Is_Active (This.Session) then raise Request_Error with To_String (ORIGIN & ": TLS did not start"); end if;
            Tls.Handshake (This.Session, Result);
            if Result /= Tls.Done then
               Refuse (Result in Tls.Want_Read | Tls.Want_Write,
                       ORIGIN & ": the TLS handshake timed out",
                       ORIGIN & ": TLS: " & Tls.Last_Failure (This.Session));
            end if;
         end if;
         IO.Set_Timeout (This.Socket, Time_Left (Deadline, HOST));
      end;

   procedure Write (This : in out Connection; Data : Str; Deadline : Milliseconds) is
      Sent    : Natural := 0;
      Moved   : Natural := 0;
      Count   : Integer := 0;
      Result  : Tls.Outcome;
      Failure : Error;
      begin
         while Sent < Data'Length loop
            if This.Secure then
               Tls.Send (This.Session, Data (Data'First + Sent..Data'Last), Moved, Result);
               Count := Moved;
               if Result /= Tls.Done then
                  Refuse (Result in Tls.Want_Read | Tls.Want_Write,
                          "sending timed out",
                          "sending failed: " & Tls.Last_Failure (This.Session));
               end if;
            else
               IO.Send (This.Socket, Data (Data'First + Sent..Data'Last), Count, Failure);
               if Count < 0 and then Failure.Kind /= Interrupted then
                  Refuse (Failure.Kind in Would_Block | Timed_Out, "sending timed out", "sending failed: " & Message (Failure));
               end if;
            end if;
            Sent := Sent + Integer'Max (Count, 0);
            if Sent < Data'Length then IO.Set_Timeout (This.Socket, Time_Left (Deadline, "sending")); end if;
         end loop;
      end;

   function Read_More (This : in out Connection; Input : in out Buffer; Deadline : Milliseconds) return Boolean is
      WAITING : constant Str := "the time ran out waiting for the answer";
      Moved   : Natural := 0;
      Count   : Integer := 0;
      Result  : Tls.Outcome;
      Failure : Error;
      begin
         IO.Set_Timeout (This.Socket, Time_Left (Deadline, "waiting for the answer"));
         Reserve (Input, READ_SIZE);
         if Capacity (Input) - Input.Length < 1 then
            raise Request_Error with "the answer is larger than this client can hold";
         end if;
         loop
            if This.Secure then
               Tls.Receive (This.Session, Input.Data (Input.Length + 1..Capacity (Input)), Moved, Result);
               case Result is
                  when Tls.Done =>
                     Extend (Input, Moved);
                     return True;
                  when Tls.Closed =>
                     return False;
                  when Tls.Want_Read | Tls.Want_Write | Tls.Failed =>
                     Refuse (Result /= Tls.Failed, WAITING, "receiving failed: " & Tls.Last_Failure (This.Session));
               end case;
            else
               IO.Receive (This.Socket, Input.Data (Input.Length + 1..Capacity (Input)), Count, Failure);
               if Count > 0 then
                  Extend (Input, Count);
                  return True;
               elsif Count = 0 then
                  return False;
               elsif Failure.Kind /= Interrupted then
                  Refuse (Failure.Kind in Would_Block | Timed_Out, WAITING, "receiving failed: " & Message (Failure));
               end if;
            end if;
         end loop;
      end;

   --------------
   -- Exchange --
   --------------

   procedure Refuse_Too_Large (Using : Client_Settings) is
      begin
         raise Request_Error with To_String ("the answer is larger than " & Image (Long (Using.Max_Response)) & " bytes");
      end;

   procedure Read_Head (Link     : in out Connection;
                        Input    : in out Buffer;
                        Method   : Str;
                        Head     : in out Client_Wire.Response_Head;
                        Deadline : Milliseconds) is
      begin
         loop
            Head := Client_Wire.Parse_Head (Content (Input), Method = "HEAD", MAX_HEAD_LENGTH);
            case Head.Outcome is
               when Client_Wire.Invalid =>
                  raise Request_Error with "the answer is not HTTP/1.1";
               when Client_Wire.Incomplete =>
                  if not Read_More (Link, Input, Deadline) then
                     raise Request_Error with
                        (if Input.Length = 0 then "the server closed the connection without answering"
                         else "the answer's head is cut short");
                  end if;
               when Client_Wire.Complete =>
                  if Head.Status = 101 then raise Request_Error with "the server switched protocols"; end if;
                  exit when Head.Status >= 200;
                  Consume (Input, Head.Head_Length);
            end case;
         end loop;
      end;

   procedure Read_Chunks (Link     : in out Connection;
                          Input    : in out Buffer;
                          Into     : in out Buffer;
                          Using    : Client_Settings;
                          Deadline : Milliseconds) is
      FRAMING  : constant Natural :=
         Natural (Long'Min (CHUNK_FRAMING * Long (Using.Max_Response) + FRAMING_SLACK, Long (Natural'Last)));
      Chunks   : Chunked.Decoder  := Chunked.New_Decoder (Chunked.Body_Size (Using.Max_Response), FRAMING);
      Consumed : Natural;
      Part     : Span;
      begin
         loop
            while Input.Length > 0 and then Chunks.State not in Chunked.Done | Chunked.Failed loop
               Chunked.Decode (Chunks, Input.Data (1..Input.Length), Consumed, Part);
               Append (Into, Slice (Input.Data (1..Input.Length), Part));
               Consume (Input, Consumed);
            end loop;
            if Chunks.State = Chunked.Failed then
               if Chunks.Too_Large then Refuse_Too_Large (Using); end if;
               raise Request_Error with "the answer's chunked content is malformed";
            end if;
            exit when Chunks.State = Chunked.Done;
            if not Read_More (Link, Input, Deadline) then raise Request_Error with "the answer's content is cut short"; end if;
         end loop;
      end;

   procedure Exchange (Method   : Str;
                       Where    : Destination;
                       Request  : Str;
                       Answer   : in out Client_Response;
                       Trust    : Tls.Context;
                       Using    : Client_Settings;
                       Deadline : Milliseconds) is
      Link  : Connection;
      Input : Buffer;
      Head  : Client_Wire.Response_Head;
      begin
         Open (Link, Where, Trust, Using, Deadline);
         Write (Link, Request, Deadline);
         Read_Head (Link, Input, Method, Head, Deadline);
         Clear (Answer.Head);
         Append (Answer.Head, Input.Data (1..Head.Head_Length));
         Answer.Parsed  := Head;
         Answer.Status  := Head.Status;
         Answer.Version := 10 + Head.Minor_Version;
         Consume (Input, Head.Head_Length);
         case Head.Framing is
            when Client_Wire.No_Body =>
               null;
            when Client_Wire.Sized =>
               if Head.Body_Length > Client_Wire.Body_Size (Using.Max_Response) then Refuse_Too_Large (Using); end if;
               while Input.Length < Natural (Head.Body_Length) loop
                  if not Read_More (Link, Input, Deadline) then raise Request_Error with "the answer's content is cut short"; end if;
               end loop;
               Append (Answer.Content, Input.Data (1..Natural (Head.Body_Length)));
            when Client_Wire.Until_Close =>
               loop
                  if Input.Length > Using.Max_Response then Refuse_Too_Large (Using); end if;
                  exit when not Read_More (Link, Input, Deadline);
               end loop;
               if Input.Length > Using.Max_Response then Refuse_Too_Large (Using); end if;
               Append (Answer.Content, Content (Input));
            when Client_Wire.Chunks =>
               Read_Chunks (Link, Input, Answer.Content, Using, Deadline);
         end case;
         if Answer.Content.Overflowed then Refuse_Too_Large (Using); end if;
         Free (Input);
         Close (Link);
      exception
         when others =>
            Free (Input);
            Close (Link);
            raise;
      end;

   --------------
   -- Client_Response --
   --------------

   function Status  (This : Client_Response) return Natural is (This.Status);
   function Version (This : Client_Response) return Natural is (This.Version);
   function Content (This : Client_Response) return Str     is (Sparrow.Content (This.Content));

   function Header (This : Client_Response; Name : Str) return Str is
      begin
         if This.Parsed.Outcome /= Client_Wire.Complete then return ""; end if;
         declare
            HEAD  : constant Str                   := Sparrow.Content (This.Head);
            VALUE : constant Span                  := Client_Wire.Header_Value (HEAD, This.Parsed, Name);
            FOUND : constant Str (1..Length (VALUE)) := Slice (HEAD, VALUE);
         begin
            return FOUND;
         end;
      end;

   procedure Finalize (This : in out Client_Response) is
      begin
         Free (This.Head);
         Free (This.Content);
      end;

   -----------
   -- Calls --
   -----------

   procedure Send (Method     : Str;
                   Url        : Str;
                   Answer     : in out Client_Response;
                   Content    : Str      := "";
                   Media_Type : Str      := "application/json";
                   Headers    : Str      := "";
                   Using      : Client_Settings := DEFAULT_CLIENT_SETTINGS) is
      LINES       : constant Str         := Checked_Headers (Headers);
      FIRST_WHERE : constant Destination := Destination_Of (Url);
      Started     : Milliseconds;
      Deadline    : Milliseconds;
      Own_Trust   : Tls.Context;
      Opened      : Boolean;
      Verb        : Str_Unbound          := To_Str_Unbound (Method);
      Payload     : Str_Unbound          := To_Str_Unbound (Content);
      Where       : Destination          := FIRST_WHERE;

      function Request return Str is
         VERB_TEXT    : constant Str := To_Str (Verb);
         CONTENT_TEXT : constant Str := To_Str (Payload);
         OWN_LINES    : constant Str := (if Where.Origin = FIRST_WHERE.Origin then LINES else "");
         begin
            return VERB_TEXT & " " & To_Str (Where.Target) & " HTTP/1.1" & CR & LF
               & "Host: " & To_Str (Where.Header) & CR & LF
               & (if Has_Header (OWN_LINES, "user-agent") then "" else "User-Agent: Sparrow" & CR & LF)
               & (if Has_Header (OWN_LINES, "accept") then "" else "Accept: */*" & CR & LF)
               & (if CONTENT_TEXT'Length > 0 then "Content-Type: " & Media_Type & CR & LF else "")
               & (if CONTENT_TEXT'Length > 0 or else VERB_TEXT in "POST" | "PUT" | "PATCH"
                  then "Content-Length: " & Image (Long (CONTENT_TEXT'Length)) & CR & LF
                  else "")
               & "Connection: close" & CR & LF
               & OWN_LINES
               & CR & LF
               & CONTENT_TEXT;
         end;

      procedure Clean_Up is
         begin
            if Tls.Is_Open (Own_Trust) then Tls.Close (Own_Trust); end if;
         end;

      begin
         Clear (Answer.Head);
         Clear (Answer.Content);
         Answer.Status  := 0;
         Answer.Version := 0;
         Answer.Parsed  := (Outcome => Client_Wire.Incomplete);
         if Method'Length = 0 or else (for some Symbol of Method => not Is_Token (Symbol)) then
            raise Request_Error with To_String ("not a method: " & Method);
         elsif not Is_Field_Text (Media_Type) then
            raise Request_Error with "a malformed media type";
         end if;
         Sparrow.Read_Monotonic (Started);
         Deadline := Started + Milliseconds (Using.Timeout);
         if Using.Trust_File /= null then
            Tls.Open_Client (Own_Trust, Trust_File => Using.Trust_File.all);
            if not Tls.Is_Open (Own_Trust) then raise Request_Error with To_String ("TLS: " & Tls.Last_Failure (Own_Trust)); end if;
         end if;
         for Hop in 0..MAX_REDIRECTS loop
            if Where.Secure and then Using.Trust_File = null then
               Trust_Opening.Open (Opened);
               if not Opened then raise Request_Error with To_String ("TLS: " & Tls.Last_Failure (System_Trust)); end if;
            end if;
            Clear (Answer.Content);
            if Using.Trust_File = null then
               Exchange (To_Str (Verb), Where, Request, Answer, System_Trust, Using, Deadline);
            else
               Exchange (To_Str (Verb), Where, Request, Answer, Own_Trust, Using, Deadline);
            end if;
            exit when not Using.Follow_Redirects or else Answer.Status not in 301 | 302 | 303 | 307 | 308;
            declare
               LOCATION : constant Str := Header (Answer, "Location");
            begin
               exit when LOCATION = "" or else Hop = MAX_REDIRECTS;
               Where := Destination_Of (Resolve (LOCATION, Where));
               if Answer.Status in 301 | 302 | 303 and then To_Str (Verb) /= "HEAD" then
                  Verb    := To_Str_Unbound ("GET");
                  Payload := NULL_STR_UNBOUND;
               end if;
            end;
         end loop;
         Clean_Up;
      exception
         when others =>
            Clean_Up;
            raise;
      end;

   procedure Get (Url : Str; Answer : in out Client_Response; Headers : Str := ""; Using : Client_Settings := DEFAULT_CLIENT_SETTINGS) is
      begin
         Send ("GET", Url, Answer, Headers => Headers, Using => Using);
      end;

   procedure Post (Url        : Str;
                   Content    : Str;
                   Answer     : in out Client_Response;
                   Media_Type : Str      := "application/json";
                   Headers    : Str      := "";
                   Using      : Client_Settings := DEFAULT_CLIENT_SETTINGS) is
      begin
         Send ("POST", Url, Answer, Content, Media_Type, Headers, Using);
      end;


   ---------------------
   -- Trace Exporting --
   ---------------------

   package Traces is

      procedure Start_Tracing (Service      : Str;
                       Endpoint     : Str        := DEFAULT_TRACE_ENDPOINT;
                       Sample_Ratio : Long_Float := 1.0;
                       Headers      : Str        := "";
                       Queue_Limit  : Positive   := 4096;
                       Batch_Size   : Positive   := 512);

      procedure Start_Tracing_From_Environment (Default_Service : Str; Started : in out Boolean);
      procedure Flush_Traces;
      procedure Stop_Tracing;
      function  Tracing return Boolean;
   end;

   package body Traces is

      use Sparrow.Json;



      DROPPED_HELP : constant Str := "Spans not exported, by reason.";
      DROPPED_NAME : constant Str := "sparrow_open_telemetry_spans_dropped_total";
      SERVER_KIND  : constant     := 2;
      INTERNAL     : constant     := 1;
      STATUS_ERROR : constant     := 2;

      EXPORTED       : constant Telemetry.Counter :=
         Telemetry.New_Counter ("sparrow_open_telemetry_spans_exported_total", "Spans the collector accepted.");
      DROPPED_FULL   : constant Telemetry.Counter :=
         Telemetry.New_Counter (DROPPED_NAME, DROPPED_HELP, Telemetry.Label ("reason", "queue_full"));
      DROPPED_FAILED : constant Telemetry.Counter :=
         Telemetry.New_Counter (DROPPED_NAME, DROPPED_HELP, Telemetry.Label ("reason", "send_failed"));

      type Span_Array        is array (Positive range <>) of Finished_Span;
      type Span_Array_Access is access Span_Array;
      type Ptr_Buffer        is access all Buffer;

      procedure Free      is new Unchecked_Deallocation (Span_Array, Span_Array_Access);
      function  To_Buffer is new Unchecked_Conversion (System.Address, Ptr_Buffer);

      Service_Name : Str_Unbound;
      Url          : Str_Unbound;
      Header_Lines : Str_Unbound;
      Batch_Length : Positive := 512;
      Failing      : Boolean  := False;

      -----------
      -- Queue --
      -----------

      protected Queue is
            procedure Open         (Limit : Positive; Batch : Positive);
            procedure Push         (Item : Finished_Span; Accepted : in out Boolean);
            procedure Take         (Into : in out Span_Array; Taken : in out Natural);
            procedure Want_Flush;
            procedure Done_Sending;
            procedure Close;
            procedure Sender_Ended;
            entry     Wait_Work;
            entry     Wait_Flushed;
            function  Finished return Boolean;
         private
            Ring         : Span_Array_Access;
            Head         : Positive := 1;
            Count        : Natural  := 0;
            Batch_Length : Positive := 1;
            Closing      : Boolean  := False;
            Flush_Wanted : Boolean  := False;
            Sender_Gone  : Boolean  := True;
         end;

      protected body Queue is

         procedure Open (Limit : Positive; Batch : Positive) is
            begin
               Free (Ring);
               Ring         := new Span_Array (1..Limit);
               Head         := 1;
               Count        := 0;
               Batch_Length := Batch;
               Closing      := False;
               Flush_Wanted := False;
               Sender_Gone  := False;
            end;

         procedure Push (Item : Finished_Span; Accepted : in out Boolean) is
            begin
               Accepted := Ring /= null and then not Closing and then Count < Ring'Length;
               if Accepted then
                  Ring ((Head - 1 + Count) mod Ring'Length + 1) := Item;
                  Count                                         := Count + 1;
               end if;
            end;

         procedure Take (Into : in out Span_Array; Taken : in out Natural) is
            begin
               Taken := Natural'Min (Into'Length, Count);
               for Offset in 0..Taken - 1 loop
                  Into (Into'First + Offset) := Ring (Head);
                  Head                       := Head mod Ring'Length + 1;
               end loop;
               Count := Count - Taken;
            end;

         procedure Want_Flush is
            begin
               Flush_Wanted := not Sender_Gone;
            end;

         procedure Done_Sending is
            begin
               if Count = 0 then Flush_Wanted := False; end if;
            end;

         procedure Close is
            begin
               Closing := True;
            end;

         procedure Sender_Ended is
            begin
               Sender_Gone  := True;
               Flush_Wanted := False;
               Count        := 0;
               Free (Ring);
            end;

         entry Wait_Work when Count >= Batch_Length or else Closing or else Flush_Wanted is
            begin
               null;
            end;

         entry Wait_Flushed when not Flush_Wanted is
            begin
               null;
            end;

         function Finished return Boolean is (Closing and then Count = 0);

      end;

      procedure Enqueue (Item : Finished_Span) is
         Accepted : Boolean;
         begin
            Queue.Push (Item, Accepted);
            if not Accepted then Telemetry.Add (DROPPED_FULL); end if;
         end;

      ----------
      -- OTLP --
      ----------

      procedure Attribute (Json : in out Builder; Name : Str; Kind : Str_UTF8; Value : Str) is
         begin
            Begin_Object (Json);
            Member (Json, "key", Str_UTF8 (Name));
            Key (Json, "value");
            Begin_Object (Json);
            Member (Json, Kind, Str_UTF8 (Value));
            End_Object (Json);
            End_Object (Json);
         end;

      procedure Attribute (Json : in out Builder; Name : Str; Text : Str) is
         begin
            Attribute (Json, Name, "stringValue", Text);
         end;

      procedure Attribute (Json : in out Builder; Name : Str; Number : Long) is
         begin
            Attribute (Json, Name, "intValue", Image (Number));
         end;

      procedure Write_Span (Json : in out Builder; Item : Finished_Span) is
         PARENT : constant Str := Http.Parent_Id (Item.Trace);
         begin
            Begin_Object (Json);
            Member (Json, "traceId", Str_UTF8 (Http.Trace_Id (Item.Trace)));
            Member (Json, "spanId", Str_UTF8 (Http.Span_Id (Item.Trace)));
            if PARENT /= (PARENT'Range => '0') then Member (Json, "parentSpanId", Str_UTF8 (PARENT)); end if;
            Member (Json, "name", Str_UTF8 (Item.Name (1..Item.Name_Length)));
            Member (Json, "kind", Long (if Item.Kind = Server then SERVER_KIND else INTERNAL));
            Member (Json, "startTimeUnixNano", Str_UTF8 (Image (Long (Item.Started))));
            Member (Json, "endTimeUnixNano", Str_UTF8 (Image (Long (Item.Ended))));
            Key (Json, "attributes");
            Begin_Array (Json);
            if Item.Kind = Server then
               Attribute (Json, "http.request.method", To_Str (Http.Method'Image (Item.Verb)));
               if Item.Route_Length > 0 then Attribute (Json, "http.route", Item.Route (1..Item.Route_Length)); end if;
               Attribute (Json, "url.path", Item.Path (1..Item.Path_Length));
               Attribute (Json, "http.response.status_code", Long (Item.Status));
            end if;
            End_Array (Json);
            if Item.Failed then
               Key (Json, "status");
               Begin_Object (Json);
               Member (Json, "code", Long'(STATUS_ERROR));
               End_Object (Json);
            end if;
            End_Object (Json);
         end;

      procedure Write_Request (Into : in out Buffer; Items : Span_Array) is
         Json : Builder (To_Buffer (Into'Address));
         begin
            Begin_Object (Json);
               Key (Json, "resourceSpans");
               Begin_Array (Json);
                  Begin_Object (Json);
                     Key (Json, "resource");
                     Begin_Object (Json);
                        Key (Json, "attributes");
                        Begin_Array (Json);
                           Attribute (Json, "service.name", To_Str (Service_Name));
                           Attribute (Json, "telemetry.sdk.name", "sparrow");
                           Attribute (Json, "telemetry.sdk.language", "ada");
                        End_Array (Json);
                     End_Object (Json);
                     Key (Json, "scopeSpans");
                     Begin_Array (Json);
                        Begin_Object (Json);
                           Key (Json, "scope");
                           Begin_Object (Json);
                              Member (Json, "name", "sparrow");
                           End_Object (Json);
                           Key (Json, "spans");
                           Begin_Array (Json);
                              for Item of Items loop Write_Span (Json, Item); end loop;
                           End_Array (Json);
                        End_Object (Json);
                     End_Array (Json);
                  End_Object (Json);
               End_Array (Json);
            End_Object (Json);
         end;

      ------------
      -- Sender --
      ------------

      procedure Send (Items : Span_Array) is
         Text    : aliased Buffer;
         Answer  : Http.Client_Response;
         Problem : Str_Unbound;
         begin
            Write_Request (Text, Items);
            begin
               Http.Post (To_Str (Url), Content (Text), Answer, Headers => To_Str (Header_Lines));
               if Http.Status (Answer) not in 200..299 then
                  Problem := To_Str_Unbound ("the collector answered " & Image (Http.Status (Answer)));
               end if;
            exception
               when Occurrence : others => Problem := To_Str_Unbound (To_Str (Exception_Message (Occurrence)));
            end;
            Free (Text);
            if Length (Problem) = 0 then
               Telemetry.Add (EXPORTED, Items'Length);
               if Failing then
                  Telemetry.Info ("trace export works again", Telemetry.Field ("endpoint", To_Str (Url)));
                  Failing := False;
               end if;
            else
               Telemetry.Add (DROPPED_FAILED, Items'Length);
               if not Failing then
                  Telemetry.Warning ("trace export failed; spans are dropped until it works",
                                Telemetry.Field ("endpoint", To_Str (Url)), Telemetry.Field ("error", To_Str (Problem)));
                  Failing := True;
               end if;
            end if;
         end;

      task type Sender;

      type Sender_Access is access Sender;

      procedure Free is new Unchecked_Deallocation (Sender, Sender_Access);

      Running : Sender_Access;

      task body Sender is
         Batch : Span_Array_Access := new Span_Array (1..Batch_Length);
         Count : Natural;
         begin
            Failing := False;
            loop
               select
                  Queue.Wait_Work;
               or
                  delay 1.0;
               end select;
               loop
                  Queue.Take (Batch.all, Count);
                  exit when Count = 0;
                  Send (Batch (1..Count));
               end loop;
               Queue.Done_Sending;
               exit when Queue.Finished;
            end loop;
            Free (Batch);
            Queue.Sender_Ended;
         exception
            when Occurrence : others =>
               Telemetry.Error ("trace export stopped", Telemetry.Field ("error", To_Str (Exception_Information (Occurrence))));
               Free (Batch);
               Queue.Sender_Ended;
         end;

      -------------
      -- Control --
      -------------

      procedure Start_Tracing (Service      : Str;
                       Endpoint     : Str        := DEFAULT_TRACE_ENDPOINT;
                       Sample_Ratio : Long_Float := 1.0;
                       Headers      : Str        := "";
                       Queue_Limit  : Positive   := 4096;
                       Batch_Size   : Positive   := 512) is
         begin
            Stop_Tracing;
            Service_Name := To_Str_Unbound (Service);
            Url          := To_Str_Unbound (Endpoint);
            Header_Lines := To_Str_Unbound (Headers);
            Batch_Length := Batch_Size;
            Queue.Open (Queue_Limit, Batch_Size);
            Running := new Sender;
            Http.Set_Exporter (Enqueue'Access, Sample_Ratio);
         end;

      function Header_Lines_Of (Setting : Str) return Str is
         Result : Str_Unbound;
         First  : Positive := Setting'First;
         begin
            while First <= Setting'Last loop
               declare
                  COMMA : constant Natural := Index (Setting (First..Setting'Last), ",");
                  LAST  : constant Natural := (if COMMA = 0 then Setting'Last else COMMA - 1);
                  PAIR  : Str renames Setting (First..LAST);
                  EQUAL : constant Natural := Index (PAIR, "=");
               begin
                  if EQUAL > 0 then
                     declare
                        NAME    : constant Str := Trim (PAIR (PAIR'First..EQUAL - 1), Both);
                        ENCODED : constant Str := Trim (PAIR (EQUAL + 1..PAIR'Last), Both);
                        Value   : Str (1..ENCODED'Length + 1);
                        Final   : Natural;
                        Valid   : Boolean;
                     begin
                        Sparrow.Percent_Decode (ENCODED, Value, Final, Valid);
                        if Valid and then NAME'Length > 0 then
                           if Length (Result) > 0 then Append (Result, LF); end if;
                           Append (Result, NAME & ": " & Value (1..Final));
                        end if;
                     end;
                  end if;
                  First := LAST + 2;
               end;
            end loop;
            return To_Str (Result);
         end;

      function Without_Slash (Text : Str) return Str
         is (if Text'Length > 0 and then Text (Text'Last) = '/' then Str'(Text (Text'First..Text'Last - 1)) else Text);

      procedure Start_Tracing_From_Environment (Default_Service : Str; Started : in out Boolean) is
         TRACES_ENDPOINT : constant Str := Sparrow.Environment ("OTEL_EXPORTER_OTLP_TRACES_ENDPOINT");
         BASE_ENDPOINT   : constant Str := Sparrow.Environment ("OTEL_EXPORTER_OTLP_ENDPOINT");
         SERVICE         : constant Str := Sparrow.Environment ("OTEL_SERVICE_NAME");
         RATIO_TEXT      : constant Str := Sparrow.Environment ("OTEL_TRACES_SAMPLER_ARG");
         Ratio           : Long_Float   := 1.0;
         begin
            Started := TRACES_ENDPOINT'Length > 0 or else BASE_ENDPOINT'Length > 0;
            if not Started then return; end if;
            if RATIO_TEXT'Length > 0 then
               begin
                  Ratio := Long_Float'Max (0.0, Long_Float'Min (1.0, Long_Float'Value (To_String (RATIO_TEXT))));
               exception
                  when Constraint_Error => Telemetry.Warning ("OTEL_TRACES_SAMPLER_ARG is not a number; sampling every trace");
               end;
            end if;
            Start_Tracing (Service      => (if SERVICE'Length > 0 then SERVICE else Default_Service),
                   Endpoint     => (if TRACES_ENDPOINT'Length > 0 then TRACES_ENDPOINT
                                    else Without_Slash (BASE_ENDPOINT) & "/v1/traces"),
                   Sample_Ratio => Ratio,
                   Headers      => Header_Lines_Of (Sparrow.Environment ("OTEL_EXPORTER_OTLP_HEADERS")));
         end;

      procedure Flush_Traces is
         begin
            if Running /= null then
               Queue.Want_Flush;
               Queue.Wait_Flushed;
            end if;
         end;

      procedure Stop_Tracing is
         begin
            if Running /= null then
               Http.Set_Exporter (null, 0.0);
               Queue.Close;
               while not Running'Terminated loop delay 0.01; end loop;
               Free (Running);
            end if;
         end;

      function Tracing return Boolean is (Running /= null);
   end;

   procedure Start_Tracing (Service      : Str;
                            Endpoint     : Str        := DEFAULT_TRACE_ENDPOINT;
                            Sample_Ratio : Long_Float := 1.0;
                            Headers      : Str        := "";
                            Queue_Limit  : Positive   := 4096;
                            Batch_Size   : Positive   := 512) is
      begin
         Traces.Start_Tracing (Service, Endpoint, Sample_Ratio, Headers, Queue_Limit, Batch_Size);
      end;

   procedure Start_Tracing_From_Environment (Default_Service : Str; Started : in out Boolean) is
      begin
         Traces.Start_Tracing_From_Environment (Default_Service, Started);
      end;

   procedure Flush_Traces          is begin Traces.Flush_Traces; end;
   procedure Stop_Tracing          is begin Traces.Stop_Tracing; end;
   function  Tracing return Boolean is (Traces.Tracing);


   ---------
   -- Tls --
   ---------

   procedure Open_Tls (This             : in out Tls_Context;
                       Certificate_File : Str;
                       Key_File         : Str;
                       Minimum_Version  : Tls_Version := Tls_1_2;
                       Offer_Http_2     : Boolean     := True) is
      begin
         Tls.Open_Server (This.Inner, Certificate_File, Key_File, Tls.Protocol_Version'Val (Tls_Version'Pos (Minimum_Version)),
                          Offer_Http_2);
      end;

   procedure Close_Tls   (This : in out Tls_Context)          is begin Tls.Close (This.Inner); end;
   function  Tls_Is_Open (This : Tls_Context) return Boolean is (Tls.Is_Open (This.Inner));
   function  Tls_Failure (This : Tls_Context) return Str     is (Tls.Last_Failure (This.Inner));

end;
