package body P is
   function C_Abs (Value : Integer) return Integer with Import, Convention => C, External_Name => "abs";
   function Magnitude (Value : Integer) return Integer is separate;
end;
