with Sparrow;               use Sparrow;
with Sparrow.Base64;
with Sparrow.Buffers;
with Sparrow.Crypto.Public_Keys;
with Sparrow.Crypto.Random;
with Sparrow.Crypto.Signatures;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.IO.Process;
with Sparrow.Json;          use Sparrow.Json;
with Sparrow.Json.Builders; use Sparrow.Json.Builders;
with Sparrow.Jwt.Key_Sets;
with Sparrow.Logs;
with Sparrow.Strings;       use Sparrow.Strings;

package body Issuer_Routes is

  package Requests  renames Sparrow.Http.Requests;
  package Responses renames Sparrow.Http.Responses;

  ISSUER   : constant Str := Sparrow.IO.Process.Environment ("ISSUER_URL", Default => "http://localhost:8081");
  LIFETIME : constant     := 3600;

  Seed : Sparrow.Crypto.Signatures.Private_Key;

  function Public_X return Str is (Sparrow.Base64.Encode (Sparrow.Crypto.Signatures.Public_Of (Seed), Sparrow.Base64.Url_Safe));
  function Key_Id   return Str is (Public_X (1..12));

  procedure Key_Set (Request : Http_Request; Response : in out Http_Response) is
    Json : Builder (Response.Content'Access);
    begin
      Responses.Begin_Content (Response, OK, APPLICATION_JSON);
      Responses.Set_Header (Response, "Cache-Control", "max-age=300");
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
    NOW    : constant Long := Long (Requests.Now (Request));
    Fields : Document (Requests.Json_Nodes (Request), Requests.Json_Text (Request));
    Claims : aliased Sparrow.Buffers.Buffer;
    Json   : Builder (Response.Content'Access);
    begin
      Requests.Parse_Json (Request, Fields);
      if not Is_Valid (Fields) or else Problem (Fields, TOKEN_RULES) /= "" then
        Responses.Send (Response, BAD_REQUEST, "send {""user"": ""a name""}");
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
      Responses.Begin_Content (Response, OK, APPLICATION_JSON);
      Begin_Object (Json);
      Member (Json, "token", Str_UTF8 (Sparrow.Jwt.Key_Sets.Sign (Sparrow.Crypto.Public_Keys.Ed25519_Private (Seed),
                                                                  Key_Id,
                                                                  Str_UTF8 (Sparrow.Buffers.Content (Claims)))));
      Member (Json, "expires_in", Long'(LIFETIME));
      End_Object (Json);
      Sparrow.Buffers.Free (Claims);
      Sparrow.Logs.Info ("token issued", Sparrow.Logs.Field ("user", Str (Text (Fields, "user"))));
    end;

  procedure Start is
    begin
      Sparrow.Crypto.Random.Fill (Seed);
      Sparrow.Logs.Info ("signing key", Sparrow.Logs.Field ("kid", Key_Id), Sparrow.Logs.Field ("issuer", ISSUER));
    end;

end;
