with Unchecked_Conversion;
with Interfaces.C;
with Interfaces.C.Strings;
with System;
with Sparrow.Strings;      use Sparrow.Strings;

package body Sparrow.OS is

  use Interfaces.C;
  use type System.Address;

  STAT_SIZE          : constant := 256;
  STAT_MODE_OFFSET   : constant := 24;
  STAT_SIZE_OFFSET   : constant := 48;
  STAT_MTIME_OFFSET  : constant := 88;
  MODE_DIRECTORY     : constant := 4;
  MODE_FILE          : constant := 8;
  DIRENT_TYPE_OFFSET : constant := 18;
  DIRENT_NAME_OFFSET : constant := 19;
  TYPE_UNKNOWN       : constant := 0;
  TYPE_FILE          : constant := 8;
  CLOCK_REALTIME     : constant := 0;
  CLOCK_MONOTONIC    : constant := 1;
  NPROCESSORS_ONLN   : constant := 84;
  O_RDONLY           : constant := 0;
  O_WRONLY_CREAT     : constant := 8#1101#;
  STANDARD_ERROR     : constant := 2;
  CHUNK_SIZE         : constant := 65_536;

  type Byte_Array is array (0..STAT_SIZE - 1) of Interfaces.C.unsigned_char;

  type Timespec is record
      Seconds     : long := 0;
      Nanoseconds : long := 0;
    end record;
  pragma Convention (C, Timespec);

  function C_Getenv        (Name : System.Address)                                         return Interfaces.C.Strings.chars_ptr;
  function C_Strerror      (Code : int)                                                    return Interfaces.C.Strings.chars_ptr;
  function C_Sysconf       (Name : int)                                                    return long;
  function C_Write         (File : int; Data : System.Address; Count : size_t)             return long;
  function C_Read          (File : int; Data : System.Address; Count : size_t)             return long;
  function C_Open          (Path : System.Address; Flags : int; Mode : int)                return int;
  function C_Close         (File : int)                                                    return int;
  function C_Stat          (Path : System.Address; Into : System.Address)                  return int;
  function C_Unlink        (Path : System.Address)                                         return int;
  function C_Mkdir         (Path : System.Address; Mode : int)                             return int;
  function C_Pread         (File : int; Data : System.Address; Count : size_t; Offset : long) return long;
  function C_Rename        (From, To : System.Address)                                     return int;
  function C_Opendir       (Path : System.Address)                                         return System.Address;
  function C_Readdir       (Directory : System.Address)                                    return System.Address;
  function C_Closedir      (Directory : System.Address)                                    return int;
  function C_Clock_Gettime (Clock : int; Into : access Timespec)                           return int;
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

  function To_Address is new Unchecked_Conversion (Long, System.Address);
  function To_Long    is new Unchecked_Conversion (System.Address, Long);

  function Terminated (Item : Str)                            return Str            is (Item & Sparrow.NUL);
  function Offset     (Item : System.Address; By : Long)      return System.Address is (To_Address (To_Long (Item) + By));
  function Is_Null    (Item : Interfaces.C.Strings.chars_ptr) return Boolean        is
    (Interfaces.C.Strings."=" (Item, Interfaces.C.Strings.Null_Ptr));
  function Text_Of    (Item : Interfaces.C.Strings.chars_ptr) return Str            is
    (if Is_Null (Item) then "" else To_Str (Interfaces.C.Strings.Value (Item)));

  procedure Close (File : int) is STATUS : constant int := C_Close (File); begin null; end;

  -----------------
  -- Environment --
  -----------------

  function Lookup (Name : Str) return Interfaces.C.Strings.chars_ptr is
    C_Name : aliased constant Str := Terminated (Name);
    begin
      return C_Getenv (C_Name'Address);
    end;

  function Has_Variable    (Name : Str)                      return Boolean  is (not Is_Null (Lookup (Name)));
  function Variable        (Name : Str; Default : Str := "") return Str      is
    (declare
       FOUND : constant Interfaces.C.Strings.chars_ptr := Lookup (Name);
     begin
       (if Is_Null (FOUND) then Default else Text_Of (FOUND)));
  function Processor_Count                                   return Positive is
    (Positive (long'Max (1, C_Sysconf (NPROCESSORS_ONLN))));
  function Error_Message   (Code : Integer)                  return Str      is (Text_Of (C_Strerror (int (Code))));

  procedure Write_All (File : int; Item : Str) is
    Done : Natural := 0;
    Sent : long;
    begin
      while Done < Item'Length loop
        Sent := C_Write (File, Item (Item'First + Done)'Address, size_t (Item'Length - Done));
        if Sent <= 0 then raise Use_Error; end if;
        Done := Done + Natural (Sent);
      end loop;
    end;

  procedure Write_Error (Item : Str)     is begin Write_All (STANDARD_ERROR, Item); exception when Use_Error => null; end;
  procedure Quit        (Code : Integer) is begin C_Exit (int (Code)); end;

  ---------------
  -- Stat_Info --
  ---------------

  type Stat_Info is record
      Found    : Boolean := False;
      Mode     : Long    := 0;
      Size     : Long    := 0;
      Modified : Long    := 0;
    end record;

  function Word_At (Data : Byte_Array; Offset, Width : Natural) return Long is
    (if Width = 0 then 0 else Word_At (Data, Offset + 1, Width - 1) * 256 + Long (Data (Offset)));

  function Stat (Path : Str) return Stat_Info is
    C_Path : aliased constant Str := Terminated (Path);
    Data   : aliased Byte_Array;
    begin
      if C_Stat (C_Path'Address, Data'Address) /= 0 then return (others => <>); end if;
      return (Found    => True,
              Mode     => Word_At (Data, STAT_MODE_OFFSET, 4) / 8#10000# mod 16,
              Size     => Word_At (Data, STAT_SIZE_OFFSET, 8),
              Modified => Word_At (Data, STAT_MTIME_OFFSET, 8));
    end;

  function Found (Path : Str) return Stat_Info is
    (declare INFO : constant Stat_Info := Stat (Path); begin (if INFO.Found then INFO else raise Use_Error));

  -----------
  -- Files --
  -----------

  function Exists       (Path : Str) return Boolean is (Stat (Path).Found);
  function Is_Directory (Path : Str) return Boolean is (Stat (Path).Mode = MODE_DIRECTORY);
  function Is_File      (Path : Str) return Boolean is (Stat (Path).Mode = MODE_FILE);
  function Size         (Path : Str) return Long    is (Found (Path).Size);
  function Modified     (Path : Str) return Long    is (Found (Path).Modified);

  function Compose (Directory, Name : Str) return Str is
    (if    Directory'Length = 0                then Name
     elsif Directory (Directory'Last) = '/'   then Directory & Name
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

  procedure Make_Directory (Path : Str) is
    C_Path : aliased constant Str := Terminated (Path);
    begin
      if not Is_Directory (Path) and then C_Mkdir (C_Path'Address, 8#755#) /= 0 and then not Is_Directory (Path) then
        raise Use_Error;
      end if;
    end;

  procedure Create_Path (Path : Str) is
    begin
      for Last in Path'Range loop
        if    Last = Path'Last and Path (Last) /= '/'   then Make_Directory (Path);
        elsif Path (Last) = '/' and Last > Path'First then Make_Directory (Path (Path'First..Last - 1));
        end if;
      end loop;
    end;

  function File_Names (Directory : Str) return Str is
    C_Path : aliased constant Str := Terminated (Directory);
    HANDLE : constant System.Address := C_Opendir (C_Path'Address);
    Found  : System.Address;
    Result : Str_Unbound;
    begin
      if HANDLE = System.Null_Address then raise Use_Error; end if;
      loop
        Found := C_Readdir (HANDLE);
        exit when Found = System.Null_Address;
        declare
          KIND : constant Natural := Char'Pos (From_C (Offset (Found, DIRENT_TYPE_OFFSET), 1) (1));
          NAME : constant Str     := From_C (Offset (Found, DIRENT_NAME_OFFSET));
        begin
          if KIND = TYPE_FILE or else (KIND = TYPE_UNKNOWN and then Is_File (Compose (Directory, NAME))) then
            Append (Result, NAME & Sparrow.NUL);
          end if;
        end;
      end loop;
      if C_Closedir (HANDLE) /= 0 then null; end if;
      return To_Str (Result);
    end;

  function Open (Path : Str; Flags, Mode : int) return int is
    C_Path : aliased constant Str := Terminated (Path);
    FILE   : constant int := C_Open (C_Path'Address, Flags, Mode);
    begin
      if FILE < 0 then raise Use_Error; end if;
      return FILE;
    end;

  function Read_Part (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Natural is
    FILE : constant int := Open (Path, O_RDONLY, 0);
    Done : Natural := 0;
    Got  : long;
    begin
      while Done < Count loop
        Got := C_Pread (FILE, Sparrow.OS.Offset (Into, Long (Done)), size_t (Count - Done), long (Offset) + long (Done));
        exit when Got = 0;
        if Got < 0 then Close (FILE); raise Use_Error; end if;
        Done := Done + Natural (Got);
      end loop;
      Close (FILE);
      return Done;
    end;

  procedure Copy_File (From, To : Str) is
    SOURCE : constant int := Open (From, O_RDONLY, 0);
    Target : int := -1;
    Chunk  : Str (1..CHUNK_SIZE);
    Got    : long := 0;
    begin
      begin
        Target := Open (To, O_WRONLY_CREAT, 8#644#);
        loop
          Got := C_Read (SOURCE, Chunk'Address, Chunk'Length);
          exit when Got <= 0;
          Write_All (Target, Chunk (1..Natural (Got)));
        end loop;
      exception when Use_Error =>
        Close (SOURCE);
        if Target >= 0 then Close (Target); end if;
        raise;
      end;
      Close (SOURCE);
      if C_Close (Target) /= 0 or Got < 0 then raise Use_Error; end if;
    end;

  -----------------
  -- File_Handle --
  -----------------

  function Create_File (Path : Str)           return File_Handle is
    ((Descriptor => Integer (Open (Path, O_WRONLY_CREAT, 8#644#))));
  function Is_Open     (Handle : File_Handle) return Boolean     is (Handle.Descriptor >= 0);

  procedure Write_File (Handle : File_Handle; Data : Str) is begin Write_All (int (Handle.Descriptor), Data); end;

  procedure Close_File (Handle : in out File_Handle) is
    DESCRIPTOR : constant int := int (Handle.Descriptor);
    begin
      if DESCRIPTOR < 0 then return; end if;
      Handle := NO_FILE;
      if C_Close (DESCRIPTOR) /= 0 then raise Use_Error; end if;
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
    (declare
       TIME : constant Timespec := Now (CLOCK_MONOTONIC);
     begin
       Duration (TIME.Seconds) + Duration (TIME.Nanoseconds) / 1_000_000_000);

  function Unix_Nanoseconds return Long is
    (declare
       TIME : constant Timespec := Now (CLOCK_REALTIME);
     begin
       Long (TIME.Seconds) * 1_000_000_000 + Long (TIME.Nanoseconds));

  function Unix_Seconds return Long is (Long (Now (CLOCK_REALTIME).Seconds));

  ------------------
  -- Atomic_Count --
  ------------------

  protected Counter_Lock is
      procedure Add   (Item : access Atomic_Count; Amount : Long; Before : in out Long);
      procedure Store (Item : access Atomic_Count; Val : Long);
      function  Load  (Item : access Atomic_Count) return Long;
    end;

  protected body Counter_Lock is
      procedure Add   (Item : access Atomic_Count; Amount : Long; Before : in out Long) is
        begin
          Before   := Long (Item.all);
          Item.all := Item.all + Atomic_Count (Amount);
        end;
      procedure Store (Item : access Atomic_Count; Val : Long) is begin Item.all := Atomic_Count (Val); end;
      function  Load  (Item : access Atomic_Count) return Long is (Long (Item.all));
    end;

  function Fetch_Add (Item : access Atomic_Count; Amount : Long) return Long is
    Before : Long;
    begin
      Counter_Lock.Add (Item, Amount, Before);
      return Before;
    end;

  function Load (Item : access Atomic_Count) return Long is (Counter_Lock.Load (Item));

  procedure Add (Item : access Atomic_Count; Amount : Long) is
    Before : Long;
    begin
      Counter_Lock.Add (Item, Amount, Before);
    end;

  procedure Store (Item : access Atomic_Count; Val : Long) is begin Counter_Lock.Store (Item, Val); end;

end;
