with Sparrow.Http.Responses;
with Sparrow.Http.Streams;
with Sparrow.Strings;        use Sparrow.Strings;

package Sparrow.Http.Event_Streams is

  procedure Begin_Events (Response : in out Responses.Response; Retry : Natural := 0);

  function  Event (Data : Str_UTF8; Name : Str := ""; Id : Str := "") return Str_UTF8;

  procedure Send (Target   : Connection_Id;         Data : Str_UTF8; Name : Str := ""; Id : Str := "");
  procedure Send (Audience : in out Streams.Group; Data : Str_UTF8; Name : Str := ""; Id : Str := "");

end;
