package body P.C is
   function Sum return Integer is
      Item : constant Pair := NONE;
   begin
      return Item.Left + Item.Right;
   end;
end;
