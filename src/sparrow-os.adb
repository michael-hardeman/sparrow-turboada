with Unchecked_Conversion;
with Interfaces.C;
with Interfaces.C.Strings;
with System;
with Sparrow.Strings;      use Sparrow.Strings;

package body Sparrow.OS is

  use Interfaces.C;

  -- Linux on 64 bits: struct stat and struct timespec
  STAT_SIZE         : constant := 256;
  STAT_MODE_OFFSET  : constant := 24;
  STAT_SIZE_OFFSET  : constant := 48;
  STAT_MTIME_OFFSET : constant := 88;
  MODE_DIRECTORY    : constant := 4; -- S_IFDIR within S_IFMT
  MODE_FILE         : constant := 8; -- S_IFREG
  CLOCK_REALTIME    : constant := 0;
  CLOCK_MONOTONIC   : constant := 1;
  NPROCESSORS_ONLN  : constant := 84;
  O_RDONLY          : constant := 0;
  O_WRONLY_CREAT    : constant := 8#1101#; -- O_WRONLY | O_CREAT | O_TRUNC

  type Byte_Array is array (0..STAT_SIZE - 1) of Interfaces.C.unsigned_char;

  type Timespec is record
      Seconds     : long := 0;
      Nanoseconds : long := 0;
    end record;
  pragma Convention (C, Timespec);

  function C_Getenv        (Name : System.Address) return Interfaces.C.Strings.chars_ptr;
  function C_Strerror      (Code : int) return Interfaces.C.Strings.chars_ptr;
  function C_Sysconf       (Name : int) return long;
  function C_Write         (File : int; Data : System.Address; Count : size_t) return long;
  function C_Read          (File : int; Data : System.Address; Count : size_t) return long;
  function C_Open          (Path : System.Address; Flags : int; Mode : int) return int;
  function C_Close         (File : int) return int;
  function C_Stat          (Path : System.Address; Into : System.Address) return int;
  function C_Unlink        (Path : System.Address) return int;
  function C_Mkdir         (Path : System.Address; Mode : int) return int;
  function C_Pread         (File : int; Data : System.Address; Count : size_t; Offset : long) return long;
  function C_Rename        (From, To : System.Address) return int;
  function C_Opendir       (Path : System.Address) return System.Address;
  function C_Readdir       (Directory : System.Address) return System.Address;
  function C_Closedir      (Directory : System.Address) return int;
  function C_Clock_Gettime (Clock : int; Into : access Timespec) return int;
  procedure C_Exit         (Code : int);
  pragma Import (C, C_Getenv,        "getenv");
  pragma Import (C, C_Strerror,      "strerror");
  pragma Import (C, C_Sysconf,       "sysconf");
  pragma Import (C, C_Write,         "write");
  pragma Import (C, C_Read,          "read");
  pragma Import (C, C_Open,          "open");
  pragma Import (C, C_Close,         "close");
  pragma Import (C, C_Stat,          "stat");
  pragma Import (C, C_Unlink,        "unlink");
  pragma Import (C, C_Mkdir,         "mkdir");
  pragma Import (C, C_Pread,         "pread");
  pragma Import (C, C_Rename,        "rename");
  pragma Import (C, C_Opendir,       "opendir");
  pragma Import (C, C_Readdir,       "readdir");
  pragma Import (C, C_Closedir,      "closedir");
  pragma Import (C, C_Clock_Gettime, "clock_gettime");
  pragma Import (C, C_Exit,          "_exit");

  -- A path or name as C takes it: the bytes and a NUL
  function Terminated (Item : Str) return Str is (Item & Sparrow.NUL);

  function Text_Of (Item : Interfaces.C.Strings.chars_ptr) return Str is
    (if Interfaces.C.Strings."=" (Item, Interfaces.C.Strings.Null_Ptr) then ""
     else To_Str (Interfaces.C.Strings.Value (Item)));

  ------------------
  -- Has_Variable --
  ------------------

  function Has_Variable (Name : Str) return Boolean is
    C_Name : aliased constant Str := Terminated (Name);
    begin
      return Interfaces.C.Strings."/=" (C_Getenv (C_Name'Address), Interfaces.C.Strings.Null_Ptr);
    end;

  --------------
  -- Variable --
  --------------

  function Variable (Name : Str; Default : Str := "") return Str is
    C_Name : aliased constant Str := Terminated (Name);
    Found  : constant Interfaces.C.Strings.chars_ptr := C_Getenv (C_Name'Address);
    begin
      return (if Interfaces.C.Strings."=" (Found, Interfaces.C.Strings.Null_Ptr) then Default else Text_Of (Found));
    end;

  function Processor_Count               return Positive is (Positive (long'Max (1, C_Sysconf (NPROCESSORS_ONLN))));
  function Error_Message (Code : Integer) return Str     is (Text_Of (C_Strerror (int (Code))));

  -----------------
  -- Write_Error --
  -----------------

  procedure Write_Error (Item : Str) is
    Written : long;
    Done    : Natural := 0;
    begin
      while Done < Item'Length loop
        Written := C_Write (2, Item (Item'First + Done)'Address, size_t (Item'Length - Done));
        exit when Written <= 0;
        Done := Done + Natural (Written);
      end loop;
    end;

  procedure Quit (Code : Integer) is begin C_Exit (int (Code)); end;

  -----------
  -- Stats --
  -----------

  function Stat_Of (Path : Str; Into : access Byte_Array) return Boolean is
    C_Path : aliased constant Str := Terminated (Path);
    begin
      return C_Stat (C_Path'Address, Into.all'Address) = 0;
    end;

  function Word_At (Data : Byte_Array; Offset, Width : Natural) return Long is
    Result : Long := 0;
    begin
      for I in reverse Offset..Offset + Width - 1 loop
        Result := Result * 256 + Long (Data (I));
      end loop;
      return Result;
    end;

  function Exists (Path : Str) return Boolean is
    Data : aliased Byte_Array;
    begin
      return Stat_Of (Path, Data'Access);
    end;

  function Is_Directory (Path : Str) return Boolean is
    Data : aliased Byte_Array;
    begin
      return Stat_Of (Path, Data'Access) and then Word_At (Data, STAT_MODE_OFFSET, 4) / 8#10000# mod 16 = MODE_DIRECTORY;
    end;

  function Is_File (Path : Str) return Boolean is
    Data : aliased Byte_Array;
    begin
      return Stat_Of (Path, Data'Access) and then Word_At (Data, STAT_MODE_OFFSET, 4) / 8#10000# mod 16 = MODE_FILE;
    end;

  function Size (Path : Str) return Long is
    Data : aliased Byte_Array;
    begin
      if not Stat_Of (Path, Data'Access) then raise Use_Error; end if;
      return Word_At (Data, STAT_SIZE_OFFSET, 8);
    end;

  function Modified (Path : Str) return Long is
    Data : aliased Byte_Array;
    begin
      if not Stat_Of (Path, Data'Access) then raise Use_Error; end if;
      return Word_At (Data, STAT_MTIME_OFFSET, 8);
    end;

  function Compose (Directory, Name : Str) return Str is
    (if Directory'Length = 0 then Name
     elsif Directory (Directory'Last) = '/' then Directory & Name
     else Directory & '/' & Name);

  function Rename (From, To : Str) return Boolean is
    C_From : aliased constant Str := Terminated (From);
    C_To   : aliased constant Str := Terminated (To);
    begin
      return C_Rename (C_From'Address, C_To'Address) = 0;
    end;

  procedure Delete_File (Path : Str) is
    C_Path : aliased constant Str := Terminated (Path);
    begin
      if C_Unlink (C_Path'Address) /= 0 then raise Use_Error; end if;
    end;

  -----------------
  -- Create_Path --
  -----------------

  procedure Create_Path (Path : Str) is
    Status : int;
    begin
      for Last in Path'Range loop
        if (Path (Last) = '/' and Last > Path'First) or Last = Path'Last then
          declare
            Part   : constant Str := Path (Path'First..(if Last = Path'Last and Path (Last) /= '/' then Last else Last - 1));
            C_Part : aliased constant Str := Terminated (Part);
          begin
            if not Is_Directory (Part) then
              Status := C_Mkdir (C_Part'Address, 8#755#);
              if Status /= 0 and not Is_Directory (Part) then raise Use_Error; end if;
            end if;
          end;
        end if;
      end loop;
    end;

  ----------------
  -- File_Names --
  ----------------

  -- Linux struct dirent: d_type at 18, d_name from 19
  DIRENT_TYPE_OFFSET : constant := 18;
  DIRENT_NAME_OFFSET : constant := 19;
  TYPE_UNKNOWN       : constant := 0;
  TYPE_FILE          : constant := 8;

  function File_Names (Directory : Str) return Str is
    use type System.Address;
    function To_Address is new Unchecked_Conversion (Long, System.Address);
    function To_Long    is new Unchecked_Conversion (System.Address, Long);
    C_Path  : aliased constant Str := Terminated (Directory);
    Handle  : constant System.Address := C_Opendir (C_Path'Address);
    Found   : System.Address;
    Result  : Str_Unbound;
    Status  : int;
    begin
      if Handle = System.Null_Address then raise Use_Error; end if;
      loop
        Found := C_Readdir (Handle);
        exit when Found = System.Null_Address;
        declare
          Kind : constant Str := From_C (To_Address (To_Long (Found) + DIRENT_TYPE_OFFSET), 1);
          Name : constant Str := From_C (To_Address (To_Long (Found) + DIRENT_NAME_OFFSET));
        begin
          if Char'Pos (Kind (1)) = TYPE_FILE
            or else (Char'Pos (Kind (1)) = TYPE_UNKNOWN and then Is_File (Compose (Directory, Name)))
          then
            Append (Result, Name & Sparrow.NUL);
          end if;
        end;
      end loop;
      Status := C_Closedir (Handle);
      return To_Str (Result);
    end;

  ---------------
  -- Read_Part --
  ---------------

  function Read_Part (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Natural is
    use type System.Address;
    function To_Address is new Unchecked_Conversion (Long, System.Address);
    function To_Long    is new Unchecked_Conversion (System.Address, Long);
    C_Path : aliased constant Str := Terminated (Path);
    File   : constant int := C_Open (C_Path'Address, O_RDONLY, 0);
    Done   : Natural := 0;
    Got    : long;
    Status : int;
    begin
      if File < 0 then raise Use_Error; end if;
      while Done < Count loop
        Got := C_Pread (File, To_Address (To_Long (Into) + Long (Done)), size_t (Count - Done), long (Offset) + long (Done));
        exit when Got = 0;
        if Got < 0 then
          Status := C_Close (File);
          raise Use_Error;
        end if;
        Done := Done + Natural (Got);
      end loop;
      Status := C_Close (File);
      return Done;
    end;

  ---------------
  -- Copy_File --
  ---------------

  procedure Copy_File (From, To : Str) is
    C_From : aliased constant Str := Terminated (From);
    C_To   : aliased constant Str := Terminated (To);
    Source : constant int := C_Open (C_From'Address, O_RDONLY, 0);
    Target : int;
    Chunk  : Str (1..65_536);
    Got    : long;
    Status : int;
    begin
      if Source < 0 then raise Use_Error; end if;
      Target := C_Open (C_To'Address, O_WRONLY_CREAT, 8#644#);
      if Target < 0 then
        Status := C_Close (Source);
        raise Use_Error;
      end if;
      loop
        Got := C_Read (Source, Chunk'Address, Chunk'Length);
        exit when Got <= 0;
        if C_Write (Target, Chunk'Address, size_t (Got)) /= Got then
          Status := C_Close (Source);
          Status := C_Close (Target);
          raise Use_Error;
        end if;
      end loop;
      Status := C_Close (Source);
      if C_Close (Target) /= 0 or Got < 0 then raise Use_Error; end if;
    end;

  -----------------
  -- File_Handle --
  -----------------

  function Create_File (Path : Str) return File_Handle is
    C_Path : aliased constant Str := Terminated (Path);
    File   : constant int := C_Open (C_Path'Address, O_WRONLY_CREAT, 8#644#);
    begin
      if File < 0 then raise Use_Error; end if;
      return (Descriptor => Integer (File));
    end;

  function Is_Open (Handle : File_Handle) return Boolean is (Handle.Descriptor >= 0);

  procedure Write_File (Handle : File_Handle; Data : Str) is
    Done : Natural := 0;
    Sent : long;
    begin
      while Done < Data'Length loop
        Sent := C_Write (int (Handle.Descriptor), Data (Data'First + Done)'Address, size_t (Data'Length - Done));
        if Sent <= 0 then raise Use_Error; end if;
        Done := Done + Natural (Sent);
      end loop;
    end;

  procedure Close_File (Handle : in out File_Handle) is
    Status : int;
    begin
      if Handle.Descriptor < 0 then return; end if;
      Status            := C_Close (int (Handle.Descriptor));
      Handle.Descriptor := -1;
      if Status /= 0 then raise Use_Error; end if;
    end;

  ------------
  -- Clocks --
  ------------

  function Now (Clock : int) return Timespec is
    Result : aliased Timespec;
    begin
      if C_Clock_Gettime (Clock, Result'Access) /= 0 then raise Program_Error; end if;
      return Result;
    end;

  function Monotonic return Duration is
    Time : constant Timespec := Now (CLOCK_MONOTONIC);
    begin
      return Duration (Time.Seconds) + Duration (Time.Nanoseconds) / 1_000_000_000;
    end;

  function Unix_Nanoseconds return Long is
    Time : constant Timespec := Now (CLOCK_REALTIME);
    begin
      return Long (Time.Seconds) * 1_000_000_000 + Long (Time.Nanoseconds);
    end;

  function Unix_Seconds return Long is (Long (Now (CLOCK_REALTIME).Seconds));

  --------------
  -- Counters --
  --------------

  protected Counter_Lock is
      procedure Add (Item : access Atomic_Count; Amount : Long; Before : in out Long);
      procedure Store (Item : access Atomic_Count; Val : Long);
      function  Load (Item : access Atomic_Count) return Long;
    end;

  protected body Counter_Lock is

      procedure Add (Item : access Atomic_Count; Amount : Long; Before : in out Long) is
        begin
          Before   := Long (Item.all);
          Item.all := Item.all + Atomic_Count (Amount);
        end;

      procedure Store (Item : access Atomic_Count; Val : Long) is
        begin
          Item.all := Atomic_Count (Val);
        end;

      function Load (Item : access Atomic_Count) return Long is (Long (Item.all));

    end;

  function Fetch_Add (Item : access Atomic_Count; Amount : Long) return Long is
    Before : Long;
    begin
      Counter_Lock.Add (Item, Amount, Before);
      return Before;
    end;

  procedure Add (Item : access Atomic_Count; Amount : Long) is
    Before : Long;
    begin
      Counter_Lock.Add (Item, Amount, Before);
    end;

  procedure Store (Item : access Atomic_Count; Val : Long) is begin Counter_Lock.Store (Item, Val); end;

  function Load (Item : access Atomic_Count) return Long is (Counter_Lock.Load (Item));

end;
