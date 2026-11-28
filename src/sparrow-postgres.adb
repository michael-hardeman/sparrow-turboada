with Interfaces.C;
with Unchecked_Conversion;
with Unchecked_Deallocation;
with System;
with Text_IO;

package body Sparrow.Postgres is

   package body Postgres_Wire is

      ARRAY_HEADER : constant := 20;

      function To_Float      is new Unchecked_Conversion (Unsigned_32, Float);
      function To_Long_Float is new Unchecked_Conversion (Unsigned_64, Long_Float);

      -----------
      -- Frame --
      -----------

      function Byte (Data : Str; Position : Positive) return Unsigned_32 is (Unsigned_32 (Char'Pos (Data (Position))));

      function Word (Data : Str; Position : Positive) return Unsigned_32
         is (Shift_Left (Byte (Data, Position), 24) or Shift_Left (Byte (Data, Position + 1), 16)
               or Shift_Left (Byte (Data, Position + 2), 8) or Byte (Data, Position + 3));

      function Double_Word (Data : Str; Position : Positive) return Unsigned_64
         is (Shift_Left (Unsigned_64 (Word (Data, Position)), 32) or Unsigned_64 (Word (Data, Position + 4)));

      function Short (Data : Str; Position : Positive) return Natural
         is (Natural (Byte (Data, Position)) * 256 + Natural (Byte (Data, Position + 1)));

      function Signed_Word (Data : Str; Position : Positive) return Long
         is (declare
               VALUE : constant Unsigned_32 := Word (Data, Position);
             begin
               Long (VALUE) - (if VALUE >= 2 ** 31 then 2 ** 32 else 0));

      procedure Next_Column (Data     : Str;
                             Last     : Natural;
                             Position : in out Positive;
                             Item     : in out Field;
                             Valid    : in out Boolean) is
         begin
            Item  := NULL_FIELD;
            Valid := False;
            if Last >= 4 and then Position <= Last - 3 then
               declare
                  LENGTH : constant Long := Signed_Word (Data, Position);
               begin
                  if LENGTH >= NULL_LENGTH and then LENGTH <= Long (Last - (Position + 4) + 1) then
                     Item     := (Position => Position + 4, Length => Integer (LENGTH));
                     Position := Position + 4 + Integer'Max (Item.Length, 0);
                     Valid    := True;
                  end if;
               end;
            end if;
         end;

      function Error_Field (Data : Str; First : Positive; Last : Natural; Code : Char) return Str is
         Position : Positive := First;
         begin
            while Position <= Last and then Data (Position) /= NUL loop
               declare
                  Terminator : Positive := Position + 1;
               begin
                  while Terminator <= Last and then Data (Terminator) /= NUL loop Terminator := Terminator + 1; end loop;
                  if Data (Position) = Code then return Data (Position + 1..Terminator - 1); end if;
                  exit when Terminator >= Last;
                  Position := Terminator + 1;
               end;
            end loop;
            return "";
         end;

      ------------
      -- Values --
      ------------

      function Text (Data : Str; Item : Field) return Str
         is (if Inside (Data, Item) then Str'(Data (Item.Position..Item.Position + Item.Length - 1)) else "");

      function Integer_Value (Data : Str; Item : Field) return Long
         is (if not Inside (Data, Item) then 0
             else (case Item.Length is
                     when 2      => (declare
                                       VALUE : constant Natural := Short (Data, Item.Position);
                                     begin
                                       Long (VALUE) - (if VALUE >= 2 ** 15 then 2 ** 16 else 0)),
                     when 4      => Signed_Word (Data, Item.Position),
                     when 8      => (declare
                                       BITS : constant Unsigned_64 := Double_Word (Data, Item.Position);
                                     begin
                                       (if BITS >= 2 ** 63 then -Long (not BITS) - 1 else Long (BITS))),
                     when others => 0));

      function Boolean_Value (Data : Str; Item : Field) return Boolean
         is (Inside (Data, Item) and then Item.Length >= 1 and then Data (Item.Position) /= NUL);

      function Float_Value (Data : Str; Item : Field) return Long_Float is
         begin
            if not Inside (Data, Item) then return 0.0; end if;
            case Item.Length is
               when 4 =>
                  declare
                     VALUE : constant Float := To_Float (Word (Data, Item.Position));
                  begin
                     return (if VALUE'Valid then Long_Float (VALUE) else 0.0);
                  end;
               when 8 =>
                  declare
                     VALUE : constant Long_Float := To_Long_Float (Double_Word (Data, Item.Position));
                  begin
                     return (if VALUE'Valid then VALUE else 0.0);
                  end;
               when others => return 0.0;
            end case;
         end;

      ------------
      -- Arrays --
      ------------

      function Element_Count (Data : Str; Item : Field) return Natural
         is (if not Inside (Data, Item) or else Item.Length < ARRAY_HEADER or else Word (Data, Item.Position) = 0 then 0
             else Natural (Unsigned_32'Min (Word (Data, Item.Position + 12), Unsigned_32 (Natural'Last))));

      function Element (Data : Str; Item : Field; Index : Positive) return Field is
         Position : Positive;
         Current  : Field;
         Valid    : Boolean;
         begin
            if not Inside (Data, Item) or else Item.Length < ARRAY_HEADER then return NULL_FIELD; end if;
            Position := Item.Position + ARRAY_HEADER;
            for Count in 1..Index loop
               Next_Column (Data, Item.Position + Item.Length - 1, Position, Current, Valid);
               if not Valid then return NULL_FIELD; end if;
            end loop;
            return Current;
         end;

   end;

   use Interfaces.C;

   subtype Handle is System.Address;

   type Address_Array is array (Positive range <>) of aliased System.Address with Convention => C;
   type Int_Array     is array (Positive range <>) of aliased int            with Convention => C;
   type Oid_Array     is array (Positive range <>) of aliased unsigned       with Convention => C;

   type Option is record
         Keyword, Environment_Name, Compiled_Default, Value, Label, Display : System.Address;
         Display_Size                                                      : int;
      end record with Convention => C;

   type Option_Array        is array (Natural) of Option with Convention => C;
   type Option_Array_Access is access all Option_Array with Convention => C;

   MAX_FIELDS          : constant := 2 ** 26;
   FIRST_FIELDS        : constant := 4096;
   FIRST_BOUND_TYPES   : constant := 16;
   POSTGRES_EPOCH      : constant := 946_684_800_000_000;
   MINIMUM_LIBPQ       : constant := 16_00_00;
   NULL_LENGTH         : constant := 16#FFFF_FFFF#;
   EXECUTE_COMMAND     : constant Char := 'E';
   SYNC_COMMAND        : constant Char := 'S';
   CONNECTION_OK       : constant := 0;
   PGRES_EMPTY_QUERY   : constant := 0;
   PGRES_COMMAND_OK    : constant := 1;
   PGRES_TUPLES_OK     : constant := 2;
   PGRES_FATAL_ERROR   : constant := 7;
   PGRES_PIPELINE_SYNC : constant := 10;
   PG_DIAG_SQLSTATE    : constant := Char'Pos ('C');
   PG_DIAG_MESSAGE     : constant := Char'Pos ('M');
   BINARY_FORMAT       : constant := 1;

   procedure Free is new Unchecked_Deallocation (Field_Array, Field_Array_Access);
   procedure Free is new Unchecked_Deallocation (Type_Oid_Array, Type_Oid_Array_Access);

   -----------
   -- Libpq --
   -----------

   function PQlibVersion        return int
      with Import, Convention => C, External_Name => "PQlibVersion";
   function PQconnectdbParams   (Keywords, Values : System.Address; Expand_Dbname : int)                return Handle
      with Import, Convention => C, External_Name => "PQconnectdbParams";
   function PQstatus            (Connection : Handle)                                                   return int
      with Import, Convention => C, External_Name => "PQstatus";
   function PQerrorMessage      (Connection : Handle)                                                   return System.Address
      with Import, Convention => C, External_Name => "PQerrorMessage";
   function PQprepare           (Connection : Handle; Name, Query : Str; Count : int; Types : System.Address) return Handle
      with Import, Convention => C, External_Name => "PQprepare";
   function PQexec              (Connection : Handle; Query : Str)                                      return Handle
      with Import, Convention => C, External_Name => "PQexec";
   function PQenterPipelineMode (Connection : Handle)                                                   return int
      with Import, Convention => C, External_Name => "PQenterPipelineMode";
   function PQexitPipelineMode  (Connection : Handle)                                                   return int
      with Import, Convention => C, External_Name => "PQexitPipelineMode";
   function PQsendQueryPrepared (Connection                       : Handle;
                                 Name                             : System.Address;
                                 Count                            : int;
                                 Values, Lengths, Formats         : System.Address;
                                 Result_Format                    : int) return int
      with Import, Convention => C, External_Name => "PQsendQueryPrepared";
   function PQpipelineSync      (Connection : Handle)                                                   return int
      with Import, Convention => C, External_Name => "PQpipelineSync";
   function PQflush             (Connection : Handle)                                                   return int
      with Import, Convention => C, External_Name => "PQflush";
   function PQgetResult         (Connection : Handle)                                                   return Handle
      with Import, Convention => C, External_Name => "PQgetResult";
   function PQresultStatus      (Result : Handle)                                                       return int
      with Import, Convention => C, External_Name => "PQresultStatus";
   function PQresultErrorField  (Result : Handle; Code : int)                                           return System.Address
      with Import, Convention => C, External_Name => "PQresultErrorField";
   function PQntuples           (Result : Handle)                                                       return int
      with Import, Convention => C, External_Name => "PQntuples";
   function PQnfields           (Result : Handle)                                                       return int
      with Import, Convention => C, External_Name => "PQnfields";
   function PQfname             (Result : Handle; Column : int)                                         return System.Address
      with Import, Convention => C, External_Name => "PQfname";
   function PQdescribePrepared  (Connection : Handle; Name : Str)                                       return Handle
      with Import, Convention => C, External_Name => "PQdescribePrepared";
   function PQnparams           (Result : Handle)                                                       return int
      with Import, Convention => C, External_Name => "PQnparams";
   function PQftype             (Result : Handle; Column : int)                                         return unsigned
      with Import, Convention => C, External_Name => "PQftype";
   function PQparamtype         (Result : Handle; Index : int)                                          return unsigned
      with Import, Convention => C, External_Name => "PQparamtype";
   function PQgetisnull         (Result : Handle; Row, Column : int)                                    return int
      with Import, Convention => C, External_Name => "PQgetisnull";
   function PQgetlength         (Result : Handle; Row, Column : int)                                    return int
      with Import, Convention => C, External_Name => "PQgetlength";
   function PQgetvalue          (Result : Handle; Row, Column : int)                                    return System.Address
      with Import, Convention => C, External_Name => "PQgetvalue";
   function PQcmdTuples         (Result : Handle)                                                       return System.Address
      with Import, Convention => C, External_Name => "PQcmdTuples";
   function PQconninfoParse     (Text : System.Address; Error : access System.Address)                  return Option_Array_Access
      with Import, Convention => C, External_Name => "PQconninfoParse";

   procedure PQfinish       (Connection : Handle)          with Import, Convention => C, External_Name => "PQfinish";
   procedure PQclear        (Result : Handle)              with Import, Convention => C, External_Name => "PQclear";
   procedure PQconninfoFree (Options : Option_Array_Access) with Import, Convention => C, External_Name => "PQconninfoFree";
   procedure PQfreemem      (Item : System.Address)        with Import, Convention => C, External_Name => "PQfreemem";

   --------------
   -- Failures --
   --------------

   function Has_Nul (Text : Str) return Boolean is (for some Symbol of Text => Symbol = NUL);

   function Clip (Text : Str) return Str
      is (if Text'Length <= REASON_CAPACITY then Text else "..." & Text (Text'Last - (REASON_CAPACITY - 4)..Text'Last));

   function Trimmed (Text : Str) return Str is
      Last : Natural := Text'Last;
      begin
         while Last >= Text'First and then Text (Last) in LF | CR | ' ' loop Last := Last - 1; end loop;
         return Text (Text'First..Last);
      end;

   procedure Remember (This : in out Connection; Message : Str) is
      KEPT : constant Str := Clip (Trimmed (Message));
      begin
         This.Reason (1..KEPT'Length) := KEPT;
         This.Reason_Length           := KEPT'Length;
      end;

   procedure Fail (This : in out Connection; Message : Str) is
      begin
         Remember (This, Message);
         raise Connection_Error with To_String (Clip (Trimmed (Message)));
      end;

   procedure Fail_From_Library (This : in out Connection; What : Str) is
      begin
         Fail (This, What & ": " & Trimmed (From_C (PQerrorMessage (This.Handle))));
      end;

   procedure Require_Connection (This : in out Connection) is
      begin
         if This.Handle = System.Null_Address then Fail (This, "not connected"); end if;
      end;

   function Last_Failure (This : Connection) return Str is (This.Reason (1..This.Reason_Length));

   ----------------
   -- Connection --
   ----------------

   function Wants_System_Roots (Url : Str) return Boolean is
      Error   : aliased System.Address := System.Null_Address;
      OPTIONS : constant Option_Array_Access := PQconninfoParse (Url'Address, Error'Access);
      Mode    : Boolean := False;
      Roots   : Boolean := False;
      Index   : Natural := 0;
      begin
         if Error /= System.Null_Address then PQfreemem (Error); end if;
         if OPTIONS = null then return False; end if;
         while OPTIONS (Index).Keyword /= System.Null_Address loop
            declare
               KEYWORD : constant Str := From_C (OPTIONS (Index).Keyword);
               GIVEN   : constant Str := From_C (OPTIONS (Index).Value);
            begin
               Mode  := Mode or else (KEYWORD = "sslmode" and then GIVEN = "verify-full");
               Roots := Roots or else (KEYWORD = "sslrootcert" and then GIVEN /= "");
            end;
            Index := Index + 1;
         end loop;
         PQconninfoFree (OPTIONS);
         return Mode and then not Roots;
      end;

   procedure Connect (This : in out Connection; Url : Str) is
      URL_TEXT       : aliased constant Str := Url & NUL;
      NAME_KEY       : aliased constant Str := "application_name" & NUL;
      NAME_VALUE     : aliased constant Str := "sparrow" & NUL;
      AUTH_KEY       : aliased constant Str := "require_auth" & NUL;
      AUTH_VALUE     : aliased constant Str := "!password,!md5" & NUL;
      ROOTS_KEY      : aliased constant Str := "sslrootcert" & NUL;
      ROOTS_VALUE    : aliased constant Str := "system" & NUL;
      DATABASE_KEY   : aliased constant Str := "dbname" & NUL;
      ENCODING_KEY   : aliased constant Str := "client_encoding" & NUL;
      ENCODING_VALUE : aliased constant Str := "UTF8" & NUL;
      Keywords       : aliased Address_Array :=
         (NAME_KEY'Address, AUTH_KEY'Address, DATABASE_KEY'Address, ENCODING_KEY'Address,
          System.Null_Address, System.Null_Address);
      Values         : aliased Address_Array :=
         (NAME_VALUE'Address, AUTH_VALUE'Address, URL_TEXT'Address, ENCODING_VALUE'Address,
          System.Null_Address, System.Null_Address);
      begin
         Disconnect (This);
         if Has_Nul (Url) then Fail (This, "the connection URL holds a NUL"); end if;
         if Wants_System_Roots (URL_TEXT) then
            Keywords (5) := ROOTS_KEY'Address;
            Values (5)   := ROOTS_VALUE'Address;
         end if;
         This.Handle := PQconnectdbParams (Keywords'Address, Values'Address, Expand_Dbname => 1);
         if This.Handle = System.Null_Address then
            Fail (This, "libpq could not allocate a connection");
         elsif PQstatus (This.Handle) /= CONNECTION_OK then
            declare
               REASON : constant Str := Trimmed (From_C (PQerrorMessage (This.Handle)));
            begin
               PQfinish (This.Handle);
               This.Handle := System.Null_Address;
               Fail (This, REASON);
            end;
         end if;
      end;

   procedure Disconnect (This : in out Connection) is
      begin
         if This.Handle /= System.Null_Address then
            PQfinish (This.Handle);
            This.Handle := System.Null_Address;
         end if;
         Clear (This.Outgoing);
         This.Outgoing.Overflowed := False;
         Free (This.Outgoing);
         Free (This.Incoming);
         Free (This.Fields);
         Free (This.Bound_Types);
         Free (This.Described);
         This.Field_Count        := 0;
         This.Bound_Count        := 0;
         This.Parameters_Missing := 0;
         This.Elements_Missing   := 0;
      end;

   function Affected (Result : Handle) return Natural is
      Value : Long;
      Valid : Boolean;
      begin
         Sparrow.Parse_Decimal (From_C (PQcmdTuples (Result)), Value, Valid);
         return (if not Valid or else Value < 0 then 0 elsif Value > Long (Natural'Last) then Natural'Last else Natural (Value));
      end;

   procedure Describe (This : in out Connection; Result : Handle; Into : in out Statement_Result) is
      STATUS : constant int := PQresultStatus (Result);
      begin
         Into.Succeeded := STATUS in PGRES_EMPTY_QUERY | PGRES_COMMAND_OK | PGRES_TUPLES_OK;
         if Into.Succeeded then
            Into.Affected_Rows := Affected (Result);
            return;
         end if;
         declare
            STATE : constant Str := From_C (PQresultErrorField (Result, PG_DIAG_SQLSTATE));
         begin
            if STATE'Length = Sql_State'Length then Into.State := STATE; end if;
         end;
         if STATUS = PGRES_FATAL_ERROR then Remember (This, From_C (PQresultErrorField (Result, PG_DIAG_MESSAGE))); end if;
      end;

   procedure Check_Prepared (This : in out Connection; Result : Handle; Name : Str) is
      Outcome : Statement_Result;
      begin
         if Result = System.Null_Address then Fail_From_Library (This, "prepare " & Name); end if;
         Describe (This, Result, Outcome);
         PQclear (Result);
         if not Outcome.Succeeded then Fail (This, "prepare " & Name & ": " & Last_Failure (This)); end if;
      end;

   procedure Learn_Types (This : in out Connection; Name : Str) is
      ANSWER : constant Handle := PQdescribePrepared (This.Handle, Name & NUL);
      Count  : Natural;
      begin
         if ANSWER = System.Null_Address then Fail_From_Library (This, "describe " & Name); end if;
         Count := Natural (PQnparams (ANSWER));
         if Count > Parameter_Total'Last then
            PQclear (ANSWER);
            Fail (This, "statement " & Clip (Name) & " has too many parameters");
         end if;
         Append (This.Described, Name);
         Append (This.Described, NUL);
         Append_Big_Endian (This.Described, Unsigned_16 (Count));
         for I in 0..Count - 1 loop Append_Big_Endian (This.Described, Unsigned_32 (PQparamtype (ANSWER, int (I)))); end loop;
         PQclear (ANSWER);
         if This.Described.Overflowed then Fail (This, "too many statements prepared"); end if;
      end;

   procedure Prepare (This : in out Connection; Query : Statement) is
      Types : aliased Oid_Array (1..Natural'Max (1, Query.Parameter_Count)) := (others => 0);
      begin
         Require_Connection (This);
         if Has_Nul (Query.Name) or else Has_Nul (Query.Text) then
            Fail (This, "statement " & Clip (Query.Name) & " holds a NUL");
         end if;
         for I in 1..Query.Parameter_Count loop Types (I) := unsigned (Query.Parameter_Types (I)); end loop;
         Check_Prepared (This,
                         PQprepare (This.Handle, Query.Name & NUL, Query.Text & NUL, int (Query.Parameter_Count), Types'Address),
                         Query.Name);
         if Query.Parameter_Count = 0 then Learn_Types (This, Query.Name); end if;
      end;

   procedure Prepare (This : in out Connection; Queries : Statement_List) is
      begin
         for Query of Queries loop
            if Query /= null then Prepare (This, Query.all); end if;
         end loop;
      end;

   function Described_Types (This : Connection; Name : Str) return Type_Oid_Array is
      DATA     : constant Str := Content (This.Described);
      Position : Positive     := 1;
      function Word (At_Position, Size : Positive) return Unsigned_32 is
         Result : Unsigned_32 := 0;
         begin
            for I in At_Position..At_Position + Size - 1 loop Result := Result * 256 + Char'Pos (DATA (I)); end loop;
            return Result;
         end;
      begin
         while Position <= DATA'Last loop
            declare
               Name_End : Natural := Position;
               Count    : Natural;
            begin
               while DATA (Name_End) /= NUL loop Name_End := Name_End + 1; end loop;
               Count := Natural (Word (Name_End + 1, 2));
               if DATA (Position..Name_End - 1) = Name then
                  return Result : Type_Oid_Array (1..Count) do
                     for I in Result'Range loop Result (I) := Type_Oid (Word (Name_End + 3 + (I - 1) * 4, 4)); end loop;
                  end return;
               end if;
               Position := Name_End + 3 + Count * 4;
            end;
         end loop;
         return NO_PARAMETERS;
      end;

   procedure Take_Rows (This : in out Connection; Source : Handle; Result : in out Statement_Result);

   procedure Run_Script (This : in out Connection; Sql : Str; Result : in out Statement_Result) is
      Answer : Handle;
      begin
         Result := (others => <>);
         Require_Connection (This);
         if Has_Nul (Sql) then Fail (This, "the script holds a NUL"); end if;
         Answer := PQexec (This.Handle, Sql & NUL);
         if Answer = System.Null_Address then Fail_From_Library (This, "run script"); end if;
         Clear (This.Incoming);
         This.Field_Count := 0;
         Describe (This, Answer, Result);
         if PQresultStatus (Answer) = PGRES_TUPLES_OK then Take_Rows (This, Answer, Result); end if;
         Result.As_Text := True;
         PQclear (Answer);
      end;

   --------------
   -- Building --
   --------------

   procedure Unsendable (This : in out Connection) is
      begin
         This.Outgoing.Overflowed := True;
      end;

   procedure Bind (This : in out Connection; Query : Statement) is
      TYPES : constant Type_Oid_Array :=
         (if Query.Parameter_Count = 0 then Described_Types (This, Query.Name) else Query.Parameter_Types);
      begin
         if This.Parameters_Missing /= 0 or else This.Elements_Missing /= 0 or else Has_Nul (Query.Name) then
            Unsendable (This);
         end if;
         if This.Bound_Types = null or else This.Bound_Types'Length < TYPES'Length then
            Free (This.Bound_Types);
            This.Bound_Types := new Type_Oid_Array (1..Natural'Max (FIRST_BOUND_TYPES, TYPES'Length));
         end if;
         This.Bound_Types (1..TYPES'Length) := TYPES;
         This.Bound_Count                   := TYPES'Length;
         Append (This.Outgoing, EXECUTE_COMMAND);
         Append (This.Outgoing, Query.Name);
         Append (This.Outgoing, NUL);
         Append_Big_Endian (This.Outgoing, Unsigned_16 (TYPES'Length));
         This.Parameters_Missing := TYPES'Length;
      end;

   function Next_Type (This : Connection) return Type_Oid
      is (if This.Parameters_Missing = 0 or else This.Parameters_Missing > This.Bound_Count then 0
          else This.Bound_Types (This.Bound_Count - This.Parameters_Missing + 1));

   procedure Added (This : in out Connection) is
      begin
         if This.Parameters_Missing = 0 or else This.Elements_Missing /= 0 then
            Unsendable (This);
         else
            This.Parameters_Missing := This.Parameters_Missing - 1;
         end if;
      end;

   procedure Element_Added (This : in out Connection) is
      begin
         if This.Elements_Missing = 0 then
            Unsendable (This);
         else
            This.Elements_Missing := This.Elements_Missing - 1;
         end if;
      end;

   procedure Append_Length (This : in out Connection; Length : Unsigned_32) is
      begin
         Append_Big_Endian (This.Outgoing, Length);
      end;

   procedure Append_Integer_Value (This : in out Connection; Kind : Type_Oid; Value : Long) is
      begin
         case Kind is
            when INT2_OID =>
               if Value not in -2 ** 15..2 ** 15 - 1 then Unsendable (This); end if;
               Append_Length (This, 2);
               Append_Big_Endian (This.Outgoing, Unsigned_16'Mod (Value));
            when INT4_OID =>
               if Value not in -2 ** 31..2 ** 31 - 1 then Unsendable (This); end if;
               Append_Length (This, 4);
               Append_Big_Endian (This.Outgoing, Unsigned_32'Mod (Value));
            when others =>
               Append_Length (This, 8);
               Append_Big_Endian (This.Outgoing, Unsigned_64'Mod (Value));
         end case;
      end;

   procedure Append_Text_Value (This : in out Connection; Value : Str_UTF8) is
      begin
         Append_Length (This, Unsigned_32 (Value'Length));
         Append_Text (This.Outgoing, Value);
      end;

   procedure Add_Parameter (This : in out Connection; Value : Str_UTF8) is
      begin
         Append_Text_Value (This, Value);
         Added (This);
      end;

   procedure Add_Bytes (This : in out Connection; Value : Str) is
      begin
         Append_Length (This, Unsigned_32 (Value'Length));
         Append (This.Outgoing, Value);
         Added (This);
      end;

   procedure Add_Parameter (This : in out Connection; Value : Long) is
      begin
         Append_Integer_Value (This, Next_Type (This), Value);
         Added (This);
      end;

   procedure Add_Parameter (This : in out Connection; Value : Boolean) is
      begin
         Append_Length (This, 1);
         Append (This.Outgoing, (if Value then SOH else NUL));
         Added (This);
      end;

   procedure Add_Parameter (This : in out Connection; Value : Long_Float) is
      function To_Bits is new Unchecked_Conversion (Long_Float, Unsigned_64);
      function To_Bits is new Unchecked_Conversion (Float, Unsigned_32);
      LARGEST : constant Long_Float := Long_Float (Float'Last);
      begin
         if not Value'Valid then
            Unsendable (This);
         elsif Next_Type (This) = FLOAT4_OID then
            if abs Value > LARGEST then Unsendable (This); end if;
            Append_Length (This, 4);
            Append_Big_Endian (This.Outgoing, To_Bits (Float (Long_Float'Max (-LARGEST, Long_Float'Min (LARGEST, Value)))));
         else
            Append_Length (This, 8);
            Append_Big_Endian (This.Outgoing, To_Bits (Value));
         end if;
         Added (This);
      end;

   procedure Add_Timestamp (This : in out Connection; Value : Unix_Microseconds) is
      begin
         Append_Length (This, 8);
         if Long (Value) < Long'First + POSTGRES_EPOCH then
            Unsendable (This);
            Append_Big_Endian (This.Outgoing, Unsigned_64'(0));
         else
            Append_Big_Endian (This.Outgoing, Unsigned_64'Mod (Long (Value) - POSTGRES_EPOCH));
         end if;
         Added (This);
      end;

   procedure Add_Null (This : in out Connection) is
      begin
         Append_Length (This, NULL_LENGTH);
         Added (This);
      end;

   procedure Begin_Array (This : in out Connection; Element_Type : Type_Oid; Count : Natural) is
      begin
         if This.Elements_Missing /= 0 then Unsendable (This); end if;
         This.Array_Start      := This.Outgoing.Length + 1;
         This.Element_Type     := Element_Type;
         This.Elements_Missing := Count;
         Append_Length (This, 0);
         Append_Big_Endian (This.Outgoing, Unsigned_32'(if Count = 0 then 0 else 1));
         Append_Big_Endian (This.Outgoing, Unsigned_32'(0));
         Append_Big_Endian (This.Outgoing, Unsigned_32 (Element_Type));
         if Count > 0 then
            Append_Big_Endian (This.Outgoing, Unsigned_32 (Count));
            Append_Big_Endian (This.Outgoing, Unsigned_32'(1));
         end if;
      end;

   procedure Add_Element (This : in out Connection; Value : Str_UTF8) is
      begin
         Append_Text_Value (This, Value);
         Element_Added (This);
      end;

   procedure Add_Element (This : in out Connection; Value : Long) is
      begin
         Append_Integer_Value (This, This.Element_Type, Value);
         Element_Added (This);
      end;

   procedure End_Array (This : in out Connection) is
      begin
         if This.Elements_Missing /= 0 then
            Unsendable (This);
            This.Elements_Missing := 0;
         end if;
         if This.Outgoing.Length >= 3 and then This.Array_Start <= This.Outgoing.Length - 3 then
            Overwrite_Big_Endian (This.Outgoing, This.Array_Start, Unsigned_32 (This.Outgoing.Length - This.Array_Start - 3));
         else
            Unsendable (This);
         end if;
         Added (This);
      end;

   procedure Execute (This : in out Connection) is
      begin
         if This.Parameters_Missing /= 0 or else This.Elements_Missing /= 0 then Unsendable (This); end if;
      end;

   procedure Sync (This : in out Connection) is
      begin
         Append (This.Outgoing, SYNC_COMMAND);
      end;

   procedure Discard_Unsent (This : in out Connection) is
      begin
         Clear (This.Outgoing);
         This.Outgoing.Overflowed := False;
         This.Parameters_Missing  := 0;
         This.Elements_Missing    := 0;
      end;

   -------------
   -- Sending --
   -------------

   procedure Send_Execute (This : in out Connection; Stream : Str; Next : in out Positive; Sent : in out Boolean) is
      NAME_FIRST : constant Positive := Next;
      Count      : Natural;
      begin
         Sent := False;
         while Next <= Stream'Last and then Stream (Next) /= NUL loop Next := Next + 1; end loop;
         if Next > Stream'Last - 2 then return; end if;
         Count := Postgres_Wire.Short (Stream, Next + 1);
         Next  := Next + 3;
         declare
            Values  : aliased Address_Array (1..Natural'Max (1, Count))  := (others => System.Null_Address);
            Lengths : aliased Int_Array (1..Natural'Max (1, Count))      := (others => 0);
            FORMATS : aliased constant Int_Array (1..Natural'Max (1, Count)) := (others => BINARY_FORMAT);
         begin
            for I in 1..Count loop
               if Next > Stream'Last - 3 then return; end if;
               declare
                  LENGTH : constant Unsigned_32 := Postgres_Wire.Word (Stream, Next);
               begin
                  Next := Next + 4;
                  if LENGTH /= NULL_LENGTH then
                     if LENGTH > Unsigned_32 (Stream'Last - Next + 1) then return; end if;
                     Lengths (I) := int (LENGTH);
                     Values (I)  := (if Next <= Stream'Last then Stream (Next)'Address else Stream'Address);
                     Next        := Next + Natural (LENGTH);
                  end if;
               end;
            end loop;
            Sent := PQsendQueryPrepared (This.Handle, Stream (NAME_FIRST)'Address, int (Count), Values'Address,
                                         Lengths'Address, FORMATS'Address, BINARY_FORMAT) = 1;
            if not Sent then Fail_From_Library (This, "send"); end if;
         end;
      end;

   procedure Flush (This : in out Connection) is
      Next : Positive := 1;
      Sent : Boolean;
      begin
         Require_Connection (This);
         if This.Outgoing.Overflowed or else This.Parameters_Missing /= 0 or else This.Elements_Missing /= 0 then
            Discard_Unsent (This);
            Fail (This, "a statement in the pipeline could not be built (parameters not matching it, or too large)");
         end if;
         if This.Outgoing.Length = 0 then return; end if;
         if PQenterPipelineMode (This.Handle) /= 1 then Fail_From_Library (This, "pipeline mode"); end if;
         declare
            STREAM : Str renames This.Outgoing.Data (1..This.Outgoing.Length);
         begin
            while Next <= STREAM'Last loop
               case STREAM (Next) is
                  when EXECUTE_COMMAND =>
                     Next := Next + 1;
                     Send_Execute (This, STREAM, Next, Sent);
                     if not Sent then
                        Discard_Unsent (This);
                        Fail (This, "malformed pipeline");
                     end if;
                  when SYNC_COMMAND =>
                     Next := Next + 1;
                     if PQpipelineSync (This.Handle) /= 1 then Fail_From_Library (This, "sync"); end if;
                  when others =>
                     Discard_Unsent (This);
                     Fail (This, "malformed pipeline");
               end case;
            end loop;
         end;
         Clear (This.Outgoing);
         if PQflush (This.Handle) /= 0 then Fail_From_Library (This, "send"); end if;
      end;

   procedure Try_Flush (This : in out Connection; Sent : in out Boolean) is
      begin
         Flush (This);
         Sent := True;
      exception
         when Connection_Error =>
            Sent := False;
      end;

   ---------------
   -- Receiving --
   ---------------

   procedure Add_Field (This : in out Connection; Item : Field) is
      begin
         if This.Fields = null or else This.Field_Count = This.Fields'Last then
            if This.Field_Count >= MAX_FIELDS then Fail (This, "too many fields in the results"); end if;
            declare
               LARGER : constant Field_Array_Access :=
                  new Field_Array'(1..(if This.Fields = null then FIRST_FIELDS else 2 * This.Field_Count + 1) => <>);
            begin
               if This.Fields /= null then
                  LARGER (1..This.Field_Count) := This.Fields (1..This.Field_Count);
                  Free (This.Fields);
               end if;
               This.Fields := LARGER;
            end;
         end if;
         This.Field_Count               := This.Field_Count + 1;
         This.Fields (This.Field_Count) := Item;
      end;

   procedure Keep (This : in out Connection; Bytes : Str) is
      START : constant Positive := This.Incoming.Length + 1;
      begin
         Append (This.Incoming, Bytes);
         if This.Incoming.Overflowed then Fail (This, "the results do not fit in memory"); end if;
         Add_Field (This, (Position => START, Length => Bytes'Length));
      end;

   function Big_Endian (Value : Unsigned_32) return Str
      is (for I in 1..4 => Char'Val (Shift_Right (Value, 8 * (4 - I)) and 16#FF#));

   procedure Take_Rows (This : in out Connection; Source : Handle; Result : in out Statement_Result) is
      ROWS    : constant int := PQntuples (Source);
      COLUMNS : constant int := PQnfields (Source);
      begin
         Result.First_Name := This.Field_Count + 1;
         for Column in 0..COLUMNS - 1 loop Keep (This, From_C (PQfname (Source, Column))); end loop;
         for Column in 0..COLUMNS - 1 loop Keep (This, Big_Endian (Unsigned_32 (PQftype (Source, Column)))); end loop;
         Result.First_Field  := This.Field_Count + 1;
         Result.Column_Count := Natural (COLUMNS);
         for Row in 0..ROWS - 1 loop
            for Column in 0..COLUMNS - 1 loop
               if PQgetisnull (Source, Row, Column) = 1 then
                  Add_Field (This, Field (Postgres_Wire.NULL_FIELD));
               else
                  Keep (This, From_C (PQgetvalue (Source, Row, Column), Natural (PQgetlength (Source, Row, Column))));
               end if;
            end loop;
            Result.Row_Count := Result.Row_Count + 1;
         end loop;
      end;

   procedure Read_Results (This : in out Connection; Results : in out Result_Array; Keep_Earlier : Boolean := False) is
      Done   : Natural := 0;
      Seen   : Boolean := False;
      Answer : Handle;
      begin
         Results := (others => <>);
         Require_Connection (This);
         if not Keep_Earlier then
            Clear (This.Incoming);
            This.Field_Count := 0;
         end if;
         loop
            Answer := PQgetResult (This.Handle);
            if Answer = System.Null_Address then
               if not Seen then Fail_From_Library (This, "no results pending (Flush a group closed by Sync first)"); end if;
               Seen := False;
               Done := Done + 1;
            elsif PQresultStatus (Answer) = PGRES_PIPELINE_SYNC then
               PQclear (Answer);
               exit;
            else
               Seen := True;
               if Done < Results'Length then
                  Describe (This, Answer, Results (Results'First + Done));
                  if PQresultStatus (Answer) = PGRES_TUPLES_OK then Take_Rows (This, Answer, Results (Results'First + Done)); end if;
               end if;
               PQclear (Answer);
            end if;
         end loop;
         if PQexitPipelineMode (This.Handle) /= 1 then null; end if;
      end;

   procedure Fetch (This : in out Connection; Result : in out Statement_Result) is
      Results : Result_Array (1..1);
      begin
         Sync (This);
         Flush (This);
         Read_Results (This, Results);
         Result := Results (1);
      end;

   procedure Try_Read_Results (This         : in out Connection;
                               Results      : in out Result_Array;
                               Received     : in out Boolean;
                               Keep_Earlier : Boolean := False) is
      Got : Result_Array (Results'Range);
      begin
         Read_Results (This, Got, Keep_Earlier);
         Results  := Got;
         Received := True;
      exception
         when Connection_Error =>
            Results  := (others => <>);
            Received := False;
      end;

   ------------
   -- Values --
   ------------

   function Data (This : Connection) return Str
      is (if This.Incoming.Data = null then "" else Str'(This.Incoming.Data (1..This.Incoming.Length)));

   function Wire (Item : Field) return Postgres_Wire.Field is (Postgres_Wire.Field (Item));

   function Has_Column (This : Connection; Result : Statement_Result; Column : Natural; Skip : Natural := 0) return Boolean
      is (Result.First_Name /= 0
            and then This.Fields /= null
            and then Column in 1..Result.Column_Count
            and then Result.First_Name + Skip + Column - 1 <= This.Field_Count);

   function Column_Name (This : Connection; Result : Statement_Result; Column : Positive) return Str
      is (if Has_Column (This, Result, Column) then Bytes (This, This.Fields (Result.First_Name + Column - 1)) else "");

   function Column_Of (This : Connection; Result : Statement_Result; Name : Str) return Natural is
      begin
         for Column in 1..Result.Column_Count loop
            exit when not Has_Column (This, Result, Column);
            if Column_Name (This, Result, Column) = Name then return Column; end if;
         end loop;
         return 0;
      end;

   function Column_Type (This : Connection; Result : Statement_Result; Column : Positive) return Type_Oid is
      Result_Type : Type_Oid := 0;
      begin
         if not Has_Column (This, Result, Column, Skip => Result.Column_Count) then return 0; end if;
         for Symbol of Bytes (This, This.Fields (Result.First_Name + Result.Column_Count + Column - 1)) loop
            Result_Type := Result_Type * 256 + Char'Pos (Symbol);
         end loop;
         return Result_Type;
      end;

   function Field_At (This : Connection; Result : Statement_Result; Row : Positive; Column : Str) return Field
      is (Field_At (This, Result, Row, Positive'Max (1, Column_Of (This, Result, Column))));

   function Field_At (This : Connection; Result : Statement_Result; Row, Column : Positive) return Field is
      INDEX : constant Long := Long (Result.First_Field) + Long (Row - 1) * Long (Result.Column_Count) + Long (Column - 1);
      begin
         if This.Fields = null
            or else Row > Result.Row_Count
            or else Column > Result.Column_Count
            or else INDEX > Long (This.Field_Count)
         then
            return Field (Postgres_Wire.NULL_FIELD);
         end if;
         return This.Fields (Positive (INDEX));
      end;

   function Text (This : Connection; Item : Field) return Str_UTF8 is (Str_UTF8 (Postgres_Wire.Text (Data (This), Wire (Item))));

   function Bytes (This : Connection; Item : Field) return Str is (Postgres_Wire.Text (Data (This), Wire (Item)));

   function Integer_Value (This : Connection; Item : Field) return Long
      is (Postgres_Wire.Integer_Value (Data (This), Wire (Item)));

   function Boolean_Value (This : Connection; Item : Field) return Boolean
      is (Postgres_Wire.Boolean_Value (Data (This), Wire (Item)));

   function Float_Value (This : Connection; Item : Field) return Long_Float
      is (Postgres_Wire.Float_Value (Data (This), Wire (Item)));

   function Element_Count (This : Connection; Item : Field) return Natural
      is (Postgres_Wire.Element_Count (Data (This), Wire (Item)));

   function Element (This : Connection; Item : Field; Index : Positive) return Field
      is (Field (Postgres_Wire.Element (Data (This), Wire (Item), Index)));

   function Timestamp_Value (This : Connection; Item : Field) return Unix_Microseconds is
      VALUE : constant Long := Integer_Value (This, Item);
      begin
         if Is_Null (Item) then return 0; end if;
         return Unix_Microseconds (if VALUE > Long'Last - POSTGRES_EPOCH then Long'Last else VALUE + POSTGRES_EPOCH);
      end;

   function Version_Image (Version : int) return Str
      is (Sparrow.Image (Long (Version / 10_000)) & "." & Sparrow.Image (Long (Version mod 10_000)));

   -------------
   -- Queries --
   -------------

   LARGEST_PLAIN  : constant := 1.0E15;
   SMALLEST_PLAIN : constant := 1.0E-6;
   FLOAT_DIGITS   : constant := 15;

   package Float_Text is new Text_IO.Float_IO (Long_Float);

   function To_View is new Unchecked_Conversion (System.Address, Connection_View);

   function Float_Image (Number : Long_Float) return Str is
      Image : String (1..64);
      begin
         if Number = Truncation (Number) and then abs Number < LARGEST_PLAIN then
            return Sparrow.Image (Long (Number));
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

   function "+"        (Value : Str_UTF8)          return Parameter
      is ((Kind => Text_Kind, Content => To_Str_Unbound (Str (Value)), others => <>));
   function "+"        (Value : Long)              return Parameter is ((Kind => Integer_Kind, Whole => Value, others => <>));
   function "+"        (Value : Integer)           return Parameter is (+Long (Value));
   function "+"        (Value : Boolean)           return Parameter is ((Kind => Boolean_Kind, Flag => Value, others => <>));
   function "+"        (Value : Long_Float)        return Parameter is ((Kind => Float_Kind, Real => Value, others => <>));
   function Bytes      (Value : Str)               return Parameter
      is ((Kind => Bytes_Kind, Content => To_Str_Unbound (Value), others => <>));
   function Timestamp  (Value : Unix_Microseconds) return Parameter
      is ((Kind => Timestamp_Kind, Whole => Long (Value), others => <>));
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

   function Field_At (This : Row; Column : Positive) return Field
      is (Field_At (This.Db.all, This.Result, This.Position, Column));

   function Field_At (This : Row; Column : Str) return Field
      is (declare
            POSITION : constant Natural := Column_Of (This.Db.all, This.Result, Column);
          begin
            (if POSITION = 0 then raise Constraint_Error with To_String ("the result has no column named """ & Column & """")
             else Field_At (This, POSITION)));

   function Is_Null         (This : Row; Column : Str)      return Boolean
      is (Is_Null (Field_At (This, Column)));
   function Text            (This : Row; Column : Str)      return Str_UTF8
      is (Text (This.Db.all, Field_At (This, Column)));
   function Bytes           (This : Row; Column : Str)      return Str
      is (Bytes (This.Db.all, Field_At (This, Column)));
   function Integer_Value   (This : Row; Column : Str)      return Long
      is (Integer_Value (This.Db.all, Field_At (This, Column)));
   function Boolean_Value   (This : Row; Column : Str)      return Boolean
      is (Boolean_Value (This.Db.all, Field_At (This, Column)));
   function Float_Value     (This : Row; Column : Str)      return Long_Float
      is (Float_Value (This.Db.all, Field_At (This, Column)));
   function Timestamp_Value (This : Row; Column : Str)      return Unix_Microseconds
      is (Timestamp_Value (This.Db.all, Field_At (This, Column)));
   function Is_Null         (This : Row; Column : Positive) return Boolean
      is (Is_Null (Field_At (This, Column)));
   function Text            (This : Row; Column : Positive) return Str_UTF8
      is (Text (This.Db.all, Field_At (This, Column)));
   function Bytes           (This : Row; Column : Positive) return Str
      is (Bytes (This.Db.all, Field_At (This, Column)));
   function Integer_Value   (This : Row; Column : Positive) return Long
      is (Integer_Value (This.Db.all, Field_At (This, Column)));
   function Boolean_Value   (This : Row; Column : Positive) return Boolean
      is (Boolean_Value (This.Db.all, Field_At (This, Column)));
   function Float_Value     (This : Row; Column : Positive) return Long_Float
      is (Float_Value (This.Db.all, Field_At (This, Column)));
   function Timestamp_Value (This : Row; Column : Positive) return Unix_Microseconds
      is (Timestamp_Value (This.Db.all, Field_At (This, Column)));

   function Has_Element (Position : Row) return Boolean
      is (Position.Db /= null and then Position.Position in 1..Position.Result.Row_Count);

   overriding function First (Object : Row_Walk)                return Row
      is ((Db => Object.Db, Result => Object.Result, Position => 1));
   overriding function Next  (Object : Row_Walk; Position : Row) return Row
      is ((Db => Object.Db, Result => Object.Result, Position => Position.Position + 1));

   function Rows (This : Connection; Result : Statement_Result) return Row_Walk
      is ((Db => To_View (This'Address), Result => Result));

   -------------
   -- Readers --
   -------------

   function Reader (This : Connection; Result : Statement_Result) return Result_Reader
      is ((Db => To_View (This'Address), Result => Result, Position => 0));

   function Next_Row (From : in out Result_Reader) return Boolean is
      begin
         if From.Position >= From.Result.Row_Count then return False; end if;
         From.Position := From.Position + 1;
         return True;
      end;

   function Column_Count (From : Result_Reader)                    return Natural is (From.Result.Column_Count);
   function Column_Name  (From : Result_Reader; Column : Positive) return Str
      is (Column_Name (From.Db.all, From.Result, Column));

   function Current (From : Result_Reader; Column : Positive) return Field
      is (Field_At (From.Db.all, From.Result, Positive'Max (1, From.Position), Column));

   function Is_Null (From : Result_Reader; Column : Positive) return Boolean
      is (From.Position = 0 or else Is_Null (Current (From, Column)));

   function Text (From : Result_Reader; Column : Positive) return Str_UTF8
      is (declare
            ITEM : constant Field := Current (From, Column);
            DB   : Connection renames From.Db.all;
          begin
            (if From.Position = 0 or else Is_Null (ITEM) then ""
             elsif From.Result.As_Text then Postgres.Text (DB, ITEM)
             else (case Column_Type (DB, From.Result, Column) is
                     when INT2_OID | INT4_OID | INT8_OID => Str_UTF8 (Sparrow.Image (Integer_Value (DB, ITEM))),
                     when BOOL_OID                       => (if Boolean_Value (DB, ITEM) then "true" else "false"),
                     when FLOAT4_OID | FLOAT8_OID        => Str_UTF8 (Float_Image (Float_Value (DB, ITEM))),
                     when TIMESTAMPTZ_OID                => Str_UTF8 (Sparrow.Rfc3339 (Timestamp_Value (DB, ITEM))),
                     when others                         => Postgres.Text (DB, ITEM))));

   ----------------
   -- Migrations --
   ----------------

   function Step_Image (Value : Natural) return Str is (Sparrow.Image (Long (Value)));

   function Step (Version : Positive; Sql : Str) return Migration_Step is ((Version => Version, Sql => new Str'(Sql)));

   procedure Check_Migration_Order (Steps : Step_List) is
      begin
         for I in Steps'First + 1..Steps'Last loop
            if Steps (I).Version <= Steps (I - 1).Version then
               raise Program_Error with To_String ("migration steps must have increasing versions: " & Step_Image (Steps (I).Version)
                                                   & " follows " & Step_Image (Steps (I - 1).Version));
            end if;
         end loop;
      end;

   LOCK_KEY    : constant Str := "8318268811227849076";
   BOOKKEEPING : constant Str :=
      "CREATE TABLE IF NOT EXISTS schema_migrations (version bigint PRIMARY KEY, applied timestamptz NOT NULL DEFAULT now())";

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

   function Schema_Version (This : in out Connection) return Natural
      is (Scalar (This, "SELECT coalesce((SELECT max(version) FROM schema_migrations), 0)::text"
                        & " WHERE to_regclass('schema_migrations') IS NOT NULL"));

   procedure Apply_Migrations (This : in out Connection; Steps : Step_List) is
      Current : Natural;
      begin
         Check_Migration_Order (Steps);
         Must (This, "BEGIN; SELECT pg_advisory_xact_lock(" & LOCK_KEY & ")", "migrations: take the lock");
         Must (This, BOOKKEEPING, "migrations: create schema_migrations");
         Current := Scalar (This, "SELECT coalesce(max(version), 0)::text FROM schema_migrations");
         for Each of Steps loop
            declare
               NUMBER : constant Positive := Each.Version;
            begin
               if NUMBER > Current then
                  Must (This, Each.Sql.all, "migration " & Step_Image (NUMBER));
                  Must (This, "INSERT INTO schema_migrations (version) VALUES (" & Step_Image (NUMBER) & ")", "migration " & Step_Image (NUMBER));
               end if;
            end;
         end loop;
         Must (This, "COMMIT", "migrations: commit");
      end;

   ----------------
   -- Per_Worker --
   ----------------

   package body Per_Worker is

      Connections : array (Worker_Index) of aliased Sparrow.Postgres.Connection;

      protected Gate is
         entry     Seize;
         procedure Release;
      private
         Busy : Boolean := False;
      end;

      protected body Gate is
         entry     Seize when not Busy is begin Busy := True;  end;
         procedure Release              is begin Busy := False; end;
      end;

      procedure Link (Worker : Worker_Index) is
         begin
            Connect (Connections (Worker), Url);
            if Statements'Length > 0 then Prepare (Connections (Worker), Statements); end if;
         end;

      procedure Open (Worker : Worker_Index) is
         begin
            Link (Worker);
            if Steps'Length > 0 then
               Gate.Seize;
               begin
                  Apply_Migrations (Connections (Worker), Steps);
               exception when others =>
                  Gate.Release;
                  raise;
               end;
               Gate.Release;
            end if;
         end;

      procedure Close (Worker : Worker_Index) is begin Disconnect (Connections (Worker)); end;

      function Connection (Worker : Worker_Index) return Reference is
         begin
            if not Is_Connected (Connections (Worker)) then
               Disconnect (Connections (Worker));
               Link (Worker);
            end if;
            return (Element => Connections (Worker)'Access);
         end;

      function Is_Ready (Worker : Worker_Index) return Boolean is (Is_Connected (Connections (Worker)));

   end;

begin
   if PQlibVersion < MINIMUM_LIBPQ then
      Sparrow.Write_Error ("sparrow: Sparrow needs libpq 16 or later, and this program loaded libpq " & Version_Image (PQlibVersion)
                      & ". Install or update the system's PostgreSQL client library (libpq), then start it again." & LF);
      Sparrow.Quit (1);
   end if;
end;
