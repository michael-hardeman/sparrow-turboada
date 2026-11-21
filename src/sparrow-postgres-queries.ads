--  One call per query, and rows read by name: the everyday way to use a connection. The pipelined API in
--  Sparrow.Postgres stays underneath for throughput (many statements per round trip).
--
--     Find_User : aliased constant Postgres.Statement :=
--       Postgres.Define ("find_user", "select id, name from users where email = $1 limit $2");
--     ...
--     Queries.Query (Db, Find_User, [+Email, +Limit], Result);
--     for Row in Queries.Rows (Db, Result) loop
--        Show (Row.Integer_Value ("id"), Row.Text ("name"));
--     end loop;
--
--  Integer literals need a type to pick "+": +Long'(5), or a typed constant.
with Ada.Iterator_Interfaces;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Postgres.Queries is

   ---------------------------------------------------------------------------------------------------------------
   --  Parameters

   type Parameter is private;
   type Parameter_List is array (Positive range <>) of Parameter;

   No_Parameter_Values : constant Parameter_List;

   function "+" (Value : Str_UTF8) return Parameter;         --  text, varchar, json
   function "+" (Value : Long) return Parameter;   --  int2, int4 or int8, as the statement takes
   function "+" (Value : Integer) return Parameter;
   function "+" (Value : Boolean) return Parameter;
   function "+" (Value : Long_Float) return Parameter;          --  float4 or float8
   function Bytes (Value : Str) return Parameter;            --  bytea
   function Timestamp (Value : Unix_Microseconds) return Parameter;
   function Null_Value return Parameter;

   --  Bind Prepared with Parameters, run it and wait for its result: Result.Succeeded tells whether it worked
   --  (Result.State and Last_Failure say why not). The rows stay readable until the next query on This.
   --  Raises Connection_Error when the connection fails, or when Parameters do not fit the statement.
   procedure Query
     (This : in out Connection; Prepared : Statement; Parameters : Parameter_List; Result : in out Statement_Result);

   procedure Query (This : in out Connection; Prepared : Statement; Result : in out Statement_Result);

   ---------------------------------------------------------------------------------------------------------------
   --  Rows

   --  One row of a result. A column is named as the query names it (use AS for expressions) or numbered from
   --  1; an unknown name raises Constraint_Error. Values are total as in Sparrow.Postgres: a NULL reads as
   --  "", 0 or False.
   type Row is private;

   function Number (This : Row) return Positive;

   subtype Field_Value is Postgres.Field;
   function Field (This : Row; Column : Str) return Field_Value;
   function Field (This : Row; Column : Positive) return Field_Value;

   function Is_Null (This : Row; Column : Str) return Boolean;
   function Text (This : Row; Column : Str) return Str_UTF8;
   function Bytes (This : Row; Column : Str) return Str;
   function Integer_Value (This : Row; Column : Str) return Long;
   function Boolean_Value (This : Row; Column : Str) return Boolean;
   function Float_Value (This : Row; Column : Str) return Long_Float;
   function Timestamp_Value (This : Row; Column : Str) return Unix_Microseconds;

   function Is_Null (This : Row; Column : Positive) return Boolean;
   function Text (This : Row; Column : Positive) return Str_UTF8;
   function Bytes (This : Row; Column : Positive) return Str;
   function Integer_Value (This : Row; Column : Positive) return Long;
   function Boolean_Value (This : Row; Column : Positive) return Boolean;
   function Float_Value (This : Row; Column : Positive) return Long_Float;
   function Timestamp_Value (This : Row; Column : Positive) return Unix_Microseconds;

   function Has_Element (Position : Row) return Boolean;
   package Row_Iterators is new Ada.Iterator_Interfaces (Row, Has_Element);

   --  The rows of Result, in order, for "for Row in Rows (Db, Result) loop". This must outlive the loop.
   type Row_Walk is new Row_Iterators.Forward_Iterator with private;
   function Rows (This : Connection; Result : Statement_Result) return Row_Walk;

   ---------------------------------------------------------------------------------------------------------------
   --  Rows read one at a time, as SQLite's are: what Sparrow.Templates.Bindings.Add_Rows takes.
   --
   --     procedure Add_Rows is new Sparrow.Templates.Bindings.Add_Rows (Queries.Result_Reader);
   --     ...
   --     Query (Db, List_Posts, [+Thread], Result);
   --     declare
   --        Posts : Queries.Result_Reader := Queries.Reader (Db, Result);
   --     begin
   --        Add_Rows (Data, "posts", Posts);
   --     end;

   type Result_Reader (<>) is limited private;

   --  Before the first row of Result. This must outlive the reader.
   function Reader (This : Connection; Result : Statement_Result) return Result_Reader;

   function Next_Row (From : in out Result_Reader) return Boolean;
   function Column_Count (From : Result_Reader) return Natural;
   function Column_Name (From : Result_Reader; Column : Positive) return Str;
   function Is_Null (From : Result_Reader; Column : Positive) return Boolean;
   function Text (From : Result_Reader; Column : Positive) return Str_UTF8;   --  any type, as text

private

   type Parameter_Kind is (Text_Kind, Integer_Kind, Boolean_Kind, Float_Kind, Bytes_Kind, Timestamp_Kind,
                           Null_Kind);

   type Parameter is record
      Kind    : Parameter_Kind := Null_Kind;
      Content : Str_Unbound;   --  of text and bytes
      Whole   : Long := 0;                    --  of integers and timestamps
      Flag    : Boolean := False;
      Real    : Long_Float := 0.0;
   end record;

   No_Parameter_Values : constant Parameter_List (1 .. 0) := (others => <>);

   type Connection_View is access constant Connection;

   type Row is record
      Db       : Connection_View;
      Result   : Statement_Result;
      Position : Natural := 0;
   end record;

   type Row_Walk is new Row_Iterators.Forward_Iterator with record
      Db     : Connection_View;
      Result : Statement_Result;
   end record;

   function First (Object : Row_Walk) return Row;
   function Next  (Object : Row_Walk; Position : Row) return Row;

   type Result_Reader is record
      Db       : Connection_View;
      Result   : Statement_Result;
      Position : Natural := 0;   --  the current row; 0 before the first
   end record;

end Sparrow.Postgres.Queries;
