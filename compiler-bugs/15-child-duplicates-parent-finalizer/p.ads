with Ada.Finalization;

package P is
   type Handle is new Ada.Finalization.Limited_Controlled with null record;
   overriding procedure Finalize (This : in out Handle);
   Shared : Handle;
end;
