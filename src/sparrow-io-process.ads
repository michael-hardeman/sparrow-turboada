--  The process and its surroundings: clocks, the environment, limits, the log.
--
--  SPARK spec, system-call bodies (see Sparrow.IO). What the process is given as it starts is the state
--  Start_Up, fixed afterwards, so reading it is not a volatile read.
with Sparrow.Times; use Sparrow.Times;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.IO.Process is

   ---------------------------------------------------------------------------------------------------------------
   --  clocks (the cheapest the system has: a few milliseconds of resolution)

   procedure Read_Clock (Now : in out Unix_Seconds);

   procedure Read_Clock (Now : in out Unix_Microseconds);

   procedure Read_Monotonic (Now : in out Milliseconds);

   --  The calling thread sleeps.
   procedure Sleep (Time : Milliseconds);

   ---------------------------------------------------------------------------------------------------------------
   --  start-up

   --  An environment variable's value ("" when unset, cut at 64 KiB). Bytes: nothing says they are UTF-8.
   subtype Environment_Text is Str;
   function Environment (Name : Str) return Environment_Text;
   function Environment (Name : Str; Default : Str) return Environment_Text;

   --  The processors this process may run on, at least 1.
   function Processor_Count return Positive;

   ---------------------------------------------------------------------------------------------------------------
   --  process-wide settings; call them before starting tasks

   --  Start the system's networking where it needs starting (Winsock), and make a write to a closed socket
   --  an error value everywhere, never a signal. Every Sparrow program that opens a socket calls this first;
   --  calling it again does nothing.
   procedure Prepare_Networking (Ready : in out Boolean);

   --  The limit on open descriptors raised as far as the process is allowed; Limit is the limit now (where
   --  the system has no such limit, a large number).
   procedure Raise_Descriptor_Limit (Limit : in out Natural);

   ---------------------------------------------------------------------------------------------------------------
   --  the log, and the exit

   --  One line on standard error, written whole (lines of different tasks do not interleave).
   procedure Log (Message : Str);

   --  Data on standard error as it is, all of it: a batch of whole lines (Sparrow.Logs). A write the system
   --  cuts short or interrupts is continued; on an error the rest is dropped.
   procedure Write_Error (Data : Str);

   procedure Stop (Code : Integer);

end Sparrow.IO.Process;
