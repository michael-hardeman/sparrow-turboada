with Ada.Iterator_Interfaces;
with Sparrow.Strings;         use Sparrow.Strings;

package Sparrow.Json.Iteration is

  ----------------
  -- Child_Walk --
  ----------------

  function Has_Element (Position : Node_Count) return Boolean is (Position /= NO_NODE);

  package Node_Iterators is new Ada.Iterator_Interfaces (Node_Count, Has_Element);

  type Child_Walk is new Node_Iterators.Forward_Iterator with private;

  function Elements (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk;
  function Members  (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk;

private

  type Document_View is access constant Document;

  type Child_Walk is new Node_Iterators.Forward_Iterator with record
      Source : Document_View;
      Parent : Node_Count;
    end record;

  function First (Object : Child_Walk)                        return Node_Count;
  function Next  (Object : Child_Walk; Position : Node_Count) return Node_Count;

end;
