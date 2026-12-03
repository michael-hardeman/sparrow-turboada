-- Linux (glibc or musl, x86-64): the numbers and layouts that src/os/posix/sparrow-io.adb is written against.
-- Internal to Sparrow; it is a library package of its own so that the root body may use it.

with Interfaces.C; use Interfaces.C;
with System;

package Sparrow_Platform is

   -----------
   -- Errno --
   -----------

   type Int_Access is access all int with Convention => C;

   function Errno_Location return Int_Access with Import, Convention => C, External_Name => "__errno_location";

   EPERM        : constant := 1;
   EINTR        : constant := 4;
   EAGAIN       : constant := 11;
   ENOMEM       : constant := 12;
   EACCES       : constant := 13;
   ENFILE       : constant := 23;
   EMFILE       : constant := 24;
   EPIPE        : constant := 32;
   EADDRINUSE   : constant := 98;
   ECONNABORTED : constant := 103;
   ECONNRESET   : constant := 104;
   ENOBUFS      : constant := 105;
   ENOTCONN     : constant := 107;
   ETIMEDOUT    : constant := 110;
   ECONNREFUSED : constant := 111;
   EINPROGRESS  : constant := 115;

   -------------
   -- Sockets --
   -------------

   O_NONBLOCK     : constant := 8#4000#;
   SOL_SOCKET     : constant := 1;
   SO_REUSEADDR   : constant := 2;
   SO_RCVTIMEO    : constant := 20;
   SO_SNDTIMEO    : constant := 21;
   SO_NOSIGPIPE   : constant := 0;      -- none: SIGPIPE is ignored instead (Prepare_Networking)
   SO_SHARE_PORT  : constant := 15;     -- SO_REUSEPORT, which balances connections over the listeners
   BALANCES_PORTS : constant Boolean := True;
   AF_INET6       : constant := 10;
   IPV6_V6ONLY    : constant := 26;

   -- A sockaddr starts with a 16-bit family, no length byte.
   SOCKADDR_LENGTH_BYTE : constant Boolean := False;

   type Address_Info;
   type Address_Info_Access is access all Address_Info with Convention => C;
   type Address_Info is record
         Flags          : int            := 0;
         Family         : int            := 0;
         Socket_Type    : int            := 0;
         Protocol       : int            := 0;
         Address_Length : unsigned       := 0;
         Address        : System.Address := System.Null_Address;
         Canonical_Name : System.Address := System.Null_Address;
         Next           : Address_Info_Access;
      end record with Convention => C;

   -------------
   -- Process --
   -------------

   CLOCK_REALTIME       : constant := 0;
   CLOCK_MONOTONIC      : constant := 1;
   CLOCK_REALTIME_FAST  : constant := 5;    -- CLOCK_REALTIME_COARSE
   CLOCK_MONOTONIC_FAST : constant := 6;    -- CLOCK_MONOTONIC_COARSE
   RLIMIT_NOFILE        : constant := 7;
   MAX_DESCRIPTOR_LIMIT : constant := 4_000_000;
   SC_NPROCESSORS_ONLN  : constant := 84;

   -----------
   -- Files --
   -----------

   O_RDONLY        : constant := 0;
   O_WRONLY_CREATE : constant := 8#1101#;   -- O_WRONLY | O_CREAT | O_TRUNC

   -- The one place each system's symbol names are written.
   function C_Stat    (Path : System.Address; Into : System.Address) return int
      with Import, Convention => C, External_Name => "stat";
   function C_Opendir (Path : System.Address)                        return System.Address
      with Import, Convention => C, External_Name => "opendir";
   function C_Readdir (Directory : System.Address)                   return System.Address
      with Import, Convention => C, External_Name => "readdir";

   -- open and fcntl are variadic in C. TurboAda has no C_Variadic_N convention, so their trailing argument is passed
   -- as a fixed one, which is where Linux and FreeBSD read it: in the next argument register.
   function C_Open  (Path : System.Address; Flags : int; Mode : int)  return int
      with Import, Convention => C, External_Name => "open";
   function C_Fcntl (File : int; Command : int; Argument : int)        return int
      with Import, Convention => C, External_Name => "fcntl";

   -- struct stat on x86-64, and struct dirent.
   STAT_SIZE          : constant := 256;
   STAT_MODE_OFFSET   : constant := 24;
   STAT_MODE_WIDTH    : constant := 4;
   STAT_SIZE_OFFSET   : constant := 48;
   STAT_MTIME_OFFSET  : constant := 88;
   DIRENT_TYPE_OFFSET : constant := 18;
   DIRENT_NAME_OFFSET : constant := 19;

end;
