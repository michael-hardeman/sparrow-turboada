with Checks;       use Checks;
with Sparrow;      use Sparrow;
with Sparrow.Json; use Sparrow.Json;

procedure Json_Tests is
   Tree  : Document (Node_Capacity => 64, Text_Capacity => 1024);
   Small : Document (Node_Capacity => 2, Text_Capacity => 4);
   Valid : Boolean;

   procedure Accepts (Source : Str; Name : Str) is
      begin
         Parse (Tree, Source, Valid);
         Check (Valid, Str'("accepts ") & Name);
      end;

   procedure Refuses (Source : Str; Name : Str) is
      begin
         Parse (Tree, Source, Valid);
         Check (not Valid, Str'("refuses ") & Name);
      end;
      begin
         Parse (Tree, Str'("{""name"": ""Ada " & E_ACUTE & G_CLEF & "\n"", ""n"": [1, -2.5e3, true, null], ""o"": {}}"), Valid);
         Check (Valid, "parse object");
         Check (Kind_Of (Tree, ROOT) = Object_Kind, "root kind");
         Equal (Str (Value (Tree, Member (Tree, ROOT, "name"))), Str'("Ada " & E_ACUTE & G_CLEF & LF),
                "string with escapes");
         declare
            LIST  : constant Node_Count := Member (Tree, ROOT, "n");
            Item  : Node_Count := First_Child (Tree, LIST);
            Whole : Long;
            Real  : Long_Float;
         begin
            Check (Kind_Of (Tree, LIST) = Array_Kind and then Child_Count (Tree, LIST) = 4, "array");
            Get_Integer (Tree, Item, Whole, Valid);
            Check (Valid and then Whole = 1, "integer");
            Item := Next_Sibling (Tree, Item);
            Get_Integer (Tree, Item, Whole, Valid);
            Check (not Valid, "a fraction is not an integer");
            Get_Float (Tree, Item, Real, Valid);
            Check (Valid and then Real = -2500.0, "float");
            Item := Next_Sibling (Tree, Item);
            Check (Boolean_Value (Tree, Item), "true");
            Item := Next_Sibling (Tree, Item);
            Check (Kind_Of (Tree, Item) = Null_Kind and then Next_Sibling (Tree, Item) = NO_NODE, "null, then the end");
         end;
         Equal (Str (Name (Tree, Member (Tree, ROOT, "o"))), "o", "member name");
         Check (Member (Tree, ROOT, "missing") = NO_NODE and then Value (Tree, NO_NODE) = "", "absent reads as nothing");

         Accepts ("0", "zero");
         Accepts (" [ ] ", "blanks");
         Accepts ("-0.5E+10", "exponent");
         Refuses ("", "empty");
         Refuses ("01", "leading zero");
         Refuses ("1.", "bare point");
         Refuses (".5", "no integer part");
         Refuses ("1.2.3", "two points");
         Refuses ("1e", "bare exponent");
         Refuses ("-", "bare minus");
         Refuses ("[1,]", "trailing comma");
         Refuses ("{""a"":1,}", "trailing comma in object");
         Refuses ("{a:1}", "bare key");
         Refuses ("[1] 2", "trailing value");
         Refuses ("""abc", "unclosed string");
         Refuses (Str'("""") & HT & """", "raw control character");
         Refuses ("""\ud834""", "lone surrogate");
         Refuses ("""\u0000""", "NUL by default");
         Refuses (Str'("""") & Char'Val (16#FF#) & """", "invalid UTF-8");
         Refuses ("nul", "cut literal");
         Refuses (Str'(1..70 => '[') & (1..70 => ']'), "too deep");
         Parse (Tree, """\u0000""", Valid, (Allow_Nul => True));
         Check (Valid and then Value (Tree, ROOT) = (1 => NUL), "NUL when allowed");
         Parse (Small, "[1,2,3]", Valid);
         Check (not Valid, "too many nodes for the document");
         Parse (Small, """abcdef""", Valid);
         Check (not Valid, "too much text for the document");

         -- writer
         declare
            Page : aliased Buffer;
            Json : Builder (Page'Access);
         begin
            Begin_Object (Json);
            Member (Json, "id", 42);
            Key (Json, "tags");
            Begin_Array (Json);
            Value (Json, "ada");
            Value (Json, Str_UTF8'("q""\" & LF & SOH));
            End_Array (Json);
            Member (Json, "ok", True);
            Key (Json, "x");
            Null_Value (Json);
            Key (Json, "f");
            Begin_Array (Json);
            -- TODO: BUG-32: real literals are not rounded to the nearest double, so the numbers are read with 'Value.
            Value (Json, Long_Float'Value ("0.1"));
            Value (Json, Long_Float'Value ("-2.0"));
            Value (Json, Long_Float'Value ("1.5E300"));
            Value (Json, Long_Float'Value ("1.0E-7"));
            Value (Json, Long_Float'Value ("123456.789"));
            End_Array (Json);
            Key (Json, "raw");
            Raw_Value (Json, "{}");
            End_Object (Json);
            Equal (Content (Page),
               Str'("{""id"":42,""tags"":[""ada"",""q\""\\\n\u0001""],""ok"":true,""x"":null,")
               & """f"":[0.1,-2,1.5e300,1e-7,123456.789],""raw"":{}}", "writer output");
            Check (Well_Formed (Json) and then Complete (Json), "writer well formed");
            Parse (Tree, Content (Page), Valid);
            Check (Valid, "writer output parses");

            Value (Json, "extra");
            Check (not Well_Formed (Json), "a second top-level value is refused");
            Free (Page);
         end;
         declare
            Page : aliased Buffer;
            Json : Builder (Page'Access);
         begin
            Begin_Object (Json);
            Value (Json, "no key");
            Check (not Well_Formed (Json), "a value without a key is refused");
            Free (Page);
         end;
         declare
            Page : aliased Buffer;
            Json : Builder (Page'Access);
         begin
            Begin_Array (Json);
            End_Object (Json);
            Check (not Well_Formed (Json), "a mismatched end is refused");
            Free (Page);
         end;

         -- paths and rules
         Parse (Tree, Str'("{""title"": ""Ada"", ""page"": {""count"": 3, ""ratio"": 0.5, ""last"": true},")
                 & " ""items"": [{""id"": 7}, {""id"": 8}], ""a.b"": 1, ""none"": null}", Valid);
         Check (Valid, "parse for paths");
         Equal (Str (Text (Tree, "title")), "Ada", "text by path");
         Equal (Str (Text (Tree, "page.count", Default => "?")), "?", "text of a number: the default");
         Check (Integer_Value (Tree, "page.count") = 3 and then Integer_Value (Tree, "page.ratio", Default => -1) = -1,
            "integer by path");
         Check (Float_Value (Tree, "page.ratio") = 0.5 and then Float_Value (Tree, "page.count") = 3.0, "float by path");
         Check (Boolean_Value (Tree, "page.last") and then Boolean_Value (Tree, "title", Default => True), "boolean by path");
         Check (Integer_Value (Tree, "items.1.id") = 8 and then not Has (Tree, "items.2.id") and then not Has (Tree, "items.x"),
            "array positions in paths");
         Check (Length (Tree, "items") = 2 and then Length (Tree) = 5 and then Length (Tree, "title") = 0, "length by path");
         Check (not Has (Tree, "a.b") and then Member (Tree, ROOT, "a.b") /= NO_NODE, "a dotted name needs Member");
         Check (not Has (Tree, "page.") and then not Has (Tree, ".page") and then not Has (Tree, "page..count"),
            "empty path steps find nothing");
         Check (Find (Tree, "") = ROOT and then Find (Tree, "count", From => Find (Tree, "page")) = Find (Tree, "page.count"),
            "paths from a node");
         Check (Integer_Value (Tree, "id", From => Element (Tree, Find (Tree, "items"), 0)) = 7, "element by position");

         Equal (Str (Problem (Tree, (Required ("title", Text_Shape, Shortest => 1, Longest => 200),
                             Required ("page.count", Integer_Shape),
                             Optional ("missing", Array_Shape),
                             Optional ("none", Text_Shape)))), "", "rules that hold");
         Equal (Str (Problem (Tree, (1 => Required ("note", Text_Shape)))), "note: required", "a missing value");
         Equal (Str (Problem (Tree, (1 => Required ("none", Text_Shape)))), "none: required", "null counts as missing");
         Equal (Str (Problem (Tree, (1 => Required ("page.ratio", Integer_Shape)))), "page.ratio: must be an integer",
            "a value of the wrong shape");
         Equal (Str (Problem (Tree, (1 => Required ("title", Text_Shape, Shortest => 5, Longest => 10)))),
            "title: must have 5 to 10 bytes", "text too short");
         Equal (Str (Problem (Tree, (1 => Optional ("items", Array_Shape, Longest => 1)))),
            "items: must have at most 1 element", "too many elements");
         Parse (Tree, "[1]", Valid);
         Equal (Str (Problem (Tree, (1 => Optional ("x", Any_Shape)))), "the body must be a JSON object", "not an object");

         -- validity, iteration, integer bounds
         Parse (Tree, Str'("{""items"": [{""n"": 1}, {""n"": 2}, {""n"": 3}], ""labels"": {""a"": ""x"", ""b"": ""y""},")
                 & " ""count"": 7}", Valid);
         Check (Valid and then Is_Valid (Tree), "a parsed document is valid");
         declare
            Total : Long := 0;
            Names : Str_Unbound;
            Seen  : Natural := 0;
         begin
            for Item in Elements (Tree, "items") loop
               Total := Total + Integer_Value (Tree, "n", From => Item);
            end loop;
            for Field in Members (Tree, "labels") loop
               Append (Names, Str (Name (Tree, Field)) & "=" & Str (Value (Tree, Field)) & ";");
            end loop;
            for Item in Elements (Tree, "labels") loop   -- not an array: nothing
               Seen := Seen + 1;
            end loop;
            for Item in Elements (Tree, "missing") loop
               Seen := Seen + 1;
            end loop;
            Check (Total = 6, "elements of an array");
            Equal (To_Str (Names), "a=x;b=y;", "members of an object");
            Check (Seen = 0, "no elements in an object or a missing value");
         end;
         Equal (Str (Problem (Tree, (1 => Required ("count", Integer_Shape, Least => 1, Most => 5)))),
            "count: must be from 1 to 5", "an integer out of range");
         Equal (Str (Problem (Tree, (1 => Required ("count", Integer_Shape, Most => 5)))), "count: must be at most 5",
            "an integer above its most");
         Equal (Str (Problem (Tree, (1 => Required ("count", Integer_Shape, Least => 8)))), "count: must be at least 8",
            "an integer below its least");
         Equal (Str (Problem (Tree, (1 => Required ("count", Integer_Shape, Least => 7, Most => 7)))), "",
            "an integer in range");
         Parse (Tree, "{""broken"": ", Valid);
         Check (not Valid and then not Is_Valid (Tree), "a failed parse leaves the document invalid");

         -- the bound writer
         declare
            Into : aliased Buffer;
            Json : Builder (Into'Access);
         begin
            Begin_Object (Json);
            Member (Json, "id", 42);
            Member (Json, "ratio", 0.5);
            Member (Json, "ok", True);
            Null_Member (Json, "none");
            Key (Json, "tags");
            Begin_Array (Json);
            Value (Json, "a");
            Value (Json, Long'(2));
            End_Array (Json);
            End_Object (Json);
            Check (Complete (Json) and then Well_Formed (Json), "a builder writes a whole value");
            Equal (Content (Into), "{""id"":42,""ratio"":0.5,""ok"":true,""none"":null,""tags"":[""a"",2]}",
               "a builder's output");
            End_Object (Json);
            Check (not Well_Formed (Json), "a builder misused is no longer well formed");
            Free (Into);
         end;

         Finish ("json");
      end;
