with Checks;

package body Sparrow.IO_Checks is

   use IO;

   procedure Sockets is
      PORT                     : constant Port_Number := 18_473;
      Listener, Client, Served : Descriptor;
      Failure                  : Error;
      Address                  : IP_Address;
      Valid                    : Boolean;
      Loop_One                 : Poller;
      Wake                     : Waker;
      Found                    : Event_Array (1..8);
      Count                    : Natural;
      Got                      : Integer;
      Bytes                    : Str (1..64);
      Ready                    : Boolean;
      Now                      : Unix_Seconds;
      Before, After            : Milliseconds;

      function Seen (Item : Descriptor; Readable : Boolean := True) return Boolean
         is (for some Each of Found (1..Count) => Each.Item = Item and then Each.Readable = Readable);
         begin
            Prepare_Networking (Ready);
            Checks.Check (Ready, "networking ready");

            Parse_Address ("127.0.0.1", Address, Valid);
            Checks.Check (Valid and then Address = LOOPBACK, "parse address");
            Parse_Address ("256.1.1.1", Address, Valid);
            Checks.Check (not Valid, "parse address out of range");
            Parse_Address ("1.2.3", Address, Valid);
            Checks.Check (not Valid, "parse address too short");
            Resolve ("localhost", Address, Valid);
            Checks.Check (Valid and then Address in LOOPBACK | LOOPBACK_IPV6, "resolve localhost");
            Resolve ("::1", Address, Valid);
            Checks.Check (Valid and then Address = LOOPBACK_IPV6, "resolve an IPv6 literal");
            Resolve ("no-such-host.invalid", Address, Valid);
            Checks.Check (not Valid, "resolve unknown host");
            declare
               Every : Address_List (1..8);
               Count : Natural;
            begin
               Resolve_All ("localhost", Every, Count);
               Checks.Check (Count in 1..2 and then (for all Index in 1..Count => Every (Index) in LOOPBACK | LOOPBACK_IPV6)
                  and then (Count = 1 or else Every (1) /= Every (2)), "resolve every address of localhost, once each");
               Resolve_All ("192.0.2.1", Every, Count);
               Checks.Check (Count = 1 and then Image (Every (1)) = "192.0.2.1", "resolve every address of a literal");
               Resolve_All ("no-such-host.invalid", Every, Count);
               Checks.Check (Count = 0, "resolve every address of an unknown host");
            end;

            Read_Clock (Now);
            Checks.Check (Now > 1_700_000_000, "wall clock");
            Read_Monotonic (Before);
            Sleep (30);
            Read_Monotonic (After);
            Checks.Check (After - Before in 20..200, "monotonic clock and sleep");
            Checks.Check (Sparrow.Environment ("SPARROW_NO_SUCH_VARIABLE", "fallback") = "fallback", "environment default");
            Checks.Check (Sparrow.Environment ("PATH")'Length > 0, "environment value");

            Connect (LOOPBACK, PORT, Client, Failure);
            Checks.Check (Client = NO_DESCRIPTOR and then Failure.Kind = Connection_Refused, "connect refused");
            Checks.Check (Message (Failure)'Length > 0, "failure message");

            Open_Listener (LOOPBACK, PORT, Listener, Failure);
            Checks.Check (Succeeded (Failure), "open listener");
            Accept_Client (Listener, Served, Failure);
            Checks.Check (Failure.Kind = Would_Block, "accept with nobody waiting");

            Open (Loop_One, Failure);
            Checks.Check (Succeeded (Failure) and then Is_Open (Loop_One), "open poller");
            Open (Wake, Failure);
            Checks.Check (Succeeded (Failure), "open waker");
            Watch (Loop_One, Listener);
            Watch (Loop_One, Watched_End (Wake));

            Wait (Loop_One, Found, 0, Count);
            Checks.Check (Count = 0, "nothing ready");

            Signal (Wake);
            Wait (Loop_One, Found, 1000, Count);
            Checks.Check (Count = 1 and then Seen (Watched_End (Wake)), "waker wakes");
            Drain (Wake);
            Wait (Loop_One, Found, 0, Count);
            Checks.Check (Count = 0, "waker drained");

            Connect (LOOPBACK, PORT, Client, Failure, Timeout => 2000);
            Checks.Check (Succeeded (Failure), "connect");
            Wait (Loop_One, Found, 1000, Count);
            Checks.Check (Seen (Listener), "listener readable");
            Accept_Client (Listener, Served, Failure);
            Checks.Check (Succeeded (Failure), "accept");
            Watch (Loop_One, Served, (Readable => True, Writable => True));
            Wait (Loop_One, Found, 1000, Count);
            Checks.Check ((for some Each of Found (1..Count) => Each.Item = Served and then Each.Writable), "new socket writable");

            Send (Client, "ping", Got, Failure);
            Checks.Check (Got = 4, "send");
            Wait (Loop_One, Found, 1000, Count);
            Checks.Check (Seen (Served), "served socket readable");
            Receive (Served, Bytes, Got, Failure);
            Checks.Check (Got = 4 and then Bytes (1..4) = "ping", "receive");
            Receive (Served, Bytes, Got, Failure);
            Checks.Check (Got = -1 and then Failure.Kind = Would_Block, "receive would block");

            Send_Pair (Served, "head:", "content", Got, Failure);
            Checks.Check (Got = 12, "send pair");
            Receive (Client, Bytes, Got, Failure);
            Checks.Check (Got = 12 and then Bytes (1..12) = "head:content", "receive pair");
            Send_Pair (Served, "only", "", Got, Failure);
            Checks.Check (Got = 4, "send pair with no content");
            Receive (Client, Bytes, Got, Failure);   -- left unread, closing would reset the connection

            Close (Client);
            -- Other edges (the send buffer draining) may come first: wait for the close itself, a second at most.
            declare
               Closed_Seen : Boolean := False;
            begin
               for Attempt in 1..20 loop
                  Wait (Loop_One, Found, 50, Count);
                  Closed_Seen := (for some Each of Found (1..Count) => Each.Item = Served and then Each.Closed);
                  exit when Closed_Seen;
               end loop;
               Checks.Check (Closed_Seen, "peer close is seen");
            end;
            Receive (Served, Bytes, Got, Failure);
            Checks.Check (Got = 0, "end of stream");
            -- The first send after the close draws the peer's reset; a later one fails on it once it has arrived.
            for Attempt in 1..100 loop
               Send (Served, "x", Got, Failure);
               exit when Got = -1;
               Sleep (10);
            end loop;
            Checks.Check (Got = -1 and then Failure.Kind = Connection_Closed, "send to a closed peer is a value, not a signal");

            Unwatch (Loop_One, Served);
            Close (Served);
            Close (Listener);
            Close (Wake);
            Close (Loop_One);
            Checks.Check (not Is_Open (Loop_One) and then not Is_Open (Wake), "closed");
         end;

   procedure Addresses is
      Listener, Client, Served : Descriptor;
      Failure                  : Error;
      Address                  : IP_Address;
      Valid                    : Boolean;
      begin
         Checks.Check (Image (IPv4 (192, 168, 0, 1)) = "192.168.0.1" and then Image (ANY_IPV4) = "0.0.0.0",
            "address images");

         -- IPv6 text: every form RFC 4291 allows is read, the RFC 5952 form is written.
         declare
            function Canonical (Text : Str) return Str is
               Parsed : IP_Address;
               Good   : Boolean;
               begin
                  Parse_Address (Text, Parsed, Good);
                  return (if Good then Image (Parsed) else "invalid");
               end;
         begin
            Checks.Check (Canonical ("::") = "::" and then Canonical ("::1") = "::1" and then Canonical ("1::") = "1::",
               "IPv6: the shortest forms");
            Checks.Check (Canonical ("2001:DB8:0:0:0:0:0:1") = "2001:db8::1", "IPv6: lower case, longest zero run compressed");
            Checks.Check (Canonical ("2001:db8:0:1:0:0:0:1") = "2001:db8:0:1::1", "IPv6: the longer zero run is the one compressed");
            Checks.Check (Canonical ("2001:db8:0:0:1:0:0:1") = "2001:db8::1:0:0:1", "IPv6: the first of two equal runs");
            Checks.Check (Canonical ("2001:db8:0:1:1:1:1:1") = "2001:db8:0:1:1:1:1:1",
               "IPv6: a single zero group is not compressed");
            Checks.Check (Canonical ("0001:0db8::00ff") = "1:db8::ff", "IPv6: leading zeros dropped");
            Checks.Check (Canonical ("::ffff:192.0.2.1") = "::ffff:192.0.2.1"
               and then Canonical ("64:ff9b::192.0.2.1") = "64:ff9b::c000:201", "IPv6: an embedded dotted quad");
            Checks.Check (Canonical ("[2001:db8::1]") = "2001:db8::1", "IPv6: brackets");
            Checks.Check (Canonical ("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff") = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff",
               "IPv6: the longest image");
            for Bad in 1..18 loop
               declare
                  TEXT : constant Str :=
                     (case Bad is
                       when 1  => "1:2:3:4:5:6:7:8:9", when 2  => ":::",     when 3  => "1:::2",
                       when 4  => "1::2::3",           when 5  => "12345::", when 6  => "1:2:3:4:5:6:7",
                       when 7  => ":1::",              when 8  => "1::2:",   when 9  => "fe80::1%eth0",
                       when 10 => "[::1",              when 11 => "::1]",    when 12 => "[1.2.3.4]",
                       when 13 => "g::1",              when 14 => "::1.2.3", when 15 => "1:2:3:4:5:6:7:1.2.3.4",
                       when 16 => "01.2.3.4",          when 17 => "1.2.3.04", when others => "");
               begin
                  Checks.Check (Canonical (TEXT) = "invalid", Str'("malformed address refused: [") & TEXT & "]");
               end;
            end loop;
            Checks.Check (Canonical ("1:2:3:4:5:6:1.2.3.4") = "1:2:3:4:5:6:102:304", "IPv6: a full address ending in a quad");
            Parse_Address ("::ffff:10.1.2.3", Address, Valid);
            Checks.Check (Unmapped (Address) = IPv4 (10, 1, 2, 3)
               and then Unmapped (LOOPBACK_IPV6) = LOOPBACK_IPV6, "mapped IPv4 addresses");
            Checks.Check (Is_Any (ANY_IPV6) and then not Is_Any (LOOPBACK),
               "unspecified addresses");
         end;

         -- A dual-stack listener on :: takes clients of both families and reports an IPv4 client as IPv4.
         declare
            BOTH_PORT : constant Port_Number := 18_478;
            Peer      : IP_Address;
         begin
            Open_Listener (ANY_IPV6, BOTH_PORT, Listener, Failure, Share_Port => False);
            Checks.Check (Succeeded (Failure), "open a dual-stack listener");
            Connect (LOOPBACK_IPV6, BOTH_PORT, Client, Failure, Timeout => 2000);
            Checks.Check (Succeeded (Failure), "connect over IPv6");
            Sleep (20);
            Accept_Client (Listener, Served, Peer, Failure);
            Checks.Check (Succeeded (Failure) and then Peer = LOOPBACK_IPV6, "an IPv6 client is seen as ::1");
            Close (Served);
            Close (Client);
            Connect (LOOPBACK, BOTH_PORT, Client, Failure, Timeout => 2000);
            Checks.Check (Succeeded (Failure), "connect over IPv4 to the dual-stack listener");
            Sleep (20);
            Accept_Client (Listener, Served, Peer, Failure);
            Checks.Check (Succeeded (Failure) and then Peer = LOOPBACK and then Image (Peer) = "127.0.0.1",
               "an IPv4 client of a dual-stack listener is seen as IPv4");
            Close (Served);
            Close (Client);
            Close (Listener);
         end;
      end;

end;
