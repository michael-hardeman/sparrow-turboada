with Sparrow;         use Sparrow;
with Sparrow.IO.Process;
with Sparrow.Logs;
with Sparrow.Strings; use Sparrow.Strings;

package body Example_Tls is

  Context : aliased Sparrow.Tls.Context;

  function Security return access constant Sparrow.Tls.Context is
    CERTIFICATE : constant Str := Sparrow.IO.Process.Environment ("CERT_FILE");
    KEY         : constant Str := Sparrow.IO.Process.Environment ("KEY_FILE");
    begin
      if CERTIFICATE = "" or else KEY = "" then
        return null;
      end if;
      if not Sparrow.Tls.Is_Open (Context) then
        Sparrow.Tls.Open_Server (Context, CERTIFICATE, KEY);
        if not Sparrow.Tls.Is_Open (Context) then
          raise Program_Error with To_String ("CERT_FILE, KEY_FILE: " & Sparrow.Tls.Last_Failure (Context));
        end if;
        Sparrow.Logs.Info ("serving HTTPS, HTTP/2 offered", Sparrow.Logs.Field ("certificate", CERTIFICATE));
      end if;
      return Context'Access;
    end;

end;
