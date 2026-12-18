# signature PKI_CMS

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_CMS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_cms\_sig.sml](../../../../lib/pki/pki_cms_sig.sml) |

## Synopsis

```sml
signature PKI_CMS
structure PkiCms :> PKI_CMS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiCms`](../str/PkiCms.md) | PkiCms: RFC 5652 Cryptographic Message Syntax (CMS / PKCS\#7) SignedData, .p7b cert bundles, and EnvelopedData (docs/plans/lib/pki.md, M10). | [lib/pki/pki\_cms.sml](../../../../lib/pki/pki_cms.sml) |

RFC 5652 Cryptographic Message Syntax (CMS / PKCS\#7): attached and detached
`SignedData` signing and verification (with canonical DER `signedAttrs`),
certs-only `.p7b` bundles, and `EnvelopedData` (RSA-OAEP/PKCS1v15 + AES).

## Interface

<pre>
signature PKI_CMS =
sig
  type <a href="#type-signed_data_info">signed_data_info</a> = {
    <a href="#fld-signed_data_info.contenttype">contentType</a> : Asn1Oid.oid,
    <a href="#fld-signed_data_info.content">content</a> : Word8Vector.vector option,
    <a href="#fld-signed_data_info.certificates">certificates</a> : X509.certificate list,
    <a href="#fld-signed_data_info.signercert">signerCert</a> : X509.certificate option,
    <a href="#fld-signed_data_info.signingtime">signingTime</a> : DateTime.instant option,
    <a href="#fld-signed_data_info.signaturevalid">signatureValid</a> : bool
  }
  val <a href="#val-signdata">signData</a> : CryptoRandom.source -&gt; {
    <a href="#fld-signdata.contenttype">contentType</a> : Asn1Oid.oid,
    <a href="#fld-signdata.content">content</a> : Word8Vector.vector,
    <a href="#fld-signdata.detached">detached</a> : bool,
    <a href="#fld-signdata.signercert">signerCert</a> : X509.certificate,
    <a href="#fld-signdata.signerkey">signerKey</a> : PkiKey.private_key,
    <a href="#fld-signdata.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-signdata.extracerts">extraCerts</a> : X509.certificate list,
    <a href="#fld-signdata.signingtime">signingTime</a> : DateTime.instant option
  } -&gt; Word8Vector.vector
  val <a href="#val-verifysigneddata">verifySignedData</a> : {
    <a href="#fld-verifysigneddata.cmsder">cmsDer</a> : Word8Vector.vector,
    <a href="#fld-verifysigneddata.detachedcontent">detachedContent</a> : Word8Vector.vector option,
    <a href="#fld-verifysigneddata.extracerts">extraCerts</a> : X509.certificate list
  } -&gt; signed_data_info
  val <a href="#val-encodecertsonly">encodeCertsOnly</a> : X509.certificate list -&gt; Word8Vector.vector
  val <a href="#val-parsecertsonly">parseCertsOnly</a> : Word8Vector.vector -&gt; X509.certificate list
  val <a href="#val-encryptenvelopeddata">encryptEnvelopedData</a> : CryptoRandom.source -&gt; {
    <a href="#fld-encryptenvelopeddata.recipientcert">recipientCert</a> : X509.certificate,
    <a href="#fld-encryptenvelopeddata.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-decryptenvelopeddata">decryptEnvelopedData</a> : CryptoRandom.source -&gt; {
    <a href="#fld-decryptenvelopeddata.recipientkey">recipientKey</a> : PkiKey.private_key,
    <a href="#fld-decryptenvelopeddata.cmsder">cmsDer</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="type-signed_data_info"></a>`signed_data_info`

```sml
type signed_data_info = {
  contentType : Asn1Oid.oid,
  content : Word8Vector.vector option,
  certificates : X509.certificate list,
  signerCert : X509.certificate option,
  signingTime : DateTime.instant option,
  signatureValid : bool
}
```

Verification result for one `SignedData` structure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signed_data_info.contenttype"></a>`contentType` | `Asn1Oid.oid` |  |
| <a name="fld-signed_data_info.content"></a>`content` | `Word8Vector.vector option` |  |
| <a name="fld-signed_data_info.certificates"></a>`certificates` | `X509.certificate list` |  |
| <a name="fld-signed_data_info.signercert"></a>`signerCert` | `X509.certificate option` |  |
| <a name="fld-signed_data_info.signingtime"></a>`signingTime` | `DateTime.instant option` |  |
| <a name="fld-signed_data_info.signaturevalid"></a>`signatureValid` | `bool` |  |

### <a name="val-signdata"></a>`signData`

```sml
val signData : CryptoRandom.source -> {
  contentType : Asn1Oid.oid,
  content : Word8Vector.vector,
  detached : bool,
  signerCert : X509.certificate,
  signerKey : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  extraCerts : X509.certificate list,
  signingTime : DateTime.instant option
} -> Word8Vector.vector
```

`signData rng spec` creates a DER RFC 5652 `ContentInfo(SignedData)` (attached when `detached = false`, detached when `detached = true`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signdata.contenttype"></a>`contentType` | `Asn1Oid.oid` |  |
| <a name="fld-signdata.content"></a>`content` | `Word8Vector.vector` |  |
| <a name="fld-signdata.detached"></a>`detached` | `bool` |  |
| <a name="fld-signdata.signercert"></a>`signerCert` | `X509.certificate` |  |
| <a name="fld-signdata.signerkey"></a>`signerKey` | `PkiKey.private_key` |  |
| <a name="fld-signdata.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-signdata.extracerts"></a>`extraCerts` | `X509.certificate list` |  |
| <a name="fld-signdata.signingtime"></a>`signingTime` | `DateTime.instant option` |  |

### <a name="val-verifysigneddata"></a>`verifySignedData`

```sml
val verifySignedData : {
  cmsDer : Word8Vector.vector,
  detachedContent : Word8Vector.vector option,
  extraCerts : X509.certificate list
} -> signed_data_info
```

`verifySignedData {cmsDer, detachedContent, extraCerts}` parses a CMS `SignedData` structure and verifies its `messageDigest` and cryptographic signature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifysigneddata.cmsder"></a>`cmsDer` | `Word8Vector.vector` |  |
| <a name="fld-verifysigneddata.detachedcontent"></a>`detachedContent` | `Word8Vector.vector option` |  |
| <a name="fld-verifysigneddata.extracerts"></a>`extraCerts` | `X509.certificate list` |  |

### <a name="val-encodecertsonly"></a>`encodeCertsOnly`

```sml
val encodeCertsOnly : X509.certificate list -> Word8Vector.vector
```

`encodeCertsOnly certs` creates a certs-only PKCS\#7 / CMS `.p7b` bundle.

### <a name="val-parsecertsonly"></a>`parseCertsOnly`

```sml
val parseCertsOnly : Word8Vector.vector -> X509.certificate list
```

`parseCertsOnly der` extracts all X.509 certificates from a PKCS\#7 / CMS `.p7b` or `SignedData` structure.

### <a name="val-encryptenvelopeddata"></a>`encryptEnvelopedData`

```sml
val encryptEnvelopedData : CryptoRandom.source -> {
  recipientCert : X509.certificate,
  plaintext : Word8Vector.vector
} -> Word8Vector.vector
```

`encryptEnvelopedData rng {recipientCert, plaintext}` encrypts `plaintext` for an RSA recipient under AES-256-CBC + RSAES-PKCS1-v1\_5 (`EnvelopedData`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encryptenvelopeddata.recipientcert"></a>`recipientCert` | `X509.certificate` |  |
| <a name="fld-encryptenvelopeddata.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-decryptenvelopeddata"></a>`decryptEnvelopedData`

```sml
val decryptEnvelopedData : CryptoRandom.source -> {
  recipientKey : PkiKey.private_key,
  cmsDer : Word8Vector.vector
} -> Word8Vector.vector
```

`decryptEnvelopedData rng {recipientKey, cmsDer}` decrypts a CMS `EnvelopedData` structure using `recipientKey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decryptenvelopeddata.recipientkey"></a>`recipientKey` | `PkiKey.private_key` |  |
| <a name="fld-decryptenvelopeddata.cmsder"></a>`cmsDer` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/pki/pki\_cms\_sig.sml; do not edit.</sub>
