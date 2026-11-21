with Unchecked_Conversion;
with Unchecked_Deallocation;
with Sparrow.Encoding;          use Sparrow.Encoding;
with Sparrow.Http.Route_Patterns;
with Sparrow.Strings;           use Sparrow.Strings;

package body Sparrow.Http.Routers is

  type Owned_Route is access Route_Handler;

  procedure Release  is new Unchecked_Deallocation (Route_Handler, Owned_Route);
  function  To_Owned is new Unchecked_Conversion (Route_Handler_Access, Owned_Route);

  --------------
  -- Handlers --
  --------------

  procedure Handle (This : Route_Handler; Request : Http_Request; Response : in out Http_Response) is
    begin
      if This.Action /= null then This.Action (Request, Response);
      else                        This.Run (This.Context, Request, Response);
      end if;
    end;

  package body Object_Routes is

    type Ptr_State is access all State;

    function To_State is new Unchecked_Conversion (System.Address, Ptr_State);

    function Route (This : State) return Route_Handler is
      COPY : constant Ptr_State := new State'(This);
      begin
        return (Action => null, Run => Run'Access, Context => COPY.all'Address);
      end;

    procedure Run (Context : System.Address; Request : Http_Request; Response : in out Http_Response) is
      begin
        Answer (To_State (Context).all, Request, Response);
      end;

  end;

  function Keep (Action : Route_Handler) return Route_Handler_Access is
    COPY : constant Owned_Route := new Route_Handler'(Action);
    begin
      return Route_Handler_Access (COPY);
    end;

  -------------
  -- Routers --
  -------------

  procedure Check_Pattern (Pattern : Str) is
    use Route_Patterns;
    FOUND : constant Problem := (if Pattern'Last > MAX_INDEX then No_Leading_Slash else Check (Pattern));
    begin
      if FOUND /= None then
        raise Invalid_Pattern with To_String ((case FOUND is
                                                 when No_Leading_Slash  => "a route pattern starts with '/': ",
                                                 when Bad_Capture_Name  => "a capture needs a name of 1 .. 32 characters: ",
                                                 when Star_Not_Last     => "a '*' capture must be the last segment: ",
                                                 when Too_Many_Captures => "too many captures: ",
                                                 when others            => "a capture name is repeated: ") & Pattern);
      end if;
    end;

  procedure Add (This      : in out Router;
                 Verb      : Method;
                 Pattern   : Str;
                 Action    : Route_Handler;
                 Run       : Placement     := On_Worker;
                 Body_Mode : Body_Handling := Buffered) is
    begin
      Check_Pattern (Pattern);
      if Body_Mode = Streamed and then Run = On_Reactor then
        raise Program_Error with To_String (Pattern & ": a streamed body is read on a worker, which may wait for it");
      elsif This.Route_Total = This.Capacity then
        raise Too_Many_Routes with To_String ("the router holds " & Image (This.Capacity) & " routes");
      end if;
      This.Route_Total               := This.Route_Total + 1;
      This.Routes (This.Route_Total) :=
        (Verb => Verb, Pattern => new Str'(Pattern), Action => Keep (Action), Run => Run, Mode => Body_Mode);
      This.Any_Streamed              := This.Any_Streamed or else Body_Mode = Streamed;
    end;

  procedure Add (This      : in out Router;
                 Verb      : Method;
                 Pattern   : Str;
                 Action    : not null Handler;
                 Run       : Placement     := On_Worker;
                 Body_Mode : Body_Handling := Buffered) is
    begin
      Add (This, Verb, Pattern, Route_Handler'(Action => Action, others => <>), Run, Body_Mode);
    end;

  procedure Set_Fallback (This : in out Router; Action : Route_Handler; Run : Placement := On_Reactor) is
    begin
      This.Fallback     := Keep (Action);
      This.Fallback_Run := Run;
    end;

  procedure Set_Fallback (This : in out Router; Action : not null Handler; Run : Placement := On_Reactor) is
    begin
      Set_Fallback (This, Route_Handler'(Action => Action, others => <>), Run);
    end;

  procedure Free (This : in out Router) is
    Owned : Owned_Route;
    begin
      for Item of This.Routes (1..This.Route_Total) loop
        Buffers.Free (Item.Pattern);
        Owned := To_Owned (Item.Action);
        Release (Owned);
        Item.Action := null;
      end loop;
      Owned := To_Owned (This.Fallback);
      Release (Owned);
      This.Fallback    := null;
      This.Route_Total := 0;
    end;

  ------------
  -- Server --
  ------------

  procedure Capture (Pattern : Str; Path : Str; Path_Offset : Integer; Request : in out Requests.Request) is
    Captures : Route_Patterns.Capture_List;
    Count    : Natural;
    begin
      Route_Patterns.Find_Captures (Pattern, Path, Captures, Count);
      for Item of Captures (1..Count) loop
        Requests.Add_Parameter (Request, Slice (Pattern, Item.Name),
                                (First => Item.Value.First + Path_Offset, Last => Item.Value.Last + Path_Offset));
      end loop;
    end;

  procedure Find (This : Router; Request : in out Requests.Request; Result : in out Route_Match) is
    PATH : constant Str    := Requests.Path (Request);
    VERB : constant Method := Requests.Verb (Request);
    begin
      Result :=
        (Action => This.Fallback, Run => This.Fallback_Run, Path_Matched => False, Index => 0, Body_Mode => Buffered);
      if PATH'First < 1 or else PATH'Last > Route_Patterns.MAX_INDEX then return; end if;
      for I in 1..This.Route_Total loop
        declare
          ITEM : Route renames This.Routes (I);
        begin
          if Route_Patterns.Matches (ITEM.Pattern.all, PATH) then
            if ITEM.Verb = VERB or else (VERB = Head and then ITEM.Verb = Get) then
              Result :=
                (Action => ITEM.Action, Run => ITEM.Run, Path_Matched => True, Index => I, Body_Mode => ITEM.Mode);
              Capture (ITEM.Pattern.all, PATH, Requests.Path_First (Request) - PATH'First, Request);
              return;
            end if;
            Result.Path_Matched := True;
          end if;
        end;
      end loop;
    end;

  function Has_Streamed_Body (This : Router)                   return Boolean is (This.Any_Streamed);
  function Route_Count       (This : Router)                   return Natural is (This.Route_Total);
  function Pattern           (This : Router; Index : Positive) return Str     is (This.Routes (Index).Pattern.all);
  function Verb              (This : Router; Index : Positive) return Method  is (This.Routes (Index).Verb);

end;
