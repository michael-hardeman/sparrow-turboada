with System;
with Unchecked_Conversion;
with Sparrow.Http.Requests;
with Sparrow.Http.Responses;
with Sparrow.Metrics;
with Sparrow.OS;
with Sparrow.Strings;        use Sparrow.Strings;

package body Sparrow.Http.Limits is

  use type Stores.Bucket_Store_Access;

  type Ptr_Bucket_Shards is access all Bucket_Shards;

  function To_Shards is new Unchecked_Conversion (System.Address, Ptr_Bucket_Shards);

  RATE_LIMITED : constant Metrics.Counter :=
    Metrics.New_Counter ("sparrow_http_rate_limited_total", "Requests answered 429 by a rate limit");

  -----------
  -- Shard --
  -----------

  protected body Shard is

    procedure Take (Key         : Str;
                    Rate        : Long_Float;
                    Burst       : Positive;
                    Max_Keys    : Natural;
                    Allowed     : in out Boolean;
                    Retry_After : in out Natural) is
      use Bucket_Maps;
      NOW      : constant Duration   := OS.Monotonic;
      FULL     : constant Long_Float := Long_Float (Burst);
      POSITION : constant Cursor     := Buckets.Find (Key);

      function Refilled (Item : Bucket) return Long_Float is
        (Long_Float'Min (FULL, Item.Tokens + Rate * Long_Float (NOW - Item.Updated)));

      procedure Make_Room is
        Next   : Cursor := Buckets.First;
        Oldest : Cursor := No_Element;
        Here   : Cursor;
        begin
          while Has_Element (Next) loop
            Here := Next;
            Next := Bucket_Maps.Next (Next);
            if Refilled (Element (Here)) >= FULL then
              Buckets.Delete (Here);
            elsif Oldest = No_Element or else Element (Here).Updated < Element (Oldest).Updated then
              Oldest := Here;
            end if;
          end loop;
          if Natural (Buckets.Length) >= Max_Keys and then Oldest /= No_Element then Buckets.Delete (Oldest); end if;
        end;

      FOUND   : constant Boolean    := POSITION /= No_Element;
      TOKENS  : constant Long_Float := (if FOUND then Refilled (Element (POSITION)) else FULL);
      CURRENT : constant Bucket     := (Tokens => (if TOKENS >= 1.0 then TOKENS - 1.0 else TOKENS), Updated => NOW);
      begin
        Allowed     := TOKENS >= 1.0;
        Retry_After := (if Allowed then 0 else Natural'Max (1, Natural (Ceiling ((1.0 - TOKENS) / Rate))));
        if FOUND then
          Buckets.Replace_Element (POSITION, CURRENT);
        else
          if Natural (Buckets.Length) >= Max_Keys then Make_Room; end if;
          Buckets.Insert (Key, CURRENT);
        end if;
      end;

  end;

  procedure Take_From_Shards (Context     : System.Address;
                              Key         : Str;
                              Rate        : Long_Float;
                              Burst       : Positive;
                              Allowed     : in out Boolean;
                              Retry_After : in out Natural) is
    use type Ada.Containers.Hash_Type;
    THIS : Bucket_Shards renames To_Shards (Context).all;
    begin
      THIS.Shards (Natural (Hash (Key) mod SHARD_COUNT)).Take
        (Key, Rate, Burst, (THIS.Max_Keys + SHARD_COUNT - 1) / SHARD_COUNT, Allowed, Retry_After);
    end;

  ------------
  -- Limits --
  ------------

  function Client_Key (Request : Http_Request) return Str is (Requests.Client_Address (Request));

  function Memory_Buckets (Max_Keys : Positive) return Bucket_Store_Access is
    SHARDS : constant Ptr_Bucket_Shards := new Bucket_Shards (Max_Keys);
    begin
      return new Bucket_Store'(Context => SHARDS.all'Address, On_Take => Take_From_Shards'Access);
    end;

  function Per_Key (Rate     : Long_Float;
                    Burst    : Positive;
                    Key      : not null Key_Function;
                    Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                    Store    : Bucket_Store_Access := null) return Limit is
    ((Rate => Rate, Burst => Burst, Key => Key, Store => (if Store = null then Memory_Buckets (Max_Keys) else Store)));

  function Per_Client (Rate     : Long_Float;
                       Burst    : Positive;
                       Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                       Store    : Bucket_Store_Access := null) return Limit is
    (Per_Key (Rate, Burst, Client_Key'Access, Max_Keys, Store));

  procedure Take (This : Limit; Key : Str; Allowed : in out Boolean; Retry_After : in out Natural) is
    begin
      if This.Store = null then raise Program_Error with To_String ("a limit made without Per_Key or Per_Client"); end if;
      Stores.Take (This.Store.all, Key, This.Rate, This.Burst, Allowed, Retry_After);
    end;

  procedure Check (This : Limit; Request : Http_Request; Response : in out Http_Response; Allowed : in out Boolean) is
    KEY         : constant Str := This.Key (Request);
    Retry_After : Natural;
    begin
      Allowed := True;
      if KEY /= "" then
        Take (This, KEY, Allowed, Retry_After);
        if not Allowed then
          Metrics.Add (RATE_LIMITED);
          Responses.Set_Header (Response, "Retry-After", Image (Retry_After));
          Responses.Send (Response, TOO_MANY_REQUESTS, "too many requests: try again later");
        end if;
      end if;
    end;

  ------------
  -- Routes --
  ------------

  procedure Answer (This : Limited_Route; Request : Http_Request; Response : in out Http_Response) is
    Allowed : Boolean;
    begin
      Check (This.Rule, Request, Response, Allowed);
      if Allowed then Handle (This.Action, Request, Response); end if;
    end;

  package Limited_Routes is new Object_Routes (Limited_Route, Answer);

  function Wrap (This : Limit; Action : Route_Handler)    return Route_Handler is
    (Limited_Routes.Route ((Rule => This, Action => Action)));
  function Wrap (This : Limit; Action : not null Handler) return Route_Handler is
    (Wrap (This, Route_Handler'(Action => Action, others => <>)));

end;
