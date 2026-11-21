with Sparrow;                    use Sparrow;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.IO.Process;
with Sparrow.Sqlite;             use Sparrow.Sqlite;
with Sparrow.Sqlite.Migrations;
with Sparrow.Sqlite.Per_Worker;
with Sparrow.Strings;            use Sparrow.Strings;
with Sparrow.Templates;
with Sparrow.Templates.Bindings; use Sparrow.Templates.Bindings;

package body Todo_Pages is

  package Requests  renames Sparrow.Http.Requests;
  package Responses renames Sparrow.Http.Responses;

  Views : Sparrow.Templates.Library;

  STEPS : constant Sparrow.Sqlite.Migrations.Step_List :=
    (1 => Sparrow.Sqlite.Migrations.Step (1, Str'("CREATE TABLE IF NOT EXISTS todos (")
                                             & "  id    INTEGER PRIMARY KEY,"
                                             & "  title TEXT NOT NULL,"
                                             & "  done  INTEGER NOT NULL DEFAULT 0)"));

  DATABASE_PATH : constant Str := Sparrow.IO.Process.Environment ("DATABASE", Default => "todos.db");

  package Databases is new Sparrow.Sqlite.Per_Worker (Worker_Id, Path => DATABASE_PATH, Steps => STEPS);

  procedure Add_Statement_Rows is new Sparrow.Templates.Bindings.Add_Rows (Statement);

  procedure Open_Connection  (Worker : Worker_Id) renames Databases.Open;
  procedure Close_Connection (Worker : Worker_Id) renames Databases.Close;

  function Worker_Database (Request : Http_Request) return Databases.Reference is
    (Databases.Connection (Requests.Worker (Request)));

  procedure Load_Views (Directory : Str) is
    Loaded, Failed : Natural;
    begin
      Sparrow.Templates.Load_Directory (Views, Directory, Loaded, Failed);
      if Failed > 0 or else Loaded = 0 then
        raise Program_Error with To_String ("templates in " & Directory & ": " & Image (Failed) & " did not compile");
      end if;
    end;

  ---------------
  -- Rendering --
  ---------------

  type Filter is (All_Todos, Active, Finished);

  function Filter_Of (Request : Http_Request) return Filter is
    (declare
       NAME : constant Str := (if Requests.Has_Query_Value (Request, "filter") then Requests.Query_Value (Request, "filter")
                               else Requests.Form_Value (Request, "filter"));
     begin
       (if NAME = "active" then Active elsif NAME = "done" then Finished else All_Todos));

  procedure Bind_Todos (Data : in out Binding_Set; Db : in out Database; Shown : Filter) is
    Todos  : Statement;
    Counts : Statement;
    begin
      Prepare (Db, Todos, Str'("SELECT id, title, nullif(done, 0) AS done FROM todos")
                          & " WHERE ?1 IS NULL OR done = ?1 ORDER BY id");
      case Shown is
        when All_Todos => Bind_Null (Todos, 1);
        when Active    => Bind (Todos, 1, False);
        when Finished  => Bind (Todos, 1, True);
      end case;
      Add_Statement_Rows (Data, "todos", Todos);

      Prepare (Db, Counts, Str'("SELECT count(*) FILTER (WHERE NOT done) AS left,")
                           & " count(*) FILTER (WHERE done) AS finished FROM todos");
      if Next_Row (Counts) then
        Set (Data, "left",     Integer_Value (Counts, "left"));
        Set (Data, "finished", Integer_Value (Counts, "finished") > 0);
      end if;

      Set (Data, "filter",        (case Shown is when All_Todos => "all", when Active => "active", when Finished => "done"));
      Set (Data, "filter_all",    Shown = All_Todos);
      Set (Data, "filter_active", Shown = Active);
      Set (Data, "filter_done",   Shown = Finished);
    end;

  procedure Render (Response : in out Http_Response; Name : Str; Data : Binding_Set) is
    Found : Boolean;
    begin
      Sparrow.Templates.Render (Views, Name, Sparrow.Templates.Bindings.Source (Data), Response.Content, Found);
      if not Found then
        raise Program_Error with To_String ("no template " & Name);
      end if;
    end;

  procedure Send_List (Request : Http_Request; Response : in out Http_Response) is
    Data : Binding_Set;
    begin
      Bind_Todos (Data, Worker_Database (Request), Filter_Of (Request));
      Set (Data, "oob", True);
      Responses.Begin_Content (Response, OK, TEXT_HTML);
      Render (Response, "list", Data);
      Render (Response, "footer", Data);
    end;

  function From_Our_Page (Request : Http_Request; Response : in out Http_Response) return Boolean is
    OURS : constant Boolean := Requests.Header (Request, "X-Requested-With") = "htmx";
    begin
      if not OURS then
        Responses.Fail (Response, FORBIDDEN);
      end if;
      return OURS;
    end;

  procedure Change_One (Request : Http_Request; Response : in out Http_Response; Sql : Str) is
    Change : Statement;
    begin
      if From_Our_Page (Request, Response) then
        Prepare (Worker_Database (Request), Change, Sql);
        Bind (Change, 1, Requests.Integer_Parameter (Request, "id"));
        Run (Change);
        Send_List (Request, Response);
      end if;
    end;

  --------------
  -- Handlers --
  --------------

  procedure Home (Request : Http_Request; Response : in out Http_Response) is
    Data : Binding_Set;
    begin
      Bind_Todos (Data, Worker_Database (Request), Filter_Of (Request));
      Responses.Begin_Content (Response, OK, TEXT_HTML);
      Render (Response, "page", Data);
    end;

  procedure List (Request : Http_Request; Response : in out Http_Response) renames Send_List;

  procedure Add (Request : Http_Request; Response : in out Http_Response) is
    TITLE  : constant Str_UTF8 := Str_UTF8 (Trim (Str (Requests.Form_Text (Request, "title")), Both));
    Insert : Statement;
    begin
      if not From_Our_Page (Request, Response) then
        return;
      elsif TITLE'Length not in 1..200 then
        Responses.Send (Response, UNPROCESSABLE_CONTENT, "A title is 1 to 200 bytes of text.");
        return;
      end if;
      Prepare (Worker_Database (Request), Insert, "INSERT INTO todos (title) VALUES (?1)");
      Bind (Insert, 1, TITLE);
      Run (Insert);
      Send_List (Request, Response);
    end;

  procedure Toggle (Request : Http_Request; Response : in out Http_Response) is
    begin
      Change_One (Request, Response, "UPDATE todos SET done = NOT done WHERE id = ?1");
    end;

  procedure Remove (Request : Http_Request; Response : in out Http_Response) is
    begin
      Change_One (Request, Response, "DELETE FROM todos WHERE id = ?1");
    end;

  procedure Clear_Done (Request : Http_Request; Response : in out Http_Response) is
    Clear : Statement;
    begin
      if From_Our_Page (Request, Response) then
        Prepare (Worker_Database (Request), Clear, "DELETE FROM todos WHERE done");
        Run (Clear);
        Send_List (Request, Response);
      end if;
    end;

end;
