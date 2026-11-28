package P is
   procedure Hello;
private
   type Pair is record
      Left, Right : Integer := 0;
   end record;
   NONE : constant Pair := (Left => 1, Right => 2);
end;
