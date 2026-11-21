with Ada.Containers.Generic_Array_Sort;
with Sparrow.Crypto;
with Sparrow.Crypto.Hashes;
with Sparrow.Crypto.Macs;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.S3.Signatures is

  use Sparrow.Crypto;

  HEX_DIGITS  : constant Str := "0123456789ABCDEF";
  ALGORITHM   : constant Str := "AWS4-HMAC-SHA256";
  TERMINATION : constant Str := "aws4_request";
  DAY_LENGTH  : constant     := 8;

  type Text_Array is array (Positive range <>) of Str_Unbound;

  procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Str_Unbound, Text_Array);

  function Uri_Encode (Text : Str; Keep_Slash : Boolean := False) return Str is
    Result : Str_Unbound;
    begin
      for Item of Text loop
        if Item in 'A'..'Z' | 'a'..'z' | '0'..'9' | '-' | '.' | '_' | '~'
          or else (Keep_Slash and then Item = '/')
        then
          Append (Result, Item);
        else
          Append (Result, Str'('%', HEX_DIGITS (Char'Pos (Item) / 16 + 1), HEX_DIGITS (Char'Pos (Item) mod 16 + 1)));
        end if;
      end loop;
      return To_Str (Result);
    end;

  function Amz_Date (Time : Times.Unix_Seconds) return Str is
    (declare
       TEXT : constant Times.Rfc3339_Text := Times.Rfc3339 (Times.To_Microseconds (Time));
     begin
       TEXT (1..4) & TEXT (6..7) & TEXT (9..10) & "T" & TEXT (12..13) & TEXT (15..16) & TEXT (18..19) & "Z");

  function Payload_Hash (Content : Str) return Str is (To_Hex (Hashes.Hash (Sha256, Content)));

  function Day_Of (Stamp : Str) return Str is (Stamp (Stamp'First..Stamp'First + DAY_LENGTH - 1));

  function Scope (Stamp : Str; Region : Str; Service : Str) return Str is
    (Day_Of (Stamp) & "/" & Region & "/" & Service & "/" & TERMINATION);

  -------------
  -- Headers --
  -------------

  function Split (Text : Str; Separator : Char) return Text_Array is
    Parts : Text_Array (1..Count (Text, (1 => Separator)) + 1);
    First : Positive := Text'First;
    Next  : Positive := 1;
    begin
      for Position in Text'Range loop
        if Text (Position) = Separator then
          Parts (Next) := To_Str_Unbound (Text (First..Position - 1));
          Next         := Next + 1;
          First        := Position + 1;
        end if;
      end loop;
      Parts (Next) := To_Str_Unbound (Text (First..Text'Last));
      return Parts;
    end;

  function Joined (Parts : Text_Array; Separator : Str; Last : Str := "") return Str is
    Result : Str_Unbound;
    begin
      for I in Parts'Range loop
        if I > Parts'First then Append (Result, Separator); end if;
        Append (Result, Parts (I));
      end loop;
      return To_Str (Result) & (if Parts'Length > 0 then Last else "");
    end;

  function Canonical_Headers (Headers : Str) return Text_Array is
    LINES  : constant Text_Array := Split (Headers, LF);
    Result : Text_Array (1..LINES'Length);
    Last   : Natural := 0;
    begin
      for Line of LINES loop
        declare
          TEXT  : constant Str     := To_Str (Line);
          COLON : constant Natural := Index (TEXT, ":");
        begin
          if COLON > 0 then
            Last          := Last + 1;
            Result (Last) := To_Str_Unbound (To_Lower (Trim (TEXT (TEXT'First..COLON - 1), Both)) & ":"
                                             & Trim (TEXT (COLON + 1..TEXT'Last), Both));
          end if;
        end;
      end loop;
      Sort (Result (1..Last));
      return Result (1..Last);
    end;

  function Signed_Headers (Headers : Str) return Str is
    Result : Str_Unbound;
    begin
      for Line of Canonical_Headers (Headers) loop
        if Length (Result) > 0 then Append (Result, ';'); end if;
        Append (Result, Head (To_Str (Line), Index (Line, ":") - 1));
      end loop;
      return To_Str (Result);
    end;

  -------------
  -- Request --
  -------------

  function Canonical_Query (Query : Str) return Str is
    Pairs : Text_Array := Split (Query, '&');
    begin
      if Query = "" then return ""; end if;
      for Pair of Pairs loop
        if Index (Pair, "=") = 0 then Append (Pair, '='); end if;
      end loop;
      Sort (Pairs);
      return Joined (Pairs, "&");
    end;

  function Canonical_Request (Method       : Str;
                              Path         : Str;
                              Query        : Str;
                              Headers      : Str;
                              Payload_Hash : Str) return Str is
    (Method & LF & Path & LF & Canonical_Query (Query) & LF
     & Joined (Canonical_Headers (Headers), (1 => LF), Last => (1 => LF))
     & LF & Signed_Headers (Headers) & LF & Payload_Hash);

  function Signature (Secret_Key : Str;
                      Region     : Str;
                      Service    : Str;
                      Stamp      : Str;
                      Canonical  : Str) return Str is
    (declare
       DAY_KEY     : constant Str := Macs.Hmac (Sha256, "AWS4" & Secret_Key, Day_Of (Stamp));
       REGION_KEY  : constant Str := Macs.Hmac (Sha256, DAY_KEY, Region);
       SERVICE_KEY : constant Str := Macs.Hmac (Sha256, REGION_KEY, Service);
       SIGNING_KEY : constant Str := Macs.Hmac (Sha256, SERVICE_KEY, TERMINATION);
       TO_SIGN     : constant Str :=
         ALGORITHM & LF & Stamp & LF & Scope (Stamp, Region, Service) & LF & Payload_Hash (Canonical);
     begin
       To_Hex (Macs.Hmac (Sha256, SIGNING_KEY, TO_SIGN)));

end;
