with Interfaces.C.Strings;
separate (P)
package body Q is
   function Text return String is
      Item : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.New_String ("from the subunit");
   begin
      return Interfaces.C.Strings.Value (Item);
   end;
end;
