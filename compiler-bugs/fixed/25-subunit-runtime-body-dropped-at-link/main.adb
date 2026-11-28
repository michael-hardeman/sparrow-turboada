--  Expected output: "from the subunit", from `ta -P t.gpr` (then obj/main). Only the subunit P.Q (os/p-q.adb)
--  calls Interfaces.C.Strings; its module declares New_String and Value but does not define them. P's module defines
--  them linkonce_odr. The program link (LLVMLinkModules2, in Project_Sources order) takes P's module before the
--  subunit's, while nothing yet calls them, so their bodies are dropped:
--  undefined reference to `interfaces__c__strings__value_...'
--  With p-q.adb beside p.adb (it then sorts first) it links.
with Text_IO;
with P;
procedure Main is
begin
   Text_IO.Put_Line (P.Text);
end;
