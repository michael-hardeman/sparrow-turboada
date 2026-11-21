with Interfaces;      use Interfaces;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Frames is

  PROTOCOL_ERROR  : constant := 1002;
  TOO_BIG         : constant := 1009;
  MASK_LENGTH     : constant := 4;
  MAX_CONTROL     : constant := 125;
  SHORT_LENGTH    : constant := 126;
  WIDE_LENGTH     : constant := 127;
  SHORT_FRAME     : constant Frame_Head := (Outcome => Short);
  REFUSED_FRAME   : constant Frame_Head := (Outcome => Refused, Close_Code => PROTOCOL_ERROR);
  TOO_BIG_FRAME   : constant Frame_Head := (Outcome => Refused, Close_Code => TOO_BIG);

  function Byte (Data : Str; Offset : Natural) return Natural is (Char'Pos (Data (Data'First + Offset)));

  function Extended_Length (Data : Str; Largest : Natural; Offset : Natural := 2; Sum : Unsigned_64 := 0)
    return Unsigned_64 is
    (if Offset = 10 or else Sum > Unsigned_64 (Largest) then Sum
     else Extended_Length (Data, Largest, Offset + 1, Sum * 256 + Unsigned_64 (Byte (Data, Offset))));

  function Read_Head (Data : Str; Largest : Natural) return Frame_Head is
    (if Data'Length < 2 then SHORT_FRAME
     else (declare
             FIRST  : constant Natural := Byte (Data, 0);
             SECOND : constant Natural := Byte (Data, 1);
             FINAL  : constant Boolean := FIRST >= 16#80#;
             KIND   : constant Opcode  := FIRST mod 16;
             SHORT  : constant Natural := SECOND mod 128;
             HEADER : constant Natural :=
               (case SHORT is when SHORT_LENGTH => 4, when WIDE_LENGTH => 10, when others => 2);
           begin
             (if FIRST / 16 mod 8 /= 0 or else SECOND < 16#80# then REFUSED_FRAME
              elsif Data'Length < HEADER then SHORT_FRAME
              else (declare
                      WIDE   : constant Unsigned_64 :=
                        (case SHORT is
                           when SHORT_LENGTH => Unsigned_64 (Byte (Data, 2) * 256 + Byte (Data, 3)),
                           when WIDE_LENGTH  => Extended_Length (Data, Largest),
                           when others       => Unsigned_64 (SHORT));
                    begin
                      (if WIDE > Unsigned_64 (Largest) then TOO_BIG_FRAME
                       elsif KIND >= CLOSE and then (WIDE > MAX_CONTROL or else not FINAL) then REFUSED_FRAME
                       else (Outcome        => Whole_Head,
                             Final          => FINAL,
                             Kind           => KIND,
                             Payload_First  => Data'First + HEADER + MASK_LENGTH,
                             Payload_Length => Natural (WIDE)))))));

  function Unmasked (Data : Str; Head : Frame_Head) return Str is
    (declare
       MASK : constant Positive := Head.Payload_First - MASK_LENGTH;
     begin
       Str'(for I in 1..Head.Payload_Length =>
              Char'Val (Unsigned_8 (Char'Pos (Data (Head.Payload_First - 1 + I)))
                         xor Unsigned_8 (Char'Pos (Data (MASK + (I - 1) mod MASK_LENGTH))))));

end;
