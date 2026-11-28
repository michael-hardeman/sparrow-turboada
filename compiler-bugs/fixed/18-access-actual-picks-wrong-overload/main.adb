-- Expected output: " 1". Core.Add has two parameters, so only Routes.Add fits a call with three. TurboAda picks
-- Core.Add instead and rejects the call ("this call gives more values than there are formal parameters", "actual
-- parameter is not of the type of formal 'Total'"). It happens only when an actual is a subprogram's 'Access;
-- with `null` there the call resolves. Seen as `Add (Routes, Get, "/x", Handler'Access)` in every Sparrow example
-- once the root package had a procedure Add of its own.
with Text_IO;
with Core;   use Core;
with Pages;
with Routes; use Routes;
procedure Main is
   R : Router;
begin
   Add (R, "/x", Pages.Show'Access);
   Text_IO.Put_Line (Natural'Image (R.Total));
end;
