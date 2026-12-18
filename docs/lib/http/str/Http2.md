# structure Http2

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **Http2**

|  |  |
| --- | --- |
| Signature | [`HTTP2`](../sig/HTTP2.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/http/http2.sml](../../../../lib/http/http2.sml) |

## Synopsis

```sml
structure Http2 :> HTTP2
```

Http2: Pure sans-I/O RFC 9113 HTTP/2 connection and stream engine with
HPACK, CONTINUATION assembly, connection/stream flow control, RFC 8441
Extended CONNECT, and CVE-2023-44487 Rapid Reset defense
(docs/plans/lib/http.md, M6).

## Members

What each means is on [`HTTP2`](../sig/HTTP2.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`conn`](../sig/HTTP2.md#type-conn) | *a type of its own* |
| datatype | [`event`](../sig/HTTP2.md#type-event) | `RequestHead` &#124; `ResponseHead` &#124; `DataChunk` &#124; `Trailers` &#124; `StreamReset` &#124; `GoAway` &#124; `PingAck` &#124; `SettingsAck` |
| val | [`clientPreface`](../sig/HTTP2.md#val-clientpreface) | `Word8Vector.vector` |
| val | [`errCancel`](../sig/HTTP2.md#val-errcancel) | `IntInf.int` |
| val | [`errCompressionError`](../sig/HTTP2.md#val-errcompressionerror) | `IntInf.int` |
| val | [`errConnectError`](../sig/HTTP2.md#val-errconnecterror) | `IntInf.int` |
| val | [`errEnhanceYourCalm`](../sig/HTTP2.md#val-errenhanceyourcalm) | `IntInf.int` |
| val | [`errFlowControlError`](../sig/HTTP2.md#val-errflowcontrolerror) | `IntInf.int` |
| val | [`errFrameSizeError`](../sig/HTTP2.md#val-errframesizeerror) | `IntInf.int` |
| val | [`errHttp11Required`](../sig/HTTP2.md#val-errhttp11required) | `IntInf.int` |
| val | [`errInadequateSecurity`](../sig/HTTP2.md#val-errinadequatesecurity) | `IntInf.int` |
| val | [`errInternalError`](../sig/HTTP2.md#val-errinternalerror) | `IntInf.int` |
| val | [`errNoError`](../sig/HTTP2.md#val-errnoerror) | `IntInf.int` |
| val | [`errProtocolError`](../sig/HTTP2.md#val-errprotocolerror) | `IntInf.int` |
| val | [`errRefusedStream`](../sig/HTTP2.md#val-errrefusedstream) | `IntInf.int` |
| val | [`errSettingsTimeout`](../sig/HTTP2.md#val-errsettingstimeout) | `IntInf.int` |
| val | [`errStreamClosed`](../sig/HTTP2.md#val-errstreamclosed) | `IntInf.int` |
| val | [`feed`](../sig/HTTP2.md#val-feed) | `conn * Word8VectorSlice.slice -> event list` |
| val | [`isClosed`](../sig/HTTP2.md#val-isclosed) | `conn -> bool` |
| val | [`newClient`](../sig/HTTP2.md#val-newclient) | `{maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int} -> conn` |
| val | [`newServer`](../sig/HTTP2.md#val-newserver) | `{maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int} -> conn` |
| val | [`openRequest`](../sig/HTTP2.md#val-openrequest) | `conn * {authority : string, body : HttpTypes.body, headers : HttpTypes.headers, method : HttpTypes.method, remoteAddr : SockAddr.t option, scheme : string, target : string, tlsInfo : {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option, trailers : HttpTypes.headers option ref, version : HttpTypes.version} * {endStream : bool, protocol : string option} -> int` |
| val | [`peerSupportsExtendedConnect`](../sig/HTTP2.md#val-peersupportsextendedconnect) | `conn -> bool` |
| val | [`resetStream`](../sig/HTTP2.md#val-resetstream) | `conn * int * IntInf.int -> unit` |
| val | [`sendData`](../sig/HTTP2.md#val-senddata) | `conn * int * Word8Vector.vector * {endStream : bool} -> unit` |
| val | [`sendGoAway`](../sig/HTTP2.md#val-sendgoaway) | `conn * IntInf.int * string -> unit` |
| val | [`sendPing`](../sig/HTTP2.md#val-sendping) | `conn * Word8Vector.vector -> unit` |
| val | [`sendResponseHead`](../sig/HTTP2.md#val-sendresponsehead) | `conn * int * {body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version} * {endStream : bool} -> unit` |
| val | [`sendTrailers`](../sig/HTTP2.md#val-sendtrailers) | `conn * int * HttpTypes.headers -> unit` |
| val | [`takeOutput`](../sig/HTTP2.md#val-takeoutput) | `conn -> Word8Vector.vector` |

---

<sub>Generated by runedoc from lib/http/http2.sml; do not edit.</sub>
