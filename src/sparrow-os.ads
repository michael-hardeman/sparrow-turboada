-- What Sparrow asks of the operating system beyond sockets and events, through the C library: environment
-- variables, files by path, clocks, the processor count, and leaving the process. Every subprogram here may be
-- called from any task. A failed file operation raises Use_Error unless its profile returns a status.
with System;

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
  function Is_File      (Path : Str)            return Boolean;           -- A regular file
  function Size         (Path : Str)            return Long; -- Use_Error when missing
  function Modified     (Path : Str)            return Long; -- Unix seconds; Use_Error when missing
  function Compose      (Directory, Name : Str) return Str;
  function Rename       (From, To : Str)        return Boolean;           -- False across file systems too

  procedure Delete_File (Path : Str);
  procedure Create_Path (Path : Str); -- Each missing directory of it; nothing when it exists

  -- The names of the regular files in Directory, each followed by a NUL, in no order
  function File_Names (Directory : Str) return Str;

  -- Up to Count bytes of Path from byte Offset into Into: how many were read, fewer only at the file's end
  function Read_Part (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Natural;
  procedure Copy_File   (From, To : Str);

  -- A file open for writing, from Create_File (which empties or makes it) until Close_File
  type File_Handle is private;

  No_File : constant File_Handle;

  function  Create_File (Path : Str)                            return File_Handle;
  function  Is_Open     (Handle : File_Handle)                  return Boolean;
  procedure Write_File  (Handle : File_Handle; Data : Str);
  procedure Close_File  (Handle : in out File_Handle); -- Nothing for No_File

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

private

  type File_Handle is record
      Descriptor : Integer := -1;
    end record;

  No_File : constant File_Handle := (Descriptor => -1);

end;
