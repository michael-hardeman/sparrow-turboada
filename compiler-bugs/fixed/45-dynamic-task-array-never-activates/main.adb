--  Expected output: "worker 1", "worker 2", "worker 3", "done". Instead it hangs at the first Start.
--  Workers, of bounds 1 .. N, is held through a fat pointer whose data its
--  initialization allocates.  Its tasks were created by the static element
--  count, none, so no task was created or activated and the first entry
--  call waited forever; they are created in the data, after it is.
with Text_IO;
procedure Main is
   N : Positive := 3;
   task type Worker is
      entry Start (Id : Positive);
   end Worker;
   task body Worker is
      Me : Positive;
   begin
      accept Start (Id : Positive) do Me := Id; end Start;
      Text_IO.Put_Line ("worker" & Positive'Image (Me));
   end Worker;
begin
   declare
      Workers : array (1 .. N) of Worker;
   begin
      for Id in Workers'Range loop
         Workers (Id).Start (Id);
      end loop;
   end;
   Text_IO.Put_Line ("done");
end Main;
