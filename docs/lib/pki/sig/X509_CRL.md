# signature X509_CRL

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **X509_CRL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/pki/x509\_crl\_sig.sml](../../../../lib/pki/x509_crl_sig.sml) |

## Synopsis

```sml
signature X509_CRL
structure X509Crl :> X509_CRL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`X509Crl`](../str/X509Crl.md) | X509Crl: RFC 5280 section 5 X.509 v2 CRL parser, delta CRL merger, signature verifier, and issuer (docs/plans/lib/pki.md, M9). | [lib/pki/x509\_crl.sml](../../../../lib/pki/x509_crl.sml) |

RFC 5280 section 5 X.509 v2 Certificate Revocation Lists (CRLs), delta CRL
merging, reason codes, signature verification, and CRL issuance.

## Interface

<pre>
signature X509_CRL =
sig
  datatype <a href="#type-crl_reason">crl_reason</a> =
      <a href="#con-unspecified">Unspecified</a>
    | <a href="#con-keycompromise">KeyCompromise</a>
    | <a href="#con-cacompromise">CaCompromise</a>
    | <a href="#con-affiliationchanged">AffiliationChanged</a>
    | <a href="#con-superseded">Superseded</a>
    | <a href="#con-cessationofoperation">CessationOfOperation</a>
    | <a href="#con-certificatehold">CertificateHold</a>
    | <a href="#con-removefromcrl">RemoveFromCrl</a>
    | <a href="#con-privilegewithdrawn">PrivilegeWithdrawn</a>
    | <a href="#con-aacompromise">AaCompromise</a>
  type <a href="#type-revoked_entry">revoked_entry</a> = {
    <a href="#fld-revoked_entry.serialnumber">serialNumber</a> : IntInf.int,
    <a href="#fld-revoked_entry.revocationdate">revocationDate</a> : DateTime.instant,
    <a href="#fld-revoked_entry.reason">reason</a> : crl_reason option,
    <a href="#fld-revoked_entry.invaliditydate">invalidityDate</a> : DateTime.instant option
  }
  type <a href="#type-crl">crl</a> = {
    <a href="#fld-crl.version">version</a> : int,
    <a href="#fld-crl.signaturealgorithm">signatureAlgorithm</a> : PkiAlg.sig_alg,
    <a href="#fld-crl.issuer">issuer</a> : PkiName.name,
    <a href="#fld-crl.thisupdate">thisUpdate</a> : DateTime.instant,
    <a href="#fld-crl.nextupdate">nextUpdate</a> : DateTime.instant option,
    <a href="#fld-crl.revoked">revoked</a> : revoked_entry list,
    <a href="#fld-crl.crlnumber">crlNumber</a> : IntInf.int option,
    <a href="#fld-crl.deltacrlindicator">deltaCrlIndicator</a> : IntInf.int option,
    <a href="#fld-crl.authoritykeyid">authorityKeyId</a> : X509Ext.authority_key_id option,
    <a href="#fld-crl.extensions">extensions</a> : X509Ext.extension list,
    <a href="#fld-crl.signaturebytes">signatureBytes</a> : Word8Vector.vector,
    <a href="#fld-crl.rawder">rawDer</a> : Word8Vector.vector,
    <a href="#fld-crl.tbsder">tbsDer</a> : Word8Vector.vector
  }
  datatype <a href="#type-check_result">check_result</a> =
      <a href="#con-notrevoked">NotRevoked</a>
    | <a href="#con-revoked">Revoked</a> of revoked_entry
  val <a href="#val-parsederwith">parseDerWith</a> : PkiConfig.parse_policy * PkiConfig.limits -&gt; Word8Vector.vector -&gt; crl
  val <a href="#val-parseder">parseDer</a> : Word8Vector.vector -&gt; crl
  val <a href="#val-parsepem">parsePem</a> : string -&gt; crl
  val <a href="#val-encodepem">encodePem</a> : crl -&gt; string
  val <a href="#val-verifysignature">verifySignature</a> : {<a href="#fld-verifysignature.crl">crl</a> : crl, <a href="#fld-verifysignature.issuerkey">issuerKey</a> : PkiKey.public_key} -&gt; bool
  val <a href="#val-isfreshat">isFreshAt</a> : crl * DateTime.instant -&gt; bool
  val <a href="#val-mergedelta">mergeDelta</a> : {<a href="#fld-mergedelta.base">base</a> : crl, <a href="#fld-mergedelta.delta">delta</a> : crl} -&gt; crl
  val <a href="#val-checkcert">checkCert</a> : crl * IntInf.int -&gt; check_result
  val <a href="#val-issue">issue</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issue.issuer">issuer</a> : PkiName.name,
    <a href="#fld-issue.issuerkey">issuerKey</a> : PkiKey.private_key,
    <a href="#fld-issue.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issue.thisupdate">thisUpdate</a> : DateTime.instant,
    <a href="#fld-issue.nextupdate">nextUpdate</a> : DateTime.instant option,
    <a href="#fld-issue.crlnumber">crlNumber</a> : IntInf.int option,
    <a href="#fld-issue.revoked">revoked</a> : revoked_entry list
  } -&gt; crl
end
</pre>

### <a name="type-crl_reason"></a>`crl_reason`

```sml
datatype crl_reason =
    Unspecified
  | KeyCompromise
  | CaCompromise
  | AffiliationChanged
  | Superseded
  | CessationOfOperation
  | CertificateHold
  | RemoveFromCrl
  | PrivilegeWithdrawn
  | AaCompromise
