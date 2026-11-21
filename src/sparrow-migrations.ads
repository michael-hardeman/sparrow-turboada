with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Migrations is

  type Migration_Step is private;
  type Step_List      is array (Positive range <>) of Migration_Step;

  NO_STEPS : constant Step_List;

  function  Step        (Version : Positive; Sql : Str) return Migration_Step;
  function  Version     (Of_Step : Migration_Step)      return Positive;
  function  Sql         (Of_Step : Migration_Step)      return Str;
  procedure Check_Order (Steps : Step_List);

private

  type Text_Access is access constant Str;

  type Migration_Step is record
      Version : Positive := 1;
      Sql     : Text_Access;
    end record;

  NO_STEPS : constant Step_List (1..0) := (others => <>);

end;
