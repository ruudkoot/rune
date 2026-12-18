# signature PKI

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_sig.sml](../../../../lib/pki/pki_sig.sml) |

## Synopsis

```sml
signature PKI
structure Pki :> PKI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Pki`](../str/Pki.md) | Pki: Unified Public Key Infrastructure facade for lib/tls, lib/http, and general PKI tooling (docs/plans/lib/pki.md, M10). | [lib/pki/pki.sml](../../../../lib/pki/pki.sml) |

Unified Public Key Infrastructure (`lib/pki`) facade providing one-shot TLS
server/client verification entry points (for `lib/tls` and `lib/http`),
identity bundle loading (PEM and PKCS\#12), and [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) inspection.

## Interface

<pre>
signature PKI =
sig
  type <a href="#type-tls_identity">tls_identity</a> = {
    <a href="#fld-tls_identity.privatekey">privateKey</a> : PkiKey.private_key,
    <a href="#fld-tls_identity.chain">chain</a> : X509.certificate list
  }
  datatype <a href="#type-pki_object">pki_object</a> =
      <a href="#con-objcertificate">ObjCertificate</a> of X509.certificate
    | <a href="#con-objcsr">ObjCsr</a> of X509Csr.csr
    | <a href="#con-objcrl">ObjCrl</a> of X509Crl.crl
    | <a href="#con-objpublickey">ObjPublicKey</a> of PkiKey.public_key
    | <a href="#con-objprivatekey">ObjPrivateKey</a> of PkiKey.private_key
  val <a href="#val-verifytlsserver">verifyTlsServer</a> : {
    <a href="#fld-verifytlsserver.chain">chain</a> : X509.certificate list,
    <a href="#fld-verifytlsserver.hostname">hostName</a> : string,
    <a href="#fld-verifytlsserver.truststore">trustStore</a> : PkiTrustStore.store,
    <a href="#fld-verifytlsserver.verifytime">verifyTime</a> : DateTime.instant,
    <a href="#fld-verifytlsserver.stapledocsp">stapledOcsp</a> : Word8Vector.vector option,
    <a href="#fld-verifytlsserver.tlssctlist">tlsSctList</a> : Word8Vector.vector option,
    <a href="#fld-verifytlsserver.ctlogs">ctLogs</a> : PkiCt.ct_log list,
    <a href="#fld-verifytlsserver.requirectscts">requireCtScts</a> : int,
    <a href="#fld-verifytlsserver.spkipinssha256">spkiPinsSha256</a> : Word8Vector.vector list
  } -&gt; PkiVerify.verify_result
  val <a href="#val-verifytlsclient">verifyTlsClient</a> : {
    <a href="#fld-verifytlsclient.chain">chain</a> : X509.certificate list,
    <a href="#fld-verifytlsclient.truststore">trustStore</a> : PkiTrustStore.store,
    <a href="#fld-verifytlsclient.verifytime">verifyTime</a> : DateTime.instant
  } -&gt; PkiVerify.verify_result
  val <a href="#val-loadtlsidentitypem">loadTlsIdentityPem</a> : {
    <a href="#fld-loadtlsidentitypem.certchainpem">certChainPem</a> : string,
    <a href="#fld-loadtlsidentitypem.privatekeypem">privateKeyPem</a> : string,
    <a href="#fld-loadtlsidentitypem.password">password</a> : string option
  } -&gt; tls_identity
  val <a href="#val-loadtlsidentitypkcs12">loadTlsIdentityPkcs12</a> : {
    <a href="#fld-loadtlsidentitypkcs12.p12der">p12Der</a> : Word8Vector.vector,
    <a href="#fld-loadtlsidentitypkcs12.password">password</a> : string
  } -&gt; tls_identity
  val <a href="#val-inspectpem">inspectPem</a> : {<a href="#fld-inspectpem.pem">pem</a> : string, <a href="#fld-inspectpem.password">password</a> : string option} -&gt; pki_object
  val <a href="#val-topretty">toPretty</a> : pki_object -&gt; unit Pretty.doc
end
</pre>

### <a name="type-tls_identity"></a>`tls_identity`

```sml
type tls_identity = {
  privateKey : PkiKey.private_key,
  chain : X509.certificate list
}
```

Loaded TLS server or mTLS client identity (private key + leaf-first certificate chain).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls_identity.privatekey"></a>`privateKey` | `PkiKey.private_key` |  |
| <a name="fld-tls_identity.chain"></a>`chain` | `X509.certificate list` |  |

### <a name="type-pki_object"></a>`pki_object`

```sml
datatype pki_object =
    ObjCertificate of X509.certificate
  | ObjCsr of X509Csr.csr
  | ObjCrl of X509Crl.crl
  | ObjPublicKey of PkiKey.public_key
  | ObjPrivateKey of PkiKey.private_key
```

Auto-detected PKI object parsed from PEM or DER input.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-objcertificate"></a>`ObjCertificate` | `X509.certificate` |  |
| <a name="con-objcsr"></a>`ObjCsr` | `X509Csr.csr` |  |
| <a name="con-objcrl"></a>`ObjCrl` | `X509Crl.crl` |  |
| <a name="con-objpublickey"></a>`ObjPublicKey` | `PkiKey.public_key` |  |
| <a name="con-objprivatekey"></a>`ObjPrivateKey` | `PkiKey.private_key` |  |

### <a name="val-verifytlsserver"></a>`verifyTlsServer`

```sml
val verifyTlsServer : {
  chain : X509.certificate list,
  hostName : string,
  trustStore : PkiTrustStore.store,
  verifyTime : DateTime.instant,
  stapledOcsp : Word8Vector.vector option,
  tlsSctList : Word8Vector.vector option,
  ctLogs : PkiCt.ct_log list,
  requireCtScts : int,
  spkiPinsSha256 : Word8Vector.vector list
} -> PkiVerify.verify_result
```

`verifyTlsServer spec` validates a TLS server certificate chain against `hostName`, `trustStore`, `verifyTime`, OCSP staple, CT SCTs, and SPKI pins.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifytlsserver.chain"></a>`chain` | `X509.certificate list` |  |
| <a name="fld-verifytlsserver.hostname"></a>`hostName` | `string` |  |
| <a name="fld-verifytlsserver.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-verifytlsserver.verifytime"></a>`verifyTime` | `DateTime.instant` |  |
| <a name="fld-verifytlsserver.stapledocsp"></a>`stapledOcsp` | `Word8Vector.vector option` |  |
| <a name="fld-verifytlsserver.tlssctlist"></a>`tlsSctList` | `Word8Vector.vector option` |  |
| <a name="fld-verifytlsserver.ctlogs"></a>`ctLogs` | `PkiCt.ct_log list` |  |
| <a name="fld-verifytlsserver.requirectscts"></a>`requireCtScts` | `int` |  |
| <a name="fld-verifytlsserver.spkipinssha256"></a>`spkiPinsSha256` | `Word8Vector.vector list` |  |

### <a name="val-verifytlsclient"></a>`verifyTlsClient`

```sml
val verifyTlsClient : {
  chain : X509.certificate list,
  trustStore : PkiTrustStore.store,
  verifyTime : DateTime.instant
} -> PkiVerify.verify_result
```

`verifyTlsClient spec` validates an mTLS client certificate chain against `trustStore` and `id-kp-clientAuth` EKU.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifytlsclient.chain"></a>`chain` | `X509.certificate list` |  |
| <a name="fld-verifytlsclient.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-verifytlsclient.verifytime"></a>`verifyTime` | `DateTime.instant` |  |

### <a name="val-loadtlsidentitypem"></a>`loadTlsIdentityPem`

```sml
val loadTlsIdentityPem : {
  certChainPem : string,
  privateKeyPem : string,
  password : string option
} -> tls_identity
```

`loadTlsIdentityPem {certChainPem, privateKeyPem, password}` loads and validates matching leaf certificate + intermediate chain + private key from PEM strings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadtlsidentitypem.certchainpem"></a>`certChainPem` | `string` |  |
| <a name="fld-loadtlsidentitypem.privatekeypem"></a>`privateKeyPem` | `string` |  |
| <a name="fld-loadtlsidentitypem.password"></a>`password` | `string option` |  |

### <a name="val-loadtlsidentitypkcs12"></a>`loadTlsIdentityPkcs12`

```sml
val loadTlsIdentityPkcs12 : {
  p12Der : Word8Vector.vector,
  password : string
} -> tls_identity
```

`loadTlsIdentityPkcs12 {p12Der, password}` loads a TLS identity from an RFC 7292 `.p12`/`.pfx` bundle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadtlsidentitypkcs12.p12der"></a>`p12Der` | `Word8Vector.vector` |  |
| <a name="fld-loadtlsidentitypkcs12.password"></a>`password` | `string` |  |

### <a name="val-inspectpem"></a>`inspectPem`

```sml
val inspectPem : {pem : string, password : string option} -> pki_object
```

`inspectPem {pem, password}` auto-detects and parses a PEM certificate, CSR, CRL, public key, or private key.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inspectpem.pem"></a>`pem` | `string` |  |
| <a name="fld-inspectpem.password"></a>`password` | `string option` |  |

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : pki_object -> unit Pretty.doc
```

`toPretty obj` renders a human-readable `lib/pretty` summary of `obj`.

---

<sub>Generated by runedoc from lib/pki/pki\_sig.sml; do not edit.</sub>
