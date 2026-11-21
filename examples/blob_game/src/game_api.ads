--  The game's one connection: a WebSocket at /api/play?name=..., whose handlers only touch the Arena's
--  protected object, so they run on the reactors.
--
--     client -> server   "x y"        where the pointer is, in world units (about 20 times a second)
--                        "respawn"    back in after being eaten
--     server -> client   the player's view, 30 times a second (see Arena.Join)
with Sparrow; use Sparrow;
with Sparrow.Http; use Sparrow.Http;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Http.Websockets;
with System;

with Sparrow.Strings; use Sparrow.Strings;
package Game_Api is

   --  The endpoint for Websockets.Serve.
   function Players return Sparrow.Http.Websockets.Endpoint_Access;

end Game_Api;
