package body P is
   procedure Get (Url : Str; Count : out Natural; Headers : Str := "") is
   begin
      Count := Url'Length + Headers'Length;
   end Get;
end P;
