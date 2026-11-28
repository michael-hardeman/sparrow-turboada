--  Expected output: " 7". Since Ada 2005 a limited object may be initialized by a function call (built in place,
--  RM 7.5(2.1)); for a type with unknown discriminants that is the only way to declare one. Got: "object of a
--  limited type cannot be initialized" (the same without the "(<>)").
with P;
with Text_IO;
procedure Main is
   X : P.T := P.Make (7);
begin
   Text_IO.Put_Line (Integer'Image (P.Get (X)));
end;
