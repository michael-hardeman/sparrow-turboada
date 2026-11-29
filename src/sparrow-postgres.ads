with Interfaces; use Interfaces;
with System;
with Ada.Iterator_Interfaces;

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

   NO_STATEMENTS : constant Statement_List := (1..0 => null);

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

   function Define (Name, Text : Str; Parameter_Types : Type_Oid_Array := NO_PARAMETERS) return Statement
      is (Name_Length     => Name'Length,
          Text_Length     => Text'Length,
          Parameter_Count => Parameter_Types'Length,
          Name            => Name,
          Text            => Text,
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

   function Number          (This : Row)                    return Positive;
   function Field_At           (This : Row; Column : Str)      return Field;
   function Is_Null         (This : Row; Column : Str)      return Boolean;
   function Text            (This : Row; Column : Str)      return Str_UTF8;
   function Bytes           (This : Row; Column : Str)      return Str;
   function Integer_Value   (This : Row; Column : Str)      return Long;
   function Boolean_Value   (This : Row; Column : Str)      return Boolean;
   function Float_Value     (This : Row; Column : Str)      return Long_Float;
   function Timestamp_Value (This : Row; Column : Str)      return Unix_Microseconds;
   function Field_At           (This : Row; Column : Positive) return Field;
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

   -- Made only by Reader, and not copied.
   type Result_Reader (<>) is limited private;

   function Reader       (This : Connection; Result : Statement_Result) return Result_Reader;
   function Next_Row     (From : in out Result_Reader)                  return Boolean;
   function Column_Count (From : Result_Reader)                         return Natural;
   function Column_Name  (From : Result_Reader; Column : Positive)      return Str;
   function Is_Null      (From : Result_Reader; Column : Positive)      return Boolean;
   function Text         (From : Result_Reader; Column : Positive)      return Str_UTF8;

   ----------------
   -- Migrations --
   ----------------

   Migration_Error : exception;

   type Migration_Step is private;
   type Step_List      is array (Positive range <>) of Migration_Step;

   -- Complete, not deferred: Per_Worker's Steps defaults to it, and a deferred constant cannot be named there (7.4.3).
   NO_STEPS : constant Step_List (1..0) := (others => <>);

   function  Step             (Version : Positive; Sql : Str) return Migration_Step;
   function  Schema_Version   (This : in out Connection) return Natural;
   procedure Apply_Migrations (This : in out Connection; Steps : Step_List);

   ----------------
   -- Per_Worker --
   ----------------

   -- One connection per worker task, for Run's workers: Open (Worker) connects, migrates and prepares Statements;
   -- Connection (Worker) is it, connected again first when it was lost.
   generic
      type Worker_Index is range <>;
      with function Url return Str;
      Steps      : Step_List      := NO_STEPS;
      Statements : Statement_List := NO_STATEMENTS;
   package Per_Worker is

      type Reference (Element : not null access Connection) is limited null record
         with Implicit_Dereference => Element;

      procedure Open       (Worker : Worker_Index);
      procedure Close      (Worker : Worker_Index);
      function  Connection (Worker : Worker_Index) return Reference;
      function  Is_Ready   (Worker : Worker_Index) return Boolean;

   end;

private

   -- The wire format of results: fields are spans of the received bytes.
   package Postgres_Wire is

      NULL_LENGTH       : constant := -1;
      MAX_BUFFER_LENGTH : constant := 2 ** 30;

      type Field is record
            Position : Positive                                := 1;
            Length   : Integer range NULL_LENGTH..Integer'Last := NULL_LENGTH;
         end record;

      NULL_FIELD : constant Field := (Position => 1, Length => NULL_LENGTH);

      function Framed  (Data : Str)               return Boolean is (Data'First = 1 and then Data'Last in 0..MAX_BUFFER_LENGTH);
      function Is_Null (Item : Field)             return Boolean is (Item.Length = NULL_LENGTH);
      function Inside  (Data : Str; Item : Field) return Boolean
         is (Item.Length >= 0 and then Item.Position >= Data'First and then Item.Length <= Data'Last - Item.Position + 1);

      -----------
      -- Frame --
      -----------

      function Word  (Data : Str; Position : Positive) return Unsigned_32;
      function Short (Data : Str; Position : Positive) return Natural;

      procedure Next_Column (Data     : Str;
                             Last     : Natural;
                             Position : in out Positive;
                             Item     : in out Field;
                             Valid    : in out Boolean);

      function Error_Field (Data : Str; First : Positive; Last : Natural; Code : Char) return Str;

      ------------
      -- Values --
      ------------

      function Text          (Data : Str; Item : Field)                    return Str;
      function Integer_Value (Data : Str; Item : Field)                    return Long;
      function Boolean_Value (Data : Str; Item : Field)                    return Boolean;
      function Float_Value   (Data : Str; Item : Field)                    return Long_Float;
      function Element_Count (Data : Str; Item : Field)                    return Natural;
      function Element       (Data : Str; Item : Field; Index : Positive) return Field;

   end;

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

   type Migration_Text is access constant Str;

   type Migration_Step is record
         Version : Positive := 1;
         Sql     : Migration_Text;
      end record;


end;
