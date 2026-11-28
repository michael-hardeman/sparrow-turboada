-- FLAGS: -ada83
-- EXPECT: print equal bounds OK
-- EXPECT: print other bounds raise OK
--  Ada 83 checks that an array actual has the bounds of its constrained
--  formal (RM83 6.4.1(3)); only Ada 95 slides it.  With -ada83 the bounds
--  check stays.
with Text_IO;
procedure Array_Actuals_Keep_Bounds_In_Ada83 is
  type Bytes is array (Positive range <>) of Natural;
  subtype Four is Bytes (1..4);
  Data : Bytes (1..16) := (others => 1);

  function Sum (Item : Four) return Natural is
  begin
    return Item (1) + Item (2) + Item (3) + Item (4);
  end Sum;

  procedure Report (What : String; Good : Boolean) is
  begin
    if Good then Text_IO.Put_Line (What & " OK"); else Text_IO.Put_Line (What & " WRONG"); end if;
  end Report;
begin
  Report ("equal bounds", Sum (Data (1..4)) = 4);
  begin
    Report ("other bounds raise", Sum (Data (13..16)) = 99);
  exception
    when Constraint_Error => Report ("other bounds raise", True);
  end;
end Array_Actuals_Keep_Bounds_In_Ada83;
