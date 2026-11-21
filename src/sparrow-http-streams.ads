with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Streams is

  ----------------
  -- Connection --
  ----------------

  procedure Send       (Target : Connection_Id; Text : Str_UTF8);
  procedure Send_Bytes (Target : Connection_Id; Data : Str);
  procedure Close      (Target : Connection_Id);
  function  Is_Open    (Target : Connection_Id) return Boolean;

  -----------
  -- Group --
  -----------

  type Group (Capacity : Positive) is limited private;

  procedure Add        (This : in out Group; Member : Connection_Id; Added : in out Boolean);
  procedure Add        (This : in out Group; Member : Connection_Id);
  procedure Remove     (This : in out Group; Member : Connection_Id);
  procedure Send       (This : in out Group; Text : Str_UTF8);
  procedure Send_Bytes (This : in out Group; Data : Str);
  function  Count      (This : Group) return Natural;

private

  type Member_Array is array (Positive range <>) of Connection_Id;

  protected type Group (Capacity : Positive) is
    procedure Add     (Member : Connection_Id; Added : in out Boolean);
    procedure Remove  (Member : Connection_Id);
    procedure Prune;
    function  Members return Member_Array;
  private
    Items : Member_Array (1..Capacity);
    Total : Natural := 0;
  end;

end;
