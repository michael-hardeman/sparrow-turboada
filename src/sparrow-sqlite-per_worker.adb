with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Sqlite.Per_Worker is

  Connections : array (Worker_Index) of aliased Database;

  protected Gate is
    entry     Seize;
    procedure Release;
  private
    Busy : Boolean := False;
  end;

  protected body Gate is
    entry     Seize when not Busy is begin Busy := True;  end;
    procedure Release              is begin Busy := False; end;
  end;

  procedure Open (Worker : Worker_Index) is
    begin
      Gate.Seize;
      begin
        Open (Connections (Worker), Path, Settings);
        if Schema'Length > 0 then Run_Script (Connections (Worker), Schema);       end if;
        if Steps'Length > 0  then Migrations.Apply (Connections (Worker), Steps); end if;
      exception when others =>
        Gate.Release;
        raise;
      end;
      Gate.Release;
    end;

  procedure Close      (Worker : Worker_Index)                  is begin Close (Connections (Worker)); end;
  function  Connection (Worker : Worker_Index) return Reference is ((Element => Connections (Worker)'Access));

end;
