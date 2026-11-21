--  Template data set by hand: names bound to text, flags, and lists of items that hold bindings of their own.
--
--     Set (Page, "title", "Articles");
--     Set (Page, "signed_in", True);
--     for Each of Articles loop
--        Row := Add_Item (Page, "articles");
--        Set (Page, "title", Each.Title, Within => Row);
--     end loop;
--
--  Meant for a page's worth of values: lookups scan the bindings. Declare one in the handler (it frees itself
--  when it goes out of scope), or keep one per worker and Clear it for each response.
with Sparrow.Strings; use Sparrow.Strings;
with Ada.Finalization;

package Sparrow.Templates.Bindings is

   type Binding_Set is limited private;

   Top_Scope : constant Scope := 0;

   --  Bind Name inside Within, replacing what it was bound to.
   procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Str_UTF8; Within : Scope := Top_Scope);
   procedure Set
     (This : in out Binding_Set; Name : Str_UTF8; Value : Long; Within : Scope := Top_Scope);
   procedure Set (This : in out Binding_Set; Name : Str_UTF8; Value : Boolean; Within : Scope := Top_Scope);

   --  Append an item to the list Name inside Within (making the list on first use); the result is the item's
   --  scope, to Set its values in.
   function Add_Item (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := Top_Scope) return Scope;

   --  Bind Name to an empty list, so a section over it renders nothing and its inverted section renders.
   procedure Set_Empty_List (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := Top_Scope);

   --  Bind Name to an object; the result is its scope.
   function Add_Object (This : in out Binding_Set; Name : Str_UTF8; Within : Scope := Top_Scope) return Scope;

   --  Forget every binding, keeping the storage.
   procedure Clear (This : in out Binding_Set);

   --  Release the storage (done anyway when it goes out of scope).
   procedure Free (This : in out Binding_Set);

   --  Database rows as a template list: every row an item, every column a name in it. A list page then sets no
   --  values by hand:
   --
   --
   --  The formals match Sparrow.Sqlite.Statement as they are, and Sparrow.Postgres.Queries.Result_Reader; any
   --  other source of rows works the same way. Values become text; a NULL becomes false, so a flag column reads
   --  as a section when written nullif(flag, 0) (SQLite) or nullif(flag, false) (Postgres). Rows are copied, so
   --  the statement can be reset or finalized before rendering. Name is bound to an empty list when there are
   --  no rows.
   generic
      type Rows (<>) is limited private;
      with function Next_Row (From : in out Rows) return Boolean is <>;
      with function Column_Count (From : Rows) return Natural is <>;
      with function Column_Name (From : Rows; Column : Positive) return Str is <>;
      with function Is_Null (From : Rows; Column : Positive) return Boolean is <>;
      with function Text (From : Rows; Column : Positive) return Str_UTF8 is <>;
   procedure Add_Rows (This : in out Binding_Set; Name : Str_UTF8; From : in out Rows; Within : Scope := Top_Scope);

   --  The values to render; This must outlive it.
   function Source (This : Binding_Set) return Data_Source;

private

   type Binding_Kind is (Text_Binding, Flag_Binding, Item_Binding, Object_Binding, Empty_List_Binding);

   --  One name in one scope. A list is its Item_Bindings, in order; each item's Child is the item's scope.
   type Binding is record
      Owner : Scope := Top_Scope;
      Name  : Ptr_Str;
      Kind  : Binding_Kind := Text_Binding;
      Text  : Ptr_Str;
      Flag  : Boolean := False;
      Child : Scope := Top_Scope;
   end record;

   type Binding_List is array (Positive range <>) of Binding;
   type Binding_List_Access is access Binding_List;


   type Binding_Set is new Ada.Finalization.Limited_Controlled with record
      Items       : Binding_List_Access;
      Total       : Natural := 0;
      Scope_Total : Scope := Top_Scope;   --  the last scope handed out
   end record;

   procedure Finalize (This : in out Binding_Set);   --  Free

end Sparrow.Templates.Bindings;
