with Unchecked_Conversion;
with System;
with Unchecked_Deallocation;
with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Client;
with Sparrow.Encoding;
with Sparrow.Http.Log;
with Sparrow.Http.Spans; use Sparrow.Http.Spans;
with Sparrow.IO.Process;
with Sparrow.Json.Builders; use Sparrow.Json.Builders;
with Sparrow.Logs;
with Sparrow.Metrics;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Open_Telemetry is

   Exported : constant Metrics.Counter :=
     Metrics.New_Counter ("sparrow_open_telemetry_spans_exported_total", "Spans the collector accepted.");
   Dropped_Full : constant Metrics.Counter :=
     Metrics.New_Counter ("sparrow_open_telemetry_spans_dropped_total", "Spans not exported, by reason.",
                          Metrics.Label ("reason", "queue_full"));
   Dropped_Failed : constant Metrics.Counter :=
     Metrics.New_Counter ("sparrow_open_telemetry_spans_dropped_total", "Spans not exported, by reason.",
                          Metrics.Label ("reason", "send_failed"));

   --  What Start was given; read by the sender task, written only while none runs.
   Service_Name : Str_Unbound;
   Url          : Str_Unbound;
   Header_Lines : Str_Unbound;

   type Span_Array is array (Positive range <>) of Finished_Span;
   type Span_Array_Access is access Span_Array;
   procedure Free is new Unchecked_Deallocation (Span_Array, Span_Array_Access);

   ---------------------------------------------------------------------------------------------------------------
   --  the queue between the tasks that finish spans and the sender

   protected Queue is
      procedure Open (Limit : Positive; Batch : Positive);
      procedure Push (Item : Finished_Span; Accepted : in out Boolean);
      procedure Take (Into : in out Span_Array; Taken : in out Natural);   --  the oldest, up to Into'Length
      entry Wait_Work;                                               --  a batch is full, or a flush or close
      procedure Want_Flush;
      procedure Done_Sending;                                        --  ends a flush once nothing is left
      entry Wait_Flushed;
      procedure Close;
      procedure Sender_Ended;
      function Finished return Boolean;                              --  closed and empty
   private
      Ring          : Span_Array_Access;
      Head          : Positive := 1;
      Count         : Natural := 0;
      Batch_Length  : Positive := 1;
      Closing       : Boolean := False;
      Flush_Wanted  : Boolean := False;
      Sender_Gone   : Boolean := True;
   end Queue;

   protected body Queue is

      procedure Open (Limit : Positive; Batch : Positive) is begin
         Free (Ring);
         Ring         := new Span_Array (1 .. Limit);
         Head         := 1;
         Count        := 0;
         Batch_Length := Batch;
         Closing      := False;
         Flush_Wanted := False;
         Sender_Gone  := False;
      end Open;

      procedure Push (Item : Finished_Span; Accepted : in out Boolean) is begin
         Accepted := Ring /= null and then not Closing and then Count < Ring'Length;
         if Accepted then
            Ring ((Head - 1 + Count) mod Ring'Length + 1) := Item;
            Count := Count + 1;
         end if;
      end Push;

      procedure Take (Into : in out Span_Array; Taken : in out Natural) is begin
         Taken := Natural'Min (Into'Length, Count);
         for Offset in 0 .. Taken - 1 loop
            Into (Into'First + Offset) := Ring (Head);
            Head := Head mod Ring'Length + 1;
         end loop;
         Count := Count - Taken;
      end Take;

      entry Wait_Work when Count >= Batch_Length or else Closing or else Flush_Wanted is begin
         null;
      end Wait_Work;

      procedure Want_Flush is begin
         Flush_Wanted := not Sender_Gone;
      end Want_Flush;

      procedure Done_Sending is begin
         if Count = 0 then
            Flush_Wanted := False;
         end if;
      end Done_Sending;

      entry Wait_Flushed when not Flush_Wanted is begin
         null;
      end Wait_Flushed;

      procedure Close is begin
         Closing := True;
      end Close;

      procedure Sender_Ended is begin
         Sender_Gone  := True;
         Flush_Wanted := False;
         Count        := 0;
         Free (Ring);
      end Sender_Ended;

      function Finished return Boolean is (Closing and then Count = 0);

   end Queue;

   procedure Enqueue (Item : Finished_Span) is
      Accepted : Boolean;
   begin
      Queue.Push (Item, Accepted);
      if not Accepted then
         Metrics.Add (Dropped_Full);
      end if;
   end Enqueue;

   ---------------------------------------------------------------------------------------------------------------
   --  OTLP/JSON (opentelemetry-proto, trace/v1): ids in hex, times and integers as decimal strings

   function Image (Value : Long) return Str is
      Text : constant Str := ' ' & Image (Long (Value));
   begin
      return Text (Text'First + 1 .. Text'Last);
   end Image;

   procedure Attribute (Json : in out Builder; Name : Str; Text : Str) is begin
      Begin_Object (Json);
      Member (Json, "key", Str_UTF8 (Name));
      Key (Json, "value");
      Begin_Object (Json);
      Member (Json, "stringValue", Str_UTF8 (Text));
      End_Object (Json);
      End_Object (Json);
   end Attribute;

   procedure Attribute (Json : in out Builder; Name : Str; Number : Long) is begin
      Begin_Object (Json);
      Member (Json, "key", Str_UTF8 (Name));
      Key (Json, "value");
      Begin_Object (Json);
      Member (Json, "intValue", Str_UTF8 (Image (Number)));
      End_Object (Json);
      End_Object (Json);
   end Attribute;

   procedure Write_Span (Json : in out Builder; Item : Finished_Span) is
      Parent : constant Str := Http.Log.Parent_Id (Item.Trace);
   begin
      Begin_Object (Json);
      Member (Json, "traceId", Str_UTF8 (Http.Log.Trace_Id (Item.Trace)));
      Member (Json, "spanId", Str_UTF8 (Http.Log.Span_Id (Item.Trace)));
      if Parent /= (Parent'Range => '0') then
         Member (Json, "parentSpanId", Str_UTF8 (Parent));
      end if;
      Member (Json, "name", Str_UTF8 (Item.Name (1 .. Item.Name_Length)));
      Member (Json, "kind", Long (if Item.Kind = Server then 2 else 1));   --  SERVER, INTERNAL
      Member (Json, "startTimeUnixNano", Str_UTF8 (Image (Long (Item.Started))));
      Member (Json, "endTimeUnixNano", Str_UTF8 (Image (Long (Item.Ended))));
      Key (Json, "attributes");
      Begin_Array (Json);
      if Item.Kind = Server then
         Attribute (Json, "http.request.method", To_Str (Http.Method'Image (Item.Verb)));
         if Item.Route_Length > 0 then
            Attribute (Json, "http.route", Item.Route (1 .. Item.Route_Length));
         end if;
         Attribute (Json, "url.path", Item.Path (1 .. Item.Path_Length));
         Attribute (Json, "http.response.status_code", Long (Item.Status));
      end if;
      End_Array (Json);
      if Item.Failed then
         Key (Json, "status");
         Begin_Object (Json);
         Member (Json, "code", Long'(2));   --  STATUS_CODE_ERROR
         End_Object (Json);
      end if;
      End_Object (Json);
   end Write_Span;

   type Ptr_Buffer is access all Buffer;
   function To_Buffer is new Unchecked_Conversion (System.Address, Ptr_Buffer);

   procedure Write_Request (Into : in out Buffer; Items : Span_Array) is
      Json : Builder (To_Buffer (Into'Address));
   begin
      Begin_Object (Json);
      Key (Json, "resourceSpans");
      Begin_Array (Json);
      Begin_Object (Json);
      Key (Json, "resource");
      Begin_Object (Json);
      Key (Json, "attributes");
      Begin_Array (Json);
      Attribute (Json, "service.name", To_Str (Service_Name));
      Attribute (Json, "telemetry.sdk.name", "sparrow");
      Attribute (Json, "telemetry.sdk.language", "ada");
      End_Array (Json);
      End_Object (Json);
      Key (Json, "scopeSpans");
      Begin_Array (Json);
      Begin_Object (Json);
      Key (Json, "scope");
      Begin_Object (Json);
      Member (Json, "name", "sparrow");
      End_Object (Json);
      Key (Json, "spans");
      Begin_Array (Json);
      for Item of Items loop
         Write_Span (Json, Item);
      end loop;
      End_Array (Json);
      End_Object (Json);
      End_Array (Json);
      End_Object (Json);
      End_Array (Json);
      End_Object (Json);
   end Write_Request;

   ---------------------------------------------------------------------------------------------------------------
   --  the sender

   Failing : Boolean := False;   --  the last batch failed (one warning per run of failures); the sender's own

   procedure Send (Items : Span_Array) is
      Text    : aliased Buffer;
      Answer  : Client.Response;
      Problem : Str_Unbound;
   begin
      Write_Request (Text, Items);
      begin
         Client.Post (To_Str (Url), Content (Text), Answer, Headers => To_Str (Header_Lines));
         if Client.Status (Answer) not in 200 .. 299 then
            Problem := To_Str_Unbound ("the collector answered " & Image (Client.Status (Answer)));
         end if;
      exception
         when Occurrence : others =>
            Problem := To_Str_Unbound (To_Str (Exception_Message (Occurrence)));
      end;
      Free (Text);

      if Length (Problem) = 0 then
         Metrics.Add (Exported, Items'Length);
         if Failing then
            Logs.Info ("trace export works again", Logs.Field ("endpoint", To_Str (Url)));
            Failing := False;
         end if;
      else
         Metrics.Add (Dropped_Failed, Items'Length);
         if not Failing then
            Logs.Warning ("trace export failed; spans are dropped until it works",
                          Logs.Field ("endpoint", To_Str (Url)), Logs.Field ("error", To_Str (Problem)));
            Failing := True;
         end if;
      end if;
   end Send;

   Batch_Length : Positive := 512;

   task type Sender;

   task body Sender is
      Batch : Span_Array_Access := new Span_Array (1 .. Batch_Length);
      Count : Natural;
   begin
      Failing := False;
      loop
         select
            Queue.Wait_Work;
         or
            delay 1.0;
         end select;
         loop
            Queue.Take (Batch.all, Count);
            exit when Count = 0;
            Send (Batch (1 .. Count));
         end loop;
         Queue.Done_Sending;
         exit when Queue.Finished;
      end loop;
      Free (Batch);
      Queue.Sender_Ended;
   exception
      when Occurrence : others =>
         Logs.Error ("trace export stopped", Logs.Field ("error", To_Str (Exception_Information (Occurrence))));
         Free (Batch);
         Queue.Sender_Ended;
   end Sender;

   type Sender_Access is access Sender;
   procedure Free is new Unchecked_Deallocation (Sender, Sender_Access);

   Running : Sender_Access;

   ---------------------------------------------------------------------------------------------------------------

   procedure Start
     (Service      : Str;
      Endpoint     : Str := Default_Endpoint;
      Sample_Ratio : Long_Float := 1.0;
      Headers      : Str := "";
      Queue_Limit  : Positive := 4096;
      Batch_Size   : Positive := 512)
   is begin
      Stop;
      Service_Name := To_Str_Unbound (Service);
      Url          := To_Str_Unbound (Endpoint);
      Header_Lines := To_Str_Unbound (Headers);
      Batch_Length := Batch_Size;
      Queue.Open (Queue_Limit, Batch_Size);
      Running := new Sender;
      Http.Spans.Set_Exporter (Enqueue'Access, Sample_Ratio);
   end Start;

   function Header_Lines_Of (Setting : Str) return Str is
      Result : Str_Unbound;
      First  : Positive := Setting'First;
   begin
      while First <= Setting'Last loop
         declare
            Comma : constant Natural := Index (Setting (First .. Setting'Last), ",");
            Last  : constant Natural := (if Comma = 0 then Setting'Last else Comma - 1);
            Pair  : Str renames Setting (First .. Last);
            Equal : constant Natural := Index (Pair, "=");
         begin
            if Equal > 0 then
               declare
                  use Strings;
                  Name    : constant Str := Trim (Pair (Pair'First .. Equal - 1), Both);
                  Encoded : constant Str := Trim (Pair (Equal + 1 .. Pair'Last), Both);
                  Value   : Str (1 .. Encoded'Length + 1);
                  Final   : Natural;
                  Valid   : Boolean;
               begin
                  Encoding.Percent_Decode (Encoded, Value, Final, Valid);
                  if Valid and then Name'Length > 0 then
                     if Length (Result) > 0 then
                        Append (Result, LF);
                     end if;
                     Append (Result, Name & ": " & Value (1 .. Final));
                  end if;
               end;
            end if;
            First := Last + 2;
         end;
      end loop;
      return To_Str (Result);
   end Header_Lines_Of;

   procedure Start_From_Environment (Default_Service : Str; Started : in out Boolean) is
      Traces_Endpoint : constant Str := IO.Process.Environment ("OTEL_EXPORTER_OTLP_TRACES_ENDPOINT");
      Base_Endpoint   : constant Str := IO.Process.Environment ("OTEL_EXPORTER_OTLP_ENDPOINT");
      Service         : constant Str := IO.Process.Environment ("OTEL_SERVICE_NAME");
      Ratio_Text      : constant Str := IO.Process.Environment ("OTEL_TRACES_SAMPLER_ARG");
      Ratio           : Long_Float := 1.0;

      function Without_Slash (Text : Str) return Str is
        (if Text'Length > 0 and then Text (Text'Last) = '/' then Str'(Text (Text'First .. Text'Last - 1)) else Text);
   begin
      Started := Traces_Endpoint'Length > 0 or else Base_Endpoint'Length > 0;
      if not Started then
         return;
      end if;
      if Ratio_Text'Length > 0 then
         begin
            Ratio := Long_Float'Max (0.0, Long_Float'Min (1.0, Long_Float'Value (To_String (Ratio_Text))));
         exception
            when Constraint_Error =>
               Logs.Warning ("OTEL_TRACES_SAMPLER_ARG is not a number; sampling every trace");
         end;
      end if;
      Start (Service      => (if Service'Length > 0 then Service else Default_Service),
             Endpoint     => (if Traces_Endpoint'Length > 0 then Traces_Endpoint
                              else Without_Slash (Base_Endpoint) & "/v1/traces"),
             Sample_Ratio => Ratio,
             Headers      => Header_Lines_Of (IO.Process.Environment ("OTEL_EXPORTER_OTLP_HEADERS")));
   end Start_From_Environment;

   procedure Flush is begin
      if Running /= null then
         Queue.Want_Flush;
         Queue.Wait_Flushed;
      end if;
   end Flush;

   procedure Stop is begin
      if Running = null then
         return;
      end if;
      Http.Spans.Set_Exporter (null, 0.0);
      Queue.Close;
      while not Running'Terminated loop
         delay 0.01;
      end loop;
      Free (Running);
   end Stop;

   function Is_Running return Boolean is (Running /= null);

end Sparrow.Open_Telemetry;
