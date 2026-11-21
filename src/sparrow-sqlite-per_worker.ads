with Sparrow.Sqlite.Migrations;
with Sparrow.Strings;           use Sparrow.Strings;

generic
  type Worker_Index is range <>;
  Path     : Str;
  Settings : Options              := DEFAULT_OPTIONS;
  Schema   : Str                  := "";
  Steps    : Migrations.Step_List := Migrations.NO_STEPS;
package Sparrow.Sqlite.Per_Worker is

  type Reference (Element : not null access Database) is limited null record with Implicit_Dereference => Element;

  procedure Open       (Worker : Worker_Index);
  procedure Close      (Worker : Worker_Index);
  function  Connection (Worker : Worker_Index) return Reference;

end;
