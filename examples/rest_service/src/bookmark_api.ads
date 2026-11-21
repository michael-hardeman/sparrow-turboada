with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Strings;      use Sparrow.Strings;

package Bookmark_Api is

  procedure Set_Secret       (Secret : Str);
  function  Demo_Token       (Subject : Str_UTF8) return Str;
  procedure Open_Connection  (Worker : Worker_Id);
  procedure Close_Connection (Worker : Worker_Id);
  procedure List             (Request : Http_Request; Response : in out Http_Response);
  procedure Show             (Request : Http_Request; Response : in out Http_Response);
  procedure Create           (Request : Http_Request; Response : in out Http_Response);
  procedure Replace          (Request : Http_Request; Response : in out Http_Response);
  procedure Remove           (Request : Http_Request; Response : in out Http_Response);
  function  Database_Ready   (Request : Http_Request) return Boolean;

end;
