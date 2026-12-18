# signature OPC_SIG

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC_SIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_dsig\_sig.sml](../../../../lib/opc/opc_dsig_sig.sml) |

## Synopsis

```sml
signature OPC_SIG
structure OpcSig :> OPC_SIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpcSig`](../str/OpcSig.md) | ISO/IEC 29500-2 section 13 OPC XML Digital Signatures: OPC Relationship Transform and OPC signature packaging delegating W3C XMLDSig 1.1, X.509 DER, RSA PKCS\#1 v1.5, and ECDSA P-256/P-384 to shared lib/xmldsig (docs/plans/lib/ooxml.md, M3; docs/plans/lib/odf.md, M1). | [lib/opc/opc\_dsig.sml](../../../../lib/opc/opc_dsig.sml) |

ISO/IEC 29500-2 section 13 OPC Digital Signatures: W3C XMLDSig, OPC
Relationship Transform, Exclusive C14N (`lib/xml`), SHA-1/256/384/512
(`lib/digest`), X.509 certificate extraction (`lib/asn1`), and pure-SML
RSA PKCS\#1 v1.5 and ECDSA P-256/P-384 verification and signing.

## Interface

<pre>
signature OPC_SIG =
sig
  datatype <a href="#type-digest_alg">digest_alg</a> = datatype XmlDsig.digest_alg
  datatype <a href="#type-sig_alg">sig_alg</a> = datatype XmlDsig.sig_alg
  datatype <a href="#type-public_key">public_key</a> = datatype XmlDsig.public_key
  type <a href="#type-cert_info">cert_info</a> = XmlDsig.cert_info
  datatype <a href="#type-private_key">private_key</a> = datatype XmlDsig.private_key
  type <a href="#type-signature_info">signature_info</a> = {
    <a href="#fld-signature_info.partname">partName</a> : OpcUri.part_name,
    <a href="#fld-signature_info.signatureid">signatureId</a> : string option,
    <a href="#fld-signature_info.signingtime">signingTime</a> : DateTime.instant option,
    <a href="#fld-signature_info.algorithm">algorithm</a> : sig_alg,
    <a href="#fld-signature_info.signedparts">signedParts</a> : OpcUri.part_name list,
    <a href="#fld-signature_info.certificates">certificates</a> : cert_info list
  }
  datatype <a href="#type-verify_status">verify_status</a> = datatype XmlDsig.verify_status
  type <a href="#type-verify_report">verify_report</a> = {
    <a href="#fld-verify_report.info">info</a> : signature_info,
    <a href="#fld-verify_report.status">status</a> : verify_status
  }
  exception <a href="#exn-sigerror">SigError</a> of string
  val <a href="#val-relationshiptransform">relationshipTransform</a> : {
    <a href="#fld-relationshiptransform.relsdoc">relsDoc</a> : Xml.document,
    <a href="#fld-relationshiptransform.sourceids">sourceIds</a> : string list,
    <a href="#fld-relationshiptransform.sourcetypes">sourceTypes</a> : string list
  } -&gt; string
  val <a href="#val-parsecertder">parseCertDer</a> : Word8Vector.vector -&gt; cert_info
  val <a href="#val-makeselfsignedcertder">makeSelfSignedCertDer</a> : {<a href="#fld-makeselfsignedcertder.subjectcn">subjectCn</a> : string, <a href="#fld-makeselfsignedcertder.privatekey">privateKey</a> : private_key} -&gt; Word8Vector.vector
  val <a href="#val-signbytes">signBytes</a> : sig_alg * private_key * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-verifybytes">verifyBytes</a> : sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -&gt; bool
  val <a href="#val-verifysignaturedoc">verifySignatureDoc</a> : {
    <a href="#fld-verifysignaturedoc.partname">partName</a> : OpcUri.part_name,
    <a href="#fld-verifysignaturedoc.sigdoc">sigDoc</a> : Xml.document,
    <a href="#fld-verifysignaturedoc.readpart">readPart</a> : OpcUri.part_name -&gt; Word8Vector.vector option
  } -&gt; verify_report
  val <a href="#val-createsignaturedoc">createSignatureDoc</a> : {
    <a href="#fld-createsignaturedoc.algorithm">algorithm</a> : sig_alg,
    <a href="#fld-createsignaturedoc.privatekey">privateKey</a> : private_key,
    <a href="#fld-createsignaturedoc.certificateder">certificateDer</a> : Word8Vector.vector,
    <a href="#fld-createsignaturedoc.signingtime">signingTime</a> : DateTime.instant option,
    <a href="#fld-createsignaturedoc.parts">parts</a> : (OpcUri.part_name * string * Word8Vector.vector) list,
    <a href="#fld-createsignaturedoc.relstosign">relsToSign</a> : (OpcUri.part_name * Xml.document * string list) list
  } -&gt; Xml.document
