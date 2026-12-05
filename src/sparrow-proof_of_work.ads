with Sparrow.Crypto;
with Sparrow.Http;

package Sparrow.Proof_Of_Work is

   -- A captcha without a third party: the server hands out a signed challenge, the browser searches for a nonce, and
   -- the server checks the answer with one hash. Nothing is stored until a challenge is solved.
   --
   --   challenge: "pow1.<difficulty>.<expires>.<random hex>.<signature hex>"
   --   solution:  challenge & "." & nonce, where nonce is decimal digits and the SHA-256 of the whole solution
   --              begins with <difficulty> zero bits
   --
   -- Each solution is accepted once: its random part is spent in a token bucket store, in memory by default or in
   -- Valkey (Sparrow.Valkey.Buckets) when several processes share the work. Difficulty 18 takes a browser about a
   -- second; every bit more doubles it.

   MAX_DIFFICULTY : constant := 32;
   MAX_LIFETIME   : constant := 3_600;
   MAX_SOLUTION   : constant := 256;

   subtype Difficulty_Bits is Natural range 0..MAX_DIFFICULTY;
   subtype Lifetime_Seconds is Unix_Seconds range 1..MAX_LIFETIME;

   type Key is private;

   function To_Key (Secret : Str; Spent : Http.Bucket_Store_Access := null) return Key;

   function Challenge (Using : Key; Difficulty : Difficulty_Bits; Now : Unix_Seconds; Lifetime : Lifetime_Seconds) return Str;

   -- True when Solution answers an unexpired challenge of Using with at least Minimum bits, the first time only.
   function Verify (Using : Key; Solution : Str; Now : Unix_Seconds; Minimum : Difficulty_Bits := 0) return Boolean;

   -- The leading zero bits of Digest, for tests and for clients written in Ada.
   function Leading_Zero_Bits (Digest : Str) return Natural;

private

   type Key is record
         Mac   : Crypto.Hmac_Key;
         Spent : Http.Bucket_Store_Access;
      end record;

end Sparrow.Proof_Of_Work;
