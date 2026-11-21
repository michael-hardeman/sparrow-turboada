with Text_IO;
with Sparrow.Encoding;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Json.Writers is

  HEX_DIGITS     : constant Str (1..16) := "0123456789abcdef";
  MAX_TEXT       : constant             := 2 ** 26;
  LARGEST_WHOLE  : constant             := 1.0E15;
  PLAIN_EXPONENT : constant             := 20;
  SMALL_EXPONENT : constant             := -6;

  package Float_Text is new Text_IO.Float_IO (Long_Float);

  function Too_Long (Text : Str_UTF8) return Boolean is (Text'Length > MAX_TEXT or else Text'Last = Integer'Last);

  -------------
  -- Strings --
  -------------

  procedure Append_String (To : in out Buffer; Text : Str_UTF8) is
    Start : Integer := Text'First;

    procedure Flush (Before : Integer) is
      begin
        if Before > Start then Append (To, Str (Text (Start..Before - 1))); end if;
      end;

    begin
      if Text'Length = 0 then
        Append (To, '"');
        Append (To, '"');
        return;
      end if;
      Reserve (To, Natural'Min (Text'Length, MAX_CAPACITY - 2) + 2);
      Append (To, '"');
      for I in Text'Range loop
        declare
          SYMBOL : constant Char := Text (I);
        begin
          if SYMBOL in '"' | '\' | NUL..US then
            Flush (I);
            Start := I + 1;
            case SYMBOL is
              when '"'    => Append (To, "\""");
              when '\'    => Append (To, "\\");
              when LF     => Append (To, "\n");
              when CR     => Append (To, "\r");
              when HT     => Append (To, "\t");
              when others =>
                Append (To, "\u00");
                Append (To, HEX_DIGITS (Char'Pos (SYMBOL) / 16 + 1));
                Append (To, HEX_DIGITS (Char'Pos (SYMBOL) mod 16 + 1));
            end case;
          end if;
        end;
      end loop;
      Flush (Text'Last + 1);
      Append (To, '"');
    end;

  ---------------
  -- Structure --
  ---------------

  function Starts (This : in out Writer; Into : in out Buffer) return Boolean is
    begin
      if not This.Sound or else This.Done then
        This.Sound := False;
        return False;
      elsif This.Current = 0 then
        return True;
      end if;
      declare
        TOP : constant Depth := This.Current;
      begin
        if This.Levels (TOP).In_Object then
          This.Sound := This.Levels (TOP).After_Key;
          This.Levels (TOP).After_Key := False;
          return This.Sound;
        end if;
        if This.Levels (TOP).Has_Items then Append (Into, ','); end if;
        This.Levels (TOP).Has_Items := True;
        return True;
      end;
    end;

  procedure End_Value (This : in out Writer) is
    begin
      if This.Current = 0 then This.Done := True; end if;
    end;

  procedure Put (This : in out Writer; Into : in out Buffer; Text : Str) is
    begin
      if Starts (This, Into) then
        Append (Into, Text);
        End_Value (This);
      end if;
    end;

  procedure Open (This : in out Writer; Into : in out Buffer; Bracket : Char; In_Object : Boolean) is
    begin
      if This.Current = Depth'Last then
        This.Sound := False;
      elsif Starts (This, Into) then
        Append (Into, Bracket);
        This.Current               := This.Current + 1;
        This.Levels (This.Current) := (In_Object => In_Object, Has_Items => False, After_Key => False);
      end if;
    end;

  procedure Close (This : in out Writer; Into : in out Buffer; Bracket : Char; In_Object : Boolean) is
    begin
      if not This.Sound
        or else This.Current = 0
        or else This.Levels (This.Current).In_Object /= In_Object
        or else This.Levels (This.Current).After_Key
      then
        This.Sound := False;
      else
        Append (Into, Bracket);
        This.Current := This.Current - 1;
        End_Value (This);
      end if;
    end;

  procedure Begin_Object (This : in out Writer; Into : in out Buffer) is begin Open  (This, Into, '{', In_Object => True);  end;
  procedure End_Object   (This : in out Writer; Into : in out Buffer) is begin Close (This, Into, '}', In_Object => True);  end;
  procedure Begin_Array  (This : in out Writer; Into : in out Buffer) is begin Open  (This, Into, '[', In_Object => False); end;
  procedure End_Array    (This : in out Writer; Into : in out Buffer) is begin Close (This, Into, ']', In_Object => False); end;

  procedure Key (This : in out Writer; Into : in out Buffer; Name : Str_UTF8) is
    begin
      if not This.Sound
        or else This.Current = 0
        or else not This.Levels (This.Current).In_Object
        or else This.Levels (This.Current).After_Key
        or else Too_Long (Name)
      then
        This.Sound := False;
      else
        if This.Levels (This.Current).Has_Items then Append (Into, ','); end if;
        This.Levels (This.Current).Has_Items := True;
        This.Levels (This.Current).After_Key := True;
        Append_String (Into, Name);
        Append (Into, ':');
      end if;
    end;

  ------------
  -- Values --
  ------------

  function As_Json (Image : Str) return Str is
    First : Natural := Image'First;
    E     : Natural := Image'First;
    Stop  : Natural;
    begin
      while Image (First) = ' ' loop First := First + 1; end loop;
      while Image (E) /= 'E'    loop E     := E + 1;     end loop;
      Stop := E - 1;
      while Image (Stop) = '0'  loop Stop  := Stop - 1;  end loop;
      declare
        EXPONENT : constant Integer := Integer'Value (To_String (Image (E + 1..Image'Last)));
        SIGN     : constant Str     := (if Image (First) = '-' then "-" else "");
        START    : constant Natural := First + SIGN'Length;
        REST     : constant Str     := Image (START + 2..Stop);
        FIGURES  : constant Str     := Image (START) & REST;
      begin
        return (if EXPONENT in 0..PLAIN_EXPONENT and then REST'Length <= EXPONENT then
                  SIGN & FIGURES & (1..EXPONENT - REST'Length => '0')
                elsif EXPONENT in 0..PLAIN_EXPONENT then
                  SIGN & FIGURES (FIGURES'First..FIGURES'First + EXPONENT) & "."
                  & FIGURES (FIGURES'First + EXPONENT + 1..FIGURES'Last)
                elsif EXPONENT in SMALL_EXPONENT..-1 then
                  SIGN & "0." & (1..-EXPONENT - 1 => '0') & FIGURES
                else
                  SIGN & Image (START) & (if REST'Length > 0 then "." & REST else "") & "e"
                  & Encoding.Decimal_Image (Long (EXPONENT)));
      end;
    end;

  function Float_Image (Number : Long_Float) return Str is
    begin
      if abs Number < LARGEST_WHOLE and then Number = Long_Float (Long (Number)) then
        return Encoding.Decimal_Image (Long (Number));
      end if;
      for Fraction_Digits in 14..16 loop
        declare
          Text : String (1..32);
        begin
          Float_Text.Put (Text, Number, Aft => Fraction_Digits, Exp => 4);
          if Fraction_Digits = 16 or else Long_Float'Value (Text) = Number then return As_Json (To_Str (Text)); end if;
        end;
      end loop;
      return "0";
    end;

  procedure Value (This : in out Writer; Into : in out Buffer; Text : Str_UTF8) is
    begin
      if Starts (This, Into) then
        if Too_Long (Text) then
          This.Sound := False;
        else
          Append_String (Into, Text);
          End_Value (This);
        end if;
      end if;
    end;

  procedure Value (This : in out Writer; Into : in out Buffer; Number : Long) is
    begin
      if Starts (This, Into) then
        Append_Integer (Into, Number);
        End_Value (This);
      end if;
    end;

  procedure Value (This : in out Writer; Into : in out Buffer; Number : Long_Float) is
    begin
      Put (This, Into, (if Number'Valid then Float_Image (Number) else "null"));
    end;

  procedure Value (This : in out Writer; Into : in out Buffer; Flag : Boolean) is
    begin
      Put (This, Into, (if Flag then "true" else "false"));
    end;

  procedure Null_Value (This : in out Writer; Into : in out Buffer) is
    begin
      Put (This, Into, "null");
    end;

  procedure Raw_Value (This : in out Writer; Into : in out Buffer; Fragment : Str_UTF8) is
    begin
      Put (This, Into, Str (Fragment));
    end;

  procedure Member (This : in out Writer; Into : in out Buffer; Name : Str_UTF8; Text : Str_UTF8) is
    begin
      Key (This, Into, Name);
      Value (This, Into, Text);
    end;

  procedure Member (This : in out Writer; Into : in out Buffer; Name : Str_UTF8; Number : Long) is
    begin
      Key (This, Into, Name);
      Value (This, Into, Number);
    end;

  procedure Member (This : in out Writer; Into : in out Buffer; Name : Str_UTF8; Flag : Boolean) is
    begin
      Key (This, Into, Name);
      Value (This, Into, Flag);
    end;

end;
