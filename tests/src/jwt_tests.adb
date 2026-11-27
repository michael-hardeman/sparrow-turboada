with Checks;         use Checks;
with Jwt_Vectors;
with Sparrow;        use Sparrow;
with Sparrow.Crypto; use Sparrow.Crypto;
with Sparrow.Json;   use Sparrow.Json;
with Sparrow.Jwt;    use Sparrow.Jwt;

procedure Jwt_Tests is
   SECRET : constant Jwt.Key := To_Key ("your-256-bit-secret");
   Claims : Document (Node_Capacity => 32, Text_Capacity => 1024);
   Valid  : Boolean;

   -- The example token of jwt.io (HS256, secret "your-256-bit-secret"), which has no exp.
   KNOWN : constant Str :=
      Str'("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.")
      & "eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyfQ."
      & "SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c";
   begin
      Verify (SECRET, KNOWN, 1_600_000_000, Claims, Valid, Require_Expiry => False);
      Check (Valid, "known token verifies");
      Equal (Str (Value (Claims, Member (Claims, ROOT, "name"))), "John Doe", "known token claims");
      Verify (SECRET, KNOWN, 1_600_000_000, Claims, Valid);
      Check (not Valid, "a token without exp is refused by default");
      Verify (To_Key ("another secret"), KNOWN, 1_600_000_000, Claims, Valid, Require_Expiry => False);
      Check (not Valid, "wrong key");

      declare
         TOKEN    : constant Str := Sign_Subject (SECRET, "user ""42""", Now => 1000, Lifetime => 60);
         Tampered : Str          := TOKEN;
      begin
         Verify (SECRET, TOKEN, 1030, Claims, Valid);
         Check (Valid, "round trip");
         Equal (Str (Value (Claims, Member (Claims, ROOT, "sub"))), "user ""42""", "subject survives quoting");
         Verify (SECRET, TOKEN, 1060, Claims, Valid);
         Check (not Valid, "expired");
         Tampered (Tampered'First + 40) := (if Tampered (Tampered'First + 40) = 'A' then 'B' else 'A');
         Verify (SECRET, Tampered, 1030, Claims, Valid);
         Check (not Valid, "tampered payload");
      end;

      declare
         -- {"alg":"none"} header with a valid-looking body
         NONE   : constant Str := Sign (SECRET, "{""exp"":99999999999}");
         FORGED : constant Str := Str'("eyJhbGciOiJub25lIn0") & NONE (37..NONE'Last);
      begin
         Verify (SECRET, NONE, 1000, Claims, Valid);
         Check (Valid, "plain claims verify");
         Verify (SECRET, FORGED, 1000, Claims, Valid);
         Check (not Valid, "alg none is refused");
      end;

      Verify (SECRET, Sign (SECRET, "{""exp"":2000,""nbf"":1500}"), 1000, Claims, Valid);
      Check (not Valid, "not yet valid");
      Verify (SECRET, "", 1000, Claims, Valid);
      Check (not Valid, "empty token");
      Verify (SECRET, "a.b", 1000, Claims, Valid);
      Check (not Valid, "two segments");
      Verify (SECRET, "a.b.c.d", 1000, Claims, Valid);
      Check (not Valid, "four segments");

      Equal (Bearer_Token ("Bearer abc.def"), "abc.def", "bearer");
      Equal (Bearer_Token ("token abc"), "abc", "token scheme");
      Equal (Bearer_Token ("Basic abc"), "", "other scheme");
      Equal (Bearer_Token ("Bearer"), "", "no token");

      Key_Set_Tests :
      declare
         use Jwt_Vectors;
         KEYS : constant Key_Set      := Parse_Jwks (Jwks);
         LATE : constant Unix_Seconds := 4_102_444_800;   -- the vectors' exp

         function Verifies (Token : Str; Using : Key_Set := KEYS; Now : Unix_Seconds := 1_700_000_000)
            return Boolean is
            Result : Boolean;
            begin
               Jwt.Verify (Using, Token, Now, Claims, Result);
               return Result;
            end;

         function Url (Text : Str) return Str is (Base64_Encode (Text, Base64_Url_Safe));

         -- Token with its header replaced by Header (and the signature kept).
         function With_Header (Token : Str; Header : Str) return Str is
            Dot : Natural := 0;
            begin
               for Index in Token'Range loop
                  if Token (Index) = '.' then
                     Dot := Index;
                     exit;
                  end if;
               end loop;
               return Url (Header) & Token (Dot..Token'Last);
            end;

         -- Token with one character of its payload changed.
         function Tampered (Token : Str) return Str is
            Result : Str     := Token;
            Dot    : Natural := 0;
            begin
               for Index in Result'Range loop
                  if Result (Index) = '.' then
                     Dot := Index;
                     exit;
                  end if;
               end loop;
               Result (Dot + 2) := (if Result (Dot + 2) = 'A' then 'B' else 'A');
               return Result;
            end;
      begin
         Check (Count (KEYS) = 3 and then Has_Key (KEYS, "rsa1") and then Has_Key (KEYS, "ec1")
            and then Has_Key (KEYS, "ed1") and then not Has_Key (KEYS, "enc1") and then not Has_Key (KEYS, "small")
            and then not Has_Key (KEYS, "secret"),
            "a JWKS: signing keys kept; encryption, weak RSA and shared secrets left out");
         Check (Verifies (Rs256_Token), "RS256 from another implementation verifies");
         Equal (Str (Value (Claims, Member (Claims, ROOT, "sub"))), "42", "RS256 claims");
         Check (Verifies (Es256_Token), "ES256 from another implementation verifies");
         Check (Verifies (Eddsa_Token), "EdDSA from another implementation verifies");
         Check (not Verifies (Small_Rsa_Token), "a 1024-bit RSA key is not trusted");
         Check (not Verifies (Wrong_Kid_Token), "a signature by another key than the one named");
         Check (not Verifies (Tampered (Rs256_Token)) and then not Verifies (Tampered (Es256_Token))
            and then not Verifies (Tampered (Eddsa_Token)), "a changed payload");
         Check (not Verifies (Rs256_Token, Now => LATE), "expired");
         Check (not Verifies (Rs256_Token, Using => Empty_Set), "no keys");
         Check (not Verifies (With_Header (Rs256_Token, "{""alg"":""ES256"",""kid"":""rsa1""}"))
            and then not Verifies (With_Header (Rs256_Token, "{""alg"":""none"",""kid"":""rsa1""}"))
            and then not Verifies (With_Header (Rs256_Token, "{""alg"":""RS256""}")),
            "a header that changes the algorithm or drops the key");
         declare
            -- The classic confusion: HS256 with the RSA public key as the secret.
            FORGED_HEAD : constant Str := Url ("{""alg"":""HS256"",""kid"":""rsa1""}");
            FORGED_BODY : constant Str := Url ("{""sub"":""admin"",""exp"":4102444800}");
            FORGED_MAC  : constant Str :=
               Sparrow.Crypto.Hmac (Sparrow.Crypto.Sha256, Rsa_Public_Pem, FORGED_HEAD & "." & FORGED_BODY);
         begin
            Check (not Verifies (FORGED_HEAD & "." & FORGED_BODY & "." & Url (FORGED_MAC)),
               "HS256 signed with the RSA public key is refused");
         end;
         Equal (Key_Id_Of (Es256_Token), "ec1", "the kid of a header");
         Equal (Key_Id_Of ("not a token") & Key_Id_Of ("a.b.c") & Key_Id_Of (""), "", "the kid of garbage");

         -- Signing, then verifying with the public half.
         declare
            procedure Round_Trip (Pem : Str) is
               SIGNER : constant Private_Key := Private_From_Pem (Pem);
               TOKEN  : constant Str := Jwt.Sign (SIGNER, "mine", "{""sub"":""7"",""exp"":4102444800}");
               Mine   : Key_Set;
               begin
                  Add (Mine, "mine", Public_Of (SIGNER));
                  Check (Is_Valid (SIGNER) and then Verifies (TOKEN, Using => Mine)
                     and then Str (Value (Claims, Member (Claims, ROOT, "sub"))) = "7"
                     and then not Verifies (TOKEN),
                     Str'("sign and verify with ") & Algorithm_Of (Sparrow.Crypto.Kind (SIGNER)));
               end;
         begin
            Round_Trip (Rsa_Private_Pem);
            Round_Trip (Ec_Private_Pem);
            Round_Trip (Ed25519_Private_Pem);
         end;
         declare
            PUBLIC : constant Public_Key := From_Pem (Rsa_Public_Pem);
            Mine   : Key_Set;
         begin
            Add (Mine, "rsa1", PUBLIC);
            Check (Sparrow.Crypto.Kind (PUBLIC) = Rsa and then Verifies (Rs256_Token, Using => Mine),
               "a public key from PEM");
         end;
         declare
            SEED   : constant Str (1..32) := (others => 's');
            SIGNER : constant Private_Key := Ed25519_Private (SEED);
            Alone  : Key_Set;
         begin
            Add (Alone, "", Public_Of (SIGNER));
            Check (Verifies (Jwt.Sign (SIGNER, "", "{""exp"":4102444800}"), Using => Alone),
               "a set of one key takes tokens that name none");
         end;
         Check (not Is_Valid (Ec_P256_Key ((1..32 => 'x'), (1..32 => 'y'))), "a point not on the curve");
         Check (not Is_Valid (Ed25519_Key ("short")) and then not Is_Valid (From_Pem ("not PEM"))
            and then not Is_Valid (Private_From_Pem ("")) and then not Is_Valid (Rsa_Key ("", "")),
            "malformed keys are invalid, not exceptions");
      end Key_Set_Tests;

      Finish ("jwt");
   end;
