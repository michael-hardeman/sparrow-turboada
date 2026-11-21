with Unchecked_Deallocation;
with Sparrow.Buffers;
with Sparrow.Crypto.Random;
with Sparrow.Encoding;
with Sparrow.Http.Bodies;
with Sparrow.Http.Multipart_Scanning;
with Sparrow.OS;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Multipart is

  package Scanning renames Sparrow.Http.Multipart_Scanning;

  MEDIA_TYPE      : constant Str := "multipart/form-data";
  MAX_BOUNDARY    : constant     := 70;
  MAX_HEAD        : constant     := 16_384;
  MAX_MARKER_LINE : constant     := 256;
  PIECE_LENGTH    : constant     := 65_536;
  TOKEN_BYTES     : constant     := 18;
  TOKEN_LENGTH    : constant     := 24;

  function Text_At (Text : Str; Item : Encoding.Span) return Str renames Encoding.Slice;

  function Boundary_Of (Content_Type : Str) return Str is
    (if Content_Type'Last > Scanning.MAX_INDEX then "" else Text_At (Content_Type, Scanning.Parameter (Content_Type, "boundary")));

  function Accepts (Request : Requests.Request; Boundary : Str) return Boolean is
    (Requests.Has_Content_Type (Request, MEDIA_TYPE) and then Boundary'Length in 1..MAX_BOUNDARY);

  -----------
  -- Parts --
  -----------

  function Part_Of (Head : Str; Content : Str := ""; Path : Str := ""; Size : Long := 0) return Part is
    (declare
       FOUND     : constant Scanning.Part_Head := Scanning.Read_Head (Head);
       NAME      : constant Str                := Slid (Text_At (Head, FOUND.Name));
       FILE_NAME : constant Str                := Slid (Text_At (Head, FOUND.File_Name));
       KIND      : constant Str                := Slid (Text_At (Head, FOUND.Kind));
     begin
       (Name_Length => NAME'Length, File_Length => FILE_NAME'Length, Type_Length => KIND'Length,
        Content_Length => Content'Length, Path_Length => Path'Length, Name => NAME, File_Name => FILE_NAME,
        Content_Type => KIND, Content => Slid (Content), Path => Slid (Path), Size => Size));

  function Completed (Item : Part; Content : Str := ""; Path : Str := ""; Size : Long := 0) return Part is
    (Name_Length => Item.Name_Length, File_Length => Item.File_Length, Type_Length => Item.Type_Length,
     Content_Length => Content'Length, Path_Length => Path'Length, Name => Item.Name, File_Name => Item.File_Name,
     Content_Type => Item.Content_Type, Content => Slid (Content), Path => Slid (Path), Size => Size);

  procedure Parse (Request : Requests.Request; Into : in out Form; Valid : in out Boolean) is
    BOUNDARY : constant Str := Boundary_Of (Requests.Header (Request, "Content-Type"));
    DATA     : constant Str := Requests.Content (Request);
    MARKER   : constant Str := "--" & BOUNDARY;
    Position : Natural;
    begin
      Into  := (others => <>);
      Valid := False;
      if not Accepts (Request, BOUNDARY) or else DATA'Last > Scanning.MAX_INDEX then return; end if;
      Position := Scanning.Find (DATA, MARKER);
      if Position = 0 then return; end if;
      loop
        declare
          NEXT : constant Scanning.Step := Scanning.Next_Part (DATA, MARKER, Position);
        begin
          case NEXT.Kind is
            when Scanning.Closed     => Valid := True; return;
            when Scanning.Malformed  => return;
            when Scanning.Part_Found =>
              declare
                CONTENT : constant Str  := Text_At (DATA, NEXT.Content);
                ITEM    : constant Part := Part_Of (Text_At (DATA, NEXT.Head), CONTENT, Size => CONTENT'Length);
              begin
                if ITEM.Name'Length = 0 then return; end if;
                Into.Parts.Append (ITEM);
              end;
              Position := NEXT.Next;
          end case;
        end;
      end loop;
    end;

  function Part_Count   (This : Form)                   return Natural is (Natural (This.Parts.Length));
  function Name         (This : Form; Index : Positive) return Str     is (This.Parts (Index).Name);
  function File_Name    (This : Form; Index : Positive) return Str     is (This.Parts (Index).File_Name);
  function Content_Type (This : Form; Index : Positive) return Str     is (This.Parts (Index).Content_Type);
  function Content      (This : Form; Index : Positive) return Str     is (This.Parts (Index).Content);
  function Saved_Path   (This : Form; Index : Positive) return Str     is (This.Parts (Index).Path);
  function Saved_Size   (This : Form; Index : Positive) return Long    is (This.Parts (Index).Size);

  function Find (This : Form; Name : Str) return Natural is
    begin
      for I in 1..Part_Count (This) loop
        if This.Parts (I).Name = Name then return I; end if;
      end loop;
      return 0;
    end;

  function Is_File (This : Form; Index : Natural) return Boolean is (Index > 0 and then This.Parts (Index).File_Name'Length > 0);

  function Has_File (This : Form; Name : Str) return Boolean is (Is_File (This, Find (This, Name)));

  function Field (This : Form; Name : Str; Default : Str_UTF8 := "") return Str_UTF8 is
    (declare
       INDEX : constant Natural := Find (This, Name);
     begin
       (if INDEX = 0 or else Is_File (This, INDEX) or else not Encoding.Valid_Utf8 (This.Parts (INDEX).Content) then Default
        else Str_UTF8 (This.Parts (INDEX).Content)));

  procedure Save (This : Form; Name : Str; Path : Str) is
    INDEX : constant Natural := Find (This, Name);
    File  : OS.File_Handle;
    begin
      if INDEX = 0 then raise Name_Error with To_String ("no part named " & Name); end if;
      if This.Parts (INDEX).Path_Length > 0 then
        declare
          SAVED : constant Str := This.Parts (INDEX).Path;
        begin
          if OS.Exists (Path) then OS.Delete_File (Path); end if;
          if not OS.Rename (SAVED, Path) then
            OS.Copy_File (SAVED, Path);
            OS.Delete_File (SAVED);
          end if;
        end;
      else
        File := OS.Create_File (Path);
        OS.Write_File (File, This.Parts (INDEX).Content);
        OS.Close_File (File);
      end if;
    exception
      when others =>
        OS.Close_File (File);
        raise;
    end;

  procedure Discard (This : Form) is
    begin
      for Item of This.Parts loop
        if Item.Path_Length > 0 and then OS.Exists (Item.Path) then OS.Delete_File (Item.Path); end if;
      end loop;
    end;

  ---------------
  -- Streaming --
  ---------------

  procedure Save_Stream (Request          : Requests.Request;
                         Directory        : Str;
                         Into             : in out Form;
                         Valid            : in out Boolean;
                         Max_Field_Length : Positive := 65_536;
                         Max_Parts        : Positive := 100) is
    use Sparrow.Buffers;

    type Stage       is (Preamble, After_Marker, Part_Head, Part_Content, Epilogue);
    type Part_Access is access Part;

    procedure Free is new Unchecked_Deallocation (Part, Part_Access);

    Field_Too_Long : exception;

    BOUNDARY  : constant Str := Boundary_Of (Requests.Header (Request, "Content-Type"));
    MARKER    : constant Str := "--" & BOUNDARY;
    DELIMITER : constant Str := CRLF & MARKER;
    Window    : Buffer;
    At_End    : Boolean := False;
    Current   : Stage   := Preamble;
    Head      : Part_Access;
    Field     : Buffer;
    File      : OS.File_Handle;
    Size      : Long    := 0;
    Path      : Buffers.Ptr_Str;
    Found     : Natural;

    procedure Read_More is
      Piece : Str (1..PIECE_LENGTH);
      Last  : Natural;
      begin
        Bodies.Read (Request, Piece, Last);
        if Last < Piece'First then At_End := True; else Append (Window, Piece (1..Last)); end if;
      end;

    function New_Path return Str is
      Token : Str (1..TOKEN_LENGTH);
      Last  : Natural;
      begin
        Crypto.Random.Token (TOKEN_BYTES, Token, Last);
        return OS.Compose (Directory, "upload-" & Token (1..Last));
      end;

    procedure Take_Content (Bytes : Str) is
      begin
        if OS.Is_Open (File) then
          OS.Write_File (File, Bytes);
          Size := Size + Bytes'Length;
        elsif Field.Length + Bytes'Length > Max_Field_Length then
          raise Field_Too_Long;
        else
          Append (Field, Bytes);
        end if;
      end;

    procedure End_Part is
      begin
        if OS.Is_Open (File) then
          OS.Close_File (File);
          Into.Parts.Append (Completed (Head.all, Path => Path.all, Size => Size));
          Free (Path);
        else
          Into.Parts.Append (Completed (Head.all, Content (Field), Size => Long (Field.Length)));
          Clear (Field);
        end if;
      end;

    procedure Release is
      begin
        Free (Window);
        Free (Field);
        Free (Head);
      end;

    procedure Clean_Up is
      begin
        OS.Close_File (File);
        if Path /= null then
          if OS.Exists (Path.all) then OS.Delete_File (Path.all); end if;
          Free (Path);
        end if;
        Discard (Into);
        Into := (others => <>);
        Release;
      end;

    function Starts_With (Text : Str) return Boolean is (Window.Length >= 2 and then Window.Data (1..2) = Text);

    begin
      Into  := (others => <>);
      Valid := False;
      if not Accepts (Request, BOUNDARY) then return; end if;
      loop
        case Current is
          when Preamble =>
            Found := Scanning.Find (Content (Window), MARKER);
            if Found > 0 then
              Consume (Window, Found - 1 + MARKER'Length);
              Current := After_Marker;
            elsif At_End then
              exit;
            else
              if Window.Length > MARKER'Length then Consume (Window, Window.Length - MARKER'Length); end if;
              Read_More;
            end if;
          when After_Marker =>
            Found := Scanning.Find (Content (Window), CRLF);
            if Starts_With ("--") then
              Current := Epilogue;
            elsif Found > 0 then
              exit when (for some Symbol of Window.Data (1..Found - 1) => Symbol not in ' ' | HT);
              Consume (Window, Found + 1);
              Current := Part_Head;
            elsif At_End or else Window.Length > MAX_MARKER_LINE then
              exit;
            else
              Read_More;
            end if;
          when Part_Head =>
            Found := (if Starts_With (CRLF) then 1 else Scanning.Find (Content (Window), CRLF & CRLF));
            Found := (if Found <= 1 then Found else Found + 2);
            if Found > 0 then
              exit when Natural (Into.Parts.Length) = Max_Parts;
              declare
                ITEM : constant Part := Part_Of (Window.Data (1..Found - 1 - (if Found = 1 then 0 else 2)));
              begin
                exit when ITEM.Name'Length = 0;
                Free (Head);
                Head := new Part'(ITEM);
              end;
              Consume (Window, Found + 1);
              if Head.File_Length > 0 then
                Path := new Str'(New_Path);
                File := OS.Create_File (Path.all);
                Size := 0;
              end if;
              Current := Part_Content;
            elsif At_End or else Window.Length > MAX_HEAD then
              exit;
            else
              Read_More;
            end if;
          when Part_Content =>
            Found := Scanning.Find (Content (Window), DELIMITER);
            if Found > 0 then
              Take_Content (Window.Data (1..Found - 1));
              Consume (Window, Found - 1 + DELIMITER'Length);
              End_Part;
              Current := After_Marker;
            elsif At_End then
              exit;
            else
              if Window.Length >= DELIMITER'Length then
                Take_Content (Window.Data (1..Window.Length - DELIMITER'Length + 1));
                Consume (Window, Window.Length - DELIMITER'Length + 1);
              end if;
              Read_More;
            end if;
          when Epilogue =>
            Clear (Window);
            if At_End then
              Valid := True;
              Release;
              return;
            end if;
            Read_More;
        end case;
      end loop;
      Clean_Up;
    exception
      when Field_Too_Long =>
        Clean_Up;
      when others =>
        Clean_Up;
        raise;
    end;

end;
