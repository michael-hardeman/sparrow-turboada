-- What Sparrow asks of the operating system beyond sockets and events, through the C library: environment
-- variables, files by path, clocks, the processor count, and leaving the process. Every subprogram here may be
-- called from any task. A failed file operation raises Use_Error unless its profile returns a status.
package Sparrow.OS is

  Use_Error : exception;

  -----------------
  -- Environment --
  -----------------

  function Has_Variable    (Name : Str)                    return Boolean;
  function Variable        (Name : Str; Default : Str := "") return Str;
  function Processor_Count                                 return Positive;
  function Error_Message   (Code : Integer)                return Str;

  procedure Write_Error (Item : Str);    -- Straight to standard error, unbuffered
  procedure Quit        (Code : Integer); -- Ends the process at once

  -----------
  -- Files --
  -----------

  function Exists       (Path : Str)            return Boolean;
  function Is_Directory (Path : Str)            return Boolean;
  function Size         (Path : Str)            return Long; -- Use_Error when missing
  function Modified     (Path : Str)            return Long; -- Unix seconds; Use_Error when missing
  function Compose      (Directory, Name : Str) return Str;
  function Rename       (From, To : Str)        return Boolean;           -- False across file systems too

  procedure Delete_File (Path : Str);
  procedure Copy_File   (From, To : Str);

  ------------
  -- Clocks --
  ------------

  function Monotonic        return Duration;          -- Seconds from an arbitrary start, never going back
  function Unix_Nanoseconds return Long; -- The wall clock
  function Unix_Seconds     return Long;

  --------------
  -- Counters --
  --------------

  -- A word that tasks add to without a lock
  type Atomic_Count is new Long;
  for Atomic_Count'Size use 64;

  function  Fetch_Add (Item : access Atomic_Count; Amount : Long) return Long;
  procedure Add       (Item : access Atomic_Count; Amount : Long);
  procedure Store     (Item : access Atomic_Count; Val : Long);
  function  Load      (Item : access Atomic_Count) return Long;

end;
