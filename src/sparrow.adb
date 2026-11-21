package body Sparrow is

  WHOLE_FROM : constant := 2.0**52;

  -----------
  -- Whole --
  -----------

  function Truncation (Item : Long_Float) return Long_Float is
    (declare
       NEAREST : constant Long_Float := (if abs Item >= WHOLE_FROM then Item else Long_Float (Long (Item)));
     begin
       (if    Item >= 0.0 and NEAREST > Item then NEAREST - 1.0
        elsif Item <  0.0 and NEAREST < Item then NEAREST + 1.0
        else NEAREST));

  function Floor   (Item : Long_Float) return Long_Float is
    (declare WHOLE : constant Long_Float := Truncation (Item); begin (if WHOLE > Item then WHOLE - 1.0 else WHOLE));
  function Ceiling (Item : Long_Float) return Long_Float is
    (declare WHOLE : constant Long_Float := Truncation (Item); begin (if WHOLE < Item then WHOLE + 1.0 else WHOLE));

end;
