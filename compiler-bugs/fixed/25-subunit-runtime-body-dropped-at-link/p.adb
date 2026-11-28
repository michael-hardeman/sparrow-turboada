with Interfaces.C.Strings;
package body P is
   package body Q is separate;
   function Text return String is (Q.Text);
end;
