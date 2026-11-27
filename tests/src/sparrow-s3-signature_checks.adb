with Checks; use Checks;

package body Sparrow.S3.Signature_Checks is

   use Signatures;

   -- From AWS's Signature V4 documentation for S3 ("Examples of the complete Version 4 signing process").
   EXAMPLE_SECRET : constant Str := "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY";
   EMPTY_HASH     : constant Str := "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855";

   procedure Run is
      HEADERS   : constant Str :=
         Str'("Host: examplebucket.s3.amazonaws.com") & LF & "Range: bytes=0-9" & LF
         & "x-amz-content-sha256:" & EMPTY_HASH & LF & "x-amz-date:20130524T000000Z";
      CANONICAL : constant Str := Canonical_Request ("GET", "/test.txt", "", HEADERS, EMPTY_HASH);
      begin
         Equal (Amz_Date (1_369_353_600), "20130524T000000Z", "the date of a signature");
         Equal (Payload_Hash (""), EMPTY_HASH, "the hash of no payload");
         Equal (CANONICAL,
            Str'("GET") & LF & "/test.txt" & LF & LF & "host:examplebucket.s3.amazonaws.com" & LF & "range:bytes=0-9" & LF
            & "x-amz-content-sha256:" & EMPTY_HASH & LF & "x-amz-date:20130524T000000Z" & LF & LF
            & "host;range;x-amz-content-sha256;x-amz-date" & LF & EMPTY_HASH,
            "AWS's example: the canonical request");
         Equal (Signature (EXAMPLE_SECRET, "us-east-1", "s3", "20130524T000000Z", CANONICAL),
            "f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41", "AWS's example: GET object");
         Equal (Signature
               (EXAMPLE_SECRET, "us-east-1", "s3", "20130524T000000Z",
                Canonical_Request
                 ("GET", "/test.txt",
                  Str'("X-Amz-SignedHeaders=host&X-Amz-Expires=86400&X-Amz-Date=20130524T000000Z")
                  & "&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20130524%2Fus-east-1%2Fs3%2Faws4_request"
                  & "&X-Amz-Algorithm=AWS4-HMAC-SHA256",
                  "host:examplebucket.s3.amazonaws.com", "UNSIGNED-PAYLOAD")),
              "aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404",
              "AWS's example: a presigned URL (query in any order)");
         Equal (Uri_Encode (Str'("a b/" & U_UMLAUT & "~*")) & " " & Uri_Encode ("a b/c", Keep_Slash => True),
                "a%20b%2F%C3%BC~%2A a%20b/c", "URI encoding");
         begin
            Checks.Check (Exists (Bucket_At ("ftp://x", "us-east-1", "bucket", "a", "b"), "k"), "a bad endpoint is refused");
         exception
            when Constraint_Error =>
               Checks.Check (True, "a bad endpoint is refused");
         end;
      end;

end;
