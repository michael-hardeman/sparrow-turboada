generic
   type Rows (<>) is limited private;
   with function Count (From : Rows) return Natural is <>;
procedure P.Add (This : in out Set; From : Rows);
