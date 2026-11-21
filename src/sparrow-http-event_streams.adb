with Sparrow.Buffers;  use Sparrow.Buffers;
with Sparrow.Encoding;
with Sparrow.Strings;  use Sparrow.Strings;

package body Sparrow.Http.Event_Streams is

  procedure Begin_Events (Response : in out Responses.Response; Retry : Natural := 0) is
    begin
      Responses.Begin_Stream (Response, "text/event-stream; charset=utf-8");
      Responses.Set_Header   (Response, "Cache-Control",     "no-store");
      Responses.Set_Header   (Response, "X-Accel-Buffering", "no");
      Response.Heartbeat := True;
      if Retry > 0 then Append (Response.Content, "retry: " & Encoding.Decimal_Image (Long (Retry)) & LF & LF); end if;
    end;

  function Single_Line (Text : Str) return Str is
    Result : Str (1..Text'Length);
    Last   : Natural := 0;
    begin
      for Symbol of Text loop
        if Symbol not in LF | CR then
          Last          := Last + 1;
          Result (Last) := Symbol;
        end if;
      end loop;
      return Result (1..Last);
    end;

  function Field (Name, Value : Str) return Str is
    (if Value'Length = 0 then "" else Name & ": " & Single_Line (Value) & LF);

  function Event (Data : Str_UTF8; Name : Str := ""; Id : Str := "") return Str_UTF8 is
    Into  : Buffer;
    Start : Positive := Data'First;
    begin
      Append (Into, Field ("event", Name) & Field ("id", Id));
      for I in Data'Range loop
        if Data (I) in LF | CR then
          if not (Data (I) = LF and then I > Data'First and then Data (I - 1) = CR) then
            Append (Into, "data: " & Str (Data (Start..I - 1)) & LF);
          end if;
          Start := I + 1;
        end if;
      end loop;
      Append (Into, "data: " & Str (Data (Start..Data'Last)) & LF & LF);
      return Result : constant Str_UTF8 := Str_UTF8 (Content (Into)) do Free (Into); end return;
    end;

  procedure Send (Target : Connection_Id; Data : Str_UTF8; Name : Str := ""; Id : Str := "") is
    begin Streams.Send (Target, Event (Data, Name, Id)); end;

  procedure Send (Audience : in out Streams.Group; Data : Str_UTF8; Name : Str := ""; Id : Str := "") is
    begin Streams.Send (Audience, Event (Data, Name, Id)); end;

end;
