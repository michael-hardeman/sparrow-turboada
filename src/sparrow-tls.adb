with Interfaces;      use Interfaces;
with Interfaces.C;
with System;
with Sparrow.Strings; use Sparrow.Strings;

package body Sparrow.Tls is

  use Interfaces.C;

  SSL_FILETYPE_PEM               : constant := 1;
  SSL_VERIFY_NONE                : constant := 0;
  SSL_VERIFY_PEER                : constant := 1;
  SSL_CTRL_MODE                  : constant := 33;
  SSL_CTRL_SET_TLSEXT_HOSTNAME   : constant := 55;
  SSL_CTRL_SET_MIN_PROTO_VERSION : constant := 123;
  SSL_MODE_PARTIAL_WRITE         : constant := 1;
  SSL_MODE_MOVING_WRITE_BUFFER   : constant := 2;
  SSL_OP_IGNORE_UNEXPECTED_EOF   : constant := 2 ** 7;
  TLS1_2_VERSION                 : constant := 16#0303#;
  TLS1_3_VERSION                 : constant := 16#0304#;
  SSL_ERROR_WANT_READ            : constant := 2;
  SSL_ERROR_WANT_WRITE           : constant := 3;
  SSL_ERROR_ZERO_RETURN          : constant := 6;
  SSL_TLSEXT_ERR_OK              : constant := 0;
  SSL_TLSEXT_ERR_NOACK           : constant := 3;
  OPENSSL_NPN_NEGOTIATED         : constant := 1;
  DETAIL_LENGTH                  : constant := 160;
  MAX_FILE_NAME                  : constant := 4096;
  MAX_PROTOCOL                   : constant := 255;
  NEVER_STARTED                  : constant Str := "the TLS session was never started";

  SERVER_PROTOCOLS : aliased constant Str := (char'Val (2), 'h', '2', char'Val (8), 'h', 't', 't', 'p', '/', '1', '.', '1');

  type Alpn_Callback is access function (Session        : System.Address;
                                         Chosen         : access System.Address;
                                         Chosen_Length  : access unsigned_char;
                                         Offered        : System.Address;
                                         Offered_Length : unsigned;
                                         Argument       : System.Address) return int with Convention => C;

  -------------
  -- Imports --
  -------------

  function TLS_Server_Method return System.Address with Import, Convention => C, External_Name => "TLS_server_method";
  function TLS_Client_Method return System.Address with Import, Convention => C, External_Name => "TLS_client_method";
  function ERR_Get_Error     return unsigned_long  with Import, Convention => C, External_Name => "ERR_get_error";

  function SSL_CTX_New                      (Context : System.Address) return System.Address
    with Import, Convention => C, External_Name => "SSL_CTX_new";
  function SSL_CTX_Check_Private_Key        (Context : System.Address) return int
    with Import, Convention => C, External_Name => "SSL_CTX_check_private_key";
  function SSL_CTX_Set_Default_Verify_Paths (Context : System.Address) return int
    with Import, Convention => C, External_Name => "SSL_CTX_set_default_verify_paths";
  function SSL_CTX_Set_Options              (Context : System.Address; Options : Unsigned_64) return Unsigned_64
    with Import, Convention => C, External_Name => "SSL_CTX_set_options";
  function SSL_CTX_Ctrl                     (Context : System.Address; Command : int; Number : long; Pointer : System.Address)
                                             return long
    with Import, Convention => C, External_Name => "SSL_CTX_ctrl";
  function SSL_CTX_Use_Chain_File           (Context : System.Address; File : System.Address) return int
    with Import, Convention => C, External_Name => "SSL_CTX_use_certificate_chain_file";
  function SSL_CTX_Use_Key_File             (Context : System.Address; File : System.Address; Kind : int) return int
    with Import, Convention => C, External_Name => "SSL_CTX_use_PrivateKey_file";
  function SSL_CTX_Load_Verify_Locations    (Context : System.Address; File, Path : System.Address)            return int
    with Import, Convention => C, External_Name => "SSL_CTX_load_verify_locations";

  function SSL_New          (Context : System.Address)                                                   return System.Address
    with Import, Convention => C, External_Name => "SSL_new";
  function SSL_Do_Handshake (Session : System.Address)                                                   return int
    with Import, Convention => C, External_Name => "SSL_do_handshake";
  function SSL_Shutdown     (Session : System.Address)                                                   return int
    with Import, Convention => C, External_Name => "SSL_shutdown";
  function SSL_Pending      (Session : System.Address)                                                   return int
    with Import, Convention => C, External_Name => "SSL_pending";
  function SSL_Version      (Session : System.Address)                                                   return int
    with Import, Convention => C, External_Name => "SSL_version";
  function SSL_Set_Fd       (Session : System.Address; Socket : int)                                     return int
    with Import, Convention => C, External_Name => "SSL_set_fd";
  function SSL_Get_Error    (Session : System.Address; Returned : int)                                   return int
    with Import, Convention => C, External_Name => "SSL_get_error";
  function SSL_Set1_Host    (Session : System.Address; Name : System.Address)                            return int
    with Import, Convention => C, External_Name => "SSL_set1_host";
  function SSL_Read         (Session : System.Address; Into : System.Address; Count : int)               return int
    with Import, Convention => C, External_Name => "SSL_read";
  function SSL_Write        (Session : System.Address; From : System.Address; Count : int)               return int
    with Import, Convention => C, External_Name => "SSL_write";
  function SSL_Ctrl         (Session : System.Address; Command : int; Number : long; Pointer : System.Address) return long
    with Import, Convention => C, External_Name => "SSL_ctrl";

  function SSL_Select_Next_Proto (Chosen        : access System.Address;
                                  Chosen_Length : access unsigned_char;
                                  Server        : System.Address;
                                  Server_Length : unsigned;
                                  Client        : System.Address;
                                  Client_Length : unsigned) return int
    with Import, Convention => C, External_Name => "SSL_select_next_proto";

  procedure SSL_CTX_Free               (Context : System.Address)
    with Import, Convention => C, External_Name => "SSL_CTX_free";
  procedure SSL_CTX_Set_Verify         (Context : System.Address; Mode : int; Callback : System.Address)
    with Import, Convention => C, External_Name => "SSL_CTX_set_verify";
  procedure SSL_CTX_Set_Alpn_Select_Cb (Context : System.Address; Callback : Alpn_Callback; Argument : System.Address)
    with Import, Convention => C, External_Name => "SSL_CTX_set_alpn_select_cb";
  procedure SSL_Free                   (Session : System.Address)
    with Import, Convention => C, External_Name => "SSL_free";
  procedure SSL_Set_Accept_State       (Session : System.Address)
    with Import, Convention => C, External_Name => "SSL_set_accept_state";
  procedure SSL_Set_Connect_State      (Session : System.Address)
    with Import, Convention => C, External_Name => "SSL_set_connect_state";
  procedure SSL_Get0_Alpn_Selected     (Session : System.Address; Data : in out System.Address; Length : in out unsigned)
    with Import, Convention => C, External_Name => "SSL_get0_alpn_selected";
  procedure ERR_Error_String_N         (Code : unsigned_long; Into : System.Address; Length : size_t)
    with Import, Convention => C, External_Name => "ERR_error_string_n";
  procedure ERR_Clear_Error
    with Import, Convention => C, External_Name => "ERR_clear_error";

  -------------
  -- Helpers --
  -------------

  function Version_Number (Version : Protocol_Version) return long is
    (case Version is
       when Tls_1_2 => TLS1_2_VERSION,
       when Tls_1_3 => TLS1_3_VERSION);

  function Usable (File : Str) return Boolean is
    (File'Length in 1..MAX_FILE_NAME and then (for all Symbol of File => Symbol /= NUL));

  procedure Record_Failure (Text : Str; Into : in out Failure_Text; Length : in out Natural) is
    begin
      Into             := (others => ' ');
      Length           := Natural'Min (Text'Length, Into'Length);
      Into (1..Length) := Text (Text'First..Text'First + Length - 1);
    end;

  procedure Describe (What : Str; Into : in out Failure_Text; Length : in out Natural) is
    CODE   : constant unsigned_long := ERR_Get_Error;
    Detail : aliased Str (1..DETAIL_LENGTH) := (others => NUL);
    begin
      if CODE /= 0 then ERR_Error_String_N (CODE, Detail'Address, Detail'Length); end if;
      ERR_Clear_Error;
      Record_Failure (What & (if CODE = 0 then "" else ": " & From_C (Detail'Address)), Into, Length);
    end;

  function Select_Protocol (Session        : System.Address;
                            Chosen         : access System.Address;
                            Chosen_Length  : access unsigned_char;
                            Offered        : System.Address;
                            Offered_Length : unsigned;
                            Argument       : System.Address) return int with Convention => C is
    (if SSL_Select_Next_Proto (Chosen, Chosen_Length, SERVER_PROTOCOLS'Address, SERVER_PROTOCOLS'Length,
                               Offered, Offered_Length) = OPENSSL_NPN_NEGOTIATED
     then SSL_TLSEXT_ERR_OK
     else SSL_TLSEXT_ERR_NOACK);

  --------------
  -- Contexts --
  --------------

  function New_Context (This : in out Context; Method : System.Address; Minimum : Protocol_Version) return System.Address is
    HANDLE  : constant System.Address := SSL_CTX_New (Method);
    Ignored : long;
    Options : Unsigned_64;
    begin
      This.Failure_Length := 0;
      if HANDLE = System.Null_Address then
        Describe ("cannot create a TLS context", This.Failure, This.Failure_Length);
        return System.Null_Address;
      elsif SSL_CTX_Ctrl (HANDLE, SSL_CTRL_SET_MIN_PROTO_VERSION, Version_Number (Minimum), System.Null_Address) /= 1 then
        Describe ("cannot set the minimum TLS version", This.Failure, This.Failure_Length);
        SSL_CTX_Free (HANDLE);
        return System.Null_Address;
      end if;
      Ignored := SSL_CTX_Ctrl (HANDLE, SSL_CTRL_MODE, SSL_MODE_PARTIAL_WRITE + SSL_MODE_MOVING_WRITE_BUFFER,
                               System.Null_Address);
      Options := SSL_CTX_Set_Options (HANDLE, SSL_OP_IGNORE_UNEXPECTED_EOF);
      return HANDLE;
    end;

  procedure Open_Server (This             : in out Context;
                         Certificate_File : Str;
                         Key_File         : Str;
                         Minimum_Version  : Protocol_Version := Tls_1_2;
                         Offer_Http_2     : Boolean          := True) is
    Handle : System.Address;
    begin
      if not Usable (Certificate_File) or else not Usable (Key_File) then
        Describe ("the certificate and key file names are not usable", This.Failure, This.Failure_Length);
        return;
      end if;
      Handle := New_Context (This, TLS_Server_Method, Minimum_Version);
      if Handle = System.Null_Address then return; end if;
      declare
        CERTIFICATE : aliased constant Str := To_C (Certificate_File);
        KEY         : aliased constant Str := To_C (Key_File);
      begin
        if SSL_CTX_Use_Chain_File (Handle, CERTIFICATE'Address) /= 1 then
          Describe ("cannot load the certificate " & Certificate_File, This.Failure, This.Failure_Length);
        elsif SSL_CTX_Use_Key_File (Handle, KEY'Address, SSL_FILETYPE_PEM) /= 1 then
          Describe ("cannot load the private key " & Key_File, This.Failure, This.Failure_Length);
        elsif SSL_CTX_Check_Private_Key (Handle) /= 1 then
          Describe ("the private key does not match the certificate", This.Failure, This.Failure_Length);
        else
          if Offer_Http_2 then SSL_CTX_Set_Alpn_Select_Cb (Handle, Select_Protocol'Access, System.Null_Address); end if;
          This.Handle := Handle;
          return;
        end if;
      end;
      SSL_CTX_Free (Handle);
    end;

  procedure Open_Client (This            : in out Context;
                         Verify          : Verification     := Full;
                         Trust_File      : Str              := "";
                         Minimum_Version : Protocol_Version := Tls_1_2) is
    TRUST  : aliased constant Str := To_C (Trust_File);
    Handle : System.Address;
    begin
      if Trust_File'Length > 0 and then not Usable (Trust_File) then
        Describe ("the trust file name is not usable", This.Failure, This.Failure_Length);
        return;
      end if;
      Handle := New_Context (This, TLS_Client_Method, Minimum_Version);
      if Handle = System.Null_Address then return; end if;
      if Verify = Nothing then
        SSL_CTX_Set_Verify (Handle, SSL_VERIFY_NONE, System.Null_Address);
      else
        SSL_CTX_Set_Verify (Handle, SSL_VERIFY_PEER, System.Null_Address);
        if (if Trust_File'Length = 0 then SSL_CTX_Set_Default_Verify_Paths (Handle)
            else SSL_CTX_Load_Verify_Locations (Handle, TRUST'Address, System.Null_Address)) /= 1
        then
          Describe ("cannot load the trusted roots", This.Failure, This.Failure_Length);
          SSL_CTX_Free (Handle);
          return;
        end if;
      end if;
      This.Verify := Verify;
      This.Handle := Handle;
    end;

  procedure Close (This : in out Context) is
    begin
      if This.Handle /= System.Null_Address then
        SSL_CTX_Free (This.Handle);
        This.Handle := System.Null_Address;
      end if;
    end;

  function Last_Failure (This : Context) return Str is (This.Failure (1..This.Failure_Length));
  function Last_Failure (This : Session) return Str is (This.Failure (1..This.Failure_Length));

  --------------
  -- Sessions --
  --------------

  procedure Start (This : in out Session; Using : Context; Socket : Socket_Handle) is
    HANDLE : constant System.Address := SSL_New (Using.Handle);
    begin
      This.Failure_Length := 0;
      if HANDLE = System.Null_Address then
        Describe ("cannot create a TLS session", This.Failure, This.Failure_Length);
      elsif Socket not in 0..Socket_Handle (int'Last) or else SSL_Set_Fd (HANDLE, int (Socket)) /= 1 then
        Describe ("cannot attach the TLS session to its socket", This.Failure, This.Failure_Length);
        SSL_Free (HANDLE);
      else
        This.Handle := HANDLE;
      end if;
    end;

  procedure Start_Server (This : in out Session; Using : Context; Socket : Socket_Handle) is
    begin
      Start (This, Using, Socket);
      if This.Handle /= System.Null_Address then SSL_Set_Accept_State (This.Handle); end if;
    end;

  procedure Start_Client (This : in out Session; Using : Context; Socket : Socket_Handle; Host_Name : Str) is
    NAMED : constant Boolean := Host_Name'Length > 0 and then (for all Symbol of Host_Name => Symbol /= NUL);
    NAME  : aliased Str      := To_C (if NAMED then Host_Name else "");
    begin
      Start (This, Using, Socket);
      if This.Handle = System.Null_Address then
        return;
      elsif Using.Verify = Full and then (not NAMED or else SSL_Set1_Host (This.Handle, NAME'Address) /= 1) then
        Describe ("no usable host name to verify the certificate against", This.Failure, This.Failure_Length);
        SSL_Free (This.Handle);
        This.Handle := System.Null_Address;
        return;
      end if;
      if NAMED and then SSL_Ctrl (This.Handle, SSL_CTRL_SET_TLSEXT_HOSTNAME, 0, NAME'Address) /= 1 then
        ERR_Clear_Error;
      end if;
      SSL_Set_Connect_State (This.Handle);
    end;

  function Started (This : in out Session) return Boolean is
    begin
      if This.Handle = System.Null_Address then
        Record_Failure (NEVER_STARTED, This.Failure, This.Failure_Length);
        return False;
      end if;
      ERR_Clear_Error;
      return True;
    end;

  procedure Classify (This : in out Session; Returned : int; What : Str; Result : in out Outcome) is
    CODE : constant int := SSL_Get_Error (This.Handle, Returned);
    begin
      case CODE is
        when SSL_ERROR_WANT_READ   => Result := Want_Read;
        when SSL_ERROR_WANT_WRITE  => Result := Want_Write;
        when SSL_ERROR_ZERO_RETURN => Result := Closed;
        when others                =>
          Describe (What, This.Failure, This.Failure_Length);
          Result := Failed;
      end case;
      if Result /= Failed then ERR_Clear_Error; end if;
    end;

  procedure Finish (This     : in out Session;
                    Returned : int;
                    Limit    : Natural;
                    What     : Str;
                    Count    : in out Natural;
                    Result   : in out Outcome) is
    begin
      if Returned > 0 and then Natural (Returned) <= Limit then
        Count  := Natural (Returned);
        Result := Done;
      else
        Classify (This, Returned, What, Result);
      end if;
    end;

  procedure Handshake (This : in out Session; Result : in out Outcome) is
    Returned : int;
    begin
      if not Started (This) then
        Result := Failed;
      else
        Returned := SSL_Do_Handshake (This.Handle);
        if Returned = 1 then Result := Done; else Classify (This, Returned, "TLS handshake failed", Result); end if;
      end if;
    end;

  procedure Receive (This : in out Session; Into : in out Str; Count : in out Natural; Result : in out Outcome) is
    begin
      Count := 0;
      if not Started (This) then
        Result := Failed;
      else
        Finish (This, SSL_Read (This.Handle, Into (Into'First)'Address, int (Into'Length)), Into'Length,
                "TLS read failed", Count, Result);
      end if;
    end;

  procedure Send (This : in out Session; From : Str; Count : in out Natural; Result : in out Outcome) is
    begin
      Count := 0;
      if not Started (This) then
        Result := Failed;
      else
        Finish (This, SSL_Write (This.Handle, From (From'First)'Address, int (From'Length)), From'Length,
                "TLS write failed", Count, Result);
      end if;
    end;

  procedure Shut_Down (This : in out Session; Result : in out Outcome) is
    Returned : int;
    begin
      if not Started (This) then
        Result := Failed;
      else
        Returned := SSL_Shutdown (This.Handle);
        if Returned >= 0 then Result := Done; else Classify (This, Returned, "TLS shutdown failed", Result); end if;
      end if;
    end;

  procedure Free (This : in out Session) is
    begin
      if This.Handle /= System.Null_Address then
        SSL_Free (This.Handle);
        This.Handle := System.Null_Address;
      end if;
    end;

  function Has_Pending (This : Session) return Boolean is
    (This.Handle /= System.Null_Address and then SSL_Pending (This.Handle) > 0);

  function Negotiated_Version (This : Session) return Protocol_Version is
    (if SSL_Version (This.Handle) >= TLS1_3_VERSION then Tls_1_3 else Tls_1_2);

  function Negotiated_Protocol (This : Session) return Str is
    Data   : System.Address;
    Length : unsigned;
    begin
      SSL_Get0_Alpn_Selected (This.Handle, Data, Length);
      if Data = System.Null_Address or else Length = 0 or else Length > MAX_PROTOCOL then return ""; end if;
      declare
        NAME : Str (1..Natural (Length)) with Import, Address => Data;
      begin
        return NAME;
      end;
    end;

end;
