with Unchecked_Conversion;
with System;
with Sparrow.OS;
with Sparrow.Valkey.Pools;
with Sparrow.Logs;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Valkey.Limits is

   --  KEYS[1]: the bucket; ARGV: rate (tokens a second), burst. Returns {allowed (0 or 1), seconds to wait}.
   Take_Script : constant Str :=
     "local rate = tonumber(ARGV[1]) local burst = tonumber(ARGV[2]) "
     & "local time = redis.call('TIME') local now = tonumber(time[1]) + tonumber(time[2]) / 1000000 "
     & "local saved = redis.call('HMGET', KEYS[1], 'tokens', 'updated') "
     & "local tokens = tonumber(saved[1]) "
     & "if tokens == nil then tokens = burst "
     & "else tokens = math.min(burst, tokens + rate * math.max(0, now - tonumber(saved[2]))) end "
     & "local allowed = 0 local wait = 0 "
     & "if tokens >= 1 then tokens = tokens - 1 allowed = 1 "
     & "else wait = math.max(1, math.ceil((1 - tokens) / rate)) end "
     & "redis.call('HSET', KEYS[1], 'tokens', tostring(tokens), 'updated', tostring(now)) "
     & "redis.call('PEXPIRE', KEYS[1], math.ceil((burst - tokens) / rate * 1000) + 1000) "
     & "return {allowed, wait}";

   --  When the last warning about an unreachable server was logged: one every ten seconds is enough.
   protected Warnings is
      procedure Due (Now : Duration; Log : in out Boolean; Skipped : in out Natural);
   private
      Warned : Boolean := False;
      Last   : Duration := 0.0;   --  OS.Monotonic
      Quiet  : Natural := 0;
   end Warnings;

   protected body Warnings is
      procedure Due (Now : Duration; Log : in out Boolean; Skipped : in out Natural) is
      begin
         Log := not Warned or else Now - Last >= 10.0;
         if Log then
            Warned  := True;
            Last    := Now;
            Skipped := Quiet;
            Quiet   := 0;
         else
            Skipped := 0;
            Quiet   := Quiet + 1;
         end if;
      end Due;
   end Warnings;

   type Valkey_Buckets is record
      Links  : Pools.Pool_Access;
      Prefix : Str_Unbound;   --  "<prefix>limit:<name>:"
   end record;
   type Ptr_Valkey_Buckets is access Valkey_Buckets;
   function To_Buckets is new Unchecked_Conversion (System.Address, Ptr_Valkey_Buckets);

   procedure Take
     (Context     : System.Address;
      Key         : Str;
      Rate        : Long_Float;
      Burst       : Positive;
      Allowed     : in out Boolean;
      Retry_After : in out Natural);

   function Buckets
     (Url         : Str;
      Name        : Str;
      Prefix      : Str := "sparrow:";
      Connections : Positive := 4;
      Trust_File  : Str := "") return Stores.Bucket_Store_Access
   is
      State : constant Ptr_Valkey_Buckets :=
        new Valkey_Buckets'(Links  => Pools.New_Pool (Server_At (Url, Trust_File => Trust_File), Connections),
                            Prefix => To_Str_Unbound (Prefix & "limit:" & Name & ":"));
   begin
      return new Stores.Bucket_Store'(Context => State.all'Address, On_Take => Take'Access);
   end Buckets;

   procedure Take
     (Context     : System.Address;
      Key         : Str;
      Rate        : Long_Float;
      Burst       : Positive;
      Allowed     : in out Boolean;
      Retry_After : in out Natural)
   is
      This           : Valkey_Buckets renames To_Buckets (Context).all;
      Result_Allowed : Boolean := True;
      Result_Wait    : Natural := 0;

      procedure Action (Link : in out Connection) is
         Answer : Reply;
      begin
         Start (Link, "EVAL"); Add (Link, Take_Script); Add (Link, 1);
         Add (Link, To_Str (This.Prefix) & Key);
         Add (Link, To_Str (Long_Float'Image (Rate))); Add (Link, Long (Burst));
         Read_Reply (Link, Answer);
         if Kind (Answer) = Error then
            raise Command_Error with To_String (Text (Link, Answer));
         elsif Kind (Answer) /= List or else Count (Answer) /= 2
           or else Kind (Item (Link, Answer, 1)) /= Number or else Kind (Item (Link, Answer, 2)) /= Number
         then
            raise Command_Error with "an unexpected reply to the rate limit script";
         end if;
         Result_Allowed := Number (Item (Link, Answer, 1)) = 1;
         Result_Wait    := Natural (Long'Min (Number (Item (Link, Answer, 2)), 86_400 * 365));
      end Action;
   begin
      begin
         Pools.With_Connection (This.Links, Action'Access);
      exception
         when Problem : Connection_Error | Command_Error =>
            declare
               Log     : Boolean;
               Skipped : Natural;
            begin
               Warnings.Due (OS.Monotonic, Log, Skipped);
               if Log then
                  Logs.Warning ("rate limit not checked, request let through: "
                                & To_Str (Exception_Message (Problem))
                                & (if Skipped > 0 then " (and " & Image (Long (Skipped)) & " more since the last warning)"
                                   else ""));
               end if;
            end;
            Result_Allowed := True;
            Result_Wait    := 0;
      end;
      Allowed     := Result_Allowed;
      Retry_After := Result_Wait;
   end Take;

end Sparrow.Valkey.Limits;
