package body P is
   function Second (Text : String) return Character is
      Item : Character with Import, Address => Text (Text'First + 1)'Address;
   begin
      return Item;
   end;
end;
