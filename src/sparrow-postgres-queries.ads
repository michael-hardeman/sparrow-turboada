with Ada.Iterator_Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Postgres.Queries is

  ----------------
  -- Parameters --
  ----------------

  type Parameter      is private;
  type Parameter_List is array (Positive range <>) of Parameter;

  NO_PARAMETER_VALUES : constant Parameter_List;

  function "+"        (Value : Str_UTF8)          return Parameter;
  function "+"        (Value : Long)              return Parameter;
  function "+"        (Value : Integer)           return Parameter;
  function "+"        (Value : Boolean)           return Parameter;
  function "+"        (Value : Long_Float)        return Parameter;
  function Bytes      (Value : Str)               return Parameter;
  function Timestamp  (Value : Unix_Microseconds) return Parameter;
  function Null_Value                             return Parameter;

  procedure Query (This       : in out Connection;
                   Prepared   : Statement;
                   Parameters : Parameter_List;
                   Result     : in out Statement_Result);

  procedure Query (This : in out Connection; Prepared : Statement; Result : in out Statement_Result);

  ----------
  -- Rows --
  ----------

  type Row is private;

  subtype Field_Value is Postgres.Field;

  function Number          (This : Row)                    return Positive;
  function Field           (This : Row; Column : Str)      return Field_Value;
  function Is_Null         (This : Row; Column : Str)      return Boolean;
  function Text            (This : Row; Column : Str)      return Str_UTF8;
  function Bytes           (This : Row; Column : Str)      return Str;
  function Integer_Value   (This : Row; Column : Str)      return Long;
  function Boolean_Value   (This : Row; Column : Str)      return Boolean;
  function Float_Value     (This : Row; Column : Str)      return Long_Float;
  function Timestamp_Value (This : Row; Column : Str)      return Unix_Microseconds;
  function Field           (This : Row; Column : Positive) return Field_Value;
  function Is_Null         (This : Row; Column : Positive) return Boolean;
  function Text            (This : Row; Column : Positive) return Str_UTF8;
  function Bytes           (This : Row; Column : Positive) return Str;
  function Integer_Value   (This : Row; Column : Positive) return Long;
  function Boolean_Value   (This : Row; Column : Positive) return Boolean;
  function Float_Value     (This : Row; Column : Positive) return Long_Float;
  function Timestamp_Value (This : Row; Column : Positive) return Unix_Microseconds;

  function Has_Element (Position : Row) return Boolean;

  package Row_Iterators is new Ada.Iterator_Interfaces (Row, Has_Element);

  type Row_Walk is new Row_Iterators.Forward_Iterator with private;

  function Rows (This : Connection; Result : Statement_Result) return Row_Walk;

  -------------
  -- Readers --
  -------------

  type Result_Reader (<>) is limited private;

  function Reader       (This : Connection; Result : Statement_Result) return Result_Reader;
  function Next_Row     (From : in out Result_Reader)                  return Boolean;
  function Column_Count (From : Result_Reader)                         return Natural;
  function Column_Name  (From : Result_Reader; Column : Positive)      return Str;
  function Is_Null      (From : Result_Reader; Column : Positive)      return Boolean;
  function Text         (From : Result_Reader; Column : Positive)      return Str_UTF8;

private

  type Parameter_Kind is (Text_Kind, Integer_Kind, Boolean_Kind, Float_Kind, Bytes_Kind, Timestamp_Kind, Null_Kind);

  type Parameter is record
      Kind    : Parameter_Kind := Null_Kind;
      Content : Str_Unbound;
      Whole   : Long           := 0;
      Flag    : Boolean        := False;
      Real    : Long_Float     := 0.0;
    end record;

  NO_PARAMETER_VALUES : constant Parameter_List (1..0) := (others => <>);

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

  overriding function First (Object : Row_Walk)                return Row;
  overriding function Next  (Object : Row_Walk; Position : Row) return Row;

  type Result_Reader is record
      Db       : Connection_View;
      Result   : Statement_Result;
      Position : Natural := 0;
    end record;

end;
