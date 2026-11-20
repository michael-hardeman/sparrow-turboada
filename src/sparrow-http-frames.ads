--  WebSocket frames from clients (RFC 6455 5.2): the head read and checked, the payload unmasked. Rules that
--  span frames (continuations, a message's total size, UTF-8 of text) are the server's.
--
--  SPARK: no input makes Read_Head or Unmasked raise or read outside the data.
with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Http.Frames is

   subtype Opcode is Natural range 0 .. 15;

   Continuation : constant Opcode := 0;
   Text         : constant Opcode := 1;
   Binary       : constant Opcode := 2;
   Close        : constant Opcode := 8;
   Ping         : constant Opcode := 9;
   Pong         : constant Opcode := 10;

   Max_Head_Length : constant := 14;   --  2, 8 bytes of length, 4 of mask

   type Frame_Outcome is (Whole_Head, Short, Refused);

   type Frame_Head (Outcome : Frame_Outcome := Short) is record
      case Outcome is
         when Whole_Head =>
            Final          : Boolean;
            Kind           : Opcode;
            Payload_First  : Positive;   --  where the payload starts; its mask is the 4 bytes before
            Payload_Length : Natural;
         when Short =>
            null;                        --  the head has not all arrived: read more
         when Refused =>
            Close_Code : Natural;        --  1002 (protocol error) or 1009 (too big): close with it
      end case;
   end record;

   --  The head and payload together.
   function Total_Length (Head : Frame_Head) return Positive is (Head.Payload_First - 1 + Head.Payload_Length);

   --  The head of the frame at the start of Data. Refused: reserved bits set, an unmasked frame, a payload over
   --  Largest bytes (1009), a control frame that is fragmented or over 125 bytes. The payload need not have
   --  arrived: compare Total_Length with what has.
   function Read_Head (Data : Str; Largest : Natural) return Frame_Head;

   --  The frame's payload, unmasked.
   function Unmasked (Data : Str; Head : Frame_Head) return Str;

end Sparrow.Http.Frames;
