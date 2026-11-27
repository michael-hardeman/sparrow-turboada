with Sparrow;      use Sparrow;
with Sparrow.Http; use Sparrow.Http;

package body Telemetry_Handlers is

   protected body Collector is
      procedure Add (Text : Str) is
         begin
            Received.Append (Text);
         end;
      function Bodies return Text_Lists.Vector is (Received);
   end;

   function Database_Ready (Request : Http_Request) return Boolean is (Database_Up);

   procedure Collect (Request : Http_Request; Response : in out Http_Response) is
      begin
         Collector.Add (Content (Request));
         Send (Response, OK, "{}", Media_Type => "application/json");
      end;

   procedure Work (Request : Http_Request; Response : in out Http_Response) is
      OUTER : constant Trace_Span := Start_Span (Request, "inner work");
      begin
         declare
            Inner : Trace_Span := Start_Span (Context (OUTER), "nested step");
         begin
            Fail (Inner);
         end;
         Send (Response, OK, Str_UTF8 (Trace_Headers (Context (OUTER))));
      end;

end;
