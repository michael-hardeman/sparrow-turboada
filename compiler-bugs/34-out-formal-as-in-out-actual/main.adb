--  Expected output: "2". An OUT formal (or a component of one) may be passed as an IN OUT actual: since Ada 95
--  an OUT parameter is a variable that can be read (RM 6.4.1(5), 6.1(18)). Got: "the actual for formal 'X' of
--  mode IN OUT must not be a formal parameter of mode OUT or a subcomponent of one".
with Text_IO;
procedure Main is
   type Pair is array (1 .. 2) of Integer;
   procedure Bump (X : in out Integer) is
   begin
      X := X + 1;
   end;
   procedure Fill (P : out Pair) is
   begin
      P := (1, 1);
      Bump (P (2));
   end;
   Q : Pair;
begin
   Fill (Q);
   Text_IO.Put_Line (Integer'Image (Q (2)));
end;
