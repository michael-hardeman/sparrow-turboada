with Sparrow.Buffers;
with Sparrow.Http.Delivery; use Sparrow.Http.Delivery;
with Sparrow.Strings;       use Sparrow.Strings;

package body Sparrow.Http.Bodies is

  PART_LENGTH : constant := 16_384;

  function Pipe_Of (Id : Connection_Id) return Pipe_Access is
    (if Id.Stream /= 0 then
       (declare
          PLACE : constant Natural := Lane_Of (Id);
        begin
          (if PLACE = 0 then null else Lanes (Id.Reactor) (Id.Slot).Pipes (PLACE)))
     elsif Pipes /= null and then Id.Reactor in Pipes'Range and then Pipes (Id.Reactor) /= null
           and then Id.Slot in Pipes (Id.Reactor)'Range
     then Pipes (Id.Reactor) (Id.Slot)
     else null);

  function Broken_Message (Status : Status_Code) return Str is
    (case Status is
       when BAD_REQUEST       => "the client sent a malformed chunked body",
       when PAYLOAD_TOO_LARGE => "the body is longer than Limits.Max_Streamed_Length",
       when others            => "the client left before sending the whole body");

  procedure Read (Request : Requests.Request; Into : in out Str; Last : in out Natural) is
    ID          : constant Connection_Id := Requests.Connection (Request);
    PIPE        : constant Pipe_Access   := Pipe_Of (ID);
    State       : Pipe_State;
    Status      : Status_Code;
    Wanted_More : Boolean;
    begin
      if not Requests.Body_Streamed (Request) then
        raise Program_Error with "the route's body is not streamed: add it with Body_Mode => Streamed";
      end if;
      if PIPE = null then raise Body_Error with "no server is reading this request's body"; end if;
      PIPE.Take (ID.Generation, ID.Stream, Into, Last, State, Status, Wanted_More);
      if Wanted_More then
        declare
          Item : Job_Access := new Job;
        begin
          Item.Kind       := Body_Wanted;
          Item.Reactor    := ID.Reactor;
          Item.Slot       := ID.Slot;
          Item.Generation := ID.Generation;
          Item.Stream     := ID.Stream;
          Post (Item);
        end;
      end if;
      if State = Broken then raise Body_Error with To_String (Broken_Message (Status)); end if;
    end;

  function Read_All (Request : Requests.Request; Max_Length : Positive) return Str is
    use Sparrow.Buffers;
    Whole : Buffer;
    Part  : Str (1..PART_LENGTH);
    Last  : Natural;
    begin
      loop
        Read (Request, Part, Last);
        exit when Last < Part'First;
        if Whole.Length + Last > Max_Length then
          raise Body_Error with To_String ("the body is longer than " & Image (Long (Max_Length)) & " bytes");
        end if;
        Append (Whole, Part (1..Last));
      end loop;
      return Result : constant Str := Content (Whole) do Free (Whole); end return;
    exception when Body_Error =>
      Free (Whole);
      raise;
    end;

  function Declared_Length (Request : Requests.Request) return Long is
    (declare
       TEXT : constant Str := Requests.Header (Request, "Content-Length");
     begin
       (if Requests.Header (Request, "Transfer-Encoding") /= "" then -1
        elsif TEXT = "" then 0
        else Value (TEXT)));

end;
