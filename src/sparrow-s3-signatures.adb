with Ada.Containers.Generic_Array_Sort;
with Sparrow.Crypto.Hashes;
with Sparrow.Crypto.Macs;
with Sparrow.Crypto;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.S3.Signatures is

   use Sparrow.Crypto;

   function Uri_Encode (Text : Str; Keep_Slash : Boolean := False) return Str is
      Digits_Of : constant Str := "0123456789ABCDEF";
      Result    : Str_Unbound;
   begin
      for Item of Text loop
         if Item in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-' | '.' | '_' | '~'
           or else (Keep_Slash and then Item = '/')
         then
            Append (Result, Item);
         else
            Append (Result, '%');
            Append (Result, Digits_Of (Char'Pos (Item) / 16 + 1));
            Append (Result, Digits_Of (Char'Pos (Item) mod 16 + 1));
         end if;
      end loop;
      return To_String (Result);
   end Uri_Encode;

   function Amz_Date (Time : Times.Unix_Seconds) return Str is
      Text : constant Times.Rfc3339_Text := Times.Rfc3339 (Times.To_Microseconds (Time));   --  2013-05-24T00:00:00.000Z
   begin
      return Text (1 .. 4) & Text (6 .. 7) & Text (9 .. 10) & "T" & Text (12 .. 13) & Text (15 .. 16)
             & Text (18 .. 19) & "Z";
   end Amz_Date;

   function Payload_Hash (Content : Str) return Str is
     (To_Hex (Hashes.Hash (Sha256, Content)));

   type Text_Array is array (Positive range <>) of Str_Unbound;
   procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Str_Unbound, Text_Array);

   --  The pieces of Text between Separator.
   function Split (Text : Str; Separator : Char) return Text_Array is
      Count : constant Natural := Count (Text, (1 => Separator)) + 1;
      Parts : Text_Array (1 .. Count);
      First : Positive := Text'First;
      Index : Positive := 1;
   begin
      for Position in Text'Range loop
         if Text (Position) = Separator then
            Parts (Index) := To_Str_Unbound (Text (First .. Position - 1));
            Index := Index + 1;
            First := Position + 1;
         end if;
      end loop;
      Parts (Index) := To_Str_Unbound (Text (First .. Text'Last));
      return Parts;
   end Split;

   --  "name:value" lines, each name lower case and each value trimmed, sorted; empty lines dropped.
   function Canonical_Headers (Headers : Str) return Text_Array is
      Lines  : constant Text_Array := Split (Headers, LF);
      Result : Text_Array (1 .. Lines'Length);
      Last   : Natural := 0;
   begin
      for Line of Lines loop
         declare
            Text  : constant Str := To_String (Line);
            Colon : constant Natural := Index (Text, ":");
         begin
            if Colon > 0 then
               Last := Last + 1;
               Result (Last) := To_Str_Unbound
                 (To_Lower (Trim (Text (Text'First .. Colon - 1),
                                                                            Both))
                  & ":" & Trim (Text (Colon + 1 .. Text'Last), Both));
            end if;
         end;
      end loop;
      Sort (Result (1 .. Last));
      return Result (1 .. Last);
   end Canonical_Headers;

   function Signed_Headers (Headers : Str) return Str is
      Result : Str_Unbound;
   begin
      for Line of Canonical_Headers (Headers) loop
         if Length (Result) > 0 then
            Append (Result, ';');
         end if;
         Append (Result, Head (Line, Index (Line, ":") - 1));
      end loop;
      return To_String (Result);
   end Signed_Headers;

   function Canonical_Request
     (Method       : Str;
      Path         : Str;
      Query        : Str;
      Headers      : Str;
      Payload_Hash : Str) return Str
   is
      Result : Str_Unbound := To_Str_Unbound (Method & LF & Path & LF);
   begin
      if Query /= "" then
         declare
            Pairs : Text_Array := Split (Query, '&');
         begin
            for Index in Pairs'Range loop   --  "name" alone is "name="
               if Index (Pairs (Index), "=") = 0 then
                  Append (Pairs (Index), '=');
               end if;
            end loop;
            Sort (Pairs);
            for Index in Pairs'Range loop
               if Index > Pairs'First then
                  Append (Result, '&');
               end if;
               Append (Result, Pairs (Index));
            end loop;
         end;
      end if;
      Append (Result, LF);
      for Line of Canonical_Headers (Headers) loop
         Append (Result, Line);
         Append (Result, LF);
      end loop;
      Append (Result, LF & Signed_Headers (Headers) & LF & Payload_Hash);
      return To_String (Result);
   end Canonical_Request;

   function Scope (Stamp : Str; Region : Str; Service : Str) return Str is
     (Stamp (Stamp'First .. Stamp'First + 7) & "/" & Region & "/" & Service & "/aws4_request");

   function Signature
     (Secret_Key : Str;
      Region     : Str;
      Service    : Str;
      Stamp      : Str;
      Canonical  : Str) return Str
   is
      Day          : constant Str := Stamp (Stamp'First .. Stamp'First + 7);
      Day_Key      : constant Str := Macs.Hmac (Sha256, "AWS4" & Secret_Key, Day);
      Region_Key   : constant Str := Macs.Hmac (Sha256, Day_Key, Region);
      Service_Key  : constant Str := Macs.Hmac (Sha256, Region_Key, Service);
      Signing_Key  : constant Str := Macs.Hmac (Sha256, Service_Key, "aws4_request");
      To_Sign      : constant Str :=
        "AWS4-HMAC-SHA256" & LF & Stamp & LF & Scope (Stamp, Region, Service) & LF
        & Payload_Hash (Canonical);
   begin
      return To_Hex (Macs.Hmac (Sha256, Signing_Key, To_Sign));
   end Signature;

end Sparrow.S3.Signatures;
