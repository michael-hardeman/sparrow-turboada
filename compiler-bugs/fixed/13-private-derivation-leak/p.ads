with W;
package P is
   type Field is private;
   function Make (Length : Integer) return Field;
   function Is_Null (Item : Field) return Boolean;
private
   type Field is new W.Field;
   function Make (Length : Integer) return Field is (Length => Length);
   function Is_Null (Item : Field) return Boolean is (W.Is_Null (W.Field (Item)));
end;
