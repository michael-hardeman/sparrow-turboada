-- EXPECT: print in OK
-- EXPECT: print in out OK
-- EXPECT: print out OK
-- EXPECT: print dynamic slice OK
-- EXPECT: print entry OK
-- EXPECT: print length mismatch OK
--  An actual is converted to the nominal subtype of its formal, so an array
--  slides to a constrained formal's bounds (RM 6.4.1(10-11), 4.6(38)) and
--  only the lengths must agree.  The bounds were checked for equality, as
--  Ada 83 asked, so Sum (Data (13..16)) with a formal of subtype
--  Bytes (1..4) raised CONSTRAINT_ERROR.
with Text_IO;
procedure Array_Actuals_Slide_To_Constrained_Formals is
  type Bytes is array (Positive range <>) of Natural;
  subtype Four is Bytes (1..4);

  procedure Report (What : String; Good : Boolean) is
  begin
    Text_IO.Put_Line (What & (if Good then " OK" else " WRONG"));
  end Report;

  function Sum (Item : Four) return Natural is (Item (1) + Item (2) + Item (3) + Item (4));

  procedure Double (Item : in out Four) is
  begin
    for Value of Item loop Value := Value * 2; end loop;
    Item (1) := Item (1) + 1;
  end Double;

  procedure Fill (Item : out Four) is
  begin
    Item := (7, 8, 9, 10);
  end Fill;

  task Adder is
    entry Add (Item : Four; Total : out Natural);
  end Adder;
  task body Adder is
  begin
    accept Add (Item : Four; Total : out Natural) do
      Total := Item (1) + Item (4);
    end Add;
  end Adder;

  function Ident (N : Positive) return Positive is (N);

  Data  : Bytes (1..16) := (13 => 1, 14 => 2, 15 => 3, 16 => 4, others => 0);
  Total : Natural;
begin
  Report ("in", Sum (Data (13..16)) = 10);
  Double (Data (13..16));
  Report ("in out", Data (13..16) = (3, 4, 6, 8) and Data (12) = 0);
  Fill (Data (5..8));
  Report ("out", Data (5..8) = (7, 8, 9, 10) and Data (4) = 0 and Data (9) = 0);
  Report ("dynamic slice", Sum (Data (Ident (5)..Ident (8))) = 34);
  Adder.Add (Data (13..16), Total);
  Report ("entry", Total = 11);
  begin
    Report ("length mismatch", Sum (Data (Ident (1)..Ident (3))) = 99);
  exception
    when Constraint_Error => Report ("length mismatch", True);
  end;
end Array_Actuals_Slide_To_Constrained_Formals;
