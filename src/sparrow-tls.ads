with System;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Tls is

  pragma Dynamic_Library ("libssl.so.3", "libssl.so", "libssl-3-x64.dll", "libssl.3.dylib", "libcrypto.so.3", "libcrypto.so");

  type Socket_Handle    is range -1..2 ** 63 - 1;
  type Protocol_Version is (Tls_1_2, Tls_1_3);
  type Verification     is (Full, Chain_Only, Nothing);
  type Outcome          is (Done, Want_Read, Want_Write, Closed, Failed);
  type Context          is limited private;
  type Session          is limited private;

  -------------
  -- Context --
  -------------

  procedure Open_Server (This             : in out Context;
                         Certificate_File : Str;
                         Key_File         : Str;
                         Minimum_Version  : Protocol_Version := Tls_1_2;
                         Offer_Http_2     : Boolean          := True);

  procedure Open_Client (This            : in out Context;
                         Verify          : Verification     := Full;
                         Trust_File      : Str              := "";
                         Minimum_Version : Protocol_Version := Tls_1_2);

  procedure Close        (This : in out Context);
  function  Is_Open      (This : Context) return Boolean;
  function  Last_Failure (This : Context) return Str;

  -------------
  -- Session --
  -------------

  procedure Start_Server (This : in out Session; Using : Context; Socket : Socket_Handle);
  procedure Start_Client (This : in out Session; Using : Context; Socket : Socket_Handle; Host_Name : Str);
  procedure Handshake    (This : in out Session; Result : in out Outcome);
  procedure Receive      (This : in out Session; Into : in out Str; Count : in out Natural; Result : in out Outcome);
  procedure Send         (This : in out Session; From : Str; Count : in out Natural; Result : in out Outcome);
  procedure Shut_Down    (This : in out Session; Result : in out Outcome);
  procedure Free         (This : in out Session);

  function Is_Active           (This : Session) return Boolean;
  function Has_Pending         (This : Session) return Boolean;
  function Negotiated_Version  (This : Session) return Protocol_Version;
  function Negotiated_Protocol (This : Session) return Str;
  function Last_Failure        (This : Session) return Str;

private

  use type System.Address;

  FAILURE_LENGTH : constant := 200;

  subtype Failure_Text is Str (1..FAILURE_LENGTH);

  type Context is limited record
      Handle         : System.Address                  := System.Null_Address;
      Verify         : Verification                    := Full;
      Failure        : Failure_Text                    := (others => ' ');
      Failure_Length : Natural range 0..FAILURE_LENGTH := 0;
    end record;

  type Session is limited record
      Handle         : System.Address                  := System.Null_Address;
      Failure        : Failure_Text                    := (others => ' ');
      Failure_Length : Natural range 0..FAILURE_LENGTH := 0;
    end record;

  function Is_Open   (This : Context) return Boolean is (This.Handle /= System.Null_Address);
  function Is_Active (This : Session) return Boolean is (This.Handle /= System.Null_Address);

end;
