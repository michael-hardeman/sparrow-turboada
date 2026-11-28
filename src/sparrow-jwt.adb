with Sparrow.Json;
with Unchecked_Deallocation;

package body Sparrow.Jwt is

   use Sparrow.Json;

   ENCODED_HEADER : constant Str := Base64_Encode ("{""alg"":""HS256"",""typ"":""JWT""}", Base64_Url_Safe);
   LIMIT          : constant     := 10 ** 15;
   PRECISION      : constant     := 10 ** 17;
   MAX_SCALE      : constant     := 100_000;
   MAC_LENGTH     : constant     := 32;
   MAC_ROOM       : constant     := 48;

   type Seconds_Claim (Valid : Boolean := False) is record
         case Valid is
            when True  => Seconds : Unix_Seconds;
            when False => null;
         end case;
      end record;

   NO_CLAIM : constant Seconds_Claim := (Valid => False);

   -------------
   -- Signing --
   -------------

   function To_Key (Secret : Str) return Key is (Mac => Crypto.To_Hmac_Key (Crypto.Sha256, Secret));

   function Sign (Using : Key; Claims : Str_UTF8) return Str
      is (declare
            SIGNED : constant Str := ENCODED_HEADER & "." & Base64_Encode (Str (Claims), Base64_Url_Safe);
          begin
            Slid (SIGNED & "." & Base64_Encode (Crypto.Hmac (Using.Mac, SIGNED), Base64_Url_Safe)));

   function Sign_Subject (Using : Key; Subject : Str_UTF8; Now : Unix_Seconds; Lifetime : Unix_Seconds) return Str is
      Quoted : Sparrow.Buffer;
      begin
         Json.Append_String (Quoted, Str_UTF8 (Slid (Str (Subject))));
         declare
            CLAIMS : constant Str_UTF8 := Str_UTF8 ("{""sub"":" & Sparrow.Content (Quoted)
                                                    & ",""iat"":" & Sparrow.Image (Long (Now))
                                                    & ",""exp"":" & Sparrow.Image (Long (Now) + Long (Lifetime)) & "}");
         begin
            Sparrow.Free (Quoted);
            return Sign (Using, CLAIMS);
         end;
      end;

   ----------
   -- Time --
   ----------

   function Seconds_Of (Text : Str) return Seconds_Claim is
      Position    : Natural := 0;
      Negative    : Boolean := False;
      Significand : Long    := 0;
      Scale       : Integer range -2 * MAX_SCALE..2 * MAX_SCALE := 0;
      Exponent    : Natural := 0;
      Inexact     : Boolean := False;
      Seen        : Boolean := False;
      Magnitude   : Long;

      function Next_Is  (Symbols : Str) return Boolean
         is (Position < Text'Length and then (for some Symbol of Symbols => Text (Text'First + Position) = Symbol));
      function Is_Digit return Boolean is (Position < Text'Length and then Text (Text'First + Position) in '0'..'9');
      function Digit    return Natural is (Char'Pos (Text (Text'First + Position)) - Char'Pos ('0'));

      procedure Skip (Symbols : Str; Found : out Boolean) is
         begin
            Found := Next_Is (Symbols);
            if Found then Position := Position + 1; end if;
         end;

      Below, Point, Raised : Boolean;
      begin
         Skip ("-", Negative);
         while Is_Digit loop
            Seen := True;
            if Significand < PRECISION then
               Significand := Significand * 10 + Long (Digit);
            else
               Scale   := Integer'Min (Scale + 1, MAX_SCALE);
               Inexact := Inexact or else Digit /= 0;
            end if;
            Position := Position + 1;
         end loop;
         if not Seen then return NO_CLAIM; end if;
         Skip (".", Point);
         if Point then
            if not Is_Digit then return NO_CLAIM; end if;
            while Is_Digit loop
               if Significand < PRECISION and then Scale > -MAX_SCALE then
                  Significand := Significand * 10 + Long (Digit);
                  Scale       := Scale - 1;
               else
                  Inexact := Inexact or else Digit /= 0;
               end if;
               Position := Position + 1;
            end loop;
         end if;
         Skip ("eE", Raised);
         if Raised then
            Skip ("-", Below);
            if not Below then Skip ("+", Raised); end if;
            if not Is_Digit then return NO_CLAIM; end if;
            while Is_Digit loop
               Exponent := Integer'Min (Exponent * 10 + Digit, MAX_SCALE);
               Position := Position + 1;
            end loop;
            Scale := (if Below then Scale - Exponent else Scale + Exponent);
         end if;
         if Position /= Text'Length then return NO_CLAIM; end if;
         Magnitude := Significand;
         if Scale > 0 then
            for Step in 1..Scale loop
               exit when Magnitude = 0 or else Magnitude > LIMIT;
               Magnitude := Magnitude * 10;
            end loop;
         else
            for Step in 1..-Scale loop
               exit when Magnitude = 0;
               Inexact   := Inexact or else Magnitude mod 10 /= 0;
               Magnitude := Magnitude / 10;
            end loop;
         end if;
         -- Rounded up: against whole seconds, Now < exp and Now >= nbf hold exactly when they hold for the ceiling.
         return (Valid   => True,
                 Seconds => (if    Magnitude >= LIMIT then (if Negative then -LIMIT else LIMIT)
                             elsif Negative           then Unix_Seconds (-Magnitude)
                             else                          Unix_Seconds (Magnitude + (if Inexact then 1 else 0))));
      end;

   ------------
   -- Tokens --
   ------------

   function Dots_Of (Token : Str) return Dots
      is (if Count (Token, ".") /= 2 then (others => 0)
          else (declare
                  FIRST : constant Positive := Index (Token, '.');
                begin
                  (First => FIRST, Second => Index (Token (FIRST + 1..Token'Last), '.'))));

   procedure Check_Signed (Token          : Str;
                           First_Dot      : Positive;
                           Second_Dot     : Positive;
                           Algorithm      : Str;
                           Now            : Unix_Seconds;
                           Claims         : in out Json.Document;
                           Valid          : in out Boolean;
                           Require_Expiry : Boolean;
                           Audience       : Str;
                           Issuer         : Str) is
      Segment : Str (1..Base64_Decoded_Length (Token'Length));

      procedure Parse_Segment (Encoded : Str; Parsed : in out Boolean) is
         Last : Natural;
         begin
            Base64_Decode (Encoded, Segment, Last, Parsed, Base64_Url_Safe);
            if Parsed then Parse (Claims, Segment (1..Last), Parsed); end if;
         end;

      function Seconds (Name : Str_UTF8) return Seconds_Claim
         is (if Kind_Of (Claims, Member (Claims, ROOT, Name)) = Number_Kind
             then Seconds_Of (Str (Value (Claims, Member (Claims, ROOT, Name))))
             else NO_CLAIM);

      function Present (Name : Str_UTF8) return Boolean is (Member (Claims, ROOT, Name) /= NO_NODE);

      function Names (Node : Node_Count; Wanted : Str) return Boolean
         is (Kind_Of (Claims, Node) = String_Kind and then Str (Value (Claims, Node)) = Wanted);

      function Names_Audience return Boolean is
         NODE : constant Node_Count := Member (Claims, ROOT, "aud");
         Item : Node_Count          := (if Kind_Of (Claims, NODE) = Array_Kind then First_Child (Claims, NODE) else NO_NODE);
         begin
            if Names (NODE, Audience) then return True; end if;
            while Item /= NO_NODE loop
               if Names (Item, Audience) then return True; end if;
               Item := Next_Sibling (Claims, Item);
            end loop;
            return False;
         end;

      Parsed : Boolean;
      begin
         Valid := False;
         Parse_Segment (Token (Token'First..First_Dot - 1), Parsed);
         if not Parsed then return; end if;
         declare
            ALGORITHM_NODE : constant Node_Count := Member (Claims, ROOT, "alg");
         begin
            if Kind_Of (Claims, ALGORITHM_NODE) /= String_Kind or else Str (Value (Claims, ALGORITHM_NODE)) /= Algorithm then
               return;
            end if;
         end;
         Parse_Segment (Token (First_Dot + 1..Second_Dot - 1), Parsed);
         if not Parsed or else Kind_Of (Claims, ROOT) /= Object_Kind then return; end if;
         declare
            EXPIRES    : constant Seconds_Claim := Seconds ("exp");
            NOT_BEFORE : constant Seconds_Claim := Seconds ("nbf");
         begin
            Valid := (if Present ("exp") then EXPIRES.Valid and then EXPIRES.Seconds > Now else not Require_Expiry)
                       and then (not Present ("nbf") or else (NOT_BEFORE.Valid and then NOT_BEFORE.Seconds <= Now))
                       and then (Audience = "" or else Names_Audience)
                       and then (Issuer = "" or else Names (Member (Claims, ROOT, "iss"), Issuer));
         end;
      end;

   procedure Verify (Using          : Key;
                     Token          : Str;
                     Now            : Unix_Seconds;
                     Claims         : in out Json.Document;
                     Valid          : in out Boolean;
                     Require_Expiry : Boolean := True;
                     Audience       : Str     := "";
                     Issuer         : Str     := "") is
      MARKS     : constant Dots := Dots_Of (Token);
      Signature : Str (1..MAC_ROOM);
      Last      : Natural;
      Decoded   : Boolean;
      begin
         Valid := False;
         if Token'Length > MAX_TOKEN_LENGTH or else MARKS.Second = 0 then return; end if;
         Base64_Decode (Token (MARKS.Second + 1..Token'Last), Signature, Last, Decoded, Base64_Url_Safe);
         if Decoded and then Last = MAC_LENGTH
            and then Crypto.Constant_Time_Equal (Left  => Signature (1..MAC_LENGTH),
                                                 Right => Crypto.Hmac (Using.Mac, Token (Token'First..MARKS.Second - 1)))
         then
            Check_Signed (Token, MARKS.First, MARKS.Second, "HS256", Now, Claims, Valid, Require_Expiry, Audience, Issuer);
         end if;
      end;

   function Bearer_Token (Authorization : Str) return Str
      is (declare
            SPACE  : constant Natural := Index (Authorization, ' ');
            SCHEME : Str renames Authorization (Authorization'First..(if SPACE = 0 then Authorization'Last else SPACE - 1));
          begin
            (if SPACE = 0 or else SPACE = Authorization'Last
                  or else not (Sparrow.Equal_Case_Insensitive (SCHEME, "Bearer")
                                 or else Sparrow.Equal_Case_Insensitive (SCHEME, "Token"))
             then ""
             else Str'(Authorization (SPACE + 1..Authorization'Last))));

   --------------
   -- Key Sets --
   --------------

   MAX_JWKS_LENGTH   : constant := 1_048_576;
   MAX_JWKS_NODES    : constant := 100_000;
   MAX_HEADER_LENGTH : constant := 2048;
   HEADER_NODES      : constant := 64;

   type Document_Access is access Document;

   procedure Free is new Unchecked_Deallocation (Document, Document_Access);

   function Algorithm_Of (Kind : Key_Kind) return Str
      is (case Kind is
            when Rsa     => "RS256",
            when Ec_P256 => "ES256",
            when Ed25519 => "EdDSA",
            when None    => "");

   procedure Decode_Url (Text : Str; Into : in out Sparrow.Buffer; Valid : in out Boolean) is
      Decoded : Str (1..Base64_Decoded_Length (Text'Length));
      Last    : Natural;
      begin
         Base64_Decode (Text, Decoded, Last, Valid, Base64_Url_Safe);
         if Valid then Sparrow.Append (Into, Decoded (1..Last)); end if;
      end;

   function Decoded_Url (Text : Str) return Str is
      Into  : Sparrow.Buffer;
      Valid : Boolean;
      begin
         Decode_Url (Text, Into, Valid);
         return RESULT : constant Str := (if Valid then Sparrow.Content (Into) else "") do
            Sparrow.Free (Into);
         end return;
      end;

   ----------
   -- Sets --
   ----------

   function Key_Of (Doc : Document; Item : Node_Count) return Public_Key
      is (declare
            function Field (Name : Str) return Str is (Str (Json.Text (Doc, Str_UTF8 (Name), From => Item)));
            function Bytes (Name : Str) return Str is
              (declare
                 NODE : constant Node_Count := Member (Doc, Item, Str_UTF8 (Name));
               begin
                 (if Kind_Of (Doc, NODE) /= String_Kind then "" else Decoded_Url (Str (Value (Doc, NODE)))));
            KEY_TYPE : constant Str := Field ("kty");
            CURVE    : constant Str := Field ("crv");
          begin
            (if Field ("use") not in "" | "sig"                    then NO_PUBLIC_KEY
             elsif KEY_TYPE = "RSA"                                then Rsa_Key (Bytes ("n"), Bytes ("e"))
             elsif KEY_TYPE = "EC"  and then CURVE = "P-256"       then Ec_P256_Key (Bytes ("x"), Bytes ("y"))
             elsif KEY_TYPE = "OKP" and then CURVE = "Ed25519"     then Ed25519_Key (Bytes ("x"))
             else NO_PUBLIC_KEY));

   function Parse_Jwks (Text : Str) return Key_Set is
      Result : Key_Set;
      Doc    : Document_Access;
      Parsed : Boolean;
      begin
         if Text'Length = 0 or else Text'Length > MAX_JWKS_LENGTH then return EMPTY_SET; end if;
         Doc := new Document (Node_Capacity => Node_Index (Natural'Min (Text'Length, MAX_JWKS_NODES)),
                              Text_Capacity => Text'Length);
         Parse (Doc.all, Slid (Text), Parsed);
         if Parsed then
            declare
               KEYS : constant Node_Count := Member (Doc.all, ROOT, "keys");
               Item : Node_Count          :=
                  (if Kind_Of (Doc.all, KEYS) = Array_Kind then First_Child (Doc.all, KEYS) else NO_NODE);
            begin
               while Item /= NO_NODE loop
                  declare
                     KEY       : constant Public_Key := Key_Of (Doc.all, Item);
                     ALGORITHM : constant Str        := Str (Json.Text (Doc.all, "alg", From => Item));
                  begin
                     if Is_Valid (KEY) and then ALGORITHM in "" | Algorithm_Of (Crypto.Kind (KEY)) then
                        Result.Entries.Append
                           (Entry_Of_Set'(Key_Id    => To_Str_Unbound (Str (Json.Text (Doc.all, "kid", From => Item))),
                                          Algorithm => To_Str_Unbound (ALGORITHM),
                                          Key       => KEY));
                     end if;
                  end;
                  Item := Next_Sibling (Doc.all, Item);
               end loop;
            end;
         end if;
         Free (Doc);
         return Result;
      end;

   procedure Add (Set : in out Key_Set; Key_Id : Str; Key : Public_Key) is
      begin
         Set.Entries.Append (Entry_Of_Set'(Key_Id => To_Str_Unbound (Key_Id), Algorithm => NULL_STR_UNBOUND, Key => Key));
      end;

   function Count   (Set : Key_Set)               return Natural is (Natural (Set.Entries.Length));
   function Has_Key (Set : Key_Set; Key_Id : Str) return Boolean
      is (for some Item of Set.Entries => Item.Key_Id = Key_Id);

   ------------
   -- Tokens --
   ------------

   procedure Read_Header (Token : Str; Algorithm, Key_Id : in out Str_Unbound; Valid : in out Boolean) is
      MARKS : constant Dots := Dots_Of (Token);
      begin
         Algorithm := NULL_STR_UNBOUND;
         Key_Id    := NULL_STR_UNBOUND;
         Valid     := False;
         if Token'Length <= MAX_SIGNED_TOKEN_LENGTH and then MARKS.First /= 0 then
            declare
               HEADER : constant Str := Decoded_Url (Token (Token'First..MARKS.First - 1));
               Doc    : Document (Node_Capacity => HEADER_NODES, Text_Capacity => MAX_HEADER_LENGTH);
            begin
               if HEADER'Length in 1..MAX_HEADER_LENGTH then
                  Parse (Doc, Slid (HEADER), Valid);
                  Valid := Valid and then Kind_Of (Doc, ROOT) = Object_Kind;
                  if Valid then
                     Algorithm := To_Str_Unbound (Str (Text (Doc, "alg")));
                     Key_Id    := To_Str_Unbound (Str (Text (Doc, "kid")));
                  end if;
               end if;
            end;
         end if;
      end;

   function Key_Id_Of (Token : Str) return Str is
      Algorithm, Key_Id : Str_Unbound;
      Valid             : Boolean;
      begin
         Read_Header (Token, Algorithm, Key_Id, Valid);
         return To_Str (Key_Id);
      end;

   function Chosen_Entry (Keys : Key_Set; Key_Id : Str_Unbound) return Natural is
      begin
         for I in Keys.Entries.First_Index..Keys.Entries.Last_Index loop
            if Keys.Entries (I).Key_Id = Key_Id then return I; end if;
         end loop;
         return (if Length (Key_Id) = 0 and then Count (Keys) = 1 then Keys.Entries.First_Index else 0);
      end;

   procedure Verify (Keys           : Key_Set;
                     Token          : Str;
                     Now            : Unix_Seconds;
                     Claims         : in out Json.Document;
                     Valid          : in out Boolean;
                     Require_Expiry : Boolean := True;
                     Audience       : Str     := "";
                     Issuer         : Str     := "") is
      Algorithm, Key_Id : Str_Unbound;
      begin
         Read_Header (Token, Algorithm, Key_Id, Valid);
         if not Valid then return; end if;
         Valid := False;
         declare
            CHOSEN : constant Natural := Chosen_Entry (Keys, Key_Id);
         begin
            if CHOSEN = 0 then return; end if;
            declare
               ITEM : Entry_Of_Set renames Keys.Entries (CHOSEN);
               MARKS : constant Dots := Dots_Of (Token);
            begin
               if To_Str (Algorithm) /= Algorithm_Of (Crypto.Kind (ITEM.Key))
                  or else (Length (ITEM.Algorithm) > 0 and then ITEM.Algorithm /= Algorithm)
                  or else not Crypto.Verify
                                (ITEM.Key, Token (Token'First..MARKS.Second - 1), Decoded_Url (Token (MARKS.Second + 1..Token'Last)))
               then
                  return;
               end if;
               Check_Signed (Slid (Token), MARKS.First - Token'First + 1, MARKS.Second - Token'First + 1, To_Str (Algorithm),
                             Now, Claims, Valid, Require_Expiry, Audience, Issuer);
            end;
         end;
      end;

   function Sign (Key : Private_Key; Key_Id : Str; Claims : Str_UTF8) return Str is
      Header : Sparrow.Buffer;
      begin
         Sparrow.Append (Header, "{""alg"":""" & Algorithm_Of (Crypto.Kind (Key)) & """,""kid"":");
         Json.Append_String (Header, Str_UTF8 (Key_Id));
         Sparrow.Append (Header, ",""typ"":""JWT""}");
         declare
            SIGNED : constant Str :=
               Base64_Encode (Sparrow.Content (Header), Base64_Url_Safe) & "." & Base64_Encode (Str (Claims), Base64_Url_Safe);
         begin
            Sparrow.Free (Header);
            return SIGNED & "." & Base64_Encode (Crypto.Sign (Key, SIGNED), Base64_Url_Safe);
         end;
      end;

end;
