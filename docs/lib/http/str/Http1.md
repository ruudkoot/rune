# structure Http1

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **Http1**

|  |  |
| --- | --- |
| Signature | [`HTTP1`](../sig/HTTP1.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/http/http1.sml](../../../../lib/http/http1.sml) |

## Synopsis

```sml
structure Http1 :> HTTP1
```

Http1: Pure sans-I/O RFC 9112 HTTP/1.1 incremental parser and wire serializer
with strict request-smuggling defenses and 1-byte chunk invariance
(docs/plans/lib/http.md, M5).

## Members

What each means is on [`HTTP1`](../sig/HTTP1.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`event`](../sig/HTTP1.md#type-event) | `Head` &#124; `BodyChunk` &#124; `Trailers` &#124; `MessageDone` |
| type | [`request_head`](../sig/HTTP1.md#type-request_head) | `{headers : HttpTypes.headers, keepAlive : bool, method : HttpTypes.method, target : string, version : HttpTypes.version}` |
| type | [`request_parser`](../sig/HTTP1.md#type-request_parser) | *a type of its own* |
| type | [`response_head`](../sig/HTTP1.md#type-response_head) | `{headers : HttpTypes.headers, keepAlive : bool, reason : string, status : int, version : HttpTypes.version}` |
| type | [`response_parser`](../sig/HTTP1.md#type-response_parser) | *a type of its own* |
| val | [`encodeChunk`](../sig/HTTP1.md#val-encodechunk) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`eofResponse`](../sig/HTTP1.md#val-eofresponse) | `response_parser -> response_head event list` |
| val | [`feedRequest`](../sig/HTTP1.md#val-feedrequest) | `request_parser * Word8VectorSlice.slice -> request_head event list` |
| val | [`feedResponse`](../sig/HTTP1.md#val-feedresponse) | `response_parser * Word8VectorSlice.slice -> response_head event list` |
| val | [`finalChunk`](../sig/HTTP1.md#val-finalchunk) | `HttpTypes.headers option -> Word8Vector.vector` |
| val | [`newRequestParser`](../sig/HTTP1.md#val-newrequestparser) | `{maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int} -> request_parser` |
| val | [`newResponseParser`](../sig/HTTP1.md#val-newresponseparser) | `{maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int} * {requestMethod : HttpTypes.method} -> response_parser` |
| val | [`serializeRequestHead`](../sig/HTTP1.md#val-serializerequesthead) | `{authority : string, body : HttpTypes.body, headers : HttpTypes.headers, method : HttpTypes.method, remoteAddr : SockAddr.t option, scheme : string, target : string, tlsInfo : {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option, trailers : HttpTypes.headers option ref, version : HttpTypes.version} -> Word8Vector.vector` |
| val | [`serializeResponseHead`](../sig/HTTP1.md#val-serializeresponsehead) | `{body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version} -> Word8Vector.vector` |

---

<sub>Generated by runedoc from lib/http/http1.sml; do not edit.</sub>
