with Ada.Finalization;
package P is
   type Count is range 0 .. 2 ** 20;
   subtype Index is Count range 1 .. Count'Last;
   type Doc (N : Index; T : Positive) is limited private;
   procedure Set (D : in out Doc);
   function Get (D : Doc) return Integer;
private
   type Item is record
      A, B : Integer := 0;
   end record;
   type Arr is array (Index range <>) of Item;
   type Arr_Access is access Arr;
   type Doc (N : Index; T : Positive) is new Ada.Finalization.Limited_Controlled with record
      Items : Arr_Access := new Arr (1 .. N);
      Total : Count := 0;
      Text  : String (1 .. T) := (others => ' ');
   end record;
end P;
