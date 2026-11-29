-- EXPECT: print  7
-- EXPECT: print  9
--  The instance Add hides only itself until the end of its declaration
--  (RM 8.3(16)): P.Add, selected from P, is P's generic, another entity.
--  It was refused: "'Add' is hidden within its own declaration and denotes
--  nothing here".  A renaming of the same form was accepted.
with Text_IO;
procedure Main is
  package P is
    generic
      type Rows is range <>;
    procedure Add (Total : in out Integer; From : Rows);
  end P;
  package body P is
    procedure Add (Total : in out Integer; From : Rows) is
    begin
      Total := Total + Integer (From);
    end Add;
  end P;
  type R is range 0 .. 100;
  procedure Add is new P.Add (R);
  procedure Plus (Total : in out Integer; From : R) renames Add;
  procedure Add_Again (Total : in out Integer; From : R) renames Plus;
  S : Integer := 0;
begin
  Add (S, 7);
  Text_IO.Put_Line (Integer'Image (S));
  Add_Again (S, 2);
  Text_IO.Put_Line (Integer'Image (S));
end Main;
