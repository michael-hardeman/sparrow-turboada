--  Expected output: "passed". Holder (2) holds a Gate (2) whose private part has an array sized by its discriminant;
--  calling Item.Guard.Pass (an entry, or a protected procedure) crashes: "Segmentation fault". With a lock word
--  next to other components (Sparrow.Valkey's pool: Lent array, Available count) the call instead spins forever in
--  __ada_lock_word. A standalone Gate (2), a Holder without a discriminant, or a Gate with no discriminant-sized
--  component all work.
with Text_IO;
procedure Main is
   type Flags is array (Positive range <>) of Boolean;
   protected type Gate (Size : Positive) is
      entry Pass;
   private
      Seen : Flags (1..Size) := (others => False);
   end;
   protected body Gate is
      entry Pass when True is begin Seen (1) := True; end;
   end;
   type Holder (Size : Positive) is limited record

      Guard : Gate (Size);
   end record;
   Item : Holder (2);
begin
   Item.Guard.Pass;
   Text_IO.Put_Line ("passed");
end;
