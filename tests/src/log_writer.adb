with Sparrow;           use Sparrow;
-- Logs from several tasks at once and exits without flushing, for io_tests to read back what reached standard
-- error: every line whole, each task's lines in order, the last ones written at exit.
with Sparrow.Telemetry; use Sparrow.Telemetry;

procedure Log_Writer is

   LINES_PER_TASK : constant := 2000;

   task type Writer is
      entry Start (Number : Positive);
   end;

   task body Writer is
      Self : Positive;
      begin
         accept Start (Number : Positive) do
            Self := Number;
         end;
         for Line in 1..LINES_PER_TASK loop
            Info ("line", Field ("task", Long (Self)), Field ("n", Long (Line)));
            if Self = 1 and then Line = LINES_PER_TASK / 2 then
               Info ("long", Field ("task", 1), Field ("text", (1..20_000 => 'x')));   -- written on its own
            end if;
         end loop;
      end;

   Writers : array (1..6) of Writer;

      begin
         for Index in Writers'Range loop
            Writers (Index).Start (Index);
         end loop;
      end;
