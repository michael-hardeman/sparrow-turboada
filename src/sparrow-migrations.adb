with Sparrow.Encoding;

with Sparrow.Strings; use Sparrow.Strings;
package body Sparrow.Migrations is

   function Step (Version : Positive; Sql : Str) return Migration_Step is
     ((Version => Version, Sql => new Str'(Sql)));

   function Version (Of_Step : Migration_Step) return Positive is (Of_Step.Version);

   function Sql (Of_Step : Migration_Step) return Str is (if Of_Step.Sql = null then "" else Of_Step.Sql.all);

   procedure Check_Order (Steps : Step_List) is
      function Image (Value : Positive) return Str is (Encoding.Decimal_Image (Long (Value)));
   begin
      for Index in Steps'First + 1 .. Steps'Last loop
         if Steps (Index).Version <= Steps (Index - 1).Version then
            raise Program_Error with To_String ("migration steps must have increasing versions: "
                                     & Image (Steps (Index).Version) & " follows "
                                     & Image (Steps (Index - 1).Version));
         end if;
      end loop;
   end Check_Order;

end Sparrow.Migrations;
