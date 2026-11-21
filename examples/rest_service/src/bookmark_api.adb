with Sparrow;               use Sparrow;
with Sparrow.Encoding;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Http.Spans;
with Sparrow.IO.Process;
with Sparrow.Json;          use Sparrow.Json;
with Sparrow.Json.Builders; use Sparrow.Json.Builders;
with Sparrow.Jwt;
with Sparrow.Sqlite;        use Sparrow.Sqlite;
with Sparrow.Sqlite.Migrations;
with Sparrow.Sqlite.Per_Worker;
with Sparrow.Strings;       use Sparrow.Strings;
with Sparrow.Times;         use Sparrow.Times;

package body Bookmark_Api is

  package Requests  renames Sparrow.Http.Requests;
  package Responses renames Sparrow.Http.Responses;

  Signing_Key : Sparrow.Jwt.Key;

  STEPS : constant Sparrow.Sqlite.Migrations.Step_List :=
    (1 => Sparrow.Sqlite.Migrations.Step (1, Str'("CREATE TABLE IF NOT EXISTS bookmarks (")
                                             & "  id      INTEGER PRIMARY KEY,"
                                             & "  url     TEXT NOT NULL,"
                                             & "  title   TEXT NOT NULL,"
                                             & "  note    TEXT NOT NULL DEFAULT '',"
                                             & "  created INTEGER NOT NULL)"));

  COLUMNS       : constant Str := "id, url, title, note, created";
  DATABASE_PATH : constant Str := Sparrow.IO.Process.Environment ("DATABASE", Default => "bookmarks.db");

  package Databases is new Sparrow.Sqlite.Per_Worker (Worker_Id, Path => DATABASE_PATH, Steps => STEPS);

  -----------
  -- Setup --
  -----------

  procedure Set_Secret (Secret : Str) is
    begin
      Signing_Key := Sparrow.Jwt.To_Key (Secret);
    end;

  function Demo_Token (Subject : Str_UTF8) return Str is
    Now : Unix_Seconds;
    begin
      Sparrow.IO.Process.Read_Clock (Now);
      return Sparrow.Jwt.Sign_Subject (Signing_Key, Subject, Now, Lifetime => 3600);
    end;

  procedure Open_Connection  (Worker : Worker_Id) renames Databases.Open;
  procedure Close_Connection (Worker : Worker_Id) renames Databases.Close;

  function Worker_Database (Request : Http_Request) return Databases.Reference is
    (Databases.Connection (Requests.Worker (Request)));

  -------------
  -- Answers --
  -------------

  procedure Send_Error (Response : in out Http_Response; Status : Status_Code; Message : Str_UTF8) is
    Json : Builder (Response.Content'Access);
    begin
      Responses.Begin_Content (Response, Status, APPLICATION_JSON);
      Begin_Object (Json);
      Member (Json, "error", Message);
      End_Object (Json);
    end;

  procedure Write_Bookmark (Json : in out Builder; Row : Statement) is
    CREATED : constant Unix_Seconds := Unix_Seconds (Integer_Value (Row, "created"));
    begin
      Begin_Object (Json);
      Member (Json, "id",      Integer_Value (Row, "id"));
      Member (Json, "url",     Text (Row, "url"));
      Member (Json, "title",   Text (Row, "title"));
      Member (Json, "note",    Text (Row, "note"));
      Member (Json, "created", Str_UTF8 (Rfc3339 (To_Microseconds (CREATED))));
      End_Object (Json);
    end;

  procedure Send_Bookmark (Response : in out Http_Response; Query : in out Statement; Status : Status_Code := OK) is
    Json : Builder (Response.Content'Access);
    begin
      if not Next_Row (Query) then
        Send_Error (Response, NOT_FOUND, "no such bookmark");
        return;
      end if;
      Responses.Begin_Content (Response, Status, APPLICATION_JSON);
      Write_Bookmark (Json, Query);
    end;

  ------------
  -- Checks --
  ------------

  function Authorized (Request : Http_Request; Response : in out Http_Response) return Boolean is
    Claims : Document (Node_Capacity => 16, Text_Capacity => 1024);
    Valid  : Boolean;
    begin
      Sparrow.Jwt.Verify (Signing_Key,
                          Sparrow.Jwt.Bearer_Token (Requests.Header (Request, "Authorization")),
                          Requests.Now (Request),
                          Claims,
                          Valid);
      if not Valid then
        Responses.Set_Header (Response, "WWW-Authenticate", "Bearer");
        Send_Error (Response, UNAUTHORIZED, "a valid bearer token is required");
      end if;
      return Valid;
    end;

  BOOKMARK_RULES : constant Rule_List :=
    (Required ("url",   Text_Shape, Shortest => 1, Longest => 2048),
     Required ("title", Text_Shape, Shortest => 1, Longest => 200),
     Optional ("note",  Text_Shape, Longest => 2000));

  function Starts (Text, Prefix : Str_UTF8) return Boolean is
    (Text'Length >= Prefix'Length and then Text (Text'First..Text'First + Prefix'Length - 1) = Prefix);

  function Acceptable (Request : Http_Request; Response : in out Http_Response; Fields : Document) return Boolean is
    URL : constant Str_UTF8 := Text (Fields, "url");
    begin
      if not Requests.Has_Content_Type (Request, "application/json") then
        Send_Error (Response, UNSUPPORTED_MEDIA_TYPE, "send application/json");
        return False;
      elsif not Is_Valid (Fields) then
        Send_Error (Response, BAD_REQUEST, "the body is not JSON");
        return False;
      elsif Problem (Fields, BOOKMARK_RULES) /= "" then
        Send_Error (Response, UNPROCESSABLE_CONTENT, Problem (Fields, BOOKMARK_RULES));
        return False;
      elsif URL'Length <= 7 or else not (Starts (URL, "http://") or else Starts (URL, "https://")) then
        Send_Error (Response, UNPROCESSABLE_CONTENT, "url: must be an http or https URL");
        return False;
      end if;
      return True;
    end;

  procedure Bind_Fields (Query : in out Statement; Fields : Document) is
    begin
      Bind (Query, 1, Text (Fields, "url"));
      Bind (Query, 2, Text (Fields, "title"));
      Bind (Query, 3, Text (Fields, "note"));
    end;

  function Contains_Pattern (Text : Str_UTF8) return Str_UTF8 is
    Result : Str_UTF8 (1..2 * Text'Length + 2);
    Last   : Natural := 1;
    begin
      Result (1) := '%';
      for Symbol of Text loop
        if Symbol in '%' | '_' | '\' then
          Last := Last + 1;
          Result (Last) := '\';
        end if;
        Last := Last + 1;
        Result (Last) := Symbol;
      end loop;
      Last := Last + 1;
      Result (Last) := '%';
      return Result (1..Last);
    end;

  --------------
  -- Handlers --
  --------------

  procedure List (Request : Http_Request; Response : in out Http_Response) is
    SEARCH : constant Str_UTF8                := Requests.Query_Text (Request, "q");
    LIMIT  : constant Long                    := Long'Min (200, Requests.Integer_Query (Request, "limit", 50));
    TIMED  : constant Sparrow.Http.Spans.Span := Sparrow.Http.Spans.Start (Request, "search bookmarks");
    Db     : Database renames Worker_Database (Request);
    Query  : Statement;
    Json   : Builder (Response.Content'Access);
    begin
      Prepare (Db, Query, "SELECT " & COLUMNS & " FROM bookmarks"
                          & " WHERE ?1 = '' OR title LIKE ?2 ESCAPE '\' OR url LIKE ?2 ESCAPE '\'"
                          & " ORDER BY id DESC LIMIT ?3");
      Bind (Query, 1, SEARCH);
      Bind (Query, 2, Contains_Pattern (SEARCH));
      Bind (Query, 3, Long'Max (1, LIMIT));

      Responses.Begin_Content (Response, OK, APPLICATION_JSON);
      Begin_Object (Json);
      Key (Json, "bookmarks");
      Begin_Array (Json);
      while Next_Row (Query) loop
        Write_Bookmark (Json, Query);
      end loop;
      End_Array (Json);
      End_Object (Json);
    end;

  procedure Show (Request : Http_Request; Response : in out Http_Response) is
    Db    : Database renames Worker_Database (Request);
    Query : Statement;
    begin
      Prepare (Db, Query, "SELECT " & COLUMNS & " FROM bookmarks WHERE id = ?1");
      Bind (Query, 1, Requests.Integer_Parameter (Request, "id"));
      Send_Bookmark (Response, Query);
    end;

  procedure Create (Request : Http_Request; Response : in out Http_Response) is
    Db     : Database renames Worker_Database (Request);
    Fields : Document (Requests.Json_Nodes (Request), Requests.Json_Text (Request));
    Insert : Statement;
    begin
      Requests.Parse_Json (Request, Fields);
      if not Authorized (Request, Response) or else not Acceptable (Request, Response, Fields) then
        return;
      end if;
      Prepare (Db, Insert, "INSERT INTO bookmarks (url, title, note, created) VALUES (?1, ?2, ?3, ?4) RETURNING " & COLUMNS);
      Bind_Fields (Insert, Fields);
      Bind (Insert, 4, Long (Requests.Now (Request)));
      Send_Bookmark (Response, Insert, Status => CREATED);
      Responses.Set_Header (Response, "Location", "/api/bookmarks/" & Sparrow.Encoding.Decimal_Image (Last_Insert_Id (Db)));
    end;

  procedure Replace (Request : Http_Request; Response : in out Http_Response) is
    Db     : Database renames Worker_Database (Request);
    Fields : Document (Requests.Json_Nodes (Request), Requests.Json_Text (Request));
    Update : Statement;
    begin
      Requests.Parse_Json (Request, Fields);
      if not Authorized (Request, Response) or else not Acceptable (Request, Response, Fields) then
        return;
      end if;
      Prepare (Db, Update, "UPDATE bookmarks SET url = ?1, title = ?2, note = ?3 WHERE id = ?4 RETURNING " & COLUMNS);
      Bind_Fields (Update, Fields);
      Bind (Update, 4, Requests.Integer_Parameter (Request, "id"));
      Send_Bookmark (Response, Update);
    end;

  procedure Remove (Request : Http_Request; Response : in out Http_Response) is
    Db     : Database renames Worker_Database (Request);
    Delete : Statement;
    begin
      if not Authorized (Request, Response) then
        return;
      end if;
      Prepare (Db, Delete, "DELETE FROM bookmarks WHERE id = ?1");
      Bind (Delete, 1, Requests.Integer_Parameter (Request, "id"));
      Run (Delete);
      if Changes (Db) = 0 then
        Send_Error (Response, NOT_FOUND, "no such bookmark");
      else
        Response.Status := NO_CONTENT;
      end if;
    end;

  function Database_Ready (Request : Http_Request) return Boolean is
    Db    : Database renames Worker_Database (Request);
    Query : Statement;
    begin
      Prepare (Db, Query, "SELECT 1");
      return Next_Row (Query);
    end;

end;
