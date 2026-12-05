with Ada.Exceptions;
with Checks;
with Http_Handlers; use Http_Handlers;
with Interfaces.C;
with Text_IO;

-- HPACK against RFC 7541's examples; the HTTP/2 session frame by frame, after the cases of h2spec (the HTTP/2
-- conformance suite); then a live server, over plain TCP and TLS, through curl.
package body Sparrow.Http.Http_2_Checks is

   use IO;
   use Http_2;

   CRLF : constant Str := CR & LF;

   function From_Hex (Text : Str) return Str is
      DIGITS_OF : constant Str := "0123456789abcdef";
      Result    : Str (1..Text'Length / 2);
      function Value (Item : Char) return Natural is
         begin
            for Index in DIGITS_OF'Range loop
               if DIGITS_OF (Index) = Item then
                  return Index - 1;
               end if;
            end loop;
            raise Constraint_Error;
         end;
         begin
            for Index in Result'Range loop
               Result (Index) := Char'Val (Value (Text (Text'First + 2 * (Index - 1))) * 16
                                     + Value (Text (Text'First + 2 * (Index - 1) + 1)));
            end loop;
            return Result;
         end;

   ---------------------------------------------------------------------------------------------------------------
   -- HPACK

   -- The fields of a decoded block, as "name: value" lines.
   -- TODO: BUG-34: in out, not out: an OUT formal is not taken as an IN OUT actual.
   function Decoded (Table : in out Hpack.Decoder; Block : Str; Result : in out Hpack.Outcome) return Str is
      Text   : Str (1..4096);
      Last   : Natural;
      Fields : Hpack.Field_Array (1..64);
      Count  : Natural;
      Lines  : Buffer;
      SOURCE : constant Str (1..Block'Length) := Block;
      begin
         Hpack.Decode (Table, SOURCE, Text, Last, Fields, Count, Result);
         for Index in 1..Count loop
            Append (Lines, Text (Fields (Index).Name_First..Fields (Index).Name_Last) & ": "
                  & Text (Fields (Index).Value_First..Fields (Index).Value_Last) & LF);
         end loop;
         return Result_Text : constant Str := Content (Lines) do
            Free (Lines);
         end return;
      end;

   procedure Hpack_Tests is
      use type Hpack.Outcome;
      Result      : Hpack.Outcome;
      Requests    : Hpack.Decoder := Hpack.New_Decoder;
      Answers     : Hpack.Decoder := Hpack.New_Decoder;
      Plain       : Hpack.Decoder := Hpack.New_Decoder;
      DATE_HEADER : constant Str := "date: Mon, 21 Oct 2013 20:13:21 GMT" & LF;
      LOCATION    : constant Str := "location: https://www.example.com" & LF;
      begin
         -- C.3: requests without Huffman coding; C.4: the same with it. One table each, across the three.
         Checks.Equal (Decoded (Plain, From_Hex ("828684410f7777772e6578616d706c652e636f6d"), Result),
            ":method: GET" & LF & ":scheme: http" & LF & ":path: /" & LF & ":authority: www.example.com" & LF,
            "RFC 7541 C.3.1");
         Checks.Equal (Decoded (Plain, From_Hex ("828684be58086e6f2d6361636865"), Result),
            ":method: GET" & LF & ":scheme: http" & LF & ":path: /" & LF & ":authority: www.example.com" & LF
            & "cache-control: no-cache" & LF, "RFC 7541 C.3.2 (the table remembers)");
         Checks.Equal (Decoded (Plain, From_Hex ("828785bf400a637573746f6d2d6b65790c637573746f6d2d76616c7565"), Result),
            ":method: GET" & LF & ":scheme: https" & LF & ":path: /index.html" & LF
            & ":authority: www.example.com" & LF & "custom-key: custom-value" & LF, "RFC 7541 C.3.3");
         Checks.Equal (Decoded (Requests, From_Hex ("828684418cf1e3c2e5f23a6ba0ab90f4ff"), Result),
            ":method: GET" & LF & ":scheme: http" & LF & ":path: /" & LF & ":authority: www.example.com" & LF,
            "RFC 7541 C.4.1 (Huffman)");
         Checks.Equal (Decoded (Requests, From_Hex ("828684be5886a8eb10649cbf"), Result),
            ":method: GET" & LF & ":scheme: http" & LF & ":path: /" & LF & ":authority: www.example.com" & LF
            & "cache-control: no-cache" & LF, "RFC 7541 C.4.2");
         Checks.Equal (Decoded (Requests, From_Hex ("828785bf408825a849e95ba97d7f8925a849e95bb8e8b4bf"), Result),
            ":method: GET" & LF & ":scheme: https" & LF & ":path: /index.html" & LF
            & ":authority: www.example.com" & LF & "custom-key: custom-value" & LF, "RFC 7541 C.4.3");

         -- C.6: responses with Huffman coding and evictions (the example's table is 256 bytes).
         Checks.Equal (Decoded (Answers, From_Hex ("488264025885aec3771a4b6196d07abe941054d444a8200595040b8166e082a62d1bff6e9"
                                 & "19d29ad171863c78f0b97c8e9ae82ae43d3"), Result),
              ":status: 302" & LF & "cache-control: private" & LF & DATE_HEADER & LOCATION, "RFC 7541 C.6.1");
         Checks.Equal (Decoded (Answers, From_Hex ("4883640effc1c0bf"), Result),
            ":status: 307" & LF & "cache-control: private" & LF & DATE_HEADER & LOCATION, "RFC 7541 C.6.2");
         Checks.Equal (Decoded (Answers, From_Hex ("88c16196d07abe941054d444a8200595040b8166e084a62d1bffc05a839bd9ab77ad94e7"
                                 & "821dd7f2e6c7b335dfdfcd5b3960d5af27087f3672c1ab270fb5291f9587316065c00"
                                 & "3ed4ee5b1063d5007"), Result),
              ":status: 200" & LF & "cache-control: private" & LF & "date: Mon, 21 Oct 2013 20:13:22 GMT" & LF
              & LOCATION & "content-encoding: gzip" & LF
              & "set-cookie: foo=ASDJKHQKBZXOQWEOPIUAXQWEOIU; max-age=3600; version=1" & LF, "RFC 7541 C.6.3");

         -- C.1: integers.
         declare
            Into : Buffer;
         begin
            Hpack.Encode_Integer (Into, 10, 5, 0);
            Hpack.Encode_Integer (Into, 1337, 5, 0);
            Hpack.Encode_Integer (Into, 42, 8, 0);
            Checks.Equal (Content (Into), From_Hex ("0a1f9a0a2a"), "RFC 7541 C.1: integers");
            Free (Into);
         end;

         -- The encoder, read back by the decoder.
         declare
            Into  : Buffer;
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
         begin
            Hpack.Encode_Status (Into, 200);
            Hpack.Encode_Status (Into, 418);
            Hpack.Encode_Field (Into, "content-type", "text/plain");
            Hpack.Encode_Field (Into, "x-custom", "a value");
            Checks.Equal (Decoded (Fresh, Content (Into), Result),
               ":status: 200" & LF & ":status: 418" & LF & "content-type: text/plain" & LF & "x-custom: a value" & LF,
               "the encoder's fields decode");
            Free (Into);
         end;

         -- Malformed blocks.
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("80"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "index 0 is malformed");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("be"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "an index past both tables");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("0085f2b24a87ff"), Result);   -- a name, then
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "Huffman padding that is not all ones");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("0084ffffffff"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "EOS inside a Huffman string");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("82" & "3fe11f"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = ":method: GET" & LF, "a size update after a field");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("3fe21f82"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "a size update past what was announced");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("0f8180808080808001"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "an integer too long");
         end;
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("000a61"), Result);
         begin
            Checks.Check (Result = Hpack.Malformed and then TEXT = "", "a string past the block's end");
         end;
         -- 30-bit codes (ASCII 10, 13 and 22) decode: the end of a "\r" in Huffman.
         declare
            Fresh : Hpack.Decoder := Hpack.New_Decoder;
            TEXT  : constant Str  := Decoded (Fresh, From_Hex ("00016184fffffff7"), Result);
         begin
            Checks.Check (Result = Hpack.Decoded and then TEXT = "a: " & CR & LF, "a 30-bit Huffman code");
         end;
      end;

   ---------------------------------------------------------------------------------------------------------------
   -- frames

   -- TODO: ta 1.7 workaround: a chain of Char & Char & Char & Str fails to resolve while Sparrow's user-defined
   -- "&" (Str_Unbound; Char) is visible. Go back to plain catenation once ta resolves it again (1.6 did).
   function Frame (Kind, Flags, Stream : Natural; Payload : Str) return Str
      is (Str'(Char'Val (Payload'Length / 65_536), Char'Val (Payload'Length / 256 mod 256),
               Char'Val (Payload'Length mod 256), Char'Val (Kind), Char'Val (Flags),
               Char'Val (Stream / 2 ** 24 mod 128), Char'Val (Stream / 2 ** 16 mod 256),
               Char'Val (Stream / 256 mod 256), Char'Val (Stream mod 256)) & Payload);

   function Four (Value : Long) return Str
      is (Char'Val (Value / 2 ** 24 mod 256) & Char'Val (Value / 2 ** 16 mod 256)
         & Char'Val (Value / 256 mod 256) & Char'Val (Value mod 256));

   function Setting (Identifier : Natural; Value : Long) return Str
      is (Char'Val (Identifier / 256) & Char'Val (Identifier mod 256) & Four (Value));

   DATA_KIND     : constant := 0; Headers_Kind : constant := 1; Priority_Kind : constant := 2; Reset_Kind : constant := 3;
   SETTINGS_KIND : constant := 4; Push_Kind : constant := 5; Ping_Kind : constant := 6; Goaway_Kind : constant := 7;
   WINDOW_KIND   : constant := 8; Continuation_Kind : constant := 9;
   END_STREAM    : constant := 1; End_Headers : constant := 4; Padded : constant := 8; Prioritised : constant := 16#20#;

   NO_ERROR_CODE   : constant := 0; Protocol : constant := 1; Flow_Control : constant := 3; Closed : constant := 5;
   FRAME_SIZE_CODE : constant := 6; Refused_Code : constant := 7; Compression : constant := 9; Calm : constant := 11;

   -- A header block of literal fields: "name" & LF & "value" & LF ...
   function Block (Lines : Str) return Str is
      Into  : Buffer;
      First : Positive := Lines'First;   -- the start of the field's name
      Name  : Natural := 0;              -- the line break after its name; 0: not seen yet
      begin
         for Index in Lines'Range loop
            if Lines (Index) = LF then
               if Name = 0 then
                  Name := Index;
               else
                  Hpack.Encode_Field (Into, Lines (First..Name - 1), Lines (Name + 1..Index - 1));
                  Name  := 0;
                  First := Index + 1;
               end if;
            end if;
         end loop;
         return Result : constant Str := Content (Into) do
            Free (Into);
         end return;
      end;

   function Get_Block (Path : Str := "/") return Str
      is (Block (":method" & LF & "GET" & LF & ":scheme" & LF & "http" & LF & ":path" & LF
              & Path & LF & ":authority" & LF & "example.com" & LF));

   function Post_Block (Extra : Str := "") return Str
      is (Block (":method" & LF & "POST" & LF & ":scheme" & LF & "http" & LF & ":path"
              & LF & "/up" & LF & ":authority" & LF & "example.com" & LF & Extra));

   -- A frame of the server's output.
   type Frame_Info is record
      Kind, Flags, Stream : Natural := 0;
      First, Last         : Natural := 0;   -- its payload in the output
   end record;
   type Frame_List is array (1..256) of Frame_Info;

   procedure Parse_Frames (Text : Str; List : out Frame_List; Count : out Natural) is
      Position : Natural := Text'First;
      begin
         Count := 0;
         while Position + 8 <= Text'Last and then Count < List'Last loop
            declare
               LENGTH : constant Natural := Char'Pos (Text (Position)) * 65_536
                  + Char'Pos (Text (Position + 1)) * 256 + Char'Pos (Text (Position + 2));
            begin
               Count := Count + 1;
               List (Count) := (Kind   => Char'Pos (Text (Position + 3)),
                           Flags  => Char'Pos (Text (Position + 4)),
                           Stream => Char'Pos (Text (Position + 5)) mod 128 * 2 ** 24
                                 + Char'Pos (Text (Position + 6)) * 2 ** 16
                                 + Char'Pos (Text (Position + 7)) * 256
                                 + Char'Pos (Text (Position + 8)),
                           First  => Position + 9,
                           Last   => Position + 8 + LENGTH);
               Position := Position + 9 + LENGTH;
            end;
         end loop;
      end;

   function Code_At (Text : Str; Position : Positive) return Natural
      is (Char'Pos (Text (Position)) * 2 ** 24 + Char'Pos (Text (Position + 1)) * 2 ** 16
         + Char'Pos (Text (Position + 2)) * 256 + Char'Pos (Text (Position + 3)));

   -- Whether Output holds a GOAWAY with Code.
   function Went_Away (Output : Buffer; Code : Natural) return Boolean is
      TEXT  : constant Str := Content (Output);
      List  : Frame_List;
      Count : Natural;
      begin
         Parse_Frames (TEXT, List, Count);
         return (for some Index in 1..Count =>
                List (Index).Kind = Goaway_Kind and then Code_At (TEXT, List (Index).First + 4) = Code);
      end;

   -- Whether Output holds a RST_STREAM for Stream with Code.
   function Was_Reset (Output : Buffer; Stream, Code : Natural) return Boolean is
      TEXT  : constant Str := Content (Output);
      List  : Frame_List;
      Count : Natural;
      begin
         Parse_Frames (TEXT, List, Count);
         return (for some Index in 1..Count =>
                List (Index).Kind = Reset_Kind and then List (Index).Stream = Stream
                and then Code_At (TEXT, List (Index).First) = Code);
      end;

   -- The frames of Kind in Output, and their payloads joined.
   -- TODO: BUG-34: in out, not out: an OUT formal is not taken as an IN OUT actual.
   procedure Frames_Of (Output     : Buffer; Kind : Natural; Count : in out Natural; Payload : in out Buffer;
                        Last_Flags : in out Natural) is
      TEXT  : constant Str := Content (Output);
      List  : Frame_List;
      Total : Natural;
   begin
      Parse_Frames (TEXT, List, Total);
      Count      := 0;
      Last_Flags := 0;
      Clear (Payload);
      for Index in 1..Total loop
         if List (Index).Kind = Kind then
            Count := Count + 1;
            Append (Payload, TEXT (List (Index).First..List (Index).Last));
            Last_Flags := List (Index).Flags;
         end if;
      end loop;
   end;

   LIMITS : constant Request_Limits := (Max_Head_Length => 4096, Max_Body_Length => 1000, others => <>);
   NOW    : constant Milliseconds   := 1_000;

   -- A session past the client's preface and SETTINGS, its output cleared.
   procedure Open (This : in out Http_2.Session; Output : in out Buffer; Client_Settings : Str := "") is
      Used : Natural;
      TEXT : constant Str := PREFACE & Frame (Settings_Kind, 0, 0, Client_Settings);
      begin
         Clear (Output);
         Start (This, LIMITS, Output);
         Receive (This, TEXT, NOW, Used, Output);
         Clear (Output);
      end;

   procedure Send (This : in out Http_2.Session; Data : Str; Output : in out Buffer) is
      Used : Natural;
      OWN  : constant Str (1..Data'Length) := Data;
      begin
         Receive (This, OWN, NOW, Used, Output);
         if Used /= Data'Length and then not Failed (This) then
            Text_IO.Put_Line ("   (" & Natural'Image (Data'Length - Used) & " bytes left unread)");
         end if;
      end;

   function Next (This : in out Http_2.Session) return Http_2.Event is
      Item : Http_2.Event;
      begin
         Next_Event (This, Item);
         return Item;
      end;

   -- The session ends the connection with Code after Data.
   procedure Expect_Goaway (Data : Str; Code : Natural; Name : Str; Client_Settings : Str := "") is
      This   : Http_2.Session;
      Output : Buffer;
      begin
         Open (This, Output, Client_Settings);
         Send (This, Data, Output);
         Checks.Check (Failed (This) and then Went_Away (Output, Code), Name);
         Free (This);
         Free (Output);
      end;

   -- The session resets Stream with Code after Data, and goes on.
   procedure Expect_Reset (Data : Str; Stream, Code : Natural; Name : Str) is
      This   : Http_2.Session;
      Output : Buffer;
      begin
         Open (This, Output);
         Send (This, Data, Output);
         Checks.Check (not Failed (This) and then Was_Reset (Output, Stream, Code), Name);
         Free (This);
         Free (Output);
      end;

   procedure Session_Tests is
      This   : Http_2.Session;
      Output : Buffer;
      Into   : Buffer;
      Item   : Http_2.Event;
      Count  : Natural;
      Flags  : Natural;
      begin
         -- The server's preface: SETTINGS, then a connection window update.
         Start (This, LIMITS, Output);
         declare
            List  : Frame_List;
            Total : Natural;
         begin
            Parse_Frames (Content (Output), List, Total);
            Checks.Check (Total = 2 and then List (1).Kind = Settings_Kind and then List (2).Kind = Window_Kind,
               "the server's preface: SETTINGS and WINDOW_UPDATE");
         end;
         Free (This);

         -- A GET: one HEADERS frame with END_STREAM.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 1, Get_Block ("/a?b=c")), Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Request_Ready and then Item.Stream = 1, "a GET is a whole request at once");
         Take_Request (This, Item.Place, Into);
         Checks.Equal (Content (Into), "GET /a?b=c HTTP/1.1" & CRLF & "Host: example.com" & CRLF & CRLF,
            "in HTTP/1.1 form, :authority as Host");

         -- The answer: HEADERS, then DATA as the window allows.
         Clear (Output);
         declare
            Body_Text : Buffer;
         begin
            Append (Body_Text, "hello");
            Respond (This, Item.Place, 200, "Content-Type: text/plain" & CRLF & "Connection: close" & CRLF, Body_Text,
                  5, Finished => True, Output => Output);
            Fill (This, Output, 65_536);
            declare
               Payload : Buffer;
               Table   : Hpack.Decoder := Hpack.New_Decoder;
               Result  : Hpack.Outcome;
            begin
               Frames_Of (Output, Headers_Kind, Count, Payload, Flags);
               Checks.Equal (Decoded (Table, Content (Payload), Result),
                  ":status: 200" & LF & "content-type: text/plain" & LF & "content-length: 5" & LF,
                  "the response's head, lower case, without Connection");
               Frames_Of (Output, Data_Kind, Count, Payload, Flags);
               Checks.Check (Content (Payload) = "hello" and then Flags = End_Stream, "the body, ending the stream");
               Free (Payload);
            end;
         end;
         Checks.Check (Open_Streams (This) = 0, "the stream is closed");

         -- PING is echoed; SETTINGS are acknowledged.
         Clear (Output);
         Send (This, Frame (Ping_Kind, 0, 0, "12345678") & Frame (Settings_Kind, 0, 0, Setting (4, 100)), Output);
         Frames_Of (Output, Ping_Kind, Count, Into, Flags);
         Checks.Check (Count = 1 and then Flags = 1 and then Content (Into) = "12345678", "PING is echoed");
         Frames_Of (Output, Settings_Kind, Count, Into, Flags);
         Checks.Check (Count = 1 and then Flags = 1, "SETTINGS are acknowledged");
         Free (This);

         -- A POST with a body in two DATA frames, one padded.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Headers, 3, Post_Block ("content-length" & LF & "11" & LF))
            & Frame (Data_Kind, 0, 3, "hello"), Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Head_Ready and then Head (This, Item.Place) =
               "POST /up HTTP/1.1" & CRLF & "Host: example.com" & CRLF & "content-length: 11" & CRLF,
              "a request with a body: its head first");
         Buffer_Body (This, Item.Place, Output);
         Send (This, Frame (Data_Kind, End_Stream + Padded, 3, Str'(Char'Val (3) & " world" & "pad")), Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Request_Ready, "then the whole request");
         Take_Request (This, Item.Place, Into);
         Checks.Equal (Content (Into), "POST /up HTTP/1.1" & CRLF & "Host: example.com" & CRLF & "content-length: 11" & CRLF
                         & "Content-Length: 11" & CRLF & CRLF & "hello world", "its body, padding dropped");
         Free (This);

         -- Cookies are joined; trailers end the request and are dropped.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Headers, 1,
                      Post_Block ("cookie" & LF & "a=1" & LF & "cookie" & LF & "b=2" & LF))
             & Frame (Data_Kind, 0, 1, "x")
             & Frame (Headers_Kind, End_Stream + End_Headers, 1, Block ("x-trailer" & LF & "1" & LF)),
             Output);
         Item := Next (This);
         Buffer_Body (This, Item.Place, Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Request_Ready, "trailers end the request");
         Take_Request (This, Item.Place, Into);
         Checks.Equal (Content (Into), "POST /up HTTP/1.1" & CRLF & "Host: example.com" & CRLF & "Cookie: a=1; b=2" & CRLF
                         & "Content-Length: 1" & CRLF & CRLF & "x", "cookies joined (RFC 9113 8.2.3)");
         Free (This);

         -- A header block in CONTINUATION frames.
         Open (This, Output);
         declare
            WHOLE : constant Str := Get_Block;
         begin
            Send (This, Frame (Headers_Kind, End_Stream, 1, WHOLE (WHOLE'First..WHOLE'First + 4))
               & Frame (Continuation_Kind, 0, 1, WHOLE (WHOLE'First + 5..WHOLE'First + 9))
               & Frame (Continuation_Kind, End_Headers, 1, WHOLE (WHOLE'First + 10..WHOLE'Last)), Output);
            Checks.Check (Next (This).Kind = Request_Ready, "a header block in CONTINUATION frames");
         end;
         Free (This);

         -- Flow control: the client's window holds the body back.
         Open (This, Output, Client_Settings => Setting (4, 3));
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 1, Get_Block), Output);
         Item := Next (This);
         Clear (Output);
         declare
            Body_Text : Buffer;
         begin
            Append (Body_Text, "abcdefgh");
            Respond (This, Item.Place, 200, "", Body_Text, 8, Finished => True, Output => Output);
         end;
         Fill (This, Output, 65_536);
         Frames_Of (Output, Data_Kind, Count, Into, Flags);
         Checks.Check (Content (Into) = "abc" and then Flags = 0, "only what the stream's window allows");
         Clear (Output);
         Send (This, Frame (Window_Kind, 0, 1, Four (100)), Output);
         Fill (This, Output, 65_536);
         Frames_Of (Output, Data_Kind, Count, Into, Flags);
         Checks.Check (Content (Into) = "defgh" and then Flags = End_Stream, "the rest after WINDOW_UPDATE");
         Free (This);

         -- An event stream: open after its head, data as it is pushed, then its end.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 1, Get_Block ("/events")), Output);
         Item := Next (This);
         declare
            First_Piece : Buffer;
         begin
            Append (First_Piece, "data: 1" & LF & LF);
            Respond (This, Item.Place, 200, "Content-Type: text/event-stream" & CRLF, First_Piece, -1,
                  Finished => False, Output => Output);
         end;
         Push (This, Item.Place, "data: 2" & LF & LF);
         Clear (Output);
         Fill (This, Output, 65_536);
         Frames_Of (Output, Data_Kind, Count, Into, Flags);
         Checks.Check (Content (Into) = "data: 1" & LF & LF & "data: 2" & LF & LF and then Flags = 0
            and then Open_Streams (This) = 1, "an event stream stays open");
         Finish (This, Item.Place);
         Clear (Output);
         Fill (This, Output, 65_536);
         Frames_Of (Output, Data_Kind, Count, Into, Flags);
         Checks.Check (Count = 1 and then Flags = End_Stream and then Open_Streams (This) = 0, "and ends");
         Free (This);

         -- Limits: a body past Max_Body_Length is refused with 413, a head past Max_Head_Length with 431.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Headers, 1, Post_Block), Output);
         Item := Next (This);
         Buffer_Body (This, Item.Place, Output);
         Send (This, Frame (Data_Kind, End_Stream, 1, (1..1001 => 'x')), Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Refused and then Item.Status = 413, "a body too long: 413");
         Free (This);
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Headers, 1, Post_Block ("content-length" & LF & "5000" & LF)),
            Output);
         Item := Next (This);
         Buffer_Body (This, Item.Place, Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Refused and then Item.Status = 413, "a declared length too long: 413 at once");
         Free (This);
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 1,
                      Block (":method" & LF & "GET" & LF & ":scheme" & LF & "http" & LF
                           & ":path" & LF & "/" & LF & "x-big" & LF & (1..5000 => 'b')
                           & LF)), Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Refused and then Item.Status = 431 and then not Failed (This), "a head too large: 431");
         Free (This);

         -- A stream the client resets after the server heard of it.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 1, Get_Block), Output);
         Item := Next (This);
         Send (This, Frame (Reset_Kind, 0, 1, Four (8)), Output);
         Item := Next (This);
         Checks.Check (Item.Kind = Stream_Reset and then Item.Stream = 1 and then Open_Streams (This) = 0,
            "a reset the server is told of");
         Free (This);

         -- More streams than announced are refused.
         Open (This, Output);
         for Index in 1..Max_Streams + 1 loop
            Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 2 * Index - 1, Get_Block), Output);
         end loop;
         Checks.Check (Was_Reset (Output, 2 * Max_Streams + 1, Refused_Code) and then not Failed (This),
            "stream" & Image (Long (MAX_STREAMS + 1)) & ": REFUSED_STREAM");
         Free (This);

         -- Graceful shutdown.
         Open (This, Output);
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 1, Get_Block), Output);
         Go_Away (This, Output);
         Checks.Check (Went_Away (Output, No_Error_Code) and then Going_Away (This), "GOAWAY on shutdown");
         Clear (Output);
         Send (This, Frame (Headers_Kind, End_Stream + End_Headers, 3, Get_Block), Output);
         Checks.Check (Was_Reset (Output, 3, Refused_Code), "no new streams after it");
         Free (This);
         Free (Output);
         Free (Into);
      end;

   -- The cases of h2spec that end a stream or the connection, by RFC 9113 section.
   procedure Error_Tests is
      GET : constant Str := Get_Block;
      begin
         -- 3.4 and 3.5: the preface.
         declare
            This   : Http_2.Session;
            Output : Buffer;
            Used   : Natural;
         begin
            Start (This, LIMITS, Output);
            Receive (This, "GET / HTTP/1.1" & CRLF & CRLF & "0123456789", NOW, Used, Output);
            Checks.Check (Failed (This) and then Went_Away (Output, Protocol), "3.5: not the preface");
            Free (This);
            Free (Output);
         end;
         declare
            This   : Http_2.Session;
            Output : Buffer;
            Used   : Natural;
         begin
            Start (This, LIMITS, Output);
            Receive (This, PREFACE & Frame (Ping_Kind, 0, 0, "12345678"), NOW, Used, Output);
            Checks.Check (Failed (This) and then Went_Away (Output, Protocol), "3.4: the preface must end with SETTINGS");
            Free (This);
            Free (Output);
         end;

         -- 4.1: unknown frame types and flags are ignored.
         declare
            This   : Http_2.Session;
            Output : Buffer;
         begin
            Open (This, Output);
            Send (This, Frame (16#33#, 16#FF#, 0, "ignored") & Frame (Ping_Kind, 16#F0#, 0, "12345678"), Output);
            Checks.Check (not Failed (This), "4.1: an unknown frame type and unknown flags");
            Free (This);
            Free (Output);
         end;

         -- 4.2: frame sizes.
         Expect_Goaway (Frame (Data_Kind, 0, 1, (1..16_385 => 'x')), Frame_Size_Code, "4.2: a frame past 16384");
         Expect_Goaway (Frame (Ping_Kind, 0, 0, "1234567"), Frame_Size_Code, "6.7: PING of 7 bytes");
         Expect_Goaway (Frame (Settings_Kind, 0, 0, "12345"), Frame_Size_Code, "6.5: SETTINGS not of 6-byte entries");
         Expect_Goaway (Frame (Settings_Kind, 1, 0, Setting (4, 1)), Frame_Size_Code, "6.5: an ACK with a payload");
         Expect_Goaway (Frame (Reset_Kind, 0, 1, "123"), Frame_Size_Code, "6.4: RST_STREAM of 3 bytes");
         Expect_Goaway (Frame (Window_Kind, 0, 0, "123"), Frame_Size_Code, "6.9: WINDOW_UPDATE of 3 bytes");
         Expect_Reset (Frame (Priority_Kind, 0, 1, "1234"), 1, Frame_Size_Code, "6.3: PRIORITY of 4 bytes");

         -- 4.3: the header compression.
         Expect_Goaway (Frame (Headers_Kind, End_Stream + End_Headers, 1, From_Hex ("be")), Compression,
                   "4.3: a block that does not decode");

         -- 5.1: stream states.
         Expect_Goaway (Frame (Data_Kind, 0, 1, "x"), Protocol, "5.1: DATA on an idle stream");
         Expect_Goaway (Frame (Reset_Kind, 0, 1, Four (8)), Protocol, "5.1: RST_STREAM on an idle stream");
         Expect_Goaway (Frame (Window_Kind, 0, 1, Four (1)), Protocol, "5.1: WINDOW_UPDATE on an idle stream");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1, GET) & Frame (Data_Kind, 0, 1, "x"), 1, Closed,
                   "5.1: DATA after END_STREAM");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1, GET)
                   & Frame (Headers_Kind, End_Stream + End_Headers, 1, GET), 1, Closed,
                   "5.1: HEADERS after END_STREAM");
         Expect_Goaway (Frame (Headers_Kind, End_Stream + End_Headers, 5, GET)
                   & Frame (Headers_Kind, End_Stream + End_Headers, 3, GET), Closed,
                   "5.1.1: a stream number lower than one already used");
         Expect_Goaway (Frame (Headers_Kind, End_Stream + End_Headers, 2, GET), Protocol, "5.1.1: an even stream");

         -- 5.3: priorities.
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers + Prioritised, 1, Four (1) & "x" & GET), 1,
                   Protocol, "5.3.1: HEADERS depending on its own stream");
         Expect_Reset (Frame (Priority_Kind, 0, 1, Four (1) & "x"), 1, Protocol,
                   "5.3.1: PRIORITY depending on its own stream");

         -- 5.5: an unknown frame in a header block.
         Expect_Goaway (Frame (Headers_Kind, End_Stream, 1, GET) & Frame (16#33#, 0, 1, ""), Protocol,
                   "5.5: an unknown frame in a header block");

         -- 6.1 and 6.2: padding, stream 0.
         Expect_Goaway (Frame (Data_Kind, 0, 0, "x"), Protocol, "6.1: DATA on stream 0");
         Expect_Goaway (Frame (Headers_Kind, End_Headers, 1, Post_Block) & Frame (Data_Kind, Padded, 1, Str'(Char'Val (5) & "abc")),
                       Protocol, "6.1: padding as long as the payload");
         Expect_Goaway (Frame (Headers_Kind, End_Stream + End_Headers, 0, GET), Protocol, "6.2: HEADERS on stream 0");
         Expect_Goaway (Frame (Headers_Kind, End_Stream + End_Headers + Padded, 1, Char'Val (200) & GET), Protocol,
                   "6.2: padding past the payload");

         -- 6.4, 6.5, 6.6, 6.7, 6.8.
         Expect_Goaway (Frame (Reset_Kind, 0, 0, Four (8)), Protocol, "6.4: RST_STREAM on stream 0");
         Expect_Goaway (Frame (Settings_Kind, 0, 1, ""), Protocol, "6.5: SETTINGS on a stream");
         Expect_Goaway (Frame (Settings_Kind, 0, 0, Setting (2, 2)), Protocol, "6.5.2: ENABLE_PUSH of 2");
         Expect_Goaway (Frame (Settings_Kind, 0, 0, Setting (4, 2 ** 31)), Flow_Control,
                   "6.5.2: INITIAL_WINDOW_SIZE past 2^31-1");
         Expect_Goaway (Frame (Settings_Kind, 0, 0, Setting (5, 16_383)), Protocol, "6.5.2: MAX_FRAME_SIZE below 16384");
         Expect_Goaway (Frame (Settings_Kind, 0, 0, Setting (5, 2 ** 24)), Protocol, "6.5.2: MAX_FRAME_SIZE past 2^24-1");
         Expect_Goaway (Frame (Push_Kind, End_Headers, 1, Four (2) & GET), Protocol, "6.6: a client's PUSH_PROMISE");
         Expect_Goaway (Frame (Ping_Kind, 0, 1, "12345678"), Protocol, "6.7: PING on a stream");
         Expect_Goaway (Frame (Goaway_Kind, 0, 1, Four (0) & Four (0)), Protocol, "6.8: GOAWAY on a stream");

         -- 6.9: windows.
         Expect_Goaway (Frame (Window_Kind, 0, 0, Four (0)), Protocol, "6.9: a connection increment of 0");
         Expect_Reset (Frame (Headers_Kind, End_Headers, 1, Post_Block) & Frame (Window_Kind, 0, 1, Four (0)), 1, Protocol,
                   "6.9: a stream increment of 0");
         Expect_Goaway (Frame (Window_Kind, 0, 0, Four (2 ** 31 - 1)), Flow_Control,
                   "6.9.1: a connection window overflow");
         Expect_Reset (Frame (Headers_Kind, End_Headers, 1, Post_Block) & Frame (Window_Kind, 0, 1, Four (2 ** 31 - 1)), 1,
                   Flow_Control, "6.9.1: a stream window overflow");
         Expect_Goaway (Frame (Headers_Kind, End_Headers, 1, Post_Block)
                   & Frame (Window_Kind, 0, 1, Four (1))
                   & Frame (Settings_Kind, 0, 0, Setting (4, 2 ** 31 - 1)), Flow_Control,
                   "6.9.2: SETTINGS that would push a stream's window past 2^31-1");

         -- 6.10: CONTINUATION.
         Expect_Goaway (Frame (Continuation_Kind, End_Headers, 1, GET), Protocol, "6.10: CONTINUATION without HEADERS");
         Expect_Goaway (Frame (Headers_Kind, End_Stream, 1, GET) & Frame (Continuation_Kind, End_Headers, 3, ""), Protocol,
                   "6.10: CONTINUATION on another stream");
         Expect_Goaway (Frame (Headers_Kind, End_Stream, 1, GET) & Frame (Data_Kind, 0, 1, "x"), Protocol,
                   "6.10: DATA in a header block");

         -- 8.1: malformed requests.
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Block (":method" & LF & "GET" & LF & ":scheme" & LF & "http" & LF
                            & "X-Upper" & LF & "1" & LF & ":path" & LF & "/" & LF)),
                   1, Protocol, "8.2: an upper-case name");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Block (":method" & LF & "GET" & LF & ":scheme" & LF & "http" & LF
                            & "x" & LF & "1" & LF & ":path" & LF & "/" & LF)),
                   1, Protocol, "8.3: a pseudo-header field after a regular one");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Block (":method" & LF & "GET" & LF & ":scheme" & LF & "http" & LF)),
                   1, Protocol, "8.3.1: no :path");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Get_Block & Block (":status" & LF & "200" & LF)),
                   1, Protocol, "8.3: a response's pseudo-header field");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Block (":method" & LF & "GET" & LF & ":method" & LF & "GET" & LF
                            & ":scheme" & LF & "http" & LF & ":path" & LF & "/" & LF)),
                   1, Protocol, "8.3.1: :method twice");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Get_Block & Block ("connection" & LF & "keep-alive" & LF)),
                   1, Protocol, "8.2.2: a connection-specific field");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Get_Block & Block ("te" & LF & "gzip" & LF)),
                   1, Protocol, "8.2.2: TE other than trailers");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Get_Block & Block ("x" & LF & "a" & CR & LF & "b" & LF)),
                   1, Protocol, "8.2.1: a line break in a value");
         Expect_Reset (Frame (Headers_Kind, End_Stream + End_Headers, 1,
                       Get_Block & Block ("host" & LF & "other.example" & LF)),
                   1, Protocol, "8.3.1: Host that differs from :authority");
         Expect_Reset (Frame (Headers_Kind, End_Headers, 1, Post_Block ("content-length" & LF & "1" & LF))
                   & Frame (Data_Kind, End_Stream, 1, "ab"), 1, Protocol,
                   "8.1.1: a body longer than its content-length");
         Expect_Reset (Frame (Headers_Kind, End_Headers, 1, Post_Block ("content-length" & LF & "3" & LF))
                   & Frame (Data_Kind, End_Stream, 1, "ab"), 1, Protocol,
                   "8.1.1: a body shorter than its content-length");
         Expect_Reset (Frame (Headers_Kind, End_Headers, 1, Post_Block)
                   & Frame (Headers_Kind, End_Headers, 1, Block ("x" & LF & "1" & LF)), 1, Protocol,
                   "8.1: trailers that do not end the stream");

         -- Abuse: rapid reset, and a header block past every limit.
         declare
            Flood : Buffer;
         begin
            for Index in 1..300 loop
               Append (Flood, Frame (Headers_Kind, End_Headers, 2 * Index - 1, Post_Block)
                     & Frame (Reset_Kind, 0, 2 * Index - 1, Four (8)));
            end loop;
            Expect_Goaway (Content (Flood), Calm, "CVE-2023-44487: streams opened and reset, fast");
            Clear (Flood);
            Append (Flood, Frame (Headers_Kind, 0, 1, GET));
            for Index in 1..10 loop
               Append (Flood, Frame (Continuation_Kind, 0, 1, (1..1000 => 'x')));
            end loop;
            Expect_Goaway (Content (Flood), Calm, "CVE-2024-27316: CONTINUATION without end");
            Free (Flood);
         end;
      end;

   ---------------------------------------------------------------------------------------------------------------
   -- a live server

   PORT           : constant Port_Number := 18_479;
   Routes         : Sparrow.Http.Router (16);
   Server_Context : aliased Tls_Context;

   task type Server_Task is
      entry Start (Secure : Boolean);
      entry Finished (Problem : out Boolean);
   end;

   task body Server_Task is
      Use_Tls : Boolean;
      Failed  : Boolean := False;
      begin
         accept Start (Secure : Boolean) do
            Use_Tls := Secure;
         end;
         begin
            Sparrow.Http.Run
               (Settings => (Port => PORT, Reactors => 2, Workers => 3, Catch_Signals => False, Access_Log => False,
                        Limits => (Max_Body_Length => 4 * 1_048_576, others => <>), others => <>),
               Routes   => Routes,
               Security => (if Use_Tls then Server_Context'Access else null));
         exception
            when Problem : others =>
               Text_IO.Put_Line ("server: " & Ada.Exceptions.Exception_Message (Problem));
               Failed := True;
         end;
         accept Finished (Problem : out Boolean) do
            Problem := Failed;
         end;
      end;

   procedure Await_Server is
      Socket  : Descriptor;
      Failure : Error;
      begin
         for Attempt in 1..200 loop
            Connect (LOOPBACK, PORT, Socket, Failure);
            if Succeeded (Failure) then
               Close (Socket);
               return;
            end if;
            Sleep (10);
         end loop;
      end;

   -- Through the curl program, whose HTTP/2 is nghttp2's: an implementation independent of this one. Skipped
   -- where curl is missing or built without HTTP/2.
   SCRATCH : constant Str := "obj/curl-";

   -- No GNAT.OS_Lib here: the C library runs curl through the shell, and Sparrow's files read what it wrote.
   function C_System (Command : Interfaces.C.char_array) return Interfaces.C.int
      with Import, Convention => C, External_Name => "system";

   function Shell (Command : Str) return Boolean is
      use type Interfaces.C.int;
      begin
         return C_System (Interfaces.C.To_C (To_String (Command))) = 0;
      end;

   -- Text in single quotes, for the shell.
   function Quoted (Text : Str) return Str is
      Result : Str_Unbound := To_Str_Unbound ("'");
      begin
         for Item of Text loop
            if Item = ''' then
               Append (Result, "'\''");
            else
               Append (Result, Item);
            end if;
         end loop;
         Append (Result, ''');
         return To_Str (Result);
      end;

   function File_Text (Name : Str) return Str is
      begin
         if not Sparrow.Exists (Name) then
            return "";
         end if;
         declare
            Text : Str (1..Natural (Sparrow.Size (Name)));
            GOT  : constant Natural := Read_Part (Name, 0, Text'Address, Text'Length);
         begin
            return Text (1..GOT);
         end;
      end;

   procedure Write_Whole_File (Name, Text : Str) is
      File : File_Handle := Create_File (Name);
      begin
         Sparrow.Write_File (File, Text);
         Close_File (File);
      end;

   -- This process's open descriptors, once a second has let the server close what its clients closed.
   function Open_Descriptors return Natural is
      Count : Long;
      Valid : Boolean;
      begin
         if not Shell ("sleep 1; ls /proc/$PPID/fd | wc -l | tr -d ' \n' > " & SCRATCH & "descriptors") then return 0; end if;
         Parse_Decimal (File_Text (SCRATCH & "descriptors"), Count, Valid);
         return (if Valid then Natural (Count) else 0);
      end;

   function Curl_Has_Http_2 return Boolean
      is (Shell ("curl --version > " & SCRATCH & "version 2>&1")
          and then Sparrow.Index (File_Text (SCRATCH & "version"), " HTTP2") > 0);

   type Curl_Answer is record
      Status  : Natural := 0;
      Version : Str_Unbound;   -- as curl names it: "2", "1.1"
      Head    : Str_Unbound;
      Content : Str_Unbound;
   end record;

   -- Extra: more arguments, quoted for the shell.
   function Curl (Url : Str; Secure : Boolean; Extra : Str := ""; Http_2 : Boolean := True) return Curl_Answer is
      COMMAND : constant Str :=
         "curl -s --max-time 30 --cacert data/cert.pem "
         & (if not Http_2 then "--http1.1" elsif Secure then "--http2" else "--http2-prior-knowledge")
         & " -o " & SCRATCH & "content -D " & SCRATCH & "head -w '%{http_code} %{http_version}' " & Extra & " "
         & Quoted (Url) & " > " & SCRATCH & "written";
      Result  : Curl_Answer;
      begin
         if Sparrow.Exists (SCRATCH & "content") then
            Sparrow.Delete_File (SCRATCH & "content");
         end if;
         if Sparrow.Exists (SCRATCH & "head") then
            Sparrow.Delete_File (SCRATCH & "head");
         end if;
         if Shell (COMMAND) then
            declare
               WRITTEN : constant Str     := File_Text (SCRATCH & "written");
               SPACE   : constant Natural := Sparrow.Index (WRITTEN, " ");
               Status  : Long;
               Valid   : Boolean;
            begin
               if SPACE > WRITTEN'First then
                  Parse_Decimal (WRITTEN (WRITTEN'First..SPACE - 1), Status, Valid);
                  Result.Status  := (if Valid then Natural (Status) else 0);
                  Result.Version := To_Str_Unbound (WRITTEN (SPACE + 1..WRITTEN'Last));
               end if;
            end;
            Result.Head    := To_Str_Unbound (File_Text (SCRATCH & "head"));
            Result.Content := To_Str_Unbound (File_Text (SCRATCH & "content"));
         end if;
         return Result;
      end;

   -- Whether Head has the header line Name (lower case, as HTTP/2 sends it), with a value.
   function Has_Header (Head : Str_Unbound; Name : Str) return Boolean
      is (Sparrow.Index (To_Str (Head), LF & Name & ": ") > 0);

   procedure Client_Tests (Secure : Boolean) is
      BASE   : constant Str := (if Secure then "https" else "http") & "://localhost:18479";
      KIND   : constant Str := (if Secure then " (TLS, ALPN)" else " (prior knowledge)");
      Answer : Curl_Answer;
      begin
         if not Curl_Has_Http_2 then
            Text_IO.Put_Line ("skipped: HTTP/2 through the curl program, which is missing or has no HTTP/2");
            return;
         end if;
         Answer := Curl (BASE & "/hello", Secure);
         Checks.Check (Answer.Status = 200 and then To_Str (Answer.Content) = "hello" and then To_Str (Answer.Version) = "2",
            "a GET over HTTP/2" & KIND);
         Answer := Curl (BASE & "/who/ada", Secure);
         Checks.Check (To_Str (Answer.Content) = "worker ada" and then Has_Header (Answer.Head, "content-type"),
            "a worker's answer" & KIND);
         Answer := Curl (BASE & "/nowhere", Secure);
         Checks.Check (Answer.Status = 404, "404" & KIND);
         declare
            Large : Str (1..3_000_000);
            DATA  : constant Str := "--data-binary @" & SCRATCH & "large";
         begin
            for Index in Large'Range loop
               Large (Index) := Char'Val (Index * 7 mod 256);
            end loop;
            Write_Whole_File (SCRATCH & "large", Large);
            Answer := Curl (BASE & "/echo", Secure, DATA);
            Checks.Check (Answer.Status = 200 and then To_Str (Answer.Content) = Large, "3 MB each way, past both windows" & KIND);
            Answer := Curl (BASE & "/upload", Secure, DATA);
            Checks.Check (Answer.Status = 200 and then Length (Answer.Content) > 8
               and then Slice (Answer.Content, 1, 8) = "3000000 ",
               "a streamed upload, read as it comes" & KIND);
            Answer := Curl (BASE & "/obj/curl-large", Secure);
            Checks.Check (Answer.Status = 200 and then To_Str (Answer.Content) = Large, "a 3 MB file, sent in pieces" & KIND);
            Answer := Curl (BASE & "/obj/curl-large", Secure, Http_2 => False);
            Checks.Check (Answer.Status = 200 and then To_Str (Answer.Content) = Large,
               "a 3 MB file, sent in pieces over HTTP/1.1" & KIND);
            Answer := Curl (BASE & "/obj/curl-large", Secure, "-H 'Range: bytes=65530-200000'");
            Checks.Check (Answer.Status = 206 and then To_Str (Answer.Content) = Large (65_531..200_001),
               "a range across pieces" & KIND);
            Answer := Curl (BASE & "/obj/curl-large", Secure, "-I", Http_2 => False);
            Checks.Check (Answer.Status = 200 and then Sparrow.Index (To_Str (Answer.Head), "Content-Length: 3000000") > 0,
               "HEAD of a file: its whole length" & KIND);
            declare
               BEFORE : constant Natural := Open_Descriptors;
            begin
               Write_Whole_File (SCRATCH & "shrink", Large (1..2_000_000));
               Answer := Curl (BASE & "/shrink", Secure, Http_2 => False);
               Checks.Check (Length (Answer.Content) < 2_000_000, "a file that shrinks while sent ends its connection" & KIND);
               Write_Whole_File (SCRATCH & "shrink", Large (1..2_000_000));
               Answer := Curl (BASE & "/shrink", Secure);
               Checks.Check (Length (Answer.Content) < 2_000_000, "a file that shrinks while sent, over HTTP/2" & KIND);
               Answer := Curl (BASE & "/obj/curl-large", Secure, "--limit-rate 200K --max-time 1");
               Checks.Check (Length (Answer.Content) < Large'Length, "a download given up halfway" & KIND);
               Answer := Curl (BASE & "/hello", Secure);
               Checks.Check (Answer.Status = 200 and then BEFORE > 0 and then Open_Descriptors = BEFORE,
                  "after those, the server still answers and holds no file open" & KIND);
            end;
            declare
               STYLE : constant Str := (1..20_000 => 'a') & "{color:red}";
            begin
               Write_Whole_File (SCRATCH & "style.css", STYLE);
               Answer := Curl (BASE & "/obj/curl-style.css", Secure, "--compressed");
               Checks.Check (Answer.Status = 200 and then Has_Header (Answer.Head, "content-encoding")
                  and then To_Str (Answer.Content) = STYLE, "a small static file is gzipped on the way" & KIND);
            end;
         end;
         Answer := Curl (BASE & "/count", Secure);
         Checks.Check (To_Str (Answer.Content) = "one;two;three;", "a streamed response, pushes held until its head" & KIND);
         declare
         begin
            Answer := Curl (BASE & "/text", Secure, "--compressed");
            Checks.Check (Answer.Status = 200 and then Has_Header (Answer.Head, "content-encoding")
               and then To_Str (Answer.Content) = Long_Text, "a gzip response" & KIND);
         end;
         declare
         begin
            Answer := Curl (BASE & "/files/cert.pem", Secure, "-H 'Range: bytes=2-5'");
            Checks.Check (Answer.Status = 206 and then To_Str (Answer.Content) = "---B" and then Has_Header (Answer.Head, "content-range"),
               "a range" & KIND);
         end;
         Answer := Curl (BASE & "/hello", Secure, Http_2 => False);
         Checks.Check (Answer.Status = 200 and then To_Str (Answer.Version) = "1.1", "HTTP/1.1 still, on the same port" & KIND);
      end;

   -- Many streams at once on one connection, from a client of a few lines: their answers come back each on
   -- its own stream, however they interleave; a stream reset meanwhile does not disturb the others.
   procedure Multiplexing_Tests is
      Socket     : Descriptor;
      Failure    : Error;
      Count      : Integer;
      Request    : Buffer;
      Received   : Buffer;
      STREAMS    : constant := 60;
      Done       : array (1..STREAMS) of Boolean := (others => False);
      Bodies     : array (1..STREAMS) of Buffer;
      Ended      : Natural := 0;
      Reset_Seen : Boolean := False;
      begin
         Connect (LOOPBACK, PORT, Socket, Failure, Timeout => 5_000);
         Append (Request, PREFACE & Frame (Settings_Kind, 0, 0, ""));
         for Index in 1..STREAMS loop
            Append (Request, Frame (Headers_Kind, End_Stream + End_Headers, 2 * Index - 1,
                            Get_Block ((if Index mod 3 = 0 then "/hello" elsif Index = 7 then "/slow/x"
                                    else "/who/n" & Image (Long (Index))))));
         end loop;
         Append (Request, Frame (Reset_Kind, 0, 13, Four (8)));   -- stream 13 (/slow) is cancelled
         Send (Socket, Content (Request), Count, Failure);
         Free (Request);

         -- Read frames until every stream but the cancelled one has ended (or the server stops answering).
         while Ended < STREAMS - 1 loop
            declare
               Part : Str (1..65_536);
            begin
               Receive (Socket, Part, Count, Failure);
               exit when Count <= 0;
               Append (Received, Part (1..Count));
            end;
            loop
               declare
                  TEXT   : constant Str := Content (Received);
                  Length : Natural;
               begin
                  exit when TEXT'Length < 9;
                  Length := Char'Pos (TEXT (1)) * 65_536 + Char'Pos (TEXT (2)) * 256 + Char'Pos (TEXT (3));
                  exit when TEXT'Length < 9 + Length;
                  declare
                     KIND   : constant Natural := Char'Pos (TEXT (4));
                     FLAGS  : constant Natural := Char'Pos (TEXT (5));
                     STREAM : constant Natural := Char'Pos (TEXT (8)) * 256 + Char'Pos (TEXT (9));
                     INDEX  : constant Natural := (STREAM + 1) / 2;
                  begin
                     if KIND = Data_Kind and then INDEX in 1..STREAMS then
                        Append (Bodies (INDEX), TEXT (10..9 + Length));
                        if FLAGS mod 2 = 1 then
                           Done (INDEX) := True;
                           Ended        := Ended + 1;
                        end if;
                     elsif KIND = Reset_Kind or else KIND = Goaway_Kind then
                        Reset_Seen := True;
                     end if;
                     Consume (Received, 9 + Length);
                  end;
               end;
            end loop;
         end loop;
         Close (Socket);

         Checks.Check (Ended = STREAMS - 1 and then not Done (7) and then not Reset_Seen,
            Image (Long (STREAMS)) & " streams at once, one cancelled: the rest answered");
         Checks.Check ((for all Index in 1..STREAMS =>
                Index = 7
                or else Content (Bodies (Index)) =
                     (if Index mod 3 = 0 then "hello" else "worker n" & Image (Long (Index)))),
              "each answer on its own stream");
         for Item of Bodies loop
            Free (Item);
         end loop;
         Free (Received);
      end;

   procedure Live_Tests is
      Server  : Server_Task;
      Problem : Boolean;
      begin
         Sparrow.Http.Add (Routes, Get, "/hello", Hello'Access, Sparrow.Http.On_Reactor);
         Sparrow.Http.Add (Routes, Get, "/who/:name", Who'Access);
         Sparrow.Http.Add (Routes, Get, "/slow/:name", Slow'Access);
         Sparrow.Http.Add (Routes, Post, "/echo", Echo'Access);
         Sparrow.Http.Add (Routes, Get, "/count", Count_Up'Access);
         Sparrow.Http.Add (Routes, Get, "/text", Long_Text_Route'Access);
         Sparrow.Http.Add (Routes, Get, "/files/*file", Sparrow.Http.Folder ("data"));
         Sparrow.Http.Add (Routes, Get, "/obj/*file", Sparrow.Http.Folder ("obj"));
         Sparrow.Http.Add (Routes, Get, "/shrink", Shrinking_File'Access);
         Sparrow.Http.Add (Routes, Post, "/upload", Upload_Sum'Access,
                           Body_Mode => Sparrow.Http.Streamed);

         Server.Start (Secure => False);
         Await_Server;
         Client_Tests (Secure => False);
         Multiplexing_Tests;
         Sparrow.Http.Stop;
         Server.Finished (Problem);
         Checks.Check (not Problem, "the plain server stops cleanly");

         Open_Tls (Server_Context, "data/cert.pem", "data/key.pem");
         declare
            Secure_Server : Server_Task;
         begin
            Secure_Server.Start (Secure => True);
            Await_Server;
            Client_Tests (Secure => True);
            Sparrow.Http.Stop;
            Secure_Server.Finished (Problem);
            Checks.Check (not Problem, "the TLS server stops cleanly");
         end;
      end;

   procedure Run is
      begin
         Hpack_Tests;
         Session_Tests;
         Error_Tests;
         Live_Tests;
      end;

end;
