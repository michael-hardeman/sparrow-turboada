with Sparrow.Encoding;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Sqlite.Migrations is

  BOOKKEEPING : constant Str :=
    "CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY, applied INTEGER NOT NULL)";
  RECORD_STEP : constant Str :=
    "INSERT INTO schema_migrations (version, applied) VALUES (?1, CAST(strftime('%s', 'now') AS INTEGER))";
  HAS_TABLE   : constant Str := "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name = 'schema_migrations'";
  LAST_STEP   : constant Str := "SELECT coalesce(max(version), 0) FROM schema_migrations";

  function Image (Value : Natural) return Str is (Encoding.Decimal_Image (Long (Value)));

  function Count_Of (This : in out Database; Sql : Str) return Natural is
    Query : Statement;
    begin
      Prepare (This, Query, Sql);
      return (if Next_Row (Query) then Natural (Integer_Value (Query, 1)) else 0);
    end;

  function Version (This : in out Database) return Natural is
    (if Count_Of (This, HAS_TABLE) = 0 then 0 else Count_Of (This, LAST_STEP));

  procedure Run_Step (This : in out Database; Each : Migration_Step) is
    NUMBER    : constant Positive := Sparrow.Migrations.Version (Each);
    Record_It : Statement;
    begin
      begin
        Run_Script (This, Sparrow.Migrations.Sql (Each));
      exception
        when Error : Database_Error | Constraint_Violation =>
          raise Database_Error with "migration " & To_String (Image (NUMBER)) & ": " & Exception_Message (Error);
      end;
      Prepare (This, Record_It, RECORD_STEP);
      Bind (Record_It, 1, Long (NUMBER));
      Run (Record_It);
    end;

  procedure Apply (This : in out Database; Steps : Step_List) is
    Current : Natural;
    begin
      Sparrow.Migrations.Check_Order (Steps);
      Begin_Transaction (This, Immediate => True);
      begin
        Run_Script (This, BOOKKEEPING);
        Current := Count_Of (This, LAST_STEP);
        for Each of Steps loop
          if Sparrow.Migrations.Version (Each) > Current then Run_Step (This, Each); end if;
        end loop;
        Commit (This);
      exception
        when others =>
          Rollback (This);
          raise;
      end;
    end;

end;
