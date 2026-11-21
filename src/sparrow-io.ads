with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.IO is

  ----------------
  -- Descriptor --
  ----------------

  type Descriptor is range -1..2 ** 63 - 1;

  NO_DESCRIPTOR : constant Descriptor := -1;

  procedure Close (Item : Descriptor);

  -----------
  -- Error --
  -----------

  type Error_Kind is
    (None,
     Would_Block,
     Interrupted,
     Connection_Closed,
     Connection_Refused,
     Timed_Out,
     Address_In_Use,
     Not_Permitted,
     Out_Of_Descriptors,
     Out_Of_Memory,
     Other);

  type Error is record
      Kind : Error_Kind := None;
      Code : Integer    := 0;
    end record;

  NO_ERROR : constant Error := (Kind => None, Code => 0);

  function Succeeded (Result : Error) return Boolean is (Result.Kind = None);
  function Message   (Result : Error) return Str;

end;
