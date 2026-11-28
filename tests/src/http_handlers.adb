with Sparrow; use Sparrow;
with Sparrow.Telemetry;

package body Http_Handlers is

   procedure Hello (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send (Response, OK, "hello");
      end;

   procedure Shrinking_File (Request : Http_Request; Response : in out Http_Response) is
      File : File_Handle;
      begin
         Serve_File (Request, Response, "obj", "curl-shrink");
         File := Create_File ("obj/curl-shrink");
         Close_File (File);
      end;

   function Long_Text return Str is
      Result : Str (1..20_000);
      begin
         for Index in Result'Range loop
            Result (Index) := (if Index mod 61 = 0 then LF
                         else Char'Val (Char'Pos ('a') + (Index * Index / 7) mod 26));
         end loop;
         return Result;
      end;

   procedure Long_Text_Route (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send (Response, OK, Str_UTF8 (Long_Text));
      end;

   procedure Kept_Text (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send (Response, OK, Str_UTF8 (Long_Text));
         Sparrow.Http.Set_Header (Response, "Cache-Control", "no-transform");
      end;

   procedure Echo (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send_Bytes
            (Response, OK, Sparrow.Http.Content (Request), "application/octet-stream");
      end;

   -- Says which kind of task ran it, and the :name capture.
   procedure Who (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send
            (Response, OK,
            To_UTF8 (Str'(if Worker (Request) = REACTOR_TASK then "reactor" else "worker") & " "
                      & Sparrow.Http.Parameter (Request, "name")));
      end;

   procedure Slow (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Sleep (300);
         Who (Request, Response);
      end;

   procedure Traced (Request : Http_Request; Response : in out Http_Response) is
      begin
         Log_Info (Request, "handled", Sparrow.Telemetry.Field ("n", 7));
         Sparrow.Http.Send (Response, OK, Str_UTF8 (Sparrow.Http.Trace_Headers (Request)));
      end;

   procedure Moved (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Redirect (Response, "/hello");
      end;

   procedure Count_Up (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Begin_Stream (Response, "text/plain");
         Sparrow.Append (Response.Content, "one;");
         Sparrow.Http.Send (Connection_Of (Request), "two;");      -- held until the response is out
         Sparrow.Http.Send (Connection_Of (Request), "three;");
         Sparrow.Http.Close (Connection_Of (Request));
      end;

   procedure Watch (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Begin_Events (Response, Retry => 500);
         Sparrow.Http.Add (Watchers, Connection_Of (Request));
      end;

   procedure Echo_Message
      (State : System.Address; Socket : Connection_Id; Message : Str; Binary : Boolean; Context : Handler_Context) is
      begin
         if Message = "bye" then
            Sparrow.Http.Close (Socket);
         elsif Message = "boom" then
            raise Constraint_Error with "boom (expected by the test)";
         elsif Binary then
            Sparrow.Http.Send_Bytes (Socket, Message);
         else
            Sparrow.Http.Send (Socket, Str_UTF8 (To_Upper (Message)));
         end if;
      end;

   procedure Echo_Closed (State : System.Address; Socket : Connection_Id) is
      begin
         Socket_Events.Closed;
      end;

   protected body Socket_Events is
      procedure Closed is
         begin
            Close_Total := Close_Total + 1;
         end;
      function Closes return Natural is (Close_Total);
   end;

   procedure Boom (Request : Http_Request; Response : in out Http_Response) is
      begin
         raise Constraint_Error with "boom (expected by the test)";
      end;

   procedure Leave (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send (Response, OK, "bye");
         Response.Close := True;
      end;

   procedure Count_Start (Worker : Worker_Id) is
      begin
         Counters.Started;
      end;

   procedure Count_Stop (Worker : Worker_Id) is
      begin
         Counters.Stopped;
      end;

   protected body Counters is
      procedure Started is
         begin
            Start_Total := Start_Total + 1;
         end;
      procedure Stopped is
         begin
            Stop_Total := Stop_Total + 1;
         end;
      function Starts return Natural is (Start_Total);
      function Stops return Natural is (Stop_Total);
   end;

   procedure Upload_Sum (Request : Http_Request; Response : in out Http_Response) is
      Part  : Str (1..4096);
      Last  : Natural;
      Bytes : Long := 0;
      Sum   : Long := 0;
      Reads : Natural := 0;
      begin
         loop
            Read_Body (Request, Part, Last);
            exit when Last < Part'First;
            for Byte of Part (1..Last) loop
               Sum := Sum + Char'Pos (Byte);
            end loop;
            Bytes := Bytes + Long (Last);
            Reads := Reads + 1;
            if Reads mod 200 = 0 then
               Sparrow.Sleep (5);   -- slower than the client: the server must hold it back
            end if;
         end loop;
         Sparrow.Http.Send
            (Response, OK, Str_UTF8 (Image (Bytes) & " " & Image (Sum)));
      exception
         when Body_Error =>
            Body_Errors.Add;
      end;

   procedure Upload_Part (Request : Http_Request; Response : in out Http_Response) is
      Part : Str (1..10);
      Last : Natural;
      begin
         Read_Body (Request, Part, Last);
         Sparrow.Http.Send (Response, OK, Str_UTF8 ("part " & Part (1..Last)));
      end;

   procedure Upload_All (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Send_Bytes
            (Response, OK, Read_Whole_Body (Request, Max_Length => 1000), "application/octet-stream");
      exception
         when Body_Error =>
            Body_Errors.Add;
            Sparrow.Http.Send (Response, PAYLOAD_TOO_LARGE, "too long");
      end;

   procedure Upload_Form (Request : Http_Request; Response : in out Http_Response) is
      Upload : Form;
      Valid  : Boolean;
      begin
         Save_Stream (Request, "obj", Upload, Valid, Max_Field_Length => 100);
         if not Valid then
            Sparrow.Http.Send (Response, BAD_REQUEST, "invalid");
            return;
         end if;
         declare
            INDEX : constant Natural := Find (Upload, "file");
            SIZE  : constant Long    := Saved_Size (Upload, INDEX);
         begin
            Save (Upload, "file", "obj/upload-moved.bin");
            Discard (Upload);
            Sparrow.Http.Send
               (Response, OK, Field (Upload, "title") & Str_UTF8 (" " & Image (Long (Part_Count (Upload))) & " " & Image (SIZE)
                                                   & " " & File_Name (Upload, INDEX)));
         end;
      end;

   function Any_Key (Request : Http_Request) return Str is
      begin
         return "any";
      end;

   protected body Body_Errors is
      procedure Add is
         begin
            Count := Count + 1;
         end;
      function Total return Natural is (Count);
   end;

end;
