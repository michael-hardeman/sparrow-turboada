with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Times is

  -----------
  -- Times --
  -----------

  type Unix_Seconds      is new Long;
  type Unix_Microseconds is new Long;
  type Milliseconds      is new Long;

  subtype Rfc3339_Text   is Str (1..24);
  subtype Http_Date_Text is Str (1..29);

  function To_Seconds      (Time : Unix_Microseconds) return Unix_Seconds;
  function To_Microseconds (Time : Unix_Seconds)      return Unix_Microseconds;
  function Rfc3339         (Time : Unix_Microseconds) return Rfc3339_Text;
  function Http_Date       (Time : Unix_Seconds)      return Http_Date_Text;

  procedure Parse_Rfc3339 (Source : Str; Time : in out Unix_Microseconds; Valid : in out Boolean);

end;
