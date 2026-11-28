package body Routes is
   procedure Add (This : in out Router; Pattern : String; Action : Handler) is begin This.Total := This.Total + 1; end;
end;
