with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Valkey.Pools is

  type Pool (Size : Positive) is limited private;
  type Pool_Access is access Pool;

  function  New_Pool        (Where : Server; Size : Positive) return Pool_Access;
  procedure With_Connection (This : not null Pool_Access; Action : not null access procedure (Link : in out Connection));
  procedure Read_Replies    (Link : in out Connection);

private

  type Connection_Array is array (Positive range <>) of Connection;
  type Lent_Array       is array (Positive range <>) of Boolean;

  protected type Lender (Size : Positive) is
    entry     Borrow    (Index : in out Positive);
    procedure Give_Back (Index : Positive);
  private
    Lent      : Lent_Array (1..Size) := (others => False);
    Available : Natural              := Size;
  end;

  type Pool (Size : Positive) is limited record
      Where : Server;
      Guard : Lender (Size);
      Links : Connection_Array (1..Size);
    end record;

end;
