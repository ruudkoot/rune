# structure XmlDsig

[XML Digital Signatures](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XmlDsig**

|  |  |
| --- | --- |
| Signature | [`XML_DSIG`](../sig/XML_DSIG.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/xmldsig/xmldsig.sml](../../../../lib/xmldsig/xmldsig.sml) |

## Synopsis

```sml
structure XmlDsig :> XML_DSIG
```

W3C XML Digital Signatures 1.1 and ETSI XAdES-BES over lib/crypto and lib/pki
(docs/plans/lib/odf.md, M1; docs/plans/lib/pki.md, M11).

## Members

What each means is on [`XML_DSIG`](../sig/XML_DSIG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cert_info`](../sig/XML_DSIG.md#type-cert_info) | `{extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}` |
| type | [`digest_alg`](../sig/XML_DSIG.md#type-digest_alg) | `PkiAlg.hash_alg` |
| type | [`error_info`](../sig/XML_DSIG.md#type-error_info) | `{code : string, kind : error_kind, message : string}` |
| datatype | [`error_kind`](../sig/XML_DSIG.md#type-error_kind) | `ErrMalformedXml` &#124; `ErrMalformedDer` &#124; `ErrMalformedBase64` &#124; `ErrMalformedKey` &#124; `ErrUnsupportedAlgorithm` &#124; `ErrCryptographicFailure` &#124; `ErrReference` |
| datatype | [`private_key`](../sig/XML_DSIG.md#type-private_key) | `PrivRsa` &#124; `PrivEc` &#124; `PrivEd25519` &#124; `PrivEd448` &#124; `PrivX25519` &#124; `PrivX448` |
| datatype | [`public_key`](../sig/XML_DSIG.md#type-public_key) | `PubRsa` &#124; `PubEc` &#124; `PubEd25519` &#124; `PubEd448` &#124; `PubX25519` &#124; `PubX448` |
| type | [`sig_alg`](../sig/XML_DSIG.md#type-sig_alg) | `PkiAlg.sig_alg` |
| type | [`transform_hook`](../sig/XML_DSIG.md#type-transform_hook) | `string * {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} * Word8Vector.vector -> Word8Vector.vector option` |
| datatype | [`trust_policy`](../sig/XML_DSIG.md#type-trust_policy) | `EmbeddedKeyInfo` &#124; `ExplicitKey` &#124; `TrustAnchors` |
| type | [`verify_result`](../sig/XML_DSIG.md#type-verify_result) | `{algorithm : PkiAlg.sig_alg, certificates : cert_info list, signatureId : string option, signedUris : string list, signingTime : DateTime.instant option, status : verify_status, xades : xades_info option}` |
| datatype | [`verify_status`](../sig/XML_DSIG.md#type-verify_status) | `Valid` &#124; `DigestMismatch` &#124; `SignatureInvalid` &#124; `UnsupportedAlgorithm` &#124; `MalformedSignature` |
| type | [`xades_info`](../sig/XML_DSIG.md#type-xades_info) | `{certDigestHex : string option, signingTime : DateTime.instant option}` |
| exception | [`SigError`](../sig/XML_DSIG.md#exn-sigerror) | `of string` |
| exception | [`XmlDsigError`](../sig/XML_DSIG.md#exn-xmldsigerror) | `of error_info` |
| val | [`buildXadesObject`](../sig/XML_DSIG.md#val-buildxadesobject) | `{certificateDer : Word8Vector.vector, digestAlg : PkiAlg.hash_alg, signatureId : string, signingTime : DateTime.instant} -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} * string` |
| val | [`c14nFormOfUri`](../sig/XML_DSIG.md#val-c14nformofuri) | `string * string list -> Xml.canonical_form option` |
| val | [`classifyError`](../sig/XML_DSIG.md#val-classifyerror) | `string -> error_info` |
| val | [`digestBytes`](../sig/XML_DSIG.md#val-digestbytes) | `PkiAlg.hash_alg * Word8Vector.vector -> Word8Vector.vector` |
| val | [`digestUri`](../sig/XML_DSIG.md#val-digesturi) | `PkiAlg.hash_alg -> string` |
| val | [`formatError`](../sig/XML_DSIG.md#val-formaterror) | `error_info -> string` |
| val | [`makeSelfSignedCertDer`](../sig/XML_DSIG.md#val-makeselfsignedcertder) | `{privateKey : PkiKey.private_key, subjectCn : string} -> Word8Vector.vector` |
| val | [`nsDs`](../sig/XML_DSIG.md#val-nsds) | `string` |
| val | [`nsXades`](../sig/XML_DSIG.md#val-nsxades) | `string` |
| val | [`parseCertDer`](../sig/XML_DSIG.md#val-parsecertder) | `Word8Vector.vector -> cert_info` |
| val | [`parseDigestUri`](../sig/XML_DSIG.md#val-parsedigesturi) | `string -> PkiAlg.hash_alg option` |
| val | [`parseSigUri`](../sig/XML_DSIG.md#val-parsesiguri) | `string -> PkiAlg.sig_alg option` |
| val | [`sigDigestAlg`](../sig/XML_DSIG.md#val-sigdigestalg) | `PkiAlg.sig_alg -> PkiAlg.hash_alg` |
| val | [`sigUri`](../sig/XML_DSIG.md#val-siguri) | `PkiAlg.sig_alg -> string` |
| val | [`signBytes`](../sig/XML_DSIG.md#val-signbytes) | `PkiAlg.sig_alg * PkiKey.private_key * Word8Vector.vector -> Word8Vector.vector` |
| val | [`uriC14n10`](../sig/XML_DSIG.md#val-uric14n10) | `string` |
| val | [`uriC14n11`](../sig/XML_DSIG.md#val-uric14n11) | `string` |
| val | [`uriExcC14n`](../sig/XML_DSIG.md#val-uriexcc14n) | `string` |
| val | [`verifyBytes`](../sig/XML_DSIG.md#val-verifybytes) | `PkiAlg.sig_alg * PkiKey.public_key * Word8Vector.vector * Word8Vector.vector -> bool` |
| val | [`verifySignatureElement`](../sig/XML_DSIG.md#val-verifysignatureelement) | `{customTransforms : transform_hook list, inheritedNs : (string option * string) list, resolveUri : string -> Word8Vector.vector option, sigElem : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}} -> verify_result` |
| val | [`verifySignatureElementWith`](../sig/XML_DSIG.md#val-verifysignatureelementwith) | `{customTransforms : transform_hook list, inheritedNs : (string option * string) list, resolveUri : string -> Word8Vector.vector option, sigElem : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, trustPolicy : trust_policy} -> verify_result` |

---

<sub>Generated by runedoc from lib/xmldsig/xmldsig.sml; do not edit.</sub>