end
</pre>

### <a name="type-digest_alg"></a>`digest_alg`

```sml
datatype digest_alg = datatype XmlDsig.digest_alg
```

Digest algorithms supported in XMLDSig `<ds:DigestMethod>`.

### <a name="type-sig_alg"></a>`sig_alg`

```sml
datatype sig_alg = datatype XmlDsig.sig_alg
```

Signature algorithms supported in XMLDSig `<ds:SignatureMethod>`.

### <a name="type-public_key"></a>`public_key`

```sml
datatype public_key = datatype XmlDsig.public_key
```

Public key extracted from an X.509 `SubjectPublicKeyInfo`.

### <a name="type-cert_info"></a>`cert_info`

```sml
type cert_info = XmlDsig.cert_info
```

Parsed X.509 certificate summary extracted via `lib/asn1`.

### <a name="type-private_key"></a>`private_key`

```sml
datatype private_key = datatype XmlDsig.private_key
```

Private key material for signing (from `lib/pki`).

### <a name="type-signature_info"></a>`signature_info`

```sml
type signature_info = {
  partName : OpcUri.part_name,
  signatureId : string option,
  signingTime : DateTime.instant option,
  algorithm : sig_alg,
  signedParts : OpcUri.part_name list,
  certificates : cert_info list
}
```

