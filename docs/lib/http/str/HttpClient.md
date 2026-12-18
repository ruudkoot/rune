# structure HttpClient

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **HttpClient**

|  |  |
| --- | --- |
| Signature | [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md) |
| Status | required |
| Members | 12 |
| Tests | not listed |
| Source | [lib/http/http\_client.sml](../../../../lib/http/http_client.sml) |

## Synopsis

```sml
structure HttpClient :> HTTP_CLIENT
```

HttpClient: Unified HTTP/1.1, HTTP/2 (h2/h2c), HTTP/3 (QUIC), and HTTPS
client with Alt-Svc, safe cross-origin redirects, cookie jar, proxy/CONNECT
tunnels, automatic decompression, and lib/pki revocation fetchers
(docs/plans/lib/http.md, M8).

## Members

What each means is on [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`client`](../sig/HTTP_CLIENT.md#type-client) | *a type of its own* |
| type | [`client_config`](../sig/HTTP_CLIENT.md#type-client_config) | `{autoDecompress : bool, clock : unit -> DateTime.instant, connectTimeout : Time.time, cookieJar : HttpCookie.jar option, defaultHeaders : HttpTypes.headers, enableAltSvc : bool, followRedirects : bool, limits : {maxBodyBytes : int, maxChunkLineBytes : int, maxDecompressedBytes : int, maxH2ConcurrentStreams : int, maxH2ControlFrames : int, maxH2FrameSize : int, maxH2RapidResets : int, maxHeaderBytes : int, maxHeaderCount : int, maxHpackTableSize : int, maxQpackBlockedStreams : int, maxQpackTableSize : int, maxRedirects : int, maxRequestLineBytes : int, maxWsMessageBytes : int}, maxRedirects : int, protocolPolicy : protocol_policy, proxy : proxy_config, quicVersion : Word32.word, requestTimeout : Time.time, resolver : NetResolver.resolver, tls : TlsConfig.client_config option}` |
| datatype | [`protocol_policy`](../sig/HTTP_CLIENT.md#type-protocol_policy) | `Auto` &#124; `Http1Only` &#124; `Http2Only` &#124; `Http3Only` &#124; `PreferHttp3` |
| datatype | [`proxy_config`](../sig/HTTP_CLIENT.md#type-proxy_config) | `NoProxy` &#124; `HttpProxy` |
| val | [`close`](../sig/HTTP_CLIENT.md#val-close) | `client -> unit` |
| val | [`defaultConfig`](../sig/HTTP_CLIENT.md#val-defaultconfig) | `unit -> client_config` |
| val | [`get`](../sig/HTTP_CLIENT.md#val-get) | `client * string -> {body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version}` |
| val | [`makePkiRevocationFetchers`](../sig/HTTP_CLIENT.md#val-makepkirevocationfetchers) | `client -> {fetchCrl : string -> Word8Vector.vector option, fetchOcsp : {requestDer : Word8Vector.vector, url : string} -> Word8Vector.vector option}` |
| val | [`new`](../sig/HTTP_CLIENT.md#val-new) | `client_config -> client` |
| val | [`post`](../sig/HTTP_CLIENT.md#val-post) | `client * {body : HttpTypes.body, contentType : string, url : string} -> {body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version}` |
| val | [`send`](../sig/HTTP_CLIENT.md#val-send) | `client * {authority : string, body : HttpTypes.body, headers : HttpTypes.headers, method : HttpTypes.method, remoteAddr : SockAddr.t option, scheme : string, target : string, tlsInfo : {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option, trailers : HttpTypes.headers option ref, version : HttpTypes.version} -> {body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version}` |
| val | [`sendWithRedirectCheck`](../sig/HTTP_CLIENT.md#val-sendwithredirectcheck) | `client * (string -> bool) * {authority : string, body : HttpTypes.body, headers : HttpTypes.headers, method : HttpTypes.method, remoteAddr : SockAddr.t option, scheme : string, target : string, tlsInfo : {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option, trailers : HttpTypes.headers option ref, version : HttpTypes.version} -> {body : HttpTypes.body, headers : HttpTypes.headers, reason : string, status : int, trailers : HttpTypes.headers option ref, version : HttpTypes.version}` |

---

<sub>Generated by runedoc from lib/http/http\_client.sml; do not edit.</sub>
