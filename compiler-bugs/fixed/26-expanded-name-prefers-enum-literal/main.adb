--  Expected output: "posted". P declares the enumeration literal Post and the procedure Post (Text : String); the
--  call's argument selects the procedure (RM 8.6). Through an expanded name TurboAda takes the literal:
--  main.adb:9:10: error: this prefix has type 'Method', which is not an array, a subprogram, or an entry, so it
--  cannot take arguments
--  With "use P;" and a direct "Post (...)" it compiles and runs.
with P;
procedure Main is
begin
   P.Post ("posted");
end;
