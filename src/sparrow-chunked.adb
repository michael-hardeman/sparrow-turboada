with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Chunked is

  function Failing (This : Decoder; Too_Large : Boolean := False) return Decoder is
    ((This with delta State => Failed, Too_Large => Too_Large));

  function Moved (This : Decoder; To : Decoder_State) return Decoder is
    ((This with delta State => To));

  function Expect (This : Decoder; Symbol, Wanted : Char; To : Decoder_State) return Decoder is
    (if Symbol = Wanted then Moved (This, To) else Failing (This));

  function Line (This : Decoder; Symbol : Char; To : Decoder_State) return Decoder is
    (case Symbol is when CR => Moved (This, To), when LF => Failing (This), when others => This);

  function Sized (This : Decoder; Symbol : Char) return Decoder is
    (declare
       HEX : constant Integer := Hex_Value (Symbol);
     begin
       (if HEX /= NOT_HEX then
          (if This.Remaining > This.Body_Limit / 16 then Failing (This, Too_Large => True)
           else (This with delta Remaining => This.Remaining * 16 + Body_Size (HEX)))
        elsif Symbol not in ';' | ' ' | HT | CR then Failing (This)
        elsif This.Remaining > This.Body_Limit - This.Decoded then Failing (This, Too_Large => True)
        else Moved (This, (if Symbol = CR then Size_End else Extension))));

  function After (This : Decoder; Symbol : Char) return Decoder is
    (case This.State is
       when Size_Start       => (if Hex_Value (Symbol) = NOT_HEX then Failing (This)
                                 else (This with delta Remaining => Body_Size (Hex_Value (Symbol)), State => Size)),
       when Size             => Sized (This, Symbol),
       when Extension        => Line (This, Symbol, Size_End),
       when Size_End         => (if Symbol /= LF then Failing (This)
                                 else Moved (This, (if This.Remaining = 0 then Trailer_Start else Data))),
       when Data_End         => Expect (This, Symbol, CR, Data_End_Line),
       when Data_End_Line    => Expect (This, Symbol, LF, Size_Start),
       when Trailer_Start    => (case Symbol is
                                   when CR     => Moved (This, Final_Line_End),
                                   when LF     => Failing (This),
                                   when others => Moved (This, Trailer)),
       when Trailer          => Line (This, Symbol, Trailer_Line_End),
       when Trailer_Line_End => Expect (This, Symbol, LF, Trailer_Start),
       when Final_Line_End   => Expect (This, Symbol, LF, Done),
       when Data | Done | Failed => This);

  function Framed (This : Decoder; Symbol : Char) return Decoder is
    (if This.Framing = This.Framing_Limit then Failing (This, Too_Large => True)
     else After ((This with delta Framing => This.Framing + 1), Symbol));

  procedure Decode (This : in out Decoder; Received : Str; Consumed : in out Natural; Content : in out Span) is
    Position : Positive;
    begin
      Content  := EMPTY;
      Consumed := 0;
      if Received'Length = 0 or else This.State in Done | Failed then return; end if;
      Position := Received'First;
      loop
        if This.State = Data then
          declare
            RUN : constant Positive := Positive (Body_Size'Min (This.Remaining, Body_Size (Received'Last - Position + 1)));
          begin
            Content  := (First => Position, Last => Position + RUN - 1);
            This     := (This with delta Remaining => This.Remaining - Body_Size (RUN),
                                         Decoded   => This.Decoded + Body_Size (RUN),
                                         State     => (if This.Remaining = Body_Size (RUN) then Data_End else Data));
            Consumed := Content.Last - Received'First + 1;
            return;
          end;
        end if;
        This := Framed (This, Received (Position));
        exit when Position = Received'Last or else This.State in Done | Failed;
        Position := Position + 1;
      end loop;
      Consumed := Position - Received'First + (if This.State = Failed then 0 else 1);
    end;

end;
