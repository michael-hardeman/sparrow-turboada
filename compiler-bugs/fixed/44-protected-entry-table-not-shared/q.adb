package body Q is
   protected body Box is
      entry Take (V : out Integer) when Full is
      begin
         V := Item; Full := False;
      end Take;
      procedure Put (V : Integer) is
      begin
         Item := V; Full := True;
      end Put;
   end Box;
end Q;
