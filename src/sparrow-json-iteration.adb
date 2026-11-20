with Ada.Unchecked_Conversion;
with System;

package body Sparrow.Json.Iteration is

  -- A Document is limited, so it is passed by reference and its address is the caller's object
  function To_View is new Ada.Unchecked_Conversion (System.Address, Document_View);

  function First (Object : Child_Walk) return Node_Count is
    (if Object.Parent = No_Node then No_Node else First_Child (Object.Source.all, Object.Parent));

  function Next (Object : Child_Walk; Position : Node_Count) return Node_Count is
    (Next_Sibling (Object.Source.all, Position));

  ----------
  -- Walk --
  ----------

  function Walk (This : Document; Path : Str_UTF8; From : Node_Count; Wanted : Kind) return Child_Walk is
    Parent : constant Node_Count := Find (This, Path, From);
    begin
      return (Source => To_View (This'Address), Parent => (if Kind_Of (This, Parent) = Wanted then Parent else No_Node));
    end;

  function Elements (This : Document; Path : Str_UTF8 := ""; From : Node_Count := Root) return Child_Walk is
    (Walk (This, Path, From, Array_Kind));

  function Members (This : Document; Path : Str_UTF8 := ""; From : Node_Count := Root) return Child_Walk is
    (Walk (This, Path, From, Object_Kind));

end;