```

RFC 5280 section 5.3.1 CRL revocation reason codes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unspecified"></a>`Unspecified` |  |  |
| <a name="con-keycompromise"></a>`KeyCompromise` |  |  |
| <a name="con-cacompromise"></a>`CaCompromise` |  |  |
| <a name="con-affiliationchanged"></a>`AffiliationChanged` |  |  |
| <a name="con-superseded"></a>`Superseded` |  |  |
| <a name="con-cessationofoperation"></a>`CessationOfOperation` |  |  |
| <a name="con-certificatehold"></a>`CertificateHold` |  |  |
| <a name="con-removefromcrl"></a>`RemoveFromCrl` |  |  |
| <a name="con-privilegewithdrawn"></a>`PrivilegeWithdrawn` |  |  |
| <a name="con-aacompromise"></a>`AaCompromise` |  |  |

### <a name="type-revoked_entry"></a>`revoked_entry`

```sml
type revoked_entry = {
  serialNumber : IntInf.int,
  revocationDate : DateTime.instant,
  reason : crl_reason option,
  invalidityDate : DateTime.instant option
}
```

One revoked certificate entry in a CRL.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-revoked_entry.serialnumber"></a>`serialNumber` | `IntInf.int` |  |
| <a name="fld-revoked_entry.revocationdate"></a>`revocationDate` | `DateTime.instant` |  |
| <a name="fld-revoked_entry.reason"></a>`reason` | `crl_reason option` |  |
| <a name="fld-revoked_entry.invaliditydate"></a>`invalidityDate` | `DateTime.instant option` |  |

### <a name="type-crl"></a>`crl`

```sml
type crl = {
  version : int,
  signatureAlgorithm : PkiAlg.sig_alg,
  issuer : PkiName.name,
  thisUpdate : DateTime.instant,
  nextUpdate : DateTime.instant option,
  revoked : revoked_entry list,
  crlNumber : IntInf.int option,
  deltaCrlIndicator : IntInf.int option,
  authorityKeyId : X509Ext.authority_key_id option,
  extensions : X509Ext.extension list,
  signatureBytes : Word8Vector.vector,
  rawDer : Word8Vector.vector,
  tbsDer : Word8Vector.vector
}
```

Parsed X.509 CRL retaining exact verbatim `tbsDer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crl.version"></a>`version` | `int` |  |
| <a name="fld-crl.signaturealgorithm"></a>`signatureAlgorithm` | `PkiAlg.sig_alg` |  |
| <a name="fld-crl.issuer"></a>`issuer` | `PkiName.name` |  |
| <a name="fld-crl.thisupdate"></a>`thisUpdate` | `DateTime.instant` |  |
| <a name="fld-crl.nextupdate"></a>`nextUpdate` | `DateTime.instant option` |  |
| <a name="fld-crl.revoked"></a>`revoked` | `revoked_entry list` |  |
| <a name="fld-crl.crlnumber"></a>`crlNumber` | `IntInf.int option` |  |
| <a name="fld-crl.deltacrlindicator"></a>`deltaCrlIndicator` | `IntInf.int option` |  |
| <a name="fld-crl.authoritykeyid"></a>`authorityKeyId` | `X509Ext.authority_key_id option` |  |
| <a name="fld-crl.extensions"></a>`extensions` | `X509Ext.extension list` |  |
| <a name="fld-crl.signaturebytes"></a>`signatureBytes` | `Word8Vector.vector` |  |
| <a name="fld-crl.rawder"></a>`rawDer` | `Word8Vector.vector` |  |
| <a name="fld-crl.tbsder"></a>`tbsDer` | `Word8Vector.vector` |  |

