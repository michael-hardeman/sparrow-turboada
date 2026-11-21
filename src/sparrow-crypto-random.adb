with Interfaces.C;
with System;
with Sparrow.Base64;
with Sparrow.Crypto.Libcrypto; use Sparrow.Crypto.Libcrypto;
with Sparrow.Strings;          use Sparrow.Strings;

package body Sparrow.Crypto.Random is

  use Interfaces.C;

  CHUNK : constant := 2 ** 20;

  function RAND_bytes (Into : System.Address; Count : int) return int with Import, Convention => C, External_Name => "RAND_bytes";

  ------------
  -- Random --
  ------------

  procedure Fill (Into : in out Str) is
    First : Integer := Into'First;
    begin
      Into := (others => Sparrow.NUL);
      while First <= Into'Last loop
        declare
          COUNT : constant Natural := Natural'Min (CHUNK, Into'Last - First + 1);
        begin
          if RAND_bytes (Into (First)'Address, int (COUNT)) /= 1 then Fail ("RAND_bytes"); end if;
          exit when Into'Last - First < CHUNK;
          First := First + COUNT;
        end;
      end loop;
    end;

  procedure Token (Byte_Count : Positive; Into : in out Str; Last : in out Natural) is
    Bytes : Str (1..Byte_Count);
    begin
      Fill (Bytes);
      declare
        TEXT : constant Str := Base64.Encode (Bytes, Base64.Url_Safe);
      begin
        Last                    := Into'First + TEXT'Length - 1;
        Into                    := (others => ' ');
        Into (Into'First..Last) := TEXT;
      end;
    end;

end;
