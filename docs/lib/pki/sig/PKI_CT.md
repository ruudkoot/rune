# signature PKI_CT

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_CT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_ct\_sig.sml](../../../../lib/pki/pki_ct_sig.sml) |

## Synopsis

```sml
signature PKI_CT
structure PkiCt :> PKI_CT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiCt`](../str/PkiCt.md) | PkiCt: RFC 6962 Certificate Transparency SCT list codec, precertificate TBS reconstruction, and cryptographic verifier (docs/plans/lib/pki.md, M9). | [lib/pki/pki\_ct.sml](../../../../lib/pki/pki_ct.sml) |

RFC 6962 Certificate Transparency (CT) Signed Certificate Timestamp (SCT)
binary list parser, precertificate TBS reconstruction, and signature
verification for X.509 embedded SCTs, TLS extension 18, and OCSP SCTs.

## Interface

<pre>
signature PKI_CT =
sig
  type <a href="#type-ct_log">ct_log</a> = {
    <a href="#fld-ct_log.logid">logId</a> : Word8Vector.vector,
    <a href="#fld-ct_log.publickey">publicKey</a> : PkiKey.public_key
  }
  type <a href="#type-sct">sct</a> = {
    <a href="#fld-sct.version">version</a> : int,
    <a href="#fld-sct.logid">logId</a> : Word8Vector.vector,
    <a href="#fld-sct.timestampms">timestampMs</a> : IntInf.int,
    <a href="#fld-sct.extensions">extensions</a> : Word8Vector.vector,
    <a href="#fld-sct.hashalgid">hashAlgId</a> : int,
    <a href="#fld-sct.sigalgid">sigAlgId</a> : int,
    <a href="#fld-sct.sigbytes">sigBytes</a> : Word8Vector.vector
  }
  datatype <a href="#type-sct_origin">sct_origin</a> =
      <a href="#con-embeddedprecert">EmbeddedPrecert</a> of {<a href="#fld-embeddedprecert.issuer">issuer</a> : X509.certificate}
    | <a href="#con-tlsorocsp">TlsOrOcsp</a>
  val <a href="#val-makelog">makeLog</a> : PkiKey.public_key -&gt; ct_log
  val <a href="#val-parsesctlist">parseSctList</a> : Word8Vector.vector -&gt; sct list
  val <a href="#val-encodesctlist">encodeSctList</a> : sct list -&gt; Word8Vector.vector
  val <a href="#val-extractembeddedscts">extractEmbeddedScts</a> : X509.certificate -&gt; sct list
  val <a href="#val-reconstructprecerttbs">reconstructPrecertTbs</a> : X509.certificate -&gt; Word8Vector.vector
  val <a href="#val-verifysct">verifySct</a> : {<a href="#fld-verifysct.sct">sct</a> : sct, <a href="#fld-verifysct.cert">cert</a> : X509.certificate, <a href="#fld-verifysct.origin">origin</a> : sct_origin, <a href="#fld-verifysct.logs">logs</a> : ct_log list} -&gt; bool
  val <a href="#val-countvalidscts">countValidScts</a> : {
    <a href="#fld-countvalidscts.cert">cert</a> : X509.certificate,
    <a href="#fld-countvalidscts.issueropt">issuerOpt</a> : X509.certificate option,
    <a href="#fld-countvalidscts.tlssctlist">tlsSctList</a> : Word8Vector.vector option,
    <a href="#fld-countvalidscts.logs">logs</a> : ct_log list
  } -&gt; int
  val <a href="#val-issuesct">issueSct</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issuesct.logkey">logKey</a> : PkiKey.private_key,
    <a href="#fld-issuesct.cert">cert</a> : X509.certificate,
    <a href="#fld-issuesct.origin">origin</a> : sct_origin,
    <a href="#fld-issuesct.timestampms">timestampMs</a> : IntInf.int
  } -&gt; sct
end
</pre>

### <a name="type-ct_log"></a>`ct_log`

```sml
type ct_log = {
  logId : Word8Vector.vector,
  publicKey : PkiKey.public_key
}
```

