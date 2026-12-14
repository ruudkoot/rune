# signature XML_DSIG

[XML Digital Signatures](../README.md) &rsaquo; XML and Web &rsaquo; **XML_DSIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/xmldsig/xmldsig\_sig.sml](../../../../lib/xmldsig/xmldsig_sig.sml) |

## Synopsis

```sml
signature XML_DSIG
structure XmlDsig :> XML_DSIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlDsig`](../str/XmlDsig.md) | W3C XML Digital Signatures 1.1, ETSI XAdES-BES, X.509 DER via lib/asn1, pure-SML RSA PKCS\#1 v1.5, and deterministic RFC 6979 ECDSA P-256/P-384 (docs/plans/lib/odf.md, M1). | [lib/xmldsig/xmldsig.sml](../../../../lib/xmldsig/xmldsig.sml) |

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
  datatype <a href="#type-digest_alg">digest_alg</a> = <a href="#con-dsha1">DSha1</a> | <a href="#con-dsha256">DSha256</a> | <a href="#con-dsha384">DSha384</a> | <a href="#con-dsha512">DSha512</a>
  datatype <a href="#type-sig_alg">sig_alg</a> =
      <a href="#con-rsasha1">RsaSha1</a>
    | <a href="#con-rsasha256">RsaSha256</a>
    | <a href="#con-rsasha384">RsaSha384</a>
    | <a href="#con-rsasha512">RsaSha512</a>
    | <a href="#con-ecdsasha256">EcdsaSha256</a>
    | <a href="#con-ecdsasha384">EcdsaSha384</a>
  datatype <a href="#type-public_key">public_key</a> =
      <a href="#con-pubrsa">PubRsa</a> of {<a href="#fld-pubrsa.n">n</a> : IntInf.int, <a href="#fld-pubrsa.e">e</a> : IntInf.int}
    | <a href="#con-pubecdsap256">PubEcdsaP256</a> of {<a href="#fld-pubecdsap256.x">x</a> : IntInf.int, <a href="#fld-pubecdsap256.y">y</a> : IntInf.int}
    | <a href="#con-pubecdsap384">PubEcdsaP384</a> of {<a href="#fld-pubecdsap384.x">x</a> : IntInf.int, <a href="#fld-pubecdsap384.y">y</a> : IntInf.int}
    | <a href="#con-pubunknown">PubUnknown</a> of string
  type <a href="#type-cert_info">cert_info</a> = {
    <a href="#fld-cert_info.subject">subject</a> : string,
    <a href="#fld-cert_info.issuer">issuer</a> : string,
    <a href="#fld-cert_info.serialhex">serialHex</a> : string,
    <a href="#fld-cert_info.notbefore">notBefore</a> : DateTime.instant option,
    <a href="#fld-cert_info.notafter">notAfter</a> : DateTime.instant option,
    <a href="#fld-cert_info.publickey">publicKey</a> : public_key,
    <a href="#fld-cert_info.der">der</a> : Word8Vector.vector
  }
  datatype <a href="#type-private_key">private_key</a> =
      <a href="#con-rsakey">RsaKey</a> of {<a href="#fld-rsakey.n">n</a> : IntInf.int, <a href="#fld-rsakey.e">e</a> : IntInf.int, <a href="#fld-rsakey.d">d</a> : IntInf.int}
    | <a href="#con-ecdsap256key">EcdsaP256Key</a> of {<a href="#fld-ecdsap256key.d">d</a> : IntInf.int}
    | <a href="#con-ecdsap384key">EcdsaP384Key</a> of {<a href="#fld-ecdsap384key.d">d</a> : IntInf.int}
    | <a href="#con-pkcs8der">Pkcs8Der</a> of Word8Vector.vector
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
datatype digest_alg = DSha1 | DSha256 | DSha384 | DSha512
```

Digest algorithms supported in XMLDSig `<ds:DigestMethod>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dsha1"></a>`DSha1` |  |  |
| <a name="con-dsha256"></a>`DSha256` |  |  |
| <a name="con-dsha384"></a>`DSha384` |  |  |
| <a name="con-dsha512"></a>`DSha512` |  |  |

### <a name="type-sig_alg"></a>`sig_alg`

```sml
datatype sig_alg =
    RsaSha1
  | RsaSha256
  | RsaSha384
  | RsaSha512
  | EcdsaSha256
  | EcdsaSha384
```

