with Unchecked_Conversion;
with System;

package body Sparrow.Json.Iteration is

  function To_View is new Unchecked_Conversion (System.Address, Document_View);

  ----------------
  -- Child_Walk --
  ----------------

  function First (Object : Child_Walk) return Node_Count is
    (if Object.Parent = NO_NODE then NO_NODE else First_Child (Object.Source.all, Object.Parent));
  function Next  (Object : Child_Walk; Position : Node_Count) return Node_Count is
    (Next_Sibling (Object.Source.all, Position));

  function Walk (This : Document; Path : Str_UTF8; From : Node_Count; Wanted : Kind) return Child_Walk is
    (declare
       PARENT : constant Node_Count := Find (This, Path, From);
     begin
       (Source => To_View (This'Address), Parent => (if Kind_Of (This, PARENT) = Wanted then PARENT else NO_NODE)));

  function Elements (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk is
    (Walk (This, Path, From, Array_Kind));
  function Members  (This : Document; Path : Str_UTF8 := ""; From : Node_Count := ROOT) return Child_Walk is
    (Walk (This, Path, From, Object_Kind));

end;
