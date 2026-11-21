with Sparrow.IO.Platform; use Sparrow.IO.Platform;
with Sparrow.Strings;     use Sparrow.Strings;

package body Sparrow.IO.Posix is

  F_SETFD    : constant := 2;
  F_GETFL    : constant := 3;
  F_SETFL    : constant := 4;
  FD_CLOEXEC : constant := 1;

  function C_Fcntl      (File : int; Command : int; Argument : int)                              return int
    with Import, Convention => C_Variadic_2, External_Name => "fcntl";
  function C_Setsockopt (Socket : int; Level, Name : int; Value : System.Address; Length : unsigned) return int
    with Import, Convention => C, External_Name => "setsockopt";

  function Last_Errno   return int   is (Errno_Location.all);
  function Last_Failure return Error is (Classify (Last_Errno));

  function Classify (Code : int) return Error is
    ((Kind => (case Code is
                 when EAGAIN                                       => Would_Block,
                 when EINTR                                        => Interrupted,
                 when EPIPE | ECONNABORTED | ECONNRESET | ENOTCONN => Connection_Closed,
                 when ECONNREFUSED                                 => Connection_Refused,
                 when ETIMEDOUT | EINPROGRESS                      => Timed_Out,
                 when EADDRINUSE                                   => Address_In_Use,
                 when EPERM | EACCES                               => Not_Permitted,
                 when ENFILE | EMFILE                              => Out_Of_Descriptors,
                 when ENOMEM | ENOBUFS                             => Out_Of_Memory,
                 when others                                       => Other),
      Code => Integer (Code)));

  function Prepare_Descriptor (File : int; Non_Blocking : Boolean) return Boolean is
    FLAGS   : constant int := C_Fcntl (File, F_GETFL, 0);
    Enabled : aliased int  := 1;
    begin
      if FLAGS < 0 or else C_Fcntl (File, F_SETFD, FD_CLOEXEC) < 0 then return False; end if;
      if Non_Blocking and then (FLAGS / O_NONBLOCK) mod 2 = 0 and then C_Fcntl (File, F_SETFL, FLAGS + O_NONBLOCK) < 0 then
        return False;
      end if;
      if SO_NOSIGPIPE /= 0 and then C_Setsockopt (File, SOL_SOCKET, SO_NOSIGPIPE, Enabled'Address, int'Size / 8) < 0 then
        null;
      end if;
      return True;
    end;

end;
