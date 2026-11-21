package body Sparrow.Stores is

  -------------------
  -- Session_Table --
  -------------------

  function  Read        (This : Session_Table; Id : Str) return Str is (This.On_Read (This.Context, Id));
  procedure Delete      (This : Session_Table; Id : Str)             is begin This.On_Delete      (This.Context, Id);   end;
  procedure Delete_User (This : Session_Table; User : Str)           is begin This.On_Delete_User (This.Context, User); end;

  procedure Write (This : Session_Table; Id, User, Data : Str; Expires : Long) is
    begin
      This.On_Write (This.Context, Id, User, Data, Expires);
    end;

  ------------------
  -- Bucket_Store --
  ------------------

  procedure Take (This        : Bucket_Store;
                  Key         : Str;
                  Rate        : Long_Float;
                  Burst       : Positive;
                  Allowed     : in out Boolean;
                  Retry_After : in out Natural) is
    begin
      This.On_Take (This.Context, Key, Rate, Burst, Allowed, Retry_After);
    end;

end;
