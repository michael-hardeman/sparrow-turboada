package G is
   type Arr is array (Positive range <>) of Integer;
   protected type L (Capacity : Positive) is
      procedure Add (X : Integer);
      function Count return Natural;
   private
      Items : Arr (1 .. Capacity);
      Total : Natural := 0;
   end L;
   type Group (Capacity : Positive) is limited record
      List : L (Capacity);
   end record;
   type Group_Access is access Group;
   function New_Group (C : Positive) return Group_Access;
   protected type F is
      procedure Add (X : Integer);
      function Count return Natural;
   private
      Items : Arr (1 .. 16);
      Total : Natural := 0;
   end F;
end G;