### <a name="type-check_result"></a>`check_result`

```sml
datatype check_result =
    NotRevoked
  | Revoked of revoked_entry
```

Revocation lookup result for a certificate against a CRL.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notrevoked"></a>`NotRevoked` |  |  |
| <a name="con-revoked"></a>`Revoked` | `revoked_entry` |  |

### <a name="val-parsederwith"></a>`parseDerWith`

```sml
val parseDerWith : PkiConfig.parse_policy * PkiConfig.limits -> Word8Vector.vector -> crl
```

`parseDerWith (policy, limits) der` parses a DER X.509 CRL enforcing `maxCrlBytes` and `maxCrlEntries`.

### <a name="val-parseder"></a>`parseDer`

```sml
val parseDer : Word8Vector.vector -> crl
```

`parseDer der` parses a DER X.509 CRL under `WebPkiCompat` and `defaultLimits`.

### <a name="val-parsepem"></a>`parsePem`

```sml
val parsePem : string -> crl
```

`parsePem pem` parses an `"X509 CRL"` PEM block.

### <a name="val-encodepem"></a>`encodePem`

```sml
val encodePem : crl -> string
```

`encodePem c` emits a canonical RFC 7468 `"X509 CRL"` PEM block.

### <a name="val-verifysignature"></a>`verifySignature`

```sml
val verifySignature : {crl : crl, issuerKey : PkiKey.public_key} -> bool
```

`verifySignature {crl, issuerKey}` verifies the CRL signature over verbatim `#tbsDer crl`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifysignature.crl"></a>`crl` | `crl` |  |
| <a name="fld-verifysignature.issuerkey"></a>`issuerKey` | `PkiKey.public_key` |  |

### <a name="val-isfreshat"></a>`isFreshAt`

```sml
val isFreshAt : crl * DateTime.instant -> bool
```

`isFreshAt (c, t)` checks `thisUpdate <= t` and (when `nextUpdate` is present) `t <= nextUpdate`.

### <a name="val-mergedelta"></a>`mergeDelta`

```sml
val mergeDelta : {base : crl, delta : crl} -> crl
```

`mergeDelta {base, delta}` merges a delta CRL onto `base` (handling [`RemoveFromCrl`](#con-removefromcrl) entries per RFC 5280 section 5.2.4).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mergedelta.base"></a>`base` | `crl` |  |
| <a name="fld-mergedelta.delta"></a>`delta` | `crl` |  |

### <a name="val-checkcert"></a>`checkCert`

```sml
val checkCert : crl * IntInf.int -> check_result
```

`checkCert (c, serial)` looks up `serial` in `c`.

### <a name="val-issue"></a>`issue`

```sml
val issue : CryptoRandom.source -> {
  issuer : PkiName.name,
  issuerKey : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  thisUpdate : DateTime.instant,
  nextUpdate : DateTime.instant option,
  crlNumber : IntInf.int option,
  revoked : revoked_entry list
} -> crl
```

`issue rng spec` creates and signs a canonical DER X.509 v2 CRL.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issue.issuer"></a>`issuer` | `PkiName.name` |  |
| <a name="fld-issue.issuerkey"></a>`issuerKey` | `PkiKey.private_key` |  |
| <a name="fld-issue.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issue.thisupdate"></a>`thisUpdate` | `DateTime.instant` |  |
| <a name="fld-issue.nextupdate"></a>`nextUpdate` | `DateTime.instant option` |  |
| <a name="fld-issue.crlnumber"></a>`crlNumber` | `IntInf.int option` |  |
| <a name="fld-issue.revoked"></a>`revoked` | `revoked_entry list` |  |

---

<sub>Generated by runedoc from lib/pki/x509\_crl\_sig.sml; do not edit.</sub>
