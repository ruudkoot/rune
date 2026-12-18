# structure Http3

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **Http3**

|  |  |
| --- | --- |
| Signature | [`HTTP3`](../sig/HTTP3.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/http/http3.sml](../../../../lib/http/http3.sml) |

## Synopsis

```sml
structure Http3 :> HTTP3
```

Http3: Pure sans-I/O RFC 9114 HTTP/3 protocol engine over QuicConn
(docs/plans/lib/http.md, M7).

## Members

What each means is on [`HTTP3`](../sig/HTTP3.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`event`](../sig/HTTP3.md#type-event) | `RequestHead` &#124; `ResponseHead` &#124; `DataChunk` &#124; `Trailers` &#124; `StreamReset` &#124; `GoAway` |
| type | [`session`](../sig/HTTP3.md#type-session) | *a type of its own* |
| val | [`ensureControlStreams`](../sig/HTTP3.md#val-ensurecontrolstreams) | `session -> unit` |
| val | [`errClosedCriticalStream`](../sig/HTTP3.md#val-errclosedcriticalstream) | `IntInf.int` |
| val | [`errConnectError`](../sig/HTTP3.md#val-errconnecterror) | `IntInf.int` |
| val | [`errExcessiveLoad`](../sig/HTTP3.md#val-errexcessiveload) | `IntInf.int` |
| val | [`errFrameError`](../sig/HTTP3.md#val-errframeerror) | `IntInf.int` |
| val | [`errFrameUnexpected`](../sig/HTTP3.md#val-errframeunexpected) | `IntInf.int` |
| val | [`errGeneralProtocolError`](../sig/HTTP3.md#val-errgeneralprotocolerror) | `IntInf.int` |
| val | [`errIdError`](../sig/HTTP3.md#val-erriderror) | `IntInf.int` |
| val | [`errInternalError`](../sig/HTTP3.md#val-errinternalerror) | `IntInf.int` |
| val | [`errMessageError`](../sig/HTTP3.md#val-errmessageerror) | `IntInf.int` |
| val | [`errMissingSettings`](../sig/HTTP3.md#val-errmissingsettings) | `IntInf.int` |
| val | [`errNoError`](../sig/HTTP3.md#val-errnoerror) | `IntInf.int` |
| val | [`errQpackDecompressionFailed`](../sig/HTTP3.md#val-errqpackdecompressionfailed) | `IntInf.int` |
| val | [`errRequestCancelled`](../sig/HTTP3.md#val-errrequestcancelled) | `IntInf.int` |
| val | [`errRequestIncomplete`](../sig/HTTP3.md#val-errrequestincomplete) | `IntInf.int` |
| val | [`errRequestRejected`](../sig/HTTP3.md#val-errrequestrejected) | `IntInf.int` |
| val | [`errSettingsError`](../sig/HTTP3.md#val-errsettingserror) | `IntInf.int` |
| val | [`errStreamCreationError`](../sig/HTTP3.md#val-errstreamcreationerror) | `IntInf.int` |
| val | [`errVersionFallback`](../sig/HTTP3.md#val-errversionfallback) | `IntInf.int` |
| val | [`newClient`](../sig/HTTP3.md#val-newclient) | `QuicConn.conn * {maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int} -> session` |
| val | [`newServer`](../sig/HTTP3.md#val-newserver) | `QuicConn.conn * {maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int} -> session` |
| val | [`onQuicEvent`](../sig/HTTP3.md#val-onquicevent) | `session * QuicConn.event -> event list` |
| val | [`openRequest`](../sig/HTTP3.md#val-openrequest) | `session * {authority : string, body : HttpTypes.body, headers : HttpTypes.headers, method : HttpTypes.method, remoteAddr : SockAddr.t option, scheme : string, target : string, tlsInfo : {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option, trailers : HttpTypes.headers option ref, version : HttpTypes.version} * {endStream : bool} -> IntInf.int` |
| val | [`sendData`](../sig/HTTP3.md#val-senddata) | `session * IntInf.int * Word8Vector.vector * {endStream : bool} -> unit` |
| val | [`sendGoAway`](../sig/HTTP3.md#val-sendgoaway) | `session * IntInf.int -> unit` |
| val | [`sendResponseHead`](../sig/HTTP3.md#val-sendresponsehead) | `session * IntInf.int * {body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version} * {endStream : bool} -> unit` |
| val | [`sendTrailers`](../sig/HTTP3.md#val-sendtrailers) | `session * IntInf.int * HttpTypes.headers -> unit` |

---

<sub>Generated by runedoc from lib/http/http3.sml; do not edit.</sub>
