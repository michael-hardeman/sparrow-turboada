with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Encoding;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Http.Event_Streams is

   procedure Begin_Events (Response : in out Responses.Response; Retry : Natural := 0) is begin
      Responses.Begin_Stream (Response, "text/event-stream; charset=utf-8");
      Responses.Set_Header (Response, "Cache-Control", "no-store");
      Responses.Set_Header (Response, "X-Accel-Buffering", "no");   --  nginx: pass events on as they come
      Response.Heartbeat := True;
      if Retry > 0 then
         Append (Response.Content,
                 "retry: " & Encoding.Decimal_Image (Long (Retry)) & LF & LF);
      end if;
   end Begin_Events;

   function Single_Line (Text : Str) return Str is
      Result : Str (1 .. Text'Length);
      Last   : Natural := 0;
   begin
      for Symbol of Text loop
         if Symbol not in LF | CR then
            Last := Last + 1;
            Result (Last) := Symbol;
         end if;
      end loop;
      return Result (1 .. Last);
   end Single_Line;

   function Event (Data : Str_UTF8; Name : Str := ""; Id : Str := "") return Str_UTF8 is
      Into  : Buffer;
      Start : Positive := Data'First;
   begin
      if Name'Length > 0 then
         Append (Into, "event: " & Single_Line (Name) & LF);
      end if;
      if Id'Length > 0 then
         Append (Into, "id: " & Single_Line (Id) & LF);
      end if;
      --  One data line per line of Data (CR LF, CR and LF all end one).
      for Index in Data'Range loop
         if Data (Index) in LF | CR then
            if not (Data (Index) = LF and then Index > Data'First and then Data (Index - 1) = CR) then
               Append (Into, "data: " & Str (Data (Start .. Index - 1)) & LF);
            end if;
            Start := Index + 1;
         end if;
      end loop;
      Append (Into, "data: " & Str (Data (Start .. Data'Last)) & LF & LF);
      return Result : constant Str_UTF8 := Str_UTF8 (Content (Into)) do
         Free (Into);
      end return;
   end Event;

   procedure Send (Target : Connection_Id; Data : Str_UTF8; Name : Str := ""; Id : Str := "") is begin
      Streams.Send (Target, Event (Data, Name, Id));
   end Send;

   procedure Send (Audience : in out Streams.Group; Data : Str_UTF8; Name : Str := ""; Id : Str := "") is
   begin
      Streams.Send (Audience, Event (Data, Name, Id));
   end Send;

end Sparrow.Http.Event_Streams;
