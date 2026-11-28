with Q;
package body P is
   function Name return String is ("P");
   function Greeting return String is ("hello from " & Q.Name);
end;
