# signature X509_BUILDER

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **X509_BUILDER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/pki/x509\_builder\_sig.sml](../../../../lib/pki/x509_builder_sig.sml) |

## Synopsis

```sml
signature X509_BUILDER
structure X509Builder :> X509_BUILDER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`X509Builder`](../str/X509Builder.md) | X509Builder: Declarative RFC 5280 / WebPKI X.509 v3 certificate builder and mini-CA (docs/plans/lib/pki.md, M9). | [lib/pki/x509\_builder.sml](../../../../lib/pki/x509_builder.sml) |

Declarative RFC 5280 / CA/B Forum WebPKI X.509 v3 certificate builder and
mini-CA supporting Root CAs, Intermediate CAs, TLS Server &amp; mTLS Client
certificates, OCSP Responders, and PKCS\#10 CSR signing.

## Interface

<pre>
signature X509_BUILDER =
sig
  type <a href="#type-cert_spec">cert_spec</a> = {
    <a href="#fld-cert_spec.serialnumber">serialNumber</a> : IntInf.int option,
    <a href="#fld-cert_spec.issuer">issuer</a> : PkiName.name,
    <a href="#fld-cert_spec.issuerkey">issuerKey</a> : PkiKey.private_key,
    <a href="#fld-cert_spec.issuercert">issuerCert</a> : X509.certificate option,
    <a href="#fld-cert_spec.subject">subject</a> : PkiName.name,
    <a href="#fld-cert_spec.subjectpublickey">subjectPublicKey</a> : PkiKey.public_key,
    <a href="#fld-cert_spec.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-cert_spec.notbefore">notBefore</a> : DateTime.instant,
    <a href="#fld-cert_spec.notafter">notAfter</a> : DateTime.instant,
    <a href="#fld-cert_spec.extensions">extensions</a> : X509Ext.extension list
  }
  val <a href="#val-issue">issue</a> : CryptoRandom.source -&gt; cert_spec -&gt; X509.certificate
  val <a href="#val-issuerootca">issueRootCa</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issuerootca.subject">subject</a> : PkiName.name,
    <a href="#fld-issuerootca.key">key</a> : PkiKey.private_key,
    <a href="#fld-issuerootca.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issuerootca.notbefore">notBefore</a> : DateTime.instant,
    <a href="#fld-issuerootca.notafter">notAfter</a> : DateTime.instant,
    <a href="#fld-issuerootca.pathlenconstraint">pathLenConstraint</a> : int option,
    <a href="#fld-issuerootca.extraextensions">extraExtensions</a> : X509Ext.extension list
  } -&gt; X509.certificate
  val <a href="#val-issueintermediateca">issueIntermediateCa</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issueintermediateca.issuercert">issuerCert</a> : X509.certificate,
    <a href="#fld-issueintermediateca.issuerkey">issuerKey</a> : PkiKey.private_key,
    <a href="#fld-issueintermediateca.subject">subject</a> : PkiName.name,
    <a href="#fld-issueintermediateca.subjectpublickey">subjectPublicKey</a> : PkiKey.public_key,
    <a href="#fld-issueintermediateca.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issueintermediateca.notbefore">notBefore</a> : DateTime.instant,
    <a href="#fld-issueintermediateca.notafter">notAfter</a> : DateTime.instant,
    <a href="#fld-issueintermediateca.pathlenconstraint">pathLenConstraint</a> : int option,
    <a href="#fld-issueintermediateca.nameconstraints">nameConstraints</a> : X509Ext.name_constraints option,
    <a href="#fld-issueintermediateca.extraextensions">extraExtensions</a> : X509Ext.extension list
  } -&gt; X509.certificate
  val <a href="#val-issuetlsserver">issueTlsServer</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issuetlsserver.issuercert">issuerCert</a> : X509.certificate,
    <a href="#fld-issuetlsserver.issuerkey">issuerKey</a> : PkiKey.private_key,
    <a href="#fld-issuetlsserver.subject">subject</a> : PkiName.name,
    <a href="#fld-issuetlsserver.subjectpublickey">subjectPublicKey</a> : PkiKey.public_key,
    <a href="#fld-issuetlsserver.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issuetlsserver.notbefore">notBefore</a> : DateTime.instant,
    <a href="#fld-issuetlsserver.notafter">notAfter</a> : DateTime.instant,
    <a href="#fld-issuetlsserver.dnsnames">dnsNames</a> : string list,
    <a href="#fld-issuetlsserver.ipaddresses">ipAddresses</a> : Word8Vector.vector list,
    <a href="#fld-issuetlsserver.extraextensions">extraExtensions</a> : X509Ext.extension list
  } -&gt; X509.certificate
  val <a href="#val-issuetlsclient">issueTlsClient</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issuetlsclient.issuercert">issuerCert</a> : X509.certificate,
    <a href="#fld-issuetlsclient.issuerkey">issuerKey</a> : PkiKey.private_key,
    <a href="#fld-issuetlsclient.subject">subject</a> : PkiName.name,
    <a href="#fld-issuetlsclient.subjectpublickey">subjectPublicKey</a> : PkiKey.public_key,
    <a href="#fld-issuetlsclient.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issuetlsclient.notbefore">notBefore</a> : DateTime.instant,
    <a href="#fld-issuetlsclient.notafter">notAfter</a> : DateTime.instant,
    <a href="#fld-issuetlsclient.sans">sans</a> : PkiName.general_name list,
    <a href="#fld-issuetlsclient.extraextensions">extraExtensions</a> : X509Ext.extension list
  } -&gt; X509.certificate
  val <a href="#val-issuefromcsr">issueFromCsr</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issuefromcsr.csr">csr</a> : X509Csr.csr,
    <a href="#fld-issuefromcsr.issuercert">issuerCert</a> : X509.certificate,
    <a href="#fld-issuefromcsr.issuerkey">issuerKey</a> : PkiKey.private_key,
    <a href="#fld-issuefromcsr.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issuefromcsr.notbefore">notBefore</a> : DateTime.instant,
    <a href="#fld-issuefromcsr.notafter">notAfter</a> : DateTime.instant,
    <a href="#fld-issuefromcsr.extraextensions">extraExtensions</a> : X509Ext.extension list
  } -&gt; X509.certificate
end
</pre>

### <a name="type-cert_spec"></a>`cert_spec`

```sml
type cert_spec = {
  serialNumber : IntInf.int option,
  issuer : PkiName.name,
  issuerKey : PkiKey.private_key,
  issuerCert : X509.certificate option,
  subject : PkiName.name,
  subjectPublicKey : PkiKey.public_key,
  sigAlg : PkiAlg.sig_alg,
  notBefore : DateTime.instant,
  notAfter : DateTime.instant,
  extensions : X509Ext.extension list
}
```

Full specification for issuing an X.509 v3 certificate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cert_spec.serialnumber"></a>`serialNumber` | `IntInf.int option` |  |
| <a name="fld-cert_spec.issuer"></a>`issuer` | `PkiName.name` |  |
| <a name="fld-cert_spec.issuerkey"></a>`issuerKey` | `PkiKey.private_key` |  |
| <a name="fld-cert_spec.issuercert"></a>`issuerCert` | `X509.certificate option` |  |
| <a name="fld-cert_spec.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-cert_spec.subjectpublickey"></a>`subjectPublicKey` | `PkiKey.public_key` |  |
| <a name="fld-cert_spec.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-cert_spec.notbefore"></a>`notBefore` | `DateTime.instant` |  |
| <a name="fld-cert_spec.notafter"></a>`notAfter` | `DateTime.instant` |  |
| <a name="fld-cert_spec.extensions"></a>`extensions` | `X509Ext.extension list` |  |

### <a name="val-issue"></a>`issue`

```sml
val issue : CryptoRandom.source -> cert_spec -> X509.certificate
```

`issue rng spec` builds and signs a canonical DER X.509 v3 certificate (auto-generating a 128-bit serial and SKI/AKI when omitted).

### <a name="val-issuerootca"></a>`issueRootCa`

```sml
val issueRootCa : CryptoRandom.source -> {
  subject : PkiName.name,
  key : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  notBefore : DateTime.instant,
  notAfter : DateTime.instant,
  pathLenConstraint : int option,
  extraExtensions : X509Ext.extension list
} -> X509.certificate
```

`issueRootCa rng spec` issues a self-signed WebPKI/RFC 5280 v3 Root CA (`cA = true`, `keyCertSign`, `cRLSign`, `SKI`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuerootca.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-issuerootca.key"></a>`key` | `PkiKey.private_key` |  |
| <a name="fld-issuerootca.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issuerootca.notbefore"></a>`notBefore` | `DateTime.instant` |  |
| <a name="fld-issuerootca.notafter"></a>`notAfter` | `DateTime.instant` |  |
| <a name="fld-issuerootca.pathlenconstraint"></a>`pathLenConstraint` | `int option` |  |
| <a name="fld-issuerootca.extraextensions"></a>`extraExtensions` | `X509Ext.extension list` |  |

### <a name="val-issueintermediateca"></a>`issueIntermediateCa`

```sml
val issueIntermediateCa : CryptoRandom.source -> {
  issuerCert : X509.certificate,
  issuerKey : PkiKey.private_key,
  subject : PkiName.name,
  subjectPublicKey : PkiKey.public_key,
  sigAlg : PkiAlg.sig_alg,
  notBefore : DateTime.instant,
  notAfter : DateTime.instant,
  pathLenConstraint : int option,
  nameConstraints : X509Ext.name_constraints option,
  extraExtensions : X509Ext.extension list
} -> X509.certificate
```

`issueIntermediateCa rng spec` issues a v3 Intermediate CA signed by `issuerCert`/`issuerKey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issueintermediateca.issuercert"></a>`issuerCert` | `X509.certificate` |  |
| <a name="fld-issueintermediateca.issuerkey"></a>`issuerKey` | `PkiKey.private_key` |  |
| <a name="fld-issueintermediateca.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-issueintermediateca.subjectpublickey"></a>`subjectPublicKey` | `PkiKey.public_key` |  |
| <a name="fld-issueintermediateca.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issueintermediateca.notbefore"></a>`notBefore` | `DateTime.instant` |  |
| <a name="fld-issueintermediateca.notafter"></a>`notAfter` | `DateTime.instant` |  |
| <a name="fld-issueintermediateca.pathlenconstraint"></a>`pathLenConstraint` | `int option` |  |
| <a name="fld-issueintermediateca.nameconstraints"></a>`nameConstraints` | `X509Ext.name_constraints option` |  |
| <a name="fld-issueintermediateca.extraextensions"></a>`extraExtensions` | `X509Ext.extension list` |  |

