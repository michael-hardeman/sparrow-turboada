--  Template data read from a parsed JSON document: objects are scopes, arrays are lists, strings and numbers
--  are scalars. A scope is a node of the document. The document must outlive the Data_Source made from it.
with Sparrow.Json;

with Sparrow.Strings; use Sparrow.Strings;
package Sparrow.Templates.Json_Data is

   --  Start: the node rendering starts in.
   function Source (Document : Json.Document; Start : Json.Node_Index := Json.Root) return Data_Source;

end Sparrow.Templates.Json_Data;
