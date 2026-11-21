with Sparrow.Buffers;      use Sparrow.Buffers;
with Sparrow.Json.Writers;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Json.Builders is

  type Builder (Into : not null access Buffer) is limited private;

  function Well_Formed (This : Builder) return Boolean;
  function Complete    (This : Builder) return Boolean;

  ---------------
  -- Structure --
  ---------------

  procedure Begin_Object (This : in out Builder);
  procedure End_Object   (This : in out Builder);
  procedure Begin_Array  (This : in out Builder);
  procedure End_Array    (This : in out Builder);
  procedure Key          (This : in out Builder; Name : Str_UTF8);

  ------------
  -- Values --
  ------------

  procedure Value      (This : in out Builder; Text : Str_UTF8);
  procedure Value      (This : in out Builder; Number : Long);
  procedure Value      (This : in out Builder; Number : Long_Float);
  procedure Value      (This : in out Builder; Flag : Boolean);
  procedure Null_Value (This : in out Builder);
  procedure Raw_Value  (This : in out Builder; Fragment : Str_UTF8);

  -------------
  -- Members --
  -------------

  procedure Member      (This : in out Builder; Name : Str_UTF8; Text : Str_UTF8);
  procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long);
  procedure Member      (This : in out Builder; Name : Str_UTF8; Number : Long_Float);
  procedure Member      (This : in out Builder; Name : Str_UTF8; Flag : Boolean);
  procedure Null_Member (This : in out Builder; Name : Str_UTF8);

private

  type Builder (Into : not null access Buffer) is limited record
      State : Writers.Writer;
    end record;

end;
