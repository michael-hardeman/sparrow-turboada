with Checks;  use Checks;
with Interfaces;
with Sparrow; use Sparrow;
with Sparrow.Http.Compression_Checks;

procedure Core_Tests is
   Bytes : Buffer;
   Value : Long;
   Valid : Boolean;
   Last  : Natural;
   Into  : Str (1..64);
   Time  : Unix_Microseconds;
   begin
      -- buffers
      Append (Bytes, "abc");
      Append (Bytes, '-');
      Append_Integer (Bytes, -42);
      Append_Text (Bytes, Str_UTF8 (" " & E_ACUTE));
      Equal (Content (Bytes), "abc--42 " & E_ACUTE, "buffer appends");
      Consume (Bytes, 4);
      Equal (Content (Bytes), "-42 " & E_ACUTE, "buffer consume");
      Clear (Bytes);
      Append_Big_Endian (Bytes, Interfaces.Unsigned_32'(16#01020304#));
      Check (Content (Bytes) = (Char'Val (1), Char'Val (2), Char'Val (3), Char'Val (4)), "big endian");
      for Count in 1..10_000 loop
         Append (Bytes, "0123456789");
      end loop;
      Check (Bytes.Length = 100_004 and then not Bytes.Overflowed, "buffer growth");
      Free (Bytes);

      -- numbers
      Equal (Image (Long'(0)), "0", "image 0");
      Equal (Image (Long'First), "-9223372036854775808", "image min");
      Equal (Image (Long'Last), "9223372036854775807", "image max");
      Parse_Decimal ("-9223372036854775808", Value, Valid);
      Check (Valid and then Value = Long'First, "parse min");
      Parse_Decimal ("9223372036854775808", Value, Valid);
      Check (not Valid, "parse overflow");
      Parse_Decimal ("12a", Value, Valid);
      Check (not Valid, "parse junk");
      Parse_Decimal ("", Value, Valid);
      Check (not Valid, "parse empty");
      Parse_Decimal ("-", Value, Valid);
      Check (not Valid, "parse lone minus");
      Parse_Decimal ("007", Value, Valid);
      Check (Valid and then Value = 7, "parse leading zeros");

      -- UTF-8
      Check (Valid_Utf8 (""), "utf8 empty");
      Check (Valid_Utf8 ("h" & E_ACUTE & "llo " & EURO & G_CLEF), "utf8 valid");
      Check (not Valid_Utf8 ((Char'Val (16#C0#), Char'Val (16#80#))), "utf8 overlong");
      Check (not Valid_Utf8 ((Char'Val (16#ED#), Char'Val (16#A0#), Char'Val (16#80#))), "utf8 surrogate");
      Check (not Valid_Utf8 ((Char'Val (16#E2#), Char'Val (16#82#))), "utf8 cut short");
      Check (not Valid_Utf8 ((1 => Char'Val (16#FF#))), "utf8 bad lead");
      Check (not Valid_Utf8 ((Char'Val (16#F4#), Char'Val (16#90#), Char'Val (16#80#),
                      Char'Val (16#80#))), "utf8 past U+10FFFF");
      Check (To_Bytes (To_UTF8 ("abc")) = "abc", "to_utf8 round trip");
      Check (Str (From_Unicode ((16#E9#, 16#20AC#, 16#1D11E#))) = Str'(E_ACUTE & EURO & G_CLEF), "from_unicode");
      Check (Str (Encode_Latin_1 ((1 => Char'Val (16#E9#)))) = Str'(E_ACUTE), "latin-1 encode");
      Decode_Latin_1 (Str_UTF8 ("n" & E_ACUTE), Into, Last, Valid);
      Check (Valid and then Into (1..Last) = ('n', Char'Val (16#E9#)), "latin-1 decode");
      Decode_Latin_1 (Str_UTF8 (EURO), Into, Last, Valid);
      Check (not Valid, "latin-1 decode out of range");

      -- misc text
      Check (Equal_Case_Insensitive ("Content-Length", "content-length"), "case-insensitive equal");
      Check (not Equal_Case_Insensitive ("a", "ab"), "case-insensitive length");
      Percent_Decode ("a%20b+c%2F", Into, Last, Valid, Plus_Is_Space => True);
      Check (Valid and then Into (1..Last) = "a b c/", "percent decode");
      Percent_Decode ("a%2", Into, Last, Valid);
      Check (not Valid, "percent decode cut short");
      Percent_Decode ("%zz", Into, Last, Valid);
      Check (not Valid, "percent decode bad hex");
      declare
         QUERY : constant Str := "a=1&bb=two&c&d=";
      begin
         Equal (Slice (QUERY, Query_Value (QUERY, "a")), "1", "query first");
         Equal (Slice (QUERY, Query_Value (QUERY, "bb")), "two", "query middle");
         Equal (Slice (QUERY, Query_Value (QUERY, "d")), "", "query empty value");
         Equal (Slice (QUERY, Query_Value (QUERY, "zz")), "", "query absent");
         Check (Query_Value (QUERY, "c").First = 12, "query flag present");
         Check (Query_Value (QUERY, "b") = EMPTY, "query prefix is not a match");
      end;

      -- lines
      declare
         function Lines (Text : Str) return Str is
            Cursor : Positive := Text'First;
            Result : Str_Unbound;
            begin
               while Cursor <= Text'Last loop
                  Append (Result, "[" & Slice (Text, Next_Line (Text, Cursor)) & "]");
               end loop;
               return To_Str (Result);
            end;
         PADDED : constant Str := "xx" & LF & "a" & LF & "b";
         Past   : Positive     := 4;
      begin
         Equal (Lines (""), "", "lines: none");
         Equal (Lines ("a"), "[a]", "lines: one without a break");
         Equal (Lines ("a" & LF & "b" & LF), "[a][b]", "lines: a final break starts no line");
         Equal (Lines (LF & LF & "a" & LF & LF), "[][][a][]", "lines: empty ones kept");
         Equal (Lines ("a" & CR & LF & CR & LF & "b" & CR), "[a][][b" & CR & "]", "lines: CRLF, and a lone CR kept");
         Equal (Lines (PADDED (4..PADDED'Last)), "[a][b]", "lines: of a slice");
         Check (Next_Line ("abc", Past) = EMPTY and then Past = 4, "lines: past the end");
      end;

      -- trimming, and "&" with conditional operands
      declare
         NAME  : constant Str         := "x";
         ITEM  : constant Str_Unbound := To_Str_Unbound ("v");
         BLANK : constant Boolean     := Bytes.Length = 0;
      begin
         Check (Trim (Str_UTF8'("  a b "), Both) = Str_UTF8'("a b"), "trim Str_UTF8");
         Check (Trim (Str_UTF8'("   "), Both)'Length = 0, "trim Str_UTF8 to nothing");
         Equal (To_Str (ITEM & (if BLANK then "yes" else "")), "vyes", "Str_Unbound & a conditional");
         Equal (To_Str (NAME & ITEM & (if BLANK then "" else "no") & NAME), "xvx", "a conditional in the middle");
         Equal (To_Str (ITEM & '!'), "v!", "Str_Unbound & Char");
         Equal (To_Str (To_Str_Unbound ("a" & Str'(if BLANK then "" else "no") & "b")), "ab", "a qualified conditional");
      end;

      -- times
      Equal (Rfc3339 (0), "1970-01-01T00:00:00.000Z", "rfc3339 epoch");
      Equal (Rfc3339 (1_743_508_800_123_456), "2025-04-01T12:00:00.123Z", "rfc3339 2025");
      Equal (Rfc3339 (-1), "1969-12-31T23:59:59.999Z", "rfc3339 before epoch");
      Equal (Rfc3339 (951_782_400_000_000), "2000-02-29T00:00:00.000Z", "rfc3339 leap day");
      Equal (Http_Date (784_111_777), "Sun, 06 Nov 1994 08:49:37 GMT", "http date");
      Equal (Http_Date (0), "Thu, 01 Jan 1970 00:00:00 GMT", "http date epoch");
      Parse_Rfc3339 ("2025-04-01T12:00:00.123Z", Time, Valid);
      Check (Valid and then Time = 1_743_508_800_123_000, "parse rfc3339");
      Parse_Rfc3339 ("2025-04-01T14:00:00+02:00", Time, Valid);
      Check (Valid and then Time = 1_743_508_800_000_000, "parse rfc3339 offset");
      Parse_Rfc3339 ("2025-02-30T00:00:00Z", Time, Valid);
      Check (not Valid, "parse rfc3339 bad day");
      Parse_Rfc3339 ("2025-04-01T12:00:00", Time, Valid);
      Check (not Valid, "parse rfc3339 no zone");
      Check (To_Seconds (-1) = -1 and then To_Seconds (1_999_999) = 1, "to_seconds floors");

      -- base64
      Equal (Base64_Encode ("foobar"), "Zm9vYmFy", "base64 encode");
      Equal (Base64_Encode ("fo"), "Zm8=", "base64 pad");
      Equal (Base64_Encode ("fo", Base64_Url_Safe), "Zm8", "base64url no pad");
      Base64_Decode ("Zm9vYg==", Into, Last, Valid);
      Check (Valid and then Into (1..Last) = "foob", "base64 decode");
      Base64_Decode ("Zm9v!A==", Into, Last, Valid);
      Check (not Valid, "base64 decode bad character");

      -- gzip: every output read back by zlib
      Sparrow.Http.Compression_Checks.Run;

      Finish ("core");
   end;
