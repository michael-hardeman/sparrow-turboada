with Ada.Containers.Indefinite_Hashed_Maps;
with Sparrow.Http.Routers; use Sparrow.Http.Routers;
with Sparrow.Stores;
with Sparrow.Strings;      use Sparrow.Strings;

package Sparrow.Http.Limits is

  DEFAULT_MAX_KEYS : constant := 100_000;

  type Limit is private;

  subtype Bucket_Store        is Stores.Bucket_Store;
  subtype Bucket_Store_Access is Stores.Bucket_Store_Access;

  type Key_Function is access function (Request : Http_Request) return Str;

  function Memory_Buckets (Max_Keys : Positive) return Bucket_Store_Access;

  function Per_Key (Rate     : Long_Float;
                    Burst    : Positive;
                    Key      : not null Key_Function;
                    Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                    Store    : Bucket_Store_Access := null) return Limit;

  function Per_Client (Rate     : Long_Float;
                       Burst    : Positive;
                       Max_Keys : Positive            := DEFAULT_MAX_KEYS;
                       Store    : Bucket_Store_Access := null) return Limit;

  procedure Take  (This : Limit; Key : Str; Allowed : in out Boolean; Retry_After : in out Natural);
  procedure Check (This : Limit; Request : Http_Request; Response : in out Http_Response; Allowed : in out Boolean);

  function Wrap (This : Limit; Action : not null Handler) return Route_Handler;
  function Wrap (This : Limit; Action : Route_Handler)    return Route_Handler;

private

  SHARD_COUNT : constant := 16;

  type Bucket is record
      Tokens  : Long_Float;
      Updated : Duration;
    end record;

  package Bucket_Maps is new Ada.Containers.Indefinite_Hashed_Maps
    (Key_Type => Str, Element_Type => Bucket, Hash => Hash, Equivalent_Keys => "=");

  protected type Shard is
      procedure Take (Key         : Str;
                      Rate        : Long_Float;
                      Burst       : Positive;
                      Max_Keys    : Natural;
                      Allowed     : in out Boolean;
                      Retry_After : in out Natural);
    private
      Buckets : Bucket_Maps.Map;
    end;

  type Shard_Array is array (0..SHARD_COUNT - 1) of Shard;

  type Bucket_Shards (Max_Keys : Positive) is limited record
      Shards : Shard_Array;
    end record;

  type Limit is record
      Rate  : Long_Float := 1.0;
      Burst : Positive   := 1;
      Key   : Key_Function;
      Store : Bucket_Store_Access;
    end record;

  type Limited_Route is record
      Rule   : Limit;
      Action : Route_Handler;
    end record;

end;
