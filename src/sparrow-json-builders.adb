with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Json.Builders is

  use Writers;

  function Well_Formed (This : Builder) return Boolean is (Well_Formed (This.State));
  function Complete    (This : Builder) return Boolean is (Complete (This.State));

  ---------------
  -- Structure --
  ---------------

  procedure Begin_Object (This : in out Builder)                 is begin Begin_Object (This.State, This.Into.all);       end;
  procedure End_Object   (This : in out Builder)                 is begin End_Object   (This.State, This.Into.all);       end;
  procedure Begin_Array  (This : in out Builder)                 is begin Begin_Array  (This.State, This.Into.all);       end;
  procedure End_Array    (This : in out Builder)                 is begin End_Array    (This.State, This.Into.all);       end;
  procedure Key          (This : in out Builder; Name : Str_UTF8) is begin Key          (This.State, This.Into.all, Name); end;

  ------------
  -- Values --
  ------------

  procedure Value      (This : in out Builder; Text : Str_UTF8) is
    begin Value (This.State, This.Into.all, Text); end;
  procedure Value      (This : in out Builder; Number : Long) is
    begin Value (This.State, This.Into.all, Number); end;
  procedure Value      (This : in out Builder; Number : Long_Float) is
    begin Value (This.State, This.Into.all, Number); end;
  procedure Value      (This : in out Builder; Flag : Boolean) is
    begin Value (This.State, This.Into.all, Flag); end;
  procedure Null_Value (This : in out Builder) is
    begin Null_Value (This.State, This.Into.all); end;
  procedure Raw_Value  (This : in out Builder; Fragment : Str_UTF8) is
    begin Raw_Value (This.State, This.Into.all, Fragment); end;

  -------------
  -- Members --
  -------------

  procedure Member      (This : in out Builder; Name : Str_UTF8; Text : Str_UTF8) is
    begin Key (This, Name); Value (This, Text); end;
  procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long) is
    begin Key (This, Name); Value (This, Number); end;
  procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long_Float) is
    begin Key (This, Name); Value (This, Number); end;
  procedure Member      (This : in out Builder; Name : Str_UTF8; Flag : Boolean) is
    begin Key (This, Name); Value (This, Flag); end;
  procedure Null_Member (This : in out Builder; Name : Str_UTF8) is
    begin Key (This, Name); Null_Value (This); end;

end;
