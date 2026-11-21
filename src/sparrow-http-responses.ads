with Sparrow.Buffers; use Sparrow.Buffers;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Times;

package Sparrow.Http.Responses is

  type Response_Mode    is (Whole, Stream, Upgrade);
  type Same_Site_Policy is (Strict, Lax, None);

  type Response is record
      Status    : Status_Code   := OK;
      Headers   : Buffer;
      Content   : aliased Buffer;
      Close     : Boolean       := False;
      Mode      : Response_Mode := Whole;
      Heartbeat : Boolean       := False;
      Endpoint  : Natural       := 0;
    end record;

  function Valid (This : Response) return Boolean is (Valid (This.Headers) and then Valid (This.Content));

  -------------
  -- Headers --
  -------------

  procedure Set_Header       (This : in out Response; Name, Value : Str);
  procedure Set_Content_Type (This : in out Response; Media_Type : Str);
  procedure Remove_Header    (This : in out Response; Name : Str);
  function  Header           (This : Response; Name : Str) return Str;

  procedure Set_Cookie (This      : in out Response;
                        Name      : Str;
                        Value     : Str;
                        Max_Age   : Integer          := 0;
                        Path      : Str              := "/";
                        Http_Only : Boolean          := True;
                        Secure    : Boolean          := True;
                        Same_Site : Same_Site_Policy := Lax);

  ------------
  -- Bodies --
  ------------

  procedure Send          (This : in out Response; Status : Status_Code; Text : Str_UTF8;
                           Media_Type : Str := TEXT_PLAIN);
  procedure Send_Bytes    (This : in out Response; Status : Status_Code; Content : Str; Media_Type : Str);
  procedure Begin_Content (This : in out Response; Status : Status_Code; Media_Type : Str);
  procedure Begin_Stream  (This : in out Response; Media_Type : Str; Status : Status_Code := OK);
  procedure Fail          (This : in out Response; Status : Status_Code);
  procedure Redirect      (This : in out Response; Location : Str; Status : Status_Code := SEE_OTHER);
  procedure Clear         (This : in out Response);
  procedure Free          (This : in out Response);

  procedure Write_Head (This : Response; Into : in out Buffer; Now : Sparrow.Times.Unix_Seconds; Keep_Alive : Boolean);

end;
