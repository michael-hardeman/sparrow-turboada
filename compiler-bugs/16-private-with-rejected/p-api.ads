private with P.Hidden;

package P.Api is
   type Thing is private;
   function Get (T : Thing) return Integer;
private
   type Thing is record
         V : P.Hidden.Secret := 42;
      end record;
end;