Summary metadata of one OPC digital signature part (`_xmlsignatures/sigN.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signature_info.partname"></a>`partName` | `OpcUri.part_name` |  |
| <a name="fld-signature_info.signatureid"></a>`signatureId` | `string option` |  |
| <a name="fld-signature_info.signingtime"></a>`signingTime` | `DateTime.instant option` |  |
| <a name="fld-signature_info.algorithm"></a>`algorithm` | `sig_alg` |  |
| <a name="fld-signature_info.signedparts"></a>`signedParts` | `OpcUri.part_name list` |  |
| <a name="fld-signature_info.certificates"></a>`certificates` | `cert_info list` |  |

### <a name="type-verify_status"></a>`verify_status`

```sml
datatype verify_status = datatype XmlDsig.verify_status
```

Verification verdict for one OPC digital signature.

### <a name="type-verify_report"></a>`verify_report`

```sml
type verify_report = {
  info : signature_info,
  status : verify_status
}
```

Full verification report for one signature part.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify_report.info"></a>`info` | `signature_info` |  |
| <a name="fld-verify_report.status"></a>`status` | `verify_status` |  |

### <a name="exn-sigerror"></a>`SigError`

```sml
exception SigError of string
```

Raised on malformed key material or X.509 DER errors.

### <a name="val-relationshiptransform"></a>`relationshipTransform`

```sml
val relationshipTransform : {
  relsDoc : Xml.document,
  sourceIds : string list,
  sourceTypes : string list
} -> string
```

`relationshipTransform spec` applies the ISO/IEC 29500-2 section 13.2.4.24 OPC Relationship Transform.

Filters relationships by `sourceIds` and `sourceTypes`, fills default
`TargetMode="Internal"`, sorts by `Id`, and returns C14N 1.0 UTF-8.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relationshiptransform.relsdoc"></a>`relsDoc` | `Xml.document` |  |
| <a name="fld-relationshiptransform.sourceids"></a>`sourceIds` | `string list` |  |
| <a name="fld-relationshiptransform.sourcetypes"></a>`sourceTypes` | `string list` |  |

### <a name="val-parsecertder"></a>`parseCertDer`

```sml
val parseCertDer : Word8Vector.vector -> cert_info
```

`parseCertDer der` parses a DER-encoded X.509 certificate via `lib/asn1`.

### <a name="val-makeselfsignedcertder"></a>`makeSelfSignedCertDer`

```sml
val makeSelfSignedCertDer : {subjectCn : string, privateKey : private_key} -> Word8Vector.vector
```

`makeSelfSignedCertDer spec` builds a minimal valid DER X.509 v3 certificate.

Carries the public key of `privateKey` under `subjectCn`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeselfsignedcertder.subjectcn"></a>`subjectCn` | `string` |  |
| <a name="fld-makeselfsignedcertder.privatekey"></a>`privateKey` | `private_key` |  |

### <a name="val-signbytes"></a>`signBytes`

```sml
val signBytes : sig_alg * private_key * Word8Vector.vector -> Word8Vector.vector
```

`signBytes (alg, key, data)` computes a raw XMLDSig signature value ([`RSA`](../../crypto/sig/RSA.md) PKCS\#1 v1.5 or `ECDSA` `r||s`).

### <a name="val-verifybytes"></a>`verifyBytes`

```sml
val verifyBytes : sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -> bool
```

`verifyBytes (alg, pubKey, data, sigBytes)` verifies an XMLDSig signature against `pubKey`.

### <a name="val-verifysignaturedoc"></a>`verifySignatureDoc`

```sml
val verifySignatureDoc : {
  partName : OpcUri.part_name,
  sigDoc : Xml.document,
  readPart : OpcUri.part_name -> Word8Vector.vector option
} -> verify_report
```

`verifySignatureDoc spec` verifies an OPC XMLDSig document against package part reader `readPart`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifysignaturedoc.partname"></a>`partName` | `OpcUri.part_name` |  |
| <a name="fld-verifysignaturedoc.sigdoc"></a>`sigDoc` | `Xml.document` |  |
| <a name="fld-verifysignaturedoc.readpart"></a>`readPart` | `OpcUri.part_name -> Word8Vector.vector option` |  |

### <a name="val-createsignaturedoc"></a>`createSignatureDoc`

```sml
val createSignatureDoc : {
  algorithm : sig_alg,
  privateKey : private_key,
  certificateDer : Word8Vector.vector,
  signingTime : DateTime.instant option,
  parts : (OpcUri.part_name * string * Word8Vector.vector) list,
  relsToSign : (OpcUri.part_name * Xml.document * string list) list
} -> Xml.document
```

`createSignatureDoc spec` builds a compliant ISO/IEC 29500-2 section 13 `<ds:Signature>` XML document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createsignaturedoc.algorithm"></a>`algorithm` | `sig_alg` |  |
| <a name="fld-createsignaturedoc.privatekey"></a>`privateKey` | `private_key` |  |
| <a name="fld-createsignaturedoc.certificateder"></a>`certificateDer` | `Word8Vector.vector` |  |
| <a name="fld-createsignaturedoc.signingtime"></a>`signingTime` | `DateTime.instant option` |  |
| <a name="fld-createsignaturedoc.parts"></a>`parts` | `(OpcUri.part_name * string * Word8Vector.vector) list` |  |
| <a name="fld-createsignaturedoc.relstosign"></a>`relsToSign` | `(OpcUri.part_name * Xml.document * string list) list` |  |

---

<sub>Generated by runedoc from lib/opc/opc\_dsig\_sig.sml; do not edit.</sub>
