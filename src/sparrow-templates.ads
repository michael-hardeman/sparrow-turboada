with System;
with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Templates is

  MAX_PARTIAL_DEPTH : constant := 32;

  type Scope      is new Natural;
  type Value_Kind is (Absent, False_Value, True_Value, Scalar, List, Object);
  type Template   is limited private;
  type Library    is limited private;

  type Kind_Action   is access function  (Context : System.Address; Within : Scope; Name : Str_UTF8) return Value_Kind;
  type Count_Action  is access function  (Context : System.Address; Within : Scope; Name : Str_UTF8) return Natural;
  type Item_Action   is access function  (Context : System.Address; Within : Scope; Name : Str_UTF8; Index : Positive)
                                         return Scope;
  type Append_Action is access procedure (Context : System.Address; Within : Scope; Name : Str_UTF8; To : in out Buffer);

  type Data_Source is record
      Context         : System.Address := System.Null_Address;
      Top             : Scope          := 0;
      On_Kind_Of      : Kind_Action;
      On_Append_Value : Append_Action;
      On_Item_Count   : Count_Action;
      On_Item         : Item_Action;
    end record;

  function Kind_Of    (This : Data_Source; Within : Scope; Name : Str_UTF8)                   return Value_Kind is
    (This.On_Kind_Of (This.Context, Within, Name));
  function Item_Count (This : Data_Source; Within : Scope; Name : Str_UTF8)                   return Natural is
    (This.On_Item_Count (This.Context, Within, Name));
  function Item       (This : Data_Source; Within : Scope; Name : Str_UTF8; Index : Positive) return Scope is
    (This.On_Item (This.Context, Within, Name, Index));

  procedure Append_Value        (This : Data_Source; Within : Scope; Name : Str_UTF8; To : in out Buffer);
  procedure Append_Html_Escaped (To : in out Buffer; Text : Str_UTF8);

  ---------------
  -- Templates --
  ---------------

  procedure Compile        (This : in out Template; Source : Str; Valid : in out Boolean);
  procedure Render         (This : Template; Data : Data_Source; Into : in out Buffer);
  procedure Free           (This : in out Template);
  function  Error_Position (This : Template) return Natural;

  ---------------
  -- Libraries --
  ---------------

  procedure Add            (This : in out Library; Name : Str_UTF8; Source : Str; Valid : in out Boolean);
  procedure Load_Directory (This      : in out Library;
                            Directory : Str;
                            Loaded    : in out Natural;
                            Failed    : in out Natural;
                            Extension : Str := ".mustache");
  procedure Render         (This : Library; Name : Str; Data : Data_Source; Into : in out Buffer; Found : in out Boolean);
  procedure Free           (This : in out Library);
  function  Contains       (This : Library; Name : Str_UTF8) return Boolean;

private

  type Operation_Kind is (Literal, Variable, Raw_Variable, Section_Open, Inverted_Open, Section_Close, Partial);

  type Operation is record
      Kind    : Operation_Kind := Literal;
      First   : Positive       := 1;
      Last    : Natural        := 0;
      Partner : Natural        := 0;
    end record;

  type Operation_List        is array (Positive range <>) of Operation;
  type Operation_List_Access is access Operation_List;

  type Template is limited record
      Source          : Ptr_Str;
      Operations      : Operation_List_Access;
      Operation_Total : Natural := 0;
      Error_At        : Natural := 0;
    end record;

  type Template_Access is access Template;

  type Named_Template is record
      Name : Ptr_Str;
      Item : Template_Access;
    end record;

  type Named_Template_List        is array (Positive range <>) of Named_Template;
  type Named_Template_List_Access is access Named_Template_List;

  type Library is limited record
      Items : Named_Template_List_Access;
      Total : Natural := 0;
    end record;

end;
