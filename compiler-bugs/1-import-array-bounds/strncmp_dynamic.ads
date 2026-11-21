with Interfaces.C;
package Strncmp_Dynamic is
   pragma Dynamic_Library ("libc.so.6");
   type Bytes is array (Positive range <>) of Character;
   function Strncmp (Left, Right : Bytes; Count : Interfaces.C.size_t) return Interfaces.C.int;
   pragma Import (C, Strncmp, "strncmp");
end Strncmp_Dynamic;
