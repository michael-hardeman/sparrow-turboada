with Unchecked_Deallocation;
with Sparrow.Crypto.Random;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.Http.Compression.Pool is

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
      Crypto.Random.Fill (Bytes);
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

  function Xorshift (Seed : Unsigned_64) return Unsigned_64 is
    (declare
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
