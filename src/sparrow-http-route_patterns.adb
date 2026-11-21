with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Route_Patterns is

  MAX_NAME : constant := 32;

  function Segment_End (Text : Str; First : Positive) return Natural is
    Last : Natural := First - 1;
    begin
      while Last < Text'Last and then Text (Last + 1) /= '/' loop Last := Last + 1; end loop;
      return Last;
    end;

  function Is_Capture (Text : Str; First : Positive; Last : Natural) return Boolean is
    (Last >= First and then Text (First) in ':' | '*');

  -----------
  -- Check --
  -----------

  function Check (Pattern : Str) return Problem is
    Names : array (1..MAX_CAPTURES) of Span := (others => EMPTY);
    Count : Natural := 0;
    First : Positive;
    Last  : Natural;
    begin
      if Pattern'Length = 0 or else Pattern (Pattern'First) /= '/' then return No_Leading_Slash; end if;
      First := Pattern'First + 1;
      while First <= Pattern'Last loop
        Last := Segment_End (Pattern, First);
        if Is_Capture (Pattern, First, Last) then
          declare
            NAME  : Str renames Pattern (First + 1..Last);
            FOUND : constant Problem :=
              (if    NAME'Length not in 1..MAX_NAME                                then Bad_Capture_Name
               elsif Pattern (First) = '*' and then Last /= Pattern'Last           then Star_Not_Last
               elsif Count = MAX_CAPTURES                                          then Too_Many_Captures
               elsif (for some I in 1..Count => Slice (Pattern, Names (I)) = NAME) then Repeated_Name
               else  None);
          begin
            if FOUND /= None then return FOUND; end if;
          end;
          Count         := Count + 1;
          Names (Count) := (First => First + 1, Last => Last);
        end if;
        First := Last + 2;
      end loop;
      return None;
    end;

  -------------
  -- Matches --
  -------------

  function Matches (Pattern, Path : Str) return Boolean is
    Pattern_First : Positive := Pattern'First;
    Path_First    : Positive := Path'First;
    Pattern_Last  : Natural;
    Path_Last     : Natural;
    begin
      loop
        if Pattern_First > Pattern'Last or else Path_First > Path'Last then
          return Pattern_First > Pattern'Last and then Path_First > Path'Last;
        end if;
        if Path (Path_First) /= '/' or else Pattern (Pattern_First) /= '/' then return False; end if;
        Pattern_Last := Segment_End (Pattern, Pattern_First + 1);
        Path_Last    := Segment_End (Path, Path_First + 1);
        if Is_Capture (Pattern, Pattern_First + 1, Pattern_Last) then
          if Pattern (Pattern_First + 1) = '*' then return True;  end if;
          if Path_Last < Path_First + 1        then return False; end if;
        elsif Pattern (Pattern_First + 1..Pattern_Last) /= Path (Path_First + 1..Path_Last) then
          return False;
        end if;
        Pattern_First := Pattern_Last + 1;
        Path_First    := Path_Last + 1;
      end loop;
    end;

  -------------------
  -- Find_Captures --
  -------------------

  procedure Find_Captures (Pattern, Path : Str; Captures : in out Capture_List; Count : in out Natural) is
    Pattern_First : Positive := Pattern'First;
    Path_First    : Positive := Path'First;
    Pattern_Last  : Natural;
    Path_Last     : Natural;
    begin
      Captures := (others => (Name => EMPTY, Value => EMPTY));
      Count    := 0;
      while Pattern_First <= Pattern'Last and then Path_First <= Path'Last loop
        Pattern_Last := Segment_End (Pattern, Pattern_First + 1);
        Path_Last    := Segment_End (Path, Path_First + 1);
        if Is_Capture (Pattern, Pattern_First + 1, Pattern_Last) then
          if Pattern (Pattern_First + 1) = '*' then Path_Last := Path'Last; end if;
          if Count < MAX_CAPTURES then
            Count            := Count + 1;
            Captures (Count) := (Name  => (First => Pattern_First + 2, Last => Pattern_Last),
                                 Value => (First => Path_First + 1,    Last => Path_Last));
          end if;
        end if;
        Pattern_First := Pattern_Last + 1;
        Path_First    := Path_Last + 1;
      end loop;
    end;

end;
