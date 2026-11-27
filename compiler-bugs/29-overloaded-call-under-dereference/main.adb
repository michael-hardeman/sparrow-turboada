--  Expected output: " 5". To_View is overloaded (Label_View, Pair_View); Sum takes a Pair, so only the Pair_View
--  instance fits To_View (...).all (RM 8.6). TurboAda does not carry the dereference's type back into the choice:
--  main.adb:18:63: error: actual parameter is not of the type of formal 'This'
--  With one To_View, or distinct names, it compiles.
with Text_IO;
with System;
with Unchecked_Conversion;
procedure Main is
   type Pair  is record Left, Right : Integer := 0; end record;
   type Label is record Code : Character := 'x'; end record;
   type Pair_View  is access constant Pair;
   type Label_View is access constant Label;
   function To_View is new Unchecked_Conversion (System.Address, Label_View);
   function To_View is new Unchecked_Conversion (System.Address, Pair_View);
   function Sum (This : Pair) return Integer is (This.Left + This.Right);
   Item : aliased constant Pair := (2, 3);
begin
   Text_IO.Put_Line (Integer'Image (Sum (To_View (Item'Address).all)));
end;
