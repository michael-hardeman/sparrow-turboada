package body P is
   procedure Set (D : in out Doc) is begin D.Items (1).A := 3; end Set;
   function Get (D : Doc) return Integer is (D.Items (1).A);
end P;
