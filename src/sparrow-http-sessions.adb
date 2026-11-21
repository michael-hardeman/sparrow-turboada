with System;
with Unchecked_Conversion;
with Sparrow.Base64;
with Sparrow.Crypto.Key_Derivation;
with Sparrow.Crypto.Random;
with Sparrow.Encoding;
with Sparrow.Http.Session_Envelope;
with Sparrow.IO.Process;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package body Sparrow.Http.Sessions is

  package Envelope renames Sparrow.Http.Session_Envelope;
  package Ciphers  renames Sparrow.Crypto.Ciphers;

  use type Stores.Session_Table_Access;
  use type Value_Maps.Cursor;

  MAX_COOKIE      : constant     := 4000;
  NONCE_LENGTH    : constant     := 12;
  TOKEN_BYTES     : constant     := 18;
  SECRET_LENGTH   : constant     := 32;
  ID_BYTES        : constant     := 32;
  SWEEP_EVERY     : constant     := 1024;
  CLOCK_SKEW      : constant     := 300;
  GENERATION_NAME : constant Str := "sparrow.generation";

  type Ptr_Guarded_Sessions is access Guarded_Sessions;

  function To_Guard is new Unchecked_Conversion (System.Address, Ptr_Guarded_Sessions);

  function Image (Value : Long) return Str renames Encoding.Decimal_Image;

  function Clock return Long is
    Now : Times.Unix_Seconds;
    begin
      IO.Process.Read_Clock (Now);
      return Long (Now);
    end;

  function New_Token return Str is
    Token : Str (1..TOKEN_LENGTH);
    Last  : Natural;
    begin
      Crypto.Random.Token (TOKEN_BYTES, Token, Last);
      return Token (1..Last);
    end;

  function Random_Bytes (Length : Positive) return Str is
    begin
      return Result : Str (1..Length) do
        Crypto.Random.Fill (Result);
      end return;
    end;

  function Random_Secret return Str        is (Random_Bytes (SECRET_LENGTH));
  function New_Id        return Session_Id is (Base64.Encode (Random_Bytes (ID_BYTES), Base64.Url_Safe));

  function Fresh return Session is
    begin
      return Result : Session do
        Result.Token   := New_Token;
        Result.Changed := True;
      end return;
    end;

  ------------
  -- Values --
  ------------

  function Get (This : Session; Name : Str; Default : Str_UTF8 := "") return Str_UTF8 is
    (declare
       POSITION : constant Value_Maps.Cursor := This.Values.Find (Name);
     begin
       (if POSITION = Value_Maps.No_Element then Default else Str_UTF8 (Value_Maps.Element (POSITION))));

  function Has (This : Session; Name : Str) return Boolean is (This.Values.Contains (Name));

  procedure Set (This : in out Session; Name : Str; Value : Str_UTF8) is
    begin
      if not This.Values.Contains (Name) or else This.Values.Element (Name) /= Str (Value) then
        This.Values.Include (Name, Str (Value));
        This.Changed := True;
      end if;
    end;

  procedure Remove (This : in out Session; Name : Str) is
    begin
      if This.Values.Contains (Name) then
        This.Values.Delete (Name);
        This.Changed := True;
      end if;
    end;

  procedure Renew (This : in out Session) is
    begin
      This.Token   := New_Token;
      This.Changed := True;
      if This.Has_Id then
        if not This.Drop_Old then
          This.Old_Id   := This.Id;
          This.Drop_Old := True;
        end if;
        This.Has_Id := False;
      end if;
    end;

  procedure Clear (This : in out Session) is
    begin
      This.Values.Clear;
      Renew (This);
    end;

  procedure Set_Generation (This : in out Session; Generation : Natural) is
    begin
      Set (This, GENERATION_NAME, Str_UTF8 (Image (Long (Generation))));
    end;

  function Generation (This : Session) return Natural is
    Value : Long;
    Done  : Boolean;
    begin
      Encoding.Parse_Decimal (Str (Get (This, GENERATION_NAME, "0")), Value, Done);
      return (if Done and then Value in 0..Long (Natural'Last) then Natural (Value) else 0);
    end;

  procedure Check_Generation (This : in out Session; Current : Natural) is
    begin
      if Generation (This) /= Current then Clear (This); end if;
    end;

  ----------
  -- CSRF --
  ----------

  function Csrf_Token (This : Session) return Str is (This.Token);

  function Csrf_Field (This : Session) return Str is ("<input type=""hidden"" name=""csrf_token"" value=""" & This.Token & """>");

  function Csrf_Valid (This : Session; Request : Requests.Request) return Boolean is
    (declare
       SENT : constant Str := (if Requests.Has_Header (Request, "X-CSRF-Token") then Requests.Header (Request, "X-CSRF-Token")
                               else Requests.Form_Value (Request, "csrf_token"));
     begin
       SENT'Length = This.Token'Length and then Crypto.Constant_Time_Equal (SENT, This.Token));

  -------------------
  -- Serialization --
  -------------------

  function Serialize (This : Session) return Str is
    Text     : Str_Unbound       := To_Str_Unbound (Image (This.Issued) & LF & This.Token);
    Position : Value_Maps.Cursor := This.Values.First;
    begin
      while Value_Maps.Has_Element (Position) loop
        declare
          NAME  : constant Str := Value_Maps.Key (Position);
          VALUE : constant Str := Value_Maps.Element (Position);
        begin
          Append (Text, Image (Long (NAME'Length)) & ":" & NAME & Image (Long (VALUE'Length)) & ":" & VALUE);
        end;
        Position := Value_Maps.Next (Position);
      end loop;
      return To_Str (Text);
    end;

  procedure Deserialize (Text : Str; Into : in out Session; Valid : in out Boolean) is
    Token    : Encoding.Span;
    Position : Positive;
    begin
      Into  := (others => <>);
      Valid := False;
      if Text'Length = 0 or else Text'Last > Envelope.MAX_INDEX then return; end if;
      Envelope.Read_Head (Text, Into.Issued, Token, Position, Valid);
      if not Valid then return; end if;
      Into.Token := Encoding.Slice (Text, Token);
      while Position <= Text'Last loop
        declare
          Name, Value : Encoding.Span;
        begin
          Envelope.Read_Field (Text, Position, Name, Valid);
          Valid := Valid and then Position <= Text'Last;
          if Valid then Envelope.Read_Field (Text, Position, Value, Valid); end if;
          if not Valid then
            Into := (others => <>);
            return;
          end if;
          Into.Values.Include (Encoding.Slice (Text, Name), Encoding.Slice (Text, Value));
        end;
      end loop;
      Into.Changed := False;
      Valid        := True;
    end;

  ------------
  -- Stores --
  ------------

  function Key_Of (Secret, Cookie_Name : Str) return Ciphers.Key_Bytes is
    (Crypto.Key_Derivation.Hkdf (Crypto.Sha256, Secret, Salt => "", Info => "sparrow session " & Cookie_Name, Length => 32));

  function Cookie_Store (Secret          : Str;
                         Cookie_Name     : Str                        := "session";
                         Max_Age         : Positive                   := DEFAULT_MAX_AGE;
                         Secure          : Boolean                    := True;
                         Same_Site       : Responses.Same_Site_Policy := Responses.Lax;
                         Previous_Secret : Str                        := "") return Store is
    begin
      if Secret'Length < SECRET_LENGTH or else Previous_Secret'Length in 1..SECRET_LENGTH - 1 then
        raise Program_Error with "a session secret needs at least 32 bytes";
      end if;
      return (Key         => Key_Of (Secret, Cookie_Name),
              Old_Key     => (if Previous_Secret = "" then (others => NUL) else Key_Of (Previous_Secret, Cookie_Name)),
              Has_Old_Key => Previous_Secret /= "",
              Table       => null,
              Cookie_Name => new Str'(Cookie_Name),
              Max_Age     => Max_Age,
              Secure      => Secure,
              Same_Site   => Same_Site);
    end;

  function Table_Store (Table       : not null Session_Table_Access;
                        Cookie_Name : Str                        := "session";
                        Max_Age     : Positive                   := DEFAULT_MAX_AGE;
                        Secure      : Boolean                    := True;
                        Same_Site   : Responses.Same_Site_Policy := Responses.Lax) return Store is
    ((Key         => (others => NUL),
      Old_Key     => (others => NUL),
      Has_Old_Key => False,
      Table       => Table,
      Cookie_Name => new Str'(Cookie_Name),
      Max_Age     => Max_Age,
      Secure      => Secure,
      Same_Site   => Same_Site));

  procedure Revoke_User (This : Store; User : Str) is
    begin
      if This.Table = null then
        raise Program_Error with "a cookie session cannot be revoked from the server: use Set_Generation";
      end if;
      Stores.Delete_User (This.Table.all, User);
    end;

  function Expired (This : Store; Item : Session) return Boolean is (Clock - Item.Issued > Long (This.Max_Age));

  function Load_From_Table (This : Store; Request : Requests.Request) return Session is
    ID : constant Str := Requests.Cookie (Request, This.Cookie_Name.all);
    begin
      if ID'Length /= Session_Id'Length then return Fresh; end if;
      declare
        DATA  : constant Str := Stores.Read (This.Table.all, ID);
        Found : Session;
        Valid : Boolean;
      begin
        if DATA = "" then return Fresh; end if;
        Deserialize (DATA, Found, Valid);
        if not Valid or else Expired (This, Found) then return Fresh; end if;
        Found.Id     := ID;
        Found.Has_Id := True;
        return Found;
      end;
    end;

  function Load_From_Cookie (This : Store; Request : Requests.Request) return Session is
    TEXT  : constant Str := Requests.Cookie (Request, This.Cookie_Name.all);
    Bytes : Str (1..Base64.Decoded_Length (TEXT'Length));
    Last  : Natural;
    Valid : Boolean;
    begin
      if TEXT'Length = 0 or else TEXT'Length > MAX_COOKIE then return Fresh; end if;
      Base64.Decode (TEXT, Bytes, Last, Valid, Base64.Url_Safe);
      if not Valid or else Last < NONCE_LENGTH + Ciphers.TAG_LENGTH then return Fresh; end if;
      declare
        Plain        : Str (1..Last - NONCE_LENGTH - Ciphers.TAG_LENGTH);
        Used         : Natural;
        Found        : Session;
        Old_Key_Used : Boolean := False;

        procedure Open (Key : Ciphers.Key_Bytes) is
          begin
            Ciphers.Open (Ciphers.Aes_256_Gcm, Key, Bytes (1..NONCE_LENGTH), Bytes (NONCE_LENGTH + 1..Last),
                          Plain, Used, Valid, Associated => This.Cookie_Name.all);
          end;

      begin
        Open (This.Key);
        if not Valid and then This.Has_Old_Key then
          Open (This.Old_Key);
          Old_Key_Used := Valid;
        end if;
        if Valid then
          Deserialize (Plain (1..Used), Found, Valid);
          Found.Changed := Old_Key_Used;
        end if;
        return (if not Valid or else Expired (This, Found) or else Found.Issued > Clock + CLOCK_SKEW then Fresh else Found);
      end;
    end;

  function Load (This : Store; Request : Requests.Request) return Session is
    (if This.Table /= null then Load_From_Table (This, Request) else Load_From_Cookie (This, Request));

  procedure Set_Cookie (This : Store; Response : in out Responses.Response; Value : Str) is
    begin
      Responses.Set_Cookie (Response, This.Cookie_Name.all, Value,
                            Max_Age => This.Max_Age, Secure => This.Secure, Same_Site => This.Same_Site);
    end;

  procedure Save_To_Table (This : Store; Item : in out Session; Response : in out Responses.Response; Now : Long) is
    begin
      if Item.Drop_Old then
        Stores.Delete (This.Table.all, Item.Old_Id);
        Item.Drop_Old := False;
      end if;
      if not Item.Has_Id then
        Item.Id     := New_Id;
        Item.Has_Id := True;
      end if;
      Stores.Write (This.Table.all, Item.Id, Str (Get (Item, "user")), Serialize (Item),
                    Expires => Now + Long (This.Max_Age));
      Set_Cookie (This, Response, Item.Id);
    end;

  procedure Save_To_Cookie (This : Store; Item : Session; Response : in out Responses.Response) is
    NONCE : constant Ciphers.Nonce_Bytes := Random_Bytes (NONCE_LENGTH);
    VALUE : constant Str                 :=
      Base64.Encode (NONCE & Ciphers.Seal (Ciphers.Aes_256_Gcm, This.Key, NONCE, Serialize (Item),
                                           Associated => This.Cookie_Name.all),
                     Base64.Url_Safe);
    begin
      if VALUE'Length > MAX_COOKIE then
        raise Too_Large with "the session's cookie would be" & Integer'Image (VALUE'Length) & " bytes";
      end if;
      Set_Cookie (This, Response, VALUE);
    end;

  procedure Save (This : Store; Item : in out Session; Response : in out Responses.Response) is
    NOW : constant Long := Clock;
    begin
      if Item.Changed or else NOW - Item.Issued >= Long (This.Max_Age / 2) then
        Item.Issued := NOW;
        if This.Table /= null then Save_To_Table (This, Item, Response, NOW); else Save_To_Cookie (This, Item, Response); end if;
        Item.Changed := False;
      end if;
    end;

  ------------------
  -- Memory Table --
  ------------------

  protected body Guarded_Sessions is

    procedure Delete_Matching (User : Str; Expired_Before : Long) is
      Next : Saved_Maps.Cursor := Sessions.First;
      Here : Saved_Maps.Cursor;
      begin
        while Saved_Maps.Has_Element (Next) loop
          Here := Next;
          Next := Saved_Maps.Next (Next);
          declare
            ITEM : constant Saved := Saved_Maps.Element (Here);
          begin
            if ITEM.Expires < Expired_Before or else (User /= "" and then ITEM.User = User) then
              Sessions.Delete (Here);
            end if;
          end;
        end loop;
      end;

    procedure Write (Id : Str; Item : Saved; Now : Long) is
      begin
        Sessions.Include (Id, Item);
        Writes := Writes + 1;
        if Writes >= SWEEP_EVERY then
          Writes := 0;
          Delete_Matching ("", Expired_Before => Now);
        end if;
      end;

    procedure Delete (Id : Str) is
      begin
        Sessions.Exclude (Id);
      end;

    procedure Delete_User (User : Str) is
      begin
        Delete_Matching (User, Expired_Before => Long'First);
      end;

    function Read (Id : Str; Now : Long) return Str is
      (declare
         POSITION : constant Saved_Maps.Cursor := Sessions.Find (Id);
       begin
         (if not Saved_Maps.Has_Element (POSITION) or else Saved_Maps.Element (POSITION).Expires < Now then ""
          else Saved_Maps.Element (POSITION).Data));

    function Count return Natural is (Natural (Sessions.Length));

  end;

  function Read_Memory (Context : System.Address; Id : Str) return Str is (To_Guard (Context).Read (Id, Clock));

  procedure Write_Memory (Context : System.Address; Id, User, Data : Str; Expires : Long) is
    begin
      To_Guard (Context).Write (Id, (User_Length => User'Length, Data_Length => Data'Length,
                                     User        => Slid (User),  Data        => Slid (Data),
                                     Expires     => Expires), Clock);
    end;

  procedure Delete_Memory (Context : System.Address; Id : Str) is
    begin
      To_Guard (Context).Delete (Id);
    end;

  procedure Delete_Memory_User (Context : System.Address; User : Str) is
    begin
      if User /= "" then To_Guard (Context).Delete_User (User); end if;
    end;

  function Memory_Table return Session_Table_Access is
    GUARD : constant Ptr_Guarded_Sessions := new Guarded_Sessions;
    begin
      return new Session_Table'(Context        => GUARD.all'Address,
                                On_Read        => Read_Memory'Access,
                                On_Write       => Write_Memory'Access,
                                On_Delete      => Delete_Memory'Access,
                                On_Delete_User => Delete_Memory_User'Access);
    end;

  function Count (Table : Session_Table_Access) return Natural is (To_Guard (Table.Context).Count);

end;
