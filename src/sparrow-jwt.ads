with Sparrow.Crypto;

package Sparrow.Jwt is

   use Sparrow.Crypto;

   --------------------
   -- Shared Secrets --
   --------------------

   -- HS256 tokens. Verify checks the signature, exp and nbf, and, when they are given, that the token names Audience
   -- in its aud (a string, or an array of them) and Issuer as its iss.

   MAX_TOKEN_LENGTH : constant := 4096;

   type Key is private;

   function To_Key       (Secret : Str)                                                                 return Key;
   function Sign         (Using : Key; Claims : Str_UTF8)                                               return Str;
   function Sign_Subject (Using : Key; Subject : Str_UTF8; Now : Unix_Seconds; Lifetime : Unix_Seconds) return Str;
   function Bearer_Token (Authorization : Str)                                                          return Str;

   procedure Verify (Using          : Key;
                     Token          : Str;
                     Now            : Unix_Seconds;
                     Claims         : in out Json.Document;
                     Valid          : in out Boolean;
                     Require_Expiry : Boolean := True;
                     Audience       : Str     := "";
                     Issuer         : Str     := "");

   --------------
   -- Key Sets --
   --------------

   -- EdDSA, ES256 and RS256 tokens, verified against a JWKS.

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
                     Require_Expiry : Boolean := True;
                     Audience       : Str     := "";
                     Issuer         : Str     := "");

private

   type Key is record
         Mac : Crypto.Hmac_Key;
      end record;

   type Dots is record
         First, Second : Natural := 0;
      end record;

   function Dots_Of (Token : Str)                                                                       return Dots;

   procedure Check_Signed (Token          : Str;
                           First_Dot      : Positive;
                           Second_Dot     : Positive;
                           Algorithm      : Str;
                           Now            : Unix_Seconds;
                           Claims         : in out Json.Document;
                           Valid          : in out Boolean;
                           Require_Expiry : Boolean;
                           Audience       : Str;
                           Issuer         : Str);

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
