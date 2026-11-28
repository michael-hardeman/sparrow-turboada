-- EXPECT: print  2
-- EXPECT: print  5
-- EXPECT: print  7
--  Since Ada 95 an OUT formal is a variable that may be read (RM 6.1(18),
--  6.4.1(5)), so it, or a component of one, is an actual of any mode.  The
--  compiler let it be read (Z := Y + 1) but refused it as an IN or IN OUT
--  actual: "must not be a formal parameter of mode OUT".
with Text_IO;
procedure Main is
  type Pair is array (1 .. 2) of Integer;
  procedure Bump (X : in out Integer) is
  begin
    X := X + 1;
  end Bump;
  procedure Show (X : Integer) is
  begin
    Text_IO.Put_Line (Integer'Image (X));
  end Show;
  procedure Fill (P : out Pair) is
  begin
    P := (1, 1);
    Bump (P (2));
  end Fill;
  procedure Set (Y : out Integer) is
  begin
    Y := 4;
    Bump (Y);
    Show (Y);
    Y := Y + 2;
  end Set;
  Q : Pair;
  V : Integer;
begin
  Fill (Q);
  Show (Q (2));
  Set (V);
  Show (V);
end Main;
