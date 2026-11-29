package P is
  type List is array (Positive range <>) of Integer;
  NONE : constant List;
  generic
    Items : List := NONE;
  package Counted is
    function Count return Natural;
  end Counted;
private
  NONE : constant List (1 .. 0) := (others => 0);
end P;
