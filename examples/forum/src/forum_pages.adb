with Sparrow.Http; use Sparrow.Http;
with Forum_BBCode;
with Sparrow;                    use Sparrow;
with Sparrow.Crypto;
with Sparrow.Telemetry;
with Sparrow.Sqlite;             use Sparrow.Sqlite;
with Sparrow.Templates;          use Sparrow.Templates;
with Sparrow.Valkey;

package body Forum_Pages is


   Views : Sparrow.Templates.Library;

   STEPS : constant Sparrow.Sqlite.Step_List :=
      (Sparrow.Sqlite.Step (1, "CREATE TABLE IF NOT EXISTS users ("
                                          & "  id       INTEGER PRIMARY KEY,"
                                          & "  name     TEXT NOT NULL UNIQUE COLLATE NOCASE,"
                                          & "  password TEXT NOT NULL,"
                                          & "  joined   INTEGER NOT NULL DEFAULT (unixepoch()));"
                                          & "CREATE TABLE IF NOT EXISTS threads ("
                                          & "  id        INTEGER PRIMARY KEY,"
                                          & "  title     TEXT NOT NULL,"
                                          & "  author    INTEGER NOT NULL REFERENCES users,"
                                          & "  last_post INTEGER NOT NULL DEFAULT (unixepoch()));"
                                          & "CREATE TABLE IF NOT EXISTS posts ("
                                          & "  id      INTEGER PRIMARY KEY,"
                                          & "  thread  INTEGER NOT NULL REFERENCES threads,"
                                          & "  author  INTEGER NOT NULL REFERENCES users,"
                                          & "  body    TEXT NOT NULL,"
                                          & "  written INTEGER NOT NULL DEFAULT (unixepoch()));"
                                          & "CREATE INDEX IF NOT EXISTS posts_by_thread ON posts (thread, id);"
                                          & "CREATE INDEX IF NOT EXISTS threads_by_activity ON threads (last_post DESC)"),
       Sparrow.Sqlite.Step (2, "CREATE TABLE categories ("
                                          & "  id       INTEGER PRIMARY KEY,"
                                          & "  name     TEXT NOT NULL,"
                                          & "  position INTEGER NOT NULL);"
                                          & "CREATE TABLE boards ("
                                          & "  id          INTEGER PRIMARY KEY,"
                                          & "  category    INTEGER NOT NULL REFERENCES categories,"
                                          & "  name        TEXT NOT NULL,"
                                          & "  description TEXT NOT NULL,"
                                          & "  position    INTEGER NOT NULL);"
                                          & "INSERT INTO categories VALUES (1, 'The forum', 1), (2, 'Community', 2);"
                                          & "INSERT INTO boards VALUES"
                                          & "  (1, 1, 'Announcements', 'News about this forum and the server it runs on.', 1),"
                                          & "  (2, 1, 'Help and support', 'Stuck? Ask here.', 2),"
                                          & "  (3, 2, 'General discussion', 'Anything that fits nowhere else.', 1),"
                                          & "  (4, 2, 'Show and tell', 'Things you have built.', 2);"
                                          & "ALTER TABLE threads ADD COLUMN board INTEGER NOT NULL DEFAULT 3;"
                                          & "ALTER TABLE threads ADD COLUMN views INTEGER NOT NULL DEFAULT 0;"
                                          & "CREATE INDEX threads_by_board ON threads (board, last_post DESC);"
                                          & "CREATE INDEX posts_by_author ON posts (author)"));

   DATABASE_PATH : constant Str := Sparrow.Environment ("DATABASE", Default => "forum.db");

   package Databases is new Sparrow.Sqlite.Per_Worker (Worker_Id, Path => DATABASE_PATH, Steps => STEPS);

   procedure Add_Statement_Rows is new Sparrow.Templates.Add_Rows (Statement);

   procedure Open_Connection  (Worker : Worker_Id) renames Databases.Open;
   procedure Close_Connection (Worker : Worker_Id) renames Databases.Close;

   function Worker_Database (Request : Http_Request) return Databases.Reference
      is (Databases.Connection (Worker (Request)));

   function Session_Secret return Str is
      CONFIGURED : constant Str := Sparrow.Environment ("SESSION_SECRET", Default => "");
      begin
         if CONFIGURED'Length > 0 then
            return CONFIGURED;
         end if;
         Telemetry.Warning ("no SESSION_SECRET: everyone is logged out when the server restarts");
         return Random_Secret;
      end;

   function Visitor_Store return Store is
      SHARED : constant Str := Sparrow.Environment ("VALKEY_URL", Default => "");
      begin
         if SHARED'Length > 0 then
            return Table_Store (Sparrow.Valkey.Sessions (SHARED, Prefix => "forum:"), Cookie_Name => "forum_session");
         end if;
         return Cookie_Store (Secret          => Session_Secret,
                              Cookie_Name     => "forum_session",
                              Previous_Secret => Sparrow.Environment ("SESSION_SECRET_PREVIOUS", Default => ""));
      end;

   VISITORS : constant Store := Visitor_Store;

   Watchers : Sparrow.Http.Group (Capacity => 1024);

   procedure Load_Views (Directory : Str) is
      Loaded, Failed : Natural;
      begin
         Sparrow.Templates.Load_Directory (Views, Directory, Loaded, Failed,
                                           Reload => Sparrow.Environment ("RELOAD_TEMPLATES") = "on");
         if Failed > 0 or else Loaded = 0 then
            raise Program_Error with To_String ("templates in " & Directory & ": " & Image (Failed) & " did not compile");
         end if;
      end;

   function Style_Folder return Str is (Sparrow.Environment ("FORUM_STYLE", "forum/styles/classic"));

   function Simple_Name (Path : Str) return Str is (Str'(Path (Index (Path, '/', Backward) + 1..Path'Last)));

   STYLE_SHEET : constant Str := "/style/" & Simple_Name (Style_Folder) & ".css";

   -------------
   -- Helpers --
   -------------

   TOPICS_PER_PAGE : constant := 25;
   POSTS_PER_PAGE  : constant := 15;

   function Rank_Of (Posts : Str) return Str
      is ("CASE WHEN " & Posts & " < 5 THEN 'New member' WHEN " & Posts & " < 25 THEN 'Member' WHEN "
            & Posts & " < 100 THEN 'Regular' ELSE 'Veteran' END");

   function Page_Holding (Position : Str) return Str
      is ("((" & Position & ") - 1) / " & Image (Long (POSTS_PER_PAGE)) & " + 1");

   function Image (Value : Long) return Str renames Sparrow.Image;

   function Logged_In (Session : Sparrow.Http.Session) return Boolean is (Has (Session, "user_id"));

   function User_Id (Session : Sparrow.Http.Session) return Long is
      Value : Long;
      Valid : Boolean;
      begin
         Sparrow.Parse_Decimal (Str (Get (Session, "user_id")), Value, Valid);
         return (if Valid then Value else 0);
      end;

   function Query_Number (Request : Http_Request; Name : Str) return Long is
      Value : Long;
      Valid : Boolean;
      begin
         Sparrow.Parse_Decimal (Query_Value (Request, Name), Value, Valid);
         return (if Valid then Value else 0);
      end;

   function Count_Of (Db : in out Database; Sql : Str; Id : Long) return Natural is
      Query : Statement;
      begin
         Prepare (Db, Query, Sql);
         Bind (Query, 1, Id);
         return (if Next_Row (Query) then Natural (Integer_Value (Query, 1)) else 0);
      end;

   function Paged (Request : Http_Request; Data : in out Binding_Set; Items : Natural; Per_Page : Positive) return Positive is
      LAST    : constant Positive := Natural'Max (1, (Items + Per_Page - 1) / Per_Page);
      CURRENT : constant Positive := Positive (Long'Max (1, Long'Min (Long (LAST), Query_Number (Request, "page"))));
      begin
         Set (Data, "page",  Long (CURRENT));
         Set (Data, "paged", LAST > 1);
         for Number in 1..LAST loop
            declare
               ITEM : constant Sparrow.Templates.Scope := Add_Item (Data, "pages");
            begin
               Set (Data, "number",  Long (Number),    Within => ITEM);
               Set (Data, "current", Number = CURRENT, Within => ITEM);
            end;
         end loop;
         return CURRENT;
      end;

   procedure Render_Page (Response : in out Http_Response;
                          Session  : in out Sparrow.Http.Session;
                          Name     : Str;
                          Data     : in out Binding_Set;
                          Status   : Status_Code := OK) is
      Found : Boolean;
      begin
         Set (Data, "style_sheet", Str_UTF8 (STYLE_SHEET));
         Set (Data, "logged_in",   Logged_In (Session));
         Set (Data, "user_name",   Get (Session, "user_name"));
         Set (Data, "csrf_token",  Str_UTF8 (Csrf_Token (Session)));
         if Has (Session, "flash") then
            Set (Data, "flash", Get (Session, "flash"));
            Remove (Session, "flash");
         end if;
         VISITORS.Save (Session, Response);
         Begin_Content (Response, Status, TEXT_HTML);
         Sparrow.Templates.Render (Views, Name, Sparrow.Templates.Source (Data), Response.Content, Found);
         if not Found then
            raise Program_Error with To_String ("no template " & Name);
         end if;
      end;

   procedure Redirect_With (Response          : in out Http_Response;
                            Session           : in out Sparrow.Http.Session;
                            Location, Message : Str) is
      begin
         if Message'Length > 0 then
            Set (Session, "flash", Str_UTF8 (Message));
         end if;
         VISITORS.Save (Session, Response);
         Redirect (Response, Location);
      end;

   function Form_Is_Ours (Request  : Http_Request;
                          Response : in out Http_Response;
                          Session  : Sparrow.Http.Session) return Boolean is
      begin
         if Csrf_Valid (Session, Request) then
            return True;
         end if;
         Send (Response, FORBIDDEN, "This form has expired. Go back, reload the page and try again.");
         return False;
      end;

   -------------
   -- Reading --
   -------------

   procedure Home (Request : Http_Request; Response : in out Http_Response) is
      Session    : Sparrow.Http.Session := VISITORS.Load (Request);
      Data       : Binding_Set;
      Db         : Database renames Worker_Database (Request);
      Categories : Statement;
      Boards     : Statement;
      Totals     : Statement;
      begin
         Prepare (Db, Categories, "SELECT id, name FROM categories ORDER BY position");
         -- TODO: ta 1.7 workaround: drop Str'(...) once ta resolves long literal & call & literal chains again.
         Prepare (Db, Boards,
                  Str'("SELECT b.id AS id, b.name AS name, b.description AS description,")
                  & "       (SELECT count(*) FROM threads WHERE board = b.id) AS topics,"
                  & "       (SELECT count(*) FROM posts p JOIN threads t ON t.id = p.thread"
                  & "         WHERE t.board = b.id) AS posts,"
                  & "       strftime('%Y-%m-%d %H:%M', last.written, 'unixepoch') AS last_time,"
                  & "       who.name AS last_author, last.thread AS last_thread, last.id AS last_post,"
                  & "       (SELECT " & Page_Holding ("count(*)") & " FROM posts WHERE thread = last.thread) AS last_page"
                  & "  FROM boards b"
                  & "  LEFT JOIN posts last ON last.id ="
                  & "       (SELECT max(p.id) FROM posts p JOIN threads t ON t.id = p.thread WHERE t.board = b.id)"
                  & "  LEFT JOIN users who ON who.id = last.author"
                  & " WHERE b.category = ?1 ORDER BY b.position");
         while Next_Row (Categories) loop
            declare
               CATEGORY : constant Sparrow.Templates.Scope := Add_Item (Data, "categories");
            begin
               Set (Data, "name", Text (Categories, "name"), Within => CATEGORY);
               Reset (Boards);
               Bind (Boards, 1, Integer_Value (Categories, "id"));
               Add_Statement_Rows (Data, "boards", Boards, Within => CATEGORY);
            end;
         end loop;

         Prepare (Db, Totals,
                  "SELECT (SELECT count(*) FROM posts) AS posts, (SELECT count(*) FROM threads) AS topics,"
                  & "       (SELECT count(*) FROM users) AS members,"
                  & "       (SELECT name FROM users ORDER BY id DESC LIMIT 1) AS newest");
         Add_Statement_Rows (Data, "totals", Totals);
         Render_Page (Response, Session, "index", Data);
      end;

   procedure Show_Board (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      ID      : constant Long                 := Integer_Parameter (Request, "id");
      Db      : Database renames Worker_Database (Request);
      Data    : Binding_Set;
      Board   : Statement;
      Topics  : Statement;
      Page    : Positive;
      begin
         Prepare (Db, Board, "SELECT name, description FROM boards WHERE id = ?1");
         Bind (Board, 1, ID);
         if not Next_Row (Board) then
            Send (Response, NOT_FOUND, "There is no such forum.");
            return;
         end if;
         Set (Data, "board_id",    ID);
         Set (Data, "title",       Text (Board, "name"));
         Set (Data, "description", Text (Board, "description"));
         Page := Paged (Request, Data, Count_Of (Db, "SELECT count(*) FROM threads WHERE board = ?1", ID), TOPICS_PER_PAGE);

         -- TODO: ta 1.7 workaround: drop Str'(...) once ta resolves long literal & call & literal chains again.
         Prepare (Db, Topics,
                  Str'("SELECT t.id AS id, t.title AS title, starter.name AS author, t.views AS views,")
                  & "       (SELECT count(*) - 1 FROM posts WHERE thread = t.id) AS replies,"
                  & "       strftime('%Y-%m-%d %H:%M', last.written, 'unixepoch') AS last_time,"
                  & "       who.name AS last_author, last.id AS last_post,"
                  & "       (SELECT " & Page_Holding ("count(*)") & " FROM posts WHERE thread = t.id) AS last_page"
                  & "  FROM threads t"
                  & "  JOIN users starter ON starter.id = t.author"
                  & "  JOIN posts last ON last.id = (SELECT max(id) FROM posts WHERE thread = t.id)"
                  & "  JOIN users who ON who.id = last.author"
                  & " WHERE t.board = ?1 ORDER BY t.last_post DESC, t.id DESC LIMIT ?2 OFFSET ?3");
         Bind (Topics, 1, ID);
         Bind (Topics, 2, Long (TOPICS_PER_PAGE));
         Bind (Topics, 3, Long ((Page - 1) * TOPICS_PER_PAGE));
         Add_Statement_Rows (Data, "topics", Topics);
         Render_Page (Response, Session, "board", Data);
      end;

   procedure Thread_Page (Request  : Http_Request;
                          Response : in out Http_Response;
                          Session  : in out Sparrow.Http.Session;
                          Error    : Str := "";
                          Draft    : Str_UTF8 := "") is
      ID     : constant Long := Integer_Parameter (Request, "id");
      Data   : Binding_Set;
      Thread : Statement;
      Posts  : Statement;
      Quoted : Statement;
      Db     : Database renames Worker_Database (Request);
      Page   : Positive;
      begin
         Prepare (Db, Thread,
                  "SELECT t.title AS title, b.id AS board_id, b.name AS board_name"
                  & "  FROM threads t JOIN boards b ON b.id = t.board WHERE t.id = ?1");
         Bind (Thread, 1, ID);
         if not Next_Row (Thread) then
            Send (Response, NOT_FOUND, "There is no such topic.");
            return;
         end if;
         Set (Data, "id",         ID);
         Set (Data, "title",      Text (Thread, "title"));
         Set (Data, "board_id",   Integer_Value (Thread, "board_id"));
         Set (Data, "board_name", Text (Thread, "board_name"));
         Page := Paged (Request, Data, Count_Of (Db, "SELECT count(*) FROM posts WHERE thread = ?1", ID), POSTS_PER_PAGE);

         -- TODO: ta 1.7 workaround: drop Str'(...) once ta resolves long literal & call & literal chains again.
         Prepare (Db, Posts,
                  Str'("SELECT p.id AS post_id, p.body AS body, u.name AS author,")
                  & "       strftime('%Y-%m-%d %H:%M', p.written, 'unixepoch') AS written,"
                  & "       strftime('%Y-%m-%d', u.joined, 'unixepoch') AS joined,"
                  & "       (SELECT count(*) FROM posts WHERE author = u.id) AS author_posts,"
                  & "       " & Rank_Of ("(SELECT count(*) FROM posts WHERE author = u.id)") & " AS rank"
                  & "  FROM posts p JOIN users u ON u.id = p.author"
                  & " WHERE p.thread = ?1 ORDER BY p.id LIMIT ?2 OFFSET ?3");
         Bind (Posts, 1, ID);
         Bind (Posts, 2, Long (POSTS_PER_PAGE));
         Bind (Posts, 3, Long ((Page - 1) * POSTS_PER_PAGE));
         declare
            Number : Natural := (Page - 1) * POSTS_PER_PAGE;
         begin
            while Next_Row (Posts) loop
               Number := Number + 1;
               declare
                  POST : constant Sparrow.Templates.Scope := Add_Item (Data, "posts");
               begin
                  Set (Data, "post_id",      Integer_Value (Posts, "post_id"),                             Within => POST);
                  Set (Data, "row_class",    (if Number mod 2 = 1 then "row1" else "row2"),                Within => POST);
                  Set (Data, "subject",      (if Number = 1 then "" else "Re: ") & Text (Thread, "title"), Within => POST);
                  Set (Data, "body_html",    Forum_BBCode.To_Html (Text (Posts, "body")),                  Within => POST);
                  Set (Data, "author",       Text (Posts, "author"),                                       Within => POST);
                  Set (Data, "written",      Text (Posts, "written"),                                      Within => POST);
                  Set (Data, "joined",       Text (Posts, "joined"),                                       Within => POST);
                  Set (Data, "rank",         Text (Posts, "rank"),                                         Within => POST);
                  Set (Data, "author_posts", Integer_Value (Posts, "author_posts"),                        Within => POST);
               end;
            end loop;
         end;

         if Error'Length > 0 then
            Set (Data, "error", Str_UTF8 (Error));
            Set (Data, "draft", Draft);
         elsif Query_Number (Request, "quote") > 0 then
            Prepare (Db, Quoted,
                     "SELECT u.name AS author, p.body AS body FROM posts p JOIN users u ON u.id = p.author"
                     & " WHERE p.id = ?1 AND p.thread = ?2");
            Bind (Quoted, 1, Query_Number (Request, "quote"));
            Bind (Quoted, 2, ID);
            if Next_Row (Quoted) then
               Set (Data, "draft", "[quote=""" & Text (Quoted, "author") & """]" & Text (Quoted, "body") & "[/quote]"
                  & Str_UTF8'(1 => LF));
            end if;
         end if;
         Render_Page (Response, Session, "thread", Data, Status => (if Error'Length > 0 then UNPROCESSABLE_CONTENT else OK));
      end;

   procedure Show_Thread (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      Seen    : Statement;
      begin
         Prepare (Worker_Database (Request), Seen, "UPDATE threads SET views = views + 1 WHERE id = ?1");
         Bind (Seen, 1, Integer_Parameter (Request, "id"));
         Run (Seen);
         Thread_Page (Request, Response, Session);
      end;

   procedure Members (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      Data    : Binding_Set;
      List    : Statement;
      begin
         Prepare (Worker_Database (Request), List,
                  "SELECT name, strftime('%Y-%m-%d', joined, 'unixepoch') AS joined, posts, "
                  & Rank_Of ("posts") & " AS rank"
                  & "  FROM (SELECT u.name AS name, u.joined AS joined,"
                  & "               (SELECT count(*) FROM posts WHERE author = u.id) AS posts FROM users u)"
                  & " ORDER BY posts DESC, name LIMIT 500");
         Add_Statement_Rows (Data, "members", List);
         Set (Data, "title", "Members");
         Render_Page (Response, Session, "members", Data);
      end;

   procedure Events (Request : Http_Request; Response : in out Http_Response) is
      begin
         Sparrow.Http.Begin_Events (Response, Retry => 5_000);
         Sparrow.Http.Add (Watchers, Connection_Of (Request));
      end;

   -------------
   -- Writing --
   -------------

   MAX_TITLE : constant := 120;
   MAX_BODY  : constant := 10_000;

   procedure Add_Post (Db : in out Database; Thread, Author : Long; Text_Of : Str_UTF8) is
      Insert : Statement;
      begin
         Prepare (Db, Insert, "INSERT INTO posts (thread, author, body) VALUES (?1, ?2, ?3)");
         Bind (Insert, 1, Thread);
         Bind (Insert, 2, Author);
         Bind (Insert, 3, Text_Of);
         Run (Insert);
      end;

   procedure New_Thread (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      BOARD   : constant Long                 := Integer_Parameter (Request, "id");
      HERE    : constant Str                  := "/boards/" & Image (BOARD);
      TITLE   : constant Str_UTF8             := Trim (Form_Text (Request, "title"), Both);
      TEXT_OF : constant Str_UTF8             := Trim (Form_Text (Request, "body"), Both);
      Db      : Database renames Worker_Database (Request);
      Insert  : Statement;
      Id      : Long;
      begin
         if not Form_Is_Ours (Request, Response, Session) then
            return;
         elsif not Logged_In (Session) then
            Redirect_With (Response, Session, "/login", "Log in to start a topic.");
            return;
         elsif Count_Of (Db, "SELECT count(*) FROM boards WHERE id = ?1", BOARD) = 0 then
            Send (Response, NOT_FOUND, "There is no such forum.");
            return;
         elsif TITLE'Length not in 1..MAX_TITLE or else TEXT_OF'Length not in 1..MAX_BODY then
            Redirect_With (Response, Session, HERE, "A topic needs a subject (up to 120 bytes) and a first post.");
            return;
         end if;

         Begin_Transaction (Db);
         Prepare (Db, Insert, "INSERT INTO threads (title, author, board) VALUES (?1, ?2, ?3)");
         Bind (Insert, 1, TITLE);
         Bind (Insert, 2, User_Id (Session));
         Bind (Insert, 3, BOARD);
         Run (Insert);
         Id := Last_Insert_Id (Db);
         Add_Post (Db, Id, User_Id (Session), TEXT_OF);
         Commit (Db);

         Log_Info (Request, "thread started", Telemetry.Field ("thread", Id), Telemetry.Field ("user", User_Id (Session)));
         Sparrow.Http.Send_Event (Watchers, Str_UTF8 (Image (Id)), Name => "thread");
         Redirect_With (Response, Session, "/threads/" & Image (Id), "");
      end;

   procedure Reply (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      ID      : constant Long                 := Integer_Parameter (Request, "id");
      TEXT_OF : constant Str_UTF8             := Trim (Form_Text (Request, "body"), Both);
      Db      : Database renames Worker_Database (Request);
      Touch   : Statement;
      Post    : Long;
      Page    : Long;
      begin
         if not Form_Is_Ours (Request, Response, Session) then
            return;
         elsif not Logged_In (Session) then
            Redirect_With (Response, Session, "/login", "Log in to reply.");
            return;
         elsif TEXT_OF'Length not in 1..MAX_BODY then
            Thread_Page (Request, Response, Session, "A reply is 1 to 10,000 bytes.", TEXT_OF);
            return;
         end if;

         Begin_Transaction (Db);
         Prepare (Db, Touch, "UPDATE threads SET last_post = unixepoch() WHERE id = ?1");
         Bind (Touch, 1, ID);
         Run (Touch);
         if Changes (Db) = 0 then
            Rollback (Db);
            Send (Response, NOT_FOUND, "There is no such topic.");
            return;
         end if;
         Add_Post (Db, ID, User_Id (Session), TEXT_OF);
         Post := Last_Insert_Id (Db);
         Page := Long (Count_Of (Db, "SELECT " & Page_Holding ("count(*)") & " FROM posts WHERE thread = ?1", ID));
         Commit (Db);

         Sparrow.Http.Send_Event (Watchers, Str_UTF8 (Image (ID)), Name => "reply");
         Redirect_With (Response, Session, "/threads/" & Image (ID) & "?page=" & Image (Page) & "#post-" & Image (Post), "");
      end;

   --------------
   -- Accounts --
   --------------

   procedure Account_Page (Request  : Http_Request;
                           Response : in out Http_Response;
                           Session  : in out Sparrow.Http.Session;
                           Name     : Str;
                           Error    : Str := "") is
      Data : Binding_Set;
      begin
         Set (Data, "name", Form_Text (Request, "name"));
         if Error'Length > 0 then
            Set (Data, "error", Str_UTF8 (Error));
         end if;
         Render_Page (Response, Session, Name, Data, Status => (if Error'Length > 0 then UNPROCESSABLE_CONTENT else OK));
      end;

   procedure Register_Form (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      begin
         Account_Page (Request, Response, Session, "register");
      end;

   procedure Login_Form (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      begin
         Account_Page (Request, Response, Session, "login");
      end;

   procedure Log_In (Session : in out Sparrow.Http.Session; Id : Long; Name : Str_UTF8) is
      begin
         Set (Session, "user_id",   Str_UTF8 (Sparrow.Image (Id)));
         Set (Session, "user_name", Name);
         Renew (Session);
      end;

   function Valid_Name (Name : Str_UTF8) return Boolean
      is (Name'Length in 3..24 and then (for all Symbol of Name => Symbol in 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '-'));

   function New_Hash (Password : Str) return Str is
      Salt : Sparrow.Crypto.Salt_Bytes;
      begin
         Sparrow.Crypto.Fill_Random (Salt);
         return Sparrow.Crypto.Hash_Password (Password, Salt);
      end;

   procedure Register (Request : Http_Request; Response : in out Http_Response) is
      Session  : Sparrow.Http.Session := VISITORS.Load (Request);
      NAME     : constant Str_UTF8             := Trim (Form_Text (Request, "name"), Both);
      PASSWORD : constant Str                  := Form_Value (Request, "password");
      Db       : Database renames Worker_Database (Request);
      Insert   : Statement;
      begin
         if not Form_Is_Ours (Request, Response, Session) then
            return;
         elsif not Valid_Name (NAME) then
            Account_Page (Request, Response, Session, "register", "A name is 3 to 24 letters, digits, dashes or underscores.");
            return;
         elsif PASSWORD'Length not in 8..200 then
            Account_Page (Request, Response, Session, "register", "A password is 8 to 200 characters.");
            return;
         end if;

         Prepare (Db, Insert, "INSERT INTO users (name, password) VALUES (?1, ?2)");
         Bind (Insert, 1, NAME);
         Bind (Insert, 2, Str_UTF8 (New_Hash (PASSWORD)));
         begin
            Run (Insert);
         exception
            when Constraint_Violation =>
               Account_Page (Request, Response, Session, "register", "That name is taken.");
               return;
         end;
         Log_In (Session, Last_Insert_Id (Db), NAME);
         Log_Info (Request, "user registered", Telemetry.Field ("user", Last_Insert_Id (Db)), Telemetry.Field ("name", Str (NAME)));
         Redirect_With (Response, Session, "/", "Welcome, " & Str (NAME) & ".");
      end;

   DECOY_HASH : constant Str := New_Hash ("not anyone's password");

   procedure Login (Request : Http_Request; Response : in out Http_Response) is
      Session  : Sparrow.Http.Session := VISITORS.Load (Request);
      PASSWORD : constant Str                  := Form_Value (Request, "password");
      Find     : Statement;
      begin
         if not Form_Is_Ours (Request, Response, Session) then
            return;
         end if;
         Prepare (Worker_Database (Request), Find, "SELECT id, name, password FROM users WHERE name = ?1");
         Bind (Find, 1, Trim (Form_Text (Request, "name"), Both));
         if PASSWORD'Length <= 200 and then Next_Row (Find) then
            if Sparrow.Crypto.Verify_Password (PASSWORD, Str (Text (Find, "password"))) then
               Log_In (Session, Integer_Value (Find, "id"), Text (Find, "name"));
               Log_Info (Request, "logged in", Telemetry.Field ("user", Integer_Value (Find, "id")));
               Redirect_With (Response, Session, "/", "Welcome back, " & Str (Text (Find, "name")) & ".");
               return;
            end if;
         elsif Sparrow.Crypto.Verify_Password ("", DECOY_HASH) then
            null;
         end if;
         Log_Warning (Request, "login failed", Telemetry.Field ("name", Form_Value (Request, "name")));
         Account_Page (Request, Response, Session, "login", "That name and password do not match.");
      end;

   procedure Logout (Request : Http_Request; Response : in out Http_Response) is
      Session : Sparrow.Http.Session := VISITORS.Load (Request);
      begin
         if Form_Is_Ours (Request, Response, Session) then
            Clear (Session);
            Redirect_With (Response, Session, "/", "You are logged out.");
         end if;
      end;

end;
