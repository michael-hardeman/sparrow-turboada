package body G is
   protected body L is
      procedure Add (X : Integer) is begin Total := Total + 1; Items (Total) := X; end Add;
      function Count return Natural is (Total);
   end L;
   protected body F is
      procedure Add (X : Integer) is begin Total := Total + 1; Items (Total) := X; end Add;
      function Count return Natural is (Total);
   end F;
   function New_Group (C : Positive) return Group_Access is (new Group (C));
end G;
