package body Sparrow.Proof_Of_Work is

   use type Http.Bucket_Store_Access;

   PREFIX       : constant Str := "pow1";
   RANDOM_BYTES : constant     := 16;
   MAX_NONCE    : constant     := 18;
   -- A spent challenge refills after MAX_LIFETIME, when every challenge it could be has expired.
   SPENT_RATE   : constant Long_Float := 1.0 / Long_Float (MAX_LIFETIME);
   SPENT_KEYS   : constant := 100_000;

   function To_Key (Secret : Str; Spent : Http.Bucket_Store_Access := null) return Key
      is ((Mac   => Crypto.To_Hmac_Key (Crypto.Sha256, Secret),
           Spent => (if Spent = null then Http.Memory_Buckets (SPENT_KEYS) else Spent)));

   function Challenge (Using : Key; Difficulty : Difficulty_Bits; Now : Unix_Seconds; Lifetime : Lifetime_Seconds) return Str is
      Random : Str (1..RANDOM_BYTES);
      begin
         Crypto.Fill_Random (Random);
         declare
            BODY_TEXT : constant Str := PREFIX & "." & Image (Difficulty) & "." & Image (Long (Now + Lifetime))
                                        & "." & Crypto.To_Hex (Random);
         begin
            return BODY_TEXT & "." & Crypto.To_Hex (Crypto.Hmac (Using.Mac, BODY_TEXT));
         end;
      end;

   function Leading_Zero_Bits (Digest : Str) return Natural is
      Count : Natural := 0;
      begin
         for Item of Digest loop
            declare
               Bits : Natural := Char'Pos (Item);
            begin
               if Bits = 0 then
                  Count := Count + 8;
               else
                  while Bits < 128 loop
                     Count := Count + 1;
                     Bits  := Bits * 2;
                  end loop;
                  return Count;
               end if;
            end;
         end loop;
         return Count;
      end;

   function Verify (Using : Key; Solution : Str; Now : Unix_Seconds; Minimum : Difficulty_Bits := 0) return Boolean is
      Dots  : array (1..5) of Natural := (others => 0);
      Found : Natural := 0;
      begin
         if Solution'Length = 0 or else Solution'Length > MAX_SOLUTION then
            return False;
         end if;
         for Position in Solution'Range loop
            if Solution (Position) = '.' then
               if Found = Dots'Last then return False; end if;
               Found        := Found + 1;
               Dots (Found) := Position;
            end if;
         end loop;
         if Found /= Dots'Last then return False; end if;
         declare
            BODY_TEXT  : Str renames Solution (Solution'First..Dots (4) - 1);
            SIGNATURE  : Str renames Solution (Dots (4) + 1..Dots (5) - 1);
            RANDOM     : Str renames Solution (Dots (3) + 1..Dots (4) - 1);
            NONCE      : Str renames Solution (Dots (5) + 1..Solution'Last);
            Difficulty : Long := 0;
            Expires    : Long := 0;
            Valid      : Boolean := False;
            Allowed    : Boolean := False;
            Retry      : Natural := 0;
         begin
            if Solution (Solution'First..Dots (1) - 1) /= PREFIX
               or else NONCE'Length = 0 or else NONCE'Length > MAX_NONCE
               or else (for some Item of NONCE => not Is_Digit (Item))
               or else not Crypto.Constant_Time_Equal (SIGNATURE, Crypto.To_Hex (Crypto.Hmac (Using.Mac, BODY_TEXT)))
            then
               return False;
            end if;
            -- Signed, so these parse; checked anyway.
            Parse_Decimal (Solution (Dots (1) + 1..Dots (2) - 1), Difficulty, Valid);
            if not Valid or else Difficulty not in Long (Minimum)..MAX_DIFFICULTY then return False; end if;
            Parse_Decimal (Solution (Dots (2) + 1..Dots (3) - 1), Expires, Valid);
            if not Valid or else Now >= Unix_Seconds (Expires) then return False; end if;
            if Leading_Zero_Bits (Crypto.Hash (Crypto.Sha256, Solution)) < Natural (Difficulty) then
               return False;
            end if;
            -- Spent last, so only a solved challenge takes room in the store.
            Using.Spent.On_Take (Using.Spent.Context, "pow:" & RANDOM, SPENT_RATE, 1, Allowed, Retry);
            return Allowed;
         end;
      end;

end Sparrow.Proof_Of_Work;
