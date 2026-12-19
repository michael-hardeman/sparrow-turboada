with Checks;            use Checks;
with Sparrow;           use Sparrow;
with Sparrow.Json;
with Sparrow.Templates; use Sparrow.Templates;

procedure Templates_Tests is

   Data : Binding_Set;

   -- Source rendered against Data, or "<invalid>" when it does not compile.
   function Rendered (Text : Str; From : Data_Source := Source (Data)) return Str is
      Page  : Template;
      Into  : Buffer;
      Valid : Boolean;
      begin
         Compile (Page, Text, Valid);
         if not Valid then
            Free (Page);
            return "<invalid>";
         end if;
         Render (Page, From, Into);
         return Result : constant Str := Content (Into) do
            Free (Into);
            Free (Page);
         end return;
      end;

   Author : Scope;
      begin
         Set (Data, "name", "Ada");
         Set (Data, "html", "<b>&""'</b>");
         Set (Data, "count", Long'(42));
         Set (Data, "yes", True);
         Set (Data, "no", False);
         Set_Empty_List (Data, "nothing");
         Set (Data, "item", "one", Within => Add_Item (Data, "list"));
         Set (Data, "item", "two", Within => Add_Item (Data, "list"));
         Set (Data, "item", "three", Within => Add_Item (Data, "list"));
         Author := Add_Object (Data, "author");
         Set (Data, "name", "Lovelace", Within => Author);

         Equal (Rendered ("Hello, {{name}}!"), "Hello, Ada!", "variable");
         Equal (Rendered ("{{ name }}"), "Ada", "blanks inside a tag");
         Equal (Rendered ("{{html}}"), "&lt;b&gt;&amp;&quot;&#39;&lt;/b&gt;", "escaped");
         Equal (Rendered ("{{{html}}}|{{&html}}"), "<b>&""'</b>|<b>&""'</b>", "unescaped");
         Equal (Rendered ("{{count}} {{missing}}."), "42 .", "number; absent is empty");
         Equal (Rendered ("{{#list}}[{{item}}]{{/list}}"), "[one][two][three]", "a list section");
         Equal (Rendered ("{{#list}}{{name}}{{/list}}"), "AdaAdaAda", "names fall through to outer scopes");
         Equal (Rendered ("{{#yes}}y{{/yes}}{{#no}}n{{/no}}{{^no}}!n{{/no}}"), "y!n", "flags");
         Equal (Rendered ("{{#nothing}}x{{/nothing}}{{^nothing}}empty{{/nothing}}"), "empty", "an empty list");
         Equal (Rendered ("{{^missing}}absent{{/missing}}"), "absent", "an inverted section on an absent name");
         Equal (Rendered ("{{#author}}{{name}}{{/author}} {{author.name}}"), "Lovelace Lovelace",
            "object section and dotted name");
         Equal (Rendered ("{{author.missing.deeper}}|{{name.x}}"), "|", "a dotted name through nothing");
         Equal (Rendered ("a{{! a comment }}b"), "ab", "comment");
         Equal (Rendered ("<ul>" & LF & "{{#list}}" & LF & "  <li>{{item}}</li>" & LF & "{{/list}}" & LF & "</ul>"),
            "<ul>" & LF & "  <li>one</li>" & LF & "  <li>two</li>" & LF & "  <li>three</li>" & LF & "</ul>",
            "standalone section lines leave no blank lines");
         Equal (Rendered ("  {{#yes}}  " & CR & LF & "x" & LF & "{{/yes}}"), "x" & LF, "standalone with CRLF");
         Equal (Rendered ("a {{#yes}}b{{/yes}} c"), "a b c", "inline sections keep their blanks");
         Equal (Rendered ("{{> nowhere}}x"), "x", "a partial without a library renders nothing");

         Equal (Rendered ("{{#list}}"), "<invalid>", "an unclosed section");
         Equal (Rendered ("{{#a}}{{/b}}"), "<invalid>", "a section closed under another name");
         Equal (Rendered ("{{/a}}"), "<invalid>", "closing what was never opened");
         Equal (Rendered ("{{name"), "<invalid>", "an unclosed tag");
         Equal (Rendered ("{{=<% %>=}}"), "<invalid>", "changing delimiters is not supported");
         Equal (Rendered ("{{}}"), "<invalid>", "an empty tag");
         Equal (Rendered ("a" & Char'Val (255)), "<invalid>", "source that is not UTF-8");
         declare
            Page  : Template;
            Valid : Boolean;
         begin
            Compile (Page, "ok {{#x}} no close", Valid);
            Check (not Valid and then Error_Position (Page) = 4, "error position");
            Free (Page);
         end;

         -- The same template over JSON.
         declare
            Document : aliased Json.Document (Node_Capacity => 256, Text_Capacity => 4096);
            Valid    : Boolean;
         begin
            Json.Parse (Document,
               ("{""name"":""Ada"",""list"":[{""item"":""one""},{""item"":2}],""tags"":[""a"",""<b>""],"
               & """author"":{""name"":""Lovelace""},""yes"":true,""no"":null,""none"":[]}"), Valid);
            Check (Valid, "parse the JSON data");
            declare
               FROM_JSON : constant Data_Source := Source (Document);
            begin
               Equal (Rendered ("{{name}}:{{#list}}[{{item}}]{{/list}}", FROM_JSON), "Ada:[one][2]", "JSON list");
               Equal (Rendered ("{{#tags}}({{.}}){{/tags}}", FROM_JSON), "(a)(&lt;b&gt;)", "JSON scalars as {{.}}");
               Equal (Rendered ("{{author.name}}{{#yes}}!{{/yes}}{{^no}}?{{/no}}{{^none}}0{{/none}}", FROM_JSON),
                  "Lovelace!?0", "JSON objects, true, null, empty arrays");
            end;
         end;

         -- A library loaded from files, with partials.
         declare
            Pages          : Library;
            Loaded, Failed : Natural;
            Into           : Buffer;
            Found          : Boolean;
            Items          : Binding_Set;
         begin
            Load_Directory (Pages, "templates", Loaded, Failed);
            Check (Loaded = 2 and then Failed = 1, "load a directory");
            Check (Contains (Pages, "page") and then not Contains (Pages, "broken"), "named by file");
            Set (Items, "title", "T");
            Set (Items, "name", "x", Within => Add_Item (Items, "items"));
            Set (Items, "name", "y", Within => Add_Item (Items, "items"));
            Render (Pages, "page", Source (Items), Into, Found);
            Check (Found, "render by name");
            Equal (Content (Into), "<h1>T</h1>" & LF & "<li>x</li>" & LF & "<li>y</li>" & LF, "partials");
            Clear (Into);
            Render (Pages, "absent", Source (Items), Into, Found);
            Check (not Found and then Into.Length = 0, "an absent template");

            declare
               Valid : Boolean;
            begin
               Add (Pages, "loop", "{{> loop}}x", Valid);
               Render (Pages, "loop", Source (Items), Into, Found);
               Check (Valid and then Found and then Into.Length = MAX_PARTIAL_DEPTH + 1,
                  "a partial that includes itself stops at the depth limit");
            end;
            Free (Into);
            Free (Items);
            Free (Pages);
         end;

         -- Reload: an edited file shows at once, a broken one leaves the version loaded first.
         declare
            FOLDER         : constant Str := "obj/reload";
            Pages          : Library;
            Loaded, Failed : Natural;
            Valid          : Boolean;

            procedure Put (Name, Text : Str) is
               File : File_Handle := Create_File (Compose (FOLDER, Name));
               begin
                  Write_File (File, Text);
                  Close_File (File);
               end;

            function Page return Str is
               Into  : Buffer;
               Found : Boolean;
               begin
                  Render (Pages, "page", Source (Data), Into, Found);
                  return Result : constant Str := (if Found then Content (Into) else "<absent>") do
                     Free (Into);
                  end return;
               end;
         begin
            Create_Path (FOLDER);
            Put ("page.mustache", "one {{> part}} {{> added}}");
            Put ("part.mustache", "p1");
            Load_Directory (Pages, FOLDER, Loaded, Failed, Reload => True);
            Add (Pages, "added", "+", Valid);
            Check (Loaded = 2 and then Failed = 0 and then Valid, "reload: load");
            Equal (Page, "one p1 +", "reload: as loaded, with an added partial");
            Put ("page.mustache", "two {{> part}}");
            Put ("part.mustache", "p2");
            Equal (Page, "two p2", "reload: an edited page and partial");
            Put ("part.mustache", "{{#broken}}");
            Equal (Page, "two p1", "reload: a broken partial keeps its first version");
            Free (Pages);
         end;

         Free (Data);
         Finish ("templates");
      end;
