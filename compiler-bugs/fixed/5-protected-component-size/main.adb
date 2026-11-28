--  Expected 0. A record whose component is a discriminated protected object, declared in another unit, gets too
--  little storage: the next object (Flags) overwrites the protected object's Total (16843009 = 16#01010101#).
--  A bare discriminated protected object, or one allocated inside G, is laid out right.
with H;
procedure Main is
begin
   H.Show;
end Main;
