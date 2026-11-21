with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Requests is

  use type Parser.Parse_Outcome;

  ----------
  -- Text --
  ----------

  function Bytes (This : Request) return Str is (if Buffers.Valid (This.Bytes) then Buffers.Content (This.Bytes) else "");

  function Loaded (This : Request) return Boolean is
    (This.Head.Outcome = Parser.Complete and then Parser.Consistent (This.Head, Bytes (This)));

  function Decoded (Source : Str; Item : Span; Plus_Is_Space : Boolean) return Str is
    Into  : Str (1..Length (Item));
    Last  : Natural;
    Valid : Boolean;
    begin
      if Length (Item) = 0 or else not Within (Item, Source) then return ""; end if;
      Percent_Decode (Slice (Source, Item), Into, Last, Valid, Plus_Is_Space);
      return (if Valid then Str'(Into (1..Last)) else "");
    end;

  function Item_End (Source : Str; First : Integer; Separator : Char) return Natural is
    Last : Natural := First;
    begin
      while Last <= Source'Last and then Source (Last) /= Separator loop Last := Last + 1; end loop;
      return Last;
    end;

  function Checked (Value : Str; Default : Str_UTF8) return Str_UTF8 is (if Valid_Utf8 (Value) then To_UTF8 (Value) else Default);

  function Integer_Of (Value : Str; Default : Long) return Long is
    Result : Long;
    Valid  : Boolean;
    begin
      Parse_Decimal (Value, Result, Valid);
      return (if Valid then Result else Default);
    end;

  -----------
  -- Reads --
  -----------

  function Verb  (This : Request) return Method is (if Loaded (This) then This.Head.Verb else Other);
  function Path  (This : Request) return Str    is (if Loaded (This) then Slice (Bytes (This), This.Head.Path) else "");
  function Query (This : Request) return Str    is (if Loaded (This) then Slice (Bytes (This), This.Head.Query) else "");

  function Header (This : Request; Name : Str) return Str is
    (if Loaded (This) then Slice (Bytes (This), Parser.Header_Value (Bytes (This), This.Head, Name)) else "");

  function Has_Header (This : Request; Name : Str) return Boolean is
    (Loaded (This)
       and then (for some I in 1..This.Head.Header_Total =>
                   Equal_Ignoring_Case (Slice (Bytes (This), This.Head.Headers (I).Name), Name)));

  function Content (This : Request) return Str is
    (if Loaded (This) and then Buffers.Valid (This.Bytes) and then This.Bytes.Data /= null
          and then This.Head.Head_Length < This.Bytes.Length
     then Str'(This.Bytes.Data (This.Head.Head_Length + 1..This.Bytes.Length))
     else "");

  function Has_Content_Type (This : Request; Media_Type : Str) return Boolean is
    VALUE : constant Str := Header (This, "Content-Type");
    begin
      for I in VALUE'Range loop
        if VALUE (I) in ';' | ' ' | HT then return Equal_Ignoring_Case (VALUE (VALUE'First..I - 1), Media_Type); end if;
      end loop;
      return Equal_Ignoring_Case (VALUE, Media_Type);
    end;

  function Parameter (This : Request; Name : Str) return Str is
    begin
      for I in 1..This.Parameter_Total loop
        declare
          ITEM : constant Captured := This.Parameters (I);
        begin
          if ITEM.Name (1..ITEM.Name_Length) = Name then
            return Decoded (Bytes (This), ITEM.Value, Plus_Is_Space => False);
          end if;
        end;
      end loop;
      return "";
    end;

  function Query_Value (This : Request; Name : Str) return Str is
    (declare
       SOURCE : constant Str := Query (This);
     begin
       Decoded (SOURCE, Encoding.Query_Value (SOURCE, Name), Plus_Is_Space => True));

  function Form_Value (This : Request; Name : Str) return Str is
    (declare
       SOURCE : constant Str := Content (This);
     begin
       Decoded (SOURCE, Encoding.Query_Value (SOURCE, Name), Plus_Is_Space => True));

  function Names (Source : Str; Name : Str) return Boolean is
    First : Integer := Source'First;
    begin
      if Name'Length = 0 or else Source'Last = Integer'Last then return False; end if;
      while First <= Source'Last loop
        declare
          LAST   : constant Natural := Item_End (Source, First, '&');
          EQUALS : constant Natural := Item_End (Source (First..LAST - 1), First, '=');
        begin
          if Source (First..EQUALS - 1) = Name then return True; end if;
          exit when LAST > Source'Last;
          First := LAST + 1;
        end;
      end loop;
      return False;
    end;

  function Has_Query_Value (This : Request; Name : Str) return Boolean is (Names (Query (This), Name));

  function Cookie (This : Request; Name : Str) return Str is
    SOURCE : constant Str := Header (This, "Cookie");
    First  : Integer      := SOURCE'First;
    begin
      if Name'Length = 0 or else SOURCE'Last = Integer'Last then return ""; end if;
      while First <= SOURCE'Last loop
        while First <= SOURCE'Last and then SOURCE (First) = ' ' loop First := First + 1; end loop;
        exit when First > SOURCE'Last;
        declare
          LAST : constant Natural := Item_End (SOURCE, First, ';');
        begin
          if LAST - First > Name'Length
            and then SOURCE (First..First + Name'Length - 1) = Name
            and then SOURCE (First + Name'Length) = '='
          then
            declare
              VALUE : Str renames SOURCE (First + Name'Length + 1..LAST - 1);
            begin
              return (if VALUE'Length >= 2 and then VALUE (VALUE'First) = '"' and then VALUE (VALUE'Last) = '"'
                      then Str'(VALUE (VALUE'First + 1..VALUE'Last - 1))
                      else VALUE);
            end;
          end if;
          exit when LAST > SOURCE'Last;
          First := LAST + 1;
        end;
      end loop;
      return "";
    end;

  function Parameter_Text    (This : Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8 is
    (Checked (Parameter (This, Name), Default));
  function Query_Text        (This : Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8 is
    (Checked (Query_Value (This, Name), Default));
  function Form_Text         (This : Request; Name : Str; Default : Str_UTF8 := "") return Str_UTF8 is
    (Checked (Form_Value (This, Name), Default));
  function Integer_Parameter (This : Request; Name : Str; Default : Long := 0)      return Long is
    (Integer_Of (Parameter (This, Name), Default));
  function Integer_Query     (This : Request; Name : Str; Default : Long := 0)      return Long is
    (Integer_Of (Query_Value (This, Name), Default));

  ----------
  -- JSON --
  ----------

  function Json_Nodes (This : Request) return Json.Node_Index is
    Nodes : Long := 1;
    begin
      for Symbol of Content (This) loop
        if Symbol in ',' | '[' | '{' then Nodes := Nodes + 1; end if;
      end loop;
      return Json.Node_Index (Long'Min (Nodes, Long (Json.Node_Index'Last)));
    end;

  function Json_Text (This : Request) return Positive is (Positive'Max (1, Content (This)'Length));

  procedure Parse_Json (This    : Request;
                        Into    : in out Json.Document;
                        Options : Json.Parse_Options := Json.DEFAULT_OPTIONS) is
    SOURCE : constant Str := Content (This);
    Valid  : Boolean      := False;
    begin
      if SOURCE'Length > 0 and then SOURCE'Last < Positive'Last then Json.Parse (Into, SOURCE, Valid, Options); end if;
    end;

  ------------
  -- Server --
  ------------

  procedure Take (This : in out Request; Bytes : in out Buffer) is
    begin
      Free (This);
      This.Bytes := Bytes;
      Bytes      := (Data => null, Length => 0, Overflowed => False);
    end;

  procedure Load (This : in out Request; Bytes : in out Buffer; Valid : in out Boolean) is
    begin
      Take (This, Bytes);
      declare
        HEAD : constant Parser.Request_Head :=
          Parser.Parse_Head (Requests.Bytes (This), (Max_Head_Length     => Positive'Last / 2,
                                                     Max_Body_Length     => Natural'Last / 2,
                                                     Max_Streamed_Length => 0));
      begin
        Valid := HEAD.Outcome = Parser.Complete
                   and then HEAD.Head_Length <= This.Bytes.Length
                   and then (HEAD.Chunked
                               or else HEAD.Body_Length = Parser.Body_Size (This.Bytes.Length - HEAD.Head_Length));
        if Valid then This.Head := HEAD; end if;
      end;
    end;

  procedure Load_Head (This : in out Request; Bytes : in out Buffer; Valid : in out Boolean) is
    begin
      Take (This, Bytes);
      declare
        HEAD : constant Parser.Request_Head :=
          Parser.Parse_Head (Requests.Bytes (This), (Max_Head_Length     => Positive'Last / 2,
                                                     Max_Body_Length     => 0,
                                                     Max_Streamed_Length => Parser.Body_Size'Last));
      begin
        Valid := HEAD.Outcome = Parser.Complete and then HEAD.Head_Length = This.Bytes.Length;
        if Valid then
          This.Head     := HEAD;
          This.Streamed := True;
        end if;
      end;
    end;

  procedure Set_Client_Address (This : in out Request; Address : Str) is
    begin
      This.Client_Length              := Address'Length;
      This.Client (1..Address'Length) := Address;
    end;

  procedure Set_Streamed (This : in out Request) is
    begin
      This.Streamed := True;
    end;

  procedure Set_Context (This : in out Request; To : Call_Context) is
    begin
      This.Called := To;
    end;

  procedure Add_Parameter (This : in out Request; Name : Str; Value : Span) is
    begin
      if This.Parameter_Total < MAX_PARAMETERS and then Name'Length <= Parameter_Name'Length then
        This.Parameter_Total                                         := This.Parameter_Total + 1;
        This.Parameters (This.Parameter_Total)                       :=
          (Name => (others => ' '), Name_Length => Name'Length, Value => Value);
        This.Parameters (This.Parameter_Total).Name (1..Name'Length) := Name;
      end if;
    end;

  function Path_First (This : Request) return Positive is
    (if This.Head.Outcome = Parser.Complete then This.Head.Path.First else 1);

  procedure Free (This : in out Request) is
    begin
      Buffers.Free (This.Bytes);
      This.Head            := (Outcome => Parser.Incomplete);
      This.Parameter_Total := 0;
      This.Streamed        := False;
    end;

end;
