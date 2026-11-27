-- Metrics, the health routes, and spans exported to an OpenTelemetry collector (a route of the server under test
-- plays the collector).
with Checks;             use Checks;
with Sparrow;            use Sparrow;
with Sparrow.Http;       use Sparrow.Http;
with Sparrow.Json;       use Sparrow.Json;
with Sparrow.Telemetry;
with Telemetry_Handlers; use Telemetry_Handlers;

procedure Telemetry_Tests is

   function Contains (Text, Part : Str) return Boolean is (Sparrow.Index (Text, Part) > 0);

   ---------------------------------------------------------------------------------------------------------------
   -- Sparrow.Telemetry's metrics on their own

   procedure Metric_Checks is
      use Sparrow.Telemetry;
      HITS   : constant Counter := New_Counter ("test_hits_total", "Hits.", Label ("page", Str'("a""b\c") & LF));
      AGAIN  : constant Counter := New_Counter ("test_hits_total", "Hits.", Label ("page", Str'("a""b\c") & LF));
      OTHER  : constant Counter := New_Counter ("test_hits_total", "Hits.", Label ("page", "z"));
      LEVEL  : constant Gauge := New_Gauge ("test_level", Str'("A level.") & LF & "Two lines.");
      TIMING : constant Histogram := New_Histogram ("test_seconds", "Timings.", Bounds => (0.1, 1.0, 2.5));
      Text   : Sparrow.Buffer;
      Raised : Boolean;
      begin
         Add (HITS);
         Add (AGAIN, 2);
         Add (OTHER);
         Check (Value (HITS) = 3 and then Value (OTHER) = 1, "a name and labels declared twice are one counter");
         Add (NO_COUNTER);
         Check (Value (NO_COUNTER) = 0, "NO_COUNTER ignores updates");
         Set (LEVEL, 10);
         Add (LEVEL, -3);
         Check (Value (LEVEL) = 7, "a gauge goes up and down");
         Observe (TIMING, Long_Float'(0.05));
         Observe (TIMING, Long_Float'(0.1));     -- "le" is inclusive
         Observe (TIMING, Duration'(2.0));
         Observe (TIMING, Long_Float'(30.0));
         Check (Count (TIMING) = 4, "a histogram counts");

         Write_Metrics (Text);
         declare
            PAGE : constant Str := Sparrow.Content (Text);
         begin
            Check (Contains (PAGE, Str'("# HELP test_hits_total Hits.") & LF & "# TYPE test_hits_total counter" & LF
                            & "test_hits_total{page=""a\""b\\c\n""} 3" & LF
                            & "test_hits_total{page=""z""} 1" & LF),
                 "a counter family, labels escaped");
            Check (Contains (PAGE, Str'("# HELP test_level A level.\nTwo lines.") & LF & "# TYPE test_level gauge"
                            & LF & "test_level 7" & LF), "a gauge, help escaped");
            Check (Contains (PAGE, Str'("test_seconds_bucket{le=""0.1""} 2") & LF
                            & "test_seconds_bucket{le=""1""} 2" & LF
                            & "test_seconds_bucket{le=""2.5""} 3" & LF
                            & "test_seconds_bucket{le=""+Inf""} 4" & LF
                            & "test_seconds_sum 32.15" & LF
                            & "test_seconds_count 4" & LF), "a histogram: cumulative buckets, sum, count");
         end;
         Sparrow.Free (Text);

         Check (Label ("a", "1") & NO_LABELS & Label ("b", "2") = "a=""1"",b=""2""", "labels join with commas");

         declare
            procedure Expect_Invalid (Action : not null access procedure; Name : Str) is
               begin
                  Raised := False;
                  begin
                     Action.all;
                  exception
                     when Invalid_Metric =>
                        Raised := True;
                  end;
                  Check (Raised, Name);
               end;

            procedure Bad_Name is
               IGNORED : constant Counter := New_Counter ("9lives", "x");
               begin
                  null;
               end;

            procedure Other_Kind is
               IGNORED : constant Gauge := New_Gauge ("test_hits_total", "x");
               begin
                  null;
               end;

            procedure Unsorted is
               IGNORED : constant Histogram := New_Histogram ("test_unsorted", "x", Bounds => (1.0, 0.5));
               begin
                  null;
               end;

            procedure Le_Label is
               IGNORED : constant Labels := Label ("le", "1");
               begin
                  null;
               end;
         begin
            Expect_Invalid (Bad_Name'Access, "a malformed metric name is refused");
            Expect_Invalid (Other_Kind'Access, "a name declared as another kind is refused");
            Expect_Invalid (Unsorted'Access, "unsorted bounds are refused");
            Expect_Invalid (Le_Label'Access, "the label name le is refused");
         end;
      end;

   ---------------------------------------------------------------------------------------------------------------
   -- sampling

   procedure Sampling_Checks is
      LOW  : constant Str := Str'(1..18 => 'f') & "00000000000001";
      HIGH : constant Str := Str'(1..18 => '0') & "ffffffffffffff";
      begin
         Sparrow.Http.Set_Exporter (null, 0.0);
         Check (not Sparrow.Http.Sampled_By_Ratio (LOW), "ratio 0 samples nothing");
         Sparrow.Http.Set_Exporter (null, 0.5);
         Check (Sparrow.Http.Sampled_By_Ratio (LOW) and then not Sparrow.Http.Sampled_By_Ratio (HIGH),
            "a ratio samples by the trace id's last 14 digits");
         Sparrow.Http.Set_Exporter (null, 1.0);
         Check (Sparrow.Http.Sampled_By_Ratio (HIGH), "ratio 1 samples every trace");
         Sparrow.Http.Set_Exporter (null, 0.0);
      end;

   ---------------------------------------------------------------------------------------------------------------
   -- the server

   PORT      : constant     := 18_479;
   BASE      : constant Str := "http://127.0.0.1:18479";
   CALLER    : constant Str := "4bf92f3577b34da6a3ce929d0e0e4736";
   CALLER_OF : constant Str := "00f067aa0ba902b7";

   Routes : Router (8);

   task Server is
      entry Start;
      entry Finished (Problem : out Boolean);
   end;

   task body Server is
      Failed : Boolean := False;
      begin
         accept Start;
         begin
            Run (Settings => (Port => PORT, Reactors => 1, Workers => 2, Catch_Signals => False,
                              Access_Log => False, others => <>),
                     Routes   => Routes);
         exception
            when others =>
               Failed := True;
         end;
         accept Finished (Problem : out Boolean) do
            Problem := Failed;
         end;
      end;

   function Fetch (Path : Str; Headers : Str := "") return Str is
      Answer : Sparrow.Http.Client_Response;
      begin
         -- TODO: BUG-26: the client's Get is called unprefixed; Sparrow.Http.Get (...) resolves to the method literal.
         Get (BASE & Path, Answer, Headers => Headers);
         return Str'(" " & Image (Long (Sparrow.Http.Status (Answer)))) & " " & Sparrow.Http.Content (Answer);
      end;

   -- One exported span, read back from the collector's bodies.
   type Exported_Span is record
      Trace_Id, Span_Id, Parent_Id : Str (1..32) := (others => ' ');
      Name                         : Str (1..40) := (others => ' ');
      Kind                         : Long        := 0;
      Failed                       : Boolean     := False;
      Status                       : Long        := 0;
      Route                        : Str (1..40) := (others => ' ');
   end record;

   type Span_List is array (Positive range <>) of Exported_Span;

   function Padded (Text : Str; Size : Positive) return Str
      is (Text & (1..Size - Text'Length => ' '));

   procedure Read_Spans (Found : out Span_List; Count : out Natural; Service_Named : out Boolean) is
      Tree  : Document (Node_Capacity => 2048, Text_Capacity => 65_536);
      Valid : Boolean;
      -- TODO: BUG-33: a loop over a protected function's result runs no times, so the result is copied first.
      RECEIVED : constant Text_Lists.Vector := Collector.Bodies;
      begin
         Count         := 0;
         Service_Named := True;
         for Text of RECEIVED loop
            Parse (Tree, Text, Valid);
            Check (Valid, "the export is JSON");
            Service_Named := Service_Named
               and then Sparrow.Json.Text (Tree, "resourceSpans.0.resource.attributes.0.value.stringValue")
                     = "telemetry-tests";
            for Item in Elements (Tree, "resourceSpans.0.scopeSpans.0.spans") loop
               exit when Count = Found'Length;
               Count := Count + 1;
               declare
                  Result : Exported_Span renames Found (Count);
               begin
                  Result.Trace_Id  := Padded (Str (Sparrow.Json.Text (Tree, "traceId", From => Item)), 32);
                  Result.Span_Id   := Padded (Str (Sparrow.Json.Text (Tree, "spanId", From => Item)), 32);
                  Result.Parent_Id := Padded (Str (Sparrow.Json.Text (Tree, "parentSpanId", From => Item)), 32);
                  Result.Name      := Padded (Str (Sparrow.Json.Text (Tree, "name", From => Item)), 40);
                  Result.Kind      := Integer_Value (Tree, "kind", From => Item);
                  Result.Failed    := Integer_Value (Tree, "status.code", From => Item) = 2;
                  for Attribute in Elements (Tree, "attributes", From => Item) loop
                     if Sparrow.Json.Text (Tree, "key", From => Attribute) = "http.response.status_code" then
                        declare
                           Status : Long;
                           Valid  : Boolean;
                        begin
                           -- OTLP's JSON carries 64-bit integers as strings.
                           -- TODO: BUG-34: a component of an OUT formal is not taken as an IN OUT actual, so a local reads it.
                           Parse_Decimal (Str (Sparrow.Json.Text (Tree, "value.intValue", From => Attribute)), Status, Valid);
                           Result.Status := Status;
                        end;
                     elsif Sparrow.Json.Text (Tree, "key", From => Attribute) = "http.route" then
                        Result.Route := Padded (Str (Sparrow.Json.Text (Tree, "value.stringValue",
                                                           From => Attribute)), 40);
                     end if;
                  end loop;
               end;
            end loop;
         end loop;
      end;

   function Find (Spans : Span_List; Name : Str) return Natural is
      begin
         for Index in Spans'Range loop
            if Spans (Index).Name = Padded (Name, 40) then
               return Index;
            end if;
         end loop;
         return 0;
      end;

   Problem : Boolean;

      begin
         Metric_Checks;
         Sampling_Checks;

         Add_Health_Routes (Routes, Check => Database_Ready'Access);
         Add (Routes, Post, "/v1/traces", Collect'Access);
         Add (Routes, Get, "/work", Work'Access);
         Server.Start;

         -- Sample only what callers ask for, so that the export's own requests are not traced.
         Start_Tracing (Service => "telemetry-tests", Endpoint => BASE & "/v1/traces", Sample_Ratio => 0.0);
         for Attempt in 1..200 loop
            exit when Contains (Fetch ("/healthz"), "200");
            delay 0.01;
         end loop;

         Equal (Fetch ("/healthz"), " 200 ok", "/healthz");
         Equal (Fetch ("/readyz"), " 200 ready", "/readyz when the check passes");
         Database_Up := False;
         Equal (Fetch ("/readyz"), " 503 not ready", "/readyz when the check fails");
         Database_Up := True;

         declare
            TRACED   : constant Str := Fetch ("/work", Str'("traceparent: 00-") & CALLER & "-" & CALLER_OF & "-01");
            UNTRACED : constant Str := Fetch ("/work");
            Found    : Span_List (1..10);
            Count    : Natural;
            Named    : Boolean;
         begin
            Check (Contains (TRACED, Str'("traceparent: 00-") & CALLER & "-"), "a span passes its trace on");
            Check (Contains (UNTRACED, Str'("-00") & LF), "an unsampled trace is passed on as unsampled");
            Flush_Traces;
            Read_Spans (Found, Count, Named);
            Check (Count = 3, Str'("a sampled request exports three spans; an unsampled one none: ") & Image (Long (Count)));
            Check (Named, "spans carry service.name");
            declare
               SERVER_SPAN : constant Natural := Find (Found (1..Count), "GET /work");
               OUTER       : constant Natural := Find (Found (1..Count), "inner work");
               INNER       : constant Natural := Find (Found (1..Count), "nested step");
            begin
               Check (SERVER_SPAN > 0 and then OUTER > 0 and then INNER > 0, "the server's span and both handler spans");
               if SERVER_SPAN > 0 and then OUTER > 0 and then INNER > 0 then
                  Check ((for all Item of Found (1..Count) => Item.Trace_Id = Padded (CALLER, 32)),
                     "every span is in the caller's trace");
                  Check (Found (SERVER_SPAN).Parent_Id = Padded (CALLER_OF, 32), "the request's span hangs under the caller");
                  Check (Found (OUTER).Parent_Id = Found (SERVER_SPAN).Span_Id, "a handler span hangs under the request's");
                  Check (Found (INNER).Parent_Id = Found (OUTER).Span_Id, "a nested span hangs under its parent");
                  Check (Found (SERVER_SPAN).Kind = 2 and then Found (OUTER).Kind = 1, "kinds: server, internal");
                  Check (Found (SERVER_SPAN).Status = 200 and then Found (SERVER_SPAN).Route = Padded ("/work", 40),
                     "the request's status and route");
                  Check (Found (INNER).Failed and then not Found (OUTER).Failed, "Fail marks a span as an error");
                  Check (Contains (TRACED, Str (Found (OUTER).Span_Id (1..16))),
                     "Trace_Headers of a span's context names that span");
               end if;
            end;
         end;

         declare
            PAGE : constant Str := Fetch ("/metrics");
         begin
            Check (Contains (PAGE, "sparrow_http_requests_total{method=""GET"",route=""/work"",status=""2xx""} 2"),
               "requests are counted by route and status class");
            Check (Contains (PAGE, "sparrow_http_requests_total{method=""GET"",route=""/readyz"",status=""5xx""} 1"),
               "a 503 counts as 5xx");
            Check (Contains (PAGE, "sparrow_http_request_duration_seconds_count{method=""GET"",route=""/work""} 2"),
               "latency is observed by route");
            Check (Contains (PAGE, "sparrow_http_connections{mode=""http""}"), "connections by mode");
            Check (Contains (PAGE, "sparrow_open_telemetry_spans_exported_total 3"), "exported spans are counted");
            Check (Contains (PAGE, "test_hits_total"), "the application's metrics are served too");
         end;

         -- A collector that cannot be reached: spans are dropped and counted, requests do not wait. (The warning it
         -- logs is expected; it is kept out of the output.)
         Sparrow.Telemetry.Configure_Logs (Threshold => Sparrow.Telemetry.Error_Level);
         Start_Tracing (Service => "telemetry-tests", Endpoint => "http://127.0.0.1:1/v1/traces");
         Equal (Fetch ("/healthz"), " 200 ok", "requests go on while the collector is down");
         Flush_Traces;
         Check (Contains (Fetch ("/metrics"), "sparrow_open_telemetry_spans_dropped_total{reason=""send_failed""} 1"),
            "spans that could not be sent are counted");
         Stop_Tracing;
         Check (not Tracing, "Stop ends the exporter");

         Stop;
         Check (Is_Stopping, "Is_Stopping once Stop is called");
         Server.Finished (Problem);
         Check (not Problem, "the server ran and stopped");
         Finish ("telemetry");
      end;
