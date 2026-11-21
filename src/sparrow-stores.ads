with System;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Stores is

  -------------------
  -- Session_Table --
  -------------------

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
  -- Bucket_Store --
  ------------------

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
