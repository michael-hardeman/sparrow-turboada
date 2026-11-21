with Sparrow.Buffers;  use Sparrow.Buffers;
with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Valkey_Protocol is

  MAX_ELEMENTS    : constant := 1_000_000;
  MAX_BULK_LENGTH : constant := 512 * 1_048_576;

  --------------
  -- Elements --
  --------------

  type Element_Kind is (Simple_Text, Error_Text, Whole_Number, Bulk_Text, Nil, List, Incomplete, Malformed);

  type Element is record
      Kind   : Element_Kind := Incomplete;
      Text   : Span;
      Number : Long         := 0;
      Next   : Positive     := 1;
    end record;

  function Element_At (Data : Str; Position : Positive) return Element;

  ----------
  -- Scan --
  ----------

  type Scan_Outcome is (Complete, Waiting, Refused);

  type Scan_Result (Outcome : Scan_Outcome := Waiting) is record
      case Outcome is
        when Complete => Length : Positive;
        when others   => null;
      end case;
    end record;

  function Scan (Data : Str) return Scan_Result;

  --------------
  -- Commands --
  --------------

  function  Header          (Count : Positive) return Str;
  procedure Append_Argument (To : in out Buffer; Argument : Str);

end;
