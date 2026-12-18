# structure HttpTypes

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **HttpTypes**

|  |  |
| --- | --- |
| Signature | [`HTTP_TYPES`](../sig/HTTP_TYPES.md) |
| Status | required |
| Members | 78 |
| Tests | not listed |
| Source | [lib/http/http\_types.sml](../../../../lib/http/http_types.sml) |

## Synopsis

```sml
structure HttpTypes :> HTTP_TYPES
```

HttpTypes: Unified HTTP/1.1, HTTP/2, and HTTP/3 request, response, validated
headers, streaming bodies, and RFC 9110 structured header helpers
(docs/plans/lib/http.md, M4).

## Members

What each means is on [`HTTP_TYPES`](../sig/HTTP_TYPES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alt_svc`](../sig/HTTP_TYPES.md#type-alt_svc) | `{host : string option, maxAgeSec : int, port : int, protocol : string}` |
| datatype | [`body`](../sig/HTTP_TYPES.md#type-body) | `Empty` &#124; `Bytes` &#124; `Stream` |
| datatype | [`byte_range`](../sig/HTTP_TYPES.md#type-byte_range) | `RangeSpan` &#124; `RangeFrom` &#124; `RangeSuffix` |
| type | [`headers`](../sig/HTTP_TYPES.md#type-headers) | *a type of its own* |
| datatype | [`method`](../sig/HTTP_TYPES.md#type-method) | `Get` &#124; `Head` &#124; `Post` &#124; `Put` &#124; `Delete` &#124; `Connect` &#124; `Options` &#124; `Trace` &#124; `Patch` &#124; `CustomMethod` |
| type | [`request`](../sig/HTTP_TYPES.md#type-request) | `{authority : string, body : body, headers : headers, method : method, remoteAddr : SockAddr.t option, scheme : string, target : string, tlsInfo : {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option, trailers : headers option ref, version : version}` |
| type | [`response`](../sig/HTTP_TYPES.md#type-response) | `{body : body, headers : headers, reason : string, status : int, trailers : headers option ref, version : version}` |
| type | [`status`](../sig/HTTP_TYPES.md#type-status) | `int` |
| datatype | [`version`](../sig/HTTP_TYPES.md#type-version) | `Http10` &#124; `Http11` &#124; `Http2` &#124; `Http3` |
| val | [`addHeader`](../sig/HTTP_TYPES.md#val-addheader) | `headers * string * string -> headers` |
| val | [`bodyLength`](../sig/HTTP_TYPES.md#val-bodylength) | `body -> IntInf.int option` |
| val | [`bytesResponse`](../sig/HTTP_TYPES.md#val-bytesresponse) | `int * string * Word8Vector.vector -> response` |
| val | [`closeBody`](../sig/HTTP_TYPES.md#val-closebody) | `body -> unit` |
| val | [`emptyHeaders`](../sig/HTTP_TYPES.md#val-emptyheaders) | `headers` |
| val | [`etagMatches`](../sig/HTTP_TYPES.md#val-etagmatches) | `{a : string, b : string, strong : bool} -> bool` |
| val | [`formatAltSvc`](../sig/HTTP_TYPES.md#val-formataltsvc) | `alt_svc -> string` |
| val | [`getAllHeaders`](../sig/HTTP_TYPES.md#val-getallheaders) | `headers * string -> string list` |
| val | [`getHeader`](../sig/HTTP_TYPES.md#val-getheader) | `headers * string -> string option` |
| val | [`hasHeader`](../sig/HTTP_TYPES.md#val-hasheader) | `headers * string -> bool` |
| val | [`headersFromList`](../sig/HTTP_TYPES.md#val-headersfromlist) | `(string * string) list -> headers` |
| val | [`headersToList`](../sig/HTTP_TYPES.md#val-headerstolist) | `headers -> (string * string) list` |
| val | [`isIdempotentMethod`](../sig/HTTP_TYPES.md#val-isidempotentmethod) | `method -> bool` |
| val | [`isSafeMethod`](../sig/HTTP_TYPES.md#val-issafemethod) | `method -> bool` |
| val | [`isValidFieldName`](../sig/HTTP_TYPES.md#val-isvalidfieldname) | `string -> bool` |
| val | [`isValidFieldValue`](../sig/HTTP_TYPES.md#val-isvalidfieldvalue) | `string -> bool` |
| val | [`jsonBody`](../sig/HTTP_TYPES.md#val-jsonbody) | `Json.value -> body` |
| val | [`jsonResponse`](../sig/HTTP_TYPES.md#val-jsonresponse) | `int * Json.value -> response` |
| val | [`makeRequest`](../sig/HTTP_TYPES.md#val-makerequest) | `{body : body, headers : headers, method : method, url : string} -> request` |
| val | [`makeResponse`](../sig/HTTP_TYPES.md#val-makeresponse) | `{body : body, headers : headers, status : int} -> response` |
| val | [`mergeHeaders`](../sig/HTTP_TYPES.md#val-mergeheaders) | `headers * headers -> headers` |
| val | [`methodFromString`](../sig/HTTP_TYPES.md#val-methodfromstring) | `string -> method` |
| val | [`methodToString`](../sig/HTTP_TYPES.md#val-methodtostring) | `method -> string` |
| val | [`parseAccept`](../sig/HTTP_TYPES.md#val-parseaccept) | `string -> (string * int) list` |
| val | [`parseAltSvc`](../sig/HTTP_TYPES.md#val-parsealtsvc) | `string -> alt_svc list` |
| val | [`parseByteRange`](../sig/HTTP_TYPES.md#val-parsebyterange) | `string -> byte_range list option` |
| val | [`parseCacheControl`](../sig/HTTP_TYPES.md#val-parsecachecontrol) | `string -> (string * string option) list` |
| val | [`readBodyBytes`](../sig/HTTP_TYPES.md#val-readbodybytes) | `{maxBytes : int} -> body -> Word8Vector.vector` |
| val | [`readBodyJson`](../sig/HTTP_TYPES.md#val-readbodyjson) | `{maxBytes : int} -> body -> Json.value` |
| val | [`readBodyText`](../sig/HTTP_TYPES.md#val-readbodytext) | `{maxBytes : int} -> body -> string` |
| val | [`reasonPhrase`](../sig/HTTP_TYPES.md#val-reasonphrase) | `int -> string` |
| val | [`removeHeader`](../sig/HTTP_TYPES.md#val-removeheader) | `headers * string -> headers` |
| val | [`setHeader`](../sig/HTTP_TYPES.md#val-setheader) | `headers * string * string -> headers` |
| val | [`statusBadGateway`](../sig/HTTP_TYPES.md#val-statusbadgateway) | `int` |
| val | [`statusBadRequest`](../sig/HTTP_TYPES.md#val-statusbadrequest) | `int` |
| val | [`statusConflict`](../sig/HTTP_TYPES.md#val-statusconflict) | `int` |
| val | [`statusCreated`](../sig/HTTP_TYPES.md#val-statuscreated) | `int` |
| val | [`statusForbidden`](../sig/HTTP_TYPES.md#val-statusforbidden) | `int` |
| val | [`statusFound`](../sig/HTTP_TYPES.md#val-statusfound) | `int` |
| val | [`statusGatewayTimeout`](../sig/HTTP_TYPES.md#val-statusgatewaytimeout) | `int` |
| val | [`statusGone`](../sig/HTTP_TYPES.md#val-statusgone) | `int` |
| val | [`statusHttpVersionNotSupported`](../sig/HTTP_TYPES.md#val-statushttpversionnotsupported) | `int` |
| val | [`statusInternalServerError`](../sig/HTTP_TYPES.md#val-statusinternalservererror) | `int` |
| val | [`statusLengthRequired`](../sig/HTTP_TYPES.md#val-statuslengthrequired) | `int` |
| val | [`statusMethodNotAllowed`](../sig/HTTP_TYPES.md#val-statusmethodnotallowed) | `int` |
| val | [`statusMovedPermanently`](../sig/HTTP_TYPES.md#val-statusmovedpermanently) | `int` |
| val | [`statusNoContent`](../sig/HTTP_TYPES.md#val-statusnocontent) | `int` |
| val | [`statusNotFound`](../sig/HTTP_TYPES.md#val-statusnotfound) | `int` |
| val | [`statusNotImplemented`](../sig/HTTP_TYPES.md#val-statusnotimplemented) | `int` |
| val | [`statusNotModified`](../sig/HTTP_TYPES.md#val-statusnotmodified) | `int` |
| val | [`statusOk`](../sig/HTTP_TYPES.md#val-statusok) | `int` |
| val | [`statusPartialContent`](../sig/HTTP_TYPES.md#val-statuspartialcontent) | `int` |
| val | [`statusPayloadTooLarge`](../sig/HTTP_TYPES.md#val-statuspayloadtoolarge) | `int` |
| val | [`statusPermanentRedirect`](../sig/HTTP_TYPES.md#val-statuspermanentredirect) | `int` |
| val | [`statusPreconditionFailed`](../sig/HTTP_TYPES.md#val-statuspreconditionfailed) | `int` |
| val | [`statusRangeNotSatisfiable`](../sig/HTTP_TYPES.md#val-statusrangenotsatisfiable) | `int` |
| val | [`statusRequestHeaderFieldsTooLarge`](../sig/HTTP_TYPES.md#val-statusrequestheaderfieldstoolarge) | `int` |
| val | [`statusRequestTimeout`](../sig/HTTP_TYPES.md#val-statusrequesttimeout) | `int` |
| val | [`statusSeeOther`](../sig/HTTP_TYPES.md#val-statusseeother) | `int` |
| val | [`statusServiceUnavailable`](../sig/HTTP_TYPES.md#val-statusserviceunavailable) | `int` |
| val | [`statusSwitchingProtocols`](../sig/HTTP_TYPES.md#val-statusswitchingprotocols) | `int` |
| val | [`statusTemporaryRedirect`](../sig/HTTP_TYPES.md#val-statustemporaryredirect) | `int` |
| val | [`statusTooManyRequests`](../sig/HTTP_TYPES.md#val-statustoomanyrequests) | `int` |
| val | [`statusUnauthorized`](../sig/HTTP_TYPES.md#val-statusunauthorized) | `int` |
| val | [`statusUnsupportedMediaType`](../sig/HTTP_TYPES.md#val-statusunsupportedmediatype) | `int` |
| val | [`statusUriTooLong`](../sig/HTTP_TYPES.md#val-statusuritoolong) | `int` |
| val | [`textBody`](../sig/HTTP_TYPES.md#val-textbody) | `string -> body` |
| val | [`textResponse`](../sig/HTTP_TYPES.md#val-textresponse) | `int * string -> response` |
| val | [`versionToString`](../sig/HTTP_TYPES.md#val-versiontostring) | `version -> string` |

---

<sub>Generated by runedoc from lib/http/http\_types.sml; do not edit.</sub>
