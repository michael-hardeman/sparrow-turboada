with Unchecked_Conversion;
with Unchecked_Deallocation;
with System;

package body Sparrow.Templates is

   MAX_SECTION_DEPTH : constant := 100;
   MAX_STACK_DEPTH   : constant := 256;
   FIRST_OPERATIONS  : constant := 64;
   FIRST_TEMPLATES   : constant := 16;

   type Scope_Stack  is array (1..MAX_STACK_DEPTH) of Scope;

   type Tag is record
         Valid      : Boolean  := False;
         Triple     : Boolean  := False;
         Sigil      : Char     := ' ';
         Last       : Natural  := 0;
         Name_First : Positive := 1;
         Name_Last  : Natural  := 0;
      end record;

   type Resolution is record
         Kind  : Value_Kind := Absent;
         Where : Scope      := 0;
         First : Positive   := 1;
         Last  : Natural    := 0;
      end record;

   function To_View is new Unchecked_Conversion (System.Address, Library_View);

   procedure Free is new Unchecked_Deallocation (Operation_List, Operation_List_Access);
   procedure Free is new Unchecked_Deallocation (Template, Template_Access);
   procedure Free is new Unchecked_Deallocation (Named_Template_List, Named_Template_List_Access);

   procedure Append_Value (This : Data_Source; Within : Scope; Name : Str_UTF8; To : in out Buffer) is
      begin
         This.On_Append_Value (This.Context, Within, Name, To);
      end;

   ---------------
   -- Compiling --
   ---------------

   function Is_Blank (Symbol : Char) return Boolean is (Symbol in ' ' | HT);

   procedure Add_Operation (This : in out Template; Item : Operation) is
      begin
         if This.Operations = null or else This.Operation_Total = This.Operations'Last then
            declare
               LARGER : constant Operation_List_Access :=
                  new Operation_List (1..(if This.Operations = null then FIRST_OPERATIONS else 2 * This.Operations'Last));
            begin
               if This.Operations /= null then
                  LARGER (1..This.Operation_Total) := This.Operations (1..This.Operation_Total);
                  Free (This.Operations);
               end if;
               This.Operations := LARGER;
            end;
         end if;
         This.Operation_Total                   := This.Operation_Total + 1;
         This.Operations (This.Operation_Total) := Item;
      end;

   function Tag_At (S : Str; First : Positive) return Tag is
      Result  : Tag;
      begin
         Result.Triple := First + 2 <= S'Last and then S (First + 2) = '{';
         declare
            CLOSING : constant Str      := (if Result.Triple then "}}}" else "}}");
            INNER   : constant Positive := First + CLOSING'Length;
         begin
            for Scan in INNER..S'Last - CLOSING'Length + 1 loop
               if S (Scan..Scan + CLOSING'Length - 1) = CLOSING then
                  Result.Last := Scan + CLOSING'Length - 1;
                  exit;
               end if;
            end loop;
            if Result.Last = 0 then return Result; end if;
            Result.Name_First := INNER;
            Result.Name_Last  := Result.Last - CLOSING'Length;
         end;
         if not Result.Triple
            and then Result.Name_First <= Result.Name_Last
            and then S (Result.Name_First) in '#' | '^' | '/' | '!' | '>' | '&' | '='
         then
            Result.Sigil      := S (Result.Name_First);
            Result.Name_First := Result.Name_First + 1;
         end if;
         while Result.Name_First <= Result.Name_Last and then Is_Blank (S (Result.Name_First)) loop
            Result.Name_First := Result.Name_First + 1;
         end loop;
         while Result.Name_Last >= Result.Name_First and then Is_Blank (S (Result.Name_Last)) loop
            Result.Name_Last := Result.Name_Last - 1;
         end loop;
         Result.Valid := Result.Sigil /= '=' and then (Result.Sigil = '!' or else Result.Name_Last >= Result.Name_First);
         return Result;
      end;

   function Kind_Of_Tag (Item : Tag) return Operation_Kind
      is (case Item.Sigil is
            when '#'    => Section_Open,
            when '^'    => Inverted_Open,
            when '/'    => Section_Close,
            when '>'    => Partial,
            when '&'    => Raw_Variable,
            when '!'    => Literal,
            when others => (if Item.Triple then Raw_Variable else Variable));

   procedure Compile (This : in out Template; Source : Str; Valid : in out Boolean) is
      Open_Sections : array (1..MAX_SECTION_DEPTH) of Positive;
      Open_Tags     : array (1..MAX_SECTION_DEPTH) of Positive;
      Open_Total    : Natural  := 0;
      Position      : Positive := 1;
      Literal_First : Positive := 1;

      procedure Refuse (Where : Positive) is
         begin
            This.Error_At := Where;
            Valid         := False;
         end;

      procedure Add_Literal (First : Positive; Last : Natural) is
         begin
            if Last >= First then Add_Operation (This, (Kind => Literal, First => First, Last => Last, Partner => 0)); end if;
         end;

      begin
         Free (This);
         Valid := True;
         if not Sparrow.Valid_Utf8 (Source) then
            Refuse (1);
            return;
         end if;
         This.Source := new Str'(Slid (Source));
         declare
            S : Str renames This.Source.all;
         begin
            while Position <= S'Last - 1 loop
               if S (Position..Position + 1) /= "{{" then
                  Position := Position + 1;
               else
                  declare
                     TAG_FIRST  : constant Positive       := Position;
                     FOUND      : constant Tag            := Tag_At (S, TAG_FIRST);
                     KIND       : constant Operation_Kind := Kind_Of_Tag (FOUND);
                     Line_First : Positive                := TAG_FIRST;
                     After      : Positive                := FOUND.Last + 1;
                  begin
                     if not FOUND.Valid then
                        Refuse (TAG_FIRST);
                        return;
                     end if;
                     while Line_First > Literal_First and then Is_Blank (S (Line_First - 1)) loop Line_First := Line_First - 1; end loop;
                     while After <= S'Last and then Is_Blank (S (After)) loop After := After + 1; end loop;
                     if FOUND.Sigil in '#' | '^' | '/' | '!' | '>'
                        and then (Line_First = 1 or else S (Line_First - 1) = LF)
                        and then (After > S'Last
                                  or else S (After) = LF
                                  or else (S (After) = CR and then After < S'Last and then S (After + 1) = LF))
                     then
                        After := (if After > S'Last then After elsif S (After) = CR then After + 2 else After + 1);
                        Add_Literal (Literal_First, Line_First - 1);
                     else
                        After := FOUND.Last + 1;
                        Add_Literal (Literal_First, TAG_FIRST - 1);
                     end if;
                     case KIND is
                        when Literal =>
                           null;
                        when Section_Open | Inverted_Open =>
                           if Open_Total = Open_Sections'Last then
                              Refuse (TAG_FIRST);
                              return;
                           end if;
                           Add_Operation (This, (Kind => KIND, First => FOUND.Name_First, Last => FOUND.Name_Last, Partner => 0));
                           Open_Total                 := Open_Total + 1;
                           Open_Sections (Open_Total) := This.Operation_Total;
                           Open_Tags (Open_Total)     := TAG_FIRST;
                        when Section_Close =>
                           if Open_Total = 0
                              or else (declare
                                         OPENED : constant Operation := This.Operations (Open_Sections (Open_Total));
                                       begin
                                         S (OPENED.First..OPENED.Last) /= S (FOUND.Name_First..FOUND.Name_Last))
                           then
                              Refuse (TAG_FIRST);
                              return;
                           end if;
                           Add_Operation (This, (Kind    => Section_Close,
                                                 First   => FOUND.Name_First,
                                                 Last    => FOUND.Name_Last,
                                                 Partner => Open_Sections (Open_Total)));
                           This.Operations (Open_Sections (Open_Total)).Partner := This.Operation_Total;
                           Open_Total                                           := Open_Total - 1;
                        when others =>
                           Add_Operation (This, (Kind => KIND, First => FOUND.Name_First, Last => FOUND.Name_Last, Partner => 0));
                     end case;
                     Position      := After;
                     Literal_First := After;
                  end;
               end if;
            end loop;
            Add_Literal (Literal_First, S'Last);
            if Open_Total > 0 then Refuse (Open_Tags (Open_Total)); end if;
         end;
      end;

   function Error_Position (This : Template) return Natural is (This.Error_At);

   procedure Free (This : in out Template) is
      begin
         Free (This.Source);
         Free (This.Operations);
         This.Operation_Total := 0;
         This.Error_At        := 0;
      end;

   ---------------
   -- Rendering --
   ---------------

   procedure Append_Html_Escaped (To : in out Buffer; Text : Str_UTF8) is
      Run_First : Positive := Text'First;
      begin
         for I in Text'Range loop
            declare
               REPLACEMENT : constant Str :=
                  (case Text (I) is
                     when '&'    => "&amp;",
                     when '<'    => "&lt;",
                     when '>'    => "&gt;",
                     when '"'    => "&quot;",
                     when '''    => "&#39;",
                     when others => "");
            begin
               if REPLACEMENT'Length > 0 then
                  Append_Text (To, Text (Run_First..I - 1));
                  Append (To, REPLACEMENT);
                  Run_First := I + 1;
               end if;
            end;
         end loop;
         Append_Text (To, Text (Run_First..Text'Last));
      end;

   function Part_End (Source : Str; First : Positive; Last : Natural) return Natural is
      Dot : Natural := First;
      begin
         while Dot <= Last and then Source (Dot) /= '.' loop Dot := Dot + 1; end loop;
         return Dot - 1;
      end;

   function Resolve (Data : Data_Source; Source : Str; First : Positive; Last : Natural; Stack : Scope_Stack; Depth : Positive)
                    return Resolution is
      function Name (Item : Resolution) return Str_UTF8 is (Str_UTF8 (Source (Item.First..Item.Last)));
      Result : Resolution := (Kind => Absent, Where => Stack (Depth), First => First, Last => Part_End (Source, First, Last));
      Part   : Positive   := Result.Last + 2;
      begin
         if Source (First..Last) = "." then
            return (Kind => Kind_Of (Data, Stack (Depth), "."), Where => Stack (Depth), First => First, Last => Last);
         end if;
         for Level in reverse 1..Depth loop
            Result.Kind := Kind_Of (Data, Stack (Level), Name (Result));
            if Result.Kind /= Absent then
               Result.Where := Stack (Level);
               exit;
            end if;
         end loop;
         while Part <= Last loop
            if Result.Kind /= Object then return (others => <>); end if;
            Result.Where := Item (Data, Result.Where, Name (Result), 1);
            Result.First := Part;
            Result.Last  := Part_End (Source, Part, Last);
            Result.Kind  := Kind_Of (Data, Result.Where, Name (Result));
            Part         := Result.Last + 2;
         end loop;
         return Result;
      end;

   function Find (This : Library; Name : Str) return Template_Access is
      begin
         for I in 1..This.Total loop
            if This.Items (I).Name.all = Name then return This.Items (I).Item; end if;
         end loop;
         return (if This.Older = null then null else Find (This.Older.all, Name));
      end;

   procedure Render_Template (This     : Template;
                              Partials : Library_View;
                              Data     : Data_Source;
                              Stack    : in out Scope_Stack;
                              Depth    : Positive;
                              Into     : in out Buffer;
                              Nesting  : Natural);

   procedure Render_Range (This     : Template;
                           From, To : Natural;
                           Partials : Library_View;
                           Data     : Data_Source;
                           Stack    : in out Scope_Stack;
                           Depth    : Positive;
                           Into     : in out Buffer;
                           Nesting  : Natural) is
      S     : Str renames This.Source.all;
      Index : Natural := From;
      begin
         while Index <= To loop
            declare
               ITEM : constant Operation := This.Operations (Index);
            begin
               case ITEM.Kind is
                  when Literal =>
                     Append (Into, S (ITEM.First..ITEM.Last));
                  when Variable | Raw_Variable =>
                     declare
                        FOUND : constant Resolution := Resolve (Data, S, ITEM.First, ITEM.Last, Stack, Depth);
                        NAME  : constant Str_UTF8   := Str_UTF8 (S (FOUND.First..FOUND.Last));
                        Value : Buffer;
                     begin
                        if FOUND.Kind = Scalar and then ITEM.Kind = Raw_Variable then
                           Append_Value (Data, FOUND.Where, NAME, Into);
                        elsif FOUND.Kind = Scalar then
                           Append_Value (Data, FOUND.Where, NAME, Value);
                           Append_Html_Escaped (Into, Str_UTF8 (Content (Value)));
                           Free (Value);
                        elsif FOUND.Kind = True_Value then
                           Append (Into, "true");
                        end if;
                     end;
                  when Section_Open | Inverted_Open =>
                     declare
                        FOUND : constant Resolution := Resolve (Data, S, ITEM.First, ITEM.Last, Stack, Depth);
                        NAME  : constant Str_UTF8   := Str_UTF8 (S (FOUND.First..FOUND.Last));
                        COUNT : constant Natural    := (if FOUND.Kind in List | Object then Item_Count (Data, FOUND.Where, NAME) else 0);
                        EMPTY : constant Boolean    := FOUND.Kind in Absent | False_Value or else (FOUND.Kind = List and then COUNT = 0);
                     begin
                        if ITEM.Kind = Inverted_Open then
                           if EMPTY then
                              Render_Range (This, Index + 1, ITEM.Partner - 1, Partials, Data, Stack, Depth, Into, Nesting);
                           end if;
                        elsif not EMPTY and then FOUND.Kind in List | Object and then Depth < Stack'Last then
                           for Number in 1..COUNT loop
                              Stack (Depth + 1) := Templates.Item (Data, FOUND.Where, NAME, Number);
                              Render_Range (This, Index + 1, ITEM.Partner - 1, Partials, Data, Stack, Depth + 1, Into, Nesting);
                           end loop;
                        elsif not EMPTY and then FOUND.Kind in True_Value | Scalar then
                           Render_Range (This, Index + 1, ITEM.Partner - 1, Partials, Data, Stack, Depth, Into, Nesting);
                        end if;
                     end;
                     Index := ITEM.Partner;
                  when Section_Close =>
                     null;
                  when Partial =>
                     if Partials /= null and then Nesting < MAX_PARTIAL_DEPTH then
                        declare
                           INCLUDED : constant Template_Access := Find (Partials.all, S (ITEM.First..ITEM.Last));
                        begin
                           if INCLUDED /= null then Render_Template (INCLUDED.all, Partials, Data, Stack, Depth, Into, Nesting + 1); end if;
                        end;
                     end if;
               end case;
               Index := Index + 1;
            end;
         end loop;
      end;

   procedure Render_Template (This     : Template;
                              Partials : Library_View;
                              Data     : Data_Source;
                              Stack    : in out Scope_Stack;
                              Depth    : Positive;
                              Into     : in out Buffer;
                              Nesting  : Natural) is
      begin
         if This.Source /= null and then This.Error_At = 0 and then This.Operation_Total > 0 then
            Render_Range (This, 1, This.Operation_Total, Partials, Data, Stack, Depth, Into, Nesting);
         end if;
      end;

   procedure Render (This : Template; Data : Data_Source; Into : in out Buffer) is
      Stack : Scope_Stack := (1 => Data.Top, others => 0);
      begin
         Render_Template (This, null, Data, Stack, 1, Into, 0);
      end;

   ---------------
   -- Libraries --
   ---------------

   procedure Discard (Item : in out Template_Access) is
      begin
         Free (Item.all);
         Free (Item);
      end;

   procedure Add (This : in out Library; Name : Str_UTF8; Source : Str; Valid : in out Boolean) is
      Item : Template_Access := new Template;
      begin
         Compile (Item.all, Source, Valid);
         if not Valid then
            Discard (Item);
            return;
         end if;
         for I in 1..This.Total loop
            if This.Items (I).Name.all = Str (Name) then
               Discard (This.Items (I).Item);
               This.Items (I).Item := Item;
               return;
            end if;
         end loop;
         if This.Items = null or else This.Total = This.Items'Last then
            declare
               LARGER : constant Named_Template_List_Access :=
                  new Named_Template_List (1..(if This.Items = null then FIRST_TEMPLATES else 2 * This.Items'Last));
            begin
               if This.Items /= null then
                  LARGER (1..This.Total) := This.Items (1..This.Total);
                  Free (This.Items);
               end if;
               This.Items := LARGER;
            end;
         end if;
         This.Total              := This.Total + 1;
         This.Items (This.Total) := (Name => new Str'(Str (Name)), Item => Item);
      end;

   procedure Read_File (Path : Str; Into : in out Ptr_Str; Read : in out Boolean) is
      Size : Long;
      begin
         Into := null;
         Read := False;
         Size := Sparrow.Size (Path);
         if Size <= Long (Sparrow.MAX_BUFFER_CAPACITY) then
            Into := new Str (1..Natural (Size));
            Read := Size = 0 or else Sparrow.Read_Part (Path, 0, Into.all'Address, Natural (Size)) = Natural (Size);
         end if;
      exception
         when Sparrow.Use_Error =>
            Free (Into);
            Read := False;
      end;

   procedure Load_File (This : in out Library; Directory, File_Name, Name : Str; Loaded, Failed : in out Natural) is
      Source : Ptr_Str;
      Read   : Boolean;
      Valid  : Boolean := False;
      begin
         Read_File (Sparrow.Compose (Directory, File_Name), Source, Read);
         if Read and then Sparrow.Valid_Utf8 (Name) then Add (This, Sparrow.To_UTF8 (Name), Source.all, Valid); end if;
         Free (Source);
         if Valid then Loaded := Loaded + 1; else Failed := Failed + 1; end if;
         if not Valid and then This.Older /= null then
            Sparrow.Write_Error ("sparrow: template " & Sparrow.Compose (Directory, File_Name)
                                 & " cannot be read or does not compile: using its older version" & LF);
         end if;
      end;

   procedure Load_Directory (This      : in out Library;
                             Directory : Str;
                             Loaded    : in out Natural;
                             Failed    : in out Natural;
                             Extension : Str     := ".mustache";
                             Reload    : Boolean := False) is
      Names : Str_Unbound;
      First : Positive := 1;
      begin
         Loaded := 0;
         Failed := 0;
         if Reload then
            Free (This.Directory);
            Free (This.Extension);
            This.Directory := new Str'(Directory);
            This.Extension := new Str'(Extension);
         end if;
         begin
            Names := To_Str_Unbound (Sparrow.File_Names (Directory));
         exception
            when Sparrow.Use_Error =>
               Failed := Failed + 1;
               return;
         end;
         for Last in 1..Length (Names) loop
            if Element (Names, Last) = NUL then
               declare
                  FILE_NAME : constant Str := Slice (Names, First, Last - 1);
               begin
                  First := Last + 1;
                  if FILE_NAME'Length > Extension'Length
                     and then FILE_NAME (FILE_NAME'Last - Extension'Length + 1..FILE_NAME'Last) = Extension
                  then
                     Load_File (This, Directory, FILE_NAME, FILE_NAME (FILE_NAME'First..FILE_NAME'Last - Extension'Length),
                                Loaded, Failed);
                  end if;
               end;
            end if;
         end loop;
      end;

   function Contains (This : Library; Name : Str_UTF8) return Boolean is (Find (This, Str (Name)) /= null);

   procedure Render_Named (This : Library; Name : Str; Data : Data_Source; Into : in out Buffer; Found : in out Boolean) is
      ITEM  : constant Template_Access := Find (This, Name);
      Stack : Scope_Stack              := (1 => Data.Top, others => 0);
      begin
         Found := ITEM /= null;
         if Found then Render_Template (ITEM.all, To_View (This'Address), Data, Stack, 1, Into, 0); end if;
      end;

   -- Workers render at the same time, so reloading fills a copy of this call's own and leaves This alone.
   procedure Render (This : Library; Name : Str; Data : Data_Source; Into : in out Buffer; Found : in out Boolean) is
      Fresh          : Library;
      Loaded, Failed : Natural;
      begin
         if This.Directory = null then
            Render_Named (This, Name, Data, Into, Found);
            return;
         end if;
         Fresh.Older := To_View (This'Address);
         Load_Directory (Fresh, This.Directory.all, Loaded, Failed, This.Extension.all);
         Render_Named (Fresh, Name, Data, Into, Found);
         Free (Fresh);
      exception
         when others =>
            Free (Fresh);
            raise;
      end;

   procedure Free (This : in out Library) is
      begin
         for I in 1..This.Total loop
            Free (This.Items (I).Name);
            Discard (This.Items (I).Item);
         end loop;
         Free (This.Items);
         Free (This.Directory);
         Free (This.Extension);
         This.Total := 0;
         This.Older := null;
      end;

   --------------
   -- Bindings --
   --------------

   FIRST_CAPACITY : constant := 32;

   type Set_View is access constant Binding_Set;

   procedure Free    is new Unchecked_Deallocation (Binding_List, Binding_List_Access);
   function  To_Set is new Unchecked_Conversion (System.Address, Set_View);

   -------------
   -- Storage --
   -------------

   function Named (Item : Binding; Within : Scope; Name : Str_UTF8) return Boolean
      is (Item.Owner = Within and then Item.Name /= null and then Item.Name.all = Str (Name));

   function Find (This : Binding_Set; Within : Scope; Name : Str_UTF8) return Natural is
      begin
         for I in 1..This.Total loop
            if Named (This.Items (I), Within, Name) and then This.Items (I).Kind /= Item_Binding then return I; end if;
         end loop;
         return 0;
      end;

   procedure Append (This : in out Binding_Set; Item : Binding) is
      begin
         if This.Items = null or else This.Total = This.Items'Last then
            declare
               LARGER : constant Binding_List_Access :=
                  new Binding_List (1..(if This.Items = null then FIRST_CAPACITY else 2 * This.Items'Last));
            begin
               if This.Items /= null then
                  LARGER (1..This.Total) := This.Items (1..This.Total);
                  Free (This.Items);
               end if;
               This.Items := LARGER;
            end;
         end if;
         This.Total              := This.Total + 1;
         This.Items (This.Total) := Item;
      end;

   procedure Forget (This : in out Binding_Set; Within : Scope; Name : Str_UTF8) is
      Kept : Natural := 0;
      begin
         for I in 1..This.Total loop
            if Named (This.Items (I), Within, Name) then
               Free (This.Items (I).Name);
               Free (This.Items (I).Text);
            else
               Kept              := Kept + 1;
               This.Items (Kept) := This.Items (I);
            end if;
         end loop;
         This.Total := Kept;
      end;

   procedure Add (This : in out Binding_Set; Within : Scope; Name : Str_UTF8; Kind : Binding_Kind;
                  Text : Ptr_Str := null; Flag : Boolean := False; Child : Scope := TOP_SCOPE) is
      begin
         Append (This, (Owner => Within, Name => new Str'(Str (Name)), Kind => Kind, Text => Text, Flag => Flag,
                        Child => Child));
      end;

   function New_Scope (This : in out Binding_Set) return Scope is
      begin
         This.Scope_Total := This.Scope_Total + 1;
         return This.Scope_Total;
      end;

   --------------
   -- Bindings --
   --------------

   procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Str_UTF8; Within : Scope := TOP_SCOPE) is
      begin
         Forget (This, Within, Name);
         Add (This, Within, Name, Text_Binding, Text => new Str'(Str (Value)));
      end;

   procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Long; Within : Scope := TOP_SCOPE) is
      begin
         Set (This, Name, Sparrow.To_UTF8 (Sparrow.Image (Value)), Within);
      end;

   procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Boolean; Within : Scope := TOP_SCOPE) is
      begin
         Forget (This, Within, Name);
         Add (This, Within, Name, Flag_Binding, Flag => Value);
      end;

   procedure Set_Empty_List (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) is
      begin
         Forget (This, Within, Name);
         Add (This, Within, Name, Empty_List_Binding);
      end;

   function Add_Item (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) return Scope is
      begin
         if Find (This, Within, Name) /= 0 then Forget (This, Within, Name); end if;
         return CHILD : constant Scope := New_Scope (This) do
            Add (This, Within, Name, Item_Binding, Child => CHILD);
         end return;
      end;

   function Add_Object (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) return Scope is
      begin
         Forget (This, Within, Name);
         return CHILD : constant Scope := New_Scope (This) do
            Add (This, Within, Name, Object_Binding, Child => CHILD);
         end return;
      end;

   procedure Clear (This : in out Binding_Set) is
      begin
         for I in 1..This.Total loop
            Free (This.Items (I).Name);
            Free (This.Items (I).Text);
         end loop;
         This.Total       := 0;
         This.Scope_Total := TOP_SCOPE;
      end;

   procedure Free (This : in out Binding_Set) is
      begin
         Clear (This);
         Free (This.Items);
      end;

   overriding procedure Finalize (This : in out Binding_Set) is
      begin
         Free (This);
      end;

   procedure Add_Rows (This : in out Binding_Set; Name : Str_UTF8; From : in out Rows; Within : Scope := TOP_SCOPE) is
      Item : Scope;
      begin
         Set_Empty_List (This, Name, Within);
         while Next_Row (From) loop
            Item := Add_Item (This, Name, Within);
            for Column in 1..Column_Count (From) loop
               declare
                  KEY : constant Str_UTF8 := Str_UTF8 (Column_Name (From, Column));
               begin
                  if Is_Null (From, Column) then Set (This, KEY, False, Within => Item);
                  else                           Set (This, KEY, Text (From, Column), Within => Item);
                  end if;
               end;
            end loop;
         end loop;
      end;

   ------------
   -- Source --
   ------------

   function Kind_Of (This : Binding_Set; Within : Scope; Name : Str_UTF8) return Value_Kind is
      begin
         if Name = "." then return Object; end if;
         for I in 1..This.Total loop
            declare
               ITEM : Binding renames This.Items (I);
            begin
               if Named (ITEM, Within, Name) then
                  return (case ITEM.Kind is
                            when Text_Binding                      => Scalar,
                            when Flag_Binding                      => (if ITEM.Flag then True_Value else False_Value),
                            when Item_Binding | Empty_List_Binding => List,
                            when Object_Binding                    => Object);
               end if;
            end;
         end loop;
         return Absent;
      end;

   procedure Append_Value (This : Binding_Set; Within : Scope; Name : Str_UTF8; To : in out Buffer) is
      FOUND : constant Natural := Find (This, Within, Name);
      begin
         if FOUND /= 0 and then This.Items (FOUND).Kind = Text_Binding then
            Append (To, This.Items (FOUND).Text.all);
         end if;
      end;

   function Item_Count (This : Binding_Set; Within : Scope; Name : Str_UTF8) return Natural is
      Count : Natural := 0;
      begin
         for I in 1..This.Total loop
            if Named (This.Items (I), Within, Name) then
               case This.Items (I).Kind is
                  when Item_Binding   => Count := Count + 1;
                  when Object_Binding => return 1;
                  when others         => null;
               end case;
            end if;
         end loop;
         return Count;
      end;

   function Item (This : Binding_Set; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope is
      Seen : Natural := 0;
      begin
         for I in 1..This.Total loop
            if Named (This.Items (I), Within, Name) and then This.Items (I).Kind in Item_Binding | Object_Binding then
               Seen := Seen + 1;
               if Seen = Index then return This.Items (I).Child; end if;
            end if;
         end loop;
         return Within;
      end;

   function  Kind_In   (Context : System.Address; Within : Scope; Name : Str_UTF8)                    return Value_Kind
      is (Kind_Of (To_Set (Context).all, Within, Name));
   function  Count_In  (Context : System.Address; Within : Scope; Name : Str_UTF8)                    return Natural
      is (Item_Count (To_Set (Context).all, Within, Name));
   function  Item_In   (Context : System.Address; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope
      is (Item (To_Set (Context).all, Within, Name, Index));
   procedure Append_In (Context : System.Address; Within : Scope; Name : Str_UTF8; To : in out Buffer) is
      begin
         Append_Value (To_Set (Context).all, Within, Name, To);
      end;

   function Source (This : Binding_Set) return Data_Source
      is ((Context         => This'Address,
           Top             => TOP_SCOPE,
           On_Kind_Of      => Kind_In'Access,
           On_Append_Value => Append_In'Access,
           On_Item_Count   => Count_In'Access,
           On_Item         => Item_In'Access));

   ---------------
   -- Json Data --
   ---------------

   -- Its callbacks share names with the binding sets' above, so they live in a package of their own.
   package Json_Sources is
      function Source (Document : Json.Document; Start : Json.Node_Index) return Data_Source;
   end;

   package body Json_Sources is
      use Sparrow.Json;

      type Document_View is access constant Document;

      function To_View is new Unchecked_Conversion (System.Address, Document_View);

      function Node_Of (Context : System.Address; Within : Scope; Name : Str_UTF8) return Node_Count
         is (if Within > Scope (Node_Count'Last) then NO_NODE
             elsif Name = "."                    then Node_Count (Within)
             else Member (To_View (Context).all, Node_Count (Within), Name));

      function Kind_Of (Context : System.Address; Within : Scope; Name : Str_UTF8) return Value_Kind
         is (declare
               NODE : constant Node_Count := Node_Of (Context, Within, Name);
             begin
               (if NODE = NO_NODE then Absent
                else (case Kind_Of (To_View (Context).all, NODE) is
                        when Null_Kind | False_Kind    => False_Value,
                        when True_Kind                 => True_Value,
                        when Number_Kind | String_Kind => Scalar,
                        when Array_Kind                => List,
                        when Object_Kind               => Object)));

      procedure Append_Value (Context : System.Address; Within : Scope; Name : Str_UTF8; To : in out Buffer) is
         begin
            Append_Text (To, Value (To_View (Context).all, Node_Of (Context, Within, Name)));
         end;

      function Item_Count (Context : System.Address; Within : Scope; Name : Str_UTF8) return Natural
         is (declare
               NODE : constant Node_Count := Node_Of (Context, Within, Name);
             begin
               (case Kind_Of (To_View (Context).all, NODE) is
                  when Array_Kind  => Child_Count (To_View (Context).all, NODE),
                  when Object_Kind => 1,
                  when others      => 0));

      function Nth_Child (Document : Json.Document; Node : Node_Count; Index : Positive) return Node_Count is
         Child : Node_Count := First_Child (Document, Node);
         begin
            for Skip in 2..Index loop
               exit when Child = NO_NODE;
               Child := Next_Sibling (Document, Child);
            end loop;
            return Child;
         end;

      function Item (Context : System.Address; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope
         is (declare
               DOCUMENT : Json.Document renames To_View (Context).all;
               NODE     : constant Node_Count := Node_Of (Context, Within, Name);
             begin
               (case Kind_Of (DOCUMENT, NODE) is
                  when Object_Kind => Scope (NODE),
                  when Array_Kind  => (declare
                                         CHILD : constant Node_Count := Nth_Child (DOCUMENT, NODE, Index);
                                       begin
                                         (if CHILD = NO_NODE then Within else Scope (CHILD))),
                  when others      => Within));

      function Source (Document : Json.Document; Start : Json.Node_Index) return Data_Source
         is ((Context         => Document'Address,
              Top             => Scope (Start),
              On_Kind_Of      => Kind_Of'Access,
              On_Append_Value => Append_Value'Access,
              On_Item_Count   => Item_Count'Access,
              On_Item         => Item'Access));
   end;

   function Source (Document : Json.Document; Start : Json.Node_Index := Json.ROOT) return Data_Source
      is (Json_Sources.Source (Document, Start));

end;
