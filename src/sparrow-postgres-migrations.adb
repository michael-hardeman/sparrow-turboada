with Sparrow.Encoding;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Postgres.Migrations is

  LOCK_KEY    : constant Str := "8318268811227849076";
  BOOKKEEPING : constant Str :=
    "CREATE TABLE IF NOT EXISTS schema_migrations (version bigint PRIMARY KEY, applied timestamptz NOT NULL DEFAULT now())";

  function Image (Value : Natural) return Str is (Encoding.Decimal_Image (Long (Value)));

  procedure Must (This : in out Connection; Sql, What : Str) is
    Result : Statement_Result;
    begin
      Run_Script (This, Sql, Result);
      if not Result.Succeeded then
        declare
          REASON : constant Str := Last_Failure (This);
        begin
          Run_Script (This, "ROLLBACK", Result);
          raise Migration_Error with To_String (What & ": " & REASON);
        end;
      end if;
    end;

  function Scalar (This : in out Connection; Sql : Str) return Natural is
    Result : Statement_Result;
    begin
      Run_Script (This, Sql, Result);
      if not Result.Succeeded or else Result.Row_Count = 0 then return 0; end if;
      return Natural (Value (Str (Text (This, Field_At (This, Result, 1, 1)))));
    end;

  function Version (This : in out Connection) return Natural is
    (Scalar (This, "SELECT coalesce((SELECT max(version) FROM schema_migrations), 0)::text"
                   & Str'(" WHERE to_regclass('schema_migrations') IS NOT NULL")));

  procedure Apply (This : in out Connection; Steps : Step_List) is
    Current : Natural;
    begin
      Sparrow.Migrations.Check_Order (Steps);
      Must (This, "BEGIN; SELECT pg_advisory_xact_lock(" & LOCK_KEY & ")", "migrations: take the lock");
      Must (This, BOOKKEEPING, "migrations: create schema_migrations");
      Current := Scalar (This, "SELECT coalesce(max(version), 0)::text FROM schema_migrations");
      for Each of Steps loop
        declare
          NUMBER : constant Positive := Sparrow.Migrations.Version (Each);
        begin
          if NUMBER > Current then
            Must (This, Sparrow.Migrations.Sql (Each), "migration " & Image (NUMBER));
            Must (This, "INSERT INTO schema_migrations (version) VALUES (" & Image (NUMBER) & ")", "migration " & Image (NUMBER));
          end if;
        end;
      end loop;
      Must (This, "COMMIT", "migrations: commit");
    end;

end;
