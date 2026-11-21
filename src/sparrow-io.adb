with Interfaces.C;
with Sparrow.IO.Posix;
with Sparrow.OS;
with Sparrow.Strings;  use Sparrow.Strings;

package body Sparrow.IO is

  use Interfaces.C;

  MAX_MESSAGE : constant := 200;

  function Message (Result : Error) return Str is
    (declare
       TEXT : constant Str := OS.Error_Message (Result.Code);
     begin
       (if TEXT'Length <= MAX_MESSAGE then TEXT else Str'(TEXT (TEXT'First..TEXT'First + MAX_MESSAGE - 1))));

  procedure Close (Item : Descriptor) is
    begin
      if Item /= NO_DESCRIPTOR and then Posix.C_Close (int (Item)) /= 0 then null; end if;
    end;

end;
