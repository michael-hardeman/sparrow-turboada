with Sparrow.Crypto.Macs;
with Sparrow.Json;
with Sparrow.Strings;     use Sparrow.Strings;
with Sparrow.Times;       use Sparrow.Times;

package Sparrow.Jwt is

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
                    Require_Expiry : Boolean := True);

private

  type Key is record
      Mac : Crypto.Macs.Hmac_Key;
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
                          Require_Expiry : Boolean);

end;
