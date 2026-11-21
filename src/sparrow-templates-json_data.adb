with Unchecked_Conversion;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Templates.Json_Data is

   use Sparrow.Json;

   type Document_View is access constant Document;
   function To_View is new Unchecked_Conversion (System.Address, Document_View);

   --  The node Name names inside Within ("." is Within itself).
   function Node_Of (Context : System.Address; Within : Scope; Name : Str_UTF8) return Node_Count is
     (if Within > Scope (Node_Count'Last) then No_Node
      elsif Name = "." then Node_Count (Within)
      else Member (To_View (Context).all, Node_Count (Within), Name));

   function Kind_Of (Context : System.Address; Within : Scope; Name : Str_UTF8) return Value_Kind is
      Node : constant Node_Count := Node_Of (Context, Within, Name);
   begin
      if Node = No_Node then
         return Absent;
      end if;
      return (case Kind_Of (To_View (Context).all, Node) is
                 when Null_Kind | False_Kind     => False_Value,
                 when True_Kind                  => True_Value,
                 when Number_Kind | String_Kind  => Scalar,
                 when Array_Kind                 => List,
                 when Object_Kind                => Object);
   end Kind_Of;

   procedure Append_Value (Context : System.Address; Within : Scope; Name : Str_UTF8; To : in out Buffer)
   is begin
      Append_Text (To, Value (To_View (Context).all, Node_Of (Context, Within, Name)));
   end Append_Value;

   function Item_Count (Context : System.Address; Within : Scope; Name : Str_UTF8) return Natural is
      Node : constant Node_Count := Node_Of (Context, Within, Name);
   begin
      return (case Kind_Of (To_View (Context).all, Node) is
                 when Array_Kind  => Child_Count (To_View (Context).all, Node),
                 when Object_Kind => 1,
                 when others      => 0);
   end Item_Count;

   function Item (Context : System.Address; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope is
      Node  : constant Node_Count := Node_Of (Context, Within, Name);
      Child : Node_Count;
   begin
      case Kind_Of (To_View (Context).all, Node) is
         when Object_Kind =>
            return Scope (Node);
         when Array_Kind =>
            Child := First_Child (To_View (Context).all, Node);
            for Skip in 2 .. Index loop
               exit when Child = No_Node;
               Child := Next_Sibling (To_View (Context).all, Child);
            end loop;
            return (if Child = No_Node then Within else Scope (Child));
         when others =>
            return Within;
      end case;
   end Item;

   function Source (Document : Json.Document; Start : Json.Node_Index := Json.Root) return Data_Source is
     ((Context         => Document'Address,
       Top             => Scope (Start),
       On_Kind_Of      => Kind_Of'Access,
       On_Append_Value => Append_Value'Access,
       On_Item_Count   => Item_Count'Access,
       On_Item         => Item'Access));

end Sparrow.Templates.Json_Data;
