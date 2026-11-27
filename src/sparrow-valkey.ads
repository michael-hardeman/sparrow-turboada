with Ada.Finalization;
with Sparrow.Http;

package Sparrow.Valkey is
   DEFAULT_PORT : constant := 6379;

   Connection_Error : exception;
   Command_Error    : exception;

   type Reply_Kind is (Status, Error, Number, Text, Nil, List);
   type Server     is private;
   type Reply      is private;
   type Connection is limited private;

   function Server_At (Url : Str; Trust_File : Str := ""; Timeout : Positive := 5_000) return Server;

   ----------------
   -- Connection --
   ----------------

   procedure Connect      (This : in out Connection; Where : Server);
   procedure Close        (This : in out Connection);
   function  Is_Connected (This : Connection) return Boolean;
   function  Replies_Due  (This : Connection) return Natural;
   function  Ready        (This : Connection) return Boolean is (Is_Connected (This) and then Replies_Due (This) = 0);

   --------------
   -- Commands --
   --------------

   function  Get           (This : in out Connection; Key : Str; Default : Str := "")                          return Str;
   function  Exists        (This : in out Connection; Key : Str)                                               return Boolean;
   function  Increment     (This : in out Connection; Key : Str; By : Long := 1)                               return Long;
   function  Increment     (This : in out Connection; Key : Str; By : Long := 1; Lifetime : Positive)          return Long;
   function  Set_If_Absent (This : in out Connection; Key : Str; Value : Str; Lifetime : Natural := 0)         return Boolean;
   function  Expire        (This : in out Connection; Key : Str; Lifetime : Positive)                          return Boolean;
   procedure Set           (This : in out Connection; Key : Str; Value : Str; Lifetime : Natural := 0);
   procedure Delete        (This : in out Connection; Key : Str);

   ------------------
   -- Any Commands --
   ------------------

   procedure Start      (This : in out Connection; Name : Str);
   procedure Add        (This : in out Connection; Argument : Str);
   procedure Add        (This : in out Connection; Argument : Long);
   procedure Flush      (This : in out Connection);
   procedure Read_Reply (This : in out Connection; Answer : in out Reply);
   function  Kind       (Answer : Reply)                                     return Reply_Kind;
   function  Text       (This : Connection; Answer : Reply)                  return Str;
   function  Number     (Answer : Reply)                                     return Long;
   function  Count      (Answer : Reply)                                     return Natural;
   function  Item       (This : Connection; Answer : Reply; Index : Positive) return Reply;

   -----------
   -- Pools --
   -----------

   type Pool (Size : Positive) is limited private;
   type Pool_Access is access Pool;

   function  New_Pool        (Where : Server; Size : Positive) return Pool_Access;
   procedure With_Connection (This : not null Pool_Access; Action : not null access procedure (Link : in out Connection));
   procedure Read_Replies    (Link : in out Connection);

   -------------------
   -- Shared Stores --
   -------------------

   -- Sessions and rate-limit buckets kept in Valkey, for Http.Table_Store and Http limits.

   function Sessions (Url         : Str;
                   Prefix      : Str      := "sparrow:";
                   Connections : Positive := 8;
                   Trust_File  : Str      := "") return Http.Session_Table_Access;

   function Buckets (Url         : Str;
                     Name        : Str;
                     Prefix      : Str      := "sparrow:";
                     Connections : Positive := 4;
                     Trust_File  : Str      := "") return Http.Bucket_Store_Access;

private

   -- RESP framing: what a reply looks like on the wire.
   package Valkey_Protocol is

      MAX_ELEMENTS    : constant := 1_000_000;
      MAX_BULK_LENGTH : constant := 512 * 1_048_576;

      --------------
      -- Elements --
      --------------

      type Element_Kind is (Simple_Text, Error_Text, Whole_Number, Bulk_Text, Nil, List, Incomplete, Malformed);

      type Element is record
            Kind   : Element_Kind := Incomplete;
            Text   : Span;
            Number : Long         := 0;
            Next   : Positive     := 1;
         end record;

      function Element_At (Data : Str; Position : Positive) return Element;

      ----------
      -- Scan --
      ----------

      type Scan_Outcome is (Complete, Waiting, Refused);

      type Scan_Result (Outcome : Scan_Outcome := Waiting) is record
            case Outcome is
               when Complete => Length : Positive;
               when others   => null;
            end case;
         end record;

      function Scan (Data : Str) return Scan_Result;

      --------------
      -- Commands --
      --------------

      function  Header          (Count : Positive) return Str;
      procedure Append_Argument (To : in out Buffer; Argument : Str);

   end;

   type Socket_Number is range -1..2 ** 63 - 1;

   NO_SOCKET : constant Socket_Number := -1;

   type Server is record
         Host       : Str_Unbound;
         Port       : Port_Number := DEFAULT_PORT;
         User       : Str_Unbound;
         Password   : Str_Unbound;
         Database   : Natural                := 0;
         Use_Tls    : Boolean                := False;
         Trust_File : Str_Unbound;
         Timeout    : Positive               := 5_000;
      end record;

   type Reply is record
         Kind : Reply_Kind := Nil;
         Item : Valkey_Protocol.Element;
      end record;

   type Connection is new Ada.Finalization.Limited_Controlled with record
         Socket       : Socket_Number := NO_SOCKET;
         Use_Tls      : Boolean       := False;
         Context      : Tls.Context;
         Session      : Tls.Session;
         Name         : Str_Unbound;
         Output       : Sparrow.Buffer;
         Arguments    : Sparrow.Buffer;
         Argument_Sum : Natural       := 0;
         Building     : Boolean       := False;
         Sent         : Natural       := 0;
         Input        : Sparrow.Buffer;
         Taken        : Natural       := 0;
      end record;

   procedure Finalize (This : in out Connection);

   function Is_Connected (This : Connection) return Boolean    is (This.Socket /= NO_SOCKET);
   function Replies_Due  (This : Connection) return Natural    is (This.Sent + (if This.Building then 1 else 0));
   function Kind         (Answer : Reply)    return Reply_Kind is (Answer.Kind);
   function Number       (Answer : Reply)    return Long       is (Answer.Item.Number);
   function Count        (Answer : Reply)    return Natural    is (Natural (Answer.Item.Number));

   type Connection_Array is array (Positive range <>) of Connection;
   type Lent_Array       is array (Positive range <>) of Boolean;

   protected type Lender (Size : Positive) is
      entry     Borrow    (Index : in out Positive);
      procedure Give_Back (Index : Positive);
   private
      Lent      : Lent_Array (1..Size) := (others => False);
      Available : Natural              := Size;
   end;

   type Lender_Access is access Lender;

   -- TODO: BUG-30: the lender is allocated apart: a protected component sized by a discriminant, inside a record with a
   -- discriminant, crashes or hangs its callers.
   type Pool (Size : Positive) is limited record
         Where : Server;
         Guard : Lender_Access;
         Links : Connection_Array (1..Size);
      end record;

end;
