package Q is
   protected type Box is
      entry Take (V : out Integer);
      procedure Put (V : Integer);
   private
      Full : Boolean := False;
      Item : Integer := 0;
   end Box;
   type Box_Array is array (Positive range <>) of Box;
   type Box_Array_Access is access Box_Array;
   type Box_Access is access Box;
end Q;
