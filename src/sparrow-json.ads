with Ada.Finalization;
with Sparrow.Buffers;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Json is

  --------------
  -- Document --
  --------------

  type Kind is (Null_Kind, True_Kind, False_Kind, Number_Kind, String_Kind, Array_Kind, Object_Kind);

  type    Node_Count is range 0..2 ** 20;
  subtype Node_Index is Node_Count range 1..Node_Count'Last;

  NO_NODE   : constant Node_Count := 0;
  ROOT      : constant Node_Index := 1;
  MAX_DEPTH : constant          := 64;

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
  function Has           (This : Document; Path : Str_UTF8; From : Node_Count := ROOT) return Boolean is
    (Find (This, Path, From) /= NO_NODE);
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

  type Span is record
      First : Positive := 1;
      Last  : Natural  := 0;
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
      Nodes       : Node_Array_Access;
      Node_Total  : Node_Count := 0;
      Text_Length : Natural    := 0;
      Parsed      : Boolean    := False;
      Text        : Buffers.Ptr_Str;
    end record;

  procedure Initialize (This : in out Document);
  procedure Finalize   (This : in out Document);

  function Is_Valid (This : Document) return Boolean is (This.Parsed);

end;
