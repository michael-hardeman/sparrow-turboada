with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Strings;      use Sparrow.Strings;

package Forum_Pages is

  procedure Load_Views       (Directory : Str);
  function  Style_Folder     return Str;
  procedure Open_Connection  (Worker : Worker_Id);
  procedure Close_Connection (Worker : Worker_Id);
  procedure Home             (Request : Http_Request; Response : in out Http_Response);
  procedure Show_Board       (Request : Http_Request; Response : in out Http_Response);
  procedure Show_Thread      (Request : Http_Request; Response : in out Http_Response);
  procedure Members          (Request : Http_Request; Response : in out Http_Response);
  procedure New_Thread       (Request : Http_Request; Response : in out Http_Response);
  procedure Reply            (Request : Http_Request; Response : in out Http_Response);
  procedure Register_Form    (Request : Http_Request; Response : in out Http_Response);
  procedure Register         (Request : Http_Request; Response : in out Http_Response);
  procedure Login_Form       (Request : Http_Request; Response : in out Http_Response);
  procedure Login            (Request : Http_Request; Response : in out Http_Response);
  procedure Logout           (Request : Http_Request; Response : in out Http_Response);
  procedure Events           (Request : Http_Request; Response : in out Http_Response);

end;
