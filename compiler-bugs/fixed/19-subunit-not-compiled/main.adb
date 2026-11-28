--  Expected output: "from the subunit". `ta main.adb -o main` compiles P's body but not its subunit P.Text
--  (p-text.adb, beside it): undefined reference to `p__text_...'. Naming the subunit as a second input
--  (`ta main.adb p-text.adb -o main`) links, and the program prints the line.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line (P.Text);
end;
