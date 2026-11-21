with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;   use Sparrow.Times;

package Sparrow.IO.Process is

  ------------
  -- Clocks --
  ------------

  procedure Read_Clock     (Now : in out Unix_Seconds);
  procedure Read_Clock     (Now : in out Unix_Microseconds);
  procedure Read_Monotonic (Now : in out Milliseconds);
  procedure Sleep          (Time : Milliseconds);

  -------------
  -- Startup --
  -------------

  subtype Environment_Text is Str;

  function Environment     (Name : Str)                return Environment_Text;
  function Environment     (Name : Str; Default : Str) return Environment_Text;
  function Processor_Count                             return Positive;

  procedure Prepare_Networking     (Ready : in out Boolean);
  procedure Raise_Descriptor_Limit (Limit : in out Natural);

  ---------
  -- Log --
  ---------

  procedure Log         (Message : Str);
  procedure Write_Error (Data : Str);
  procedure Stop        (Code : Integer);

end;
