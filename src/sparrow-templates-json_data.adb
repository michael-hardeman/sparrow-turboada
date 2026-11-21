with Unchecked_Conversion;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Templates.Json_Data is

  use Sparrow.Json;

  type Document_View is access constant Document;

  function To_View is new Unchecked_Conversion (System.Address, Document_View);

  function Node_Of (Context : System.Address; Within : Scope; Name : Str_UTF8) return Node_Count is
    (if Within > Scope (Node_Count'Last) then NO_NODE
     elsif Name = "."                    then Node_Count (Within)
     else Member (To_View (Context).all, Node_Count (Within), Name));

  function Kind_Of (Context : System.Address; Within : Scope; Name : Str_UTF8) return Value_Kind is
    (declare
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

  function Item_Count (Context : System.Address; Within : Scope; Name : Str_UTF8) return Natural is
    (declare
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

  function Item (Context : System.Address; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope is
    (declare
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

  function Source (Document : Json.Document; Start : Json.Node_Index := Json.ROOT) return Data_Source is
    ((Context         => Document'Address,
      Top             => Scope (Start),
      On_Kind_Of      => Kind_Of'Access,
      On_Append_Value => Append_Value'Access,
      On_Item_Count   => Item_Count'Access,
      On_Item         => Item'Access));

end;
