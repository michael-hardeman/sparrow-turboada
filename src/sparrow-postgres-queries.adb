with System;
with Text_IO;
with Unchecked_Conversion;
with Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;
with Sparrow.Times;

package body Sparrow.Postgres.Queries is

  LARGEST_PLAIN  : constant := 1.0E15;
  SMALLEST_PLAIN : constant := 1.0E-6;
  FLOAT_DIGITS   : constant := 15;

  package Float_Text is new Text_IO.Float_IO (Long_Float);

  function To_View is new Unchecked_Conversion (System.Address, Connection_View);

  function Float_Image (Number : Long_Float) return Str is
    Image : String (1..64);
    begin
      if Number = Truncation (Number) and then abs Number < LARGEST_PLAIN then
        return Encoding.Decimal_Image (Long (Number));
      elsif abs Number >= LARGEST_PLAIN or else abs Number < SMALLEST_PLAIN then
        Float_Text.Put (Image, Number, Aft => FLOAT_DIGITS, Exp => 3);
        return Trim (To_Str (Image), Both);
      end if;
      Float_Text.Put (Image, Number, Aft => FLOAT_DIGITS, Exp => 0);
      declare
        TEXT : constant Str := To_Str (Image);
        Last : Natural      := TEXT'Last;
      begin
        while TEXT (Last) = '0' and then TEXT (Last - 1) /= '.' loop Last := Last - 1; end loop;
        return Trim (TEXT (1..Last), Both);
      end;
    end;

  ----------------
  -- Parameters --
  ----------------

  function "+"        (Value : Str_UTF8)          return Parameter is
    ((Kind => Text_Kind, Content => To_Str_Unbound (Str (Value)), others => <>));
  function "+"        (Value : Long)              return Parameter is ((Kind => Integer_Kind, Whole => Value, others => <>));
  function "+"        (Value : Integer)           return Parameter is (+Long (Value));
  function "+"        (Value : Boolean)           return Parameter is ((Kind => Boolean_Kind, Flag => Value, others => <>));
  function "+"        (Value : Long_Float)        return Parameter is ((Kind => Float_Kind, Real => Value, others => <>));
  function Bytes      (Value : Str)               return Parameter is
    ((Kind => Bytes_Kind, Content => To_Str_Unbound (Value), others => <>));
  function Timestamp  (Value : Unix_Microseconds) return Parameter is
    ((Kind => Timestamp_Kind, Whole => Long (Value), others => <>));
  function Null_Value                             return Parameter is ((Kind => Null_Kind, others => <>));

  procedure Query (This       : in out Connection;
                   Prepared   : Statement;
                   Parameters : Parameter_List;
                   Result     : in out Statement_Result) is
    begin
      Bind (This, Prepared);
      for Each of Parameters loop
        case Each.Kind is
          when Text_Kind      => Add_Parameter (This, Str_UTF8 (To_Str (Each.Content)));
          when Integer_Kind   => Add_Parameter (This, Each.Whole);
          when Boolean_Kind   => Add_Parameter (This, Each.Flag);
          when Float_Kind     => Add_Parameter (This, Each.Real);
          when Bytes_Kind     => Add_Bytes     (This, To_Str (Each.Content));
          when Timestamp_Kind => Add_Timestamp (This, Unix_Microseconds (Each.Whole));
          when Null_Kind      => Add_Null      (This);
        end case;
      end loop;
      Execute (This);
      begin
        Fetch (This, Result);
      exception
        when Connection_Error =>
          Discard_Unsent (This);
          raise;
      end;
    end;

  procedure Query (This : in out Connection; Prepared : Statement; Result : in out Statement_Result) is
    begin
      Query (This, Prepared, NO_PARAMETER_VALUES, Result);
    end;

  ----------
  -- Rows --
  ----------

  function Number (This : Row) return Positive is (This.Position);

  function Field (This : Row; Column : Positive) return Field_Value is
    (Field_At (This.Db.all, This.Result, This.Position, Column));

  function Field (This : Row; Column : Str) return Field_Value is
    (declare
       POSITION : constant Natural := Column_Of (This.Db.all, This.Result, Column);
     begin
       (if POSITION = 0 then raise Constraint_Error with To_String ("the result has no column named """ & Column & """")
        else Field (This, POSITION)));

  function Is_Null         (This : Row; Column : Str)      return Boolean is
    (Is_Null (Field (This, Column)));
  function Text            (This : Row; Column : Str)      return Str_UTF8 is
    (Text (This.Db.all, Field (This, Column)));
  function Bytes           (This : Row; Column : Str)      return Str is
    (Bytes (This.Db.all, Field (This, Column)));
  function Integer_Value   (This : Row; Column : Str)      return Long is
    (Integer_Value (This.Db.all, Field (This, Column)));
  function Boolean_Value   (This : Row; Column : Str)      return Boolean is
    (Boolean_Value (This.Db.all, Field (This, Column)));
  function Float_Value     (This : Row; Column : Str)      return Long_Float is
    (Float_Value (This.Db.all, Field (This, Column)));
  function Timestamp_Value (This : Row; Column : Str)      return Unix_Microseconds is
    (Timestamp_Value (This.Db.all, Field (This, Column)));
  function Is_Null         (This : Row; Column : Positive) return Boolean is
    (Is_Null (Field (This, Column)));
  function Text            (This : Row; Column : Positive) return Str_UTF8 is
    (Text (This.Db.all, Field (This, Column)));
  function Bytes           (This : Row; Column : Positive) return Str is
    (Bytes (This.Db.all, Field (This, Column)));
  function Integer_Value   (This : Row; Column : Positive) return Long is
    (Integer_Value (This.Db.all, Field (This, Column)));
  function Boolean_Value   (This : Row; Column : Positive) return Boolean is
    (Boolean_Value (This.Db.all, Field (This, Column)));
  function Float_Value     (This : Row; Column : Positive) return Long_Float is
    (Float_Value (This.Db.all, Field (This, Column)));
  function Timestamp_Value (This : Row; Column : Positive) return Unix_Microseconds is
    (Timestamp_Value (This.Db.all, Field (This, Column)));

  function Has_Element (Position : Row) return Boolean is
    (Position.Db /= null and then Position.Position in 1..Position.Result.Row_Count);

  overriding function First (Object : Row_Walk)                return Row is
    ((Db => Object.Db, Result => Object.Result, Position => 1));
  overriding function Next  (Object : Row_Walk; Position : Row) return Row is
    ((Db => Object.Db, Result => Object.Result, Position => Position.Position + 1));

  function Rows (This : Connection; Result : Statement_Result) return Row_Walk is
    ((Db => To_View (This'Address), Result => Result));

  -------------
  -- Readers --
  -------------

  function Reader (This : Connection; Result : Statement_Result) return Result_Reader is
    ((Db => To_View (This'Address), Result => Result, Position => 0));

  function Next_Row (From : in out Result_Reader) return Boolean is
    begin
      if From.Position >= From.Result.Row_Count then return False; end if;
      From.Position := From.Position + 1;
      return True;
    end;

  function Column_Count (From : Result_Reader)                    return Natural is (From.Result.Column_Count);
  function Column_Name  (From : Result_Reader; Column : Positive) return Str is
    (Column_Name (From.Db.all, From.Result, Column));

  function Current (From : Result_Reader; Column : Positive) return Postgres.Field is
    (Field_At (From.Db.all, From.Result, Positive'Max (1, From.Position), Column));

  function Is_Null (From : Result_Reader; Column : Positive) return Boolean is
    (From.Position = 0 or else Is_Null (Current (From, Column)));

  function Text (From : Result_Reader; Column : Positive) return Str_UTF8 is
    (declare
       ITEM : constant Postgres.Field := Current (From, Column);
       DB   : Connection renames From.Db.all;
     begin
       (if From.Position = 0 or else Is_Null (ITEM) then ""
        elsif From.Result.As_Text then Postgres.Text (DB, ITEM)
        else (case Column_Type (DB, From.Result, Column) is
                when Int2_Oid | Int4_Oid | Int8_Oid => Str_UTF8 (Encoding.Decimal_Image (Integer_Value (DB, ITEM))),
                when Bool_Oid                       => (if Boolean_Value (DB, ITEM) then "true" else "false"),
                when Float4_Oid | Float8_Oid        => Str_UTF8 (Float_Image (Float_Value (DB, ITEM))),
                when Timestamptz_Oid                => Str_UTF8 (Times.Rfc3339 (Timestamp_Value (DB, ITEM))),
                when others                         => Postgres.Text (DB, ITEM))));

end;
