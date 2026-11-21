with Interfaces.C;
with Sparrow.Base64;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with System;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Crypto.Random is

   use Interfaces.C;   --  here, not in the context clause, which this compiler lets leak to clients

   function RAND_bytes (Into : System.Address; Count : int) return int
      with Import, Convention => C, External_Name => "RAND_bytes";

   procedure Fill (Into : in out Str) is
      Chunk : constant := 2 ** 20;
      First : Integer := Into'First;
   begin
      Into := (others => Sparrow.NUL);
      while First <= Into'Last loop
         declare
            Count : constant Natural := Natural'Min (Chunk, Into'Last - First + 1);
         begin
            if RAND_bytes (Into (First)'Address, int (Count)) /= 1 then
               Fail ("RAND_bytes");
            end if;
            exit when Into'Last - First < Chunk;
            First := First + Count;
         end;
      end loop;
   end Fill;

   procedure Token (Byte_Count : Positive; Into : in out Str; Last : in out Natural) is
      Bytes : Str (1 .. Byte_Count);
   begin
      Fill (Bytes);
      Into := (others => ' ');
      declare
         Text : constant Str := Base64.Encode (Bytes, Base64.Url_Safe);
      begin
         Last := 0;
         for Symbol of Text loop
            exit when Symbol = '=';
            Last        := Last + 1;
            Into (Last) := Symbol;
         end loop;
      end;
   end Token;

end Sparrow.Crypto.Random;
