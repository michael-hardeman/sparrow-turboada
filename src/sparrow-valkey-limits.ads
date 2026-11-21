with Sparrow.Stores;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Valkey.Limits is

  function Buckets (Url         : Str;
                    Name        : Str;
                    Prefix      : Str      := "sparrow:";
                    Connections : Positive := 4;
                    Trust_File  : Str      := "") return Stores.Bucket_Store_Access;

end;
