with Sparrow;         use Sparrow;
with Sparrow.Crypto;  use Sparrow.Crypto;
with Sparrow.Crypto.Hashes;
with Sparrow.Http;    use Sparrow.Http;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Strings; use Sparrow.Strings;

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
    NAME : constant Str := Sparrow.Http.Requests.Parameter (Request, "name");
    begin
      Sparrow.Http.Responses.Send (Response, OK, Str_UTF8 (Str'("Hello, ") & NAME & "!" & LF));
    end;

  ------------
  -- Digest --
  ------------

  procedure Digest (Request : Http_Request; Response : in out Http_Response) is
    NAME : constant Str := Sparrow.Http.Requests.Parameter (Request, "name");
    HASH : constant Str := To_Hex (Sparrow.Crypto.Hashes.Hash (Sha256, NAME));
    begin
      Sparrow.Http.Responses.Send (Response, OK, Str_UTF8 (Str'("{""name"": """) & NAME & """, ""sha256"": """ & HASH & """}"),
                                   Media_Type => "application/json");
    end;

end;
