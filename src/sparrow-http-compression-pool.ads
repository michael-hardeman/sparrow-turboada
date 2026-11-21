--  The compressors of Sparrow.Http.Compression: one per task compressing at the moment, kept for reuse, since
--  each holds about 200 KiB of working memory and an output buffer. Shared between tasks, so not SPARK.
with Interfaces; use Interfaces;
with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Deflate;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Http.Compression.Pool is

   type Compressor is record
      Work   : Deflate.State;
      Output : Ptr_Str;     --  grown to the largest response compressed with it
      Seed   : Unsigned_64 := 0;  --  xorshift state for the padding, seeded from the system's random source
   end record;

   type Compressor_Access is access Compressor;

   --  One from the pool, or a new one when it is empty.
   procedure Take (Item : in out Compressor_Access);

   --  Back to the pool (or freed when the pool is full); Item is null after.
   procedure Give (Item : in out Compressor_Access);

   --  Freed, not kept: after a failure.
   procedure Discard (Item : in out Compressor_Access);

   --  1 to 32 bytes of padding for the next response.
   procedure Draw_Padding (Item : in out Compressor; Padding : in out Natural);

end Sparrow.Http.Compression.Pool;
