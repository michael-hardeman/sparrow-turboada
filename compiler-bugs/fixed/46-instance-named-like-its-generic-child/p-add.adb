procedure P.Add (This : in out Set; From : Rows) is
begin
   This.N := This.N + Count (From);
end P.Add;
