with Sparrow.Base64;  use Sparrow.Base64;
with Sparrow.Buffers;
with Sparrow.Json.Writers;
with Sparrow.Jwt;
with Sparrow.Strings; use Sparrow.Strings;
with Unchecked_Deallocation;

package body Sparrow.Jwt.Key_Sets is

  use Sparrow.Json;

  package Signing renames Sparrow.Crypto.Public_Keys;

  MAX_JWKS_LENGTH   : constant := 1_048_576;
  MAX_JWKS_NODES    : constant := 100_000;
  MAX_HEADER_LENGTH : constant := 2048;
  HEADER_NODES      : constant := 64;

  type Document_Access is access Document;

  procedure Free is new Unchecked_Deallocation (Document, Document_Access);

  function Algorithm_Of (Kind : Key_Kind) return Str is
    (case Kind is
       when Rsa     => "RS256",
       when Ec_P256 => "ES256",
       when Ed25519 => "EdDSA",
       when None    => "");

  procedure Decode_Url (Text : Str; Into : in out Buffers.Buffer; Valid : in out Boolean) is
    Decoded : Str (1..Decoded_Length (Text'Length));
    Last    : Natural;
    begin
      Decode (Text, Decoded, Last, Valid, Url_Safe);
      if Valid then Buffers.Append (Into, Decoded (1..Last)); end if;
    end;

  function Decoded_Url (Text : Str) return Str is
    Into  : Buffers.Buffer;
    Valid : Boolean;
    begin
      Decode_Url (Text, Into, Valid);
      return RESULT : constant Str := (if Valid then Buffers.Content (Into) else "") do
        Buffers.Free (Into);
      end return;
    end;

  ----------
  -- Sets --
  ----------

  function Key_Of (Doc : Document; Item : Node_Count) return Public_Key is
    (declare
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
              if Is_Valid (KEY) and then ALGORITHM in "" | Algorithm_Of (Signing.Kind (KEY)) then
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
  function Has_Key (Set : Key_Set; Key_Id : Str) return Boolean is
    (for some Item of Set.Entries => Item.Key_Id = Key_Id);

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
                    Require_Expiry : Boolean := True) is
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
          if To_Str (Algorithm) /= Algorithm_Of (Signing.Kind (ITEM.Key))
            or else (Length (ITEM.Algorithm) > 0 and then ITEM.Algorithm /= Algorithm)
            or else not Signing.Verify
                          (ITEM.Key, Token (Token'First..MARKS.Second - 1), Decoded_Url (Token (MARKS.Second + 1..Token'Last)))
          then
            return;
          end if;
          Check_Signed (Slid (Token), MARKS.First - Token'First + 1, MARKS.Second - Token'First + 1, To_Str (Algorithm),
                        Now, Claims, Valid, Require_Expiry);
        end;
      end;
    end;

  function Sign (Key : Private_Key; Key_Id : Str; Claims : Str_UTF8) return Str is
    Header : Buffers.Buffer;
    begin
      Buffers.Append (Header, "{""alg"":""" & Algorithm_Of (Signing.Kind (Key)) & """,""kid"":");
      Json.Writers.Append_String (Header, Str_UTF8 (Key_Id));
      Buffers.Append (Header, ",""typ"":""JWT""}");
      declare
        SIGNED : constant Str :=
          Encode (Buffers.Content (Header), Url_Safe) & "." & Encode (Str (Claims), Url_Safe);
      begin
        Buffers.Free (Header);
        return SIGNED & "." & Encode (Signing.Sign (Key, SIGNED), Url_Safe);
      end;
    end;

end;
