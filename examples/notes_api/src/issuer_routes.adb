with Sparrow.Http; use Sparrow.Http;
with Sparrow;               use Sparrow;
with Sparrow.Crypto;
with Sparrow.Json;          use Sparrow.Json;
with Sparrow.Jwt;
with Sparrow.Telemetry;

package body Issuer_Routes is


   ISSUER   : constant Str := Sparrow.Environment ("ISSUER_URL", Default => "http://localhost:8081");
   LIFETIME : constant     := 3600;

   Seed : Sparrow.Crypto.Ed25519_Seed;

   function Public_X return Str is (Sparrow.Base64_Encode (Sparrow.Crypto.Ed25519_Public_Of (Seed), Sparrow.Base64_Url_Safe));
   function Key_Id   return Str is (Public_X (1..12));

   procedure Key_Set (Request : Http_Request; Response : in out Http_Response) is
      Json : Builder (Response.Content'Access);
      begin
         Begin_Content (Response, OK, APPLICATION_JSON);
         Set_Header (Response, "Cache-Control", "max-age=300");
         Begin_Object (Json);
         Key (Json, "keys");
         Begin_Array (Json);
         Begin_Object (Json);
         Member (Json, "kty", "OKP");
         Member (Json, "crv", "Ed25519");
         Member (Json, "x",   Str_UTF8 (Public_X));
         Member (Json, "kid", Str_UTF8 (Key_Id));
         Member (Json, "alg", "EdDSA");
         Member (Json, "use", "sig");
         End_Object (Json);
         End_Array (Json);
         End_Object (Json);
      end;

   TOKEN_RULES : constant Rule_List := (1 => Required ("user", Text_Shape, Shortest => 1, Longest => 64));

   procedure Token (Request : Http_Request; Response : in out Http_Response) is
      NOW    : constant Long := Long (Sparrow.Http.Now (Request));
      Fields : Document (Json_Nodes (Request), Json_Text (Request));
      Claims : aliased Sparrow.Buffer;
      Json   : Builder (Response.Content'Access);
      begin
         Parse_Json (Request, Fields);
         if not Is_Valid (Fields) or else Problem (Fields, TOKEN_RULES) /= "" then
            Send (Response, BAD_REQUEST, "send {""user"": ""a name""}");
            return;
         end if;
         declare
            Writer : Builder (Claims'Access);
         begin
            Begin_Object (Writer);
            Member (Writer, "iss", Str_UTF8 (ISSUER));
            Member (Writer, "aud", "notes");
            Member (Writer, "sub", Text (Fields, "user"));
            Member (Writer, "iat", NOW);
            Member (Writer, "exp", NOW + LIFETIME);
            End_Object (Writer);
         end;
         Begin_Content (Response, OK, APPLICATION_JSON);
         Begin_Object (Json);
         Member (Json, "token", Str_UTF8 (Sparrow.Jwt.Sign (Sparrow.Crypto.Ed25519_Private (Seed),
                                                                     Key_Id,
                                                                     Str_UTF8 (Sparrow.Content (Claims)))));
         Member (Json, "expires_in", Long'(LIFETIME));
         End_Object (Json);
         Sparrow.Free (Claims);
         Telemetry.Info ("token issued", Telemetry.Field ("user", Str (Text (Fields, "user"))));
      end;

   procedure Start is
      begin
         Sparrow.Crypto.Fill_Random (Seed);
         Telemetry.Info ("signing key", Telemetry.Field ("kid", Key_Id), Telemetry.Field ("issuer", ISSUER));
      end;

end;
