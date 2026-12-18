(* Client and server TLS 1.3 / TLS 1.2 configuration builders, DoS limits,
   dynamic SNI/ALPN identity selection, mTLS policies, and opt-in NSS
   `SSLKEYLOGFILE` diagnostic hooks.

   Area: Networking and protocols

   See also: `TLS_TYPES`, `TLS_SESSION`, `TLS_ENGINE`, `TLS`, `TLS_LOOP` *)
signature TLS_CONFIG =
sig
  (* Adversarial memory and protocol control-plane bounds enforced by `TlsEngine`. *)
  type limits = {
    maxHandshakeBytes : int,
    maxCertChainBytes : int,
    maxCertChainLen : int,
    maxFragmentLen : int,
    maxEmptyRecords : int,
    maxSessionTickets : int,
    maxKeyUpdates : int,
    maxEarlyDataBytes : int,
    pkiLimits : PkiConfig.limits
  }

  (* Context supplied to custom certificate verification hooks. *)
  type verify_context = {
    chain : X509.certificate list,
    serverName : string option,
    verifyTime : DateTime.instant,
    ocspResponse : Word8Vector.vector option,
    sctList : Word8Vector.vector option,
    trustStore : PkiTrustStore.store
  }

  (* Server `CertificateRequest` hints passed to a client's dynamic mTLS identity selector. *)
  type client_cert_request = {
    certificateAuthorities : PkiName.name list,
    signatureSchemes : TlsTypes.sig_scheme list
  }

  (* Server identity bundle (private key, certificate chain, and optional stapled OCSP/SCTs). *)
  type server_identity = {
    identity : Pki.tls_identity,
    ocspStaple : Word8Vector.vector option,
    sctList : Word8Vector.vector option
  }

  (* Parsed `ClientHello` summary handed to server SNI/ALPN identity selectors. *)
  type client_hello_info = {
    serverName : string option,
    alpnProtocols : string list,
    supportedVersions : TlsTypes.version list,
    cipherSuites : Word16.word list,
    namedGroups : Word16.word list,
    signatureSchemes : Word16.word list
  }

  (* Server mutual TLS (mTLS) client certificate enforcement policy. *)
  datatype client_auth_mode =
      NoClientAuth
    | RequestClientCert
    | RequireAnyClientCert
    | VerifyClientCertIfGiven
    | RequireAndVerifyClientCert

  (* Read-only view of all client configuration fields (for protocol engines and inspection). *)
  type client_view = {
    minVersion : TlsTypes.version,
    maxVersion : TlsTypes.version,
    cipherSuites : TlsTypes.cipher_suite list,
    namedGroups : TlsTypes.named_group list,
    signatureSchemes : TlsTypes.sig_scheme list,
    alpnProtocols : string list,
    serverName : string option,
    trustStore : PkiTrustStore.store,
    selectClientIdentity : client_cert_request -> Pki.tls_identity option,
    sessionCache : TlsSession.client_cache option,
    enableEarlyData : bool,
    requestOcspStaple : bool,
    requestSct : bool,
    ctLogs : PkiCt.ct_log list,
    requireCtScts : int,
    spkiPinsSha256 : Word8Vector.vector list,
    revocationMode : PkiVerify.revocation_mode,
    crls : X509Crl.crl list,
    allowCommonNameFallback : bool,
    minRsaBits : int,
    requireExtendedMasterSecret : bool,
    requireCloseNotify : bool,
    verifyCertificate : (verify_context -> PkiVerify.verify_result) option,
    insecureSkipVerify : bool,
    recordSizeLimit : int option,
    middleboxCompat : bool,
    rng : CryptoRandom.source,
    clock : unit -> DateTime.instant,
    keyLog : (string -> unit) option,
    limits : limits
  }

  (* Read-only view of all server configuration fields (for protocol engines and inspection). *)
  type server_view = {
    minVersion : TlsTypes.version,
    maxVersion : TlsTypes.version,
    cipherSuites : TlsTypes.cipher_suite list,
    namedGroups : TlsTypes.named_group list,
    signatureSchemes : TlsTypes.sig_scheme list,
    selectIdentity : client_hello_info -> server_identity option,
    alpnProtocols : string list,
    selectAlpn : ({serverName : string option, offered : string list} -> string option) option,
    requireAlpn : bool,
    clientAuth : client_auth_mode,
    clientTrustStore : PkiTrustStore.store,
    clientCaNames : PkiName.name list option,
    verifyClientCertificate : (verify_context -> PkiVerify.verify_result) option,
    ticketKeyRing : TlsSession.ticket_key_ring option,
    sessionTicketsPerConn : int,
    sessionCache : TlsSession.server_session_cache option,
    maxEarlyDataBytes : int,
    antiReplay : TlsSession.anti_replay option,
    preferServerCipherOrder : bool,
    requireExtendedMasterSecret : bool,
    requireCloseNotify : bool,
    recordSizeLimit : int option,
    middleboxCompat : bool,
    rng : CryptoRandom.source,
    clock : unit -> DateTime.instant,
    keyLog : (string -> unit) option,
    limits : limits
  }

  (* Opaque client TLS configuration. *)
  type client_config

  (* Opaque server TLS configuration. *)
  type server_config

  (* Default safe adversarial DoS limits (64 KiB handshake/cert chain, 16 KiB fragments, 32 empty records, 8 tickets, 32 key updates).

     Example: `#maxFragmentLen TlsConfig.defaultLimits = 16384` *)
  val defaultLimits : limits

  (* ---- Client Builders ---- *)

  (* `client {trustStore}` creates a secure default client configuration (TLS 1.2..1.3, WebPKI verification, OCSP stapling requested). *)
  val client : {trustStore : PkiTrustStore.store} -> client_config

  (* `clientSystem ()` creates a client configuration using the host operating system's trusted root CAs (`PkiTrustStore.loadSystem ()`). *)
  val clientSystem : unit -> client_config

  (* `withClientVersions (minV, maxV) cfg` restricts the client's supported protocol version range. *)
  val withClientVersions : TlsTypes.version * TlsTypes.version -> client_config -> client_config

  (* `withClientTls13Only cfg` restricts the client strictly to TLS 1.3. *)
  val withClientTls13Only : client_config -> client_config

  (* `withClientSuites suites cfg` sets the client's offered cipher suite list. *)
  val withClientSuites : TlsTypes.cipher_suite list -> client_config -> client_config

  (* `withClientGroups groups cfg` sets the client's offered `NamedGroup` preference order. *)
  val withClientGroups : TlsTypes.named_group list -> client_config -> client_config

  (* `withClientSigSchemes schemes cfg` sets the client's offered `SignatureScheme` preference order. *)
  val withClientSigSchemes : TlsTypes.sig_scheme list -> client_config -> client_config

  (* `withClientAlpn protos cfg` sets the client's ALPN protocol list (e.g. `["h2", "http/1.1"]`). *)
  val withClientAlpn : string list -> client_config -> client_config

  (* `withClientServerName sniOpt cfg` sets or clears an explicit SNI / verification server name override. *)
  val withClientServerName : string option -> client_config -> client_config

  (* `withClientIdentity id cfg` configures a static mTLS client certificate and private key. *)
  val withClientIdentity : Pki.tls_identity -> client_config -> client_config

  (* `withClientIdentitySelector f cfg` configures a dynamic mTLS client certificate selector invoked on `CertificateRequest`. *)
  val withClientIdentitySelector : (client_cert_request -> Pki.tls_identity option) -> client_config -> client_config

  (* `withClientSessionCache cacheOpt cfg` attaches or removes a resumable session ticket cache. *)
  val withClientSessionCache : TlsSession.client_cache option -> client_config -> client_config

  (* `withClientEarlyData enable cfg` enables or disables opt-in TLS 1.3 0-RTT early data (default `false`). *)
  val withClientEarlyData : bool -> client_config -> client_config

  (* `withClientOcspStapling req cfg` sets whether the client sends `status_request` (default `true`). *)
  val withClientOcspStapling : bool -> client_config -> client_config

  (* `withClientCt {logs, requireScts} cfg` configures Certificate Transparency log keys and minimum distinct valid SCT count. *)
  val withClientCt : {logs : PkiCt.ct_log list, requireScts : int} -> client_config -> client_config

  (* `withClientSpkiPins pins cfg` configures required SPKI SHA-256 certificate pins. *)
  val withClientSpkiPins : Word8Vector.vector list -> client_config -> client_config

  (* `withClientRevocation {mode, crls} cfg` sets client revocation mode (`NoRevocation`, `StapledOcspOnly`, `SoftFail`, `HardFail`) and CRLs. *)
  val withClientRevocation : {mode : PkiVerify.revocation_mode, crls : X509Crl.crl list} -> client_config -> client_config

  (* `withClientRequireEms req cfg` sets whether TLS 1.2 Extended Master Secret (RFC 7627) is mandatory (default `true`). *)
  val withClientRequireEms : bool -> client_config -> client_config

  (* `withClientRequireCloseNotify req cfg` sets whether peer EOF without `close_notify` raises `UnexpectedEof` (default `false`). *)
  val withClientRequireCloseNotify : bool -> client_config -> client_config

  (* `withClientVerifier fOpt cfg` sets a custom server certificate verification callback overriding default `PkiVerify`. *)
  val withClientVerifier : (verify_context -> PkiVerify.verify_result) option -> client_config -> client_config

  (* `withClientInsecureSkipVerify skip cfg` disables server certificate verification (development and testing only; default `false`). *)
  val withClientInsecureSkipVerify : bool -> client_config -> client_config

  (* `withClientRecordSizeLimit limOpt cfg` configures RFC 8449 `record_size_limit` (`64..16384`). *)
  val withClientRecordSizeLimit : int option -> client_config -> client_config

  (* `withClientMiddleboxCompat compat cfg` enables or disables RFC 8446 Appendix D.4 middlebox compatibility (default `true`). *)
  val withClientMiddleboxCompat : bool -> client_config -> client_config

  (* `withClientRng rng cfg` sets the client's cryptographic randomness source (`OsRandom` or deterministic `Drbg`). *)
  val withClientRng : CryptoRandom.source -> client_config -> client_config

  (* `withClientClock clk cfg` sets the client's explicit UTC wall-clock source for certificate/OCSP/ticket validity. *)
  val withClientClock : (unit -> DateTime.instant) -> client_config -> client_config

  (* `withClientKeyLog logOpt cfg` attaches an opt-in NSS `SSLKEYLOGFILE` diagnostic callback. *)
  val withClientKeyLog : (string -> unit) option -> client_config -> client_config

  (* `withClientLimits lim cfg` overrides the client's adversarial DoS bounds. *)
  val withClientLimits : limits -> client_config -> client_config

  (* `inspectClient cfg` returns the read-only `client_view` of `cfg`. *)
  val inspectClient : client_config -> client_view

  (* `validateClient cfg` checks `cfg` for invalid version ranges, empty suites/groups, or invalid limits.

     Raises: `TlsError.Error` (`InvalidConfig`) on configuration errors. *)
  val validateClient : client_config -> unit

  (* ---- Server Builders ---- *)

  (* `staticIdentity id` wraps a `Pki.tls_identity` into a `server_identity` with no stapled OCSP or SCTs. *)
  val staticIdentity : Pki.tls_identity -> server_identity

  (* `sniMap {default, hosts}` builds an SNI selector mapping lowercase/IDN hostnames (and optional wildcard keys) to `server_identity` values. *)
  val sniMap : {default : server_identity option, hosts : (string * server_identity) list} -> (client_hello_info -> server_identity option)

  (* `server {identity}` creates a secure default server configuration serving a single static `Pki.tls_identity`. *)
  val server : {identity : Pki.tls_identity} -> server_config

  (* `serverDynamic {selectIdentity}` creates a server configuration selecting identities dynamically per `ClientHello` (SNI/ALPN/ACME). *)
  val serverDynamic : {selectIdentity : client_hello_info -> server_identity option} -> server_config

  (* `withServerIdentity id cfg` replaces the server's identity selector with a single `server_identity` (including optional OCSP staple / SCTs). *)
  val withServerIdentity : server_identity -> server_config -> server_config

  (* `withServerVersions (minV, maxV) cfg` restricts the server's supported protocol version range. *)
  val withServerVersions : TlsTypes.version * TlsTypes.version -> server_config -> server_config

  (* `withServerTls13Only cfg` restricts the server strictly to TLS 1.3. *)
  val withServerTls13Only : server_config -> server_config

  (* `withServerSuites suites cfg` sets the server's supported cipher suite preference order. *)
  val withServerSuites : TlsTypes.cipher_suite list -> server_config -> server_config

  (* `withServerGroups groups cfg` sets the server's supported key-exchange groups. *)
  val withServerGroups : TlsTypes.named_group list -> server_config -> server_config

  (* `withServerSigSchemes schemes cfg` sets the server's supported signature schemes. *)
  val withServerSigSchemes : TlsTypes.sig_scheme list -> server_config -> server_config

  (* `withServerAlpn protos cfg` sets the server's ordered ALPN protocol list (e.g. `["h2", "http/1.1"]`). *)
  val withServerAlpn : string list -> server_config -> server_config

  (* `withServerAlpnSelector fOpt cfg` installs a dynamic ALPN selection callback. *)
  val withServerAlpnSelector : ({serverName : string option, offered : string list} -> string option) option -> server_config -> server_config

  (* `withServerRequireAlpn req cfg` causes the server to abort with `no_application_protocol` (120) when no ALPN matches. *)
  val withServerRequireAlpn : bool -> server_config -> server_config

  (* `withServerClientAuth {mode, trustStore, caNames} cfg` configures mTLS client certificate authentication. *)
  val withServerClientAuth : {
    mode : client_auth_mode,
    trustStore : PkiTrustStore.store,
    caNames : PkiName.name list option
  } -> server_config -> server_config

  (* `withServerClientVerifier fOpt cfg` overrides default mTLS client certificate verification. *)
  val withServerClientVerifier : (verify_context -> PkiVerify.verify_result) option -> server_config -> server_config

  (* `withServerTicketKeyRing ringOpt cfg` configures the server's rotating stateless session ticket key ring. *)
  val withServerTicketKeyRing : TlsSession.ticket_key_ring option -> server_config -> server_config

  (* `withServerSessionTickets n cfg` sets how many TLS 1.3 `NewSessionTicket` messages the server sends after handshake (`0..8`, default `2`). *)
  val withServerSessionTickets : int -> server_config -> server_config

  (* `withServerSessionCache cacheOpt cfg` attaches a server-side TLS 1.2 `session_id` cache. *)
  val withServerSessionCache : TlsSession.server_session_cache option -> server_config -> server_config

  (* `withServerEarlyData {maxBytes, antiReplay} cfg` enables opt-in server TLS 1.3 0-RTT early data with anti-replay protection. *)
  val withServerEarlyData : {maxBytes : int, antiReplay : TlsSession.anti_replay option} -> server_config -> server_config

  (* `withServerPreferCipherOrder pref cfg` sets whether the server prefers its own cipher order over the client's (default `true`). *)
  val withServerPreferCipherOrder : bool -> server_config -> server_config

  (* `withServerRequireEms req cfg` sets whether TLS 1.2 Extended Master Secret is mandatory (default `true`). *)
  val withServerRequireEms : bool -> server_config -> server_config

  (* `withServerRequireCloseNotify req cfg` sets whether peer EOF without `close_notify` raises `UnexpectedEof` (default `false`). *)
  val withServerRequireCloseNotify : bool -> server_config -> server_config

  (* `withServerRecordSizeLimit limOpt cfg` configures RFC 8449 `record_size_limit` (`64..16384`). *)
  val withServerRecordSizeLimit : int option -> server_config -> server_config

  (* `withServerMiddleboxCompat compat cfg` enables or disables RFC 8446 Appendix D.4 dummy CCS emission (default `true`). *)
  val withServerMiddleboxCompat : bool -> server_config -> server_config

  (* `withServerRng rng cfg` sets the server's cryptographic randomness source. *)
  val withServerRng : CryptoRandom.source -> server_config -> server_config

  (* `withServerClock clk cfg` sets the server's explicit UTC wall-clock source. *)
  val withServerClock : (unit -> DateTime.instant) -> server_config -> server_config

  (* `withServerKeyLog logOpt cfg` attaches an opt-in NSS `SSLKEYLOGFILE` diagnostic callback. *)
  val withServerKeyLog : (string -> unit) option -> server_config -> server_config

  (* `withServerLimits lim cfg` overrides the server's adversarial DoS bounds. *)
  val withServerLimits : limits -> server_config -> server_config

  (* `inspectServer cfg` returns the read-only `server_view` of `cfg`. *)
  val inspectServer : server_config -> server_view

  (* `validateServer cfg` checks `cfg` for invalid version ranges, empty suites/groups, or invalid limits.

     Raises: `TlsError.Error` (`InvalidConfig`) on configuration errors. *)
  val validateServer : server_config -> unit

  (* ---- Diagnostics ---- *)

  (* `keyLogToFile path` returns a key-log callback appending NSS `SSLKEYLOGFILE` lines to `path`. *)
  val keyLogToFile : string -> (string -> unit)
end
