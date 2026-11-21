with Ada.Finalization;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Templates.Bindings is

  TOP_SCOPE : constant Scope := 0;

  type Binding_Set is limited private;

  procedure Set            (This : in out Binding_Set; Name : Str_UTF8; Value : Str_UTF8; Within : Scope := TOP_SCOPE);
  procedure Set            (This : in out Binding_Set; Name : Str_UTF8; Value : Long;     Within : Scope := TOP_SCOPE);
  procedure Set            (This : in out Binding_Set; Name : Str_UTF8; Value : Boolean;  Within : Scope := TOP_SCOPE);
  procedure Set_Empty_List (This : in out Binding_Set; Name : Str_UTF8;                   Within : Scope := TOP_SCOPE);
  procedure Clear          (This : in out Binding_Set);
  procedure Free           (This : in out Binding_Set);
  function  Source         (This : Binding_Set) return Data_Source;

  function Add_Item   (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) return Scope;
  function Add_Object (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) return Scope;

  generic
    type Rows (<>) is limited private;
    with function Next_Row     (From : in out Rows)                return Boolean  is <>;
    with function Column_Count (From : Rows)                       return Natural  is <>;
    with function Column_Name  (From : Rows; Column : Positive)    return Str      is <>;
    with function Is_Null      (From : Rows; Column : Positive)    return Boolean  is <>;
    with function Text         (From : Rows; Column : Positive)    return Str_UTF8 is <>;
  procedure Add_Rows (This : in out Binding_Set; Name : Str_UTF8; From : in out Rows; Within : Scope := TOP_SCOPE);

private

  type Binding_Kind is (Text_Binding, Flag_Binding, Item_Binding, Object_Binding, Empty_List_Binding);

  type Binding is record
      Owner : Scope        := TOP_SCOPE;
      Name  : Ptr_Str;
      Kind  : Binding_Kind := Text_Binding;
      Text  : Ptr_Str;
      Flag  : Boolean      := False;
      Child : Scope        := TOP_SCOPE;
    end record;

  type Binding_List        is array (Positive range <>) of Binding;
  type Binding_List_Access is access Binding_List;

  type Binding_Set is new Ada.Finalization.Limited_Controlled with record
      Items       : Binding_List_Access;
      Total       : Natural := 0;
      Scope_Total : Scope   := TOP_SCOPE;
    end record;

  overriding procedure Finalize (This : in out Binding_Set);

end;
