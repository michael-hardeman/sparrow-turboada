-- Expected: in obj/main.ll, the call of releases___elab comes after sparrow__templates___elab
--   ta -P main.gpr && grep -n "___elab()" obj/main.ll | grep call
-- Seen: releases___elab is called right after ada___elab, before sparrow___elab and sparrow__templates___elab,
-- although Releases' spec withs Sparrow.Templates (RM 10.2(9): a unit withed comes first). The trigger is
-- the with of Ada.Unchecked_Deallocation in releases.adb; with Unchecked_Deallocation (the Ada 83 name) the
-- order is right. A one-file build orders it right too.
-- Here the wrong order is harmless, since Releases' body calls nothing of Sparrow's while it is elaborated; and
-- when it does, the order comes out right. In the TurboAda website it was not harmless: under ta -P the
-- program raised PROGRAM_ERROR during elaboration (Forum_Pages's body, reached after Releases, ran before
-- Sparrow's body). Not reduced below Sparrow yet: the same shape with a small library of its own orders right.
with Releases;
procedure Main is
   begin
      if Releases.Copy /= 1 then
         raise Program_Error;
      end if;
   end;
