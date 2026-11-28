--  Expected output: three TRUEs. A real literal must denote the double nearest its value, as Long_Float'Value
--  of the same text does (16#7E41EB2D66005835# for 1.5E300, as C's strtod gives). TurboAda's literals are a few
--  units in the last place off: 1.5E300 is 16#7E41EB2D6600583F#, 1.0E-7 ends ...4A not ...48, 123456.789
--  ends ...CA not ...C9. Got: FALSE FALSE FALSE.
with Text_IO;
procedure Main is
begin
   Text_IO.Put_Line (Boolean'Image (1.5E300 = Long_Float'Value ("1.5E300")) & " "
                     & Boolean'Image (1.0E-7 = Long_Float'Value ("1.0E-7")) & " "
                     & Boolean'Image (123456.789 = Long_Float'Value ("123456.789")));
end;