### <a name="val-issuetlsserver"></a>`issueTlsServer`

```sml
val issueTlsServer : CryptoRandom.source -> {
  issuerCert : X509.certificate,
  issuerKey : PkiKey.private_key,
  subject : PkiName.name,
  subjectPublicKey : PkiKey.public_key,
  sigAlg : PkiAlg.sig_alg,
  notBefore : DateTime.instant,
  notAfter : DateTime.instant,
  dnsNames : string list,
  ipAddresses : Word8Vector.vector list,
  extraExtensions : X509Ext.extension list
} -> X509.certificate
```

`issueTlsServer rng spec` issues a WebPKI-compliant TLS server certificate (`serverAuth`, `digitalSignature`, SAN DNS/IP entries, `SKI`/`AKI`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuetlsserver.issuercert"></a>`issuerCert` | `X509.certificate` |  |
| <a name="fld-issuetlsserver.issuerkey"></a>`issuerKey` | `PkiKey.private_key` |  |
| <a name="fld-issuetlsserver.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-issuetlsserver.subjectpublickey"></a>`subjectPublicKey` | `PkiKey.public_key` |  |
| <a name="fld-issuetlsserver.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issuetlsserver.notbefore"></a>`notBefore` | `DateTime.instant` |  |
| <a name="fld-issuetlsserver.notafter"></a>`notAfter` | `DateTime.instant` |  |
| <a name="fld-issuetlsserver.dnsnames"></a>`dnsNames` | `string list` |  |
| <a name="fld-issuetlsserver.ipaddresses"></a>`ipAddresses` | `Word8Vector.vector list` |  |
| <a name="fld-issuetlsserver.extraextensions"></a>`extraExtensions` | `X509Ext.extension list` |  |

### <a name="val-issuetlsclient"></a>`issueTlsClient`

```sml
val issueTlsClient : CryptoRandom.source -> {
  issuerCert : X509.certificate,
  issuerKey : PkiKey.private_key,
  subject : PkiName.name,
  subjectPublicKey : PkiKey.public_key,
  sigAlg : PkiAlg.sig_alg,
  notBefore : DateTime.instant,
  notAfter : DateTime.instant,
  sans : PkiName.general_name list,
  extraExtensions : X509Ext.extension list
} -> X509.certificate
```

`issueTlsClient rng spec` issues an mTLS client authentication certificate (`clientAuth`, `digitalSignature`, `SKI`/`AKI`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuetlsclient.issuercert"></a>`issuerCert` | `X509.certificate` |  |
| <a name="fld-issuetlsclient.issuerkey"></a>`issuerKey` | `PkiKey.private_key` |  |
| <a name="fld-issuetlsclient.subject"></a>`subject` | `PkiName.name` |  |
| <a name="fld-issuetlsclient.subjectpublickey"></a>`subjectPublicKey` | `PkiKey.public_key` |  |
| <a name="fld-issuetlsclient.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issuetlsclient.notbefore"></a>`notBefore` | `DateTime.instant` |  |
| <a name="fld-issuetlsclient.notafter"></a>`notAfter` | `DateTime.instant` |  |
| <a name="fld-issuetlsclient.sans"></a>`sans` | `PkiName.general_name list` |  |
| <a name="fld-issuetlsclient.extraextensions"></a>`extraExtensions` | `X509Ext.extension list` |  |

### <a name="val-issuefromcsr"></a>`issueFromCsr`

```sml
val issueFromCsr : CryptoRandom.source -> {
  csr : X509Csr.csr,
  issuerCert : X509.certificate,
  issuerKey : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  notBefore : DateTime.instant,
  notAfter : DateTime.instant,
  extraExtensions : X509Ext.extension list
} -> X509.certificate
```

`issueFromCsr rng spec` verifies `csr`'s Proof-of-Possession signature and issues a signed X.509 v3 certificate from its subject and extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuefromcsr.csr"></a>`csr` | `X509Csr.csr` |  |
| <a name="fld-issuefromcsr.issuercert"></a>`issuerCert` | `X509.certificate` |  |
| <a name="fld-issuefromcsr.issuerkey"></a>`issuerKey` | `PkiKey.private_key` |  |
| <a name="fld-issuefromcsr.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issuefromcsr.notbefore"></a>`notBefore` | `DateTime.instant` |  |
| <a name="fld-issuefromcsr.notafter"></a>`notAfter` | `DateTime.instant` |  |
| <a name="fld-issuefromcsr.extraextensions"></a>`extraExtensions` | `X509Ext.extension list` |  |

---

<sub>Generated by runedoc from lib/pki/x509\_builder\_sig.sml; do not edit.</sub>
