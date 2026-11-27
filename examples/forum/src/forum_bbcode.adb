with Sparrow;         use Sparrow;

package body Forum_BBCode is

   type Kind is (Bold, Italic, Underline, Quote, Link);

   CLOSING_HTML : constant array (Kind) of Str_Unbound :=
      (Bold      => To_Str_Unbound ("</strong>"),
       Italic    => To_Str_Unbound ("</em>"),
       Underline => To_Str_Unbound ("</u>"),
       Quote     => To_Str_Unbound ("</div>"),
       Link      => To_Str_Unbound ("</a>"));

   MAX_DEPTH : constant := 32;
   MAX_TAG   : constant := 2_048;

   function Escaped (Text : Str; Breaks : Boolean := False) return Str is
      Result : Str_Unbound;
      begin
         for Symbol of Text loop
            case Symbol is
               when '&'    => Append (Result, "&amp;");
               when '<'    => Append (Result, "&lt;");
               when '>'    => Append (Result, "&gt;");
               when '"'    => Append (Result, "&quot;");
               when '''    => Append (Result, "&#39;");
               when LF     => Append (Result, (if Breaks then Str'("<br>") & LF else (1 => LF)));
               when CR     => Append (Result, (if Breaks then "" else (1 => CR)));
               when others => Append (Result, Symbol);
            end case;
         end loop;
         return To_Str (Result);
      end;

   function Is_Web_Address (Address : Str) return Boolean is
      begin
         if Address'Length <= 8 or else (for some Symbol of Address => Symbol <= ' ' or else Symbol = '"') then
            return False;
         end if;
         declare
            LOWER : constant Str := To_Lower (Address (Address'First..Address'First + 7));
         begin
            return LOWER = "https://" or else LOWER (LOWER'First..LOWER'First + 6) = "http://";
         end;
      end;

   function Without_Quotes (Value : Str) return Str
      is (if Value'Length >= 2 and then Value (Value'First) = '"' and then Value (Value'Last) = '"'
          then Value (Value'First + 1..Value'Last - 1) else Value);

   function To_Html (Text : Str_UTF8) return Str_UTF8 is
      SOURCE   : constant Str := Str (Text);
      Result   : Str_Unbound;
      Open     : array (1..MAX_DEPTH) of Kind;
      Depth    : Natural := 0;
      Position : Natural := SOURCE'First;

      function Find (Closing : Str; From : Positive) return Natural is
         LOWER : constant Str (From..SOURCE'Last) := To_Lower (SOURCE (From..SOURCE'Last));
         begin
            return Index (LOWER, Closing);
         end;

      procedure Push (Tag : Kind; Html : Str) is
         begin
            Depth        := Depth + 1;
            Open (Depth) := Tag;
            Append (Result, Html);
         end;

      function Close (Tag : Kind) return Boolean is
         begin
            for Level in reverse 1..Depth loop
               if Open (Level) = Tag then
                  for Inner in reverse Level..Depth loop
                     Append (Result, CLOSING_HTML (Open (Inner)));
                  end loop;
                  Depth := Level - 1;
                  return True;
               end if;
            end loop;
            return False;
         end;

      function Took_Tag (Last : Positive) return Boolean is
         INSIDE : constant Str                := SOURCE (Position + 1..Last - 1);
         NAME   : constant Str (INSIDE'Range) := To_Lower (INSIDE);
         EQUALS : constant Natural            := Index (INSIDE, "=");
         VALUE  : constant Str                := (if EQUALS = 0 then "" else Without_Quotes (INSIDE (EQUALS + 1..INSIDE'Last)));
         -- TODO: BUG-27: a conditional with a slice branch yields the whole NAME, so the condition picks the bound.
         HEAD   : constant Str                := NAME (NAME'First..(if EQUALS = 0 then NAME'Last else EQUALS - 1));
         Ending : Natural;
         begin
            if NAME = "code" then
               Ending := Find ("[/code]", Last + 1);
               Append (Result, "<div class=""genmed""><b>Code:</b></div><pre class=""code"">");
               Append (Result, Escaped (SOURCE (Last + 1..(if Ending = 0 then SOURCE'Last else Ending - 1))));
               Append (Result, "</pre>");
               Position := (if Ending = 0 then SOURCE'Last + 1 else Ending + 7);
               return True;
            elsif NAME = "url" then
               Ending := Find ("[/url]", Last + 1);
               if Ending = 0 or else not Is_Web_Address (SOURCE (Last + 1..Ending - 1)) then
                  return False;
               end if;
               Append (Result, "<a href=""" & Escaped (SOURCE (Last + 1..Ending - 1)) & """ rel=""nofollow ugc"">"
                               & Escaped (SOURCE (Last + 1..Ending - 1)) & "</a>");
               Position := Ending + 6;
               return True;
            elsif NAME (NAME'First) = '/' then
               return (NAME = "/b" and then Close (Bold))
                        or else (NAME = "/i" and then Close (Italic))
                        or else (NAME = "/u" and then Close (Underline))
                        or else (NAME = "/quote" and then Close (Quote))
                        or else (NAME = "/url" and then Close (Link));
            elsif Depth = MAX_DEPTH then
               return False;
            elsif NAME = "b" then
               Push (Bold, "<strong>");
            elsif NAME = "i" then
               Push (Italic, "<em>");
            elsif NAME = "u" then
               Push (Underline, "<u>");
            elsif NAME = "quote" then
               Push (Quote, "<div class=""genmed""><b>Quote:</b></div><div class=""quote"">");
            elsif HEAD = "quote" and then VALUE'Length in 1..64 then
               Push (Quote, "<div class=""genmed""><b>" & Escaped (VALUE) & " wrote:</b></div><div class=""quote"">");
            elsif HEAD = "url" and then Is_Web_Address (VALUE) then
               Push (Link, "<a href=""" & Escaped (VALUE) & """ rel=""nofollow ugc"">");
            else
               return False;
            end if;
            return True;
         end;

      begin
         while Position <= SOURCE'Last loop
            declare
               REACH : constant Natural := Natural'Min (SOURCE'Last, Position + MAX_TAG);
               LAST  : constant Natural := (if SOURCE (Position) /= '[' then 0 else Index (SOURCE (Position + 1..REACH), "]"));
            begin
               if LAST > Position + 1 then
                  declare
                     BEFORE : constant Natural := Position;
                  begin
                     if Took_Tag (LAST) then
                        if Position = BEFORE then
                           Position := LAST + 1;
                        end if;
                     else
                        Append (Result, '[');
                        Position := Position + 1;
                     end if;
                  end;
               else
                  Append (Result, Escaped (SOURCE (Position..Position), Breaks => True));
                  Position := Position + 1;
               end if;
            end;
         end loop;
         for Level in reverse 1..Depth loop
            Append (Result, CLOSING_HTML (Open (Level)));
         end loop;
         return Str_UTF8 (To_Str (Result));
      end;

end;
