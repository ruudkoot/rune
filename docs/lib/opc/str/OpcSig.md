# structure OpcSig

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OpcSig**

|  |  |
| --- | --- |
| Signature | [`OPC_SIG`](../sig/OPC_SIG.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/opc/opc\_dsig.sml](../../../../lib/opc/opc_dsig.sml) |

## Synopsis

```sml
structure OpcSig :> OPC_SIG
```

ISO/IEC 29500-2 section 13 OPC XML Digital Signatures: OPC Relationship
Transform and OPC signature packaging delegating W3C XMLDSig 1.1, X.509 DER,
RSA PKCS\#1 v1.5, and ECDSA P-256/P-384 to shared lib/xmldsig
(docs/plans/lib/ooxml.md, M3; docs/plans/lib/odf.md, M1).

## Members

What each means is on [`OPC_SIG`](../sig/OPC_SIG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cert_info`](../sig/OPC_SIG.md#type-cert_info) | `{extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}` |
| type | [`digest_alg`](../sig/OPC_SIG.md#type-digest_alg) | `PkiAlg.hash_alg` |
| datatype | [`private_key`](../sig/OPC_SIG.md#type-private_key) | `PrivRsa` &#124; `PrivEc` &#124; `PrivEd25519` &#124; `PrivEd448` &#124; `PrivX25519` &#124; `PrivX448` |
| datatype | [`public_key`](../sig/OPC_SIG.md#type-public_key) | `PubRsa` &#124; `PubEc` &#124; `PubEd25519` &#124; `PubEd448` &#124; `PubX25519` &#124; `PubX448` |
| type | [`sig_alg`](../sig/OPC_SIG.md#type-sig_alg) | `PkiAlg.sig_alg` |
| type | [`signature_info`](../sig/OPC_SIG.md#type-signature_info) | `{algorithm : PkiAlg.sig_alg, certificates : cert_info list, partName : OpcUri.part_name, signatureId : string option, signedParts : OpcUri.part_name list, signingTime : DateTime.instant option}` |
| type | [`verify_report`](../sig/OPC_SIG.md#type-verify_report) | `{info : signature_info, status : verify_status}` |
| datatype | [`verify_status`](../sig/OPC_SIG.md#type-verify_status) | `Valid` &#124; `DigestMismatch` &#124; `SignatureInvalid` &#124; `UnsupportedAlgorithm` &#124; `MalformedSignature` |
| exception | [`SigError`](../sig/OPC_SIG.md#exn-sigerror) | `of string` |
| val | [`createSignatureDoc`](../sig/OPC_SIG.md#val-createsignaturedoc) | `{algorithm : PkiAlg.sig_alg, certificateDer : Word8Vector.vector, parts : (OpcUri.part_name * string * Word8Vector.vector) list, privateKey : private_key, relsToSign : (OpcUri.part_name * {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} * string list) list, signingTime : DateTime.instant option} -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`makeSelfSignedCertDer`](../sig/OPC_SIG.md#val-makeselfsignedcertder) | `{privateKey : private_key, subjectCn : string} -> Word8Vector.vector` |
| val | [`parseCertDer`](../sig/OPC_SIG.md#val-parsecertder) | `Word8Vector.vector -> cert_info` |
| val | [`relationshipTransform`](../sig/OPC_SIG.md#val-relationshiptransform) | `{relsDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}, sourceIds : string list, sourceTypes : string list} -> string` |
| val | [`signBytes`](../sig/OPC_SIG.md#val-signbytes) | `PkiAlg.sig_alg * private_key * Word8Vector.vector -> Word8Vector.vector` |
| val | [`verifyBytes`](../sig/OPC_SIG.md#val-verifybytes) | `PkiAlg.sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -> bool` |
| val | [`verifySignatureDoc`](../sig/OPC_SIG.md#val-verifysignaturedoc) | `{partName : OpcUri.part_name, readPart : OpcUri.part_name -> Word8Vector.vector option, sigDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}} -> verify_report` |

---

<sub>Generated by runedoc from lib/opc/opc\_dsig.sml; do not edit.</sub>
