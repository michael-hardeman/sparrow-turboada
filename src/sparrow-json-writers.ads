with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Json.Writers is

  type Writer is private;

  function Well_Formed (This : Writer) return Boolean;
  function Complete    (This : Writer) return Boolean;

  procedure Begin_Object (This : in out Writer; Into : in out Buffer);
  procedure End_Object   (This : in out Writer; Into : in out Buffer);
  procedure Begin_Array  (This : in out Writer; Into : in out Buffer);
  procedure End_Array    (This : in out Writer; Into : in out Buffer);
  procedure Null_Value   (This : in out Writer; Into : in out Buffer);
  procedure Key          (This : in out Writer; Into : in out Buffer; Name : Str_UTF8);
  procedure Raw_Value    (This : in out Writer; Into : in out Buffer; Fragment : Str_UTF8);
  procedure Value        (This : in out Writer; Into : in out Buffer; Text : Str_UTF8);
  procedure Value        (This : in out Writer; Into : in out Buffer; Number : Long);
  procedure Value        (This : in out Writer; Into : in out Buffer; Number : Long_Float);
  procedure Value        (This : in out Writer; Into : in out Buffer; Flag : Boolean);
  procedure Member       (This : in out Writer; Into : in out Buffer; Name : Str_UTF8; Text : Str_UTF8);
  procedure Member       (This : in out Writer; Into : in out Buffer; Name : Str_UTF8; Number : Long);
  procedure Member       (This : in out Writer; Into : in out Buffer; Name : Str_UTF8; Flag : Boolean);

  procedure Append_String (To : in out Buffer; Text : Str_UTF8);

private

  type Depth is range 0..MAX_DEPTH;

  type Level is record
      In_Object : Boolean := False;
      Has_Items : Boolean := False;
      After_Key : Boolean := False;
    end record;

  type Level_Stack is array (Depth range 1..Depth'Last) of Level;

  type Writer is record
      Levels  : Level_Stack;
      Current : Depth   := 0;
      Done    : Boolean := False;
      Sound   : Boolean := True;
    end record;

  function Well_Formed (This : Writer) return Boolean is (This.Sound);
  function Complete    (This : Writer) return Boolean is (This.Done and then This.Current = 0);

end;
