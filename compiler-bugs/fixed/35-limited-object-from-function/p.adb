package body P is
   function Make (N : Integer) return T is (N => N);
   function Get (X : T) return Integer is (X.N);
end;
