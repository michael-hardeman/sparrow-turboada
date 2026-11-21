with Unchecked_Conversion;
with Interfaces; use Interfaces;
with Interfaces.C;
with Sparrow.IO.Platform; use Sparrow.IO.Platform;
with Sparrow.IO.Posix; use Sparrow.IO.Posix;
with Sparrow.OS;
with System;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.IO.Process is

   use Interfaces.C;   --  here, not in the context clause, which this compiler lets leak to clients

   type Time_Spec is record
      Seconds     : long;
      Nanoseconds : long;
   end record with Convention => C;

   function C_Clock_Gettime (Clock : int; Time : access Time_Spec) return int
      with Import, Convention => C, External_Name => "clock_gettime";

   type Resource_Limit is record
      Current, Maximum : Unsigned_64;
   end record with Convention => C;

   function C_Getrlimit (Resource : int; Limit : access Resource_Limit) return int
      with Import, Convention => C, External_Name => "getrlimit";
   function C_Setrlimit (Resource : int; Limit : access Resource_Limit) return int
      with Import, Convention => C, External_Name => "setrlimit";
   SIG_IGN : constant := 1;

   type Address_Word is mod 2 ** 64;
   function To_Address is new Unchecked_Conversion (Address_Word, System.Address);

   function Read (Clock : int) return Time_Spec is
      Time : aliased Time_Spec := (0, 0);
   begin
      if C_Clock_Gettime (Clock, Time'Access) /= 0 then
         return (0, 0);   --  cannot happen for these clocks
      end if;
      return Time;
   end Read;

   ----------------
   -- Read_Clock --
   ----------------

   procedure Read_Clock (Now : in out Unix_Seconds) is
      Time : constant Time_Spec := Read (CLOCK_REALTIME_FAST);
   begin
      Now := Unix_Seconds'Max (0, Unix_Seconds'Min (10 ** 15, Unix_Seconds (Time.Seconds)));
   end Read_Clock;

   procedure Read_Clock (Now : in out Unix_Microseconds) is
      Time : constant Time_Spec := Read (CLOCK_REALTIME_FAST);
   begin
      Now := Unix_Microseconds'Max
        (0, Unix_Microseconds'Min
           (10 ** 18, Unix_Microseconds (Time.Seconds) * 1_000_000 + Unix_Microseconds (Time.Nanoseconds) / 1000));
   end Read_Clock;

   --------------------
   -- Read_Monotonic --
   --------------------

   procedure Read_Monotonic (Now : in out Milliseconds) is
      Time : constant Time_Spec := Read (CLOCK_MONOTONIC_FAST);
   begin
      Now := Milliseconds'Max
        (0, Milliseconds'Min
           (2 ** 62, Milliseconds (Time.Seconds) * 1000 + Milliseconds (Time.Nanoseconds) / 1_000_000));
   end Read_Monotonic;

   -----------
   -- Sleep --
   -----------

   procedure Sleep (Time : Milliseconds) is begin
      if Time > 0 then
         delay Duration (Milliseconds'Min (Time, 86_400_000)) / 1000;
      end if;
   end Sleep;

   -----------------
   -- Environment --
   -----------------

   function Environment (Name : Str) return Environment_Text is
     (Environment (Name, Default => ""));

   --  Text, at most 64 KiB of it, indexed from 1.
   function Normalized (Text : Str) return Environment_Text is
      Kept : constant Natural := Natural'Min (Text'Length, 65_536);
      Copy : constant Str (1 .. Kept) := Text (Text'First .. Text'First + Kept - 1);
   begin
      return Copy;
   end Normalized;

   function Environment (Name : Str; Default : Str) return Environment_Text is begin
      if Name'Length = 0 or else OS.Variable (Name)'Length = 0 then
         return Normalized (Default);
      end if;
      return Normalized (OS.Variable (Name));
   end Environment;

   ---------------------
   -- Processor_Count --
   ---------------------

   function Processor_Count return Positive is (OS.Processor_Count);

   ------------------------
   -- Prepare_Networking --
   ------------------------

   procedure Prepare_Networking (Ready : in out Boolean) is
      Previous : System.Address;
   begin
      Previous := C_Signal (SIGPIPE, To_Address (SIG_IGN));
      Ready := True;
   end Prepare_Networking;

   ----------------------------
   -- Raise_Descriptor_Limit --
   ----------------------------

   procedure Raise_Descriptor_Limit (Limit : in out Natural) is
      Now : aliased Resource_Limit;
   begin
      Limit := 1024;
      if C_Getrlimit (RLIMIT_NOFILE, Now'Access) /= 0 then
         return;
      end if;

      if Now.Current < Unsigned_64'Min (Now.Maximum, Max_Descriptor_Limit) then
         Now.Current := Unsigned_64'Min (Now.Maximum, Max_Descriptor_Limit);
         if C_Setrlimit (RLIMIT_NOFILE, Now'Access) /= 0 or else C_Getrlimit (RLIMIT_NOFILE, Now'Access) /= 0 then
            null;   --  keep whatever the soft limit is
         end if;
      end if;

      Limit := Natural (Unsigned_64'Min (Now.Current, Max_Descriptor_Limit));
   end Raise_Descriptor_Limit;

   ---------
   -- Log --
   ---------

   procedure Log (Message : Str) is
      Line    : constant Str := Message & LF;
      Written : long;
   begin
      Written := C_Write (2, Line (Line'First)'Address, size_t (Line'Length));   --  one write: the line stays whole
   end Log;

   procedure Write_Error (Data : Str) is
      Next    : Natural := Data'First;
      Written : long;
   begin
      while Next <= Data'Last loop
         Written := C_Write (2, Data (Next)'Address, size_t (Data'Last - Next + 1));
         if Written > 0 then
            Next := Next + Natural (Written);
         elsif Written < 0 and then Last_Errno = EINTR then
            null;
         else
            exit;
         end if;
      end loop;
   end Write_Error;

   ----------
   -- Stop --
   ----------

   procedure Stop (Code : Integer) is begin
      OS.Quit (Code);
   end Stop;

end Sparrow.IO.Process;
