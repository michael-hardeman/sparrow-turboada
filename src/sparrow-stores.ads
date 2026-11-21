with System;
with Sparrow.Strings; use Sparrow.Strings;

-- Shared state a server keeps outside its own memory: sessions and rate-limit buckets. Each store is a record of
-- operations over a context of its maker's, so a store (Sparrow.Valkey's, or one over your database) and the code
-- that uses it (Sparrow.Http.Sessions and Sparrow.Http.Limits) need not depend on each other.
--
-- Each is called from several tasks at once: its operations must be safe for that.
package Sparrow.Stores is

  -------------------
  -- Session Table --
  -------------------

  -- Where sessions live, for Http.Sessions.Table_Store: one table of id, user, data and expiry, indexed by id and by
  -- user. On_Read gives the data written under Id, or "" when there is none or it has expired. On_Write keeps Data
  -- under Id until Expires (Unix seconds), replacing what was there; User is the session's "user" value ("" before
  -- login), so that On_Delete_User can find every session of it.

  type Read_Action   is access function  (Context : System.Address; Id : Str) return Str;
  type Write_Action  is access procedure (Context : System.Address; Id, User, Data : Str; Expires : Long);
  type Delete_Action is access procedure (Context : System.Address; Key : Str);

  type Session_Table is record
      Context        : System.Address := System.Null_Address;
      On_Read        : Read_Action    := null;
      On_Write       : Write_Action   := null;
      On_Delete      : Delete_Action  := null;
      On_Delete_User : Delete_Action  := null;
    end record;

  type Session_Table_Access is access all Session_Table;

  function  Read        (This : Session_Table; Id : Str) return Str;
  procedure Write       (This : Session_Table; Id, User, Data : Str; Expires : Long);
  procedure Delete      (This : Session_Table; Id : Str);
  procedure Delete_User (This : Session_Table; User : Str);

  ------------------
  -- Bucket Store --
  ------------------

  -- Where a rate limit's buckets live, for Http.Limits. Take takes a token from Key's bucket, which holds Burst
  -- tokens at most and gains Rate a second; when it is empty, Allowed is False and Retry_After is the seconds
  -- until one is back.

  type Take_Action is access procedure (Context     : System.Address;
                                        Key         : Str;
                                        Rate        : Long_Float;
                                        Burst       : Positive;
                                        Allowed     : in out Boolean;
                                        Retry_After : in out Natural);

  type Bucket_Store is record
      Context : System.Address := System.Null_Address;
      On_Take : Take_Action    := null;
    end record;

  type Bucket_Store_Access is access all Bucket_Store;

  procedure Take (This        : Bucket_Store;
                  Key         : Str;
                  Rate        : Long_Float;
                  Burst       : Positive;
                  Allowed     : in out Boolean;
                  Retry_After : in out Natural);

end;
