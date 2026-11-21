with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Http.Hpack;
with Sparrow.Http.Parser;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package Sparrow.Http.Http_2 is

  PREFACE     : constant Str := "PRI * HTTP/2.0" & CR & LF & CR & LF & "SM" & CR & LF & CR & LF;
  MAX_STREAMS : constant     := 100;
  FRAME_SIZE  : constant     := 16_384;

  type Stream_Id  is range 0..2 ** 31 - 1;
  type Event_Kind is (No_Event, Head_Ready, Request_Ready, Refused, Body_Ready, Stream_Reset);
  type Session    is limited private;

  subtype Lane is Positive range 1..MAX_STREAMS;

  type Event is record
      Kind   : Event_Kind  := No_Event;
      Place  : Lane        := 1;
      Stream : Stream_Id   := 0;
      Status : Status_Code := OK;
    end record;

  -------------
  -- Session --
  -------------

  procedure Start        (This : in out Session; Limits : Parser.Limits; Output : in out Buffer);
  procedure Receive      (This   : in out Session;
                          Input  : Str;
                          Now    : Times.Milliseconds;
                          Used   : in out Natural;
                          Output : in out Buffer);
  procedure Go_Away      (This : in out Session; Output : in out Buffer);
  procedure Free         (This : in out Session);
  function  Failed       (This : Session) return Boolean;
  function  Going_Away   (This : Session) return Boolean;
  function  Open_Streams (This : Session) return Natural;

  --------------
  -- Requests --
  --------------

  procedure Next_Event    (This : in out Session; Item : in out Event);
  procedure Buffer_Body   (This : in out Session; Place : Lane; Output : in out Buffer);
  procedure Stream_Body   (This : in out Session; Place : Lane);
  procedure Take_Request  (This : in out Session; Place : Lane; Into : in out Buffer);
  procedure Take_Body     (This : in out Session; Place : Lane; Count : Natural; Output : in out Buffer);
  function  Place_Of      (This : Session; Stream : Stream_Id)               return Natural;
  function  Holds         (This : Session; Place : Lane; Stream : Stream_Id) return Boolean;
  function  Head          (This : Session; Place : Lane)                     return Str;
  function  Received      (This : Session; Place : Lane)                     return Str;
  function  Body_Ended    (This : Session; Place : Lane)                     return Boolean;
  function  Body_Too_Long (This : Session; Place : Lane)                     return Boolean;

  -------------
  -- Answers --
  -------------

  procedure Respond      (This           : in out Session;
                          Place          : Lane;
                          Status         : Status_Code;
                          Header_Lines   : Str;
                          Content        : in out Buffer;
                          Content_Length : Long;
                          Finished       : Boolean;
                          Output         : in out Buffer);
  procedure Push         (This : in out Session; Place : Lane; Data : Str);
  procedure Finish       (This : in out Session; Place : Lane);
  procedure Fill         (This : in out Session; Output : in out Buffer; Limit : Natural);
  function  Pending_Data (This : Session) return Natural;

private

  LARGEST_WINDOW    : constant := 2 ** 31 - 1;
  CONNECTION_WINDOW : constant := 16_777_216;
  MAX_EVENTS        : constant := 4 * MAX_STREAMS;

  subtype Held_Buffer is Buffer;
  subtype Window_Size is Long range -LARGEST_WINDOW..LARGEST_WINDOW;
  subtype Body_Total  is Long range 0..2 ** 62;

  type Body_Handling  is (Undecided, Buffered, Streamed);
  type Event_Position is mod MAX_EVENTS;
  type Event_Ring     is array (Event_Position) of Event;

  type Stream_Record is record
      Id              : Stream_Id                := 0;
      Receiving       : Boolean                  := False;
      Sending         : Boolean                  := False;
      Responded       : Boolean                  := False;
      Reported        : Boolean                  := False;
      Discarding      : Boolean                  := False;
      Handling        : Body_Handling            := Undecided;
      Head            : Held_Buffer;
      Content         : Held_Buffer;
      Declared_Length : Long range -1..10 ** 18 := -1;
      Received_Total  : Body_Total               := 0;
      Receive_Window  : Window_Size              := 0;
      Send_Window     : Window_Size              := 0;
      Output          : Held_Buffer;
      Output_Sent     : Natural                  := 0;
      End_After       : Boolean                  := False;
    end record;

  type Stream_Array is array (Lane) of Stream_Record;

  type Session is limited record
      Limits             : Parser.Limits;
      Decoder            : Hpack.Decoder;
      Streams            : Stream_Array;
      Open_Count         : Natural range 0..MAX_STREAMS            := 0;
      Events             : Event_Ring;
      First_Event        : Event_Position                          := 0;
      Event_Count        : Natural range 0..MAX_EVENTS             := 0;
      Preface_Seen       : Boolean                                 := False;
      Settings_Seen      : Boolean                                 := False;
      Failed             : Boolean                                 := False;
      Going_Away         : Boolean                                 := False;
      Last_Client_Stream : Stream_Id                               := 0;
      Block              : Held_Buffer;
      Block_Stream       : Stream_Id                               := 0;
      Block_Ends_Stream  : Boolean                                 := False;
      Block_Is_Trailer   : Boolean                                 := False;
      Block_Ignored      : Boolean                                 := False;
      Receive_Window     : Window_Size                             := 65_535;
      Receive_Credit     : Long range 0..CONNECTION_WINDOW / 2     := 0;
      Send_Window        : Window_Size                             := 65_535;
      Peer_Initial       : Long range 0..LARGEST_WINDOW            := 65_535;
      Next_Lane          : Lane                                    := 1;
      Reset_Window_Start : Times.Milliseconds                      := 0;
      Resets_In_Window   : Natural range 0..1_000                  := 0;
    end record;

end;
