with Ada.Containers.Vectors;
with Sparrow.Crypto.Public_Keys; use Sparrow.Crypto.Public_Keys;
with Sparrow.Strings;            use Sparrow.Strings;

package Sparrow.Jwt.Key_Sets is

  MAX_SIGNED_TOKEN_LENGTH : constant := 16_384;

  type Key_Set is private;

  EMPTY_SET : constant Key_Set;

  function  Parse_Jwks   (Text : Str)                                        return Key_Set;
  procedure Add          (Set : in out Key_Set; Key_Id : Str; Key : Public_Key);
  function  Count        (Set : Key_Set)                                     return Natural;
  function  Has_Key      (Set : Key_Set; Key_Id : Str)                       return Boolean;
  function  Key_Id_Of    (Token : Str)                                       return Str;
  function  Sign         (Key : Private_Key; Key_Id : Str; Claims : Str_UTF8) return Str;
  function  Algorithm_Of (Kind : Key_Kind)                                   return Str;

  procedure Verify (Keys           : Key_Set;
                    Token          : Str;
                    Now            : Unix_Seconds;
                    Claims         : in out Json.Document;
                    Valid          : in out Boolean;
                    Require_Expiry : Boolean := True);

private

  type Entry_Of_Set is record
      Key_Id    : Str_Unbound;
      Algorithm : Str_Unbound;
      Key       : Public_Key;
    end record;

  package Entry_Vectors is new Ada.Containers.Vectors (Positive, Entry_Of_Set);

  type Key_Set is record
      Entries : Entry_Vectors.Vector;
    end record;

  EMPTY_SET : constant Key_Set := (Entries => Entry_Vectors.Empty_Vector);

end;
