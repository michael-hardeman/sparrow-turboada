with Ada.Finalization;
with Sparrow.Buffers;
with Sparrow.IO;
with Sparrow.IO.Sockets;
with Sparrow.Strings; use Sparrow.Strings;
with Sparrow.Tls;
with Sparrow.Valkey_Protocol;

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

private

  type Server is record
      Host       : Str_Unbound;
      Port       : IO.Sockets.Port_Number := DEFAULT_PORT;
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
      Socket       : IO.Descriptor := IO.NO_DESCRIPTOR;
      Use_Tls      : Boolean       := False;
      Context      : Tls.Context;
      Session      : Tls.Session;
      Name         : Str_Unbound;
      Output       : Buffers.Buffer;
      Arguments    : Buffers.Buffer;
      Argument_Sum : Natural       := 0;
      Building     : Boolean       := False;
      Sent         : Natural       := 0;
      Input        : Buffers.Buffer;
      Taken        : Natural       := 0;
    end record;

  procedure Finalize (This : in out Connection);

  function Is_Connected (This : Connection) return Boolean    is (IO."/=" (This.Socket, IO.NO_DESCRIPTOR));
  function Replies_Due  (This : Connection) return Natural    is (This.Sent + (if This.Building then 1 else 0));
  function Kind         (Answer : Reply)    return Reply_Kind is (Answer.Kind);
  function Number       (Answer : Reply)    return Long       is (Answer.Item.Number);
  function Count        (Answer : Reply)    return Natural    is (Natural (Answer.Item.Number));

end;
