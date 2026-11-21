with Unchecked_Conversion;
with System;
with Sparrow.OS;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Metrics;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Http.Limits is

   use type Stores.Bucket_Store_Access;

   type Ptr_Bucket_Shards is access all Bucket_Shards;
   function To_Shards is new Unchecked_Conversion (System.Address, Ptr_Bucket_Shards);

   Refused : constant Metrics.Counter :=
     Metrics.New_Counter ("sparrow_http_rate_limited_total", "Requests answered 429 by a rate limit");

   protected body Shard is

      procedure Take
        (Key         : Str;
         Rate        : Long_Float;
         Burst       : Positive;
         Max_Keys    : Natural;
         Allowed     : in out Boolean;
         Retry_After : in out Natural)
      is
         use Bucket_Maps;
         Now      : constant Duration := OS.Monotonic;
         Full     : constant Long_Float := Long_Float (Burst);
         Position : constant Cursor := Buckets.Find (Key);
         Current  : Bucket;

         --  The bucket's tokens now.
         function Refilled (Item : Bucket) return Long_Float is
           (Long_Float'Min (Full, Item.Tokens + Rate * Long_Float (Now - Item.Updated)));

         --  Forget the buckets that have filled up; when none has, the one left alone longest.
         procedure Make_Room is
            Next   : Cursor := Buckets.First;
            Oldest : Cursor := No_Element;
            Here   : Cursor;
         begin
            while Has_Element (Next) loop
               Here := Next;
               Next := Bucket_Maps.Next (Next);
               if Refilled (Element (Here)) >= Full then
                  Buckets.Delete (Here);
               elsif Oldest = No_Element or else Element (Here).Updated < Element (Oldest).Updated then
                  Oldest := Here;
               end if;
            end loop;
            if Natural (Buckets.Length) >= Max_Keys and then Oldest /= No_Element then
               Buckets.Delete (Oldest);
            end if;
         end Make_Room;
      begin
         if Position = No_Element then
            if Natural (Buckets.Length) >= Max_Keys then
               Make_Room;
            end if;
            Current := (Tokens => Full, Updated => Now);
         else
            Current := (Tokens => Refilled (Element (Position)), Updated => Now);
         end if;

         Allowed := Current.Tokens >= 1.0;
         if Allowed then
            Current.Tokens := Current.Tokens - 1.0;
            Retry_After    := 0;
         else
            Retry_After := Natural'Max (1, Natural (Ceiling ((1.0 - Current.Tokens) / Rate)));
         end if;

         if Position = No_Element then
            Buckets.Insert (Key, Current);
         else
            Buckets.Replace_Element (Position, Current);
         end if;
      end Take;

   end Shard;

   function Client_Key (Request : Http_Request) return Str is (Requests.Client_Address (Request));

   procedure Take_From_Shards
     (Context     : System.Address;
      Key         : Str;
      Rate        : Long_Float;
      Burst       : Positive;
      Allowed     : in out Boolean;
      Retry_After : in out Natural)
   is
      use type Ada.Containers.Hash_Type;
      This : Bucket_Shards renames To_Shards (Context).all;
   begin
      This.Shards (Natural (Hash (Key) mod Shard_Count)).Take
        (Key, Rate, Burst, (This.Max_Keys + Shard_Count - 1) / Shard_Count, Allowed, Retry_After);
   end Take_From_Shards;

   function Memory_Buckets (Max_Keys : Positive) return Bucket_Store_Access is
      Shards : constant Ptr_Bucket_Shards := new Bucket_Shards (Max_Keys);
   begin
      return new Bucket_Store'(Context => Shards.all'Address, On_Take => Take_From_Shards'Access);
   end Memory_Buckets;

   function Per_Key
     (Rate     : Long_Float;
      Burst    : Positive;
      Key      : not null Key_Function;
      Max_Keys : Positive := 100_000;
      Store    : Bucket_Store_Access := null) return Limit
   is
     ((Rate  => Rate,
       Burst => Burst,
       Key   => Key,
       Store => (if Store = null then Memory_Buckets (Max_Keys) else Store)));

   function Per_Client
     (Rate     : Long_Float;
      Burst    : Positive;
      Max_Keys : Positive := 100_000;
      Store    : Bucket_Store_Access := null) return Limit
   is
     (Per_Key (Rate, Burst, Client_Key'Access, Max_Keys, Store));

   procedure Take (This : Limit; Key : Str; Allowed : in out Boolean; Retry_After : in out Natural) is
   begin
      if This.Store = null then
         raise Program_Error with "a limit made without Per_Key or Per_Client";
      end if;
      Stores.Take (This.Store.all, Key, This.Rate, This.Burst, Allowed, Retry_After);
   end Take;

   procedure Check (This : Limit; Request : Http_Request; Response : in out Http_Response; Allowed : in out Boolean)
   is
      Key         : constant Str := This.Key (Request);
      Retry_After : Natural;
   begin
      if Key = "" then
         Allowed := True;
         return;
      end if;
      Take (This, Key, Allowed, Retry_After);
      if not Allowed then
         Metrics.Add (Refused);
         Responses.Set_Header (Response, "Retry-After", Image (Retry_After));
         Responses.Send (Response, Too_Many_Requests, "too many requests: try again later");
      end if;
   end Check;

   procedure Answer (This : Limited_Route; Request : Http_Request; Response : in out Http_Response) is
      Allowed : Boolean;
   begin
      Check (This.Rule, Request, Response, Allowed);
      if Allowed then
         Handle (This.Action, Request, Response);
      end if;
   end Answer;

   package Limited_Routes is new Object_Routes (Limited_Route, Answer);

   function Wrap (This : Limit; Action : Route_Handler) return Route_Handler is
     (Limited_Routes.Route ((Rule => This, Action => Action)));

   function Wrap (This : Limit; Action : not null Handler) return Route_Handler is
     (Wrap (This, Route_Handler'(Action => Action, others => <>)));

end Sparrow.Http.Limits;
