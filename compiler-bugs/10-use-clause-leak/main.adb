--  Expected output: " 2 3". The use clause in P.User's body (use P.Sig) is visible only there (RM 8.4);
--  TurboAda also applies it in Other_User's body, and calls F there ambiguous.
with Text_IO;
with P.User;
with Other_User;
procedure Main is
begin
   Text_IO.Put_Line (Integer'Image (P.User.G) & Integer'Image (Other_User.G));
end Main;
