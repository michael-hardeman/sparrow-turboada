with Interfaces;      use Interfaces;
with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Deflate;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Compression.Pool is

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
