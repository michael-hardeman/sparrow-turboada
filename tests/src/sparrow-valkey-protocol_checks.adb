with Checks;

package body Sparrow.Valkey.Protocol_Checks is

   use Valkey_Protocol;

   CRLF : constant Str := (CR, LF);

   function Outcome_Of (Data : Str) return Scan_Outcome is (Scan (Data).Outcome);

   procedure Run is
      NESTED : constant Str :=
         Str'("*3") & CRLF & ":1" & CRLF & "*2" & CRLF & "$1" & CRLF & "x" & CRLF & "$-1" & CRLF & "+OK" & CRLF;
      BULK            : constant Str := Str'("$5") & CRLF & "a" & CRLF & "b\" & CRLF;
      Every_Cut_Waits : Boolean      := True;
      begin
         Checks.Check (Scan (Str'("+OK") & CRLF & "extra") = (Outcome => Complete, Length => 5), "a status reply and its length");
         Checks.Check (Scan (BULK) = (Outcome => Complete, Length => BULK'Length), "a bulk string may hold CR and LF");
         declare
            ITEM : constant Valkey_Protocol.Element := Element_At (BULK, 1);
         begin
            Checks.Check (ITEM.Kind = Bulk_Text and then Slice (BULK, ITEM.Text) = Str'("a") & CRLF & "b\",
               "the bulk string's text");
         end;
         Checks.Check (Scan (NESTED) = (Outcome => Complete, Length => NESTED'Length), "nested lists end where they end");
         for Cut in 0..NESTED'Length - 1 loop
            Every_Cut_Waits := Every_Cut_Waits and then Outcome_Of (NESTED (1..Cut)) = Waiting;
         end loop;
         Checks.Check (Every_Cut_Waits, "a reply cut anywhere is waited for");
         Checks.Check (Outcome_Of (Str'("*0") & CRLF) = Complete and then Outcome_Of (Str'("*-1") & CRLF) = Complete
            and then Outcome_Of (Str'("$0") & CRLF & CRLF) = Complete, "empty and nil lists, the empty string");
         Checks.Check (Outcome_Of (Str'("?") & CRLF) = Refused and then Outcome_Of (Str'(":12a") & CRLF) = Refused
            and then Outcome_Of (Str'("$-2") & CRLF) = Refused and then Outcome_Of (Str'("$1") & CRLF & "ab" & CRLF) = Refused
            and then Outcome_Of (Str'(":") & CRLF) = Refused and then Outcome_Of (Str'(":1234567890123456789") & CRLF) = Refused,
            "malformed replies are refused");
         Checks.Check (Outcome_Of (Str'("*1000001") & CRLF) = Refused and then Outcome_Of (Str'("$536870913") & CRLF) = Refused,
            "lists and strings past the limits are refused");
         Checks.Check (Outcome_Of (Str'("*1000000") & CRLF & "*1000000" & CRLF) = Refused,
            "nested lists together past the limit are refused");
         Checks.Check (Outcome_Of (Str'("$536870912") & CRLF) = Waiting, "a large string is waited for, not read early");
         Checks.Check (Header (3) = Str'("*3") & CRLF, "a command's header");
         declare
            Command : Buffer;
         begin
            Append_Argument (Command, "GET");
            Append_Argument (Command, "");
            Checks.Check (Content (Command) = Str'("$3") & CRLF & "GET" & CRLF & "$0" & CRLF & CRLF, "arguments as bulk strings");
            Free (Command);
         end;
      end;

end;
