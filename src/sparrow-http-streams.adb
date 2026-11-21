with Sparrow.Buffers;       use Sparrow.Buffers;
with Sparrow.Http.Delivery; use Sparrow.Http.Delivery;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.Http.Streams is

  ----------------
  -- Connection --
  ----------------

  procedure Post (Target : Connection_Id; Kind : Job_Kind; Data : Str; Binary : Boolean) is
    Item : Job_Access;
    begin
      if not Is_Live (Target) then return; end if;
      Item            := new Job;
      Item.Kind       := Kind;
      Item.Binary     := Binary;
      Item.Reactor    := Target.Reactor;
      Item.Slot       := Target.Slot;
      Item.Generation := Target.Generation;
      Item.Stream     := Target.Stream;
      if Data'Length > 0 then
        Allocate (Item.Data, Data'Length);
        Append (Item.Data, Data);
      end if;
      Delivery.Post (Item);
    end;

  procedure Send       (Target : Connection_Id; Text : Str_UTF8) is
    begin Post (Target, Push_Data, Str (Text), Binary => False); end;
  procedure Send_Bytes (Target : Connection_Id; Data : Str) is
    begin Post (Target, Push_Data, Data, Binary => True); end;
  procedure Close      (Target : Connection_Id) is
    begin Post (Target, Push_Close, "", Binary => False); end;

  function Is_Open (Target : Connection_Id) return Boolean is (Is_Live (Target));

  -----------
  -- Group --
  -----------

  protected body Group is

    procedure Add (Member : Connection_Id; Added : in out Boolean) is
      begin
        Prune;
        if (for some I in 1..Total => Items (I) = Member) then Added := True; return; end if;
        Added := Total < Capacity;
        if not Added then return; end if;
        Total         := Total + 1;
        Items (Total) := Member;
      end;

    procedure Remove (Member : Connection_Id) is
      begin
        for I in 1..Total loop
          if Items (I) = Member then
            Items (I) := Items (Total);
            Total     := Total - 1;
            return;
          end if;
        end loop;
      end;

    procedure Prune is
      Index : Positive := 1;
      begin
        while Index <= Total loop
          if Is_Live (Items (Index)) then
            Index := Index + 1;
          else
            Items (Index) := Items (Total);
            Total         := Total - 1;
          end if;
        end loop;
      end;

    function Members return Member_Array is (Items (1..Total));

  end;

  procedure Add    (This : in out Group; Member : Connection_Id; Added : in out Boolean) is begin This.Add (Member, Added); end;
  procedure Remove (This : in out Group; Member : Connection_Id)                         is begin This.Remove (Member);     end;

  procedure Add (This : in out Group; Member : Connection_Id) is
    Added : Boolean;
    begin
      This.Add (Member, Added);
    end;

  procedure Send (This : in out Group; Text : Str_UTF8) is
    begin
      This.Prune;
      for Member of This.Members loop Send (Member, Text); end loop;
    end;

  procedure Send_Bytes (This : in out Group; Data : Str) is
    begin
      This.Prune;
      for Member of This.Members loop Send_Bytes (Member, Data); end loop;
    end;

  function Count (This : Group) return Natural is
    MEMBERS : constant Member_Array := This.Members;
    begin
      return Result : Natural := 0 do
        for Member of MEMBERS loop
          if Is_Live (Member) then Result := Result + 1; end if;
        end loop;
      end return;
    end;

end;
