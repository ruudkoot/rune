# signature XML_DSIG

[XML Digital Signatures](../README.md) &rsaquo; XML and Web &rsaquo; **XML_DSIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/xmldsig/xmldsig\_sig.sml](../../../../lib/xmldsig/xmldsig_sig.sml) |

## Synopsis

```sml
signature XML_DSIG
structure XmlDsig :> XML_DSIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlDsig`](../str/XmlDsig.md) | W3C XML Digital Signatures 1.1 and ETSI XAdES-BES over lib/crypto and lib/pki (docs/plans/lib/odf.md, M1; docs/plans/lib/pki.md, M11). | [lib/xmldsig/xmldsig.sml](../../../../lib/xmldsig/xmldsig.sml) |

W3C XML Digital Signatures 1.1 (`xmldsig-core1`), ETSI XAdES-BES
(`QualifyingProperties`), X.509 DER inspection (`lib/asn1`), and pure-SML
RSA PKCS\#1 v1.5 and deterministic ECDSA P-256/P-384 signing and verification.

Shared by `lib/opc` and `lib/odf`.

## Interface

<pre>
signature XML_DSIG =
sig
  val <a href="#val-nsds">nsDs</a> : string
  val <a href="#val-nsxades">nsXades</a> : string
  val <a href="#val-uric14n10">uriC14n10</a> : string
  val <a href="#val-uric14n11">uriC14n11</a> : string
  val <a href="#val-uriexcc14n">uriExcC14n</a> : string
  type <a href="#type-digest_alg">digest_alg</a> = PkiAlg.hash_alg
  type <a href="#type-sig_alg">sig_alg</a> = PkiAlg.sig_alg
  datatype <a href="#type-public_key">public_key</a> = datatype PkiKey.public_key
  type <a href="#type-cert_info">cert_info</a> = X509.certificate
  datatype <a href="#type-private_key">private_key</a> = datatype PkiKey.private_key
  type <a href="#type-xades_info">xades_info</a> = {
    <a href="#fld-xades_info.signingtime">signingTime</a> : DateTime.instant option,
    <a href="#fld-xades_info.certdigesthex">certDigestHex</a> : string option
  }
  datatype <a href="#type-verify_status">verify_status</a> =
      <a href="#con-valid">Valid</a>
    | <a href="#con-digestmismatch">DigestMismatch</a> of {<a href="#fld-digestmismatch.reference">reference</a> : string}
    | <a href="#con-signatureinvalid">SignatureInvalid</a> of string
    | <a href="#con-unsupportedalgorithm">UnsupportedAlgorithm</a> of string
    | <a href="#con-malformedsignature">MalformedSignature</a> of string
  type <a href="#type-transform_hook">transform_hook</a> = string * Xml.element * Word8Vector.vector -&gt; Word8Vector.vector option
  datatype <a href="#type-trust_policy">trust_policy</a> =
      <a href="#con-embeddedkeyinfo">EmbeddedKeyInfo</a>
    | <a href="#con-explicitkey">ExplicitKey</a> of public_key
    | <a href="#con-trustanchors">TrustAnchors</a> of {
        <a href="#fld-trustanchors.truststore">trustStore</a> : PkiTrustStore.store,
        <a href="#fld-trustanchors.verifytime">verifyTime</a> : DateTime.instant
      }
  type <a href="#type-verify_result">verify_result</a> = {
    <a href="#fld-verify_result.signatureid">signatureId</a> : string option,
    <a href="#fld-verify_result.algorithm">algorithm</a> : sig_alg,
    <a href="#fld-verify_result.signingtime">signingTime</a> : DateTime.instant option,
    <a href="#fld-verify_result.xades">xades</a> : xades_info option,
    <a href="#fld-verify_result.signeduris">signedUris</a> : string list,
    <a href="#fld-verify_result.certificates">certificates</a> : cert_info list,
    <a href="#fld-verify_result.status">status</a> : verify_status
  }
  exception <a href="#exn-sigerror">SigError</a> of string
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-errmalformedxml">ErrMalformedXml</a>
    | <a href="#con-errmalformedder">ErrMalformedDer</a>
    | <a href="#con-errmalformedbase64">ErrMalformedBase64</a>
    | <a href="#con-errmalformedkey">ErrMalformedKey</a>
    | <a href="#con-errunsupportedalgorithm">ErrUnsupportedAlgorithm</a>
    | <a href="#con-errcryptographicfailure">ErrCryptographicFailure</a>
    | <a href="#con-errreference">ErrReference</a>
  type <a href="#type-error_info">error_info</a> = {
    <a href="#fld-error_info.kind">kind</a> : error_kind,
    <a href="#fld-error_info.code">code</a> : string,
    <a href="#fld-error_info.message">message</a> : string
  }
  exception <a href="#exn-xmldsigerror">XmlDsigError</a> of error_info
  val <a href="#val-classifyerror">classifyError</a> : string -&gt; error_info
  val <a href="#val-formaterror">formatError</a> : error_info -&gt; string
  val <a href="#val-digestbytes">digestBytes</a> : digest_alg * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-digesturi">digestUri</a> : digest_alg -&gt; string
  val <a href="#val-parsedigesturi">parseDigestUri</a> : string -&gt; digest_alg option
  val <a href="#val-siguri">sigUri</a> : sig_alg -&gt; string
  val <a href="#val-parsesiguri">parseSigUri</a> : string -&gt; sig_alg option
  val <a href="#val-sigdigestalg">sigDigestAlg</a> : sig_alg -&gt; digest_alg
  val <a href="#val-c14nformofuri">c14nFormOfUri</a> : string * string list -&gt; Xml.canonical_form option
  val <a href="#val-parsecertder">parseCertDer</a> : Word8Vector.vector -&gt; cert_info
  val <a href="#val-makeselfsignedcertder">makeSelfSignedCertDer</a> : {<a href="#fld-makeselfsignedcertder.subjectcn">subjectCn</a> : string, <a href="#fld-makeselfsignedcertder.privatekey">privateKey</a> : private_key} -&gt; Word8Vector.vector
  val <a href="#val-signbytes">signBytes</a> : sig_alg * private_key * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-verifybytes">verifyBytes</a> : sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -&gt; bool
  val <a href="#val-verifysignatureelement">verifySignatureElement</a> : {
    <a href="#fld-verifysignatureelement.sigelem">sigElem</a> : Xml.element,
    <a href="#fld-verifysignatureelement.inheritedns">inheritedNs</a> : (string option * string) list,
    <a href="#fld-verifysignatureelement.resolveuri">resolveUri</a> : string -&gt; Word8Vector.vector option,
    <a href="#fld-verifysignatureelement.customtransforms">customTransforms</a> : transform_hook list
  } -&gt; verify_result
  val <a href="#val-verifysignatureelementwith">verifySignatureElementWith</a> : {
    <a href="#fld-verifysignatureelementwith.sigelem">sigElem</a> : Xml.element,
    <a href="#fld-verifysignatureelementwith.inheritedns">inheritedNs</a> : (string option * string) list,
    <a href="#fld-verifysignatureelementwith.resolveuri">resolveUri</a> : string -&gt; Word8Vector.vector option,
    <a href="#fld-verifysignatureelementwith.customtransforms">customTransforms</a> : transform_hook list,
    <a href="#fld-verifysignatureelementwith.trustpolicy">trustPolicy</a> : trust_policy
  } -&gt; verify_result
  val <a href="#val-buildxadesobject">buildXadesObject</a> : {
    <a href="#fld-buildxadesobject.signatureid">signatureId</a> : string,
    <a href="#fld-buildxadesobject.signingtime">signingTime</a> : DateTime.instant,
    <a href="#fld-buildxadesobject.certificateder">certificateDer</a> : Word8Vector.vector,
    <a href="#fld-buildxadesobject.digestalg">digestAlg</a> : digest_alg
  } -&gt; Xml.element * string
