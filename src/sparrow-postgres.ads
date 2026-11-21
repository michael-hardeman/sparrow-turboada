with Interfaces; use Interfaces;
with System;
with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Postgres_Wire;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times; use Sparrow.Times;

package Sparrow.Postgres is

  pragma Dynamic_Library ("libpq.so.5", "libpq.so", "libpq.dll", "libpq.5.dylib");

  Connection_Error : exception;

  type Type_Oid is new Unsigned_32;

  BOOL_OID        : constant Type_Oid := 16;
  BYTEA_OID       : constant Type_Oid := 17;
  INT8_OID        : constant Type_Oid := 20;
  INT2_OID        : constant Type_Oid := 21;
  INT4_OID        : constant Type_Oid := 23;
  TEXT_OID        : constant Type_Oid := 25;
  JSON_OID        : constant Type_Oid := 114;
  FLOAT4_OID      : constant Type_Oid := 700;
  FLOAT8_OID      : constant Type_Oid := 701;
  TIMESTAMPTZ_OID : constant Type_Oid := 1184;
  BOOL_ARRAY_OID  : constant Type_Oid := 1000;
  INT4_ARRAY_OID  : constant Type_Oid := 1007;
  TEXT_ARRAY_OID  : constant Type_Oid := 1009;
  INT8_ARRAY_OID  : constant Type_Oid := 1016;

  subtype Parameter_Total is Natural range 0..2 ** 16 - 1;
  subtype Sql_State       is Str (1..5);

  type Type_Oid_Array is array (Positive range <>) of Type_Oid;

  NO_PARAMETERS         : constant Type_Oid_Array (1..0) := (others => 0);
  NO_STATE              : constant Sql_State             := "     ";
  UNIQUE_VIOLATION      : constant Sql_State             := "23505";
  FOREIGN_KEY_VIOLATION : constant Sql_State             := "23503";
  NOT_NULL_VIOLATION    : constant Sql_State             := "23502";
  CHECK_VIOLATION       : constant Sql_State             := "23514";
  SERIALIZATION_FAILURE : constant Sql_State             := "40001";

  type Statement (Name_Length, Text_Length : Positive; Parameter_Count : Parameter_Total) is record
      Name            : Str (1..Name_Length);
      Text            : Str (1..Text_Length);
      Parameter_Types : Type_Oid_Array (1..Parameter_Count);
    end record;

  type Statement_Access is access constant Statement;
  type Statement_List   is array (Positive range <>) of Statement_Access;

  type Statement_Result is record
      Succeeded     : Boolean   := False;
      State         : Sql_State := NO_STATE;
      First_Field   : Positive  := 1;
      Row_Count     : Natural   := 0;
      Column_Count  : Natural   := 0;
      Affected_Rows : Natural   := 0;
      First_Name    : Natural   := 0;
      As_Text       : Boolean   := False;
    end record;

  type Result_Array is array (Positive range <>) of Statement_Result;
  type Field        is private;
  type Connection   is limited private;

  function Define (Name, Text : Str; Parameter_Types : Type_Oid_Array := NO_PARAMETERS) return Statement is
    (Name_Length     => Name'Length,
     Text_Length     => Text'Length,
     Parameter_Count => Parameter_Types'Length,
     Name            => Slid (Name),
     Text            => Slid (Text),
     Parameter_Types => Parameter_Types);

  ----------------
  -- Connection --
  ----------------

  procedure Connect      (This : in out Connection; Url : Str);
  procedure Disconnect   (This : in out Connection);
  procedure Prepare      (This : in out Connection; Query : Statement);
  procedure Prepare      (This : in out Connection; Queries : Statement_List);
  procedure Run_Script   (This : in out Connection; Sql : Str; Result : in out Statement_Result);
  function  Is_Connected (This : Connection) return Boolean;
  function  Last_Failure (This : Connection) return Str;

  --------------
  -- Pipeline --
  --------------

  procedure Bind             (This : in out Connection; Query : Statement);
  procedure Add_Parameter    (This : in out Connection; Value : Str_UTF8);
  procedure Add_Parameter    (This : in out Connection; Value : Long);
  procedure Add_Parameter    (This : in out Connection; Value : Boolean);
  procedure Add_Parameter    (This : in out Connection; Value : Long_Float);
  procedure Add_Bytes        (This : in out Connection; Value : Str);
  procedure Add_Timestamp    (This : in out Connection; Value : Unix_Microseconds);
  procedure Add_Null         (This : in out Connection);
  procedure Begin_Array      (This : in out Connection; Element_Type : Type_Oid; Count : Natural);
  procedure Add_Element      (This : in out Connection; Value : Str_UTF8);
  procedure Add_Element      (This : in out Connection; Value : Long);
  procedure End_Array        (This : in out Connection);
  procedure Execute          (This : in out Connection);
  procedure Sync             (This : in out Connection);
  procedure Flush            (This : in out Connection);
  procedure Discard_Unsent   (This : in out Connection);
  procedure Read_Results     (This : in out Connection; Results : in out Result_Array; Keep_Earlier : Boolean := False);
  procedure Fetch            (This : in out Connection; Result : in out Statement_Result);
  procedure Try_Flush        (This : in out Connection; Sent : in out Boolean);
  procedure Try_Read_Results (This         : in out Connection;
                              Results      : in out Result_Array;
                              Received     : in out Boolean;
                              Keep_Earlier : Boolean := False);

  ------------
  -- Values --
  ------------

  function Field_At        (This : Connection; Result : Statement_Result; Row, Column : Positive)    return Field;
  function Field_At        (This : Connection; Result : Statement_Result; Row : Positive; Column : Str) return Field;
  function Column_Of       (This : Connection; Result : Statement_Result; Name : Str)                return Natural;
  function Column_Name     (This : Connection; Result : Statement_Result; Column : Positive)         return Str;
  function Column_Type     (This : Connection; Result : Statement_Result; Column : Positive)         return Type_Oid;
  function Is_Null         (Item : Field)                                                            return Boolean;
  function Text            (This : Connection; Item : Field)                                         return Str_UTF8;
  function Bytes           (This : Connection; Item : Field)                                         return Str;
  function Integer_Value   (This : Connection; Item : Field)                                         return Long;
  function Boolean_Value   (This : Connection; Item : Field)                                         return Boolean;
  function Float_Value     (This : Connection; Item : Field)                                         return Long_Float;
  function Timestamp_Value (This : Connection; Item : Field)                                         return Unix_Microseconds;
  function Element_Count   (This : Connection; Item : Field)                                         return Natural;
  function Element         (This : Connection; Item : Field; Index : Positive)                       return Field;

private

  REASON_CAPACITY : constant := 512;

  type Field                 is new Postgres_Wire.Field;
  type Field_Array           is array (Positive range <>) of Field;
  type Field_Array_Access    is access Field_Array;
  type Type_Oid_Array_Access is access Type_Oid_Array;

  type Connection is limited record
      Handle             : System.Address                  := System.Null_Address;
      Outgoing           : Buffer;
      Incoming           : Buffer;
      Fields             : Field_Array_Access;
      Field_Count        : Natural                         := 0;
      Array_Start        : Positive                        := 1;
      Parameters_Missing : Natural                         := 0;
      Bound_Types        : Type_Oid_Array_Access;
      Bound_Count        : Natural                         := 0;
      Element_Type       : Type_Oid                        := 0;
      Elements_Missing   : Natural                         := 0;
      Reason             : Str (1..REASON_CAPACITY)        := (others => ' ');
      Reason_Length      : Natural range 0..REASON_CAPACITY := 0;
      Described          : Buffer;
    end record;

  use type System.Address;

  function Is_Null      (Item : Field)      return Boolean is (Postgres_Wire.Is_Null (Postgres_Wire.Field (Item)));
  function Is_Connected (This : Connection) return Boolean is (This.Handle /= System.Null_Address);

end;
