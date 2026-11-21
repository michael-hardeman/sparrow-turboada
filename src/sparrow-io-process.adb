with Unchecked_Conversion;
with Interfaces;          use Interfaces;
with Interfaces.C;
with System;
with Sparrow.IO.Platform; use Sparrow.IO.Platform;
with Sparrow.IO.Posix;    use Sparrow.IO.Posix;
with Sparrow.OS;
with Sparrow.Strings;     use Sparrow.Strings;

package body Sparrow.IO.Process is

  use Interfaces.C;

  SIG_IGN           : constant := 1;
  STANDARD_ERROR    : constant := 2;
  DEFAULT_LIMIT     : constant := 1024;
  MAX_ENVIRONMENT   : constant := 65_536;
  MAX_SLEEP         : constant Milliseconds      := 86_400_000;
  MAX_SECONDS       : constant Unix_Seconds      := 10 ** 15;
  MAX_MICROSECONDS  : constant Unix_Microseconds := 10 ** 18;
  MAX_MILLISECONDS  : constant Milliseconds      := 2 ** 62;

  type Time_Spec is record
      Seconds     : long := 0;
      Nanoseconds : long := 0;
    end record with Convention => C;

  type Resource_Limit is record
      Current, Maximum : Unsigned_64;
    end record with Convention => C;

  type Address_Word is mod 2 ** 64;

  function To_Address is new Unchecked_Conversion (Address_Word, System.Address);

  function C_Clock_Gettime (Clock : int; Time : access Time_Spec)          return int
    with Import, Convention => C, External_Name => "clock_gettime";
  function C_Getrlimit     (Resource : int; Limit : access Resource_Limit) return int
    with Import, Convention => C, External_Name => "getrlimit";
  function C_Setrlimit     (Resource : int; Limit : access Resource_Limit) return int
    with Import, Convention => C, External_Name => "setrlimit";

  ------------
  -- Clocks --
  ------------

  function Read (Clock : int) return Time_Spec is
    Time : aliased Time_Spec;
    begin
      return (if C_Clock_Gettime (Clock, Time'Access) = 0 then Time else (others => <>));
    end;

  procedure Read_Clock (Now : in out Unix_Seconds) is
    TIME : constant Time_Spec := Read (CLOCK_REALTIME_FAST);
    begin
      Now := Unix_Seconds'Max (0, Unix_Seconds'Min (MAX_SECONDS, Unix_Seconds (TIME.Seconds)));
    end;

  procedure Read_Clock (Now : in out Unix_Microseconds) is
    TIME : constant Time_Spec := Read (CLOCK_REALTIME_FAST);
    begin
      Now := Unix_Microseconds'Max
               (0, Unix_Microseconds'Min
                     (MAX_MICROSECONDS,
                      Unix_Microseconds (TIME.Seconds) * 1_000_000 + Unix_Microseconds (TIME.Nanoseconds) / 1000));
    end;

  procedure Read_Monotonic (Now : in out Milliseconds) is
    TIME : constant Time_Spec := Read (CLOCK_MONOTONIC_FAST);
    begin
      Now := Milliseconds'Max
               (0, Milliseconds'Min (MAX_MILLISECONDS,
                                    Milliseconds (TIME.Seconds) * 1000 + Milliseconds (TIME.Nanoseconds) / 1_000_000));
    end;

  procedure Sleep (Time : Milliseconds) is
    begin
      if Time > 0 then delay Duration (Milliseconds'Min (Time, MAX_SLEEP)) / 1000; end if;
    end;

  -------------
  -- Startup --
  -------------

  function Kept (Text : Str) return Environment_Text is
    (Slid (Text (Text'First..Text'First + Natural'Min (Text'Length, MAX_ENVIRONMENT) - 1)));

  function Environment (Name : Str) return Environment_Text is (Environment (Name, Default => ""));

  function Environment (Name : Str; Default : Str) return Environment_Text is
    (declare
       FOUND : constant Str := (if Name'Length = 0 then "" else OS.Variable (Name));
     begin
       Kept (if FOUND'Length = 0 then Default else FOUND));

  function Processor_Count return Positive is (OS.Processor_Count);

  procedure Prepare_Networking (Ready : in out Boolean) is
    PREVIOUS : constant System.Address := C_Signal (SIGPIPE, To_Address (SIG_IGN));
    begin
      Ready := True;
    end;

  procedure Raise_Descriptor_Limit (Limit : in out Natural) is
    Now : aliased Resource_Limit;
    begin
      Limit := DEFAULT_LIMIT;
      if C_Getrlimit (RLIMIT_NOFILE, Now'Access) /= 0 then return; end if;
      declare
        WANTED : constant Unsigned_64 := Unsigned_64'Min (Now.Maximum, MAX_DESCRIPTOR_LIMIT);
      begin
        if Now.Current < WANTED then
          Now.Current := WANTED;
          if C_Setrlimit (RLIMIT_NOFILE, Now'Access) /= 0 or else C_Getrlimit (RLIMIT_NOFILE, Now'Access) /= 0 then null; end if;
        end if;
      end;
      Limit := Natural (Unsigned_64'Min (Now.Current, MAX_DESCRIPTOR_LIMIT));
    end;

  ---------
  -- Log --
  ---------

  procedure Write_Error (Data : Str) is
    Next    : Natural := Data'First;
    Written : long;
    begin
      while Next <= Data'Last loop
        Written := C_Write (STANDARD_ERROR, Data (Next)'Address, size_t (Data'Last - Next + 1));
        exit when Written = 0 or else (Written < 0 and then Last_Errno /= EINTR);
        if Written > 0 then Next := Next + Natural (Written); end if;
      end loop;
    end;

  procedure Log  (Message : Str)  is begin Write_Error (Message & LF); end;
  procedure Stop (Code : Integer) is begin OS.Quit (Code); end;

end;
