with Sparrow.Migrations;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Postgres.Migrations is

  Migration_Error : exception;

  subtype Migration_Step is Sparrow.Migrations.Migration_Step;
  subtype Step_List      is Sparrow.Migrations.Step_List;

  NO_STEPS : constant Step_List := Sparrow.Migrations.NO_STEPS;

  function  Step    (Version : Positive; Sql : Str) return Migration_Step renames Sparrow.Migrations.Step;
  function  Version (This : in out Connection)      return Natural;
  procedure Apply   (This : in out Connection; Steps : Step_List);

end;
