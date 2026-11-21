with Sparrow.Base64;
with Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package body Sparrow.Crypto.Passwords is

  HASH_BYTES       : constant := 32;
  MAX_STORED       : constant := 512;
  MAX_DIGITS       : constant := 9;
  MIN_SALT         : constant := 8;
  ARGON2_PREFIX    : constant Str := "$argon2id$v=19$m=";
  SCRYPT_PREFIX    : constant Str := "$scrypt$ln=";
  ARGON2_SEPARATOR : constant Str := ",t=";
  SCRYPT_SEPARATOR : constant Str := ",r=";
  LANES_SEPARATOR  : constant Str := ",p=";

  function Prefix_Of    (Kind : Algorithm) return Str is
    (case Kind is when Argon2id => ARGON2_PREFIX,    when Scrypt => SCRYPT_PREFIX);
  function Separator_Of (Kind : Algorithm) return Str is
    (case Kind is when Argon2id => ARGON2_SEPARATOR, when Scrypt => SCRYPT_SEPARATOR);
  function Image        (Value : Positive) return Str is (Encoding.Decimal_Image (Long (Value)));

  function Unpadded (Data : Str) return Str is
    (declare
       TEXT : constant Str     := Base64.Encode (Data, Base64.Standard);
       PAD  : constant Natural := Index (TEXT, '=');
     begin
       (if PAD = 0 then TEXT else Str'(TEXT (TEXT'First..PAD - 1))));

  ----------
  -- Hash --
  ----------

  function Derive (Kind : Algorithm; Password, Salt : Str; Length : Positive; Using : Cost; Fallback : Fallback_Cost) return Str is
    (case Kind is
       when Argon2id =>
         (if not Argon2_Available
          then raise Crypto_Error with "this password hash is Argon2id, which needs OpenSSL 3.2 or later; "
                                       & "the OpenSSL this program loaded only has scrypt"
          else Key_Derivation.Argon2id (Password, Salt, Length, Using.Memory, Using.Iterations, Using.Lanes)),
       when Scrypt =>
         Key_Derivation.Scrypt (Password, Salt, Length, Fallback.Log_N, Fallback.Block_Size, Fallback.Parallelism));

  function Hash (Password : Str;
                 Salt     : Salt_Bytes;
                 Using    : Cost          := DEFAULT_COST;
                 Fallback : Fallback_Cost := DEFAULT_FALLBACK;
                 Kind     : Algorithm     := Preferred) return Str is
    (declare
       PARAMETERS : constant Str :=
         (case Kind is
            when Argon2id => Image (Using.Memory) & ARGON2_SEPARATOR & Image (Using.Iterations)
                             & LANES_SEPARATOR & Image (Using.Lanes),
            when Scrypt   => Image (Fallback.Log_N) & SCRYPT_SEPARATOR & Image (Fallback.Block_Size)
                             & LANES_SEPARATOR & Image (Fallback.Parallelism));
     begin
       Prefix_Of (Kind) & PARAMETERS & "$" & Unpadded (Salt)
       & "$" & Unpadded (Derive (Kind, Password, Salt, HASH_BYTES, Using, Fallback)));

  -----------
  -- Parse --
  -----------

  type Parsed (Valid : Boolean := False) is record
      case Valid is
        when True  =>
          Kind       : Algorithm;
          Using      : Cost;
          Fallback   : Fallback_Cost;
          Salt_First : Positive;
          Salt_Last  : Natural;
          Hash_First : Positive;
        when False =>
          null;
      end case;
    end record;

  type Field is record
      Value : Long    := 0;
      Next  : Integer := 0;
      Valid : Boolean := False;
    end record;

  function Starts_With (Text, Prefix : Str) return Boolean is
    (Text'Length > Prefix'Length and then Text (Text'First..Text'First + Prefix'Length - 1) = Prefix);

  function Digit_End (Stored : Str; From : Integer) return Integer is
    (if From <= Stored'Last and then Stored (From) in '0'..'9' then Digit_End (Stored, From + 1) else From);

  function Field_At (Stored : Str; From : Integer; After : Str) return Field is
    (declare
       STOP : constant Integer := Digit_End (Stored, From);
     begin
       (if STOP = From or else STOP - From > MAX_DIGITS or else STOP + After'Length - 1 > Stored'Last
           or else Stored (STOP..STOP + After'Length - 1) /= After
        then (others => <>)
        else (Value => Value (Stored (From..STOP - 1)), Next => STOP + After'Length, Valid => True)));

  function Parse (Stored : Str) return Parsed is
    (declare
       KNOWN    : constant Boolean   :=
         Stored'Length <= MAX_STORED and then (Starts_With (Stored, ARGON2_PREFIX) or else Starts_With (Stored, SCRYPT_PREFIX));
       KIND     : constant Algorithm := (if Starts_With (Stored, ARGON2_PREFIX) then Argon2id else Scrypt);
       FIRST    : constant Field     :=
         (if KNOWN then Field_At (Stored, Stored'First + Prefix_Of (KIND)'Length, Separator_Of (KIND)) else (others => <>));
       SECOND   : constant Field     := (if FIRST.Valid  then Field_At (Stored, FIRST.Next,  LANES_SEPARATOR) else (others => <>));
       THIRD    : constant Field     := (if SECOND.Valid then Field_At (Stored, SECOND.Next, "$")             else (others => <>));
       DOLLAR   : constant Natural   := (if THIRD.Valid  then Index (Stored (THIRD.Next..Stored'Last), '$')  else 0);
       IN_RANGE : constant Boolean   :=
         (case KIND is
            when Argon2id => FIRST.Value in 8..Long (MAX_MEMORY)
                               and then SECOND.Value in 1..Long (Argon2_Iterations'Last)
                               and then THIRD.Value in 1..Long (Argon2_Lanes'Last)
                               and then FIRST.Value >= 8 * THIRD.Value,
            when Scrypt   => FIRST.Value in Long (Scrypt_Cost'First)..Long (Scrypt_Cost'Last)
                               and then SECOND.Value in 1..Long (Scrypt_Block_Size'Last)
                               and then THIRD.Value in 1..Long (Scrypt_Parallelism'Last)
                               and then SECOND.Value * 2 ** Natural (FIRST.Value) / 8 <= Long (MAX_MEMORY));
     begin
       (if DOLLAR = 0 or else not IN_RANGE then (Valid => False)
        else (Valid      => True,
              Kind       => KIND,
              Using      => (if KIND = Argon2id
                             then (Memory     => Argon2_Memory (FIRST.Value),
                                   Iterations => Argon2_Iterations (SECOND.Value),
                                   Lanes      => Argon2_Lanes (THIRD.Value))
                             else DEFAULT_COST),
              Fallback   => (if KIND = Scrypt
                             then (Log_N       => Scrypt_Cost (FIRST.Value),
                                   Block_Size  => Scrypt_Block_Size (SECOND.Value),
                                   Parallelism => Scrypt_Parallelism (THIRD.Value))
                             else DEFAULT_FALLBACK),
              Salt_First => THIRD.Next,
              Salt_Last  => DOLLAR - 1,
              Hash_First => DOLLAR + 1)));

  ------------
  -- Verify --
  ------------

  function Verify (Password : Str; Stored : Str) return Boolean is
    PARTS : constant Parsed := Parse (Stored);
    begin
      if not PARTS.Valid or else Password'Length > MAX_PASSWORD_LENGTH then return False; end if;
      declare
        SALT_TEXT  : Str renames Stored (PARTS.Salt_First..PARTS.Salt_Last);
        HASH_TEXT  : Str renames Stored (PARTS.Hash_First..Stored'Last);
        Salt       : Str (1..Base64.Decoded_Length (SALT_TEXT'Length));
        Expected   : Str (1..Base64.Decoded_Length (HASH_TEXT'Length));
        Salt_Last  : Natural;
        Hash_Last  : Natural;
        Salt_Valid : Boolean;
        Hash_Valid : Boolean;
      begin
        Base64.Decode (SALT_TEXT, Salt,     Salt_Last, Salt_Valid);
        Base64.Decode (HASH_TEXT, Expected, Hash_Last, Hash_Valid);
        return Salt_Valid and then Hash_Valid and then Salt_Last >= MIN_SALT and then Hash_Last in 4..Key_Derivation.MAX_LENGTH
          and then Constant_Time_Equal (Derive (PARTS.Kind, Password, Salt (1..Salt_Last), Hash_Last, PARTS.Using, PARTS.Fallback),
                                        Expected (1..Hash_Last));
      end;
    end;

  function Needs_Rehash (Stored   : Str;
                         Using    : Cost          := DEFAULT_COST;
                         Fallback : Fallback_Cost := DEFAULT_FALLBACK) return Boolean is
    (declare
       PARTS : constant Parsed := Parse (Stored);
     begin
       (if not PARTS.Valid or else PARTS.Kind /= Preferred then True
        else (case PARTS.Kind is
                when Argon2id => PARTS.Using    /= Using,
                when Scrypt   => PARTS.Fallback /= Fallback)));

end;
