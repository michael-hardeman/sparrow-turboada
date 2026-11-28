package W is
   type Field is record
      Length : Integer := 0;
   end record;
   function Is_Null (Item : Field) return Boolean is (Item.Length < 0);
end;
