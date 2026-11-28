--  Expected output: " 8", from `ta -P lib.gpr` in lib/, then `ta -P app.gpr` in app/ (then bin/main). Bug 14 again,
--  with the parent in a withed project that is already built: Main withs P.C alone, P.C's body calls Inner.Twice
--  from P's private part, and P's body is left out of the link: undefined reference to `p___elab' and
--  `p__inner__twice_...'. Built from clean in one step, or with "with P;" here, it links.
with P.C;
procedure Main is
begin
   P.C.Run;
end Main;
