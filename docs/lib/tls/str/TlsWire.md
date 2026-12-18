# structure TlsWire

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **TlsWire**

|  |  |
| --- | --- |
| Signature | [`TLS_WIRE`](../sig/TLS_WIRE.md) |
| Status | required |
| Members | 125 |
| Tests | not listed |
| Source | [lib/tls/tls\_wire.sml](../../../../lib/tls/tls_wire.sml) |

## Synopsis

```sml
structure TlsWire :> TLS_WIRE
```

TlsWire: Strict binary wire codecs for TLS 1.3 (RFC 8446) and TLS 1.2
(RFC 5246) handshake messages and extensions (docs/plans/lib/tls.md, M3).

## Members

What each means is on [`TLS_WIRE`](../sig/TLS_WIRE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cert_entry13`](../sig/TLS_WIRE.md#type-cert_entry13) | `{certDer : Word8Vector.vector, extensions : raw_ext list}` |
| type | [`cert_request12`](../sig/TLS_WIRE.md#type-cert_request12) | `{authorities : Word8Vector.vector list, certTypes : Word8.word list, sigSchemes : Word16.word list}` |
| type | [`cert_request13`](../sig/TLS_WIRE.md#type-cert_request13) | `{context : Word8Vector.vector, extensions : raw_ext list}` |
| type | [`client_hello`](../sig/TLS_WIRE.md#type-client_hello) | `{cipherSuites : Word16.word list, compressionMethods : Word8.word list, extensions : raw_ext list, legacySessionId : Word8Vector.vector, legacyVersion : Word16.word, pskBindersBytes : int option, random : Word8Vector.vector}` |
| datatype | [`content_type`](../sig/TLS_WIRE.md#type-content_type) | `CtChangeCipherSpec` &#124; `CtAlert` &#124; `CtHandshake` &#124; `CtApplicationData` |
| type | [`key_share_entry`](../sig/TLS_WIRE.md#type-key_share_entry) | `{group : Word16.word, keyExchange : Word8Vector.vector}` |
| type | [`new_session_ticket12`](../sig/TLS_WIRE.md#type-new_session_ticket12) | `{lifetimeHint : Word32.word, ticket : Word8Vector.vector}` |
| type | [`new_session_ticket13`](../sig/TLS_WIRE.md#type-new_session_ticket13) | `{ageAdd : Word32.word, extensions : raw_ext list, lifetimeSecs : Word32.word, nonce : Word8Vector.vector, ticket : Word8Vector.vector}` |
| type | [`psk_identity`](../sig/TLS_WIRE.md#type-psk_identity) | `{identity : Word8Vector.vector, obfuscatedTicketAge : Word32.word}` |
| type | [`raw_ext`](../sig/TLS_WIRE.md#type-raw_ext) | `{data : Word8Vector.vector, extType : Word16.word}` |
| type | [`server_hello`](../sig/TLS_WIRE.md#type-server_hello) | `{cipherSuite : Word16.word, compressionMethod : Word8.word, extensions : raw_ext list, legacySessionIdEcho : Word8Vector.vector, legacyVersion : Word16.word, random : Word8Vector.vector}` |
| type | [`server_key_exchange_ecdhe`](../sig/TLS_WIRE.md#type-server_key_exchange_ecdhe) | `{namedCurve : Word16.word, paramsBytes : Word8Vector.vector, publicPoint : Word8Vector.vector, sigBytes : Word8Vector.vector, sigScheme : Word16.word}` |
| val | [`checkNoDuplicateExts`](../sig/TLS_WIRE.md#val-checknoduplicateexts) | `raw_ext list -> unit` |
| val | [`contentTypeFromByte`](../sig/TLS_WIRE.md#val-contenttypefrombyte) | `Word8.word -> content_type option` |
| val | [`contentTypeToByte`](../sig/TLS_WIRE.md#val-contenttypetobyte) | `content_type -> Word8.word` |
| val | [`decodeAlert`](../sig/TLS_WIRE.md#val-decodealert) | `Word8Vector.vector -> (TlsError.alert_level * TlsError.alert_description) option` |
| val | [`decodeAlpn`](../sig/TLS_WIRE.md#val-decodealpn) | `Word8Vector.vector -> string list` |
| val | [`decodeCertAuthorities`](../sig/TLS_WIRE.md#val-decodecertauthorities) | `Word8Vector.vector -> Word8Vector.vector list` |
| val | [`decodeCertificate12`](../sig/TLS_WIRE.md#val-decodecertificate12) | `{maxChainBytes : int, maxChainLen : int} -> Word8Vector.vector -> Word8Vector.vector list` |
| val | [`decodeCertificate13`](../sig/TLS_WIRE.md#val-decodecertificate13) | `{maxChainBytes : int, maxChainLen : int} -> Word8Vector.vector -> {context : Word8Vector.vector, entries : cert_entry13 list}` |
| val | [`decodeCertificateRequest12`](../sig/TLS_WIRE.md#val-decodecertificaterequest12) | `Word8Vector.vector -> cert_request12` |
| val | [`decodeCertificateRequest13`](../sig/TLS_WIRE.md#val-decodecertificaterequest13) | `Word8Vector.vector -> cert_request13` |
| val | [`decodeCertificateStatus12`](../sig/TLS_WIRE.md#val-decodecertificatestatus12) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`decodeCertificateVerify`](../sig/TLS_WIRE.md#val-decodecertificateverify) | `Word8Vector.vector -> {sigBytes : Word8Vector.vector, sigScheme : Word16.word}` |
| val | [`decodeClientHello`](../sig/TLS_WIRE.md#val-decodeclienthello) | `Word8Vector.vector -> client_hello` |
| val | [`decodeClientKeyExchangeEcdhe`](../sig/TLS_WIRE.md#val-decodeclientkeyexchangeecdhe) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`decodeCookie`](../sig/TLS_WIRE.md#val-decodecookie) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`decodeEarlyDataNst`](../sig/TLS_WIRE.md#val-decodeearlydatanst) | `Word8Vector.vector -> int` |
| val | [`decodeEncryptedExtensions`](../sig/TLS_WIRE.md#val-decodeencryptedextensions) | `Word8Vector.vector -> raw_ext list` |
| val | [`decodeKeyShareClient`](../sig/TLS_WIRE.md#val-decodekeyshareclient) | `Word8Vector.vector -> key_share_entry list` |
| val | [`decodeKeyShareHrr`](../sig/TLS_WIRE.md#val-decodekeysharehrr) | `Word8Vector.vector -> Word16.word` |
| val | [`decodeKeyShareServer`](../sig/TLS_WIRE.md#val-decodekeyshareserver) | `Word8Vector.vector -> key_share_entry` |
| val | [`decodeKeyUpdate`](../sig/TLS_WIRE.md#val-decodekeyupdate) | `Word8Vector.vector -> bool` |
| val | [`decodeNewSessionTicket12`](../sig/TLS_WIRE.md#val-decodenewsessionticket12) | `Word8Vector.vector -> new_session_ticket12` |
| val | [`decodeNewSessionTicket13`](../sig/TLS_WIRE.md#val-decodenewsessionticket13) | `Word8Vector.vector -> new_session_ticket13` |
| val | [`decodePskClient`](../sig/TLS_WIRE.md#val-decodepskclient) | `Word8Vector.vector -> {binders : Word8Vector.vector list, bindersTotalBytes : int, identities : psk_identity list}` |
| val | [`decodePskModes`](../sig/TLS_WIRE.md#val-decodepskmodes) | `Word8Vector.vector -> Word8.word list` |
| val | [`decodePskServer`](../sig/TLS_WIRE.md#val-decodepskserver) | `Word8Vector.vector -> int` |
| val | [`decodeRecordSizeLimit`](../sig/TLS_WIRE.md#val-decoderecordsizelimit) | `Word8Vector.vector -> int` |
| val | [`decodeRenegInfo`](../sig/TLS_WIRE.md#val-decodereneginfo) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`decodeServerHello`](../sig/TLS_WIRE.md#val-decodeserverhello) | `Word8Vector.vector -> server_hello` |
| val | [`decodeServerKeyExchangeEcdhe`](../sig/TLS_WIRE.md#val-decodeserverkeyexchangeecdhe) | `Word8Vector.vector -> server_key_exchange_ecdhe` |
| val | [`decodeSniClient`](../sig/TLS_WIRE.md#val-decodesniclient) | `Word8Vector.vector -> string option` |
| val | [`decodeStatusRequestOcsp`](../sig/TLS_WIRE.md#val-decodestatusrequestocsp) | `Word8Vector.vector -> Word8Vector.vector option` |
| val | [`decodeSupportedVersionsClient`](../sig/TLS_WIRE.md#val-decodesupportedversionsclient) | `Word8Vector.vector -> Word16.word list` |
| val | [`decodeSupportedVersionsServer`](../sig/TLS_WIRE.md#val-decodesupportedversionsserver) | `Word8Vector.vector -> Word16.word` |
| val | [`decodeU16List`](../sig/TLS_WIRE.md#val-decodeu16list) | `Word8Vector.vector -> Word16.word list` |
| val | [`downgrade11Sentinel`](../sig/TLS_WIRE.md#val-downgrade11sentinel) | `Word8Vector.vector` |
| val | [`downgrade12Sentinel`](../sig/TLS_WIRE.md#val-downgrade12sentinel) | `Word8Vector.vector` |
| val | [`emptyRenegInfoScsv`](../sig/TLS_WIRE.md#val-emptyreneginfoscsv) | `Word16.word` |
| val | [`encodeAlert`](../sig/TLS_WIRE.md#val-encodealert) | `TlsError.alert_level * TlsError.alert_description -> Word8Vector.vector` |
| val | [`encodeAlpn`](../sig/TLS_WIRE.md#val-encodealpn) | `string list -> Word8Vector.vector` |
| val | [`encodeCertAuthorities`](../sig/TLS_WIRE.md#val-encodecertauthorities) | `Word8Vector.vector list -> Word8Vector.vector` |
| val | [`encodeCertificate12`](../sig/TLS_WIRE.md#val-encodecertificate12) | `Word8Vector.vector list -> Word8Vector.vector` |
| val | [`encodeCertificate13`](../sig/TLS_WIRE.md#val-encodecertificate13) | `{context : Word8Vector.vector, entries : cert_entry13 list} -> Word8Vector.vector` |
| val | [`encodeCertificateRequest12`](../sig/TLS_WIRE.md#val-encodecertificaterequest12) | `cert_request12 -> Word8Vector.vector` |
| val | [`encodeCertificateRequest13`](../sig/TLS_WIRE.md#val-encodecertificaterequest13) | `cert_request13 -> Word8Vector.vector` |
| val | [`encodeCertificateStatus12`](../sig/TLS_WIRE.md#val-encodecertificatestatus12) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeCertificateVerify`](../sig/TLS_WIRE.md#val-encodecertificateverify) | `{sigBytes : Word8Vector.vector, sigScheme : Word16.word} -> Word8Vector.vector` |
| val | [`encodeClientHello`](../sig/TLS_WIRE.md#val-encodeclienthello) | `client_hello -> Word8Vector.vector` |
| val | [`encodeClientHelloWithPsk`](../sig/TLS_WIRE.md#val-encodeclienthellowithpsk) | `{base : client_hello, binderLens : int list, computeBinders : Word8Vector.vector -> Word8Vector.vector list, identities : psk_identity list} -> Word8Vector.vector` |
| val | [`encodeClientKeyExchangeEcdhe`](../sig/TLS_WIRE.md#val-encodeclientkeyexchangeecdhe) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeCookie`](../sig/TLS_WIRE.md#val-encodecookie) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeEarlyDataNst`](../sig/TLS_WIRE.md#val-encodeearlydatanst) | `int -> Word8Vector.vector` |
| val | [`encodeEcPointFormats`](../sig/TLS_WIRE.md#val-encodeecpointformats) | `unit -> Word8Vector.vector` |
| val | [`encodeEncryptedExtensions`](../sig/TLS_WIRE.md#val-encodeencryptedextensions) | `raw_ext list -> Word8Vector.vector` |
| val | [`encodeFinished`](../sig/TLS_WIRE.md#val-encodefinished) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeKeyShareClient`](../sig/TLS_WIRE.md#val-encodekeyshareclient) | `key_share_entry list -> Word8Vector.vector` |
| val | [`encodeKeyShareHrr`](../sig/TLS_WIRE.md#val-encodekeysharehrr) | `Word16.word -> Word8Vector.vector` |
| val | [`encodeKeyShareServer`](../sig/TLS_WIRE.md#val-encodekeyshareserver) | `key_share_entry -> Word8Vector.vector` |
| val | [`encodeKeyUpdate`](../sig/TLS_WIRE.md#val-encodekeyupdate) | `bool -> Word8Vector.vector` |
| val | [`encodeNewSessionTicket12`](../sig/TLS_WIRE.md#val-encodenewsessionticket12) | `new_session_ticket12 -> Word8Vector.vector` |
| val | [`encodeNewSessionTicket13`](../sig/TLS_WIRE.md#val-encodenewsessionticket13) | `new_session_ticket13 -> Word8Vector.vector` |
| val | [`encodePskClient`](../sig/TLS_WIRE.md#val-encodepskclient) | `{binders : Word8Vector.vector list, identities : psk_identity list} -> Word8Vector.vector` |
| val | [`encodePskModes`](../sig/TLS_WIRE.md#val-encodepskmodes) | `Word8.word list -> Word8Vector.vector` |
| val | [`encodePskServer`](../sig/TLS_WIRE.md#val-encodepskserver) | `int -> Word8Vector.vector` |
| val | [`encodeRecordSizeLimit`](../sig/TLS_WIRE.md#val-encoderecordsizelimit) | `int -> Word8Vector.vector` |
| val | [`encodeRenegInfo`](../sig/TLS_WIRE.md#val-encodereneginfo) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeServerHello`](../sig/TLS_WIRE.md#val-encodeserverhello) | `server_hello -> Word8Vector.vector` |
| val | [`encodeServerKeyExchangeEcdhe`](../sig/TLS_WIRE.md#val-encodeserverkeyexchangeecdhe) | `{namedCurve : Word16.word, publicPoint : Word8Vector.vector, sigBytes : Word8Vector.vector, sigScheme : Word16.word} -> Word8Vector.vector` |
| val | [`encodeSniClient`](../sig/TLS_WIRE.md#val-encodesniclient) | `string -> Word8Vector.vector` |
| val | [`encodeStatusRequestClient`](../sig/TLS_WIRE.md#val-encodestatusrequestclient) | `unit -> Word8Vector.vector` |
| val | [`encodeStatusRequestOcsp`](../sig/TLS_WIRE.md#val-encodestatusrequestocsp) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeSupportedVersionsClient`](../sig/TLS_WIRE.md#val-encodesupportedversionsclient) | `Word16.word list -> Word8Vector.vector` |
| val | [`encodeSupportedVersionsServer`](../sig/TLS_WIRE.md#val-encodesupportedversionsserver) | `Word16.word -> Word8Vector.vector` |
| val | [`encodeU16List`](../sig/TLS_WIRE.md#val-encodeu16list) | `Word16.word list -> Word8Vector.vector` |
| val | [`extAlpn`](../sig/TLS_WIRE.md#val-extalpn) | `Word16.word` |
| val | [`extCertificateAuthorities`](../sig/TLS_WIRE.md#val-extcertificateauthorities) | `Word16.word` |
| val | [`extCookie`](../sig/TLS_WIRE.md#val-extcookie) | `Word16.word` |
| val | [`extEarlyData`](../sig/TLS_WIRE.md#val-extearlydata) | `Word16.word` |
| val | [`extEcPointFormats`](../sig/TLS_WIRE.md#val-extecpointformats) | `Word16.word` |
| val | [`extExtendedMasterSecret`](../sig/TLS_WIRE.md#val-extextendedmastersecret) | `Word16.word` |
| val | [`extKeyShare`](../sig/TLS_WIRE.md#val-extkeyshare) | `Word16.word` |
| val | [`extPostHandshakeAuth`](../sig/TLS_WIRE.md#val-extposthandshakeauth) | `Word16.word` |
| val | [`extPreSharedKey`](../sig/TLS_WIRE.md#val-extpresharedkey) | `Word16.word` |
| val | [`extPskKeyExchangeModes`](../sig/TLS_WIRE.md#val-extpskkeyexchangemodes) | `Word16.word` |
| val | [`extQuicTransportParams`](../sig/TLS_WIRE.md#val-extquictransportparams) | `Word16.word` |
| val | [`extRecordSizeLimit`](../sig/TLS_WIRE.md#val-extrecordsizelimit) | `Word16.word` |
| val | [`extRenegotiationInfo`](../sig/TLS_WIRE.md#val-extrenegotiationinfo) | `Word16.word` |
| val | [`extSct`](../sig/TLS_WIRE.md#val-extsct) | `Word16.word` |
| val | [`extServerName`](../sig/TLS_WIRE.md#val-extservername) | `Word16.word` |
| val | [`extSessionTicket`](../sig/TLS_WIRE.md#val-extsessionticket) | `Word16.word` |
| val | [`extSignatureAlgorithms`](../sig/TLS_WIRE.md#val-extsignaturealgorithms) | `Word16.word` |
| val | [`extSignatureAlgorithmsCert`](../sig/TLS_WIRE.md#val-extsignaturealgorithmscert) | `Word16.word` |
| val | [`extStatusRequest`](../sig/TLS_WIRE.md#val-extstatusrequest) | `Word16.word` |
| val | [`extSupportedGroups`](../sig/TLS_WIRE.md#val-extsupportedgroups) | `Word16.word` |
| val | [`extSupportedVersions`](../sig/TLS_WIRE.md#val-extsupportedversions) | `Word16.word` |
| val | [`fallbackScsv`](../sig/TLS_WIRE.md#val-fallbackscsv) | `Word16.word` |
| val | [`findExt`](../sig/TLS_WIRE.md#val-findext) | `raw_ext list * Word16.word -> Word8Vector.vector option` |
| val | [`frameHandshake`](../sig/TLS_WIRE.md#val-framehandshake) | `Word8.word * Word8Vector.vector -> Word8Vector.vector` |
| val | [`hrrMagic`](../sig/TLS_WIRE.md#val-hrrmagic) | `Word8Vector.vector` |
| val | [`hsCertificate`](../sig/TLS_WIRE.md#val-hscertificate) | `Word8.word` |
| val | [`hsCertificateRequest`](../sig/TLS_WIRE.md#val-hscertificaterequest) | `Word8.word` |
| val | [`hsCertificateStatus`](../sig/TLS_WIRE.md#val-hscertificatestatus) | `Word8.word` |
| val | [`hsCertificateVerify`](../sig/TLS_WIRE.md#val-hscertificateverify) | `Word8.word` |
| val | [`hsClientHello`](../sig/TLS_WIRE.md#val-hsclienthello) | `Word8.word` |
| val | [`hsClientKeyExchange`](../sig/TLS_WIRE.md#val-hsclientkeyexchange) | `Word8.word` |
| val | [`hsEncryptedExtensions`](../sig/TLS_WIRE.md#val-hsencryptedextensions) | `Word8.word` |
| val | [`hsEndOfEarlyData`](../sig/TLS_WIRE.md#val-hsendofearlydata) | `Word8.word` |
| val | [`hsFinished`](../sig/TLS_WIRE.md#val-hsfinished) | `Word8.word` |
| val | [`hsKeyUpdate`](../sig/TLS_WIRE.md#val-hskeyupdate) | `Word8.word` |
| val | [`hsNewSessionTicket`](../sig/TLS_WIRE.md#val-hsnewsessionticket) | `Word8.word` |
| val | [`hsServerHello`](../sig/TLS_WIRE.md#val-hsserverhello) | `Word8.word` |
| val | [`hsServerHelloDone`](../sig/TLS_WIRE.md#val-hsserverhellodone) | `Word8.word` |
| val | [`hsServerKeyExchange`](../sig/TLS_WIRE.md#val-hsserverkeyexchange) | `Word8.word` |

---

<sub>Generated by runedoc from lib/tls/tls\_wire.sml; do not edit.</sub>
