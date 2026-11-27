with Text_IO;
with Unchecked_Conversion;
with Unchecked_Deallocation;
with System;

package body Sparrow.Json is

   procedure Free is new Unchecked_Deallocation (Node_Array, Node_Array_Access);

   -- TODO: BUG-3, BUG-11: the component defaults never run, so both arrays are allocated here.
   procedure Initialize (This : in out Document) is
      begin
         This.Nodes := new Node_Array (1..This.Node_Capacity);
         This.Text  := new Str (1..This.Text_Capacity);
      end;

   procedure Finalize (This : in out Document) is
      begin
         Free (This.Nodes);
         Sparrow.Free (This.Text);
      end;

   NO_SPAN : constant Span := (First => 1, Last => 0);

   -----------
   -- Parse --
   -----------

   procedure Parse (This : in out Document; Source : Str; Valid : in out Boolean; Options : Parse_Options := DEFAULT_OPTIONS) is
      Malformed : exception;

      Next : Positive := Source'First;

      function At_End  return Boolean is (Next > Source'Last);
      function Current return Char    is (if At_End then NUL else Source (Next));

      procedure Advance                is begin Next := Next + 1; end;
      procedure Take_Space             is begin while Current in ' ' | HT | LF | CR loop Advance; end loop; end;
      procedure Expect (Symbol : Char) is begin if Current /= Symbol then raise Malformed; end if; Advance; end;

      procedure Put (Symbol : Char) is
         begin
            if This.Text_Length >= This.Text_Capacity then raise Malformed; end if;
            This.Text_Length             := This.Text_Length + 1;
            This.Text (This.Text_Length) := Symbol;
         end;

      procedure Take is begin Put (Current); Advance; end;

      procedure Put_Utf8 (Point : Sparrow.Code_Point) is begin for Symbol of Sparrow.Utf8_Of (Point) loop Put (Symbol); end loop; end;

      function Hex_Digit return Natural
         is (declare
               VALUE : constant Integer := Sparrow.Hex_Value (Current);
             begin
               (if VALUE = Sparrow.NOT_HEX then raise Malformed else VALUE));

      function Hex_Quad return Natural is
         Result : Natural := 0;
         begin
            for Count in 1..4 loop Result := Result * 16 + Hex_Digit; Advance; end loop;
            return Result;
         end;

      function Escaped (Symbol : Char) return Char
         is (case Symbol is
               when '"' | '\' | '/' => Symbol,
               when 'b'             => BS,
               when 'f'             => FF,
               when 'n'             => LF,
               when 'r'             => CR,
               when 't'             => HT,
               when others          => raise Malformed);

      procedure Take_Unicode is
         HIGH : constant Natural := Hex_Quad;
         begin
            case HIGH is
               when 16#D800#..16#DBFF# =>
                  Expect ('\');
                  Expect ('u');
                  declare
                     LOW : constant Natural := Hex_Quad;
                  begin
                     if LOW not in 16#DC00#..16#DFFF# then raise Malformed; end if;
                     Put_Utf8 (16#1_0000# + (HIGH - 16#D800#) * 1024 + (LOW - 16#DC00#));
                  end;
               when 16#DC00#..16#DFFF# => raise Malformed;
               when 0                  => if Options.Allow_Nul then Put (NUL); else raise Malformed; end if;
               when others             => Put_Utf8 (HIGH);
            end case;
         end;

      function Parse_String return Span is
         FIRST : constant Positive := This.Text_Length + 1;
         begin
            Expect ('"');
            loop
               case Current is
                  when '"'      => Advance; exit;
                  when '\'      => Advance;
                                   if Current = 'u' then Advance; Take_Unicode; else Put (Escaped (Current)); Advance; end if;
                  when NUL..US  => raise Malformed;
                  when others   => Take;
               end case;
            end loop;
            if not Sparrow.Valid_Utf8 (This.Text (FIRST..This.Text_Length)) then raise Malformed; end if;
            return (First => FIRST, Last => This.Text_Length);
         end;

      function Parse_Key return Span is
         begin
            Take_Space;
            return KEY : constant Span := Parse_String do
               Take_Space;
               Expect (':');
            end return;
         end;

      function New_Node (Of_Kind : Kind) return Node_Index is
         begin
            if This.Node_Total >= This.Node_Capacity then raise Malformed; end if;
            This.Node_Total              := This.Node_Total + 1;
            This.Nodes (This.Node_Total) := (Of_Kind => Of_Kind, others => <>);
            return This.Node_Total;
         end;

      function Parse_Literal (Word : Str; Of_Kind : Kind) return Node_Index is
         begin
            if Source'Last - Next + 1 < Word'Length or else Source (Next..Next + Word'Length - 1) /= Word then raise Malformed; end if;
            Next := Next + Word'Length;
            return New_Node (Of_Kind);
         end;

      procedure Take_Digits is
         begin
            if Current not in '0'..'9' then raise Malformed; end if;
            while Current in '0'..'9' loop Take; end loop;
         end;

      function Parse_Number return Node_Index is
         ITEM  : constant Node_Index := New_Node (Number_Kind);
         FIRST : constant Positive   := This.Text_Length + 1;
         begin
            if Current = '-' then Take; end if;
            if Current = '0' then Take; else Take_Digits; end if;
            if Current = '.' then Take; Take_Digits; end if;
            if Current in 'e' | 'E' then
               Take;
               if Current in '+' | '-' then Take; end if;
               Take_Digits;
            end if;
            This.Nodes (ITEM).Value := (First => FIRST, Last => This.Text_Length);
            return ITEM;
         end;

      function Parse_String_Node return Node_Index is
         ITEM : constant Node_Index := New_Node (String_Kind);
         begin
            This.Nodes (ITEM).Value := Parse_String;
            return ITEM;
         end;

      function Parse_Value (Depth : Natural) return Node_Index;

      function Parse_Container (Depth : Natural; Of_Kind : Kind; Closing : Char) return Node_Index is
         ITEM     : constant Node_Index := New_Node (Of_Kind);
         Previous : Node_Count          := NO_NODE;
         begin
            Advance;
            Take_Space;
            if Current = Closing then Advance; return ITEM; end if;
            loop
               if Depth = MAX_DEPTH then raise Malformed; end if;
               declare
                  KEY   : constant Span       := (if Of_Kind = Object_Kind then Parse_Key else NO_SPAN);
                  CHILD : constant Node_Index := Parse_Value (Depth + 1);
               begin
                  This.Nodes (CHILD).Key := KEY;
                  if Previous = NO_NODE then This.Nodes (ITEM).First_Child          := CHILD;
                  else                       This.Nodes (Previous).Next_Sibling := CHILD;
                  end if;
                  Previous := CHILD;
               end;
               Take_Space;
               exit when Current = Closing;
               Expect (',');
            end loop;
            Advance;
            return ITEM;
         end;

      function Parse_Value (Depth : Natural) return Node_Index is
         begin
            Take_Space;
            case Current is
               when '{'            => return Parse_Container (Depth, Object_Kind, '}');
               when '['            => return Parse_Container (Depth, Array_Kind,  ']');
               when '"'            => return Parse_String_Node;
               when 't'            => return Parse_Literal ("true",  True_Kind);
               when 'f'            => return Parse_Literal ("false", False_Kind);
               when 'n'            => return Parse_Literal ("null",  Null_Kind);
               when '-' | '0'..'9' => return Parse_Number;
               when others         => raise Malformed;
            end case;
         end;

      begin
         Valid       := False;
         This.Parsed := False;
         if Source'Length = 0 then return; end if;
         This.Node_Total  := 0;
         This.Text_Length := 0;
         declare
            TOP : constant Node_Index := Parse_Value (0);
         begin
            Take_Space;
            Valid := At_End and then TOP = ROOT;
         end;
         This.Parsed := Valid;
      exception when Malformed => Valid := False; This.Parsed := False;
      end;

   -----------
   -- Nodes --
   -----------

   function Exists (This : Document; Item : Node_Count) return Boolean
      is (Item /= NO_NODE and then Item <= This.Node_Total and then Item <= This.Node_Capacity);

   function Text_Of (This : Document; Item : Span) return Str
      is (if Item.Last < Item.First or else Item.Last > This.Text_Length or else Item.Last > This.Text_Capacity then ""
          else Str'(This.Text (Item.First..Item.Last)));

   function Forward (Item, Link : Node_Count) return Node_Count is (if Link > Item then Link else NO_NODE);

   function Kind_Of       (This : Document; Item : Node_Count) return Kind
      is (if Exists (This, Item) then This.Nodes (Item).Of_Kind else Null_Kind);
   function Value         (This : Document; Item : Node_Count) return Str_UTF8
      is (if Exists (This, Item) then Str_UTF8 (Text_Of (This, This.Nodes (Item).Value)) else "");
   function Name          (This : Document; Item : Node_Count) return Str_UTF8
      is (if Exists (This, Item) then Str_UTF8 (Text_Of (This, This.Nodes (Item).Key)) else "");
   function First_Child   (This : Document; Item : Node_Count) return Node_Count
      is (if Exists (This, Item) then Forward (Item, This.Nodes (Item).First_Child) else NO_NODE);
   function Next_Sibling  (This : Document; Item : Node_Count) return Node_Count
      is (if Exists (This, Item) then Forward (Item, This.Nodes (Item).Next_Sibling) else NO_NODE);
   function Boolean_Value (This : Document; Item : Node_Count) return Boolean    is (Kind_Of (This, Item) = True_Kind);

   function Child_Count (This : Document; Item : Node_Count) return Natural is
      Child : Node_Count := First_Child (This, Item);
      Total : Natural    := 0;
      begin
         while Exists (This, Child) loop Total := Total + 1; Child := Next_Sibling (This, Child); end loop;
         return Total;
      end;

   function Member (This : Document; Object : Node_Count; Name : Str_UTF8) return Node_Count is
      Child : Node_Count := (if Kind_Of (This, Object) = Object_Kind then First_Child (This, Object) else NO_NODE);
      begin
         while Exists (This, Child) and then Text_Of (This, This.Nodes (Child).Key) /= Str (Name) loop
            Child := Next_Sibling (This, Child);
         end loop;
         return Child;
      end;

   function Element (This : Document; List : Node_Count; Position : Natural) return Node_Count is
      Child : Node_Count := (if Kind_Of (This, List) = Array_Kind then First_Child (This, List) else NO_NODE);
      begin
         for Skipped in 1..Position loop exit when Child = NO_NODE; Child := Next_Sibling (This, Child); end loop;
         return Child;
      end;

   -------------
   -- Numbers --
   -------------

   type Whole_Number is record
         Value : Long    := 0;
         Valid : Boolean := False;
      end record;

   type Real_Number is record
         Value : Long_Float := 0.0;
         Valid : Boolean    := False;
      end record;

   function Integer_Of (This : Document; Item : Node_Count) return Whole_Number is
      Result : Whole_Number;
      begin
         if Kind_Of (This, Item) = Number_Kind then
            Sparrow.Parse_Decimal (Text_Of (This, This.Nodes (Item).Value), Result.Value, Result.Valid);
         end if;
         return (if Result.Valid then Result else (others => <>));
      end;

   function Float_Of (This : Document; Item : Node_Count) return Real_Number
      is (if Kind_Of (This, Item) = Number_Kind and then Value (This, Item)'Length > 0
          then (Value => Long_Float'Value (To_String (Str (Value (This, Item)))), Valid => True)
          else (others => <>));

   function Real_Of (This : Document; Item : Node_Count) return Real_Number is
      begin
         return Float_Of (This, Item);
      exception when Constraint_Error => return (others => <>);
      end;

   procedure Get_Integer (This : Document; Item : Node_Count; Value : in out Long; Valid : in out Boolean) is
      NUMBER : constant Whole_Number := Integer_Of (This, Item);
      begin
         Value := NUMBER.Value;
         Valid := NUMBER.Valid;
      end;

   procedure Get_Float (This : Document; Item : Node_Count; Value : in out Long_Float; Valid : in out Boolean) is
      NUMBER : constant Real_Number := Real_Of (This, Item);
      begin
         Value := NUMBER.Value;
         Valid := NUMBER.Valid;
      end;

   -----------
   -- Paths --
   -----------

   function Step (This : Document; Current : Node_Count; Name : Str_UTF8) return Node_Count
      is (if Name'Length = 0 then NO_NODE
          elsif Kind_Of (This, Current) = Array_Kind and then Name'Length <= 9 and then (for all Symbol of Name => Symbol in '0'..'9')
          then Element (This, Current, Natural (Value (Str (Name))))
          else Member (This, Current, Name));

   function Find (This : Document; Path : Str_UTF8; From : Node_Count := ROOT) return Node_Count
      is (declare
            START : constant Node_Count := (if Exists (This, From) then From else NO_NODE);
            DOT   : constant Natural    := Index (Str (Path), '.');
          begin
            (if    Path'Length = 0 or else START = NO_NODE then START
             elsif DOT = 0                                then Step (This, START, Path)
             elsif DOT = Path'Last                        then NO_NODE
             else Find (This, Str_UTF8'(Path (DOT + 1..Path'Last)), Step (This, START, Str_UTF8'(Path (Path'First..DOT - 1))))));

   function Length (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Natural
      is (declare
            ITEM : constant Node_Count := Find (This, Path, From);
          begin
            (if Kind_Of (This, ITEM) in Array_Kind | Object_Kind then Child_Count (This, ITEM) else 0));

   function Text (This : Document; Path : Str_UTF8; Default : Str_UTF8 := ""; From : Node_Count := ROOT) return Str_UTF8
      is (declare
            ITEM : constant Node_Count := Find (This, Path, From);
          begin
            (if Kind_Of (This, ITEM) = String_Kind then Value (This, ITEM) else Default));

   function Integer_Value (This : Document; Path : Str_UTF8; Default : Long := 0; From : Node_Count := ROOT) return Long
      is (declare
            NUMBER : constant Whole_Number := Integer_Of (This, Find (This, Path, From));
          begin
            (if NUMBER.Valid then NUMBER.Value else Default));

   function Float_Value (This : Document; Path : Str_UTF8; Default : Long_Float := 0.0; From : Node_Count := ROOT)
      return Long_Float
      is (declare
            NUMBER : constant Real_Number := Real_Of (This, Find (This, Path, From));
          begin
            (if NUMBER.Valid then NUMBER.Value else Default));

   function Boolean_Value (This : Document; Path : Str_UTF8; Default : Boolean := False; From : Node_Count := ROOT)
      return Boolean
      is (case Kind_Of (This, Find (This, Path, From)) is
            when True_Kind  => True,
            when False_Kind => False,
            when others     => Default);

   -----------
   -- Rules --
   -----------

   function Make_Rule (Path : Str_UTF8; Needed : Boolean; Of_Shape : Shape; Shortest, Longest : Natural; Least, Most : Long)
      return Rule
      is ((Path        => Head (Str (Path), MAX_RULE_PATH),
           Path_Length => Path'Length,
           Needed      => Needed,
           Of_Shape    => Of_Shape,
           Shortest    => Shortest,
           Longest     => Longest,
           Least       => Least,
           Most        => Most));

   function Required (Path     : Str_UTF8;
                      Of_Shape : Shape;
                      Shortest : Natural := 0;
                      Longest  : Natural := Natural'Last;
                      Least    : Long    := Long'First;
                      Most     : Long    := Long'Last) return Rule
      is (Make_Rule (Path, True, Of_Shape, Shortest, Longest, Least, Most));

   function Optional (Path     : Str_UTF8;
                      Of_Shape : Shape;
                      Shortest : Natural := 0;
                      Longest  : Natural := Natural'Last;
                      Least    : Long    := Long'First;
                      Most     : Long    := Long'Last) return Rule
      is (Make_Rule (Path, False, Of_Shape, Shortest, Longest, Least, Most));

   function Image (Item : Long)    return Str is (Sparrow.Image (Item));
   function Image (Item : Natural) return Str is (Sparrow.Image (Long (Item)));

   function Shape_Name (Of_Shape : Shape) return Str
      is (case Of_Shape is
            when Text_Shape    => "text",
            when Number_Shape  => "a number",
            when Integer_Shape => "an integer",
            when Boolean_Shape => "true or false",
            when Array_Shape   => "an array",
            when Object_Shape  => "an object",
            when Any_Shape     => "a value");

   function Fits (This : Document; Item : Node_Count; Of_Shape : Shape) return Boolean
      is (declare
            KIND : constant Json.Kind := Kind_Of (This, Item);
          begin
            (case Of_Shape is
               when Text_Shape    => KIND = String_Kind,
               when Number_Shape  => KIND = Number_Kind,
               when Integer_Shape => Integer_Of (This, Item).Valid,
               when Boolean_Shape => KIND in True_Kind | False_Kind,
               when Array_Shape   => KIND = Array_Kind,
               when Object_Shape  => KIND = Object_Kind,
               when Any_Shape     => True));

   function Range_Problem (Checked : Rule) return Str
      is (if    Checked.Most  = Long'Last  then "must be at least " & Image (Checked.Least)
          elsif Checked.Least = Long'First then "must be at most "  & Image (Checked.Most)
          else "must be from " & Image (Checked.Least) & " to " & Image (Checked.Most));

   function Units (Count : Natural; Unit : Str) return Str is (Image (Count) & Unit & (if Count = 1 then "" else "s"));

   function Bounds_Problem (Checked : Rule) return Str
      is (declare
            UNIT : constant Str :=
              (case Checked.Of_Shape is
                 when Text_Shape  => " byte",
                 when Array_Shape => " element",
                 when others      => " member");
          begin
            (if    Checked.Longest  = Natural'Last then "must have at least " & Units (Checked.Shortest, UNIT)
             elsif Checked.Shortest = 0            then "must have at most "  & Units (Checked.Longest,  UNIT)
             else "must have " & Image (Checked.Shortest) & " to " & Units (Checked.Longest, UNIT)));

   function Rule_Problem (This : Document; Checked : Rule; From : Node_Count) return Str_UTF8
      is (declare
            PATH    : constant Str_UTF8     := Str_UTF8 (Checked.Path (1..Checked.Path_Length));
            ITEM    : constant Node_Count   := Find (This, PATH, From);
            NUMBER  : constant Whole_Number := Integer_Of (This, ITEM);
            SIZE    : constant Natural      :=
              (case Checked.Of_Shape is
                 when Text_Shape                 => Value (This, ITEM)'Length,
                 when Array_Shape | Object_Shape => Child_Count (This, ITEM),
                 when others                     => 0);
            MISSING : constant Boolean      :=
              ITEM = NO_NODE or else (Kind_Of (This, ITEM) = Null_Kind and then Checked.Of_Shape /= Any_Shape);
            PROBLEM : constant Str          :=
              (if    MISSING                                       then (if Checked.Needed then "required" else "")
               elsif not Fits (This, ITEM, Checked.Of_Shape)       then "must be " & Shape_Name (Checked.Of_Shape)
               elsif Checked.Of_Shape = Integer_Shape
                     and then NUMBER.Value not in Checked.Least..Checked.Most
               then Range_Problem (Checked)
               elsif Checked.Of_Shape in Text_Shape | Array_Shape | Object_Shape
                     and then SIZE not in Checked.Shortest..Checked.Longest
               then Bounds_Problem (Checked)
               else "");
          begin
            (if PROBLEM'Length = 0 then "" else PATH & ": " & Str_UTF8 (PROBLEM)));

   function Problem (This : Document; Rules : Rule_List; From : Node_Count := ROOT) return Str_UTF8 is
      begin
         if Kind_Of (This, From) /= Object_Kind then return "the body must be a JSON object"; end if;
         for Checked of Rules loop
            declare
               FOUND : constant Str_UTF8 := Rule_Problem (This, Checked, From);
            begin
               if FOUND'Length > 0 then return FOUND; end if;
            end;
         end loop;
         return "";
      end;

   ---------------
   -- Iteration --
   ---------------

   function To_View is new Unchecked_Conversion (System.Address, Document_View);

   function First (Object : Child_Walk) return Node_Count
      is (if Object.Parent = NO_NODE then NO_NODE else First_Child (Object.Source.all, Object.Parent));
   function Next  (Object : Child_Walk; Position : Node_Count) return Node_Count
      is (Next_Sibling (Object.Source.all, Position));

   function Walk (This : Document; Path : Str_UTF8; From : Node_Count; Wanted : Kind) return Child_Walk
      is (declare
            PARENT : constant Node_Count := Find (This, Path, From);
          begin
            (Source => To_View (This'Address), Parent => (if Kind_Of (This, PARENT) = Wanted then PARENT else NO_NODE)));

   function Elements (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk
      is (Walk (This, Path, From, Array_Kind));
   function Members  (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk
      is (Walk (This, Path, From, Object_Kind));

   -------------
   -- Builder --
   -------------

   HEX_DIGITS     : constant Str (1..16) := "0123456789abcdef";
   MAX_TEXT       : constant             := 2 ** 26;
   LARGEST_WHOLE  : constant             := 1.0E15;
   PLAIN_EXPONENT : constant             := 20;
   SMALL_EXPONENT : constant             := -6;

   package Float_Text is new Text_IO.Float_IO (Long_Float);

   function Too_Long (Text : Str_UTF8) return Boolean is (Text'Length > MAX_TEXT or else Text'Last = Integer'Last);

   -------------
   -- Strings --
   -------------

   procedure Append_String (To : in out Buffer; Text : Str_UTF8) is
      Start : Integer := Text'First;

      procedure Flush (Before : Integer) is
         begin
            if Before > Start then Append (To, Str (Text (Start..Before - 1))); end if;
         end;

      begin
         if Text'Length = 0 then
            Append (To, '"');
            Append (To, '"');
            return;
         end if;
         Reserve (To, Natural'Min (Text'Length, MAX_BUFFER_CAPACITY - 2) + 2);
         Append (To, '"');
         for I in Text'Range loop
            declare
               SYMBOL : constant Char := Text (I);
            begin
               if SYMBOL in '"' | '\' | NUL..US then
                  Flush (I);
                  Start := I + 1;
                  case SYMBOL is
                     when '"'    => Append (To, "\""");
                     when '\'    => Append (To, "\\");
                     when LF     => Append (To, "\n");
                     when CR     => Append (To, "\r");
                     when HT     => Append (To, "\t");
                     when others =>
                        Append (To, "\u00");
                        Append (To, HEX_DIGITS (Char'Pos (SYMBOL) / 16 + 1));
                        Append (To, HEX_DIGITS (Char'Pos (SYMBOL) mod 16 + 1));
                  end case;
               end if;
            end;
         end loop;
         Flush (Text'Last + 1);
         Append (To, '"');
      end;

   ---------------
   -- Structure --
   ---------------

   function Starts (This : in out Builder) return Boolean is
      begin
         if not This.Sound or else This.Done then
            This.Sound := False;
            return False;
         elsif This.Current = 0 then
            return True;
         end if;
         declare
            TOP : constant Depth := This.Current;
         begin
            if This.Levels (TOP).In_Object then
               This.Sound := This.Levels (TOP).After_Key;
               This.Levels (TOP).After_Key := False;
               return This.Sound;
            end if;
            if This.Levels (TOP).Has_Items then Append (This.Into.all, ','); end if;
            This.Levels (TOP).Has_Items := True;
            return True;
         end;
      end;

   procedure End_Value (This : in out Builder) is
      begin
         if This.Current = 0 then This.Done := True; end if;
      end;

   procedure Put (This : in out Builder; Text : Str) is
      begin
         if Starts (This) then
            Append (This.Into.all, Text);
            End_Value (This);
         end if;
      end;

   procedure Open (This : in out Builder; Bracket : Char; In_Object : Boolean) is
      begin
         if This.Current = Depth'Last then
            This.Sound := False;
         elsif Starts (This) then
            Append (This.Into.all, Bracket);
            This.Current               := This.Current + 1;
            This.Levels (This.Current) := (In_Object => In_Object, Has_Items => False, After_Key => False);
         end if;
      end;

   procedure Close (This : in out Builder; Bracket : Char; In_Object : Boolean) is
      begin
         if not This.Sound
            or else This.Current = 0
            or else This.Levels (This.Current).In_Object /= In_Object
            or else This.Levels (This.Current).After_Key
         then
            This.Sound := False;
         else
            Append (This.Into.all, Bracket);
            This.Current := This.Current - 1;
            End_Value (This);
         end if;
      end;

   procedure Begin_Object (This : in out Builder) is begin Open  (This, '{', In_Object => True);  end;
   procedure End_Object   (This : in out Builder) is begin Close (This, '}', In_Object => True);  end;
   procedure Begin_Array  (This : in out Builder) is begin Open  (This, '[', In_Object => False); end;
   procedure End_Array    (This : in out Builder) is begin Close (This, ']', In_Object => False); end;

   procedure Key (This : in out Builder; Name : Str_UTF8) is
      begin
         if not This.Sound
            or else This.Current = 0
            or else not This.Levels (This.Current).In_Object
            or else This.Levels (This.Current).After_Key
            or else Too_Long (Name)
         then
            This.Sound := False;
         else
            if This.Levels (This.Current).Has_Items then Append (This.Into.all, ','); end if;
            This.Levels (This.Current).Has_Items := True;
            This.Levels (This.Current).After_Key := True;
            Append_String (This.Into.all, Name);
            Append (This.Into.all, ':');
         end if;
      end;

   ------------
   -- Values --
   ------------

   function As_Json (Image : Str) return Str is
      First : Natural := Image'First;
      E     : Natural := Image'First;
      Stop  : Natural;
      begin
         while Image (First) = ' ' loop First := First + 1; end loop;
         while Image (E) /= 'E'    loop E     := E + 1;     end loop;
         Stop := E - 1;
         while Image (Stop) = '0'  loop Stop  := Stop - 1;  end loop;
         declare
            EXPONENT : constant Integer := Integer'Value (To_String (Image (E + 1..Image'Last)));
            SIGN     : constant Str     := (if Image (First) = '-' then "-" else "");
            START    : constant Natural := First + SIGN'Length;
            REST     : constant Str     := Image (START + 2..Stop);
            FIGURES  : constant Str     := Image (START) & REST;
         begin
            return (if EXPONENT in 0..PLAIN_EXPONENT and then REST'Length <= EXPONENT then
                      SIGN & FIGURES & (1..EXPONENT - REST'Length => '0')
                    elsif EXPONENT in 0..PLAIN_EXPONENT then
                      SIGN & FIGURES (FIGURES'First..FIGURES'First + EXPONENT) & "."
                      & FIGURES (FIGURES'First + EXPONENT + 1..FIGURES'Last)
                    elsif EXPONENT in SMALL_EXPONENT..-1 then
                      SIGN & "0." & (1..-EXPONENT - 1 => '0') & FIGURES
                    else
                      SIGN & Image (START) & (if REST'Length > 0 then "." & REST else "") & "e"
                      & Sparrow.Image (Long (EXPONENT)));
         end;
      end;

   function Float_Image (Number : Long_Float) return Str is
      begin
         if abs Number < LARGEST_WHOLE and then Number = Long_Float (Long (Number)) then
            return Sparrow.Image (Long (Number));
         end if;
         for Fraction_Digits in 14..16 loop
            declare
               Text : String (1..32);
            begin
               Float_Text.Put (Text, Number, Aft => Fraction_Digits, Exp => 4);
               if Fraction_Digits = 16 or else Long_Float'Value (Text) = Number then return As_Json (To_Str (Text)); end if;
            end;
         end loop;
         return "0";
      end;

   procedure Value (This : in out Builder; Text : Str_UTF8) is
      begin
         if Starts (This) then
            if Too_Long (Text) then
               This.Sound := False;
            else
               Append_String (This.Into.all, Text);
               End_Value (This);
            end if;
         end if;
      end;

   procedure Value (This : in out Builder; Number : Long) is
      begin
         if Starts (This) then
            Append_Integer (This.Into.all, Number);
            End_Value (This);
         end if;
      end;

   procedure Value (This : in out Builder; Number : Long_Float) is
      begin
         Put (This, (if Number'Valid then Float_Image (Number) else "null"));
      end;

   procedure Value (This : in out Builder; Flag : Boolean) is
      begin
         Put (This, (if Flag then "true" else "false"));
      end;

   procedure Null_Value (This : in out Builder) is
      begin
         Put (This, "null");
      end;

   procedure Raw_Value (This : in out Builder; Fragment : Str_UTF8) is
      begin
         Put (This, Str (Fragment));
      end;

   procedure Member      (This : in out Builder; Name : Str_UTF8; Text : Str_UTF8) is
      begin Key (This, Name); Value (This, Text); end;
   procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long) is
      begin Key (This, Name); Value (This, Number); end;
   procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long_Float) is
      begin Key (This, Name); Value (This, Number); end;
   procedure Member      (This : in out Builder; Name : Str_UTF8; Flag : Boolean) is
      begin Key (This, Name); Value (This, Flag); end;
   procedure Null_Member (This : in out Builder; Name : Str_UTF8) is
      begin Key (This, Name); Null_Value (This); end;

end;
