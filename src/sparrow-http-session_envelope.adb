with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Http.Session_Envelope is

   procedure Read_Head
     (Text   : Str;
      Issued : in out Long;
      Token  : in out Span;
      Next   : in out Positive;
      Valid  : in out Boolean)
   is
      Line_End : Natural := 0;
   begin
      Issued := 0;
      Token  := Empty;
      Next   := Text'First;
      Valid  := False;
      for Index in Text'Range loop
         if Text (Index) = LF then
            Line_End := Index;
            exit;
         end if;
      end loop;
      if Line_End = 0 or else Text'Last - Line_End < Token_Length then
         return;
      end if;
      Parse_Decimal (Text (Text'First .. Line_End - 1), Issued, Valid);
      if not Valid or else Issued < 0 then
         Issued := 0;
         Valid  := False;
         return;
      end if;
      Token := (First => Line_End + 1, Last => Line_End + Token_Length);
      Next  := Line_End + Token_Length + 1;
   end Read_Head;

   procedure Read_Field (Text : Str; Position : in out Positive; Field : in out Span; Valid : in out Boolean) is
      Place  : Positive := Position;
      Length : Long := 0;
   begin
      Field := Empty;
      Valid := False;
      while Place <= Text'Last and then Text (Place) in '0' .. '9' loop
         Length := Length * 10 + Long (Char'Pos (Text (Place)) - Char'Pos ('0'));
         if Length > Long (Text'Length) then
            return;
         end if;
         Place := Place + 1;
      end loop;
      if Place = Position or else Place > Text'Last or else Text (Place) /= ':'
        or else Length > Long (Text'Last - Place)
      then
         return;
      end if;
      Field    := (First => Place + 1, Last => Place + Natural (Length));
      Position := Place + Natural (Length) + 1;
      Valid    := True;
   end Read_Field;

end Sparrow.Http.Session_Envelope;
