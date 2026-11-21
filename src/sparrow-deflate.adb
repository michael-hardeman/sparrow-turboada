with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Deflate is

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

  function Distance_Code (Distance : Match_Distance) return Distance_Symbol is
    (if Distance <= NEAR_LIMIT then NEAR_CODE (Distance - 1) else FAR_CODE ((Distance - 1) / FAR_STEP));

  function Match_Of (Length : Unsigned_16) return Match_Length is
    (Natural'Max (MIN_MATCH, Natural'Min (Natural (Length), MAX_MATCH)));

  function Distance_Of (Value : Unsigned_16) return Match_Distance is
    (Natural'Max (1, Natural'Min (Natural (Value), WINDOW_SIZE)));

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
        function Length_At (I : Natural) return Code_Length is
          (if I < Litlen_Total then Litlen_Length (I)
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
