with Sparrow.Buffers;
with Sparrow.OS;
with Sparrow.Encoding;
with Sparrow.Http.Compression;
with Sparrow.Http.Ranges;
with Sparrow.Times;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Http.Static is

  OCTET_STREAM : constant Str := "application/octet-stream";

  function Image (Item : Long) return Str renames Encoding.Decimal_Image;

  --------------------
  -- Extension_Kind --
  --------------------

  type Extension_Kind is (Unknown, Html, Htm,  Css,  Js,   Mjs,   Json, Map,  Txt, Csv, Xml,  Svg,  Png,
                          Jpg,     Jpeg, Gif,  Webp, Avif, Ico,   Woff2, Woff, Wasm, Pdf, Mp4,  Webm, Mp3);

  function Is_Spelled   (Kind : Extension_Kind; Word : Str) return Boolean is
    (Encoding.Equal_Ignoring_Case (To_Str (Extension_Kind'Image (Kind)), Word));
  function Extension_Of (Word : Str) return Extension_Kind is
    (if (for some Kind in Extension_Kind => Is_Spelled (Kind, Word)) then Extension_Kind'Value (To_String (Word))
     else Unknown);

  -------------------
  -- Media_Type_Of --
  -------------------

  function Media_Type_Of (File_Name : Str) return Str is
    (declare
       DOT   : constant Natural        := Index (File_Name, '.', Backward);
       SLASH : constant Natural        := Index (File_Name, '/', Backward);
       KIND  : constant Extension_Kind :=
         (if DOT > SLASH then Extension_Of (Str'(File_Name (DOT + 1..File_Name'Last))) else Unknown);
     begin
       (case KIND is
          when Html | Htm => TEXT_HTML,
          when Css        => "text/css; charset=utf-8",
          when Js | Mjs   => "text/javascript; charset=utf-8",
          when Json | Map => APPLICATION_JSON,
          when Txt        => TEXT_PLAIN,
          when Csv        => "text/csv; charset=utf-8",
          when Xml        => "application/xml",
          when Svg        => "image/svg+xml",
          when Png        => "image/png",
          when Jpg | Jpeg => "image/jpeg",
          when Gif        => "image/gif",
          when Webp       => "image/webp",
          when Avif       => "image/avif",
          when Ico        => "image/x-icon",
          when Woff2      => "font/woff2",
          when Woff       => "font/woff",
          when Wasm       => "application/wasm",
          when Pdf        => "application/pdf",
          when Mp4        => "video/mp4",
          when Webm       => "video/webm",
          when Mp3        => "audio/mpeg",
          when Unknown    => OCTET_STREAM));

  ------------------
  -- Is_Safe_Path --
  ------------------

  function Has_Safe_Segments (Relative : Str) return Boolean is
    (declare
       SLASH : constant Natural := Index (Relative, '/');
       LAST  : constant Natural := (if SLASH = 0 then Relative'Last else SLASH - 1);
     begin
       LAST >= Relative'First
         and then Relative (Relative'First) /= '.'
         and then (SLASH = 0 or else Has_Safe_Segments (Str'(Relative (SLASH + 1..Relative'Last)))));

  function Is_Safe_Path (Relative : Str) return Boolean is
    (Relative'Length > 0
       and then Relative'Last < Positive'Last
       and then (for all Symbol of Relative => Symbol not in NUL..US | DEL | '\' | ':')
       and then Has_Safe_Segments (Relative));

  ----------------
  -- Place_Kind --
  ----------------

  type Place_Kind is (Nowhere, Elsewhere, Here);

  function Place_Of (Full : Str; Is_Safe, Wants_Index : Boolean) return Place_Kind is
    (if not Is_Safe or else not OS.Exists (Full) then Nowhere
     elsif OS.Is_Directory (Full)                 then (if Wants_Index then Nowhere else Elsewhere)
     elsif OS.Is_File (Full)                      then Here
     else Nowhere);

  -----------------
  -- Answer_Kind --
  -----------------

  type Answer_Kind is (Send_Unchanged, Send_Unsatisfiable, Send_Part, Send_Gzip, Send_Missing, Send_Whole);

  ----------
  -- Read --
  ----------

  procedure Read (Response : in out Responses.Response; Path : Str; From : Long; Count : Natural) is
    begin
      Buffers.Clear (Response.Content);
      if Count = 0 then return; end if;
      Buffers.Reserve (Response.Content, Count);
      if Buffers.Capacity (Response.Content) < Count then
        raise Storage_Error with "a file too large for a response";
      end if;
      Buffers.Extend (Response.Content, OS.Read_Part (Path, From, Response.Content.Data (1)'Address, Count));
    end;

  --------------------
  -- Serve_Existing --
  --------------------

  procedure Serve_Existing (Request  : Requests.Request;
                            Response : in out Responses.Response;
                            Full     : Str;
                            Max_Age  : Natural) is
    LENGTH     : constant Long                       := OS.Size (Full);
    MODIFIED   : constant Sparrow.Times.Unix_Seconds := Sparrow.Times.Unix_Seconds (OS.Modified (Full));
    TAG        : constant Str                        := '"' & Image (LENGTH) & '-' & Image (Long (MODIFIED)) & '"';
    DATE       : constant Str                        := Sparrow.Times.Http_Date (MODIFIED);
    MATCHES    : constant Str                        := Requests.Header (Request, "If-None-Match");
    ASKED      : constant Str                        := Requests.Header (Request, "Range");
    IF_RANGE   : constant Str                        := Requests.Header (Request, "If-Range");
    MEDIA_TYPE : constant Str                        := Media_Type_Of (Full);
    SHRINKS    : constant Boolean                    := Compression.Compressible (MEDIA_TYPE);
    GZIPPED    : constant Str                        := Full & ".gz";

    IS_FRESH : constant Boolean :=
      (MATCHES'Length > 0 and then (Index (MATCHES, TAG) > 0 or else MATCHES = "*"))
      or else (MATCHES'Length = 0 and then Requests.Header (Request, "If-Modified-Since") = DATE);

    HAS_GZIP : constant Boolean :=
      SHRINKS
      and then Compression.Accepts_Gzip (Requests.Header (Request, "Accept-Encoding"))
      and then OS.Is_File (GZIPPED)
      and then OS.Size (GZIPPED) <= MAX_FILE_SIZE;

    WANTED : constant Ranges.Byte_Range :=
      (if ASKED'Length > 0
          and then Requests.Verb (Request) in Get | Head
          and then (IF_RANGE'Length = 0 or else IF_RANGE = TAG or else IF_RANGE = DATE)
       then Ranges.Parse (ASKED, Ranges.Byte_Count (Long'Min (LENGTH, 2 ** 62)))
       else (others => <>));

    ANSWER : constant Answer_Kind :=
      (if IS_FRESH then Send_Unchanged
       else
         (case WANTED.Kind is
            when Ranges.Unsatisfiable => Send_Unsatisfiable,
            when Ranges.Part          => Send_Part,
            when Ranges.Whole         =>
              (if HAS_GZIP then Send_Gzip elsif LENGTH > MAX_FILE_SIZE then Send_Missing else Send_Whole)));

    LAST : constant Long := Long'Min (WANTED.Last, WANTED.First + MAX_FILE_SIZE - 1);

    procedure Set_Tag (Item : Str) is
      begin
        Responses.Remove_Header (Response, "ETag");
        Responses.Set_Header    (Response, "ETag", Item);
      end;

    procedure Set_Body (Status : Status_Code; Path : Str; From : Long; Count : Natural) is
      begin
        Response.Status := Status;
        Responses.Set_Content_Type (Response, MEDIA_TYPE);
        Read (Response, Path, From, Count);
      end;

    begin
      Responses.Set_Header (Response, "ETag",                   TAG);
      Responses.Set_Header (Response, "Last-Modified",          DATE);
      Responses.Set_Header (Response, "X-Content-Type-Options", "nosniff");
      Responses.Set_Header (Response, "Accept-Ranges",          "bytes");
      Responses.Set_Header (Response, "Cache-Control",
                            (if Max_Age = 0 then "no-cache" else "public, max-age=" & Image (Long (Max_Age))));
      if SHRINKS then Responses.Set_Header (Response, "Vary", "Accept-Encoding"); end if;
      case ANSWER is
        when Send_Unchanged =>
          Response.Status := NOT_MODIFIED;
          Buffers.Clear (Response.Content);
          if Index (MATCHES, "W/" & TAG) > 0 then Set_Tag ("W/" & TAG); end if;
        when Send_Unsatisfiable =>
          Responses.Fail (Response, RANGE_NOT_SATISFIABLE);
          Responses.Set_Header (Response, "Content-Range", "bytes */" & Image (LENGTH));
        when Send_Part =>
          Responses.Set_Header (Response, "Content-Range",
                                "bytes " & Image (WANTED.First) & "-" & Image (LAST) & "/" & Image (LENGTH));
          Set_Body (PARTIAL_CONTENT, Full, WANTED.First, Natural (LAST - WANTED.First + 1));
        when Send_Gzip =>
          Responses.Set_Header (Response, "Content-Encoding", "gzip");
          Set_Tag ("W/" & TAG);
          Set_Body (OK, GZIPPED, 0, Natural (OS.Size (GZIPPED)));
        when Send_Missing =>
          Responses.Fail (Response, NOT_FOUND);
        when Send_Whole =>
          Set_Body (OK, Full, 0, Natural (LENGTH));
      end case;
    end;

  ----------------
  -- Serve_File --
  ----------------

  procedure Serve_File (Request  : Requests.Request;
                        Response : in out Responses.Response;
                        Root     : Str;
                        Relative : Str;
                        Max_Age  : Natural := 0) is
    WANTS_INDEX : constant Boolean := Relative'Length = 0 or else Relative (Relative'Last) = '/';
    NAME        : constant Str     := (if WANTS_INDEX then Relative & "index.html" else Relative);
    FULL        : constant Str     := (if Root'Length = 0 then NAME else Root & "/" & NAME);
    begin
      case Place_Of (FULL, Is_Safe_Path (NAME), WANTS_INDEX) is
        when Nowhere   => Responses.Fail (Response, NOT_FOUND);
        when Elsewhere => Responses.Redirect (Response, Requests.Path (Request) & "/", MOVED_PERMANENTLY);
        when Here      => Serve_Existing (Request, Response, FULL, Max_Age);
      end case;
    exception when OS.Use_Error => Responses.Clear (Response); Responses.Fail (Response, NOT_FOUND); end;

  ------------
  -- Folder --
  ------------

  type Folder_State is record
      Root    : Sparrow.Buffers.Ptr_Str;
      Capture : Sparrow.Buffers.Ptr_Str;
      Max_Age : Natural := 0;
    end record;

  procedure Answer (Item : Folder_State; Request : Requests.Request; Response : in out Responses.Response) is
    begin
      Serve_File (Request, Response, Item.Root.all, Requests.Parameter (Request, Item.Capture.all), Item.Max_Age);
    end;

  package Folder_Routes is new Routers.Object_Routes (Folder_State, Answer);

  function Folder (Root : Str; Capture : Str := "file"; Max_Age : Natural := 0) return Routers.Route_Handler is
    (Folder_Routes.Route ((Root => new Str'(Root), Capture => new Str'(Capture), Max_Age => Max_Age)));

end Sparrow.Http.Static;
