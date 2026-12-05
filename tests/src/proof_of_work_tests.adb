with Checks;                 use Checks;
with Sparrow;                use Sparrow;
with Sparrow.Crypto;
with Sparrow.Proof_Of_Work;  use Sparrow.Proof_Of_Work;

procedure Proof_Of_Work_Tests is
   SECRET : constant Key := To_Key ("test secret");

   -- What the browser does: count up until the hash has enough zero bits.
   function Solve (Challenge : Str; Bits : Natural) return Str is
      begin
         for Nonce in Long range 0..Long'Last loop
            declare
               SOLUTION : constant Str := Challenge & "." & Image (Nonce);
            begin
               if Leading_Zero_Bits (Crypto.Hash (Crypto.Sha256, SOLUTION)) >= Bits then
                  return SOLUTION;
               end if;
            end;
         end loop;
         return "";
      end;

   begin
      Check (Leading_Zero_Bits ((1..32 => Char'Val (0))) = 256, "all zero digest");
      Check (Leading_Zero_Bits (Char'Val (0) & Char'Val (16#10#)) = 11, "zero byte then 0x10");
      Check (Leading_Zero_Bits ((1 => Char'Val (16#80#))) = 0, "high bit set");

      declare
         CHALLENGE : constant Str := Proof_Of_Work.Challenge (SECRET, 12, Now => 1000, Lifetime => 60);
         SOLUTION  : constant Str := Solve (CHALLENGE, 12);
         Tampered  : Str          := SOLUTION;
      begin
         Check (CHALLENGE (CHALLENGE'First..CHALLENGE'First + 7) = "pow1.12.", "challenge format");
         Check (not Verify (SECRET, SOLUTION, 1060), "expired");
         Check (not Verify (To_Key ("other"), SOLUTION, 1010), "wrong key");
         Check (not Verify (SECRET, SOLUTION, 1010, Minimum => 13), "below the minimum");
         Tampered (Tampered'First + 5) := '2';   -- difficulty 12 -> 22, signature no longer matches
         Check (not Verify (SECRET, Tampered, 1010), "tampered difficulty");
         Check (not Verify (SECRET, CHALLENGE & ".", 1010), "empty nonce");
         Check (not Verify (SECRET, CHALLENGE & ".1x", 1010), "nonce not digits");
         Check (not Verify (SECRET, CHALLENGE, 1010), "no nonce");
         Check (not Verify (SECRET, "", 1010), "empty");
         Check (not Verify (SECRET, SOLUTION & ".1", 1010), "extra field");
         Check (Verify (SECRET, SOLUTION, 1010, Minimum => 12), "solved");
         Check (not Verify (SECRET, SOLUTION, 1011), "replay refused");
      end;

      declare
         CHALLENGE : constant Str := Proof_Of_Work.Challenge (SECRET, 20, Now => 1000, Lifetime => 60);
         Unsolved  : Natural      := 0;
      begin
         -- A random nonce almost never has 20 zero bits.
         for Nonce in 0..99 loop
            if not Verify (SECRET, CHALLENGE & "." & Image (Nonce), 1010) then Unsolved := Unsolved + 1; end if;
         end loop;
         Check (Unsolved >= 99, "unsolved nonces refused");
      end;

      Finish ("Proof_Of_Work");
   end;
