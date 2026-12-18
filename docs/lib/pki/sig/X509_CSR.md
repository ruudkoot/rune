# signature X509_CSR

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **X509_CSR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/pki/x509\_csr\_sig.sml](../../../../lib/pki/x509_csr_sig.sml) |

## Synopsis

```sml
signature X509_CSR
structure X509Csr :> X509_CSR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`X509Csr`](../str/X509Csr.md) | X509Csr: RFC 2986 PKCS\#10 Certificate Signing Request codec, PoP verifier, and creator (docs/plans/lib/pki.md, M6). | [lib/pki/x509\_csr.sml](../../../../lib/pki/x509_csr.sml) |

RFC 2986 PKCS\#10 Certificate Signing Requests (CSRs) for TLS / ACME
automation: DER/PEM parsing, Proof-of-Possession self-signature verification,
`extensionRequest` extraction, and CSR creation.

## Interface

<pre>
signature X509_CSR =
sig
  type <a href="#type-csr">csr</a> = {
    <a href="#fld-csr.version">version</a> : int,
    <a href="#fld-csr.subject">subject</a> : PkiName.name,
    <a href="#fld-csr.publickey">publicKey</a> : PkiKey.public_key,
    <a href="#fld-csr.requestedextensions">requestedExtensions</a> : X509Ext.extension list,
    <a href="#fld-csr.signaturealgorithm">signatureAlgorithm</a> : PkiAlg.sig_alg,
    <a href="#fld-csr.signaturebytes">signatureBytes</a> : Word8Vector.vector,
    <a href="#fld-csr.rawder">rawDer</a> : Word8Vector.vector,
    <a href="#fld-csr.crider">criDer</a> : Word8Vector.vector
  }
  val <a href="#val-parsederwith">parseDerWith</a> : PkiConfig.parse_policy * PkiConfig.limits -&gt; Word8Vector.vector -&gt; csr
  val <a href="#val-parseder">parseDer</a> : Word8Vector.vector -&gt; csr
  val <a href="#val-parsepem">parsePem</a> : string -&gt; csr
  val <a href="#val-encodepem">encodePem</a> : csr -&gt; string
  val <a href="#val-verifypop">verifyPop</a> : csr -&gt; bool
  val <a href="#val-create">create</a> : CryptoRandom.source -&gt; {
    <a href="#fld-create.subject">subject</a> : PkiName.name,
    <a href="#fld-create.key">key</a> : PkiKey.private_key,
    <a href="#fld-create.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-create.sans">sans</a> : PkiName.general_name list,
    <a href="#fld-create.extensions">extensions</a> : X509Ext.extension list
  } -&gt; csr
end
</pre>

### <a name="type-csr"></a>`csr`

```sml
type csr = {
  version : int,
  subject : PkiName.name,
  publicKey : PkiKey.public_key,
  requestedExtensions : X509Ext.extension list,
  signatureAlgorithm : PkiAlg.sig_alg,
  signatureBytes : Word8Vector.vector,
  rawDer : Word8Vector.vector,
  criDer : Word8Vector.vector
}
```

A parsed or constructed PKCS\#10 Certificate Signing Request.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csr.version"></a>`version` | `int` |  |
| <a name="fld-csr.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-csr.publickey"></a>`publicKey` | `PkiKey.public_key` |  |
| <a name="fld-csr.requestedextensions"></a>`requestedExtensions` | `X509Ext.extension list` |  |
| <a name="fld-csr.signaturealgorithm"></a>`signatureAlgorithm` | `PkiAlg.sig_alg` |  |
| <a name="fld-csr.signaturebytes"></a>`signatureBytes` | `Word8Vector.vector` |  |
| <a name="fld-csr.rawder"></a>`rawDer` | `Word8Vector.vector` |  |
| <a name="fld-csr.crider"></a>`criDer` | `Word8Vector.vector` |  |

### <a name="val-parsederwith"></a>`parseDerWith`

```sml
val parseDerWith : PkiConfig.parse_policy * PkiConfig.limits -> Word8Vector.vector -> csr
```

`parseDerWith (policy, limits) der` parses a DER PKCS\#10 CSR retaining exact `criDer`.

### <a name="val-parseder"></a>`parseDer`

```sml
val parseDer : Word8Vector.vector -> csr
```

`parseDer der` parses a strict DER PKCS\#10 CSR.

### <a name="val-parsepem"></a>`parsePem`

```sml
val parsePem : string -> csr
```

`parsePem pem` parses a `"CERTIFICATE REQUEST"` (or `"NEW CERTIFICATE REQUEST"`) PEM block.

### <a name="val-encodepem"></a>`encodePem`

```sml
val encodePem : csr -> string
```

`encodePem c` emits a canonical RFC 7468 `"CERTIFICATE REQUEST"` PEM block.

### <a name="val-verifypop"></a>`verifyPop`

```sml
val verifyPop : csr -> bool
```

`verifyPop c` verifies the CSR Proof-of-Possession signature over verbatim `#criDer c` using `#publicKey c`.

### <a name="val-create"></a>`create`

```sml
val create : CryptoRandom.source -> {
  subject : PkiName.name,
  key : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  sans : PkiName.general_name list,
  extensions : X509Ext.extension list
} -> csr
```

`create rng spec` generates and signs a new RFC 2986 PKCS\#10 CSR (including optional SANs and extensions via `pkcs-9-at-extensionRequest`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-create.key"></a>`key` | `PkiKey.private_key` |  |
| <a name="fld-create.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-create.sans"></a>`sans` | `PkiName.general_name list` |  |
| <a name="fld-create.extensions"></a>`extensions` | `X509Ext.extension list` |  |

---

<sub>Generated by runedoc from lib/pki/x509\_csr\_sig.sml; do not edit.</sub>
