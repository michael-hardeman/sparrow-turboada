with Unchecked_Deallocation;
with Interfaces;
with Interfaces.C;
with Sparrow; use Sparrow;
with System;

package body Zlib is

   -- TODO: BUG-10: Interfaces.C is not use-visible here: the clause leaks into the units that with Zlib, where
   -- its long and char then clash with Sparrow's.
   subtype unsigned      is Interfaces.C.unsigned;
   subtype unsigned_long is Interfaces.C.unsigned_long;
   subtype int           is Interfaces.C.int;
   use type Interfaces.C.int, Interfaces.C.unsigned, Interfaces.C.unsigned_long;

   FINISH_FLUSH : constant := 4;
   STREAM_END   : constant := 1;

   function Zlib_Version return System.Address
      with Import, Convention => C, External_Name => "zlibVersion";
   function Compile_Flags return unsigned_long
      with Import, Convention => C, External_Name => "zlibCompileFlags";

   -- Inflate with z_stream laid out for a zlib whose uLong is Long_Word (C's long differs between systems:
   -- 32 bits on 64-bit Windows).
   generic
      type Long_Word is mod <>;
   function Inflate_With (Data : Str; Limit : Positive) return Str;

   function Inflate_With (Data : Str; Limit : Positive) return Str is
      type Inflate_Stream is record
         Next_In       : System.Address := System.Null_Address;
         Available_In  : unsigned       := 0;
         Total_In      : Long_Word      := 0;
         Next_Out      : System.Address := System.Null_Address;
         Available_Out : unsigned       := 0;
         Total_Out     : Long_Word      := 0;
         Message       : System.Address := System.Null_Address;
         State         : System.Address := System.Null_Address;
         Allocate      : System.Address := System.Null_Address;
         Release       : System.Address := System.Null_Address;
         Opaque        : System.Address := System.Null_Address;
         Data_Type     : int            := 0;
         Adler         : Long_Word      := 0;
         Reserved      : Long_Word      := 0;
      end record with Convention => C;

      function Inflate_Init (Stream : access Inflate_Stream; Window_Bits : int; Version : System.Address; Size : int)
         return int
         with Import, Convention => C, External_Name => "inflateInit2_";
      function Inflate (Stream : access Inflate_Stream; Flush : int) return int
         with Import, Convention => C, External_Name => "inflate";
      function Inflate_End (Stream : access Inflate_Stream) return int
         with Import, Convention => C, External_Name => "inflateEnd";

      type String_Access is access Str;
      procedure Free is new Unchecked_Deallocation (Str, String_Access);

      Stream : aliased Inflate_Stream;
      Output : String_Access := new Str (1..Limit);
      INPUT  : aliased constant Str := Data & ' ';   -- never empty, so it has an address
      Result : int;
      begin
         -- 31: gzip. Version and size are checked by inflateInit2_ against the library's own; the size is C's
         -- sizeof, trailing padding included, which 'Size leaves out.
         Result := Inflate_Init (Stream'Access, 31, Zlib_Version, int (Inflate_Stream'Size / 8));
         if Result /= 0 then
            Free (Output);
            raise Not_Gzip with "inflateInit2 failed:" & Result'Image & " (z_stream of"
                          & int'Image (Inflate_Stream'Size / 8) & " bytes)";
         end if;
         Stream.Next_In       := INPUT (INPUT'First)'Address;
         Stream.Available_In  := unsigned (Data'Length);
         Stream.Next_Out      := Output (1)'Address;
         Stream.Available_Out := unsigned (Limit);
         Result               := Inflate (Stream'Access, FINISH_FLUSH);
         declare
            PRODUCED : constant Natural  := Limit - Natural (Stream.Available_Out);
            LEFT     : constant unsigned := Stream.Available_In;
         begin
            Result := (if Inflate_End (Stream'Access) = 0 then Result else -99);
            if Result /= STREAM_END or else LEFT /= 0 then
               Free (Output);
               raise Not_Gzip with (if LEFT /= 0 and then Result = STREAM_END then "bytes after the gzip member"
                             else "inflate returned" & Result'Image);
            end if;
            return Copy : constant Str := Output (1..PRODUCED) do
               Free (Output);
            end return;
         end;
      end;

   function Inflate_32 is new Inflate_With (Interfaces.Unsigned_32);
   function Inflate_64 is new Inflate_With (Interfaces.Unsigned_64);

   function Inflated (Data : Str; Limit : Positive := 64_000_000) return Str is
      -- zlibCompileFlags, bits 2 and 3: the size of uLong (1: 32 bits, 2: 64 bits).
      LONG_SIZE : constant unsigned_long := (Compile_Flags / 4) mod 4;
      begin
         return (if LONG_SIZE = 1 then Inflate_32 (Data, Limit) else Inflate_64 (Data, Limit));
      end;

end;
