with Sparrow.OS;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Metrics is

  use Sparrow.Buffers;

  LARGEST_SUM : constant Long_Float := 9.0E12;
  MILLION     : constant            := 1_000_000;
  NO_BOUNDS   : constant Bucket_Bounds (1..0) := (others => 0.0);

  subtype Cell is OS.Atomic_Count;

  type Metric_Kind   is (Counter_Kind, Gauge_Kind, Histogram_Kind);
  type Bounds_Access is access constant Bucket_Bounds;

  type Family is record
      Name   : Ptr_Str;
      Help   : Ptr_Str;
      Kind   : Metric_Kind := Counter_Kind;
      Bounds : Bounds_Access;
    end record;

  type Series is record
      Family : Positive := 1;
      Set    : Ptr_Str;
      First  : Positive := 1;
    end record;

  ------------------------------------------------------------------------------
  -- Written under Registry's lock, appended only; totals rise after entries  --
  ------------------------------------------------------------------------------

  Families     : array (1..MAX_FAMILIES) of Family;
  Series_Table : array (1..MAX_SERIES)   of Series;
  Cells        : array (1..MAX_CELLS)    of aliased Cell := (others => 0);
  Family_Total : Natural := 0 with Atomic;
  Series_Total : Natural := 0 with Atomic;
  Cell_Total   : Natural := 0;

  ------------
  -- Labels --
  ------------

  function Valid_Name (Name : Str; Colons : Boolean) return Boolean is
    (Name'Length > 0
       and then (for all I in Name'Range =>
                   Name (I) in 'a'..'z' | 'A'..'Z' | '_'
                   or else (Colons and then Name (I) = ':')
                   or else (I /= Name'First and then Is_Digit (Name (I)))));

  function Escaped (Text : Str; Quote : Boolean) return Str is
    Result : Str (1..2 * Text'Length);
    Last   : Natural := 0;
    begin
      for Item of Text loop
        if Item = '\' or else (Quote and then Item = '"') then
          Result (Last + 1..Last + 2) := Str'('\', Item);
          Last                        := Last + 2;
        elsif Item = LF then
          Result (Last + 1..Last + 2) := "\n";
          Last                        := Last + 2;
        else
          Last          := Last + 1;
          Result (Last) := Item;
        end if;
      end loop;
      return Result (1..Last);
    end;

  function Label (Name : Str; Value : Str) return Labels is
    begin
      if not Valid_Name (Name, Colons => False) or else Name = "le" then
        raise Invalid_Metric with To_String ("label name """ & Name & """");
      end if;
      return Labels (Name & "=""" & Escaped (Value, Quote => True) & """");
    end;

  function "&" (Left, Right : Labels) return Labels is
    (if    Left'Length  = 0 then Right
     elsif Right'Length = 0 then Left
     else  Labels (Str (Left) & "," & Str (Right)));

  -------------
  -- Declare --
  -------------

  function Same (Left, Right : Bucket_Bounds) return Boolean is
    (Left'Length = Right'Length
       and then (for all Offset in 0..Left'Length - 1 => Left (Left'First + Offset) = Right (Right'First + Offset)));

  function Family_Of (Name : Str) return Natural is
    begin
      for I in 1..Family_Total loop
        if Families (I).Name.all = Name then return I; end if;
      end loop;
      return 0;
    end;

  protected Registry is
      procedure Find_Or_Add (Name   : Str;
                             Help   : Str;
                             Kind   : Metric_Kind;
                             Bounds : Bucket_Bounds;
                             Set    : Str;
                             First  : in out Positive);
    end;

  protected body Registry is

    procedure Find_Or_Add (Name   : Str;
                           Help   : Str;
                           Kind   : Metric_Kind;
                           Bounds : Bucket_Bounds;
                           Set    : Str;
                           First  : in out Positive) is
      WIDTH : constant Positive := (if Kind = Histogram_Kind then Bounds'Length + 2 else 1);
      Found : Natural           := Family_Of (Name);
      begin
        if Found = 0 then
          if Family_Total = MAX_FAMILIES then
            raise Invalid_Metric with "more than" & Integer'Image (MAX_FAMILIES) & " metric names";
          end if;
          Families (Family_Total + 1) := (Name   => new Str'(Name),
                                         Help   => new Str'(Help),
                                         Kind   => Kind,
                                         Bounds => (if Kind = Histogram_Kind then new Bucket_Bounds'(Bounds) else null));
          Family_Total := Family_Total + 1;
          Found        := Family_Total;
        elsif Families (Found).Kind /= Kind then
          raise Invalid_Metric with To_String (Name & " is declared already as another kind of metric");
        elsif Kind = Histogram_Kind and then not Same (Families (Found).Bounds.all, Bounds) then
          raise Invalid_Metric with To_String (Name & " is declared already with other bounds");
        end if;
        for I in 1..Series_Total loop
          if Series_Table (I).Family = Found and then Series_Table (I).Set.all = Set then
            First := Series_Table (I).First;
            return;
          end if;
        end loop;
        if Series_Total = MAX_SERIES or else Cell_Total + WIDTH > MAX_CELLS then
          raise Invalid_Metric with To_String ("no room for " & Name & " (see Sparrow.Metrics.MAX_SERIES)");
        end if;
        First                           := Cell_Total + 1;
        Cell_Total                      := Cell_Total + WIDTH;
        Series_Table (Series_Total + 1) := (Family => Found, Set => new Str'(Set), First => First);
        Series_Total                    := Series_Total + 1;
      end;

  end;

  function Declare_Series (Name   : Str;
                           Help   : Str;
                           Kind   : Metric_Kind;
                           Set    : Labels;
                           Bounds : Bucket_Bounds := NO_BOUNDS) return Positive is
    First : Positive;
    begin
      if not Valid_Name (Name, Colons => True) then raise Invalid_Metric with To_String ("metric name """ & Name & """"); end if;
      Registry.Find_Or_Add (Name, Help, Kind, Bounds, Str (Set), First);
      return First;
    end;

  function New_Counter (Name : Str; Help : Str; With_Labels : Labels := NO_LABELS) return Counter is
    (First => Declare_Series (Name, Help, Counter_Kind, With_Labels));

  function New_Gauge (Name : Str; Help : Str; With_Labels : Labels := NO_LABELS) return Gauge is
    (First => Declare_Series (Name, Help, Gauge_Kind, With_Labels));

  function New_Histogram (Name        : Str;
                          Help        : Str;
                          Bounds      : Bucket_Bounds := LATENCY_BOUNDS;
                          With_Labels : Labels        := NO_LABELS) return Histogram is
    First : Positive;
    begin
      if Bounds'Length = 0 or else (for some I in Bounds'First..Bounds'Last - 1 => Bounds (I) >= Bounds (I + 1)) then
        raise Invalid_Metric with To_String (Name & ": bounds must be ascending");
      end if;
      First := Declare_Series (Name, Help, Histogram_Kind, With_Labels, Bounds);
      return (First => First, Family => Family_Of (Name));
    end;

  ------------
  -- Update --
  ------------

  procedure Bump (First : Cell_Count; Amount : Long) is
    begin
      if First /= 0 then OS.Add (Cells (First)'Access, Long (Cell (Amount))); end if;
    end;

  procedure Add (This : Counter; Amount : Natural := 1) is begin Bump (This.First, Long (Amount)); end;
  procedure Add (This : Gauge; Amount : Long)           is begin Bump (This.First, Amount);        end;

  procedure Set (This : Gauge; To : Long) is
    begin
      if This.First /= 0 then Cells (This.First) := Cell (To); end if;
    end;

  function Value (This : Counter) return Long is (if This.First = 0 then 0 else Long (Cells (This.First)));
  function Value (This : Gauge)   return Long is (if This.First = 0 then 0 else Long (Cells (This.First)));

  function Clamped (Item : Long_Float) return Long_Float is (Long_Float'Max (-LARGEST_SUM, Long_Float'Min (LARGEST_SUM, Item)));

  procedure Observe (This : Histogram; Item : Long_Float) is
    begin
      if This.First = 0 or else Item /= Item then return; end if;
      declare
        Bounds : Bucket_Bounds renames Families (This.Family).Bounds.all;
        Bucket : Natural := Bounds'Length;
      begin
        for I in Bounds'Range loop
          if Item <= Bounds (I) then
            Bucket := I - Bounds'First;
            exit;
          end if;
        end loop;
        OS.Add (Cells (This.First + Bucket)'Access, Long (1));
        OS.Add (Cells (This.First + Bounds'Length + 1)'Access, Long (Cell (Clamped (Item) * 1.0E6)));
      end;
    end;

  procedure Observe (This : Histogram; Elapsed : Duration) is
    begin
      Observe (This, Long_Float (Elapsed));
    end;

  function Count (This : Histogram) return Long is
    Total : Long := 0;
    begin
      if This.First /= 0 then
        for Offset in 0..Families (This.Family).Bounds'Length loop Total := Total + Long (Cells (This.First + Offset)); end loop;
      end if;
      return Total;
    end;

  ----------
  -- Text --
  ----------

  function Decimal_Image (Millionths : Long) return Str is
    SIZE     : constant Long := abs Millionths;
    FRACTION : constant Str  := Image (Long'(MILLION + SIZE mod MILLION));
    Last     : Natural       := FRACTION'Last;
    begin
      while Last > FRACTION'First and then FRACTION (Last) = '0' loop Last := Last - 1; end loop;
      return (if Millionths < 0 then "-" else "") & Image (Long'(SIZE / MILLION))
             & (if Last = FRACTION'First then "" else "." & FRACTION (FRACTION'First + 1..Last));
    end;

  function Bound_Image (Bound : Long_Float) return Str is (Decimal_Image (Long (Clamped (Bound) * 1.0E6)));

  function Braced (Set : Str; Extra : Str := "") return Str is
    (if    Set'Length = 0 and then Extra'Length = 0 then ""
     elsif Set'Length = 0   then "{" & Extra & "}"
     elsif Extra'Length = 0 then "{" & Set & "}"
     else  "{" & Set & "," & Extra & "}");

  function Kind_Name (Kind : Metric_Kind) return Str is
    (case Kind is
       when Counter_Kind   => "counter",
       when Gauge_Kind     => "gauge",
       when Histogram_Kind => "histogram");

  procedure Write_Histogram (Into : in out Buffer; Name : Str; Set : Str; Bounds : Bucket_Bounds; First : Positive) is
    Cumulative : Long := 0;
    begin
      for Offset in 0..Bounds'Length loop
        Cumulative := Cumulative + Long (Cells (First + Offset));
        Append (Into, Name & "_bucket"
                      & Braced (Set, "le=""" & (if Offset = Bounds'Length then "+Inf"
                                                else Bound_Image (Bounds (Bounds'First + Offset))) & """")
                      & " " & Image (Cumulative) & LF);
      end loop;
      Append (Into, Name & "_sum" & Braced (Set) & " " & Decimal_Image (Long (Cells (First + Bounds'Length + 1))) & LF);
      Append (Into, Name & "_count" & Braced (Set) & " " & Image (Cumulative) & LF);
    end;

  procedure Write_Text (Into : in out Buffer) is
    NAMES : constant Natural := Family_Total;
    TOTAL : constant Natural := Series_Total;
    begin
      for I in 1..NAMES loop
        declare
          ITEM : Family renames Families (I);
          NAME : Str    renames ITEM.Name.all;
        begin
          Append (Into, "# HELP " & NAME & " " & Escaped (ITEM.Help.all, Quote => False) & LF);
          Append (Into, "# TYPE " & NAME & " " & Kind_Name (ITEM.Kind) & LF);
          for J in 1..TOTAL loop
            declare
              ENTRY_ITEM : Series renames Series_Table (J);
              SET        : Str    renames ENTRY_ITEM.Set.all;
            begin
              if ENTRY_ITEM.Family = I and then ITEM.Kind = Histogram_Kind then
                Write_Histogram (Into, NAME, SET, ITEM.Bounds.all, ENTRY_ITEM.First);
              elsif ENTRY_ITEM.Family = I then
                Append (Into, NAME & Braced (SET) & " " & Image (Long (Cells (ENTRY_ITEM.First))) & LF);
              end if;
            end;
          end loop;
        end;
      end loop;
    end;

end;
