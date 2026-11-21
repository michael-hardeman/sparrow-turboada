with System;

package Sparrow.OS is

  Use_Error : exception;

  -----------------
  -- Environment --
  -----------------

  function Has_Variable    (Name : Str)                      return Boolean;
  function Variable        (Name : Str; Default : Str := "") return Str;
  function Processor_Count                                   return Positive;
  function Error_Message   (Code : Integer)                  return Str;

  procedure Write_Error (Item : Str);
  procedure Quit        (Code : Integer);

  -----------
  -- Files --
  -----------

  function Exists       (Path : Str)            return Boolean;
  function Is_Directory (Path : Str)            return Boolean;
  function Is_File      (Path : Str)            return Boolean;
  function Size         (Path : Str)            return Long;
  function Modified     (Path : Str)            return Long;
  function Compose      (Directory, Name : Str) return Str;
  function Rename       (From, To : Str)        return Boolean;
  function File_Names   (Directory : Str)       return Str;

  function Read_Part (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Natural;

  procedure Delete_File (Path : Str);
  procedure Create_Path (Path : Str);
  procedure Copy_File   (From, To : Str);

  -----------------
  -- File_Handle --
  -----------------

  type File_Handle is private;

  NO_FILE : constant File_Handle;

  function  Create_File (Path : Str)           return File_Handle;
  function  Is_Open     (Handle : File_Handle) return Boolean;
  procedure Write_File  (Handle : File_Handle; Data : Str);
  procedure Close_File  (Handle : in out File_Handle);

  ------------
  -- Clocks --
  ------------

  function Monotonic        return Duration;
  function Unix_Nanoseconds return Long;
  function Unix_Seconds     return Long;

  ------------------
  -- Atomic_Count --
  ------------------

  type Atomic_Count is new Long; for Atomic_Count'Size use 64;

  function  Fetch_Add (Item : access Atomic_Count; Amount : Long) return Long;
  procedure Add       (Item : access Atomic_Count; Amount : Long);
  procedure Store     (Item : access Atomic_Count; Val : Long);
  function  Load      (Item : access Atomic_Count) return Long;

private

  type File_Handle is record
      Descriptor : Integer := -1;
    end record;

  NO_FILE : constant File_Handle := (Descriptor => -1);

end;
