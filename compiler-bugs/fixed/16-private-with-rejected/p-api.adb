package body P.Api is
   function Get (T : Thing) return Integer is (Integer (T.V));
end;
