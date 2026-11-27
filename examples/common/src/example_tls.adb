with Sparrow;         use Sparrow;
with Sparrow.Telemetry;

package body Example_Tls is

   Context : aliased Sparrow.Http.Tls_Context;

   function Security return access constant Sparrow.Http.Tls_Context is
      CERTIFICATE : constant Str := Sparrow.Environment ("CERT_FILE");
      KEY         : constant Str := Sparrow.Environment ("KEY_FILE");
      begin
         if CERTIFICATE = "" or else KEY = "" then
            return null;
         end if;
         if not Sparrow.Http.Tls_Is_Open (Context) then
            Sparrow.Http.Open_Tls (Context, CERTIFICATE, KEY);
            if not Sparrow.Http.Tls_Is_Open (Context) then
               raise Program_Error with To_String ("CERT_FILE, KEY_FILE: " & Sparrow.Http.Tls_Failure (Context));
            end if;
            Telemetry.Info ("serving HTTPS, HTTP/2 offered", Telemetry.Field ("certificate", CERTIFICATE));
         end if;
         return Context'Access;
      end;

end;