end
</pre>

### <a name="val-nsds"></a>`nsDs`

```sml
val nsDs : string
```

W3C XMLDSig namespace URI (`"http://www.w3.org/2000/09/xmldsig#"`).

**Example** `nsDs = "http://www.w3.org/2000/09/xmldsig#"`

### <a name="val-nsxades"></a>`nsXades`

```sml
val nsXades : string
```

ETSI XAdES 1.3.2 namespace URI (`"http://uri.etsi.org/01903/v1.3.2#"`).

**Example** `nsXades = "http://uri.etsi.org/01903/v1.3.2#"`

### <a name="val-uric14n10"></a>`uriC14n10`

```sml
val uriC14n10 : string
```

W3C Canonical XML 1.0 (without comments) algorithm URI.

### <a name="val-uric14n11"></a>`uriC14n11`

```sml
val uriC14n11 : string
```

W3C Canonical XML 1.1 (without comments) algorithm URI.

### <a name="val-uriexcc14n"></a>`uriExcC14n`

```sml
val uriExcC14n : string
```

W3C Exclusive Canonical XML 1.0 (without comments) algorithm URI.

### <a name="type-digest_alg"></a>`digest_alg`

```sml
type digest_alg = PkiAlg.hash_alg
```

Digest algorithm in XMLDSig `<ds:DigestMethod>` (directly reusing [`PkiAlg.hash_alg`](../../pki/sig/PKI_ALG.md#type-hash_alg)).

### <a name="type-sig_alg"></a>`sig_alg`

```sml
type sig_alg = PkiAlg.sig_alg
```

Signature algorithm in XMLDSig `<ds:SignatureMethod>` (directly reusing [`PkiAlg.sig_alg`](../../pki/sig/PKI_ALG.md#type-sig_alg)).

### <a name="type-public_key"></a>`public_key`

```sml
datatype public_key = datatype PkiKey.public_key
```

Public key extracted from X.509 `SubjectPublicKeyInfo` ([`PkiKey.public_key`](../../pki/sig/PKI_KEY.md#type-public_key), including RSA, ECDSA P-256/P-384/P-521, Ed25519, Ed448).

### <a name="type-cert_info"></a>`cert_info`

```sml
type cert_info = X509.certificate
```

Parsed X.509 certificate ([`X509.certificate`](../../pki/sig/X509.md#type-certificate)).

### <a name="type-private_key"></a>`private_key`

```sml
datatype private_key = datatype PkiKey.private_key
```

Private key material for signing ([`PkiKey.private_key`](../../pki/sig/PKI_KEY.md#type-private_key); decode PKCS\#8 DER via [`PkiKey.parsePrivateDer`](../../pki/sig/PKI_KEY.md#val-parseprivateder)).

### <a name="type-xades_info"></a>`xades_info`

```sml
type xades_info = {
  signingTime : DateTime.instant option,
  certDigestHex : string option
}
```

Parsed ETSI XAdES-BES qualifying properties when present.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xades_info.signingtime"></a>`signingTime` | `DateTime.instant option` |  |
| <a name="fld-xades_info.certdigesthex"></a>`certDigestHex` | `string option` |  |

### <a name="type-verify_status"></a>`verify_status`

```sml
datatype verify_status =
    Valid
  | DigestMismatch of {reference : string}
  | SignatureInvalid of string
  | UnsupportedAlgorithm of string
  | MalformedSignature of string
```

Verification verdict for one XMLDSig `<ds:Signature>` element.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valid"></a>`Valid` |  |  |
| <a name="con-digestmismatch"></a>`DigestMismatch` | `{reference : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-digestmismatch.reference"></a>`reference` | `string` |  |
| <a name="con-signatureinvalid"></a>`SignatureInvalid` | `string` |  |
| <a name="con-unsupportedalgorithm"></a>`UnsupportedAlgorithm` | `string` |  |
| <a name="con-malformedsignature"></a>`MalformedSignature` | `string` |  |

### <a name="type-transform_hook"></a>`transform_hook`

```sml
type transform_hook = string * Xml.element * Word8Vector.vector -> Word8Vector.vector option
```

Custom `<ds:Transform>` hook receiving `(algorithmUri, transformElem, inputBytes)`.

### <a name="type-trust_policy"></a>`trust_policy`

```sml
datatype trust_policy =
    EmbeddedKeyInfo
  | ExplicitKey of public_key
  | TrustAnchors of {
      trustStore : PkiTrustStore.store,
      verifyTime : DateTime.instant
    }
```

Verification trust policy controlling how the signing key is authenticated.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-embeddedkeyinfo"></a>`EmbeddedKeyInfo` |  |  |
| <a name="con-explicitkey"></a>`ExplicitKey` | `public_key` |  |
| <a name="con-trustanchors"></a>`TrustAnchors` | `{ trustStore : PkiTrustStore.store, verifyTime : DateTime.instant }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-trustanchors.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-trustanchors.verifytime"></a>`verifyTime` | `DateTime.instant` |  |

### <a name="type-verify_result"></a>`verify_result`

```sml
type verify_result = {
  signatureId : string option,
  algorithm : sig_alg,
  signingTime : DateTime.instant option,
  xades : xades_info option,
  signedUris : string list,
  certificates : cert_info list,
  status : verify_status
}
```

Full verification report for one `<ds:Signature>` element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify_result.signatureid"></a>`signatureId` | `string option` |  |
| <a name="fld-verify_result.algorithm"></a>`algorithm` | `sig_alg` |  |
| <a name="fld-verify_result.signingtime"></a>`signingTime` | `DateTime.instant option` |  |
| <a name="fld-verify_result.xades"></a>`xades` | `xades_info option` |  |
| <a name="fld-verify_result.signeduris"></a>`signedUris` | `string list` |  |
| <a name="fld-verify_result.certificates"></a>`certificates` | `cert_info list` |  |
| <a name="fld-verify_result.status"></a>`status` | `verify_status` |  |

### <a name="exn-sigerror"></a>`SigError`

```sml
exception SigError of string
```

Raised on malformed key material or X.509 DER errors.

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    ErrMalformedXml
  | ErrMalformedDer
  | ErrMalformedBase64
  | ErrMalformedKey
  | ErrUnsupportedAlgorithm
  | ErrCryptographicFailure
  | ErrReference
```

Structured classification of XMLDSig key, certificate, and signature errors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-errmalformedxml"></a>`ErrMalformedXml` |  |  |
| <a name="con-errmalformedder"></a>`ErrMalformedDer` |  |  |
| <a name="con-errmalformedbase64"></a>`ErrMalformedBase64` |  |  |
| <a name="con-errmalformedkey"></a>`ErrMalformedKey` |  |  |
| <a name="con-errunsupportedalgorithm"></a>`ErrUnsupportedAlgorithm` |  |  |
| <a name="con-errcryptographicfailure"></a>`ErrCryptographicFailure` |  |  |
| <a name="con-errreference"></a>`ErrReference` |  |  |

### <a name="type-error_info"></a>`error_info`

```sml
type error_info = {
  kind : error_kind,
  code : string,
  message : string
}
```

Structured error payload carried by [`XmlDsigError`](#exn-xmldsigerror) or returned by [`classifyError`](#val-classifyerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error_info.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-error_info.code"></a>`code` | `string` |  |
| <a name="fld-error_info.message"></a>`message` | `string` |  |

### <a name="exn-xmldsigerror"></a>`XmlDsigError`

```sml
exception XmlDsigError of error_info
```

Structured exception raised when explicit structured diagnostics are requested.

### <a name="val-classifyerror"></a>`classifyError`

```sml
val classifyError : string -> error_info
```

`classifyError msg` maps a [`SigError`](#exn-sigerror) message `msg` to structured [`error_info`](#type-error_info).

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error_info -> string
```

`formatError info` formats structured [`error_info`](#type-error_info) into a human-readable string.

### <a name="val-digestbytes"></a>`digestBytes`

```sml
val digestBytes : digest_alg * Word8Vector.vector -> Word8Vector.vector
```

`digestBytes (alg, bv)` computes the cryptographic hash of `bv` under `alg`.

**Example** `Word8Vector.length (digestBytes (PkiAlg.Sha256, Byte.stringToBytes "abc")) = 32`

### <a name="val-digesturi"></a>`digestUri`

```sml
val digestUri : digest_alg -> string
```

`digestUri alg` returns the W3C XMLDSig/XMLEnc URI for `alg`.

### <a name="val-parsedigesturi"></a>`parseDigestUri`

```sml
val parseDigestUri : string -> digest_alg option
```

`parseDigestUri uri` parses a W3C `<ds:DigestMethod>` algorithm URI.

**Example** `parseDigestUri (digestUri PkiAlg.Sha256) = SOME PkiAlg.Sha256`

### <a name="val-siguri"></a>`sigUri`

```sml
val sigUri : sig_alg -> string
```

`sigUri alg` returns the W3C XMLDSig `<ds:SignatureMethod>` algorithm URI.

### <a name="val-parsesiguri"></a>`parseSigUri`

```sml
val parseSigUri : string -> sig_alg option
```

`parseSigUri uri` parses a W3C `<ds:SignatureMethod>` algorithm URI.

**Example** `parseSigUri (sigUri (PkiAlg.Ecdsa PkiAlg.Sha256)) = SOME (PkiAlg.Ecdsa PkiAlg.Sha256)`

### <a name="val-sigdigestalg"></a>`sigDigestAlg`

```sml
val sigDigestAlg : sig_alg -> digest_alg
```

`sigDigestAlg alg` returns the digest algorithm paired with signature algorithm `alg`.

**Example** `sigDigestAlg (PkiAlg.RsaPkcs1 PkiAlg.Sha256) = PkiAlg.Sha256`

### <a name="val-c14nformofuri"></a>`c14nFormOfUri`

```sml
val c14nFormOfUri : string * string list -> Xml.canonical_form option
```

`c14nFormOfUri (uri, incPrefs)` maps a W3C C14N algorithm URI to [`Xml.canonical_form`](../../xml/sig/XML.md#type-canonical_form).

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

### <a name="val-verifysignatureelement"></a>`verifySignatureElement`

```sml
val verifySignatureElement : {
  sigElem : Xml.element,
  inheritedNs : (string option * string) list,
  resolveUri : string -> Word8Vector.vector option,
  customTransforms : transform_hook list
} -> verify_result
```

`verifySignatureElement spec` verifies a `<ds:Signature>` element against `resolveUri` and `customTransforms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifysignatureelement.sigelem"></a>`sigElem` | `Xml.element` |  |
| <a name="fld-verifysignatureelement.inheritedns"></a>`inheritedNs` | `(string option * string) list` |  |
| <a name="fld-verifysignatureelement.resolveuri"></a>`resolveUri` | `string -> Word8Vector.vector option` |  |
| <a name="fld-verifysignatureelement.customtransforms"></a>`customTransforms` | `transform_hook list` |  |

### <a name="val-verifysignatureelementwith"></a>`verifySignatureElementWith`

```sml
val verifySignatureElementWith : {
  sigElem : Xml.element,
  inheritedNs : (string option * string) list,
  resolveUri : string -> Word8Vector.vector option,
  customTransforms : transform_hook list,
  trustPolicy : trust_policy
} -> verify_result
```

`verifySignatureElementWith spec` verifies a `<ds:Signature>` element under an explicit `trustPolicy`.

Use [`ExplicitKey`](#con-explicitkey) or [`TrustAnchors`](#con-trustanchors) so embedded `<ds:KeyInfo>` certificates cannot override caller-supplied keys or trust anchors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifysignatureelementwith.sigelem"></a>`sigElem` | `Xml.element` |  |
| <a name="fld-verifysignatureelementwith.inheritedns"></a>`inheritedNs` | `(string option * string) list` |  |
| <a name="fld-verifysignatureelementwith.resolveuri"></a>`resolveUri` | `string -> Word8Vector.vector option` |  |
| <a name="fld-verifysignatureelementwith.customtransforms"></a>`customTransforms` | `transform_hook list` |  |
| <a name="fld-verifysignatureelementwith.trustpolicy"></a>`trustPolicy` | `trust_policy` |  |

### <a name="val-buildxadesobject"></a>`buildXadesObject`

```sml
val buildXadesObject : {
  signatureId : string,
  signingTime : DateTime.instant,
  certificateDer : Word8Vector.vector,
  digestAlg : digest_alg
} -> Xml.element * string
```

`buildXadesObject spec` builds an ETSI XAdES-BES `<ds:Object>` containing
`<xades:QualifyingProperties>` and returns `(objectElem, signedPropsId)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildxadesobject.signatureid"></a>`signatureId` | `string` |  |
| <a name="fld-buildxadesobject.signingtime"></a>`signingTime` | `DateTime.instant` |  |
| <a name="fld-buildxadesobject.certificateder"></a>`certificateDer` | `Word8Vector.vector` |  |
| <a name="fld-buildxadesobject.digestalg"></a>`digestAlg` | `digest_alg` |  |

---

<sub>Generated by runedoc from lib/xmldsig/xmldsig\_sig.sml; do not edit.</sub>
