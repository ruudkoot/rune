# structure TlsLoop

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **TlsLoop**

|  |  |
| --- | --- |
| Signature | [`TLS_LOOP`](../sig/TLS_LOOP.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/tls/tls\_loop.sml](../../../../lib/tls/tls_loop.sml) |

## Synopsis

```sml
structure TlsLoop :> TLS_LOOP
```

TlsLoop: Non-blocking concurrent TLS 1.3 and TLS 1.2 driver over NetLoop and
TlsEngine, 100% deterministic under SimNet (docs/plans/lib/tls.md, M9).

## Members

What each means is on [`TLS_LOOP`](../sig/TLS_LOOP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`conn`](../sig/TLS_LOOP.md#type-conn) | *a type of its own* |
| datatype | [`outcome`](../sig/TLS_LOOP.md#type-outcome) | `Done` &#124; `NetFailed` &#124; `TlsFailed` |
| val | [`abort`](../sig/TLS_LOOP.md#val-abort) | `conn -> unit` |
| val | [`accept`](../sig/TLS_LOOP.md#val-accept) | `NetLoop.loop * TlsConfig.server_config * Tcp.listener * {handshakeDeadline : NetDeadline.t} * (conn outcome -> unit) -> NetLoop.ticket` |
| val | [`acceptEach`](../sig/TLS_LOOP.md#val-accepteach) | `NetLoop.loop * TlsConfig.server_config * Tcp.listener * {handshakeTimeout : Time.time} * (conn outcome -> unit) -> NetLoop.ticket` |
| val | [`close`](../sig/TLS_LOOP.md#val-close) | `conn -> unit` |
| val | [`connect`](../sig/TLS_LOOP.md#val-connect) | `NetLoop.loop * TlsConfig.client_config * {deadline : NetDeadline.t, host : string option, remote : SockAddr.t, settings : SockOpt.setting list} * (conn outcome -> unit) -> NetLoop.ticket` |
| val | [`connectHost`](../sig/TLS_LOOP.md#val-connecthost) | `NetLoop.loop * TlsConfig.client_config * {deadline : NetDeadline.t, host : string, port : int, resolver : NetResolver.resolver} * (conn outcome -> unit) -> NetLoop.ticket` |
| val | [`connectionInfo`](../sig/TLS_LOOP.md#val-connectioninfo) | `conn -> {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version}` |
| val | [`exportKeyingMaterial`](../sig/TLS_LOOP.md#val-exportkeyingmaterial) | `conn * {context : Word8Vector.vector option, label : string, length : int} -> Word8Vector.vector` |
| val | [`isClosed`](../sig/TLS_LOOP.md#val-isclosed) | `conn -> bool` |
| val | [`keyUpdate`](../sig/TLS_LOOP.md#val-keyupdate) | `NetLoop.loop * conn * {requestPeerUpdate : bool} * (unit outcome -> unit) -> NetLoop.ticket` |
| val | [`localAddr`](../sig/TLS_LOOP.md#val-localaddr) | `conn -> SockAddr.t` |
| val | [`peerAddr`](../sig/TLS_LOOP.md#val-peeraddr) | `conn -> SockAddr.t` |
| val | [`peerSentCloseNotify`](../sig/TLS_LOOP.md#val-peersentclosenotify) | `conn -> bool` |
| val | [`read`](../sig/TLS_LOOP.md#val-read) | `NetLoop.loop * conn * Word8ArraySlice.slice * (int outcome -> unit) -> NetLoop.ticket` |
| val | [`setDeadline`](../sig/TLS_LOOP.md#val-setdeadline) | `conn * NetDeadline.t -> unit` |
| val | [`setReadDeadline`](../sig/TLS_LOOP.md#val-setreaddeadline) | `conn * NetDeadline.t -> unit` |
| val | [`setWriteDeadline`](../sig/TLS_LOOP.md#val-setwritedeadline) | `conn * NetDeadline.t -> unit` |
| val | [`shutdownWrite`](../sig/TLS_LOOP.md#val-shutdownwrite) | `NetLoop.loop * conn * (unit outcome -> unit) -> NetLoop.ticket` |
| val | [`upgradeClient`](../sig/TLS_LOOP.md#val-upgradeclient) | `NetLoop.loop * TlsConfig.client_config * {conn : Tcp.conn, deadline : NetDeadline.t, host : string option} * (conn outcome -> unit) -> NetLoop.ticket` |
| val | [`upgradeServer`](../sig/TLS_LOOP.md#val-upgradeserver) | `NetLoop.loop * TlsConfig.server_config * {conn : Tcp.conn, deadline : NetDeadline.t} * (conn outcome -> unit) -> NetLoop.ticket` |
| val | [`write`](../sig/TLS_LOOP.md#val-write) | `NetLoop.loop * conn * Word8VectorSlice.slice list * (unit outcome -> unit) -> NetLoop.ticket` |

---

<sub>Generated by runedoc from lib/tls/tls\_loop.sml; do not edit.</sub>
