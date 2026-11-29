with Ada.Finalization;
with Ada.Iterator_Interfaces;
with System;

package Sparrow.Sqlite is
   pragma Dynamic_Library ("libsqlite3.so.0", "libsqlite3.so", "sqlite3.dll", "libsqlite3.dylib");

   Database_Error       : exception;
   Constraint_Violation : exception;

   type Open_Mode is (Read_Only, Read_Write, Create);

   type Options is record
         Mode            : Open_Mode                  := Create;
         Busy_Timeout    : Sparrow.Milliseconds := 5_000;
         Write_Ahead_Log : Boolean                    := True;
         Foreign_Keys    : Boolean                    := True;
      end record;

   DEFAULT_OPTIONS : constant Options := (others => <>);
   IN_MEMORY       : constant Str     := ":memory:";

   type Database is limited private;
   type Statement is limited private;
   type Row       is private;

   ---------------
   -- Databases --
   ---------------

   procedure Open              (This : in out Database; Path : Str; Settings : Options := DEFAULT_OPTIONS);
   procedure Close             (This : in out Database);
   procedure Run_Script        (This : in out Database; Sql : Str);
   procedure Begin_Transaction (This : in out Database; Immediate : Boolean := True);
   procedure Commit            (This : in out Database);
   procedure Rollback          (This : in out Database);
   procedure Prepare           (This : in out Database; Into : in out Statement; Sql : Str);
   function  Is_Open           (This : Database) return Boolean;
   function  Last_Insert_Id    (This : Database) return Long;
   function  Changes           (This : Database) return Natural;

   ----------------
   -- Statements --
   ----------------

   procedure Finalize  (This : in out Statement);
   procedure Bind      (This : in out Statement; Index : Positive; Value : Str_UTF8);
   procedure Bind      (This : in out Statement; Index : Positive; Value : Long);
   procedure Bind      (This : in out Statement; Index : Positive; Value : Long_Float);
   procedure Bind      (This : in out Statement; Index : Positive; Value : Boolean);
   procedure Bind_Blob (This : in out Statement; Index : Positive; Value : Str);
   procedure Bind_Null (This : in out Statement; Index : Positive);
   procedure Run       (This : in out Statement);
   procedure Reset     (This : in out Statement);
   function  Next_Row  (This : in out Statement) return Boolean;

   function Is_Prepared   (This : Statement)                    return Boolean;
   function Column_Count  (This : Statement)                    return Natural;
   function Column_Name   (This : Statement; Column : Positive) return Str;
   function Column_Index  (This : Statement; Name : Str)        return Natural;
   function Is_Null       (This : Statement; Column : Positive) return Boolean;
   function Text          (This : Statement; Column : Positive) return Str_UTF8;
   function Bytes         (This : Statement; Column : Positive) return Str;
   function Integer_Value (This : Statement; Column : Positive) return Long;
   function Float_Value   (This : Statement; Column : Positive) return Long_Float;
   function Boolean_Value (This : Statement; Column : Positive) return Boolean;
   function Is_Null       (This : Statement; Name : Str)        return Boolean;
   function Text          (This : Statement; Name : Str)        return Str_UTF8;
   function Bytes         (This : Statement; Name : Str)        return Str;
   function Integer_Value (This : Statement; Name : Str)        return Long;
   function Float_Value   (This : Statement; Name : Str)        return Long_Float;
   function Boolean_Value (This : Statement; Name : Str)        return Boolean;

   ----------
   -- Rows --
   ----------

   function Number        (This : Row)                    return Positive;
   function Is_Null       (This : Row; Column : Str)      return Boolean;
   function Text          (This : Row; Column : Str)      return Str_UTF8;
   function Bytes         (This : Row; Column : Str)      return Str;
   function Integer_Value (This : Row; Column : Str)      return Long;
   function Float_Value   (This : Row; Column : Str)      return Long_Float;
   function Boolean_Value (This : Row; Column : Str)      return Boolean;
   function Is_Null       (This : Row; Column : Positive) return Boolean;
   function Text          (This : Row; Column : Positive) return Str_UTF8;
   function Bytes         (This : Row; Column : Positive) return Str;
   function Integer_Value (This : Row; Column : Positive) return Long;
   function Float_Value   (This : Row; Column : Positive) return Long_Float;
   function Boolean_Value (This : Row; Column : Positive) return Boolean;
   function Has_Element   (Position : Row)                return Boolean;

   package Row_Iterators is new Ada.Iterator_Interfaces (Row, Has_Element);

   type Row_Walk is new Row_Iterators.Forward_Iterator with private;

   function Rows (This : in out Statement) return Row_Walk;

   ----------------
   -- Migrations --
   ----------------

   type Migration_Step is private;
   type Step_List      is array (Positive range <>) of Migration_Step;

   -- Complete, not deferred: Per_Worker's Steps defaults to it, and a deferred constant cannot be named there (7.4.3).
   NO_STEPS : constant Step_List (1..0) := (others => <>);

   function  Step             (Version : Positive; Sql : Str) return Migration_Step;
   function  Schema_Version   (This : in out Database) return Natural;
   procedure Apply_Migrations (This : in out Database; Steps : Step_List);

   ----------------
   -- Per_Worker --
   ----------------

   -- One database per worker task, for Run's workers: Open (Worker) connects and migrates, Connection (Worker) is it.
   generic
      type Worker_Index is range <>;
      Path     : Str;
      Settings : Options   := DEFAULT_OPTIONS;
      Schema   : Str       := "";
      Steps    : Step_List := NO_STEPS;
   package Per_Worker is

      type Reference (Element : not null access Database) is limited null record with Implicit_Dereference => Element;

      procedure Open       (Worker : Worker_Index);
      procedure Close      (Worker : Worker_Index);
      function  Connection (Worker : Worker_Index) return Reference;

   end;

private
   type Database is new Ada.Finalization.Limited_Controlled with record
         Handle : System.Address := System.Null_Address;
      end record;

   type Statement is new Ada.Finalization.Limited_Controlled with record
         Handle  : System.Address := System.Null_Address;
         Has_Row : Boolean        := False;
      end record;

   type Statement_View is access all Statement;

   type Row is record
         Source   : Statement_View;
         Position : Natural := 0;
      end record;

   type Row_Walk is new Row_Iterators.Forward_Iterator with record
         Source : Statement_View;
      end record;

   procedure Finalize (This : in out Database);
   function  First    (Object : Row_Walk)                return Row;
   function  Next     (Object : Row_Walk; Position : Row) return Row;

   type Migration_Text is access constant Str;

   type Migration_Step is record
         Version : Positive := 1;
         Sql     : Migration_Text;
      end record;


end;
