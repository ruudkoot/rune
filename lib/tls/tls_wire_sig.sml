(* Strict binary wire codecs for TLS 1.3 (RFC 8446) and TLS 1.2 (RFC 5246)
   records, handshake messages, and all 21 supported extensions.

   Area: Networking and protocols

   See also: `TLS_RECORD`, `TLS_KEY_SCHEDULE`, `TLS_ENGINE` *)
signature TLS_WIRE =
sig
  (* TLS record content type byte (`20..23`). *)
  datatype content_type =
      CtChangeCipherSpec
    | CtAlert
    | CtHandshake
    | CtApplicationData

  (* Raw `(typeCode, payload)` TLS extension entry. *)
  type raw_ext = {
    extType : Word16.word,
    data : Word8Vector.vector
  }

  (* Single `KeyShareEntry` (`group`, `keyExchange`). *)
  type key_share_entry = {
    group : Word16.word,
    keyExchange : Word8Vector.vector
  }

  (* Single `PskIdentity` (`identity`, `obfuscatedTicketAge`). *)
  type psk_identity = {
    identity : Word8Vector.vector,
    obfuscatedTicketAge : Word32.word
  }

  (* Parsed TLS `ClientHello` body. *)
  type client_hello = {
    legacyVersion : Word16.word,
    random : Word8Vector.vector,
    legacySessionId : Word8Vector.vector,
    cipherSuites : Word16.word list,
    compressionMethods : Word8.word list,
    extensions : raw_ext list,
    pskBindersBytes : int option
  }

  (* Parsed TLS `ServerHello` / `HelloRetryRequest` body. *)
  type server_hello = {
    legacyVersion : Word16.word,
    random : Word8Vector.vector,
    legacySessionIdEcho : Word8Vector.vector,
    cipherSuite : Word16.word,
    compressionMethod : Word8.word,
    extensions : raw_ext list
  }

  (* Single TLS 1.3 `CertificateEntry` (`certDer`, per-entry `extensions`). *)
  type cert_entry13 = {
    certDer : Word8Vector.vector,
    extensions : raw_ext list
  }

  (* Parsed TLS 1.3 `NewSessionTicket` body. *)
  type new_session_ticket13 = {
    lifetimeSecs : Word32.word,
    ageAdd : Word32.word,
    nonce : Word8Vector.vector,
    ticket : Word8Vector.vector,
    extensions : raw_ext list
  }

  (* Parsed TLS 1.2 RFC 5077 `NewSessionTicket` body. *)
  type new_session_ticket12 = {
    lifetimeHint : Word32.word,
    ticket : Word8Vector.vector
  }

  (* Parsed TLS 1.2 ECDHE `ServerKeyExchange` body. *)
  type server_key_exchange_ecdhe = {
    namedCurve : Word16.word,
    publicPoint : Word8Vector.vector,
    paramsBytes : Word8Vector.vector,
    sigScheme : Word16.word,
    sigBytes : Word8Vector.vector
  }

  (* Parsed TLS 1.2 `CertificateRequest` body. *)
  type cert_request12 = {
    certTypes : Word8.word list,
    sigSchemes : Word16.word list,
    authorities : Word8Vector.vector list
  }

  (* Parsed TLS 1.3 `CertificateRequest` body. *)
  type cert_request13 = {
    context : Word8Vector.vector,
    extensions : raw_ext list
  }

  (* ---- Well-Known Wire Constants & Extension Codes ---- *)

  (* 32-byte RFC 8446 section 4.1.3 `HelloRetryRequest` sentinel random. *)
  val hrrMagic : Word8Vector.vector

  (* 8-byte RFC 8446 section 4.1.3 TLS 1.2 downgrade sentinel (`DOWNGRD\x01`). *)
  val downgrade12Sentinel : Word8Vector.vector

  (* 8-byte RFC 8446 section 4.1.3 TLS 1.1-or-lower downgrade sentinel (`DOWNGRD\x00`). *)
  val downgrade11Sentinel : Word8Vector.vector

  (* `TLS_EMPTY_RENEGOTIATION_INFO_SCSV` (`0x00FF`). *)
  val emptyRenegInfoScsv : Word16.word

  (* `TLS_FALLBACK_SCSV` (`0x5600`). *)
  val fallbackScsv : Word16.word

  (* IANA extension code `0` (`server_name`). *)
  val extServerName : Word16.word
  (* IANA extension code `5` (`status_request`). *)
  val extStatusRequest : Word16.word
  (* IANA extension code `10` (`supported_groups`). *)
  val extSupportedGroups : Word16.word
  (* IANA extension code `11` (`ec_point_formats`). *)
  val extEcPointFormats : Word16.word
  (* IANA extension code `13` (`signature_algorithms`). *)
  val extSignatureAlgorithms : Word16.word
  (* IANA extension code `16` (`application_layer_protocol_negotiation`). *)
  val extAlpn : Word16.word
  (* IANA extension code `18` (`signed_certificate_timestamp`). *)
  val extSct : Word16.word
  (* IANA extension code `23` (`extended_master_secret`). *)
  val extExtendedMasterSecret : Word16.word
  (* IANA extension code `28` (`record_size_limit`). *)
  val extRecordSizeLimit : Word16.word
  (* IANA extension code `35` (`session_ticket`). *)
  val extSessionTicket : Word16.word
  (* IANA extension code `41` (`pre_shared_key`). *)
  val extPreSharedKey : Word16.word
  (* IANA extension code `42` (`early_data`). *)
  val extEarlyData : Word16.word
  (* IANA extension code `43` (`supported_versions`). *)
  val extSupportedVersions : Word16.word
  (* IANA extension code `44` (`cookie`). *)
  val extCookie : Word16.word
  (* IANA extension code `45` (`psk_key_exchange_modes`). *)
  val extPskKeyExchangeModes : Word16.word
  (* IANA extension code `47` (`certificate_authorities`). *)
  val extCertificateAuthorities : Word16.word
  (* IANA extension code `49` (`post_handshake_auth`). *)
  val extPostHandshakeAuth : Word16.word
  (* IANA extension code `50` (`signature_algorithms_cert`). *)
  val extSignatureAlgorithmsCert : Word16.word
  (* IANA extension code `51` (`key_share`). *)
  val extKeyShare : Word16.word
  (* IANA extension code `57` (`quic_transport_parameters`). *)
  val extQuicTransportParams : Word16.word
  (* IANA extension code `0xFF01` (`renegotiation_info`). *)
  val extRenegotiationInfo : Word16.word

  (* Handshake message type `1` (`client_hello`). *)
  val hsClientHello : Word8.word
  (* Handshake message type `2` (`server_hello`). *)
  val hsServerHello : Word8.word
  (* Handshake message type `4` (`new_session_ticket`). *)
  val hsNewSessionTicket : Word8.word
  (* Handshake message type `5` (`end_of_early_data`). *)
  val hsEndOfEarlyData : Word8.word
  (* Handshake message type `8` (`encrypted_extensions`). *)
  val hsEncryptedExtensions : Word8.word
  (* Handshake message type `11` (`certificate`). *)
  val hsCertificate : Word8.word
  (* Handshake message type `12` (`server_key_exchange`). *)
  val hsServerKeyExchange : Word8.word
  (* Handshake message type `13` (`certificate_request`). *)
  val hsCertificateRequest : Word8.word
  (* Handshake message type `14` (`server_hello_done`). *)
  val hsServerHelloDone : Word8.word
  (* Handshake message type `15` (`certificate_verify`). *)
  val hsCertificateVerify : Word8.word
  (* Handshake message type `16` (`client_key_exchange`). *)
  val hsClientKeyExchange : Word8.word
  (* Handshake message type `20` (`finished`). *)
  val hsFinished : Word8.word
  (* Handshake message type `22` (`certificate_status`). *)
  val hsCertificateStatus : Word8.word
  (* Handshake message type `24` (`key_update`). *)
  val hsKeyUpdate : Word8.word

  (* ---- Content Types, Alerts & Handshake Framing ---- *)

  (* `contentTypeToByte ct` encodes `ct` to its wire byte (`20..23`). *)
  val contentTypeToByte : content_type -> Word8.word

  (* `contentTypeFromByte b` decodes a wire record content type byte. *)
  val contentTypeFromByte : Word8.word -> content_type option

  (* `encodeAlert (level, desc)` encodes a 2-byte TLS Alert record payload. *)
  val encodeAlert : TlsError.alert_level * TlsError.alert_description -> Word8Vector.vector

  (* `decodeAlert payload` decodes a 2-byte TLS Alert record payload. *)
  val decodeAlert : Word8Vector.vector -> (TlsError.alert_level * TlsError.alert_description) option

  (* `frameHandshake (msgType, body)` wraps `body` with the 4-byte TLS handshake header (`type(1) || len(3)`). *)
  val frameHandshake : Word8.word * Word8Vector.vector -> Word8Vector.vector

  (* ---- Extension Codecs ---- *)

  (* `findExt (exts, code)` returns the first extension matching `code`. *)
  val findExt : raw_ext list * Word16.word -> Word8Vector.vector option

  (* `checkNoDuplicateExts exts` raises `LocalAlert IllegalParameter` if any extension type appears twice. *)
  val checkNoDuplicateExts : raw_ext list -> unit

  (* `encodeSniClient host` encodes an RFC 6066 `server_name` client extension payload. *)
  val encodeSniClient : string -> Word8Vector.vector
  (* `decodeSniClient data` decodes the host_name from a client `server_name` extension. *)
  val decodeSniClient : Word8Vector.vector -> string option

  (* `encodeSupportedVersionsClient vs` encodes `supported_versions` for `ClientHello`. *)
  val encodeSupportedVersionsClient : Word16.word list -> Word8Vector.vector
  (* `decodeSupportedVersionsClient data` decodes `ClientHello` `supported_versions`. *)
  val decodeSupportedVersionsClient : Word8Vector.vector -> Word16.word list
  (* `encodeSupportedVersionsServer v` encodes the 2-byte `ServerHello` `supported_versions`. *)
  val encodeSupportedVersionsServer : Word16.word -> Word8Vector.vector
  (* `decodeSupportedVersionsServer data` decodes the 2-byte `ServerHello` `supported_versions`. *)
  val decodeSupportedVersionsServer : Word8Vector.vector -> Word16.word

  (* `encodeU16List xs` encodes a 2-byte length-prefixed list of 16-bit codes (`supported_groups`, `signature_algorithms`). *)
  val encodeU16List : Word16.word list -> Word8Vector.vector
  (* `decodeU16List data` decodes a 2-byte length-prefixed list of 16-bit codes. *)
  val decodeU16List : Word8Vector.vector -> Word16.word list

  (* `encodeAlpn protos` encodes an RFC 7306 ALPN protocol list extension payload. *)
  val encodeAlpn : string list -> Word8Vector.vector
  (* `decodeAlpn data` decodes an RFC 7306 ALPN protocol list (rejecting empty protocol names). *)
  val decodeAlpn : Word8Vector.vector -> string list

  (* `encodeKeyShareClient entries` encodes a `ClientHello` `key_share` extension payload. *)
  val encodeKeyShareClient : key_share_entry list -> Word8Vector.vector
  (* `decodeKeyShareClient data` decodes a `ClientHello` `key_share` extension payload. *)
  val decodeKeyShareClient : Word8Vector.vector -> key_share_entry list
  (* `encodeKeyShareServer entry` encodes a `ServerHello` `key_share` entry. *)
  val encodeKeyShareServer : key_share_entry -> Word8Vector.vector
  (* `decodeKeyShareServer data` decodes a `ServerHello` `key_share` entry. *)
  val decodeKeyShareServer : Word8Vector.vector -> key_share_entry
  (* `encodeKeyShareHrr group` encodes a 2-byte `HelloRetryRequest` `key_share` group. *)
  val encodeKeyShareHrr : Word16.word -> Word8Vector.vector
  (* `decodeKeyShareHrr data` decodes a 2-byte `HelloRetryRequest` `key_share` group. *)
  val decodeKeyShareHrr : Word8Vector.vector -> Word16.word

  (* `encodePskModes modes` encodes `psk_key_exchange_modes` (`[0w1]` for `psk_dhe_ke`). *)
  val encodePskModes : Word8.word list -> Word8Vector.vector
  (* `decodePskModes data` decodes `psk_key_exchange_modes`. *)
  val decodePskModes : Word8Vector.vector -> Word8.word list

  (* `encodePskClient {identities, binders}` encodes a `ClientHello` `pre_shared_key` extension payload. *)
  val encodePskClient : {identities : psk_identity list, binders : Word8Vector.vector list} -> Word8Vector.vector
  (* `decodePskClient data` decodes a `ClientHello` `pre_shared_key` extension payload and returns its binder section byte width. *)
  val decodePskClient : Word8Vector.vector -> {identities : psk_identity list, binders : Word8Vector.vector list, bindersTotalBytes : int}
  (* `encodePskServer idx` encodes a 2-byte `ServerHello` `pre_shared_key` selected identity index. *)
  val encodePskServer : int -> Word8Vector.vector
  (* `decodePskServer data` decodes a 2-byte `ServerHello` `pre_shared_key` selected identity index. *)
  val decodePskServer : Word8Vector.vector -> int

  (* `encodeStatusRequestClient ()` encodes an RFC 6066 empty OCSP `status_request` extension payload. *)
  val encodeStatusRequestClient : unit -> Word8Vector.vector
  (* `encodeStatusRequestOcsp der` encodes an RFC 6066 / RFC 8446 `CertificateStatus` OCSP extension payload. *)
  val encodeStatusRequestOcsp : Word8Vector.vector -> Word8Vector.vector
  (* `decodeStatusRequestOcsp data` decodes an OCSP response from a `status_request` extension payload. *)
  val decodeStatusRequestOcsp : Word8Vector.vector -> Word8Vector.vector option

  (* `encodeCookie bytes` encodes an RFC 8446 `cookie` extension payload. *)
  val encodeCookie : Word8Vector.vector -> Word8Vector.vector
  (* `decodeCookie data` decodes an RFC 8446 `cookie` extension payload. *)
  val decodeCookie : Word8Vector.vector -> Word8Vector.vector

  (* `encodeRecordSizeLimit lim` encodes a 2-byte RFC 8449 `record_size_limit` payload. *)
  val encodeRecordSizeLimit : int -> Word8Vector.vector
  (* `decodeRecordSizeLimit data` decodes a 2-byte RFC 8449 `record_size_limit` payload. *)
  val decodeRecordSizeLimit : Word8Vector.vector -> int

  (* `encodeCertAuthorities derNames` encodes an RFC 8446 `certificate_authorities` extension payload. *)
  val encodeCertAuthorities : Word8Vector.vector list -> Word8Vector.vector
  (* `decodeCertAuthorities data` decodes DER Distinguished Names from `certificate_authorities`. *)
  val decodeCertAuthorities : Word8Vector.vector -> Word8Vector.vector list

  (* `encodeEarlyDataNst maxBytes` encodes the 4-byte `max_early_data_size` payload inside `NewSessionTicket`. *)
  val encodeEarlyDataNst : int -> Word8Vector.vector
  (* `decodeEarlyDataNst data` decodes the 4-byte `max_early_data_size` payload inside `NewSessionTicket`. *)
  val decodeEarlyDataNst : Word8Vector.vector -> int

  (* `encodeRenegInfo bytes` encodes RFC 5746 `renegotiation_info` (`[0w0]` for initial handshake). *)
  val encodeRenegInfo : Word8Vector.vector -> Word8Vector.vector
  (* `decodeRenegInfo data` decodes RFC 5746 `renegotiation_info`. *)
  val decodeRenegInfo : Word8Vector.vector -> Word8Vector.vector

  (* `encodeEcPointFormats ()` encodes RFC 8422 `ec_point_formats` (`[uncompressed]`). *)
  val encodeEcPointFormats : unit -> Word8Vector.vector

  (* ---- Handshake Message Codecs ---- *)

  (* `encodeClientHello ch` encodes a framed `ClientHello` handshake message (with 4-byte header). *)
  val encodeClientHello : client_hello -> Word8Vector.vector
  (* `encodeClientHelloWithPsk spec` encodes a framed `ClientHello` with `pre_shared_key` last and computed PSK binders. *)
  val encodeClientHelloWithPsk : {
    base : client_hello,
    identities : psk_identity list,
    binderLens : int list,
    computeBinders : Word8Vector.vector -> Word8Vector.vector list
  } -> Word8Vector.vector
  (* `decodeClientHello body` strictly parses a `ClientHello` body (without 4-byte header). *)
  val decodeClientHello : Word8Vector.vector -> client_hello

  (* `encodeServerHello sh` encodes a framed `ServerHello` / `HelloRetryRequest` handshake message. *)
  val encodeServerHello : server_hello -> Word8Vector.vector
  (* `decodeServerHello body` strictly parses a `ServerHello` / `HelloRetryRequest` body. *)
  val decodeServerHello : Word8Vector.vector -> server_hello

  (* `encodeEncryptedExtensions exts` encodes a framed TLS 1.3 `EncryptedExtensions` message. *)
  val encodeEncryptedExtensions : raw_ext list -> Word8Vector.vector
  (* `decodeEncryptedExtensions body` strictly parses a TLS 1.3 `EncryptedExtensions` body. *)
  val decodeEncryptedExtensions : Word8Vector.vector -> raw_ext list

  (* `encodeCertificate13 {context, entries}` encodes a framed TLS 1.3 `Certificate` message. *)
  val encodeCertificate13 : {context : Word8Vector.vector, entries : cert_entry13 list} -> Word8Vector.vector
  (* `decodeCertificate13 {maxChainBytes, maxChainLen} body` parses a TLS 1.3 `Certificate` body enforcing chain bounds. *)
  val decodeCertificate13 : {maxChainBytes : int, maxChainLen : int} -> Word8Vector.vector -> {context : Word8Vector.vector, entries : cert_entry13 list}

  (* `encodeCertificate12 certs` encodes a framed TLS 1.2 `Certificate` message. *)
  val encodeCertificate12 : Word8Vector.vector list -> Word8Vector.vector
  (* `decodeCertificate12 {maxChainBytes, maxChainLen} body` parses a TLS 1.2 `Certificate` body enforcing chain bounds. *)
  val decodeCertificate12 : {maxChainBytes : int, maxChainLen : int} -> Word8Vector.vector -> Word8Vector.vector list

  (* `encodeCertificateVerify {sigScheme, sigBytes}` encodes a framed `CertificateVerify` message. *)
  val encodeCertificateVerify : {sigScheme : Word16.word, sigBytes : Word8Vector.vector} -> Word8Vector.vector
  (* `decodeCertificateVerify body` strictly parses a `CertificateVerify` body. *)
  val decodeCertificateVerify : Word8Vector.vector -> {sigScheme : Word16.word, sigBytes : Word8Vector.vector}

  (* `encodeCertificateRequest13 cr` encodes a framed TLS 1.3 `CertificateRequest` message. *)
  val encodeCertificateRequest13 : cert_request13 -> Word8Vector.vector
  (* `decodeCertificateRequest13 body` strictly parses a TLS 1.3 `CertificateRequest` body. *)
  val decodeCertificateRequest13 : Word8Vector.vector -> cert_request13

  (* `encodeCertificateRequest12 cr` encodes a framed TLS 1.2 `CertificateRequest` message. *)
  val encodeCertificateRequest12 : cert_request12 -> Word8Vector.vector
  (* `decodeCertificateRequest12 body` strictly parses a TLS 1.2 `CertificateRequest` body. *)
  val decodeCertificateRequest12 : Word8Vector.vector -> cert_request12

  (* `encodeServerKeyExchangeEcdhe ske` encodes a framed TLS 1.2 ECDHE `ServerKeyExchange` message. *)
  val encodeServerKeyExchangeEcdhe : {namedCurve : Word16.word, publicPoint : Word8Vector.vector, sigScheme : Word16.word, sigBytes : Word8Vector.vector} -> Word8Vector.vector
  (* `decodeServerKeyExchangeEcdhe body` strictly parses a TLS 1.2 ECDHE `ServerKeyExchange` body. *)
  val decodeServerKeyExchangeEcdhe : Word8Vector.vector -> server_key_exchange_ecdhe

  (* `encodeClientKeyExchangeEcdhe point` encodes a framed TLS 1.2 ECDHE `ClientKeyExchange` message. *)
  val encodeClientKeyExchangeEcdhe : Word8Vector.vector -> Word8Vector.vector
  (* `decodeClientKeyExchangeEcdhe body` parses a TLS 1.2 ECDHE `ClientKeyExchange` body. *)
  val decodeClientKeyExchangeEcdhe : Word8Vector.vector -> Word8Vector.vector

  (* `encodeCertificateStatus12 ocspDer` encodes a framed TLS 1.2 `CertificateStatus` OCSP message. *)
  val encodeCertificateStatus12 : Word8Vector.vector -> Word8Vector.vector
  (* `decodeCertificateStatus12 body` parses a TLS 1.2 `CertificateStatus` body. *)
  val decodeCertificateStatus12 : Word8Vector.vector -> Word8Vector.vector

  (* `encodeNewSessionTicket13 nst` encodes a framed TLS 1.3 `NewSessionTicket` message. *)
  val encodeNewSessionTicket13 : new_session_ticket13 -> Word8Vector.vector
  (* `decodeNewSessionTicket13 body` strictly parses a TLS 1.3 `NewSessionTicket` body. *)
  val decodeNewSessionTicket13 : Word8Vector.vector -> new_session_ticket13

  (* `encodeNewSessionTicket12 nst` encodes a framed TLS 1.2 RFC 5077 `NewSessionTicket` message. *)
  val encodeNewSessionTicket12 : new_session_ticket12 -> Word8Vector.vector
  (* `decodeNewSessionTicket12 body` strictly parses a TLS 1.2 RFC 5077 `NewSessionTicket` body. *)
  val decodeNewSessionTicket12 : Word8Vector.vector -> new_session_ticket12

  (* `encodeFinished verifyData` encodes a framed `Finished` handshake message. *)
  val encodeFinished : Word8Vector.vector -> Word8Vector.vector

  (* `encodeKeyUpdate requestPeerUpdate` encodes a framed TLS 1.3 `KeyUpdate` message (`0` or `1`). *)
  val encodeKeyUpdate : bool -> Word8Vector.vector
  (* `decodeKeyUpdate body` strictly parses a 1-byte `KeyUpdate` body (`false` = 0, `true` = 1). *)
  val decodeKeyUpdate : Word8Vector.vector -> bool
end
