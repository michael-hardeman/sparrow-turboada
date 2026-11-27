with Interfaces; use type Interfaces.Unsigned_64;
with System;
with Unchecked_Conversion;

with Sparrow;      use Sparrow;
with Sparrow.Http; use Sparrow.Http;
with Sparrow.Json; use Sparrow.Json;

package body Arena is

   type Ptr_Buffer is access all Buffer;
   function To_Buffer is new Unchecked_Conversion (System.Address, Ptr_Buffer);

   subtype Time is Duration;

   function Clock return Time renames Sparrow.Monotonic;
   function Sqrt  (Value : Long_Float) return Long_Float;
   function Power (Base, Exponent : Long_Float) return Long_Float;

   pragma Import (C, Sqrt,  "sqrt");
   pragma Import (C, Power, "pow");

   WORLD_SIZE   : constant            := 3_000.0;
   PELLET_COUNT : constant            := 600;
   START_MASS   : constant            := 10.0;
   PELLET_MASS  : constant            := 1.0;
   EAT_RATIO    : constant            := 1.25;
   TICK         : constant Duration   := 0.033;
   TICK_SECONDS : constant Long_Float := 0.033;
   BOT_RESPAWN  : constant Duration   := 3.0;
   BOT_THINKING : constant Duration   := 0.3;

   subtype Bot_Id is Blob_Id range MAX_PLAYERS + 1..Blob_Id'Last;

   BOT_NAMES : constant array (Bot_Id) of Str (1..8) :=
      ("Gloop   ", "Mochi   ", "Blorb   ", "Pudding ", "Wobble  ", "Nugget  ",
       "Bean    ", "Dumpling", "Jelly   ", "Tofu    ", "Squish  ", "Bubbles ");

   type Blob is record
         Active      : Boolean       := False;
         Alive       : Boolean       := False;
         Name        : Str (1..32)   := (others => ' ');
         Name_Length : Natural       := 0;
         Hue         : Natural       := 0;
         X, Y        : Long_Float    := 0.0;
         Mass        : Long_Float    := START_MASS;
         Aim_X       : Long_Float    := 0.0;
         Aim_Y       : Long_Float    := 0.0;
         Socket      : Connection_Id := NO_CONNECTION;
         Seen        : Time          := 0.0;
         Eaten_By    : Natural       := 0;
      end record;

   type Pellet is record
         X, Y : Long_Float := 0.0;
         Hue  : Natural    := 0;
      end record;

   type Blob_Array   is array (Blob_Id) of Blob;
   type Pellet_Array is array (1..PELLET_COUNT) of Pellet;

   Dice : Interfaces.Unsigned_64 := 16#9E37_79B9_7F4A_7C15#;

   function Random (Unused : Interfaces.Unsigned_64) return Long_Float is
      begin
         Dice := Dice xor Interfaces.Shift_Left (Dice, 13);
         Dice := Dice xor Interfaces.Shift_Right (Dice, 7);
         Dice := Dice xor Interfaces.Shift_Left (Dice, 17);
         return Long_Float (Interfaces.Shift_Right (Dice, 11)) / 2.0 ** 53;
      end;

   procedure Reset (Unused : Interfaces.Unsigned_64) is
      begin
         Dice := Dice xor Interfaces.Unsigned_64 (Sparrow.Now_Nanoseconds);
         if Dice = 0 then
            Dice := 1;
         end if;
      end;

   function Random     (Low, High : Long_Float)          return Long_Float is (Low + (High - Low) * Long_Float (Random (Dice)));
   function Random_Hue                                   return Natural    is (Natural (Random (0.0, 359.0)));
   function Radius     (Mass : Long_Float)               return Long_Float is (6.0 * Sqrt (Mass));
   function Speed      (Mass : Long_Float)               return Long_Float is (280.0 * Power (Mass, -0.2));
   function Distance   (A_X, A_Y, B_X, B_Y : Long_Float) return Long_Float is (Sqrt ((A_X - B_X) ** 2 + (A_Y - B_Y) ** 2));
   function Rounded    (Value : Long_Float)              return Long       is (Long (Value));

   function Clamp (Value : Long_Float) return Long_Float is (Long_Float'Max (0.0, Long_Float'Min (WORLD_SIZE, Value)));

   function View_Half (Mass : Long_Float) return Long_Float is (1400.0 * Power (Radius (Mass) / Radius (START_MASS), 0.35));

   protected World is
      procedure Add     (Name : Str_UTF8; Socket : Connection_Id; Added : in out Boolean);
      procedure Steer   (Socket : Connection_Id; X, Y : Long_Float);
      procedure Respawn (Socket : Connection_Id);
      procedure Remove  (Socket : Connection_Id);
      procedure Step    (Seconds : Long_Float);
      function  View    (Id : Player_Id; Into : in out Buffer; Socket : in out Connection_Id) return Boolean;
   private
      Blobs   : Blob_Array;
      Pellets : Pellet_Array;
      Ready   : Boolean := False;
   end;

   protected body World is

      procedure Place (Item : in out Pellet) is
         begin
            Item := (X => Random (0.0, WORLD_SIZE), Y => Random (0.0, WORLD_SIZE), Hue => Random_Hue);
         end;

      procedure Spawn (Id : Blob_Id) is
         Best_X, Best_Y : Long_Float := WORLD_SIZE / 2.0;
         Best_Room      : Long_Float := -1.0;
         begin
            for Attempt in 1..8 loop
               declare
                  X    : constant Long_Float := Random (100.0, WORLD_SIZE - 100.0);
                  Y    : constant Long_Float := Random (100.0, WORLD_SIZE - 100.0);
                  Room : Long_Float          := WORLD_SIZE;
               begin
                  for Other of Blobs loop
                     if Other.Active and then Other.Alive and then Other.Mass > START_MASS then
                        Room := Long_Float'Min (Room, Distance (X, Y, Other.X, Other.Y) - Radius (Other.Mass));
                     end if;
                  end loop;
                  if Room > Best_Room then
                     Best_X    := X;
                     Best_Y    := Y;
                     Best_Room := Room;
                  end if;
               end;
            end loop;
            Blobs (Id).Alive    := True;
            Blobs (Id).Mass     := (if Id in Bot_Id then START_MASS * Random (0.8, 6.0) else START_MASS);
            Blobs (Id).X        := Best_X;
            Blobs (Id).Y        := Best_Y;
            Blobs (Id).Aim_X    := Best_X;
            Blobs (Id).Aim_Y    := Best_Y;
            Blobs (Id).Eaten_By := 0;
         end;

      procedure Prepare is
         begin
            Reset (Dice);
            for Item of Pellets loop
               Place (Item);
            end loop;
            for Id in Bot_Id loop
               Blobs (Id).Active      := True;
               Blobs (Id).Name (1..8) := BOT_NAMES (Id);
               Blobs (Id).Name_Length := Trim (BOT_NAMES (Id), Right)'Length;
               Blobs (Id).Hue         := Random_Hue;
               Spawn (Id);
            end loop;
            Ready := True;
         end;

      procedure Add (Name : Str_UTF8; Socket : Connection_Id; Added : in out Boolean) is
         begin
            Added := False;
            if not Ready then
               Prepare;
            end if;
            for Slot in Player_Id loop
               if not Blobs (Slot).Active then
                  Blobs (Slot).Active                 := True;
                  Blobs (Slot).Name (1..Name'Length) := Str (Name);
                  Blobs (Slot).Name_Length            := Name'Length;
                  Blobs (Slot).Hue                    := Random_Hue;
                  Blobs (Slot).Socket                 := Socket;
                  Spawn (Slot);
                  Added := True;
                  return;
               end if;
            end loop;
         end;

      function Player_Of (Socket : Connection_Id) return Natural is
         begin
            for Id in Player_Id loop
               if Blobs (Id).Active and then Blobs (Id).Socket = Socket then
                  return Natural (Id);
               end if;
            end loop;
            return 0;
         end;

      procedure Steer (Socket : Connection_Id; X, Y : Long_Float) is
         ID : constant Natural := Player_Of (Socket);
         begin
            if ID /= 0 then
               Blobs (Blob_Id (ID)).Aim_X := Clamp (X);
               Blobs (Blob_Id (ID)).Aim_Y := Clamp (Y);
            end if;
         end;

      procedure Respawn (Socket : Connection_Id) is
         ID : constant Natural := Player_Of (Socket);
         begin
            if ID /= 0 and then not Blobs (Blob_Id (ID)).Alive then
               Spawn (Blob_Id (ID));
            end if;
         end;

      procedure Remove (Socket : Connection_Id) is
         ID : constant Natural := Player_Of (Socket);
         begin
            if ID /= 0 then
               Blobs (Blob_Id (ID)).Active := False;
               Blobs (Blob_Id (ID)).Alive  := False;
               Blobs (Blob_Id (ID)).Socket := NO_CONNECTION;
            end if;
         end;

      procedure Think (Id : Bot_Id) is
         Self        : Blob renames Blobs (Id);
         Threat      : Natural    := 0;
         Prey        : Natural    := 0;
         Threat_Near : Long_Float := 300.0 + Radius (Self.Mass);
         Prey_Near   : Long_Float := 450.0;
         Pellet_Near : Long_Float := Long_Float'Last;
         begin
            for Other in Blob_Id loop
               if Other /= Id and then Blobs (Other).Active and then Blobs (Other).Alive then
                  declare
                     APART : constant Long_Float := Distance (Self.X, Self.Y, Blobs (Other).X, Blobs (Other).Y);
                  begin
                     if Blobs (Other).Mass > EAT_RATIO * Self.Mass and then APART < Threat_Near then
                        Threat      := Natural (Other);
                        Threat_Near := APART;
                     elsif Self.Mass > EAT_RATIO * Blobs (Other).Mass and then APART < Prey_Near then
                        Prey      := Natural (Other);
                        Prey_Near := APART;
                     end if;
                  end;
               end if;
            end loop;

            if Threat /= 0 then
               declare
                  AWAY_X : constant Long_Float := Self.X - Blobs (Blob_Id (Threat)).X;
                  AWAY_Y : constant Long_Float := Self.Y - Blobs (Blob_Id (Threat)).Y;
                  LENGTH : constant Long_Float := Long_Float'Max (1.0, Sqrt (AWAY_X ** 2 + AWAY_Y ** 2));
               begin
                  Self.Aim_X := Clamp (Self.X + 400.0 * AWAY_X / LENGTH + Random (-80.0, 80.0));
                  Self.Aim_Y := Clamp (Self.Y + 400.0 * AWAY_Y / LENGTH + Random (-80.0, 80.0));
               end;
            elsif Prey /= 0 then
               Self.Aim_X := Blobs (Blob_Id (Prey)).X;
               Self.Aim_Y := Blobs (Blob_Id (Prey)).Y;
            else
               for Item of Pellets loop
                  declare
                     APART : constant Long_Float := Distance (Self.X, Self.Y, Item.X, Item.Y);
                  begin
                     if APART < Pellet_Near then
                        Pellet_Near := APART;
                        Self.Aim_X  := Item.X;
                        Self.Aim_Y  := Item.Y;
                     end if;
                  end;
               end loop;
            end if;
         end;

      procedure Move (Self : in out Blob; Seconds : Long_Float) is
         TO_X  : constant Long_Float := Self.Aim_X - Self.X;
         TO_Y  : constant Long_Float := Self.Aim_Y - Self.Y;
         APART : constant Long_Float := Sqrt (TO_X ** 2 + TO_Y ** 2);
         Step  : Long_Float;
         begin
            if APART > 0.5 then
               Step   := Long_Float'Min (APART, Speed (Self.Mass) * Seconds * Long_Float'Min (1.0, APART / 80.0));
               Self.X := Clamp (Self.X + Step * TO_X / APART);
               Self.Y := Clamp (Self.Y + Step * TO_Y / APART);
            end if;
         end;

      procedure Step (Seconds : Long_Float) is
         NOW : constant Time := Clock;
         begin
            if not Ready then
               Prepare;
            end if;

            for Id in Blob_Id loop
               declare
                  Self : Blob renames Blobs (Id);
               begin
                  if Id in Bot_Id and then not Self.Alive and then NOW >= Self.Seen then
                     Spawn (Id);
                  elsif Id in Bot_Id and then Self.Alive and then NOW >= Self.Seen then
                     Think (Id);
                     Self.Seen := NOW + BOT_THINKING;
                  end if;

                  if Self.Active and then Self.Alive then
                     Move (Self, Seconds);
                     if Self.Mass > 40.0 then
                        Self.Mass := Self.Mass * (1.0 - 0.004 * Seconds);
                     end if;
                     declare
                        REACH : constant Long_Float := Radius (Self.Mass);
                     begin
                        for Item of Pellets loop
                           if (Item.X - Self.X) ** 2 + (Item.Y - Self.Y) ** 2 < REACH ** 2 then
                              Self.Mass := Self.Mass + PELLET_MASS;
                              Place (Item);
                           end if;
                        end loop;
                     end;
                  end if;
               end;
            end loop;

            for Eater in Blob_Id loop
               for Eaten in Blob_Id loop
                  declare
                     A : Blob renames Blobs (Eater);
                     B : Blob renames Blobs (Eaten);
                  begin
                     if Eater /= Eaten and then A.Active and then A.Alive and then B.Active and then B.Alive
                        and then A.Mass > EAT_RATIO * B.Mass
                        and then Distance (A.X, A.Y, B.X, B.Y) < Radius (A.Mass) - 0.4 * Radius (B.Mass)
                     then
                        A.Mass     := A.Mass + B.Mass;
                        B.Alive    := False;
                        B.Eaten_By := Natural (Eater);
                        if Eaten in Bot_Id then
                           B.Seen := NOW + BOT_RESPAWN;
                        end if;
                     end if;
                  end;
               end loop;
            end loop;
         end;

      function View (Id : Player_Id; Into : in out Buffer; Socket : in out Connection_Id) return Boolean is
         Self  : Blob renames Blobs (Id);
         HALF  : constant Long_Float        := View_Half (Self.Mass);
         Json  : Builder (To_Buffer (Into'Address));
         Shown : array (Blob_Id) of Boolean := (others => False);

         function Name_Of (Item : Blob) return Str_UTF8 is (Str_UTF8 (Item.Name (1..Item.Name_Length)));

         function In_View (X, Y, Margin : Long_Float) return Boolean
            is (abs (X - Self.X) < HALF + Margin and then abs (Y - Self.Y) < HALF + Margin);
         begin
            Socket := Self.Socket;
            if not Self.Active then
               return False;
            end if;

            Begin_Object (Json);
            Key (Json, "you");
            Begin_Object (Json);
            Member (Json, "id",       Long (Id));
            Member (Json, "x",        Rounded (Self.X));
            Member (Json, "y",        Rounded (Self.Y));
            Member (Json, "r",        Rounded (Radius (Self.Mass)));
            Member (Json, "mass",     Rounded (Self.Mass));
            Member (Json, "alive",    Self.Alive);
            Member (Json, "eaten_by", (if Self.Eaten_By = 0 then "" else Name_Of (Blobs (Blob_Id (Self.Eaten_By)))));
            End_Object (Json);
            Member (Json, "size", Long (WORLD_SIZE));

            Key (Json, "blobs");
            Begin_Array (Json);
            for Other in Blob_Id loop
               declare
                  Item : Blob renames Blobs (Other);
               begin
                  if Item.Active and then Item.Alive and then In_View (Item.X, Item.Y, Radius (Item.Mass)) then
                     Begin_Array (Json);
                     Value (Json, Long (Other));
                     Value (Json, Rounded (Item.X));
                     Value (Json, Rounded (Item.Y));
                     Value (Json, Rounded (Radius (Item.Mass)));
                     Value (Json, Long (Item.Hue));
                     Value (Json, Name_Of (Item));
                     End_Array (Json);
                  end if;
               end;
            end loop;
            End_Array (Json);

            Key (Json, "pellets");
            Begin_Array (Json);
            for Item of Pellets loop
               if In_View (Item.X, Item.Y, 10.0) then
                  Begin_Array (Json);
                  Value (Json, Rounded (Item.X));
                  Value (Json, Rounded (Item.Y));
                  Value (Json, Long (Item.Hue));
                  End_Array (Json);
               end if;
            end loop;
            End_Array (Json);

            Key (Json, "top");
            Begin_Array (Json);
            for Place in 1..5 loop
               declare
                  Heaviest : Natural := 0;
               begin
                  for Other in Blob_Id loop
                     if Blobs (Other).Active and then Blobs (Other).Alive and then not Shown (Other)
                        and then (Heaviest = 0 or else Blobs (Other).Mass > Blobs (Blob_Id (Heaviest)).Mass)
                     then
                        Heaviest := Natural (Other);
                     end if;
                  end loop;
                  exit when Heaviest = 0;
                  Shown (Blob_Id (Heaviest)) := True;
                  Begin_Array (Json);
                  Value (Json, Name_Of (Blobs (Blob_Id (Heaviest))));
                  Value (Json, Rounded (Blobs (Blob_Id (Heaviest)).Mass));
                  Value (Json, Heaviest = Natural (Id));
                  End_Array (Json);
               end;
            end loop;
            End_Array (Json);
            End_Object (Json);
            return True;
         end;
   end;

   procedure Join (Name : Str_UTF8; Socket : Connection_Id; Joined : in out Boolean) is
      begin
         World.Add (Name, Socket, Joined);
      end;

   procedure Steer (Socket : Connection_Id; X, Y : Long_Float) is
      begin
         World.Steer (Socket, X, Y);
      end;

   procedure Respawn (Socket : Connection_Id) is
      begin
         World.Respawn (Socket);
      end;

   procedure Leave (Socket : Connection_Id) is
      begin
         World.Remove (Socket);
      end;

   procedure Broadcast (Scratch : in out Buffer) is
      Socket : Connection_Id;
      begin
         for Id in Player_Id loop
            Clear (Scratch);
            if World.View (Id, Scratch, Socket) then
               Sparrow.Http.Send (Socket, Str_UTF8 (Content (Scratch)));
            end if;
         end loop;
      end;

   task Ticker is
      entry Start;
      entry Stop;
   end;

   task body Ticker is
      Next    : Time;
      Scratch : aliased Buffer;
      begin
         select
            accept Start;
         or
            terminate;
         end select;
         Next := Clock;
         loop
            select
               accept Stop;
               exit;
            or
               delay Next - Clock;
               World.Step (TICK_SECONDS);
               Broadcast (Scratch);
               Next := Next + TICK;
            end select;
         end loop;
      end;

   procedure Start is
      begin
         Ticker.Start;
      end;

   procedure Stop is
      begin
         Ticker.Stop;
      end;

end;
