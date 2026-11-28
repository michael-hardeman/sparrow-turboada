package P is
   type Char is (NUL, 'a', 'b', 'c', 'x', ':', ' ');
   type Str is array (Positive range <>) of Char;
   type Str_UTF8 is new Str;
   LF : constant Char := 'x';
   type Method is (Get, Post);
   procedure Get (Url : Str; Count : out Natural; Headers : Str := "");
end P;
