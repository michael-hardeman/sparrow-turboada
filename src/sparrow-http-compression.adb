with Sparrow.Buffers;               use Sparrow.Buffers;
with Sparrow.Encoding;              use Sparrow.Encoding;
with Sparrow.Gzip;
with Sparrow.Http.Compression.Pool; use Sparrow.Http.Compression.Pool;
with Sparrow.Strings;               use Sparrow.Strings;

package body Sparrow.Http.Compression is

  NOT_LISTED : constant := -1;
  REFUSED    : constant := 0;
  TAKEN      : constant := 1;

  function Trimmed (Text : Str) return Str is
    Low  : Positive := Text'First;
    High : Natural  := Text'Last;
    begin
      while Low <= High and then Text (Low) in ' ' | HT  loop Low  := Low + 1;  end loop;
      while High >= Low and then Text (High) in ' ' | HT loop High := High - 1; end loop;
      return Text (Low..High);
    end;

  function Before (Text : Str; Symbol : Char) return Str is
    (declare
       AT_SYMBOL : constant Natural := Index (Text, Symbol);
     begin
       (if AT_SYMBOL = 0 then Text else Str'(Text (Text'First..AT_SYMBOL - 1))));

  ------------------
  -- Accepts_Gzip --
  ------------------

  function Is_Zero (Text : Str) return Boolean is
    (Text'Length in 1..5 and then Text'Last < Positive'Last and then Text (Text'First) = '0'
       and then (Text'Length = 1
                   or else (Text (Text'First + 1) = '.' and then (for all I in Text'First + 2..Text'Last => Text (I) = '0'))));

  function Weight_Of (Parameters : Str) return Integer is
    (declare
       ITEM : constant Str := Trimmed (Parameters);
     begin
       (if ITEM'Length < 2 or else ITEM (ITEM'First) not in 'q' | 'Q' then TAKEN
        else (declare
                VALUE : constant Str := Trimmed (ITEM (ITEM'First + 1..ITEM'Last));
              begin
                (if VALUE'Length > 0 and then VALUE (VALUE'First) = '='
                      and then Is_Zero (Trimmed (VALUE (VALUE'First + 1..VALUE'Last)))
                 then REFUSED
                 else TAKEN))));

  function Accepts_Gzip (Accept_Encoding : Str) return Boolean is
    Gzip_Weight : Integer  := NOT_LISTED;
    Any_Weight  : Integer  := NOT_LISTED;
    Start       : Positive := Accept_Encoding'First;
    begin
      if Accept_Encoding'Length = 0 or else Accept_Encoding'Last = Positive'Last then return False; end if;
      loop
        declare
          ELEMENT   : constant Str     := Before (Accept_Encoding (Start..Accept_Encoding'Last), ',');
          STOP      : constant Natural := ELEMENT'Last;
          SEMICOLON : constant Natural := Index (ELEMENT, ';');
          NAME      : constant Str     := Trimmed (Before (ELEMENT, ';'));
          WEIGHT    : constant Integer := (if SEMICOLON = 0 then TAKEN else Weight_Of (ELEMENT (SEMICOLON + 1..STOP)));
        begin
          if Equal_Ignoring_Case (NAME, "gzip") or else Equal_Ignoring_Case (NAME, "x-gzip") then
            Gzip_Weight := WEIGHT;
          elsif NAME = "*" then
            Any_Weight := WEIGHT;
          end if;
          exit when STOP >= Accept_Encoding'Last - 1;
          Start := STOP + 2;
        end;
      end loop;
      return (if Gzip_Weight /= NOT_LISTED then Gzip_Weight = TAKEN else Any_Weight = TAKEN);
    end;

  ------------------
  -- Compressible --
  ------------------

  function Compressible (Media_Type : Str) return Boolean is
    (Media_Type'Length > 0 and then Media_Type'Last < Positive'Last
       and then (declare
                   KIND : constant Str := Trimmed (Before (Media_Type, ';'));

                   function Named (Name : Str) return Boolean is (Equal_Ignoring_Case (KIND, Name));

                   function Ends_With (Suffix : Str) return Boolean is
                     (KIND'Length > Suffix'Length
                        and then Equal_Ignoring_Case (KIND (KIND'Last - Suffix'Length + 1..KIND'Last), Suffix));
                 begin
                   (KIND'Length > 5 and then Equal_Ignoring_Case (KIND (KIND'First..KIND'First + 4), "text/")
                                    and then not Named ("text/event-stream"))
                     or else Named ("application/json")         or else Named ("application/javascript")
                     or else Named ("application/x-javascript") or else Named ("application/xml")
                     or else Named ("application/wasm")         or else Named ("image/svg+xml")
                     or else Named ("image/x-icon")             or else Named ("font/ttf")
                     or else Named ("font/otf")                 or else Ends_With ("+json")
                     or else Ends_With ("+xml")));

  -----------
  -- Apply --
  -----------

  function Contains_Folded (Text, Part : Str) return Boolean is
    (for some Start in Text'First..Text'Last - Part'Length + 1 =>
       Equal_Ignoring_Case (Text (Start..Start + Part'Length - 1), Part));

  procedure Add_Vary (Response : in out Responses.Response) is
    VARY : constant Str := Responses.Header (Response, "Vary");
    begin
      if VARY = "" then
        Responses.Set_Header (Response, "Vary", "Accept-Encoding");
      elsif VARY /= "*" and then not Contains_Folded (VARY, "accept-encoding") then
        Responses.Remove_Header (Response, "Vary");
        Responses.Set_Header (Response, "Vary", VARY & ", Accept-Encoding");
      end if;
    end;

  procedure Weaken_Tag (Response : in out Responses.Response) is
    TAG : constant Str := Responses.Header (Response, "ETag");
    begin
      if TAG'Length > 0 and then TAG (TAG'First) = '"' then
        Responses.Remove_Header (Response, "ETag");
        Responses.Set_Header (Response, "ETag", "W/" & TAG);
      end if;
    end;

  procedure Compress (Response : in out Responses.Response) is
    LENGTH  : constant Natural := Response.Content.Length;
    Item    : Compressor_Access;
    Last    : Natural;
    Fits    : Boolean;
    Padding : Natural;
    begin
      Take (Item);
      if Item.Output = null or else Item.Output'Length < LENGTH then
        Free (Item.Output);
        Item.Output := new Str (1..LENGTH);
      end if;
      Draw_Padding (Item.all, Padding);
      Gzip.Compress (Item.Work, Response.Content.Data (1..LENGTH), Item.Output (1..LENGTH - 1), Last, Fits, Padding);
      if Fits then
        Clear (Response.Content);
        Append (Response.Content, Item.Output (1..Last));
        Responses.Set_Header (Response, "Content-Encoding", "gzip");
        Weaken_Tag (Response);
      end if;
      Give (Item);
    exception
      when others =>
        Discard (Item);
        raise;
    end;

  procedure Apply (Request : Requests.Request; Response : in out Responses.Response) is
    begin
      if Responses."=" (Response.Mode, Responses.Whole)
        and then Response.Status in 200..299
        and then Response.Status not in NO_CONTENT | PARTIAL_CONTENT
        and then Response.Content.Length >= MINIMUM_LENGTH
        and then Compressible (Responses.Header (Response, "Content-Type"))
        and then Responses.Header (Response, "Content-Encoding") = ""
        and then not Contains_Folded (Responses.Header (Response, "Cache-Control"), "no-transform")
      then
        Add_Vary (Response);
        if Accepts_Gzip (Requests.Header (Request, "Accept-Encoding")) then Compress (Response); end if;
      end if;
    end;

end;
