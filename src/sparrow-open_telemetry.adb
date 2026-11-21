with System;
with Unchecked_Conversion;
with Unchecked_Deallocation;
with Sparrow.Buffers;       use Sparrow.Buffers;
with Sparrow.Client;
with Sparrow.Encoding;
with Sparrow.Http.Log;
with Sparrow.Http.Spans;    use Sparrow.Http.Spans;
with Sparrow.IO.Process;
with Sparrow.Json.Builders; use Sparrow.Json.Builders;
with Sparrow.Logs;
with Sparrow.Metrics;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.Open_Telemetry is

  DROPPED_HELP : constant Str := "Spans not exported, by reason.";
  DROPPED_NAME : constant Str := "sparrow_open_telemetry_spans_dropped_total";
  SERVER_KIND  : constant     := 2;
  INTERNAL     : constant     := 1;
  STATUS_ERROR : constant     := 2;

  EXPORTED       : constant Metrics.Counter :=
    Metrics.New_Counter ("sparrow_open_telemetry_spans_exported_total", "Spans the collector accepted.");
  DROPPED_FULL   : constant Metrics.Counter :=
    Metrics.New_Counter (DROPPED_NAME, DROPPED_HELP, Metrics.Label ("reason", "queue_full"));
  DROPPED_FAILED : constant Metrics.Counter :=
    Metrics.New_Counter (DROPPED_NAME, DROPPED_HELP, Metrics.Label ("reason", "send_failed"));

  type Span_Array        is array (Positive range <>) of Finished_Span;
  type Span_Array_Access is access Span_Array;
  type Ptr_Buffer        is access all Buffer;

  procedure Free      is new Unchecked_Deallocation (Span_Array, Span_Array_Access);
  function  To_Buffer is new Unchecked_Conversion (System.Address, Ptr_Buffer);

  Service_Name : Str_Unbound;
  Url          : Str_Unbound;
  Header_Lines : Str_Unbound;
  Batch_Length : Positive := 512;
  Failing      : Boolean  := False;

  -----------
  -- Queue --
  -----------

  protected Queue is
      procedure Open         (Limit : Positive; Batch : Positive);
      procedure Push         (Item : Finished_Span; Accepted : in out Boolean);
      procedure Take         (Into : in out Span_Array; Taken : in out Natural);
      procedure Want_Flush;
      procedure Done_Sending;
      procedure Close;
      procedure Sender_Ended;
      entry     Wait_Work;
      entry     Wait_Flushed;
      function  Finished return Boolean;
    private
      Ring         : Span_Array_Access;
      Head         : Positive := 1;
      Count        : Natural  := 0;
      Batch_Length : Positive := 1;
      Closing      : Boolean  := False;
      Flush_Wanted : Boolean  := False;
      Sender_Gone  : Boolean  := True;
    end;

  protected body Queue is

    procedure Open (Limit : Positive; Batch : Positive) is
      begin
        Free (Ring);
        Ring         := new Span_Array (1..Limit);
        Head         := 1;
        Count        := 0;
        Batch_Length := Batch;
        Closing      := False;
        Flush_Wanted := False;
        Sender_Gone  := False;
      end;

    procedure Push (Item : Finished_Span; Accepted : in out Boolean) is
      begin
        Accepted := Ring /= null and then not Closing and then Count < Ring'Length;
        if Accepted then
          Ring ((Head - 1 + Count) mod Ring'Length + 1) := Item;
          Count                                         := Count + 1;
        end if;
      end;

    procedure Take (Into : in out Span_Array; Taken : in out Natural) is
      begin
        Taken := Natural'Min (Into'Length, Count);
        for Offset in 0..Taken - 1 loop
          Into (Into'First + Offset) := Ring (Head);
          Head                       := Head mod Ring'Length + 1;
        end loop;
        Count := Count - Taken;
      end;

    procedure Want_Flush is
      begin
        Flush_Wanted := not Sender_Gone;
      end;

    procedure Done_Sending is
      begin
        if Count = 0 then Flush_Wanted := False; end if;
      end;

    procedure Close is
      begin
        Closing := True;
      end;

    procedure Sender_Ended is
      begin
        Sender_Gone  := True;
        Flush_Wanted := False;
        Count        := 0;
        Free (Ring);
      end;

    entry Wait_Work when Count >= Batch_Length or else Closing or else Flush_Wanted is
      begin
        null;
      end;

    entry Wait_Flushed when not Flush_Wanted is
      begin
        null;
      end;

    function Finished return Boolean is (Closing and then Count = 0);

  end;

  procedure Enqueue (Item : Finished_Span) is
    Accepted : Boolean;
    begin
      Queue.Push (Item, Accepted);
      if not Accepted then Metrics.Add (DROPPED_FULL); end if;
    end;

  ----------
  -- OTLP --
  ----------

  procedure Attribute (Json : in out Builder; Name : Str; Kind : Str_UTF8; Value : Str) is
    begin
      Begin_Object (Json);
      Member (Json, "key", Str_UTF8 (Name));
      Key (Json, "value");
      Begin_Object (Json);
      Member (Json, Kind, Str_UTF8 (Value));
      End_Object (Json);
      End_Object (Json);
    end;

  procedure Attribute (Json : in out Builder; Name : Str; Text : Str) is
    begin
      Attribute (Json, Name, "stringValue", Text);
    end;

  procedure Attribute (Json : in out Builder; Name : Str; Number : Long) is
    begin
      Attribute (Json, Name, "intValue", Image (Number));
    end;

  procedure Write_Span (Json : in out Builder; Item : Finished_Span) is
    PARENT : constant Str := Http.Log.Parent_Id (Item.Trace);
    begin
      Begin_Object (Json);
      Member (Json, "traceId", Str_UTF8 (Http.Log.Trace_Id (Item.Trace)));
      Member (Json, "spanId", Str_UTF8 (Http.Log.Span_Id (Item.Trace)));
      if PARENT /= (PARENT'Range => '0') then Member (Json, "parentSpanId", Str_UTF8 (PARENT)); end if;
      Member (Json, "name", Str_UTF8 (Item.Name (1..Item.Name_Length)));
      Member (Json, "kind", Long (if Item.Kind = Server then SERVER_KIND else INTERNAL));
      Member (Json, "startTimeUnixNano", Str_UTF8 (Image (Long (Item.Started))));
      Member (Json, "endTimeUnixNano", Str_UTF8 (Image (Long (Item.Ended))));
      Key (Json, "attributes");
      Begin_Array (Json);
      if Item.Kind = Server then
        Attribute (Json, "http.request.method", To_Str (Http.Method'Image (Item.Verb)));
        if Item.Route_Length > 0 then Attribute (Json, "http.route", Item.Route (1..Item.Route_Length)); end if;
        Attribute (Json, "url.path", Item.Path (1..Item.Path_Length));
        Attribute (Json, "http.response.status_code", Long (Item.Status));
      end if;
      End_Array (Json);
      if Item.Failed then
        Key (Json, "status");
        Begin_Object (Json);
        Member (Json, "code", Long'(STATUS_ERROR));
        End_Object (Json);
      end if;
      End_Object (Json);
    end;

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
                  for Item of Items loop Write_Span (Json, Item); end loop;
                End_Array (Json);
              End_Object (Json);
            End_Array (Json);
          End_Object (Json);
        End_Array (Json);
      End_Object (Json);
    end;

  ------------
  -- Sender --
  ------------

  procedure Send (Items : Span_Array) is
    Text    : aliased Buffer;
    Answer  : Client.Response;
    Problem : Str_Unbound;
    begin
      Write_Request (Text, Items);
      begin
        Client.Post (To_Str (Url), Content (Text), Answer, Headers => To_Str (Header_Lines));
        if Client.Status (Answer) not in 200..299 then
          Problem := To_Str_Unbound ("the collector answered " & Image (Client.Status (Answer)));
        end if;
      exception
        when Occurrence : others => Problem := To_Str_Unbound (To_Str (Exception_Message (Occurrence)));
      end;
      Free (Text);
      if Length (Problem) = 0 then
        Metrics.Add (EXPORTED, Items'Length);
        if Failing then
          Logs.Info ("trace export works again", Logs.Field ("endpoint", To_Str (Url)));
          Failing := False;
        end if;
      else
        Metrics.Add (DROPPED_FAILED, Items'Length);
        if not Failing then
          Logs.Warning ("trace export failed; spans are dropped until it works",
                        Logs.Field ("endpoint", To_Str (Url)), Logs.Field ("error", To_Str (Problem)));
          Failing := True;
        end if;
      end if;
    end;

  task type Sender;

  type Sender_Access is access Sender;

  procedure Free is new Unchecked_Deallocation (Sender, Sender_Access);

  Running : Sender_Access;

  task body Sender is
    Batch : Span_Array_Access := new Span_Array (1..Batch_Length);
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
          Send (Batch (1..Count));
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
    end;

  -------------
  -- Control --
  -------------

  procedure Start (Service      : Str;
                   Endpoint     : Str        := DEFAULT_ENDPOINT;
                   Sample_Ratio : Long_Float := 1.0;
                   Headers      : Str        := "";
                   Queue_Limit  : Positive   := 4096;
                   Batch_Size   : Positive   := 512) is
    begin
      Stop;
      Service_Name := To_Str_Unbound (Service);
      Url          := To_Str_Unbound (Endpoint);
      Header_Lines := To_Str_Unbound (Headers);
      Batch_Length := Batch_Size;
      Queue.Open (Queue_Limit, Batch_Size);
      Running := new Sender;
      Http.Spans.Set_Exporter (Enqueue'Access, Sample_Ratio);
    end;

  function Header_Lines_Of (Setting : Str) return Str is
    Result : Str_Unbound;
    First  : Positive := Setting'First;
    begin
      while First <= Setting'Last loop
        declare
          COMMA : constant Natural := Index (Setting (First..Setting'Last), ",");
          LAST  : constant Natural := (if COMMA = 0 then Setting'Last else COMMA - 1);
          PAIR  : Str renames Setting (First..LAST);
          EQUAL : constant Natural := Index (PAIR, "=");
        begin
          if EQUAL > 0 then
            declare
              NAME    : constant Str := Trim (PAIR (PAIR'First..EQUAL - 1), Both);
              ENCODED : constant Str := Trim (PAIR (EQUAL + 1..PAIR'Last), Both);
              Value   : Str (1..ENCODED'Length + 1);
              Final   : Natural;
              Valid   : Boolean;
            begin
              Encoding.Percent_Decode (ENCODED, Value, Final, Valid);
              if Valid and then NAME'Length > 0 then
                if Length (Result) > 0 then Append (Result, LF); end if;
                Append (Result, NAME & ": " & Value (1..Final));
              end if;
            end;
          end if;
          First := LAST + 2;
        end;
      end loop;
      return To_Str (Result);
    end;

  function Without_Slash (Text : Str) return Str is
    (if Text'Length > 0 and then Text (Text'Last) = '/' then Str'(Text (Text'First..Text'Last - 1)) else Text);

  procedure Start_From_Environment (Default_Service : Str; Started : in out Boolean) is
    TRACES_ENDPOINT : constant Str := IO.Process.Environment ("OTEL_EXPORTER_OTLP_TRACES_ENDPOINT");
    BASE_ENDPOINT   : constant Str := IO.Process.Environment ("OTEL_EXPORTER_OTLP_ENDPOINT");
    SERVICE         : constant Str := IO.Process.Environment ("OTEL_SERVICE_NAME");
    RATIO_TEXT      : constant Str := IO.Process.Environment ("OTEL_TRACES_SAMPLER_ARG");
    Ratio           : Long_Float   := 1.0;
    begin
      Started := TRACES_ENDPOINT'Length > 0 or else BASE_ENDPOINT'Length > 0;
      if not Started then return; end if;
      if RATIO_TEXT'Length > 0 then
        begin
          Ratio := Long_Float'Max (0.0, Long_Float'Min (1.0, Long_Float'Value (To_String (RATIO_TEXT))));
        exception
          when Constraint_Error => Logs.Warning ("OTEL_TRACES_SAMPLER_ARG is not a number; sampling every trace");
        end;
      end if;
      Start (Service      => (if SERVICE'Length > 0 then SERVICE else Default_Service),
             Endpoint     => (if TRACES_ENDPOINT'Length > 0 then TRACES_ENDPOINT
                              else Without_Slash (BASE_ENDPOINT) & "/v1/traces"),
             Sample_Ratio => Ratio,
             Headers      => Header_Lines_Of (IO.Process.Environment ("OTEL_EXPORTER_OTLP_HEADERS")));
    end;

  procedure Flush is
    begin
      if Running /= null then
        Queue.Want_Flush;
        Queue.Wait_Flushed;
      end if;
    end;

  procedure Stop is
    begin
      if Running /= null then
        Http.Spans.Set_Exporter (null, 0.0);
        Queue.Close;
        while not Running'Terminated loop delay 0.01; end loop;
        Free (Running);
      end if;
    end;

  function Is_Running return Boolean is (Running /= null);

end;
