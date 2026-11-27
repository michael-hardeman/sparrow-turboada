with Ada.Exceptions;
with Checks; use Checks;
with Interfaces;
with Zlib;

package body Sparrow.Http.Compression_Checks is

   procedure Run is
      type State_Access is access Deflate.State;
      WORK : constant State_Access  := new Deflate.State;
      Seed : Interfaces.Unsigned_32 := 12345;

      function Random_Bytes (Count : Natural; Alphabet : Positive := 256) return Str is
         Result : Str (1..Count);
         begin
            for Item of Result loop
               Seed := Seed * 1_103_515_245 + 12_345;
               Item := Char'Val (Natural (Interfaces.Shift_Right (Seed, 16)) mod Alphabet);
            end loop;
            return Result;
         end;

      function Log_Text (Lines : Positive) return Str is
         Text : Buffer;
         begin
            for Line in 1..Lines loop
               Append (Text, "2026-11-18T06:00:00Z INFO request method=GET path=/api/notes/");
               Append_Integer (Text, Long (Line * 7 mod 1000));
               Append (Text, " status=200 bytes=");
               Append_Integer (Text, Long (Line * 131 mod 9973));
               Append (Text, LF);
            end loop;
            return Result : constant Str := Content (Text) do
               Free (Text);
            end return;
         end;

      -- Compressed with room to spare, then inflated: Ratio returns the size compressed over the size given.
      procedure Round_Trip (Input : Str; Name : Str; Padding : Natural := 0; Ratio : access Float := null) is
         Output : Ptr_Str := new Str (1..Input'Length + Input'Length / 50 + 64 + Padding);
         Last   : Natural;
         Fits   : Boolean;
         begin
            Gzip.Compress (WORK.all, Input, Output.all, Last, Fits, Padding);
            Checks.Check (Fits and then Zlib.Inflated (Output (1..Last)) = Input, "gzip round trip: " & Name);
            if Ratio /= null then
               Ratio.all := Float (Last) / Float (Input'Length);
            end if;
            Free (Output);
         exception
            when Problem : others =>
               Checks.Check (False, "gzip round trip: " & Name & ": " & To_Str (Ada.Exceptions.Exception_Message (Problem)));
         end;

      RANDOM : constant Str  := Random_Bytes (40_000);
      Ratio  : aliased Float := 1.0;
      begin
         Checks.Check (Gzip.Crc_32 ("123456789") = 16#CBF4_3926#, "CRC-32 check value");
         Checks.Check (Gzip.Crc_32 ("6789", Gzip.Crc_32 ("12345")) = 16#CBF4_3926#, "CRC-32 continued");
         Round_Trip ("", "empty");
         Round_Trip ("a", "one byte");
         Round_Trip ("abc", "three bytes");
         Round_Trip ((1..100_000 => 'a'), "one byte repeated", Ratio => Ratio'Access);
         Checks.Check (Ratio < 0.01, "a run shrinks to almost nothing");
         Round_Trip (Log_Text (20_000), "log lines (many blocks)", Ratio => Ratio'Access);
         Checks.Check (Ratio < 0.15, "log lines shrink below 15%");
         Round_Trip (Random_Bytes (300_000), "random bytes (stored blocks)", Ratio => Ratio'Access);
         Checks.Check (Ratio < 1.01, "random bytes grow by under 1%");
         Round_Trip (Random_Bytes (200_000, Alphabet => 4), "four letters: short matches everywhere");
         Round_Trip (RANDOM & RANDOM, "a repeat past the window");
         Round_Trip (RANDOM (1..32_767) & RANDOM (1..300), "a match at the window's far edge");
         Round_Trip (RANDOM (1..1000) & (1..70_000 => 'x') & RANDOM (1..1000), "mixed, a long stored stretch");
         Round_Trip (Log_Text (100), "padded", Padding => 32);
         declare
            INPUT  : constant Str := Random_Bytes (10_000);
            Output : Str (1..9_000);
            Last   : Natural;
            Fits   : Boolean;
         begin
            Gzip.Compress (WORK.all, INPUT, Output, Last, Fits);
            Checks.Check (not Fits and then Last = 0, "gzip: what does not fit says so");
         end;
         end;

end;
