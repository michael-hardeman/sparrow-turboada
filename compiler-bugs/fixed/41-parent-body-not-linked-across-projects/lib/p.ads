package P is
   procedure Greet;
private
   package Inner is
      function Twice (X : Integer) return Integer;
   end Inner;
end P;
