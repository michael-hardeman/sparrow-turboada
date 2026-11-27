-- Expected output: "parent body reached". Built with `ta -P main.gpr` the link fails instead
-- (undefined reference to `p__greet_...`): `with P.Child` makes P visible too (RM 10.1.2(6)), but only
-- P.Child joins the closure, so P's body is never linked. `ta -w main.adb -o main` works.
with P.Child;

procedure Main is
   begin
      if P.Child.VALUE = 1 then
         P.Greet;
      end if;
   end;
