with Sparrow.Chunked;
with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Client_Wire is

  MAX_HOST_LENGTH : constant := 255;
  MAX_HEADERS     : constant := 100;

  type Port_Number   is range 0..65_535;
  type Header_Count  is range 0..MAX_HEADERS;
  type Parse_Outcome is (Complete, Incomplete, Invalid);
  type Body_Framing  is (No_Body, Sized, Chunks, Until_Close);

  subtype Header_Index is Header_Count range 1..MAX_HEADERS;
  subtype Body_Size    is Chunked.Body_Size;
  subtype Status_Code  is Natural range 100..999;

  ----------
  -- URLs --
  ----------

  type Url_Parts (Valid : Boolean := False) is record
      case Valid is
        when True =>
          Secure    : Boolean;
          Host      : Span;
          Bracketed : Boolean;
          Port      : Port_Number;
          Target    : Span;
        when False =>
          null;
      end case;
    end record;

  function Consistent (Parts : Url_Parts; Url : Str) return Boolean is
    (not Parts.Valid
       or else (Length (Parts.Host) in 1..MAX_HOST_LENGTH and then Within (Parts.Host, Url) and then Within (Parts.Target, Url)));

  function Split_Url (Url : Str) return Url_Parts;

  -----------
  -- Heads --
  -----------

  type Header is record
      Name  : Span;
      Value : Span;
    end record;

  type Header_List is array (Header_Index) of Header;

  type Response_Head (Outcome : Parse_Outcome := Incomplete) is record
      case Outcome is
        when Complete =>
          Status        : Status_Code;
          Minor_Version : Natural range 0..1;
          Headers       : Header_List;
          Header_Total  : Header_Count;
          Head_Length   : Positive;
          Framing       : Body_Framing;
          Body_Length   : Body_Size;
        when Incomplete | Invalid =>
          null;
      end case;
    end record;

  function Consistent (Head : Response_Head; Answer : Str) return Boolean is
    (Head.Outcome /= Complete
       or else (Head.Head_Length <= Answer'Length
                  and then (for all I in 1..Head.Header_Total =>
                              Within (Head.Headers (I).Name, Answer) and then Within (Head.Headers (I).Value, Answer))));

  function Parse_Head   (Answer : Str; Asked_Head : Boolean; Max_Head_Length : Positive) return Response_Head;
  function Header_Value (Answer : Str; Head : Response_Head; Name : Str)                  return Span;

end;
