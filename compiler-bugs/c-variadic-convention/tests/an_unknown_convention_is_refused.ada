-- EXPECT: error is not a convention
--  RM B.1(11): the convention_identifier names a convention.  One not
--  known was ignored, and the import took the Ada convention.
with Interfaces.C; use Interfaces.C;
procedure Main is
  function C_Close (File : int) return int
    with Import, Convention => Bogus_Convention, External_Name => "close";
begin
  null;
end Main;
