with Ada.Containers;
with Interfaces;
with System;

package Sparrow is

   pragma Elaborate_Body;

   ----------
   -- Char --
   ----------

   type Char is (NUL,       SOH,       STX,       ETX,       EOT,       ENQ,       ACK,       BEL,
                 BS,        HT,        LF,        VT,        FF,        CR,        SO,        SI,
                 DLE,       DC1,       DC2,       DC3,       DC4,       NAK,       SYN,       ETB,
                 CAN,       EM,        SUB,       ESC,       FS,        GS,        RS,        US,
                 ' ',       '!',       '"',       '#',       '$',       '%',       '&',       ''',
                 '(',       ')',       '*',       '+',       ',',       '-',       '.',       '/',
                 '0',       '1',       '2',       '3',       '4',       '5',       '6',       '7',
                 '8',       '9',       ':',       ';',       '<',       '=',       '>',       '?',
                 '@',       'A',       'B',       'C',       'D',       'E',       'F',       'G',
                 'H',       'I',       'J',       'K',       'L',       'M',       'N',       'O',
                 'P',       'Q',       'R',       'S',       'T',       'U',       'V',       'W',
                 'X',       'Y',       'Z',       '[',       '\',       ']',       '^',       '_',
                 '`',       'a',       'b',       'c',       'd',       'e',       'f',       'g',
                 'h',       'i',       'j',       'k',       'l',       'm',       'n',       'o',
                 'p',       'q',       'r',       's',       't',       'u',       'v',       'w',
                 'x',       'y',       'z',       '{',       '|',       '}',       '~',       DEL,
                 Byte_128,  Byte_129,  Byte_130,  Byte_131,  Byte_132,  Byte_133,  Byte_134,  Byte_135,
                 Byte_136,  Byte_137,  Byte_138,  Byte_139,  Byte_140,  Byte_141,  Byte_142,  Byte_143,
                 Byte_144,  Byte_145,  Byte_146,  Byte_147,  Byte_148,  Byte_149,  Byte_150,  Byte_151,
                 Byte_152,  Byte_153,  Byte_154,  Byte_155,  Byte_156,  Byte_157,  Byte_158,  Byte_159,
                 Byte_160,  Byte_161,  Byte_162,  Byte_163,  Byte_164,  Byte_165,  Byte_166,  Byte_167,
                 Byte_168,  Byte_169,  Byte_170,  Byte_171,  Byte_172,  Byte_173,  Byte_174,  Byte_175,
                 Byte_176,  Byte_177,  Byte_178,  Byte_179,  Byte_180,  Byte_181,  Byte_182,  Byte_183,
                 Byte_184,  Byte_185,  Byte_186,  Byte_187,  Byte_188,  Byte_189,  Byte_190,  Byte_191,
                 Byte_192,  Byte_193,  Byte_194,  Byte_195,  Byte_196,  Byte_197,  Byte_198,  Byte_199,
                 Byte_200,  Byte_201,  Byte_202,  Byte_203,  Byte_204,  Byte_205,  Byte_206,  Byte_207,
                 Byte_208,  Byte_209,  Byte_210,  Byte_211,  Byte_212,  Byte_213,  Byte_214,  Byte_215,
                 Byte_216,  Byte_217,  Byte_218,  Byte_219,  Byte_220,  Byte_221,  Byte_222,  Byte_223,
                 Byte_224,  Byte_225,  Byte_226,  Byte_227,  Byte_228,  Byte_229,  Byte_230,  Byte_231,
                 Byte_232,  Byte_233,  Byte_234,  Byte_235,  Byte_236,  Byte_237,  Byte_238,  Byte_239,
                 Byte_240,  Byte_241,  Byte_242,  Byte_243,  Byte_244,  Byte_245,  Byte_246,  Byte_247,
                 Byte_248,  Byte_249,  Byte_250,  Byte_251,  Byte_252,  Byte_253,  Byte_254,  Byte_255);
   for Char'Size use 8;

   ----------
   -- Long --
   ----------

   type Long is range -2**63..2**63 - 1;

   type Unix_Seconds      is new Long;
   type Unix_Microseconds is new Long;
   type Unix_Nanoseconds  is new Long;
   type Milliseconds      is new Long;
   type Atomic_Count      is new Long; for Atomic_Count'Size use 64;

   function Floor      (Item : Long_Float) return Long_Float with Import, Convention => C, External_Name => "floor";
   function Ceiling    (Item : Long_Float) return Long_Float with Import, Convention => C, External_Name => "ceil";
   function Truncation (Item : Long_Float) return Long_Float with Import, Convention => C, External_Name => "trunc";

   ---------
   -- Str --
   ---------

   type Str      is array (Positive range <>) of Char;
   type Str_UTF8 is new Str;

   VERSION : constant Str := "1.1.1";

   type Trim_Kind      is (Left, Right, Both);
   type Direction_Kind is (Forward, Backward);

   -----------------
   -- Conversions --
   -----------------

   function To_Str    (Item : String)  return Str;
   function To_String (Item : Str)     return String;
   function Image     (Item : Long)    return Str;
   function Image     (Item : Integer) return Str;
   function Value     (Item : Str)     return Long;
   function Slid      (Item : Str)     return Str;

   procedure Parse_Decimal (Source : Str; Value : in out Long; Valid : in out Boolean);

   ---------------
   -- C Strings --
   ---------------

   function To_C   (Item : Str)                              return Str;
   function From_C (Item : System.Address)                   return Str;
   function From_C (Item : System.Address; Length : Natural) return Str;

   ----------------
   -- Characters --
   ----------------

   function Is_Digit             (Item : Char) return Boolean is (Item in '0'..'9');
   function Is_Upper             (Item : Char) return Boolean is (Item in 'A'..'Z');
   function Is_Lower             (Item : Char) return Boolean is (Item in 'a'..'z');
   function Is_Letter            (Item : Char) return Boolean is (Is_Upper (Item) or Is_Lower (Item));
   function Is_Alphanumeric      (Item : Char) return Boolean is (Is_Letter (Item) or Is_Digit (Item));
   function Is_Hexadecimal_Digit (Item : Char) return Boolean is (Is_Digit (Item) or Item in 'a'..'f' | 'A'..'F');
   function Is_Space             (Item : Char) return Boolean is (Item = ' ');
   function Is_Control           (Item : Char) return Boolean is (Item in NUL..US | DEL);
   function Is_Graphic           (Item : Char) return Boolean is (Item in ' '..'~');

   NOT_HEX : constant := -1;

   function Hex_Value (Symbol : Char) return Integer
      is (case Symbol is
            when '0'..'9' => Char'Pos (Symbol) - Char'Pos ('0'),
            when 'a'..'f' => Char'Pos (Symbol) - Char'Pos ('a') + 10,
            when 'A'..'F' => Char'Pos (Symbol) - Char'Pos ('A') + 10,
            when others   => NOT_HEX);

   function To_Lower (Item : Char) return Char;
   function To_Upper (Item : Char) return Char;
   function To_Lower (Item : Str)  return Str;
   function To_Upper (Item : Str)  return Str;

   -----------
   -- Fixed --
   -----------

   function Index (Source : Str; Pattern : Str; Going : Direction_Kind := Forward)                   return Natural;
   function Index (Source : Str; Pattern : Str; From : Positive; Going : Direction_Kind := Forward) return Natural;
   function Index (Source : Str; Item : Char; Going : Direction_Kind := Forward)                     return Natural;
   function Count (Source : Str; Pattern : Str)                                                      return Natural;
   function Trim  (Source : Str; Side : Trim_Kind)                                                   return Str;
   function Head  (Source : Str; Count : Natural; Pad : Char := ' ')                                 return Str;
   function Tail  (Source : Str; Count : Natural; Pad : Char := ' ')                                 return Str;
   function Trim  (Source : Str_UTF8; Side : Trim_Kind)                                              return Str_UTF8;

   ----------
   -- Span --
   ----------

   type Span is record
         First : Positive := 1;
         Last  : Natural  := 0;
      end record;

   EMPTY : constant Span := (First => 1, Last => 0);

   function Length (Item : Span)               return Natural is (if Item.Last < Item.First then 0 else Item.Last - Item.First + 1);
   function Within (Item : Span; Source : Str) return Boolean
      is (Length (Item) = 0 or else (Item.First >= Source'First and then Item.Last <= Source'Last));
   function Slice  (Source : Str; Item : Span) return Str;

   -- The line of Text that starts at Cursor, without its LF or CRLF; Cursor moves to the start of the next one, and past
   -- Text'Last after the last line. A line break at the very end of Text does not start another, empty line:
   --
   --    Cursor : Positive := Text'First;
   --    ...
   --    while Cursor <= Text'Last loop
   --       declare LINE : constant Str := Slice (Text, Next_Line (Text, Cursor));
   function Next_Line (Text : Str; Cursor : in out Positive) return Span;

   ----------
   -- Hash --
   ----------

   function Hash                   (Key : Str)         return Ada.Containers.Hash_Type;
   function Hash_Case_Insensitive  (Key : Str)         return Ada.Containers.Hash_Type;
   function Equal_Case_Insensitive (Left, Right : Str) return Boolean;

   function Starts_With (Text, Prefix : Str; Fold_Case : Boolean := False) return Boolean
      is (Text'Length >= Prefix'Length
            and then (if Fold_Case then Equal_Case_Insensitive (Text (Text'First..Text'First + Prefix'Length - 1), Prefix)
                      else Text (Text'First..Text'First + Prefix'Length - 1) = Prefix));
   function Ends_With   (Text, Suffix : Str; Fold_Case : Boolean := False) return Boolean
      is (Text'Length >= Suffix'Length
            and then (if Fold_Case then Equal_Case_Insensitive (Text (Text'Last - Suffix'Length + 1..Text'Last), Suffix)
                      else Text (Text'Last - Suffix'Length + 1..Text'Last) = Suffix));

   -----------
   -- UTF-8 --
   -----------

   subtype Code_Point is Natural range 0..16#10_FFFF#;

   type Code_Points is array (Positive range <>) of Natural;

   function Valid_Utf8     (Source : Str)         return Boolean;
   function To_UTF8        (Source : Str)         return Str_UTF8;
   function To_Bytes       (Source : Str_UTF8)    return Str;
   function Utf8_Of        (Point : Code_Point)   return Str;
   function From_Unicode   (Source : Code_Points) return Str_UTF8;
   function Encode_Latin_1 (Source : Str)         return Str_UTF8;

   procedure Decode_Latin_1 (Source : Str_UTF8; Into : in out Str; Last : in out Natural; Valid : in out Boolean);

   ----------------------
   -- Percent_Encoding --
   ----------------------

   -- Every byte outside A-Z a-z 0-9 - . _ ~ (RFC 3986's unreserved set), and '/' unless Keep_Slash, as %XX.
   function Percent_Encode (Text : Str; Keep_Slash : Boolean := False) return Str;

   procedure Percent_Decode (Source        : Str;
                             Into          : in out Str;
                             Last          : in out Natural;
                             Valid         : in out Boolean;
                             Plus_Is_Space : Boolean := False);

   function Query_Value (Query : Str; Name : Str) return Span;

   ------------
   -- Base64 --
   ------------

   type Base64_Alphabet is (Base64_Standard, Base64_Url_Safe);

   function Base64_Encode         (Data : Str; Using : Base64_Alphabet := Base64_Standard) return Str;
   function Base64_Decoded_Length (Text_Length : Natural) return Natural is ((Text_Length + 3) / 4 * 3);

   procedure Base64_Decode (Text  : Str;
                            Data  : in out Str;
                            Last  : in out Natural;
                            Valid : in out Boolean;
                            Using : Base64_Alphabet := Base64_Standard);

   ---------------
   -- Unbounded --
   ---------------

   type Str_Unbound is private;

   NULL_STR_UNBOUND : constant Str_Unbound;

   function To_Str_Unbound (Item : Str)                                      return Str_Unbound;
   function To_Str         (Item : Str_Unbound)                              return Str;
   function Length         (Item : Str_Unbound)                              return Natural;
   function Element        (Item : Str_Unbound; Pos : Positive)              return Char;
   function Slice          (Item : Str_Unbound; Low : Positive; High : Natural) return Str;
   function Index          (Item : Str_Unbound; Pattern : Str; From : Positive := 1) return Natural;
   function Hash           (Key : Str_Unbound)                               return Ada.Containers.Hash_Type;

   -- The Char version stays first: ta 1.7 takes the last one that might fit, so after the others it would claim the
   -- literals in Item & (if Empty then "" else "x"). Where every operand is a literal, or a lone literal meets a
   -- Str_Unbound, ta still needs the type named: "a" & Str'(if Empty then "" else "x"), Item & Str'("x").
   function "&" (Left : Str_Unbound; Right : Char) return Str_Unbound;
   function "&" (Left, Right : Str_Unbound)        return Str_Unbound;
   function "&" (Left : Str_Unbound; Right : Str)  return Str_Unbound;
   function "&" (Left : Str; Right : Str_Unbound)  return Str_Unbound;
   function "=" (Left, Right : Str_Unbound)        return Boolean;
   function "=" (Left : Str_Unbound; Right : Str)  return Boolean;
   function "<" (Left, Right : Str_Unbound)        return Boolean;

   procedure Append          (Item : in out Str_Unbound; Tail : Str);
   procedure Append          (Item : in out Str_Unbound; Tail : Char);
   procedure Append          (Item : in out Str_Unbound; Tail : Str_Unbound);
   procedure Set             (Item : in out Str_Unbound; Val : Str);
   procedure Replace_Element (Item : in out Str_Unbound; Pos : Positive; Val : Char);
   procedure Delete          (Item : in out Str_Unbound; From : Positive; Through : Natural);
   procedure Insert          (Item : in out Str_Unbound; Before : Positive; Val : Str);

   ------------------
   -- String_Lists --
   ------------------

   type Ptr_Str            is access Str;
   type String_List        is array (Positive range <>) of Ptr_Str;
   type String_List_Access is access String_List;

   procedure Free (Text : in out Ptr_Str);
   procedure Free (List : in out String_List_Access);

   ------------
   -- Buffer --
   ------------

   MAX_BUFFER_CAPACITY : constant := 2 ** 30;

   type Buffer is record
         Data       : Ptr_Str;
         Length     : Natural := 0;
         Overflowed : Boolean := False;
      end record;

   function Valid    (This : Buffer) return Boolean
      is (if This.Data = null then This.Length = 0
          else This.Data'First = 1 and then This.Data'Last <= MAX_BUFFER_CAPACITY and then This.Length <= This.Data'Last);
   function Capacity (This : Buffer) return Natural is (if This.Data = null then 0 else This.Data'Last);
   function Content  (This : Buffer) return Str     is (if This.Data = null then "" else Str'(This.Data (1..This.Length)));

   procedure Allocate (Into : in out Buffer; Capacity : Positive);
   procedure Free     (This : in out Buffer);
   procedure Clear    (This : in out Buffer);
   procedure Reserve  (This : in out Buffer; Extra : Natural);
   procedure Extend   (This : in out Buffer; Count : Natural);
   procedure Truncate (This : in out Buffer; Length : Natural);
   procedure Consume  (This : in out Buffer; Count : Natural);

   procedure Append         (To : in out Buffer; Text : Str);
   procedure Append_Text    (To : in out Buffer; Text : Str_UTF8);
   procedure Append         (To : in out Buffer; Byte : Char);
   procedure Append_Integer (To : in out Buffer; Value : Long);

   procedure Append_Big_Endian    (To : in out Buffer; Value : Interfaces.Unsigned_16);
   procedure Append_Big_Endian    (To : in out Buffer; Value : Interfaces.Unsigned_32);
   procedure Append_Big_Endian    (To : in out Buffer; Value : Interfaces.Unsigned_64);
   procedure Overwrite_Big_Endian (This : in out Buffer; Position : Positive; Value : Interfaces.Unsigned_32);

   -----------
   -- Times --
   -----------

   subtype Rfc3339_Text   is Str (1..24);
   subtype Http_Date_Text is Str (1..29);

   function To_Seconds      (Time : Unix_Microseconds) return Unix_Seconds;
   function To_Microseconds (Time : Unix_Seconds)      return Unix_Microseconds;
   function Rfc3339         (Time : Unix_Microseconds) return Rfc3339_Text;
   function Http_Date       (Time : Unix_Seconds)      return Http_Date_Text;

   procedure Parse_Rfc3339 (Source : Str; Time : in out Unix_Microseconds; Valid : in out Boolean);

   ------------
   -- Clocks --
   ------------

   procedure Read_Clock     (Now : in out Unix_Seconds);
   procedure Read_Clock     (Now : in out Unix_Microseconds);
   procedure Read_Monotonic (Now : in out Milliseconds);
   procedure Sleep          (Time : Milliseconds);

   function Monotonic       return Duration;
   function Now_Nanoseconds return Long;

   -------------
   -- Process --
   -------------

   -- Raised by the file operations below; its message names the operation, the path and the system's reason:
   -- "cannot create directory /srv/photos: Permission denied".
   Use_Error : exception;

   function Environment     (Name : Str; Default : Str := "") return Str;
   function Processor_Count                                   return Positive;
   function Error_Message   (Code : Integer)                  return Str;

   -- Standard output and standard error, unbuffered: Text_IO's own pending output may come out later.
   procedure Write_Output (Item : Str);
   procedure Write_Line   (Item : Str);   -- to standard output, with a line break
   procedure Write_Error  (Item : Str);
   procedure Quit         (Code : Integer);

   -----------
   -- Files --
   -----------

   function Exists       (Path : Str)            return Boolean;
   function Is_Directory (Path : Str)            return Boolean;
   function Is_File      (Path : Str)            return Boolean;
   function Size         (Path : Str)            return Long;
   function Modified     (Path : Str)            return Long;
   function Compose      (Directory, Name : Str) return Str;
   function Rename       (From, To : Str)        return Boolean;
   function File_Names   (Directory : Str)       return Str;

   function Read_Part (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Natural;

   procedure Delete_File (Path : Str);
   procedure Create_Path (Path : Str);
   procedure Copy_File   (From, To : Str);

   type File_Handle is private;

   NO_FILE : constant File_Handle;

   function  Create_File (Path : Str)           return File_Handle;
   function  Open_File   (Path : Str)           return File_Handle;
   function  Read_Part   (Handle : File_Handle; Offset : Long; Into : System.Address; Count : Natural) return Natural;
   function  Is_Open     (Handle : File_Handle) return Boolean;
   procedure Write_File  (Handle : File_Handle; Data : Str);
   procedure Close_File  (Handle : in out File_Handle);

   -------------
   -- Network --
   -------------

   type Address_Family is (Version_4, Version_6);
   type Byte_Array     is array (Positive range <>) of Interfaces.Unsigned_8;
   type Port_Number    is range 0..65_535;
   type IP_Address     is private;

   ANY_IPV4      : constant IP_Address;
   ANY_IPV6      : constant IP_Address;
   LOOPBACK      : constant IP_Address;
   LOOPBACK_IPV6 : constant IP_Address;

   function Family_Of (Address : IP_Address) return Address_Family;
   function Image     (Address : IP_Address) return Str;

   procedure Parse_Address (Text : Str; Address : in out IP_Address; Valid : in out Boolean);

   ------------------
   -- Atomic_Count --
   ------------------

   function  Atomic_Fetch_Add (Item : access Atomic_Count; Amount : Long) return Long;
   procedure Atomic_Add       (Item : access Atomic_Count; Amount : Long);
   procedure Atomic_Store     (Item : access Atomic_Count; Val : Long);
   function  Atomic_Load      (Item : access Atomic_Count) return Long;

private

   type Str_Unbound is new Controlled with record
         Data : Ptr_Str := null;
         Last : Natural := 0;
      end record;

   procedure Adjust   (Item : in out Str_Unbound);
   procedure Finalize (Item : in out Str_Unbound);

   NULL_STR_UNBOUND : constant Str_Unbound := (Controlled with Data => null, Last => 0);

   type File_Handle is record
         Descriptor : Integer := -1;
      end record;

   NO_FILE : constant File_Handle := (Descriptor => -1);

   subtype Sixteen_Bytes is Byte_Array (1..16);

   type IP_Address is record
         Family : Address_Family := Version_4;
         Raw    : Sixteen_Bytes  := (others => 0);
      end record;

   ANY_IPV4      : constant IP_Address := (Family => Version_4, Raw => (others => 0));
   ANY_IPV6      : constant IP_Address := (Family => Version_6, Raw => (others => 0));
   LOOPBACK      : constant IP_Address := (Family => Version_4, Raw => (1 => 127, 4 => 1, others => 0));
   LOOPBACK_IPV6 : constant IP_Address := (Family => Version_6, Raw => (16 => 1, others => 0));

   function Family_Of (Address : IP_Address) return Address_Family is (Address.Family);

   -- Byte views of an address, for the socket layer (Sparrow.IO).
   function IPv4       (First, Second, Third, Fourth : Interfaces.Unsigned_8) return IP_Address;
   function Bytes      (Address : IP_Address)                                 return Byte_Array;
   function From_Bytes (Raw : Byte_Array)                                     return IP_Address;
   function Is_Any     (Address : IP_Address)                                 return Boolean;
   function Unmapped   (Address : IP_Address)                                 return IP_Address;

   --------
   -- IO --
   --------

   -- The operating system: sockets, readiness polling, the process, clocks and files. The body is a subunit with one
   -- version per system under src/os, picked by the OS scenario variable in sparrow.gpr: src/os/posix holds what Linux,
   -- macOS and FreeBSD share, src/os/<system> what differs, and src/os/windows the Windows version.
   package IO is

      ----------------
      -- Descriptor --
      ----------------

      type Descriptor is range -1..2 ** 63 - 1;

      NO_DESCRIPTOR : constant Descriptor := -1;

      procedure Close (Item : Descriptor);

      -----------
      -- Error --
      -----------

      type Error_Kind is
         (None,
          Would_Block,
          Interrupted,
          Connection_Closed,
          Connection_Refused,
          Timed_Out,
          Address_In_Use,
          Not_Permitted,
          Out_Of_Descriptors,
          Out_Of_Memory,
          Other);

      type Error is record
            Kind : Error_Kind := None;
            Code : Integer    := 0;
         end record;

      NO_ERROR : constant Error := (Kind => None, Code => 0);

      function Succeeded (Result : Error) return Boolean is (Result.Kind = None);
      function Message   (Result : Error) return Str;

      -------------
      -- Sockets --
      -------------

      type Address_List is array (Positive range <>) of IP_Address;

      procedure Resolve     (Host : Str; Address : in out IP_Address; Found : in out Boolean);
      procedure Resolve_All (Host : Str; Addresses : in out Address_List; Count : in out Natural);

      function Shares_Ports return Boolean;

      procedure Open_Listener (Address    : IP_Address;
                               Port       : Port_Number;
                               Listener   : in out Descriptor;
                               Failure    : in out Error;
                               Share_Port : Boolean  := True;
                               Backlog    : Positive := 4096);

      procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Failure : in out Error);
      procedure Accept_Client (Listener : Descriptor; Socket : in out Descriptor; Peer : in out IP_Address;
                               Failure  : in out Error);

      procedure Connect (Address : IP_Address;
                         Port    : Port_Number;
                         Socket  : in out Descriptor;
                         Failure : in out Error;
                         Timeout : Milliseconds := 0);

      procedure Set_Timeout (Socket : Descriptor; Timeout : Milliseconds);

      procedure Receive   (Socket : Descriptor; Into : in out Str;  Count : in out Integer; Failure : in out Error);
      procedure Send      (Socket : Descriptor; From : Str;         Count : in out Integer; Failure : in out Error);
      procedure Send_Pair (Socket : Descriptor; Head, Content : Str; Count : in out Integer; Failure : in out Error);

      ------------
      -- Events --
      ------------

      type Interest is record
            Readable : Boolean := True;
            Writable : Boolean := False;
         end record;

      type Event is record
            Item     : Descriptor := NO_DESCRIPTOR;
            Readable : Boolean    := False;
            Writable : Boolean    := False;
            Closed   : Boolean    := False;
         end record;

      type Event_Array is array (Positive range <>) of Event;

      -- True when readiness is reported once per change (edge-triggered), so a reader drains until Would_Block.
      function Reports_Changes return Boolean;

      type Poller is limited private;

      function  Is_Open (This : Poller) return Boolean;
      procedure Open    (This : in out Poller; Failure : in out Error);
      procedure Close   (This : in out Poller);
      procedure Watch   (This : in out Poller; Item : Descriptor; Wanted : Interest := (others => <>));
      procedure Rewatch (This : in out Poller; Item : Descriptor; Wanted : Interest);
      procedure Unwatch (This : in out Poller; Item : Descriptor);
      procedure Wait    (This : in out Poller; Into : in out Event_Array; Timeout : Milliseconds; Count : in out Natural);

      -- Wakes a reactor's Wait from another thread, or from SIGINT and SIGTERM.
      type Waker is limited private;

      function  Is_Open               (This : Waker) return Boolean;
      function  Watched_End           (This : Waker) return Descriptor;
      procedure Open                  (This : in out Waker; Failure : in out Error);
      procedure Close                 (This : in out Waker);
      procedure Signal                (This : Waker);
      procedure Drain                 (This : Waker);
      procedure Signal_On_Termination (This : Waker);

      -------------
      -- Process --
      -------------

      procedure Prepare_Networking     (Ready : in out Boolean);
      procedure Raise_Descriptor_Limit (Limit : in out Natural);
      procedure Log                    (Message : Str);

      function  Environment_Value     (Name : Str)     return Str;
      function  Processor_Count                        return Positive;
      function  Error_Message         (Code : Integer) return Str;
      function  Last_Error                             return Integer;   -- the last failed file call's, for Error_Message
      function  Write_Standard_Output (Item : Str)     return Boolean;
      function  Write_Standard_Error  (Item : Str)     return Boolean;
      procedure Quit                  (Code : Integer);

      ------------
      -- Clocks --
      ------------

      -- Nanoseconds since 1970 and since an arbitrary start. A coarse clock is cheaper and may lag by a few
      -- milliseconds.
      function Realtime_Nanoseconds  (Precise : Boolean) return Long;
      function Monotonic_Nanoseconds (Precise : Boolean) return Long;

      -----------
      -- Files --
      -----------

      type File_Kind is (Missing, Directory, Regular, Other);

      type File_Status is record
            Kind     : File_Kind := Missing;
            Size     : Long      := 0;
            Modified : Long      := 0;
         end record;

      -- A file is an integer handle; -1 is none. Each call answers whether it worked instead of raising.
      function  Status_Of      (Path : Str)                                                  return File_Status;
      function  Rename         (From, To : Str)                                              return Boolean;
      function  Delete         (Path : Str)                                                  return Boolean;
      function  Make_Directory (Path : Str)                                                  return Boolean;
      function  Read_At        (Path : Str; Offset : Long; Into : System.Address; Count : Natural) return Integer;
      function  Read_File_At   (File : Integer; Offset : Long; Into : System.Address; Count : Natural) return Integer;
      function  Open_File      (Path : Str; Create : Boolean)                                return Integer;
      function  Read_File      (File : Integer; Into : System.Address; Count : Natural)      return Integer;
      function  Write_File     (File : Integer; Data : Str)                                  return Boolean;
      function  Close_File     (File : Integer)                                              return Boolean;

      -- The names of the regular files in Directory, each followed by NUL; Opened is False when it cannot be read.
      procedure List_Files (Directory : Str; Names : in out Str_Unbound; Opened : in out Boolean);

   private

      type Watch_List;
      type Watch_List_Access is access Watch_List;

      type Poller is limited record
            Handle  : Descriptor := NO_DESCRIPTOR;
            Watched : Watch_List_Access;
            Open    : Boolean    := False;
         end record;

      type Waker is limited record
            Read_End  : Descriptor := NO_DESCRIPTOR;
            Write_End : Descriptor := NO_DESCRIPTOR;
         end record;

      function Is_Open     (This : Poller) return Boolean    is (This.Open);
      function Is_Open     (This : Waker)  return Boolean    is (This.Read_End /= NO_DESCRIPTOR);
      function Watched_End (This : Waker)  return Descriptor is (This.Read_End);

   end;

   ---------
   -- Tls --
   ---------

   -- OpenSSL sessions over sockets, for Http and Valkey.
   package Tls is

      -- OpenSSL 4 is used where it is installed, and 3 where it is not. Each libssl comes before every libcrypto, so
      -- that the ERR_ functions are found in the libcrypto that the chosen libssl itself loaded; Windows does not look
      -- there, and needs libcrypto named.
      pragma Dynamic_Library ("libssl.so.4",         "libssl.so.3",         "libssl.so",
                              "libssl-4-x64.dll",    "libssl-3-x64.dll",
                              "libssl.4.dylib",      "libssl.3.dylib",
                              "libcrypto.so.4",      "libcrypto.so.3",      "libcrypto.so",
                              "libcrypto-4-x64.dll", "libcrypto-3-x64.dll",
                              "libcrypto.4.dylib",   "libcrypto.3.dylib");

      type Socket_Handle    is range -1..2 ** 63 - 1;
      type Protocol_Version is (Tls_1_2, Tls_1_3);
      type Verification     is (Full, Chain_Only, Nothing);
      type Outcome          is (Done, Want_Read, Want_Write, Closed, Failed);
      type Context          is limited private;
      type Session          is limited private;

      -------------
      -- Context --
      -------------

      procedure Open_Server (This             : in out Context;
                             Certificate_File : Str;
                             Key_File         : Str;
                             Minimum_Version  : Protocol_Version := Tls_1_2;
                             Offer_Http_2     : Boolean          := True);

      procedure Open_Client (This            : in out Context;
                             Verify          : Verification     := Full;
                             Trust_File      : Str              := "";
                             Minimum_Version : Protocol_Version := Tls_1_2);

      procedure Close        (This : in out Context);
      function  Is_Open      (This : Context) return Boolean;
      function  Last_Failure (This : Context) return Str;

      -------------
      -- Session --
      -------------

      procedure Start_Server (This : in out Session; Using : Context; Socket : Socket_Handle);
      procedure Start_Client (This : in out Session; Using : Context; Socket : Socket_Handle; Host_Name : Str);
      procedure Handshake    (This : in out Session; Result : in out Outcome);
      procedure Receive      (This : in out Session; Into : in out Str; Count : in out Natural; Result : in out Outcome);
      procedure Send         (This : in out Session; From : Str; Count : in out Natural; Result : in out Outcome);
      procedure Shut_Down    (This : in out Session; Result : in out Outcome);
      procedure Free         (This : in out Session);

      function Is_Active           (This : Session) return Boolean;
      function Has_Pending         (This : Session) return Boolean;
      function Negotiated_Version  (This : Session) return Protocol_Version;
      function Negotiated_Protocol (This : Session) return Str;
      function Last_Failure        (This : Session) return Str;

   private

      use type System.Address;

      FAILURE_LENGTH : constant := 200;

      subtype Failure_Text is Str (1..FAILURE_LENGTH);

      type Context is limited record
            Handle         : System.Address                  := System.Null_Address;
            Verify         : Verification                    := Full;
            Failure        : Failure_Text                    := (others => ' ');
            Failure_Length : Natural range 0..FAILURE_LENGTH := 0;
         end record;

      type Session is limited record
            Handle         : System.Address                  := System.Null_Address;
            Failure        : Failure_Text                    := (others => ' ');
            Failure_Length : Natural range 0..FAILURE_LENGTH := 0;
         end record;

      function Is_Open   (This : Context) return Boolean is (This.Handle /= System.Null_Address);
      function Is_Active (This : Session) return Boolean is (This.Handle /= System.Null_Address);

   end;

end;
