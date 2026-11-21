with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Containers.Indefinite_Ordered_Maps;
with Sparrow.Buffers;
with Sparrow.Crypto.Ciphers;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Stores;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Sessions is

  DEFAULT_MAX_AGE : constant := 14 * 24 * 60 * 60;

  Too_Large : exception;

  subtype Session_Table        is Stores.Session_Table;
  subtype Session_Table_Access is Stores.Session_Table_Access;

  type Session is private;
  type Store   is private;

  -------------
  -- Session --
  -------------

  function  Get              (This : Session; Name : Str; Default : Str_UTF8 := "") return Str_UTF8;
  function  Has              (This : Session; Name : Str)                           return Boolean;
  function  Generation       (This : Session)                                       return Natural;
  function  Csrf_Token       (This : Session)                                       return Str;
  function  Csrf_Field       (This : Session)                                       return Str;
  function  Csrf_Valid       (This : Session; Request : Requests.Request)           return Boolean;
  procedure Set              (This : in out Session; Name : Str; Value : Str_UTF8);
  procedure Remove           (This : in out Session; Name : Str);
  procedure Clear            (This : in out Session);
  procedure Renew            (This : in out Session);
  procedure Set_Generation   (This : in out Session; Generation : Natural);
  procedure Check_Generation (This : in out Session; Current : Natural);

  function Random_Secret return Str;
  function Memory_Table  return Session_Table_Access;
  function Count         (Table : Session_Table_Access) return Natural;

  -----------
  -- Store --
  -----------

  function Cookie_Store (Secret          : Str;
                         Cookie_Name     : Str                        := "session";
                         Max_Age         : Positive                   := DEFAULT_MAX_AGE;
                         Secure          : Boolean                    := True;
                         Same_Site       : Responses.Same_Site_Policy := Responses.Lax;
                         Previous_Secret : Str                        := "") return Store;

  function Table_Store (Table       : not null Session_Table_Access;
                        Cookie_Name : Str                        := "session";
                        Max_Age     : Positive                   := DEFAULT_MAX_AGE;
                        Secure      : Boolean                    := True;
                        Same_Site   : Responses.Same_Site_Policy := Responses.Lax) return Store;

  procedure Revoke_User (This : Store; User : Str);
  function  Load        (This : Store; Request : Requests.Request) return Session;
  procedure Save        (This : Store; Item : in out Session; Response : in out Responses.Response);

private

  TOKEN_LENGTH : constant := 24;
  ID_LENGTH    : constant := 43;

  subtype Session_Id is Str (1..ID_LENGTH);

  package Value_Maps is new Ada.Containers.Indefinite_Ordered_Maps (Str, Str);

  type Store is record
      Key         : Sparrow.Crypto.Ciphers.Key_Bytes := (others => NUL);
      Old_Key     : Sparrow.Crypto.Ciphers.Key_Bytes := (others => NUL);
      Has_Old_Key : Boolean                          := False;
      Table       : Session_Table_Access;
      Cookie_Name : Sparrow.Buffers.Ptr_Str;
      Max_Age     : Positive                         := DEFAULT_MAX_AGE;
      Secure      : Boolean                          := True;
      Same_Site   : Responses.Same_Site_Policy       := Responses.Lax;
    end record;

  type Session is record
      Values   : Value_Maps.Map;
      Token    : Str (1..TOKEN_LENGTH) := (others => ' ');
      Issued   : Long                  := 0;
      Changed  : Boolean               := True;
      Id       : Session_Id            := (others => ' ');
      Has_Id   : Boolean               := False;
      Old_Id   : Session_Id            := (others => ' ');
      Drop_Old : Boolean               := False;
    end record;

  type Saved (User_Length, Data_Length : Natural) is record
      User    : Str (1..User_Length);
      Data    : Str (1..Data_Length);
      Expires : Long;
    end record;

  package Saved_Maps is new Ada.Containers.Indefinite_Hashed_Maps (Key_Type        => Str,
                                                                   Element_Type    => Saved,
                                                                   Hash            => Hash,
                                                                   Equivalent_Keys => "=");

  protected type Guarded_Sessions is
      procedure Write       (Id : Str; Item : Saved; Now : Long);
      procedure Delete      (Id : Str);
      procedure Delete_User (User : Str);
      function  Read        (Id : Str; Now : Long) return Str;
      function  Count       return Natural;
    private
      procedure Delete_Matching (User : Str; Expired_Before : Long);
      Sessions : Saved_Maps.Map;
      Writes   : Natural := 0;
    end;

end;
