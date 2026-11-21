with Unchecked_Conversion;
with System;
with Sparrow.Valkey;
with Sparrow.Valkey.Pools;
with Sparrow.Strings;      use Sparrow.Strings;

package body Sparrow.Valkey.Sessions is

  DELETE_USER_SCRIPT : constant Str :=
    "local ids = redis.call('SMEMBERS', KEYS[1]) "
    & "for _, id in ipairs(ids) do redis.call('DEL', ARGV[1] .. id) end "
    & "redis.call('DEL', KEYS[1]) return #ids";

  type Valkey_Table is record
      Links  : Pools.Pool_Access;
      Prefix : Str_Unbound;
    end record;

  type Ptr_Valkey_Table is access Valkey_Table;

  function To_Table is new Unchecked_Conversion (System.Address, Ptr_Valkey_Table);

  function Session_Key (This : Valkey_Table; Id : Str)   return Str is (To_Str (This.Prefix) & "session:" & Id);
  function User_Key    (This : Valkey_Table; User : Str) return Str is (To_Str (This.Prefix) & "user:" & User);

  -----------
  -- Calls --
  -----------

  function Read (Context : System.Address; Id : Str) return Str is
    THIS   : Valkey_Table renames To_Table (Context).all;
    Result : Str_Unbound;
    procedure Action (Link : in out Connection) is begin Result := To_Str_Unbound (Get (Link, Session_Key (THIS, Id))); end;
    begin
      Pools.With_Connection (THIS.Links, Action'Access);
      return To_Str (Result);
    end;

  procedure Write (Context : System.Address; Id, User, Data : Str; Expires : Long) is
    THIS : Valkey_Table renames To_Table (Context).all;
    ENDS : constant Long := Long'Max (Expires, 1);
    procedure Expire_At (Link : in out Connection; Mode : Str) is
      begin
        Start (Link, "EXPIREAT"); Add (Link, User_Key (THIS, User)); Add (Link, ENDS); Add (Link, Mode);
      end;
    procedure Action (Link : in out Connection) is
      begin
        Start (Link, "SET"); Add (Link, Session_Key (THIS, Id)); Add (Link, Data); Add (Link, "EXAT"); Add (Link, ENDS);
        if User /= "" then
          Start (Link, "SADD"); Add (Link, User_Key (THIS, User)); Add (Link, Id);
          Expire_At (Link, "NX");
          Expire_At (Link, "GT");
        end if;
        Pools.Read_Replies (Link);
      end;
    begin
      Pools.With_Connection (THIS.Links, Action'Access);
    end;

  procedure Delete (Context : System.Address; Id : Str) is
    THIS : Valkey_Table renames To_Table (Context).all;
    procedure Action (Link : in out Connection) is begin Delete (Link, Session_Key (THIS, Id)); end;
    begin
      Pools.With_Connection (THIS.Links, Action'Access);
    end;

  procedure Delete_User (Context : System.Address; User : Str) is
    THIS : Valkey_Table renames To_Table (Context).all;
    procedure Action (Link : in out Connection) is
      begin
        Start (Link, "EVAL"); Add (Link, DELETE_USER_SCRIPT); Add (Link, 1);
        Add (Link, User_Key (THIS, User)); Add (Link, Session_Key (THIS, ""));
        Pools.Read_Replies (Link);
      end;
    begin
      Pools.With_Connection (THIS.Links, Action'Access);
    end;

  -----------
  -- Table --
  -----------

  function Table (Url         : Str;
                  Prefix      : Str      := "sparrow:";
                  Connections : Positive := 8;
                  Trust_File  : Str      := "") return Stores.Session_Table_Access is
    STATE : constant Ptr_Valkey_Table :=
      new Valkey_Table'(Links  => Pools.New_Pool (Server_At (Url, Trust_File => Trust_File), Connections),
                        Prefix => To_Str_Unbound (Prefix));
    begin
      return new Stores.Session_Table'(Context        => STATE.all'Address,
                                       On_Read        => Read'Access,
                                       On_Write       => Write'Access,
                                       On_Delete      => Delete'Access,
                                       On_Delete_User => Delete_User'Access);
    end;

end;
