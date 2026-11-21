with Sparrow.Chunked;
with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Http.Parser is

  MAX_HEADERS : constant := 64;

  type Header is record
      Name  : Span;
      Value : Span;
    end record;

  type    Header_Count is range 0..MAX_HEADERS;
  subtype Header_Index is Header_Count range 1..MAX_HEADERS;
  type    Header_List  is array (Header_Index) of Header;

  subtype Body_Size is Chunked.Body_Size;

  type Limits is record
      Max_Head_Length     : Positive  := 16_384;
      Max_Body_Length     : Natural   := 1_048_576;
      Max_Streamed_Length : Body_Size := 2 ** 34;
    end record;

  DEFAULT_LIMITS : constant Limits := (others => <>);

  type Parse_Outcome is (Complete, Incomplete, Invalid);

  type Request_Head (Outcome : Parse_Outcome := Incomplete) is record
      case Outcome is
        when Complete =>
          Verb         : Method;
          Verb_Text    : Span;
          Path         : Span;
          Query        : Span;
          Headers      : Header_List;
          Header_Total : Header_Count;
          Head_Length  : Positive;
          Body_Length  : Body_Size;
          Chunked      : Boolean;
          Keep_Alive   : Boolean;
        when Incomplete =>
          null;
        when Invalid =>
          Status : Status_Code;
      end case;
    end record;

  function Consistent (Head : Request_Head; Request : Str) return Boolean is
    (Head.Outcome /= Complete
       or else (Head.Head_Length <= Request'Length
                  and then Within (Head.Verb_Text, Request)
                  and then Within (Head.Path, Request)
                  and then Within (Head.Query, Request)
                  and then (for all I in 1..Head.Header_Total =>
                              Within (Head.Headers (I).Name, Request) and then Within (Head.Headers (I).Value, Request))));

  function Parse_Head   (Request : Str; Within_Limits : Limits := DEFAULT_LIMITS) return Request_Head;
  function Header_Value (Request : Str; Head : Request_Head; Name : Str)         return Span;

end;
