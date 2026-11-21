with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Frames is

  subtype Opcode is Natural range 0..15;

  CONTINUATION    : constant Opcode := 0;
  TEXT            : constant Opcode := 1;
  BINARY          : constant Opcode := 2;
  CLOSE           : constant Opcode := 8;
  PING            : constant Opcode := 9;
  PONG            : constant Opcode := 10;
  MAX_HEAD_LENGTH : constant        := 14;

  type Frame_Outcome is (Whole_Head, Short, Refused);

  type Frame_Head (Outcome : Frame_Outcome := Short) is record
      case Outcome is
        when Whole_Head =>
          Final          : Boolean;
          Kind           : Opcode;
          Payload_First  : Positive;
          Payload_Length : Natural;
        when Short =>
          null;
        when Refused =>
          Close_Code : Natural;
      end case;
    end record;

  function Total_Length (Head : Frame_Head)          return Positive is (Head.Payload_First - 1 + Head.Payload_Length);
  function Read_Head    (Data : Str; Largest : Natural) return Frame_Head;
  function Unmasked     (Data : Str; Head : Frame_Head) return Str;

end;
