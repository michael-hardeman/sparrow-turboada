with Ada.Containers;
with System;

package Sparrow.Strings is

  type Trim_Kind      is (Left, Right, Both);
  type Direction_Kind is (Forward, Backward);

  -----------------
  -- Conversions --
  -----------------

  function To_Str    (Item : String)  return Str;
  function To_String (Item : Str)     return String;
  function Image     (Item : Long)    return Str;
  function Image     (Item : Integer) return Str;
  function Value     (Item : Str)     return Long;
  function Slid      (Item : Str)     return Str;

  ---------------
  -- C Strings --
  ---------------

  function To_C   (Item : Str)                              return Str;
  function From_C (Item : System.Address)                   return Str;
  function From_C (Item : System.Address; Length : Natural) return Str;

  ----------------
  -- Characters --
  ----------------

  function Is_Digit             (Item : Char) return Boolean is (Item in '0'..'9');
  function Is_Upper             (Item : Char) return Boolean is (Item in 'A'..'Z');
  function Is_Lower             (Item : Char) return Boolean is (Item in 'a'..'z');
  function Is_Letter            (Item : Char) return Boolean is (Is_Upper (Item) or Is_Lower (Item));
  function Is_Alphanumeric      (Item : Char) return Boolean is (Is_Letter (Item) or Is_Digit (Item));
  function Is_Hexadecimal_Digit (Item : Char) return Boolean is (Is_Digit (Item) or Item in 'a'..'f' | 'A'..'F');
  function Is_Space             (Item : Char) return Boolean is (Item = ' ');
  function Is_Control           (Item : Char) return Boolean is (Item in NUL..US | DEL);
  function Is_Graphic           (Item : Char) return Boolean is (Item in ' '..'~');

  function To_Lower (Item : Char) return Char;
  function To_Upper (Item : Char) return Char;
  function To_Lower (Item : Str)  return Str;
  function To_Upper (Item : Str)  return Str;

  -----------
  -- Fixed --
  -----------

  function Index (Source : Str; Pattern : Str; Going : Direction_Kind := Forward)                   return Natural;
  function Index (Source : Str; Pattern : Str; From : Positive; Going : Direction_Kind := Forward) return Natural;
  function Index (Source : Str; Item : Char; Going : Direction_Kind := Forward)                     return Natural;
  function Count (Source : Str; Pattern : Str)                                                      return Natural;
  function Trim  (Source : Str; Side : Trim_Kind)                                                   return Str;
  function Head  (Source : Str; Count : Natural; Pad : Char := ' ')                                 return Str;
  function Tail  (Source : Str; Count : Natural; Pad : Char := ' ')                                 return Str;

  ----------
  -- Hash --
  ----------

  function Hash                   (Key : Str)         return Ada.Containers.Hash_Type;
  function Hash_Case_Insensitive  (Key : Str)         return Ada.Containers.Hash_Type;
  function Equal_Case_Insensitive (Left, Right : Str) return Boolean;

  ---------------
  -- Unbounded --
  ---------------

  type Str_Unbound is private;

  NULL_STR_UNBOUND : constant Str_Unbound;

  function To_Str_Unbound (Item : Str)                                      return Str_Unbound;
  function To_Str         (Item : Str_Unbound)                              return Str;
  function Length         (Item : Str_Unbound)                              return Natural;
  function Element        (Item : Str_Unbound; Pos : Positive)              return Char;
  function Slice          (Item : Str_Unbound; Low : Positive; High : Natural) return Str;
  function Index          (Item : Str_Unbound; Pattern : Str; From : Positive := 1) return Natural;
  function Hash           (Key : Str_Unbound)                               return Ada.Containers.Hash_Type;

  function "&" (Left, Right : Str_Unbound)        return Str_Unbound;
  function "&" (Left : Str_Unbound; Right : Str)  return Str_Unbound;
  function "&" (Left : Str; Right : Str_Unbound)  return Str_Unbound;
  function "&" (Left : Str_Unbound; Right : Char) return Str_Unbound;
  function "=" (Left, Right : Str_Unbound)        return Boolean;
  function "=" (Left : Str_Unbound; Right : Str)  return Boolean;
  function "<" (Left, Right : Str_Unbound)        return Boolean;

  procedure Append          (Item : in out Str_Unbound; Tail : Str);
  procedure Append          (Item : in out Str_Unbound; Tail : Char);
  procedure Append          (Item : in out Str_Unbound; Tail : Str_Unbound);
  procedure Set             (Item : in out Str_Unbound; Val : Str);
  procedure Replace_Element (Item : in out Str_Unbound; Pos : Positive; Val : Char);
  procedure Delete          (Item : in out Str_Unbound; From : Positive; Through : Natural);
  procedure Insert          (Item : in out Str_Unbound; Before : Positive; Val : Str);

private

  type Ptr_Str is access Str;

  type Str_Unbound is new Controlled with record
      Data : Ptr_Str := null;
      Last : Natural := 0;
    end record;

  procedure Adjust   (Item : in out Str_Unbound);
  procedure Finalize (Item : in out Str_Unbound);

  NULL_STR_UNBOUND : constant Str_Unbound := (Data => null, Last => 0);

end;
