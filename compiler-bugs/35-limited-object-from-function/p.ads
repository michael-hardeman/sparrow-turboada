package P is
   type T (<>) is limited private;
   function Make (N : Integer) return T;
   function Get (X : T) return Integer;
private
   type T is record
      N : Integer := 0;
   end record;
end;
