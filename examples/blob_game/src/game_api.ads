with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Websockets;
with Sparrow.Strings;      use Sparrow.Strings;
with System;

package Game_Api is

  function Players return Sparrow.Http.Websockets.Endpoint_Access;

end;
