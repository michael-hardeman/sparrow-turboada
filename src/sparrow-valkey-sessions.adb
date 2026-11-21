with Unchecked_Conversion;
with System;
with Sparrow.Valkey.Pools;

with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Valkey.Sessions is

   --  Every session id of a user's set, deleted with the set: one round trip, and atomic.
   Delete_User_Script : constant Str :=
     "local ids = redis.call('SMEMBERS', KEYS[1]) "
     & "for _, id in ipairs(ids) do redis.call('DEL', ARGV[1] .. id) end "
     & "redis.call('DEL', KEYS[1]) return #ids";

   type Valkey_Table is record
      Links  : Pools.Pool_Access;
      Prefix : Str_Unbound;
   end record;
   type Ptr_Valkey_Table is access Valkey_Table;
   function To_Table is new Unchecked_Conversion (System.Address, Ptr_Valkey_Table);

   function Read (Context : System.Address; Id : Str) return Str;
   procedure Write (Context : System.Address; Id, User, Data : Str; Expires : Long);
   procedure Delete (Context : System.Address; Id : Str);
   procedure Delete_User (Context : System.Address; User : Str);

   function Table
     (Url         : Str;
      Prefix      : Str := "sparrow:";
      Connections : Positive := 8;
      Trust_File  : Str := "") return Stores.Session_Table_Access
   is
      State : constant Ptr_Valkey_Table :=
        new Valkey_Table'(Links  => Pools.New_Pool (Server_At (Url, Trust_File => Trust_File), Connections),
                          Prefix => To_Str_Unbound (Prefix));
   begin
      return new Stores.Session_Table'(Context        => State.all'Address,
                                       On_Read        => Read'Access,
                                       On_Write       => Write'Access,
                                       On_Delete      => Delete'Access,
                                       On_Delete_User => Delete_User'Access);
   end Table;

   function Session_Key (This : Valkey_Table; Id : Str) return Str is
     (To_Str (This.Prefix) & "session:" & Id);

   function User_Key (This : Valkey_Table; User : Str) return Str is
     (To_Str (This.Prefix) & "user:" & User);

   function Read (Context : System.Address; Id : Str) return Str is
      This   : Valkey_Table renames To_Table (Context).all;
      Result : Str_Unbound;

      procedure Action (Link : in out Connection) is
      begin
         Result := To_Str_Unbound (Get (Link, Session_Key (This, Id)));
      end Action;
   begin
      Pools.With_Connection (This.Links, Action'Access);
      return To_Str (Result);
   end Read;

   procedure Write (Context : System.Address; Id, User, Data : Str; Expires : Long) is
      This : Valkey_Table renames To_Table (Context).all;
      Ends : constant Long := Long'Max (Expires, 1);

      procedure Action (Link : in out Connection) is
      begin
         Start (Link, "SET"); Add (Link, Session_Key (This, Id)); Add (Link, Data);
         Add (Link, "EXAT"); Add (Link, Ends);
         if User /= "" then
            --  The user's set lives as long as their last session: give it an end when it has none (NX),
            --  and move that end later (GT).
            Start (Link, "SADD"); Add (Link, User_Key (This, User)); Add (Link, Id);
            Start (Link, "EXPIREAT"); Add (Link, User_Key (This, User)); Add (Link, Ends); Add (Link, "NX");
            Start (Link, "EXPIREAT"); Add (Link, User_Key (This, User)); Add (Link, Ends); Add (Link, "GT");
         end if;
         Pools.Read_Replies (Link);
      end Action;
   begin
      Pools.With_Connection (This.Links, Action'Access);
   end Write;

   procedure Delete (Context : System.Address; Id : Str) is
      This : Valkey_Table renames To_Table (Context).all;
      procedure Action (Link : in out Connection) is
      begin
         Delete (Link, Session_Key (This, Id));
      end Action;
   begin
      Pools.With_Connection (This.Links, Action'Access);
   end Delete;

   procedure Delete_User (Context : System.Address; User : Str) is
      This : Valkey_Table renames To_Table (Context).all;
      procedure Action (Link : in out Connection) is
      begin
         Start (Link, "EVAL"); Add (Link, Delete_User_Script); Add (Link, 1);
         Add (Link, User_Key (This, User)); Add (Link, Session_Key (This, ""));
         Pools.Read_Replies (Link);
      end Action;
   begin
      Pools.With_Connection (This.Links, Action'Access);
   end Delete_User;

end Sparrow.Valkey.Sessions;
