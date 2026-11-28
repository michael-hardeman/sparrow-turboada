with Interfaces; use Interfaces;
package body P is
   package Q is
      function Eight return Integer;
   end Q;
   package body Q is separate;
   function Get return Integer is (Q.Eight);
end P;
