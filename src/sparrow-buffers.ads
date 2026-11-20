--  Growable byte buffers: what requests are read into, what responses, JSON, templates and protocol messages
--  are written into. A Buffer is the one type every Sparrow crate agrees on, which is what lets the pieces be
--  swapped: anything that can append to a Buffer can produce a response body.
--
--  SPARK. Every operation keeps a buffer Valid (its length within its capacity), and appends are total: past
--  Max_Capacity a buffer stops growing and is marked Overflowed instead, so no caller has to prove how large
--  its output gets.

with Interfaces; use Interfaces;

package Sparrow.Buffers is

   type String_Access is access String;
   procedure Free (Text : in out String_Access);

   type String_List is array (Positive range <>) of String_Access;
   type String_List_Access is access String_List;
   procedure Free (List : in out String_List_Access);   --  the list and every string

   Max_Capacity : constant := 2 ** 30;

   type Buffer is record
      Data       : String_Access;
      Length     : Natural := 0;
      Overflowed : Boolean := False;   --  an append did not fit under Max_Capacity and was dropped
   end record;
   --  Data (1 .. Length) is the content; Data'Length is the capacity. A Buffer owns its Data: Free it, and do
   --  not copy it.

   function Valid (This : Buffer) return Boolean is
     (if This.Data = null then This.Length = 0
      else This.Data'First = 1 and then This.Data'Last <= Max_Capacity and then This.Length <= This.Data'Last);

   function Capacity (This : Buffer) return Natural is (if This.Data = null then 0 else This.Data'Last);

   function Content (This : Buffer) return String is (if This.Data = null then "" else This.Data (1 .. This.Length));

   procedure Allocate (Into : in out Buffer; Capacity : Positive);

   procedure Free (This : in out Buffer);

   procedure Clear (This : in out Buffer);

   --  Room for Extra more bytes after the content, unless that would pass Max_Capacity.
   procedure Reserve (This : in out Buffer; Extra : Natural);

   --  Count more bytes were written into the spare capacity (by a read from a socket).
   procedure Extend (This : in out Buffer; Count : Natural);

   --  Shorten the content to Length bytes.
   procedure Truncate (This : in out Buffer; Length : Natural);

   --  Remove the first Count bytes, keeping the rest.
   procedure Consume (This : in out Buffer; Count : Natural);

   --  Text, unless it does not fit under Max_Capacity: then nothing, and Overflowed.
   procedure Append (To : in out Buffer; Text : String);

   --  The same for text. It has a name of its own because a literal would fit either Append.
   procedure Append_Text (To : in out Buffer; Text : UTF8_String);

   procedure Append (To : in out Buffer; Byte : Character);

   --  Decimal digits.
   procedure Append_Integer (To : in out Buffer; Value : Long_Long_Integer);

   ---------------------------------------------------------------------------------------------------------------
   --  big-endian integers, for wire protocols. Exactly the bytes asked for, unless the buffer overflowed.

   procedure Append_Big_Endian (To : in out Buffer; Value : Unsigned_16);

   procedure Append_Big_Endian (To : in out Buffer; Value : Unsigned_32);

   procedure Append_Big_Endian (To : in out Buffer; Value : Unsigned_64);

   --  Replace the four bytes at Position (a length word written before the length was known).
   procedure Overwrite_Big_Endian (This : in out Buffer; Position : Positive; Value : Unsigned_32);

end Sparrow.Buffers;
