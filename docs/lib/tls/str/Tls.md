# structure Tls

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **Tls**

|  |  |
| --- | --- |
| Signature | [`TLS`](../sig/TLS.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/tls/tls.sml](../../../../lib/tls/tls.sml) |

## Synopsis

```sml
structure Tls :> TLS
```

Tls: Direct-style TLS 1.3 and TLS 1.2 connections and listeners over
NetStream, NetConn, and Tcp (docs/plans/lib/tls.md, M8).

## Members

What each means is on [`TLS`](../sig/TLS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`conn`](../sig/TLS.md#type-conn) | *a type of its own* |
| type | [`listener`](../sig/TLS.md#type-listener) | *a type of its own* |
| val | [`accept`](../sig/TLS.md#val-accept) | `listener -> conn` |
| val | [`accept'`](../sig/TLS.md#val-accept-prime) | `listener * NetDeadline.t -> conn` |
| val | [`clientConn`](../sig/TLS.md#val-clientconn) | `TlsConfig.client_config * {conn : Tcp.conn, host : string option} -> conn` |
| val | [`clientStream`](../sig/TLS.md#val-clientstream) | `TlsConfig.client_config * {host : string option, stream : NetStream.stream} -> conn` |
| val | [`close`](../sig/TLS.md#val-close) | `conn -> unit` |
| val | [`closeListener`](../sig/TLS.md#val-closelistener) | `listener -> unit` |
| val | [`connect`](../sig/TLS.md#val-connect) | `TlsConfig.client_config * {deadline : NetDeadline.t, host : string option, remote : SockAddr.t} -> conn` |
| val | [`connectHost`](../sig/TLS.md#val-connecthost) | `TlsConfig.client_config * {host : string, port : int} -> conn` |
| val | [`connectHost'`](../sig/TLS.md#val-connecthost-prime) | `TlsConfig.client_config * {attemptDelay : Time.time, deadline : NetDeadline.t, family : NetResolver.family, host : string, port : int, resolver : NetResolver.resolver, settings : SockOpt.setting list} -> conn` |
| val | [`connectionInfo`](../sig/TLS.md#val-connectioninfo) | `conn -> {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version}` |
| val | [`exportKeyingMaterial`](../sig/TLS.md#val-exportkeyingmaterial) | `conn * {context : Word8Vector.vector option, label : string, length : int} -> Word8Vector.vector` |
| val | [`getReadDeadline`](../sig/TLS.md#val-getreaddeadline) | `conn -> NetDeadline.t` |
| val | [`getWriteDeadline`](../sig/TLS.md#val-getwritedeadline) | `conn -> NetDeadline.t` |
| val | [`handshake`](../sig/TLS.md#val-handshake) | `conn -> unit` |
| val | [`handshake'`](../sig/TLS.md#val-handshake-prime) | `conn * NetDeadline.t -> unit` |
| val | [`isClosed`](../sig/TLS.md#val-isclosed) | `conn -> bool` |
| val | [`keyUpdate`](../sig/TLS.md#val-keyupdate) | `conn * {requestPeerUpdate : bool} -> unit` |
| val | [`listen`](../sig/TLS.md#val-listen) | `TlsConfig.server_config * SockAddr.t -> listener` |
| val | [`listen'`](../sig/TLS.md#val-listen-prime) | `TlsConfig.server_config * {addr : SockAddr.t, backlog : int, settings : SockOpt.setting list} -> listener` |
| val | [`listenAny`](../sig/TLS.md#val-listenany) | `TlsConfig.server_config * int -> listener` |
| val | [`listenerAddresses`](../sig/TLS.md#val-listeneraddresses) | `listener -> SockAddr.t list` |
| val | [`localAddr`](../sig/TLS.md#val-localaddr) | `conn -> SockAddr.t option` |
| val | [`peerAddr`](../sig/TLS.md#val-peeraddr) | `conn -> SockAddr.t option` |
| val | [`peerSentCloseNotify`](../sig/TLS.md#val-peersentclosenotify) | `conn -> bool` |
| val | [`read`](../sig/TLS.md#val-read) | `conn * Word8ArraySlice.slice -> int` |
| val | [`readEarlyData`](../sig/TLS.md#val-readearlydata) | `conn * int -> Word8Vector.vector` |
| val | [`readExactly`](../sig/TLS.md#val-readexactly) | `conn * Word8ArraySlice.slice -> unit` |
| val | [`readVec`](../sig/TLS.md#val-readvec) | `conn * int -> Word8Vector.vector` |
| val | [`requestPostHandshakeAuth`](../sig/TLS.md#val-requestposthandshakeauth) | `conn -> unit` |
| val | [`serverConn`](../sig/TLS.md#val-serverconn) | `TlsConfig.server_config * Tcp.conn -> conn` |
| val | [`serverStream`](../sig/TLS.md#val-serverstream) | `TlsConfig.server_config * NetStream.stream -> conn` |
| val | [`setDeadline`](../sig/TLS.md#val-setdeadline) | `conn * NetDeadline.t -> unit` |
| val | [`setReadDeadline`](../sig/TLS.md#val-setreaddeadline) | `conn * NetDeadline.t -> unit` |
| val | [`setWriteDeadline`](../sig/TLS.md#val-setwritedeadline) | `conn * NetDeadline.t -> unit` |
| val | [`shutdownWrite`](../sig/TLS.md#val-shutdownwrite) | `conn -> unit` |
| val | [`toStream`](../sig/TLS.md#val-tostream) | `conn -> NetStream.stream` |
| val | [`wrapListener`](../sig/TLS.md#val-wraplistener) | `TlsConfig.server_config * Tcp.listener -> listener` |
| val | [`write`](../sig/TLS.md#val-write) | `conn * Word8VectorSlice.slice list -> int` |
| val | [`writeAll`](../sig/TLS.md#val-writeall) | `conn * Word8VectorSlice.slice list -> unit` |
| val | [`writeEarlyData`](../sig/TLS.md#val-writeearlydata) | `conn * Word8VectorSlice.slice -> int` |
| val | [`writeString`](../sig/TLS.md#val-writestring) | `conn * string -> unit` |

---

<sub>Generated by runedoc from lib/tls/tls.sml; do not edit.</sub>
