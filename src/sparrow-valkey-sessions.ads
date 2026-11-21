with Sparrow.Stores;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Valkey.Sessions is

  function Table (Url         : Str;
                  Prefix      : Str      := "sparrow:";
                  Connections : Positive := 8;
                  Trust_File  : Str      := "") return Stores.Session_Table_Access;

end;
