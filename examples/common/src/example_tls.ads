with Sparrow;         use Sparrow;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Tls;

package Example_Tls is

  function Security return access constant Sparrow.Tls.Context;

end;