Signature algorithms supported in XMLDSig `<ds:SignatureMethod>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rsasha1"></a>`RsaSha1` |  |  |
| <a name="con-rsasha256"></a>`RsaSha256` |  |  |
| <a name="con-rsasha384"></a>`RsaSha384` |  |  |
| <a name="con-rsasha512"></a>`RsaSha512` |  |  |
| <a name="con-ecdsasha256"></a>`EcdsaSha256` |  |  |
| <a name="con-ecdsasha384"></a>`EcdsaSha384` |  |  |

### <a name="type-public_key"></a>`public_key`

```sml
datatype public_key =
    PubRsa of {n : IntInf.int, e : IntInf.int}
  | PubEcdsaP256 of {x : IntInf.int, y : IntInf.int}
  | PubEcdsaP384 of {x : IntInf.int, y : IntInf.int}
  | PubUnknown of string
```

Decoded public key extracted from an X.509 `SubjectPublicKeyInfo`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pubrsa"></a>`PubRsa` | `{n : IntInf.int, e : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubrsa.n"></a>`n` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubrsa.e"></a>`e` | `IntInf.int` |  |
| <a name="con-pubecdsap256"></a>`PubEcdsaP256` | `{x : IntInf.int, y : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubecdsap256.x"></a>`x` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubecdsap256.y"></a>`y` | `IntInf.int` |  |
| <a name="con-pubecdsap384"></a>`PubEcdsaP384` | `{x : IntInf.int, y : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubecdsap384.x"></a>`x` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubecdsap384.y"></a>`y` | `IntInf.int` |  |
| <a name="con-pubunknown"></a>`PubUnknown` | `string` |  |

### <a name="type-cert_info"></a>`cert_info`

```sml
type cert_info = {
  subject : string,
  issuer : string,
  serialHex : string,
  notBefore : DateTime.instant option,
  notAfter : DateTime.instant option,
  publicKey : public_key,
  der : Word8Vector.vector
}
```

Parsed X.509 certificate summary extracted via `lib/asn1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cert_info.subject"></a>`subject` | `string` |  |
| <a name="fld-cert_info.issuer"></a>`issuer` | `string` |  |
| <a name="fld-cert_info.serialhex"></a>`serialHex` | `string` |  |
| <a name="fld-cert_info.notbefore"></a>`notBefore` | `DateTime.instant option` |  |
| <a name="fld-cert_info.notafter"></a>`notAfter` | `DateTime.instant option` |  |
| <a name="fld-cert_info.publickey"></a>`publicKey` | `public_key` |  |
| <a name="fld-cert_info.der"></a>`der` | `Word8Vector.vector` |  |

### <a name="type-private_key"></a>`private_key`

```sml
datatype private_key =
    RsaKey of {n : IntInf.int, e : IntInf.int, d : IntInf.int}
  | EcdsaP256Key of {d : IntInf.int}
  | EcdsaP384Key of {d : IntInf.int}
  | Pkcs8Der of Word8Vector.vector
```

Private key material for signing ([`Pkcs8Der`](#con-pkcs8der) parses unencrypted PKCS\#8 DER via `lib/asn1`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rsakey"></a>`RsaKey` | `{n : IntInf.int, e : IntInf.int, d : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsakey.n"></a>`n` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsakey.e"></a>`e` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsakey.d"></a>`d` | `IntInf.int` |  |
| <a name="con-ecdsap256key"></a>`EcdsaP256Key` | `{d : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecdsap256key.d"></a>`d` | `IntInf.int` |  |
| <a name="con-ecdsap384key"></a>`EcdsaP384Key` | `{d : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecdsap384key.d"></a>`d` | `IntInf.int` |  |
| <a name="con-pkcs8der"></a>`Pkcs8Der` | `Word8Vector.vector` |  |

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

### <a name="val-digestbytes"></a>`digestBytes`

```sml
val digestBytes : digest_alg * Word8Vector.vector -> Word8Vector.vector
```

`digestBytes (alg, bv)` computes the cryptographic hash of `bv` under `alg`.

**Example** `Word8Vector.length (digestBytes (DSha256, Byte.stringToBytes "abc")) = 32`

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

**Example** `parseDigestUri (digestUri DSha256) = SOME DSha256`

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

**Example** `parseSigUri (sigUri EcdsaSha256) = SOME EcdsaSha256`

### <a name="val-sigdigestalg"></a>`sigDigestAlg`

```sml
val sigDigestAlg : sig_alg -> digest_alg
```

`sigDigestAlg alg` returns the digest algorithm paired with signature algorithm `alg`.

**Example** `sigDigestAlg RsaSha256 = DSha256`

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

`signBytes (alg, key, data)` computes a raw XMLDSig signature value (`RSA` PKCS\#1 v1.5 or `ECDSA` `r||s`).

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
