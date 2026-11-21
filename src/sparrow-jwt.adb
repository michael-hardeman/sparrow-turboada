with Sparrow.Base64;       use Sparrow.Base64;
with Sparrow.Buffers;
with Sparrow.Encoding;
with Sparrow.Json.Writers;
with Sparrow.Strings;      use Sparrow.Strings;

package body Sparrow.Jwt is

  use Sparrow.Json;

  ENCODED_HEADER : constant Str := Encode ("{""alg"":""HS256"",""typ"":""JWT""}", Url_Safe);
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

  function To_Key (Secret : Str) return Key is (Mac => Crypto.Macs.To_Hmac_Key (Crypto.Sha256, Secret));

  function Sign (Using : Key; Claims : Str_UTF8) return Str is
    (declare
       SIGNED : constant Str := ENCODED_HEADER & "." & Encode (Str (Claims), Url_Safe);
     begin
       Slid (SIGNED & "." & Encode (Crypto.Macs.Hmac (Using.Mac, SIGNED), Url_Safe)));

  function Sign_Subject (Using : Key; Subject : Str_UTF8; Now : Unix_Seconds; Lifetime : Unix_Seconds) return Str is
    Quoted : Buffers.Buffer;
    begin
      Json.Writers.Append_String (Quoted, Str_UTF8 (Slid (Str (Subject))));
      declare
        CLAIMS : constant Str_UTF8 := Str_UTF8 ("{""sub"":" & Buffers.Content (Quoted)
                                                & ",""iat"":" & Encoding.Decimal_Image (Long (Now))
                                                & ",""exp"":" & Encoding.Decimal_Image (Long (Now) + Long (Lifetime)) & "}");
      begin
        Buffers.Free (Quoted);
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

    function Next_Is  (Symbols : Str) return Boolean is
      (Position < Text'Length and then (for some Symbol of Symbols => Text (Text'First + Position) = Symbol));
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
      return (Valid   => True,
              Seconds => (if    Magnitude >= LIMIT then (if Negative then -LIMIT else LIMIT)
                          elsif Negative           then Unix_Seconds (-Magnitude - (if Inexact then 1 else 0))
                          else                          Unix_Seconds (Magnitude)));
    end;

  ------------
  -- Tokens --
  ------------

  function Dots_Of (Token : Str) return Dots is
    (if Count (Token, ".") /= 2 then (others => 0)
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
                          Require_Expiry : Boolean) is
    Segment : Str (1..Decoded_Length (Token'Length));

    procedure Parse_Segment (Encoded : Str; Parsed : in out Boolean) is
      Last : Natural;
      begin
        Decode (Encoded, Segment, Last, Parsed, Url_Safe);
        if Parsed then Parse (Claims, Segment (1..Last), Parsed); end if;
      end;

    function Seconds (Name : Str_UTF8) return Seconds_Claim is
      (if Kind_Of (Claims, Member (Claims, ROOT, Name)) = Number_Kind
       then Seconds_Of (Str (Value (Claims, Member (Claims, ROOT, Name))))
       else NO_CLAIM);

    function Present (Name : Str_UTF8) return Boolean is (Member (Claims, ROOT, Name) /= NO_NODE);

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
                   and then (not Present ("nbf") or else (NOT_BEFORE.Valid and then NOT_BEFORE.Seconds <= Now));
      end;
    end;

  procedure Verify (Using          : Key;
                    Token          : Str;
                    Now            : Unix_Seconds;
                    Claims         : in out Json.Document;
                    Valid          : in out Boolean;
                    Require_Expiry : Boolean := True) is
    MARKS     : constant Dots := Dots_Of (Token);
    Signature : Str (1..MAC_ROOM);
    Last      : Natural;
    Decoded   : Boolean;
    begin
      Valid := False;
      if Token'Length > MAX_TOKEN_LENGTH or else MARKS.Second = 0 then return; end if;
      Decode (Token (MARKS.Second + 1..Token'Last), Signature, Last, Decoded, Url_Safe);
      if Decoded and then Last = MAC_LENGTH
        and then Crypto.Constant_Time_Equal (Left  => Signature (1..MAC_LENGTH),
                                             Right => Crypto.Macs.Hmac (Using.Mac, Token (Token'First..MARKS.Second - 1)))
      then
        Check_Signed (Token, MARKS.First, MARKS.Second, "HS256", Now, Claims, Valid, Require_Expiry);
      end if;
    end;

  function Bearer_Token (Authorization : Str) return Str is
    (declare
       SPACE  : constant Natural := Index (Authorization, ' ');
       SCHEME : Str renames Authorization (Authorization'First..(if SPACE = 0 then Authorization'Last else SPACE - 1));
     begin
       (if SPACE = 0 or else SPACE = Authorization'Last
             or else not (Encoding.Equal_Ignoring_Case (SCHEME, "Bearer")
                            or else Encoding.Equal_Ignoring_Case (SCHEME, "Token"))
        then ""
        else Str'(Authorization (SPACE + 1..Authorization'Last))));

end;
