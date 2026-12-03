-- FreeBSD 12 or later (x86-64 or arm64): the numbers and layouts that src/os/posix/sparrow-io.adb is written against.
-- Internal to Sparrow; it is a library package of its own so that the root body may use it.
--
-- UNTESTED: written from the system's headers and type-checked, never run (no FreeBSD machine was at hand).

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
   SO_NOSIGPIPE   : constant := 0;   -- none used: SIGPIPE is ignored instead (Prepare_Networking)
   SO_SHARE_PORT  : constant := 16#0001_0000#;   -- SO_REUSEPORT_LB, which balances connections over the listeners
   BALANCES_PORTS : constant Boolean := True;
   AF_INET6       : constant := 28;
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
   CLOCK_MONOTONIC      : constant := 4;
   CLOCK_REALTIME_FAST  : constant := 10;
   CLOCK_MONOTONIC_FAST : constant := 12;
   RLIMIT_NOFILE        : constant := 8;
   MAX_DESCRIPTOR_LIMIT : constant := 10_240;
   SC_NPROCESSORS_ONLN  : constant := 58;

   KEVENT_WORDS : constant := 8;   -- struct kevent, in 64-bit words

   -----------
   -- Files --
   -----------

   O_RDONLY        : constant := 0;
   O_WRONLY_CREATE : constant := 16#601#;   -- O_WRONLY | O_CREAT | O_TRUNC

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

   -- struct stat and struct dirent of FreeBSD 12 and later (64-bit inodes).
   STAT_SIZE          : constant := 224;
   STAT_MODE_OFFSET   : constant := 24;
   STAT_MODE_WIDTH    : constant := 2;
   STAT_SIZE_OFFSET   : constant := 112;
   STAT_MTIME_OFFSET  : constant := 64;
   DIRENT_TYPE_OFFSET : constant := 18;
   DIRENT_NAME_OFFSET : constant := 24;

end;
