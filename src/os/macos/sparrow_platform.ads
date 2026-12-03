-- macOS (x86-64 or arm64): the numbers and layouts that src/os/posix/sparrow-io.adb is written against.
-- Internal to Sparrow; it is a library package of its own so that the root body may use it.
--
-- UNTESTED: written from the system's headers and type-checked, never run (no macOS machine was at hand).

with Interfaces.C; use Interfaces.C;
with System;

package Sparrow_Platform is

   -----------
   -- Errno --
   -----------

   type Int_Access is access all int with Convention => C;

   function Errno_Location return Int_Access with Import, Convention => C, External_Name => "__error";

   EPERM        : constant := 1;
   EINTR        : constant := 4;
   EAGAIN       : constant := 35;
   ENOMEM       : constant := 12;
   EACCES       : constant := 13;
   ENFILE       : constant := 23;
   EMFILE       : constant := 24;
   EPIPE        : constant := 32;
   EADDRINUSE   : constant := 48;
   ECONNABORTED : constant := 53;
   ECONNRESET   : constant := 54;
   ENOBUFS      : constant := 55;
   ENOTCONN     : constant := 57;
   ETIMEDOUT    : constant := 60;
   ECONNREFUSED : constant := 61;
   EINPROGRESS  : constant := 36;

   -------------
   -- Sockets --
   -------------

   O_NONBLOCK     : constant := 4;
   SOL_SOCKET     : constant := 16#FFFF#;
   SO_REUSEADDR   : constant := 16#0004#;
   SO_RCVTIMEO    : constant := 16#1006#;
   SO_SNDTIMEO    : constant := 16#1005#;
   SO_NOSIGPIPE   : constant := 16#1022#;
   SO_SHARE_PORT  : constant := 16#0200#;   -- SO_REUSEPORT, which does not balance: the reactors share one listener
   BALANCES_PORTS : constant Boolean := False;
   AF_INET6       : constant := 30;
   IPV6_V6ONLY    : constant := 27;

   -- A sockaddr starts with a length byte, then an 8-bit family.
   SOCKADDR_LENGTH_BYTE : constant Boolean := True;

   type Address_Info;
   type Address_Info_Access is access all Address_Info with Convention => C;
   type Address_Info is record
         Flags          : int            := 0;
         Family         : int            := 0;
         Socket_Type    : int            := 0;
         Protocol       : int            := 0;
         Address_Length : unsigned       := 0;
         Canonical_Name : System.Address := System.Null_Address;
         Address        : System.Address := System.Null_Address;
         Next           : Address_Info_Access;
      end record with Convention => C;

   -------------
   -- Process --
   -------------

   CLOCK_REALTIME       : constant := 0;
   CLOCK_MONOTONIC      : constant := 6;
   CLOCK_REALTIME_FAST  : constant := 0;
   CLOCK_MONOTONIC_FAST : constant := 6;
   RLIMIT_NOFILE        : constant := 8;
   MAX_DESCRIPTOR_LIMIT : constant := 10_240;   -- macOS refuses more than OPEN_MAX for the soft limit
   SC_NPROCESSORS_ONLN  : constant := 58;

   KEVENT_WORDS : constant := 4;   -- struct kevent, in 64-bit words

   -----------
   -- Files --
   -----------

   O_RDONLY        : constant := 0;
   O_WRONLY_CREATE : constant := 16#601#;   -- O_WRONLY | O_CREAT | O_TRUNC

   -- The one place each system's symbol names are written. These are arm64's;
   -- x86-64 needs "stat$INODE64", "opendir$INODE64" and "readdir$INODE64" for this layout.
   function C_Stat    (Path : System.Address; Into : System.Address) return int
      with Import, Convention => C, External_Name => "stat";
   function C_Opendir (Path : System.Address)                        return System.Address
      with Import, Convention => C, External_Name => "opendir";
   function C_Readdir (Directory : System.Address)                   return System.Address
      with Import, Convention => C, External_Name => "readdir";

   -- open and fcntl are variadic in C, and TurboAda has no C_Variadic_N convention to call them as such. x86-64 reads
   -- a variadic argument from the next argument register, as a fixed one, but arm64 reads it from the stack, where a
   -- fixed argument goes only past the eight argument registers. So the trailing argument is written to every
   -- remaining register and once more as a ninth argument, the first stack slot: each architecture finds it where
   -- its va_arg looks.
   function Variadic_Open  (Path : System.Address; Flags : int; R2, R3, R4, R5, R6, R7, Stacked : long) return int
      with Import, Convention => C, External_Name => "open";
   function Variadic_Fcntl (File : int; Command : int; R2, R3, R4, R5, R6, R7, Stacked : long)          return int
      with Import, Convention => C, External_Name => "fcntl";
   function C_Open  (Path : System.Address; Flags : int; Mode : int) return int
      is (Variadic_Open (Path, Flags, long (Mode), long (Mode), long (Mode), long (Mode), long (Mode), long (Mode),
                         long (Mode)));
   function C_Fcntl (File : int; Command : int; Argument : int)       return int
      is (Variadic_Fcntl (File, Command, long (Argument), long (Argument), long (Argument), long (Argument),
                          long (Argument), long (Argument), long (Argument)));

   -- struct stat with 64-bit inodes (the only layout on arm64), and its struct dirent.
   STAT_SIZE          : constant := 144;
   STAT_MODE_OFFSET   : constant := 4;
   STAT_MODE_WIDTH    : constant := 2;
   STAT_SIZE_OFFSET   : constant := 96;
   STAT_MTIME_OFFSET  : constant := 48;
   DIRENT_TYPE_OFFSET : constant := 20;
   DIRENT_NAME_OFFSET : constant := 21;

end;
