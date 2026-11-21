package body Sparrow is

  -- From 2.0**52 on, a Long_Float holds no fraction
  Whole_From : constant := 2.0**52;

  ----------------
  -- Truncation --
  ----------------

  function Truncation (Item : Long_Float) return Long_Float is
    Result : Long_Float;
    begin
      if abs Item >= Whole_From then return Item; end if;
      Result := Long_Float (Long (Item)); -- Rounds to nearest
      if Item >= 0.0 and Result > Item then return Result - 1.0; end if;
      if Item < 0.0 and Result < Item then return Result + 1.0; end if;
      return Result;
    end;

  -----------
  -- Floor --
  -----------

  function Floor (Item : Long_Float) return Long_Float is
    Result : constant Long_Float := Truncation (Item);
    begin
      return (if Result > Item then Result - 1.0 else Result);
    end;

  -------------
  -- Ceiling --
  -------------

  function Ceiling (Item : Long_Float) return Long_Float is
    Result : constant Long_Float := Truncation (Item);
    begin
      return (if Result < Item then Result + 1.0 else Result);
    end;

end;
