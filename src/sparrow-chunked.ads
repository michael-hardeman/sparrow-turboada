with Sparrow.Encoding; use Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package Sparrow.Chunked is

  LARGEST_BODY : constant := 2 ** 62 - 16;

  subtype Body_Size is Long range 0..2 ** 62;

  type Decoder_State is
    (Size_Start, Size, Extension, Size_End, Data, Data_End, Data_End_Line, Trailer_Start, Trailer, Trailer_Line_End,
     Final_Line_End, Done, Failed);

  type Decoder is record
      State         : Decoder_State := Size_Start;
      Remaining     : Body_Size     := 0;
      Decoded       : Body_Size     := 0;
      Framing       : Natural       := 0;
      Body_Limit    : Body_Size     := 0;
      Framing_Limit : Natural       := 0;
      Too_Large     : Boolean       := False;
    end record;

  function New_Decoder (Max_Body_Length : Body_Size; Max_Framing : Natural) return Decoder is
    ((Body_Limit => Max_Body_Length, Framing_Limit => Max_Framing, others => <>));

  function Valid (This : Decoder) return Boolean is
    (This.Body_Limit <= LARGEST_BODY
       and then This.Decoded <= This.Body_Limit
       and then This.Framing <= This.Framing_Limit
       and then (if This.State in Extension | Size_End | Data then This.Remaining <= This.Body_Limit - This.Decoded)
       and then (if This.State = Data then This.Remaining > 0)
       and then (if This.State = Size then This.Remaining <= This.Body_Limit + 15));

  procedure Decode (This : in out Decoder; Received : Str; Consumed : in out Natural; Content : in out Span);

end;
