with Sparrow;         use Sparrow;
with Sparrow.Http;    use Sparrow.Http;
with Sparrow.Strings; use Sparrow.Strings;

package Arena is

  MAX_PLAYERS : constant := 64;
  BOT_COUNT   : constant := 12;

  type    Blob_Id   is range 1..MAX_PLAYERS + BOT_COUNT;
  subtype Player_Id is Blob_Id range 1..MAX_PLAYERS;

  procedure Join    (Name : Str_UTF8; Socket : Connection_Id; Joined : in out Boolean);
  procedure Steer   (Socket : Connection_Id; X, Y : Long_Float);
  procedure Respawn (Socket : Connection_Id);
  procedure Leave   (Socket : Connection_Id);
  procedure Start;
  procedure Stop;

end;
