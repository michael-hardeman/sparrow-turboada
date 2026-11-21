with Sparrow.Json;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Templates.Json_Data is

  function Source (Document : Json.Document; Start : Json.Node_Index := Json.ROOT) return Data_Source;

end;
