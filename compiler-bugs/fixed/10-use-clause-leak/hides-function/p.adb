with Q; use Q;
package body P is
   function Parameter (Name : String) return String is (Name & Natural'Image (Q.Parameter'(others => <>).Total));
end;