A trusted CT log operator key descriptor (`logId = SHA-256(SPKI)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ct_log.logid"></a>`logId` | `Word8Vector.vector` |  |
| <a name="fld-ct_log.publickey"></a>`publicKey` | `PkiKey.public_key` |  |

### <a name="type-sct"></a>`sct`

```sml
type sct = {
  version : int,
  logId : Word8Vector.vector,
  timestampMs : IntInf.int,
  extensions : Word8Vector.vector,
  hashAlgId : int,
  sigAlgId : int,
  sigBytes : Word8Vector.vector
}
```

Parsed RFC 6962 section 3.2 `SignedCertificateTimestamp`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sct.version"></a>`version` | `int` |  |
| <a name="fld-sct.logid"></a>`logId` | `Word8Vector.vector` |  |
| <a name="fld-sct.timestampms"></a>`timestampMs` | `IntInf.int` |  |
| <a name="fld-sct.extensions"></a>`extensions` | `Word8Vector.vector` |  |
| <a name="fld-sct.hashalgid"></a>`hashAlgId` | `int` |  |
| <a name="fld-sct.sigalgid"></a>`sigAlgId` | `int` |  |
| <a name="fld-sct.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="type-sct_origin"></a>`sct_origin`

```sml
datatype sct_origin =
    EmbeddedPrecert of {issuer : X509.certificate}
  | TlsOrOcsp
```

Whether an SCT was delivered via X.509 embedded extension (precert) or TLS/OCSP (x509\_entry).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-embeddedprecert"></a>`EmbeddedPrecert` | `{issuer : X509.certificate}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-embeddedprecert.issuer"></a>`issuer` | `X509.certificate` |  |
| <a name="con-tlsorocsp"></a>`TlsOrOcsp` |  |  |

### <a name="val-makelog"></a>`makeLog`

```sml
val makeLog : PkiKey.public_key -> ct_log
```

`makeLog publicKey` creates a [`ct_log`](#type-ct_log) computing `logId = PkiKey.spkiSha256 publicKey`.

### <a name="val-parsesctlist"></a>`parseSctList`

```sml
val parseSctList : Word8Vector.vector -> sct list
```

`parseSctList raw` parses an RFC 6962 section 3.3 TLS-encoded `SignedCertificateTimestampList`.

### <a name="val-encodesctlist"></a>`encodeSctList`

```sml
val encodeSctList : sct list -> Word8Vector.vector
```

`encodeSctList scts` encodes `scts` into an RFC 6962 `SignedCertificateTimestampList`.

### <a name="val-extractembeddedscts"></a>`extractEmbeddedScts`

```sml
val extractEmbeddedScts : X509.certificate -> sct list
```

`extractEmbeddedScts cert` extracts and parses all SCTs from X.509 extension `1.3.6.1.4.1.11129.2.4.2`.

### <a name="val-reconstructprecerttbs"></a>`reconstructPrecertTbs`

```sml
val reconstructPrecertTbs : X509.certificate -> Word8Vector.vector
```

`reconstructPrecertTbs cert` rebuilds `TBSCertificate` DER with the embedded CT SCT extension excised per RFC 6962 section 3.2.

### <a name="val-verifysct"></a>`verifySct`

```sml
val verifySct : {sct : sct, cert : X509.certificate, origin : sct_origin, logs : ct_log list} -> bool
```

`verifySct {sct, cert, origin, logs}` verifies `sct` cryptographically against matching `logId` in `logs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifysct.sct"></a>`sct` | `sct` |  |
| <a name="fld-verifysct.cert"></a>`cert` | `X509.certificate` |  |
| <a name="fld-verifysct.origin"></a>`origin` | `sct_origin` |  |
| <a name="fld-verifysct.logs"></a>`logs` | `ct_log list` |  |

### <a name="val-countvalidscts"></a>`countValidScts`

```sml
val countValidScts : {
  cert : X509.certificate,
  issuerOpt : X509.certificate option,
  tlsSctList : Word8Vector.vector option,
  logs : ct_log list
} -> int
```

`countValidScts {cert, issuerOpt, tlsSctList, logs}` counts verified distinct-log SCTs across both embedded X.509 and TLS extension 18 sources.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-countvalidscts.cert"></a>`cert` | `X509.certificate` |  |
| <a name="fld-countvalidscts.issueropt"></a>`issuerOpt` | `X509.certificate option` |  |
| <a name="fld-countvalidscts.tlssctlist"></a>`tlsSctList` | `Word8Vector.vector option` |  |
| <a name="fld-countvalidscts.logs"></a>`logs` | `ct_log list` |  |

### <a name="val-issuesct"></a>`issueSct`

```sml
val issueSct : CryptoRandom.source -> {
  logKey : PkiKey.private_key,
  cert : X509.certificate,
  origin : sct_origin,
  timestampMs : IntInf.int
} -> sct
```

`issueSct rng {logKey, cert, origin, timestampMs}` signs a valid RFC 6962 v1 SCT (for testing &amp; CT log tooling).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuesct.logkey"></a>`logKey` | `PkiKey.private_key` |  |
| <a name="fld-issuesct.cert"></a>`cert` | `X509.certificate` |  |
| <a name="fld-issuesct.origin"></a>`origin` | `sct_origin` |  |
| <a name="fld-issuesct.timestampms"></a>`timestampMs` | `IntInf.int` |  |

---

<sub>Generated by runedoc from lib/pki/pki\_ct\_sig.sml; do not edit.</sub>
