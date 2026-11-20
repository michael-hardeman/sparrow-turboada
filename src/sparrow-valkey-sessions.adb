
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Valkey.Sessions is

   --  Every session id of a user's set, deleted with the set: one round trip, and atomic.
   Delete_User_Script : constant Str :=
     "local ids = redis.call('SMEMBERS', KEYS[1]) "
     & "for _, id in ipairs(ids) do redis.call('DEL', ARGV[1] .. id) end "
     & "redis.call('DEL', KEYS[1]) return #ids";

   function Table
     (Url         : Str;
      Prefix      : Str := "sparrow:";
      Connections : Positive := 8;
      Trust_File  : Str := "") return Stores.Session_Table_Access
   is
     (new Valkey_Table'(Links  => Pools.New_Pool (Server_At (Url, Trust_File => Trust_File), Connections),
                        Prefix => To_Str_Unbound (Prefix)));

   function Session_Key (This : Valkey_Table'Class; Id : Str) return Str is
     (To_String (This.Prefix) & "session:" & Id);

   function User_Key (This : Valkey_Table'Class; User : Str) return Str is
     (To_String (This.Prefix) & "user:" & User);

   overriding function Read (This : Valkey_Table; Id : Str) return Str is
      Result : Str_Unbound;

      procedure Action (Link : in out Connection) is
      begin
         Result := To_Str_Unbound (Get (Link, Session_Key (This, Id)));
      end Action;
   begin
      Pools.With_Connection (This.Links, Action'Access);
      return To_String (Result);
   end Read;

   overriding procedure Write
     (This : in out Valkey_Table; Id : Str; User : Str; Data : Str; Expires : Long)
   is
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

   overriding procedure Delete (This : in out Valkey_Table; Id : Str) is
      procedure Action (Link : in out Connection) is
      begin
         Delete (Link, Session_Key (This, Id));
      end Action;
   begin
      Pools.With_Connection (This.Links, Action'Access);
   end Delete;

   overriding procedure Delete_User (This : in out Valkey_Table; User : Str) is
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
