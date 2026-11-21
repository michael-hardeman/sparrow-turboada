with System;
with Unchecked_Conversion;
with Unchecked_Deallocation;
with Sparrow.Encoding;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Templates.Bindings is

  FIRST_CAPACITY : constant := 32;

  type Set_View is access constant Binding_Set;

  procedure Free    is new Unchecked_Deallocation (Binding_List, Binding_List_Access);
  function  To_View is new Unchecked_Conversion (System.Address, Set_View);

  -------------
  -- Storage --
  -------------

  function Named (Item : Binding; Within : Scope; Name : Str_UTF8) return Boolean is
    (Item.Owner = Within and then Item.Name /= null and then Item.Name.all = Str (Name));

  function Find (This : Binding_Set; Within : Scope; Name : Str_UTF8) return Natural is
    begin
      for I in 1..This.Total loop
        if Named (This.Items (I), Within, Name) and then This.Items (I).Kind /= Item_Binding then return I; end if;
      end loop;
      return 0;
    end;

  procedure Append (This : in out Binding_Set; Item : Binding) is
    begin
      if This.Items = null or else This.Total = This.Items'Last then
        declare
          LARGER : constant Binding_List_Access :=
            new Binding_List (1..(if This.Items = null then FIRST_CAPACITY else 2 * This.Items'Last));
        begin
          if This.Items /= null then
            LARGER (1..This.Total) := This.Items (1..This.Total);
            Free (This.Items);
          end if;
          This.Items := LARGER;
        end;
      end if;
      This.Total              := This.Total + 1;
      This.Items (This.Total) := Item;
    end;

  procedure Forget (This : in out Binding_Set; Within : Scope; Name : Str_UTF8) is
    Kept : Natural := 0;
    begin
      for I in 1..This.Total loop
        if Named (This.Items (I), Within, Name) then
          Free (This.Items (I).Name);
          Free (This.Items (I).Text);
        else
          Kept              := Kept + 1;
          This.Items (Kept) := This.Items (I);
        end if;
      end loop;
      This.Total := Kept;
    end;

  procedure Add (This : in out Binding_Set; Within : Scope; Name : Str_UTF8; Kind : Binding_Kind;
                 Text : Ptr_Str := null; Flag : Boolean := False; Child : Scope := TOP_SCOPE) is
    begin
      Append (This, (Owner => Within, Name => new Str'(Str (Name)), Kind => Kind, Text => Text, Flag => Flag,
                     Child => Child));
    end;

  function New_Scope (This : in out Binding_Set) return Scope is
    begin
      This.Scope_Total := This.Scope_Total + 1;
      return This.Scope_Total;
    end;

  --------------
  -- Bindings --
  --------------

  procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Str_UTF8; Within : Scope := TOP_SCOPE) is
    begin
      Forget (This, Within, Name);
      Add (This, Within, Name, Text_Binding, Text => new Str'(Str (Value)));
    end;

  procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Long; Within : Scope := TOP_SCOPE) is
    begin
      Set (This, Name, Encoding.To_UTF8 (Encoding.Decimal_Image (Value)), Within);
    end;

  procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Boolean; Within : Scope := TOP_SCOPE) is
    begin
      Forget (This, Within, Name);
      Add (This, Within, Name, Flag_Binding, Flag => Value);
    end;

  procedure Set_Empty_List (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) is
    begin
      Forget (This, Within, Name);
      Add (This, Within, Name, Empty_List_Binding);
    end;

  function Add_Item (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) return Scope is
    begin
      if Find (This, Within, Name) /= 0 then Forget (This, Within, Name); end if;
      return CHILD : constant Scope := New_Scope (This) do
        Add (This, Within, Name, Item_Binding, Child => CHILD);
      end return;
    end;

  function Add_Object (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := TOP_SCOPE) return Scope is
    begin
      Forget (This, Within, Name);
      return CHILD : constant Scope := New_Scope (This) do
        Add (This, Within, Name, Object_Binding, Child => CHILD);
      end return;
    end;

  procedure Clear (This : in out Binding_Set) is
    begin
      for I in 1..This.Total loop
        Free (This.Items (I).Name);
        Free (This.Items (I).Text);
      end loop;
      This.Total       := 0;
      This.Scope_Total := TOP_SCOPE;
    end;

  procedure Free (This : in out Binding_Set) is
    begin
      Clear (This);
      Free (This.Items);
    end;

  overriding procedure Finalize (This : in out Binding_Set) is
    begin
      Free (This);
    end;

  procedure Add_Rows (This : in out Binding_Set; Name : Str_UTF8; From : in out Rows; Within : Scope := TOP_SCOPE) is
    Item : Scope;
    begin
      Set_Empty_List (This, Name, Within);
      while Next_Row (From) loop
        Item := Add_Item (This, Name, Within);
        for Column in 1..Column_Count (From) loop
          declare
            KEY : constant Str_UTF8 := Str_UTF8 (Column_Name (From, Column));
          begin
            if Is_Null (From, Column) then Set (This, KEY, False, Within => Item);
            else                           Set (This, KEY, Text (From, Column), Within => Item);
            end if;
          end;
        end loop;
      end loop;
    end;

  ------------
  -- Source --
  ------------

  function Kind_Of (This : Binding_Set; Within : Scope; Name : Str_UTF8) return Value_Kind is
    begin
      if Name = "." then return Object; end if;
      for I in 1..This.Total loop
        declare
          ITEM : Binding renames This.Items (I);
        begin
          if Named (ITEM, Within, Name) then
            return (case ITEM.Kind is
                      when Text_Binding                      => Scalar,
                      when Flag_Binding                      => (if ITEM.Flag then True_Value else False_Value),
                      when Item_Binding | Empty_List_Binding => List,
                      when Object_Binding                    => Object);
          end if;
        end;
      end loop;
      return Absent;
    end;

  procedure Append_Value (This : Binding_Set; Within : Scope; Name : Str_UTF8; To : in out Buffer) is
    FOUND : constant Natural := Find (This, Within, Name);
    begin
      if FOUND /= 0 and then This.Items (FOUND).Kind = Text_Binding then
        Append (To, This.Items (FOUND).Text.all);
      end if;
    end;

  function Item_Count (This : Binding_Set; Within : Scope; Name : Str_UTF8) return Natural is
    Count : Natural := 0;
    begin
      for I in 1..This.Total loop
        if Named (This.Items (I), Within, Name) then
          case This.Items (I).Kind is
            when Item_Binding   => Count := Count + 1;
            when Object_Binding => return 1;
            when others         => null;
          end case;
        end if;
      end loop;
      return Count;
    end;

  function Item (This : Binding_Set; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope is
    Seen : Natural := 0;
    begin
      for I in 1..This.Total loop
        if Named (This.Items (I), Within, Name) and then This.Items (I).Kind in Item_Binding | Object_Binding then
          Seen := Seen + 1;
          if Seen = Index then return This.Items (I).Child; end if;
        end if;
      end loop;
      return Within;
    end;

  function  Kind_In   (Context : System.Address; Within : Scope; Name : Str_UTF8)                    return Value_Kind is
    (Kind_Of (To_View (Context).all, Within, Name));
  function  Count_In  (Context : System.Address; Within : Scope; Name : Str_UTF8)                    return Natural is
    (Item_Count (To_View (Context).all, Within, Name));
  function  Item_In   (Context : System.Address; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope is
    (Item (To_View (Context).all, Within, Name, Index));
  procedure Append_In (Context : System.Address; Within : Scope; Name : Str_UTF8; To : in out Buffer) is
    begin
      Append_Value (To_View (Context).all, Within, Name, To);
    end;

  function Source (This : Binding_Set) return Data_Source is
    ((Context         => This'Address,
      Top             => TOP_SCOPE,
      On_Kind_Of      => Kind_In'Access,
      On_Append_Value => Append_In'Access,
      On_Item_Count   => Count_In'Access,
      On_Item         => Item_In'Access));

end;
