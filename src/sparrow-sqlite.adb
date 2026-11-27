with Interfaces.C;
with System;
with Unchecked_Conversion;

package body Sparrow.Sqlite is
   use Interfaces.C;

   SQLITE_OK                 : constant := 0;
   SQLITE_BUSY               : constant := 5;
   SQLITE_NULL               : constant := 5;
   SQLITE_CONSTRAINT         : constant := 19;
   SQLITE_ROW                : constant := 100;
   SQLITE_DONE               : constant := 101;
   SQLITE_OPEN_READONLY      : constant := 16#0000_0001#;
   SQLITE_OPEN_READWRITE     : constant := 16#0000_0002#;
   SQLITE_OPEN_CREATE        : constant := 16#0000_0004#;
   SQLITE_OPEN_URI           : constant := 16#0000_0040#;
   SQLITE_PREPARE_PERSISTENT : constant := 16#01#;
   PRIMARY_CODES             : constant := 256;
   WAL_RETRY_STEP            : constant := 10;
   LARGEST_TIMEOUT           : constant := 2 ** 31 - 1;

   NOTHING : aliased constant Char := NUL;

   function To_Address is new Unchecked_Conversion (Long, System.Address);
   function To_Long    is new Unchecked_Conversion (System.Address, Long);
   function To_View    is new Unchecked_Conversion (System.Address, Statement_View);

   TRANSIENT : constant System.Address := To_Address (-1);

   -------------
   -- Imports --
   -------------

   -- TODO: BUG-1: string arguments are addresses; a C import of an unconstrained array also passes its bounds.
   function C_Open             (File : System.Address; Handle : access System.Address; Flags : int; Vfs : System.Address) return int
      with Import, Convention => C, External_Name => "sqlite3_open_v2";
   function C_Exec             (Handle   : System.Address;
                                Sql      : System.Address;
                                Callback : System.Address;
                                Argument : System.Address;
                                Error    : access System.Address) return int
      with Import, Convention => C, External_Name => "sqlite3_exec";
   function C_Prepare (Handle    : System.Address;
                       Sql       : System.Address;
                       Length    : int;
                       Flags     : unsigned;
                       Statement : access System.Address;
                       Tail      : access System.Address) return int
      with Import, Convention => C, External_Name => "sqlite3_prepare_v3";
   function C_Bind_Text (Statement  : System.Address;
                         Index      : int;
                         Value      : System.Address;
                         Length     : int;
                         Destructor : System.Address) return int
      with Import, Convention => C, External_Name => "sqlite3_bind_text";
   function C_Bind_Blob (Statement  : System.Address;
                         Index      : int;
                         Value      : System.Address;
                         Length     : int;
                         Destructor : System.Address) return int
      with Import, Convention => C, External_Name => "sqlite3_bind_blob";

   function C_Close              (Handle : System.Address)                    return int
      with Import, Convention => C, External_Name => "sqlite3_close_v2";
   function C_Changes            (Handle : System.Address)                    return int
      with Import, Convention => C, External_Name => "sqlite3_changes";
   function C_Last_Insert_Rowid  (Handle : System.Address)                    return Long
      with Import, Convention => C, External_Name => "sqlite3_last_insert_rowid";
   function C_Errmsg             (Handle : System.Address)                    return System.Address
      with Import, Convention => C, External_Name => "sqlite3_errmsg";
   function C_Errstr             (Code : int)                                 return System.Address
      with Import, Convention => C, External_Name => "sqlite3_errstr";
   function C_Extended_Codes     (Handle : System.Address; On : int)          return int
      with Import, Convention => C, External_Name => "sqlite3_extended_result_codes";
   function C_Busy_Timeout       (Handle : System.Address; Milliseconds : int) return int
      with Import, Convention => C, External_Name => "sqlite3_busy_timeout";
   function C_Finalize           (Statement : System.Address)                 return int
      with Import, Convention => C, External_Name => "sqlite3_finalize";
   function C_Db_Handle          (Statement : System.Address)                 return System.Address
      with Import, Convention => C, External_Name => "sqlite3_db_handle";
   function C_Step               (Statement : System.Address)                 return int
      with Import, Convention => C, External_Name => "sqlite3_step";
   function C_Reset              (Statement : System.Address)                 return int
      with Import, Convention => C, External_Name => "sqlite3_reset";
   function C_Clear_Bindings     (Statement : System.Address)                 return int
      with Import, Convention => C, External_Name => "sqlite3_clear_bindings";
   function C_Column_Count       (Statement : System.Address)                 return int
      with Import, Convention => C, External_Name => "sqlite3_column_count";
   function C_Bind_Null          (Statement : System.Address; Index : int)    return int
      with Import, Convention => C, External_Name => "sqlite3_bind_null";
   function C_Bind_Int64         (Statement : System.Address; Index : int; Value : Long)   return int
      with Import, Convention => C, External_Name => "sqlite3_bind_int64";
   function C_Bind_Double        (Statement : System.Address; Index : int; Value : double) return int
      with Import, Convention => C, External_Name => "sqlite3_bind_double";
   function C_Column_Name        (Statement : System.Address; Column : int)   return System.Address
      with Import, Convention => C, External_Name => "sqlite3_column_name";
   function C_Column_Type        (Statement : System.Address; Column : int)   return int
      with Import, Convention => C, External_Name => "sqlite3_column_type";
   function C_Column_Text        (Statement : System.Address; Column : int)   return System.Address
      with Import, Convention => C, External_Name => "sqlite3_column_text";
   function C_Column_Blob        (Statement : System.Address; Column : int)   return System.Address
      with Import, Convention => C, External_Name => "sqlite3_column_blob";
   function C_Column_Bytes       (Statement : System.Address; Column : int)   return int
      with Import, Convention => C, External_Name => "sqlite3_column_bytes";
   function C_Column_Int64       (Statement : System.Address; Column : int)   return Long
      with Import, Convention => C, External_Name => "sqlite3_column_int64";
   function C_Column_Double      (Statement : System.Address; Column : int)   return double
      with Import, Convention => C, External_Name => "sqlite3_column_double";

   procedure C_Free (Item : System.Address) with Import, Convention => C, External_Name => "sqlite3_free";

   ------------
   -- Errors --
   ------------

   function Has_Nul (Text : Str) return Boolean is (for some Symbol of Text => Symbol = NUL);

   procedure Fail (Handle : System.Address; Code : int; What : Str) is
      MESSAGE : constant Str := What & ": " & From_C (if Handle /= System.Null_Address then C_Errmsg (Handle) else C_Errstr (Code));
      begin
         if Code mod PRIMARY_CODES = SQLITE_CONSTRAINT then raise Constraint_Violation with To_String (MESSAGE); end if;
         raise Database_Error with To_String (MESSAGE);
      end;

   procedure Check (Handle : System.Address; Code : int; What : Str) is
      begin
         if Code /= SQLITE_OK then Fail (Handle, Code, What); end if;
      end;

   function Execute (Handle : System.Address; Sql : Str) return int is
      TEXT  : aliased constant Str := To_C (Sql);
      Error : aliased System.Address := System.Null_Address;
      begin
         return Code : constant int := C_Exec (Handle, TEXT'Address, System.Null_Address, System.Null_Address, Error'Access) do
            if Error /= System.Null_Address then C_Free (Error); end if;
         end return;
      end;

   ---------------
   -- Databases --
   ---------------

   function Is_Open (This : Database) return Boolean is (This.Handle /= System.Null_Address);

   procedure Require_Open (This : Database) is
      begin
         if not Is_Open (This) then raise Database_Error with "the database is not open"; end if;
      end;

   procedure Open (This : in out Database; Path : Str; Settings : Options := DEFAULT_OPTIONS) is
      FLAGS  : constant int :=
         (case Settings.Mode is
            when Read_Only  => SQLITE_OPEN_READONLY,
            when Read_Write => SQLITE_OPEN_READWRITE,
            when Create     => SQLITE_OPEN_READWRITE + SQLITE_OPEN_CREATE) + SQLITE_OPEN_URI;
      FILE   : aliased constant Str := To_C (Path);
      Handle : aliased System.Address := System.Null_Address;
      Code   : int;
      begin
         if Is_Open (This) then
            raise Database_Error with "the database is already open";
         elsif Has_Nul (Path) then
            raise Database_Error with "a database path cannot hold a NUL character";
         end if;
         Code := C_Open (FILE'Address, Handle'Access, FLAGS, System.Null_Address);
         if Code /= SQLITE_OK then
            declare
               MESSAGE : constant Str := (if Handle = System.Null_Address then "out of memory" else From_C (C_Errmsg (Handle)));
            begin
               Code := C_Close (Handle);
               raise Database_Error with To_String ("cannot open " & Path & ": " & MESSAGE);
            end;
         end if;
         This.Handle := Handle;
         Check (Handle, C_Extended_Codes (Handle, 1), "open");
         Code := C_Busy_Timeout
                   (Handle, int (Sparrow.Milliseconds'Max (0, Sparrow.Milliseconds'Min (Settings.Busy_Timeout, LARGEST_TIMEOUT))));
         begin
            if Settings.Foreign_Keys then Run_Script (This, "PRAGMA foreign_keys = ON"); end if;
            if Settings.Write_Ahead_Log and then Settings.Mode /= Read_Only and then Path /= IN_MEMORY then
               for Attempt in 0..Settings.Busy_Timeout / WAL_RETRY_STEP loop
                  Code := Execute (Handle, "PRAGMA journal_mode = WAL");
                  exit when Code mod PRIMARY_CODES /= SQLITE_BUSY;
                  delay Duration (WAL_RETRY_STEP) / 1000;
               end loop;
               Check (Handle, Code, "open");
               Run_Script (This, "PRAGMA synchronous = NORMAL");
            end if;
         exception
            when others =>
               Close (This);
               raise;
         end;
      end;

   procedure Close (This : in out Database) is
      Code : int;
      begin
         if This.Handle /= System.Null_Address then
            Code        := C_Close (This.Handle);
            This.Handle := System.Null_Address;
         end if;
      end;

   procedure Finalize (This : in out Database) is
      begin
         Close (This);
      end;

   procedure Run_Script (This : in out Database; Sql : Str) is
      begin
         Require_Open (This);
         if Has_Nul (Sql) then raise Database_Error with "SQL text cannot hold a NUL character"; end if;
         Check (This.Handle, Execute (This.Handle, Sql), "script");
      end;

   procedure Begin_Transaction (This : in out Database; Immediate : Boolean := True) is
      begin
         Run_Script (This, (if Immediate then "BEGIN IMMEDIATE" else "BEGIN"));
      end;

   procedure Commit (This : in out Database) is
      begin
         Run_Script (This, "COMMIT");
      end;

   procedure Rollback (This : in out Database) is
      begin
         Run_Script (This, "ROLLBACK");
      end;

   function Last_Insert_Id (This : Database) return Long is (if Is_Open (This) then C_Last_Insert_Rowid (This.Handle) else 0);

   function Changes (This : Database) return Natural
      is (if Is_Open (This) then Natural (int'Max (0, C_Changes (This.Handle))) else 0);

   ----------------
   -- Statements --
   ----------------

   procedure Prepare (This : in out Database; Into : in out Statement; Sql : Str) is
      Handle : aliased System.Address := System.Null_Address;
      Tail   : aliased System.Address := System.Null_Address;
      Code   : int;
      begin
         Require_Open (This);
         Finalize (Into);
         if Sql'Length = 0 or else Sql'Length >= int'Last then raise Database_Error with "prepare: no SQL"; end if;
         Check (This.Handle,
                C_Prepare (This.Handle, Sql (Sql'First)'Address, int (Sql'Length), SQLITE_PREPARE_PERSISTENT,
                           Handle'Access, Tail'Access),
                "prepare");
         if Handle = System.Null_Address then raise Database_Error with "prepare: the SQL holds no statement"; end if;
         declare
            USED : constant Long := To_Long (Tail) - To_Long (Sql (Sql'First)'Address);
         begin
            if USED in 0..Long (Sql'Length - 1)
               and then (for some Symbol of Sql (Sql'First + Integer (USED)..Sql'Last) => Symbol not in ' ' | ';' | HT | LF | CR)
            then
               Code := C_Finalize (Handle);
               raise Database_Error with "prepare: one statement at a time (use Run_Script for several)";
            end if;
         end;
         Into.Handle  := Handle;
         Into.Has_Row := False;
      end;

   procedure Finalize (This : in out Statement) is
      Code : int;
      begin
         if This.Handle /= System.Null_Address then
            Code         := C_Finalize (This.Handle);
            This.Handle  := System.Null_Address;
            This.Has_Row := False;
         end if;
      end;

   function Is_Prepared (This : Statement) return Boolean        is (This.Handle /= System.Null_Address);
   function Connection  (This : Statement) return System.Address is (C_Db_Handle (This.Handle));

   procedure Require_Prepared (This : Statement) is
      begin
         if not Is_Prepared (This) then raise Database_Error with "the statement is not prepared"; end if;
      end;

   procedure Bound (This : Statement; Code : int) is
      begin
         Check (Connection (This), Code, "bind");
      end;

   function Address_Of (Value : Str) return System.Address
      is (if Value'Length = 0 then NOTHING'Address else Value (Value'First)'Address);

   procedure Bind_Bytes (This : in out Statement; Index : Positive; Value : Str; As_Text : Boolean) is
      begin
         Require_Prepared (This);
         if Value'Length >= int'Last then
            raise Database_Error with (if As_Text then "bind: text too long" else "bind: blob too long");
         end if;
         Bound (This, (if As_Text then C_Bind_Text (This.Handle, int (Index), Address_Of (Value), int (Value'Length), TRANSIENT)
                       else C_Bind_Blob (This.Handle, int (Index), Address_Of (Value), int (Value'Length), TRANSIENT)));
      end;

   procedure Bind (This : in out Statement; Index : Positive; Value : Str_UTF8) is
      begin
         Bind_Bytes (This, Index, Str (Value), As_Text => True);
      end;

   procedure Bind_Blob (This : in out Statement; Index : Positive; Value : Str) is
      begin
         Bind_Bytes (This, Index, Value, As_Text => False);
      end;

   procedure Bind (This : in out Statement; Index : Positive; Value : Long) is
      begin
         Require_Prepared (This);
         Bound (This, C_Bind_Int64 (This.Handle, int (Index), Value));
      end;

   procedure Bind (This : in out Statement; Index : Positive; Value : Long_Float) is
      begin
         Require_Prepared (This);
         if not Value'Valid then raise Database_Error with "bind: not a number"; end if;
         Bound (This, C_Bind_Double (This.Handle, int (Index), double (Value)));
      end;

   procedure Bind (This : in out Statement; Index : Positive; Value : Boolean) is
      begin
         Bind (This, Index, Long'(if Value then 1 else 0));
      end;

   procedure Bind_Null (This : in out Statement; Index : Positive) is
      begin
         Require_Prepared (This);
         Bound (This, C_Bind_Null (This.Handle, int (Index)));
      end;

   function Next_Row (This : in out Statement) return Boolean is
      Code : int;
      begin
         Require_Prepared (This);
         Code         := C_Step (This.Handle);
         This.Has_Row := Code = SQLITE_ROW;
         if Code /= SQLITE_ROW and then Code /= SQLITE_DONE then
            declare
               IGNORED : constant int := C_Reset (This.Handle);
            begin
               Fail (Connection (This), Code, "step");
            end;
         end if;
         return This.Has_Row;
      end;

   procedure Run (This : in out Statement) is
      begin
         while Next_Row (This) loop null; end loop;
         Reset (This);
      exception
         when others =>
            if Is_Prepared (This) then Reset (This); end if;
            raise;
      end;

   procedure Reset (This : in out Statement) is
      Code : int;
      begin
         Require_Prepared (This);
         Code := C_Reset (This.Handle);
         Check (Connection (This), C_Clear_Bindings (This.Handle), "reset");
         This.Has_Row := False;
      end;

   -------------
   -- Columns --
   -------------

   function Column_Count (This : Statement) return Natural
      is (if Is_Prepared (This) then Natural (C_Column_Count (This.Handle)) else 0);

   function Column_Name (This : Statement; Column : Positive) return Str
      is (if Column <= Column_Count (This) then From_C (C_Column_Name (This.Handle, int (Column - 1))) else "");

   function Readable (This : Statement; Column : Positive) return Boolean is (This.Has_Row and then Column <= Column_Count (This));

   function Is_Null (This : Statement; Column : Positive) return Boolean
      is (not Readable (This, Column) or else C_Column_Type (This.Handle, int (Column - 1)) = SQLITE_NULL);

   function Copy (Where : System.Address; Length : int) return Str is
      begin
         if Where = System.Null_Address or else Length <= 0 then return ""; end if;
         declare
            VALUE : Str (1..Natural (Length)) with Import, Address => Where;
         begin
            return VALUE;
         end;
      end;

   function Bytes (This : Statement; Column : Positive) return Str is
      begin
         if not Readable (This, Column) then return ""; end if;
         declare
            WHERE : constant System.Address := C_Column_Blob (This.Handle, int (Column - 1));
         begin
            return Copy (WHERE, C_Column_Bytes (This.Handle, int (Column - 1)));
         end;
      end;

   function Text (This : Statement; Column : Positive) return Str_UTF8 is
      begin
         if not Readable (This, Column) then return ""; end if;
         declare
            WHERE : constant System.Address := C_Column_Text (This.Handle, int (Column - 1));
            VALUE : constant Str            := Copy (WHERE, C_Column_Bytes (This.Handle, int (Column - 1)));
         begin
            if not Sparrow.Valid_Utf8 (VALUE) then
               raise Database_Error with "column" & Positive'Image (Column) & " holds text that is not UTF-8 (read it with Bytes)";
            end if;
            return Sparrow.To_UTF8 (VALUE);
         end;
      end;

   function Integer_Value (This : Statement; Column : Positive) return Long
      is (if Readable (This, Column) then C_Column_Int64 (This.Handle, int (Column - 1)) else 0);

   function Float_Value (This : Statement; Column : Positive) return Long_Float
      is (if Readable (This, Column) then Long_Float (C_Column_Double (This.Handle, int (Column - 1))) else 0.0);

   function Boolean_Value (This : Statement; Column : Positive) return Boolean is (Integer_Value (This, Column) /= 0);

   function Column_Index (This : Statement; Name : Str) return Natural is
      begin
         for Column in 1..Column_Count (This) loop
            if Column_Name (This, Column) = Name then return Column; end if;
         end loop;
         return 0;
      end;

   function Named (This : Statement; Name : Str) return Positive is
      COLUMN : constant Natural := Column_Index (This, Name);
      begin
         if COLUMN = 0 then raise Database_Error with To_String ("the statement has no column named """ & Name & """"); end if;
         return COLUMN;
      end;

   function Is_Null       (This : Statement; Name : Str) return Boolean    is (Is_Null       (This, Named (This, Name)));
   function Text          (This : Statement; Name : Str) return Str_UTF8   is (Text          (This, Named (This, Name)));
   function Bytes         (This : Statement; Name : Str) return Str        is (Bytes         (This, Named (This, Name)));
   function Integer_Value (This : Statement; Name : Str) return Long       is (Integer_Value (This, Named (This, Name)));
   function Float_Value   (This : Statement; Name : Str) return Long_Float is (Float_Value   (This, Named (This, Name)));
   function Boolean_Value (This : Statement; Name : Str) return Boolean    is (Boolean_Value (This, Named (This, Name)));

   ----------
   -- Rows --
   ----------

   function Number        (This : Row)                    return Positive   is (This.Position);
   function Is_Null       (This : Row; Column : Str)      return Boolean    is (Is_Null       (This.Source.all, Column));
   function Text          (This : Row; Column : Str)      return Str_UTF8   is (Text          (This.Source.all, Column));
   function Bytes         (This : Row; Column : Str)      return Str        is (Bytes         (This.Source.all, Column));
   function Integer_Value (This : Row; Column : Str)      return Long       is (Integer_Value (This.Source.all, Column));
   function Float_Value   (This : Row; Column : Str)      return Long_Float is (Float_Value   (This.Source.all, Column));
   function Boolean_Value (This : Row; Column : Str)      return Boolean    is (Boolean_Value (This.Source.all, Column));
   function Is_Null       (This : Row; Column : Positive) return Boolean    is (Is_Null       (This.Source.all, Column));
   function Text          (This : Row; Column : Positive) return Str_UTF8   is (Text          (This.Source.all, Column));
   function Bytes         (This : Row; Column : Positive) return Str        is (Bytes         (This.Source.all, Column));
   function Integer_Value (This : Row; Column : Positive) return Long       is (Integer_Value (This.Source.all, Column));
   function Float_Value   (This : Row; Column : Positive) return Long_Float is (Float_Value   (This.Source.all, Column));
   function Boolean_Value (This : Row; Column : Positive) return Boolean    is (Boolean_Value (This.Source.all, Column));

   function Has_Element (Position : Row) return Boolean is (Position.Source /= null and then Position.Position > 0);

   function First (Object : Row_Walk) return Row
      is ((Source => Object.Source, Position => (if Next_Row (Object.Source.all) then 1 else 0)));

   function Next (Object : Row_Walk; Position : Row) return Row
      is ((Source   => Object.Source,
           Position => (if Position.Position > 0 and then Next_Row (Object.Source.all) then Position.Position + 1 else 0)));

   function Rows (This : in out Statement) return Row_Walk is (Source => To_View (This'Address));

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

   BOOKKEEPING : constant Str :=
      "CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY, applied INTEGER NOT NULL)";
   RECORD_STEP : constant Str :=
      "INSERT INTO schema_migrations (version, applied) VALUES (?1, CAST(strftime('%s', 'now') AS INTEGER))";
   HAS_TABLE   : constant Str := "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name = 'schema_migrations'";
   LAST_STEP   : constant Str := "SELECT coalesce(max(version), 0) FROM schema_migrations";

   function Count_Of (This : in out Database; Sql : Str) return Natural is
      Query : Statement;
      begin
         Prepare (This, Query, Sql);
         return (if Next_Row (Query) then Natural (Integer_Value (Query, 1)) else 0);
      end;

   function Schema_Version (This : in out Database) return Natural
      is (if Count_Of (This, HAS_TABLE) = 0 then 0 else Count_Of (This, LAST_STEP));

   procedure Run_Step (This : in out Database; Each : Migration_Step) is
      NUMBER    : constant Positive := Each.Version;
      Record_It : Statement;
      begin
         begin
            Run_Script (This, Each.Sql.all);
         exception
            when Error : Database_Error | Constraint_Violation =>
               raise Database_Error with "migration " & To_String (Step_Image (NUMBER)) & ": " & Exception_Message (Error);
         end;
         Prepare (This, Record_It, RECORD_STEP);
         Bind (Record_It, 1, Long (NUMBER));
         Run (Record_It);
      end;

   procedure Apply_Migrations (This : in out Database; Steps : Step_List) is
      Current : Natural;
      begin
         Check_Migration_Order (Steps);
         Begin_Transaction (This, Immediate => True);
         begin
            Run_Script (This, BOOKKEEPING);
            Current := Count_Of (This, LAST_STEP);
            for Each of Steps loop
               if Each.Version > Current then Run_Step (This, Each); end if;
            end loop;
            Commit (This);
         exception
            when others =>
               Rollback (This);
               raise;
         end;
      end;

   ----------------
   -- Per_Worker --
   ----------------

   package body Per_Worker is

      Connections : array (Worker_Index) of aliased Database;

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

      procedure Open (Worker : Worker_Index) is
         begin
            Gate.Seize;
            begin
               Open (Connections (Worker), Path, Settings);
               if Schema'Length > 0 then Run_Script (Connections (Worker), Schema);       end if;
               if Steps'Length > 0  then Apply_Migrations (Connections (Worker), Steps); end if;
            exception when others =>
               Gate.Release;
               raise;
            end;
            Gate.Release;
         end;

      procedure Close      (Worker : Worker_Index)                  is begin Close (Connections (Worker)); end;
      function  Connection (Worker : Worker_Index) return Reference is ((Element => Connections (Worker)'Access));

   end;

end;
