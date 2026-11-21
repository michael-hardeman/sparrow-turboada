with Sparrow;                use Sparrow;
with Sparrow.Crypto;         use Sparrow.Crypto;
with Sparrow.Crypto.Hashes;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Strings;        use Sparrow.Strings;
with Sparrow.Http;           use Sparrow.Http;

package body Hello_Routes is

  ----------
  -- Root --
  ----------

  procedure Root (Request : Http_Request; Response : in out Http_Response) is
    begin
      Sparrow.Http.Responses.Send (Response, OK, Str_UTF8 (Str'("Sparrow on TurboAda") & LF));
    end;

  -----------
  -- Greet --
  -----------

  procedure Greet (Request : Http_Request; Response : in out Http_Response) is
    Name : constant Str := Sparrow.Http.Requests.Parameter (Request, "name");
    begin
      Sparrow.Http.Responses.Send (Response, OK, Str_UTF8 (Str'("Hello, ") & Name & "!" & LF));
    end;

  ------------
  -- Digest --
  ------------

  procedure Digest (Request : Http_Request; Response : in out Http_Response) is
    Name : constant Str := Sparrow.Http.Requests.Parameter (Request, "name");
    Hash : constant Str := To_Hex (Sparrow.Crypto.Hashes.Hash (Sha256, Name));
    begin
      Sparrow.Http.Responses.Send (Response, OK, Str_UTF8 (Str'("{""name"": """) & Name & """, ""sha256"": """ & Hash & """}"),
                      Media_Type => "application/json");
    end;
end;
