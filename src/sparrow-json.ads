with Ada.Finalization;
with Ada.Iterator_Interfaces;

package Sparrow.Json is

   --------------
   -- Document --
   --------------

   type Kind is (Null_Kind, True_Kind, False_Kind, Number_Kind, String_Kind, Array_Kind, Object_Kind);

   type    Node_Count is range 0..2 ** 20;
   subtype Node_Index is Node_Count range 1..Node_Count'Last;

   NO_NODE   : constant Node_Count := 0;
   ROOT      : constant Node_Index := 1;
   MAX_DEPTH : constant            := 64;

   type Document (Node_Capacity : Node_Index; Text_Capacity : Positive) is limited private;

   type Parse_Options is record
         Allow_Nul : Boolean := False;
      end record;

   DEFAULT_OPTIONS : constant Parse_Options := (others => <>);

   procedure Parse (This : in out Document; Source : Str; Valid : in out Boolean; Options : Parse_Options := DEFAULT_OPTIONS);

   function Is_Valid (This : Document) return Boolean;

   -----------
   -- Nodes --
   -----------

   function Kind_Of       (This : Document; Item : Node_Count)                   return Kind;
   function Member        (This : Document; Object : Node_Count; Name : Str_UTF8) return Node_Count;
   function First_Child   (This : Document; Item : Node_Count)                   return Node_Count;
   function Next_Sibling  (This : Document; Item : Node_Count)                   return Node_Count;
   function Child_Count   (This : Document; Item : Node_Count)                   return Natural;
   function Name          (This : Document; Item : Node_Count)                   return Str_UTF8;
   function Value         (This : Document; Item : Node_Count)                   return Str_UTF8;
   function Boolean_Value (This : Document; Item : Node_Count)                   return Boolean;
   function Element       (This : Document; List : Node_Count; Position : Natural) return Node_Count;

   procedure Get_Integer (This : Document; Item : Node_Count; Value : in out Long;       Valid : in out Boolean);
   procedure Get_Float   (This : Document; Item : Node_Count; Value : in out Long_Float; Valid : in out Boolean);

   -----------
   -- Paths --
   -----------

   function Find          (This : Document; Path : Str_UTF8; From : Node_Count := ROOT) return Node_Count;
   function Has           (This : Document; Path : Str_UTF8; From : Node_Count := ROOT) return Boolean
      is (Find (This, Path, From) /= NO_NODE);
   function Length        (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Natural;

   function Text          (This : Document; Path : Str_UTF8; Default : Str_UTF8   := "";    From : Node_Count := ROOT)
      return Str_UTF8;
   function Integer_Value (This : Document; Path : Str_UTF8; Default : Long       := 0;     From : Node_Count := ROOT)
      return Long;
   function Float_Value   (This : Document; Path : Str_UTF8; Default : Long_Float := 0.0;   From : Node_Count := ROOT)
      return Long_Float;
   function Boolean_Value (This : Document; Path : Str_UTF8; Default : Boolean    := False; From : Node_Count := ROOT)
      return Boolean;

   -----------
   -- Rules --
   -----------

   type Shape is (Text_Shape, Number_Shape, Integer_Shape, Boolean_Shape, Array_Shape, Object_Shape, Any_Shape);

   MAX_RULE_PATH : constant := 64;

   type Rule      is private;
   type Rule_List is array (Positive range <>) of Rule;

   function Required (Path     : Str_UTF8;
                      Of_Shape : Shape;
                      Shortest : Natural := 0;
                      Longest  : Natural := Natural'Last;
                      Least    : Long    := Long'First;
                      Most     : Long    := Long'Last) return Rule;

   function Optional (Path     : Str_UTF8;
                      Of_Shape : Shape;
                      Shortest : Natural := 0;
                      Longest  : Natural := Natural'Last;
                      Least    : Long    := Long'First;
                      Most     : Long    := Long'Last) return Rule;

   function Problem (This : Document; Rules : Rule_List; From : Node_Count := ROOT) return Str_UTF8;

   ---------------
   -- Iteration --
   ---------------

   --   for Item in Elements (Doc, "tags") loop ... Value (Doc, Item) ... end loop;
   --   for Item in Members  (Doc, "user") loop ... Name (Doc, Item) ... end loop;

   function Has_Element (Position : Node_Count) return Boolean is (Position /= NO_NODE);

   package Node_Iterators is new Ada.Iterator_Interfaces (Node_Count, Has_Element);

   type Child_Walk is new Node_Iterators.Forward_Iterator with private;

   function Elements (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk;
   function Members  (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk;

   -------------
   -- Builder --
   -------------

   -- Writes JSON into a Buffer. A misuse (a value without a key in an object, an unbalanced close, ...) clears
   -- Well_Formed and the rest of the output is dropped.

   type Builder (Into : not null access Buffer) is limited private;

   function Well_Formed (This : Builder) return Boolean;
   function Complete    (This : Builder) return Boolean;

   procedure Begin_Object (This : in out Builder);
   procedure End_Object   (This : in out Builder);
   procedure Begin_Array  (This : in out Builder);
   procedure End_Array    (This : in out Builder);
   procedure Key          (This : in out Builder; Name : Str_UTF8);

   procedure Value      (This : in out Builder; Text : Str_UTF8);
   procedure Value      (This : in out Builder; Number : Long);
   procedure Value      (This : in out Builder; Number : Long_Float);
   procedure Value      (This : in out Builder; Flag : Boolean);
   procedure Null_Value (This : in out Builder);
   procedure Raw_Value  (This : in out Builder; Fragment : Str_UTF8);

   procedure Member      (This : in out Builder; Name : Str_UTF8; Text : Str_UTF8);
   procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long);
   procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long_Float);
   procedure Member      (This : in out Builder; Name : Str_UTF8; Flag : Boolean);
   procedure Null_Member (This : in out Builder; Name : Str_UTF8);

   -- Appends Text as a quoted, escaped JSON string.
   procedure Append_String (To : in out Buffer; Text : Str_UTF8);

private

   type Rule is record
         Path        : Str (1..MAX_RULE_PATH)    := (others => ' ');
         Path_Length : Natural range 0..MAX_RULE_PATH := 0;
         Needed      : Boolean                   := True;
         Of_Shape    : Shape                     := Any_Shape;
         Shortest    : Natural                   := 0;
         Longest     : Natural                   := Natural'Last;
         Least       : Long                      := Long'First;
         Most        : Long                      := Long'Last;
      end record;

   type Node is record
         Of_Kind      : Kind       := Null_Kind;
         Key          : Span;
         Value        : Span;
         First_Child  : Node_Count := NO_NODE;
         Next_Sibling : Node_Count := NO_NODE;
      end record;

   type Node_Array        is array (Node_Index range <>) of Node;
   type Node_Array_Access is access Node_Array;

   type Document (Node_Capacity : Node_Index; Text_Capacity : Positive) is new Ada.Finalization.Limited_Controlled with record
         -- TODO: BUG-2, BUG-3: a discriminant array here is sized to the subtype's maximum, and a default that uses the discriminant is not evaluated.
         Nodes       : Node_Array_Access;
         Node_Total  : Node_Count := 0;
         Text_Length : Natural    := 0;
         Parsed      : Boolean    := False;
         -- TODO: BUG-11: a component after a discriminant array overlaps it, so the text is allocated in Initialize.
         Text        : Sparrow.Ptr_Str;
      end record;

   procedure Initialize (This : in out Document);
   procedure Finalize   (This : in out Document);

   function Is_Valid (This : Document) return Boolean is (This.Parsed);

   type Document_View is access constant Document;

   type Child_Walk is new Node_Iterators.Forward_Iterator with record
         Source : Document_View;
         Parent : Node_Count;
      end record;

   function First (Object : Child_Walk)                        return Node_Count;
   function Next  (Object : Child_Walk; Position : Node_Count) return Node_Count;

   type Depth is range 0..MAX_DEPTH;

   type Level is record
         In_Object : Boolean := False;
         Has_Items : Boolean := False;
         After_Key : Boolean := False;
      end record;

   type Level_Stack is array (Depth range 1..Depth'Last) of Level;

   type Builder (Into : not null access Buffer) is limited record
         Levels  : Level_Stack;
         Current : Depth   := 0;
         Done    : Boolean := False;
         Sound   : Boolean := True;
      end record;

   function Well_Formed (This : Builder) return Boolean is (This.Sound);
   function Complete    (This : Builder) return Boolean is (This.Done and then This.Current = 0);

end;
