-- FLAGS: -ada83
-- EXPECT: error the actual for formal 'X' of mode IN OUT must not be a formal parameter of mode OUT
--  RM83 6.2(5): an OUT formal may not be read, so it is not an IN or IN OUT
--  actual.
procedure Main is
  procedure Bump (X : in out Integer) is
  begin
    X := X + 1;
  end Bump;
  procedure Set (Y : out Integer) is
  begin
    Y := 4;
    Bump (Y);
  end Set;
  V : Integer;
begin
  Set (V);
end Main;
