with Ada.Iterator_Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

-- Loops over the elements of an array or the members of an object. The loop variable is the child's node, so the
-- path accessors read inside it with From. The walk underneath is First_Child and Next_Sibling. An iterator
-- refers to its document, which must outlive the loop.
package Sparrow.Json.Iteration is

  function Has_Element (Position : Node_Count) return Boolean is (Position /= No_Node);

  package Node_Iterators is new Ada.Iterator_Interfaces (Node_Count, Has_Element);

  type Child_Walk is new Node_Iterators.Forward_Iterator with private;

  function Elements (This : Document; Path : Str_UTF8 := ""; From : Node_Count := Root) return Child_Walk;
  function Members  (This : Document; Path : Str_UTF8 := ""; From : Node_Count := Root) return Child_Walk;

private

  type Document_View is access constant Document;

  type Child_Walk is new Node_Iterators.Forward_Iterator with record
      Source : Document_View;
      Parent : Node_Count; -- No_Node: nothing to walk
    end record;

  function First (Object : Child_Walk)                      return Node_Count;
  function Next  (Object : Child_Walk; Position : Node_Count) return Node_Count;

end;
