with Sparrow.OS;
with Interfaces.C;
with Sparrow.IO.Posix;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.IO is

   use Interfaces.C;   --  here, not in the context clause, which this compiler lets leak to clients

   -------------
   -- Message --
   -------------

   function Message (Result : Error) return Str is
      Text : constant Str := OS.Error_Message (Result.Code);
   begin
      return (if Text'Length <= 200 then Text else Str'(Text (Text'First .. Text'First + 199)));
   end Message;

   -----------
   -- Close --
   -----------

   procedure Close (Item : Descriptor) is begin
      if Item /= No_Descriptor and then Posix.C_Close (int (Item)) /= 0 then
         null;   --  the descriptor is released even when close reports an error
      end if;
   end Close;

end Sparrow.IO;
