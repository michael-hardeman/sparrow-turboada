package Routes is
   type Handler is access procedure (Code : Integer);
   type Router  is record
         Total : Natural := 0;
      end record;
   procedure Add (This : in out Router; Pattern : String; Action : Handler);
end;
