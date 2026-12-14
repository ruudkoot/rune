# structure XmlDsig

[XML Digital Signatures](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XmlDsig**

|  |  |
| --- | --- |
| Signature | [`XML_DSIG`](../sig/XML_DSIG.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/xmldsig/xmldsig.sml](../../../../lib/xmldsig/xmldsig.sml) |

## Synopsis

```sml
structure XmlDsig :> XML_DSIG
```

W3C XML Digital Signatures 1.1, ETSI XAdES-BES, X.509 DER via lib/asn1,
pure-SML RSA PKCS\#1 v1.5, and deterministic RFC 6979 ECDSA P-256/P-384
(docs/plans/lib/odf.md, M1).

## Members

What each means is on [`XML_DSIG`](../sig/XML_DSIG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cert_info`](../sig/XML_DSIG.md#type-cert_info) | `{der : Word8Vector.vector, issuer : string, notAfter : DateTime.instant option, notBefore : DateTime.instant option, publicKey : public_key, serialHex : string, subject : string}` |
| datatype | [`digest_alg`](../sig/XML_DSIG.md#type-digest_alg) | `DSha1` &#124; `DSha256` &#124; `DSha384` &#124; `DSha512` |
| datatype | [`private_key`](../sig/XML_DSIG.md#type-private_key) | `RsaKey` &#124; `EcdsaP256Key` &#124; `EcdsaP384Key` &#124; `Pkcs8Der` |
| datatype | [`public_key`](../sig/XML_DSIG.md#type-public_key) | `PubRsa` &#124; `PubEcdsaP256` &#124; `PubEcdsaP384` &#124; `PubUnknown` |
| datatype | [`sig_alg`](../sig/XML_DSIG.md#type-sig_alg) | `RsaSha1` &#124; `RsaSha256` &#124; `RsaSha384` &#124; `RsaSha512` &#124; `EcdsaSha256` &#124; `EcdsaSha384` |
| type | [`transform_hook`](../sig/XML_DSIG.md#type-transform_hook) | `string * {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} * Word8Vector.vector -> Word8Vector.vector option` |
| type | [`verify_result`](../sig/XML_DSIG.md#type-verify_result) | `{algorithm : sig_alg, certificates : cert_info list, signatureId : string option, signedUris : string list, signingTime : DateTime.instant option, status : verify_status, xades : xades_info option}` |
| datatype | [`verify_status`](../sig/XML_DSIG.md#type-verify_status) | `Valid` &#124; `DigestMismatch` &#124; `SignatureInvalid` &#124; `UnsupportedAlgorithm` &#124; `MalformedSignature` |
| type | [`xades_info`](../sig/XML_DSIG.md#type-xades_info) | `{certDigestHex : string option, signingTime : DateTime.instant option}` |
| exception | [`SigError`](../sig/XML_DSIG.md#exn-sigerror) | `of string` |
| val | [`buildXadesObject`](../sig/XML_DSIG.md#val-buildxadesobject) | `{certificateDer : Word8Vector.vector, digestAlg : digest_alg, signatureId : string, signingTime : DateTime.instant} -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} * string` |
| val | [`c14nFormOfUri`](../sig/XML_DSIG.md#val-c14nformofuri) | `string * string list -> Xml.canonical_form option` |
| val | [`digestBytes`](../sig/XML_DSIG.md#val-digestbytes) | `digest_alg * Word8Vector.vector -> Word8Vector.vector` |
| val | [`digestUri`](../sig/XML_DSIG.md#val-digesturi) | `digest_alg -> string` |
| val | [`makeSelfSignedCertDer`](../sig/XML_DSIG.md#val-makeselfsignedcertder) | `{privateKey : private_key, subjectCn : string} -> Word8Vector.vector` |
| val | [`nsDs`](../sig/XML_DSIG.md#val-nsds) | `string` |
| val | [`nsXades`](../sig/XML_DSIG.md#val-nsxades) | `string` |
| val | [`parseCertDer`](../sig/XML_DSIG.md#val-parsecertder) | `Word8Vector.vector -> cert_info` |
| val | [`parseDigestUri`](../sig/XML_DSIG.md#val-parsedigesturi) | `string -> digest_alg option` |
| val | [`parseSigUri`](../sig/XML_DSIG.md#val-parsesiguri) | `string -> sig_alg option` |
| val | [`sigDigestAlg`](../sig/XML_DSIG.md#val-sigdigestalg) | `sig_alg -> digest_alg` |
| val | [`sigUri`](../sig/XML_DSIG.md#val-siguri) | `sig_alg -> string` |
| val | [`signBytes`](../sig/XML_DSIG.md#val-signbytes) | `sig_alg * private_key * Word8Vector.vector -> Word8Vector.vector` |
| val | [`uriC14n10`](../sig/XML_DSIG.md#val-uric14n10) | `string` |
| val | [`uriC14n11`](../sig/XML_DSIG.md#val-uric14n11) | `string` |
| val | [`uriExcC14n`](../sig/XML_DSIG.md#val-uriexcc14n) | `string` |
| val | [`verifyBytes`](../sig/XML_DSIG.md#val-verifybytes) | `sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -> bool` |
| val | [`verifySignatureElement`](../sig/XML_DSIG.md#val-verifysignatureelement) | `{customTransforms : transform_hook list, inheritedNs : (string option * string) list, resolveUri : string -> Word8Vector.vector option, sigElem : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}} -> verify_result` |

---

<sub>Generated by runedoc from lib/xmldsig/xmldsig.sml; do not edit.</sub>
