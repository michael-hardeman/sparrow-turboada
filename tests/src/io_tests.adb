with Ada.Exceptions;
with Checks;  use Checks;
with Interfaces.C;
with Log_Capture;
with Sparrow; use Sparrow;
with Sparrow.IO_Checks;
with Sparrow.Telemetry;
with Text_IO;

procedure IO_Tests is

   -- No Ada.Environment_Variables or GNAT.OS_Lib here: the C library runs log_writer and sets its environment.
   function C_System   (Command : Interfaces.C.char_array)                return Interfaces.C.int
      with Import, Convention => C, External_Name => "system";
   function C_Setenv   (Name, Value : Interfaces.C.char_array; Replace : Interfaces.C.int) return Interfaces.C.int
      with Import, Convention => C, External_Name => "setenv";
   function C_Unsetenv (Name : Interfaces.C.char_array)                   return Interfaces.C.int
      with Import, Convention => C, External_Name => "unsetenv";

   function C_Text (Text : Str) return Interfaces.C.char_array is (Interfaces.C.To_C (To_String (Text)));

   begin
      Sparrow.IO_Checks.Sockets;

      -- Logs
      declare
         use Sparrow.Telemetry;
         function Has (Text, Part : Str) return Boolean is (Sparrow.Index (Text, Part) > 0);
         TEXT_LINE : constant Str :=
            Format_Line (Warning_Level, "disk low", Field ("free_mb", 12) & Field ("mount", "/var lib") & Field ("ok", False)
                                  & Field ("ms", Duration (0.0125)));
      begin
         Check (TEXT_LINE'Length > 25 and then TEXT_LINE (5) = '-' and then TEXT_LINE (24) = 'Z'
            and then Has (TEXT_LINE, "Z WARNING disk low free_mb=12 mount=""/var lib"" ok=false ms=12.500"),
            "a text log line: time, level, message, fields");
         declare
            FORGED : constant Str := Format_Line (Info_Level, "login", Field ("user", "bob" & LF & "ERROR fake"));
         begin
            Check (not Has (FORGED, (1 => LF)) and then Has (FORGED, "user=""bob\nERROR fake"""),
               "a line break in a value cannot start a new line");
         end;
         Configure_Logs (Threshold => Info_Level, Style => Json_Logs);
         declare
            LINE : constant Str :=
               Format_Line (Error_Level, "say ""hi""",
                       Field ("n", -3) & Field ("bytes", "a" & Char'Val (16#FF#))
                       & Field ("name", "Zo" & E_UMLAUT));
         begin
            Check (LINE (1..9) = "{""time"":""" and then LINE (LINE'Last) = '}', "a JSON log line: an object");
            Check (Has (LINE, """level"":""error"",""message"":""say \""hi\"""",""n"":-3,"),
               "JSON: level, message, number");
            Check (Has (LINE, """bytes"":""a\u00ff"""), "JSON: invalid UTF-8 escaped");
            Check (Has (LINE, """name"":""Zo" & E_UMLAUT & """"),
               "JSON: UTF-8 kept");
         end;
         Set_Log_Sink (Log_Capture.Keep'Access);
         Debug ("not shown");
         Info ("shown", Field ("k", "v"), Field ("j", 2));
         Check (Log_Capture.Find ("not shown") = "" and then Has (Log_Capture.Find ("shown"), """k"":""v"",""j"":2}"),
            "levels below the threshold are dropped; a sink receives the rest");
         Configure_Logs (Threshold => Debug_Level, Style => Text_Logs);
         Check (Log_Enabled (Debug_Level), "the threshold can be lowered");

         -- Lines built field by field.
         Configure_Logs (Threshold => Info_Level, Style => Text_Logs);
         declare
            Line : Line_Builder (Capacity => 160);
         begin
            Start (Line, Info_Level, "request");
            Add (Line, "path", "/a b");
            Add (Line, "status", 200);
            Add (Line, "ms", Duration (0.0125));
            Write (Line);
            Check (Has (Log_Capture.Find ("request"), "Z INFO    request path=""/a b"" status=200 ms=12.500"),
               "a built line: the same format as Log");
            Start (Line, Info_Level, "cut");
            Add (Line, "big", (1..100 => 'y'));   -- its worst case, escaped, does not fit
            Add (Line, "small", 1);
            Write (Line);
            Check (Has (Log_Capture.Find ("cut"), "cut small=1 truncated=true"), "a field that might not fit is left out");
            Start (Line, Debug_Level, "quiet");
            Add (Line, "x", 1);
            Write (Line);
            Check (Log_Capture.Find ("quiet") = "", "a built line below the threshold is not written");
         end;
         Configure_Logs (Threshold => Info_Level, Style => Json_Logs);
         declare
            Line : Line_Builder (Capacity => 512);
         begin
            Start (Line, Warning_Level, "json built");
            Add (Line, "who", "a""b");
            Add (Line, "n", -4);
            Write (Line);
            Check (Has (Log_Capture.Find ("json built"), """message"":""json built"",""who"":""a\""b"",""n"":-4}"),
               "a built line in JSON");
         end;
         Set_Log_Sink (null);
         Configure_Logs;
         Log_Capture.Clear;
      end;

      -- Batched output: log_writer's tasks write to standard error, read back here.
      declare
         use type Interfaces.C.int;
         PROGRAM : constant Str := "bin/log_writer";

         -- Runs log_writer with standard error to a file; checks what it wrote.
         procedure Check_Output (Mode : Str) is
            OUTPUT_FILE : constant Str := "obj/log_writer_" & Mode & ".txt";
            Code        : Interfaces.C.int;
            File        : Text_IO.File_Type;
            Next        : array (1..6) of Natural := (others => 1);
            In_Order    : Boolean := True;
            Whole       : Boolean := True;
            Long_Seen   : Boolean := False;
            Long_Placed : Boolean := False;
            Read        : String (1..32_000);
            Read_Last   : Natural;
            begin
               Code := C_System (C_Text (PROGRAM & " > " & OUTPUT_FILE & " 2>&1"));
               Check (Code = 0, Mode & ": log_writer ran");
               Text_IO.Open (File, Text_IO.In_File, To_String (OUTPUT_FILE));
               while not Text_IO.End_Of_File (File) loop
                  Text_IO.Get_Line (File, Read, Read_Last);
                  declare
                     LINE      : constant Str     := To_Str (Read (1..Read_Last));
                     TASK_AT   : constant Natural := Index (LINE, " task=");
                     NUMBER_AT : constant Natural := Index (LINE, " n=");
                     Writer    : Long;
                     Number    : Long;
                     Valid     : Boolean;
                  begin
                     if Index (LINE, "Z INFO    long task=1 text=x") > 0 then
                        Long_Seen   := LINE'Length = 24 + 1 + 8 + 4 + 7 + 6 + 20_000;
                        Long_Placed := Next (1) = 1001;
                     elsif Index (LINE, "Z INFO    line task=") > 0 and then TASK_AT > 0 and then NUMBER_AT > TASK_AT then
                        Parse_Decimal (LINE (TASK_AT + 6..NUMBER_AT - 1), Writer, Valid);
                        Parse_Decimal (LINE (NUMBER_AT + 3..LINE'Last), Number, Valid);
                        In_Order := In_Order and then Natural (Number) = Next (Positive (Writer));
                        Next (Positive (Writer)) := Natural (Number) + 1;
                     else
                        Whole := False;
                     end if;
                  end;
               end loop;
               Text_IO.Close (File);
               Check (Whole, Mode & ": every line whole");
               Check (In_Order and then (for all Count of Next => Count = 2001),
                  Mode & ": every line of every task, each task's in order, the last ones at exit");
               Check (Long_Seen and then Long_Placed, Mode & ": a long line whole, among its task's lines");
            end;
      begin
         Check_Output ("buffered");
         Check (C_Setenv (C_Text ("LOG_BUFFER"), C_Text ("off"), 1) = 0, "set LOG_BUFFER");
         Check_Output ("unbuffered");
         Check (C_Unsetenv (C_Text ("LOG_BUFFER")) = 0, "clear LOG_BUFFER");
      end;

      -- File errors say what failed, where and why.
      declare
         BLOCKER : constant Str := "obj/not_a_directory";
         File    : File_Handle  := Create_File (BLOCKER);

         procedure Check_Failure (Number : Positive; Expected : Str) is
            begin
               case Number is
                  when 1      => Create_Path (BLOCKER & "/photos");
                  when 2      => Create_Path (BLOCKER);
                  when 3      => Delete_File ("obj/absent");
                  when 4      => Check (not Is_Open (Open_File ("obj/absent")), "not reached");
                  when 5      => Copy_File ("obj/absent", "obj/copy");
                  when 6      => Copy_File (BLOCKER, "obj/absent/copy");
                  when 7      => Check (Size ("obj/absent") < 0, "not reached");
                  when others => Check (File_Names ("obj/absent") = "", "not reached");
               end case;
               Check (False, "no Use_Error: " & Expected);
            exception
               when Problem : Use_Error =>
                  Equal (To_Str (Ada.Exceptions.Exception_Message (Problem)), Expected, "Use_Error's message");
            end;
      begin
         Close_File (File);
         Check_Failure (1, "cannot create directory obj/not_a_directory: File exists");
         Check_Failure (2, "cannot create directory obj/not_a_directory: File exists");
         Check_Failure (3, "cannot delete obj/absent: No such file or directory");
         Check_Failure (4, "cannot open obj/absent: No such file or directory");
         Check_Failure (5, "cannot open obj/absent: No such file or directory");
         Check_Failure (6, "cannot copy obj/not_a_directory to obj/absent/copy: No such file or directory");
         Check_Failure (7, "cannot find obj/absent: No such file or directory");
         Check_Failure (8, "cannot list directory obj/absent: No such file or directory");
         Delete_File (BLOCKER);
      end;

      Sparrow.IO_Checks.Addresses;

      Finish ("io");
   end;
