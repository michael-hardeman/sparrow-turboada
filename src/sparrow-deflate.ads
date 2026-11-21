with Interfaces; use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Deflate is

  type State is limited private;

  procedure Compress (Work : in out State; Input : Str; Output : in out Str; Last : in out Natural; Fits : in out Boolean);

private

  WINDOW_SIZE   : constant := 32_768;
  HASH_BITS     : constant := 15;
  BLOCK_SYMBOLS : constant := 16_384;

  type Hash_Index   is mod 2 ** HASH_BITS;
  type Window_Index is mod WINDOW_SIZE;
  type Head_Table   is array (Hash_Index) of Unsigned_32;
  type Chain_Table  is array (Window_Index) of Unsigned_16;

  subtype Symbol_Index is Positive range 1..BLOCK_SYMBOLS;

  type Symbol_Table is array (Symbol_Index) of Unsigned_16;

  type State is limited record
      Head    : Head_Table   := (others => 0);
      Chain   : Chain_Table  := (others => 0);
      Lengths : Symbol_Table := (others => 0);
      Values  : Symbol_Table := (others => 0);
    end record;

end;
