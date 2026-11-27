with Sparrow; use Sparrow;
with Ada.Strings.Fixed;
with Ada.Containers.Indefinite_Vectors;

package body Log_Capture is

   package Line_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Str);

   protected Store is
      procedure Add (Line : Str);
      procedure Reset;
      function Matching (First_Part, Second_Part, Third_Part : Str) return Str;
   private
      Lines : Line_Vectors.Vector;
   end;

   protected body Store is
      procedure Add (Line : Str) is
         begin
            Lines.Append (Line);
         end;

      procedure Reset is
         begin
            Lines.Clear;
         end;

      function Matching (First_Part, Second_Part, Third_Part : Str) return Str is
         function Has (Line, Part : Str) return Boolean
            is (Part'Length = 0 or else Sparrow.Index (Line, Part) > 0);
            begin
               for Index in reverse 1..Natural (Lines.Length) loop
                  if Has (Lines (Index), First_Part) and then Has (Lines (Index), Second_Part)
                     and then Has (Lines (Index), Third_Part)
                  then
                     return Lines (Index);
                  end if;
               end loop;
               return "";
            end;
   end;

   procedure Keep (Line : Str) is
      begin
         Store.Add (Line);
      end;

   function Find (First_Part : Str; Second_Part : Str := ""; Third_Part : Str := "") return Str
      is (Store.Matching (First_Part, Second_Part, Third_Part));

   procedure Clear is
      begin
         Store.Reset;
      end;

end;
