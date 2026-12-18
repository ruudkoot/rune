# signature PKI_VERIFY

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_VERIFY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_verify\_sig.sml](../../../../lib/pki/pki_verify_sig.sml) |

## Synopsis

```sml
signature PKI_VERIFY
structure PkiVerify :> PKI_VERIFY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiVerify`](../str/PkiVerify.md) | PkiVerify: Bounded multi-path DAG certificate chain builder and dual WebPKI (RFC 9525 / CA/B Forum) + RFC 5280 section 6 PKIX verifier (docs/plans/lib/pki.md, M8). | [lib/pki/pki\_verify.sml](../../../../lib/pki/pki_verify.sml) |

Dual X.509 certificate path builder and verifier supporting both strict
CA/B Forum WebPKI (RFC 9525) and full RFC 5280 section 6 PKIX policy graph
validation, with bounded multi-path DAG search, explicit `verifyTime`,
`NameConstraints`, CRL/OCSP stapling, CT SCTs, and SPKI pinning.

## Interface

<pre>
signature PKI_VERIFY =
sig
  datatype <a href="#type-profile">profile</a> =
      <a href="#con-webpkiprofile">WebPkiProfile</a>
    | <a href="#con-pkixprofile">PkixProfile</a>
  datatype <a href="#type-revocation_mode">revocation_mode</a> =
      <a href="#con-norevocation">NoRevocation</a>
    | <a href="#con-stapledocsponly">StapledOcspOnly</a>
    | <a href="#con-softfail">SoftFail</a>
    | <a href="#con-hardfail">HardFail</a>
  type <a href="#type-verify_error">verify_error</a> = {
    <a href="#fld-verify_error.kind">kind</a> : PkiConfig.error_kind,
    <a href="#fld-verify_error.depth">depth</a> : int,
    <a href="#fld-verify_error.message">message</a> : string
  }
  type <a href="#type-verify_options">verify_options</a> = {
    <a href="#fld-verify_options.profile">profile</a> : profile,
    <a href="#fld-verify_options.verifytime">verifyTime</a> : DateTime.instant,
    <a href="#fld-verify_options.truststore">trustStore</a> : PkiTrustStore.store,
    <a href="#fld-verify_options.intermediates">intermediates</a> : X509.certificate list,
    <a href="#fld-verify_options.requiredeku">requiredEku</a> : Asn1Oid.oid option,
    <a href="#fld-verify_options.host">host</a> : PkiHost.host_id option,
    <a href="#fld-verify_options.allowcommonnamefallback">allowCommonNameFallback</a> : bool,
    <a href="#fld-verify_options.minrsabits">minRsaBits</a> : int,
    <a href="#fld-verify_options.allowsha1">allowSha1</a> : bool,
    <a href="#fld-verify_options.requirectscts">requireCtScts</a> : int,
    <a href="#fld-verify_options.ctlogs">ctLogs</a> : PkiCt.ct_log list,
    <a href="#fld-verify_options.stapledocsp">stapledOcsp</a> : Word8Vector.vector option,
    <a href="#fld-verify_options.tlssctlist">tlsSctList</a> : Word8Vector.vector option,
    <a href="#fld-verify_options.crls">crls</a> : X509Crl.crl list,
    <a href="#fld-verify_options.revocationmode">revocationMode</a> : revocation_mode,
    <a href="#fld-verify_options.fetchcrl">fetchCrl</a> : (string -&gt; Word8Vector.vector option) option,
    <a href="#fld-verify_options.fetchocsp">fetchOcsp</a> : ({url : string, requestDer : Word8Vector.vector} -&gt; Word8Vector.vector option) option,
    <a href="#fld-verify_options.spkipinssha256">spkiPinsSha256</a> : Word8Vector.vector list,
    <a href="#fld-verify_options.initialpolicyset">initialPolicySet</a> : Asn1Oid.oid list,
    <a href="#fld-verify_options.requireexplicitpolicy">requireExplicitPolicy</a> : bool,
    <a href="#fld-verify_options.inhibitpolicymapping">inhibitPolicyMapping</a> : bool,
    <a href="#fld-verify_options.inhibitanypolicy">inhibitAnyPolicy</a> : bool,
    <a href="#fld-verify_options.limits">limits</a> : PkiConfig.limits
  }
  type <a href="#type-verify_result">verify_result</a> = {
    <a href="#fld-verify_result.valid">valid</a> : bool,
    <a href="#fld-verify_result.verifiedchain">verifiedChain</a> : X509.certificate list,
    <a href="#fld-verify_result.validpolicies">validPolicies</a> : Asn1Oid.oid list,
    <a href="#fld-verify_result.ocspstatus">ocspStatus</a> : X509Ocsp.cert_status option,
    <a href="#fld-verify_result.validscts">validScts</a> : int,
    <a href="#fld-verify_result.errors">errors</a> : verify_error list
  }
  val <a href="#val-defaultwebpkioptions">defaultWebPkiOptions</a> : {<a href="#fld-defaultwebpkioptions.truststore">trustStore</a> : PkiTrustStore.store, <a href="#fld-defaultwebpkioptions.verifytime">verifyTime</a> : DateTime.instant} -&gt; verify_options
  val <a href="#val-defaultpkixoptions">defaultPkixOptions</a> : {<a href="#fld-defaultpkixoptions.truststore">trustStore</a> : PkiTrustStore.store, <a href="#fld-defaultpkixoptions.verifytime">verifyTime</a> : DateTime.instant} -&gt; verify_options
  val <a href="#val-verify">verify</a> : verify_options -&gt; X509.certificate -&gt; verify_result
  val <a href="#val-verifypins">verifyPins</a> : {<a href="#fld-verifypins.chain">chain</a> : X509.certificate list, <a href="#fld-verifypins.spkipinssha256">spkiPinsSha256</a> : Word8Vector.vector list} -&gt; bool
end
</pre>

### <a name="type-profile"></a>`profile`

```sml
datatype profile =
    WebPkiProfile
  | PkixProfile
```

Validation profile: modern WebPKI (TLS/HTTPS) or full RFC 5280 PKIX.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-webpkiprofile"></a>`WebPkiProfile` |  |  |
| <a name="con-pkixprofile"></a>`PkixProfile` |  |  |

### <a name="type-revocation_mode"></a>`revocation_mode`

```sml
datatype revocation_mode =
    NoRevocation
  | StapledOcspOnly
  | SoftFail
  | HardFail
```

Revocation checking policy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-norevocation"></a>`NoRevocation` |  |  |
| <a name="con-stapledocsponly"></a>`StapledOcspOnly` |  |  |
| <a name="con-softfail"></a>`SoftFail` |  |  |
| <a name="con-hardfail"></a>`HardFail` |  |  |

### <a name="type-verify_error"></a>`verify_error`

```sml
type verify_error = {
  kind : PkiConfig.error_kind,
  depth : int,
  message : string
}
```

Structured failure diagnostic recorded at a specific chain depth (`0` \= leaf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify_error.kind"></a>`kind` | `PkiConfig.error_kind` |  |
| <a name="fld-verify_error.depth"></a>`depth` | `int` |  |
| <a name="fld-verify_error.message"></a>`message` | `string` |  |

### <a name="type-verify_options"></a>`verify_options`

```sml
type verify_options = {
  profile : profile,
  verifyTime : DateTime.instant,
  trustStore : PkiTrustStore.store,
  intermediates : X509.certificate list,
  requiredEku : Asn1Oid.oid option,
  host : PkiHost.host_id option,
  allowCommonNameFallback : bool,
  minRsaBits : int,
  allowSha1 : bool,
  requireCtScts : int,
  ctLogs : PkiCt.ct_log list,
  stapledOcsp : Word8Vector.vector option,
  tlsSctList : Word8Vector.vector option,
  crls : X509Crl.crl list,
  revocationMode : revocation_mode,
  fetchCrl : (string -> Word8Vector.vector option) option,
  fetchOcsp : ({url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option) option,
  spkiPinsSha256 : Word8Vector.vector list,
  initialPolicySet : Asn1Oid.oid list,
  requireExplicitPolicy : bool,
  inhibitPolicyMapping : bool,
  inhibitAnyPolicy : bool,
  limits : PkiConfig.limits
}
```

Full verification configuration with explicit `verifyTime` (never hidden wall-clock state).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify_options.profile"></a>`profile` | `profile` |  |
| <a name="fld-verify_options.verifytime"></a>`verifyTime` | `DateTime.instant` |  |
| <a name="fld-verify_options.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-verify_options.intermediates"></a>`intermediates` | `X509.certificate list` |  |
| <a name="fld-verify_options.requiredeku"></a>`requiredEku` | `Asn1Oid.oid option` |  |
| <a name="fld-verify_options.host"></a>`host` | `PkiHost.host_id option` |  |
| <a name="fld-verify_options.allowcommonnamefallback"></a>`allowCommonNameFallback` | `bool` |  |
| <a name="fld-verify_options.minrsabits"></a>`minRsaBits` | `int` |  |
| <a name="fld-verify_options.allowsha1"></a>`allowSha1` | `bool` |  |
| <a name="fld-verify_options.requirectscts"></a>`requireCtScts` | `int` |  |
| <a name="fld-verify_options.ctlogs"></a>`ctLogs` | `PkiCt.ct_log list` |  |
| <a name="fld-verify_options.stapledocsp"></a>`stapledOcsp` | `Word8Vector.vector option` |  |
| <a name="fld-verify_options.tlssctlist"></a>`tlsSctList` | `Word8Vector.vector option` |  |
| <a name="fld-verify_options.crls"></a>`crls` | `X509Crl.crl list` |  |
| <a name="fld-verify_options.revocationmode"></a>`revocationMode` | `revocation_mode` |  |
| <a name="fld-verify_options.fetchcrl"></a>`fetchCrl` | `(string -> Word8Vector.vector option) option` |  |
| <a name="fld-verify_options.fetchocsp"></a>`fetchOcsp` | `({url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option) option` |  |
| <a name="fld-verify_options.spkipinssha256"></a>`spkiPinsSha256` | `Word8Vector.vector list` |  |
| <a name="fld-verify_options.initialpolicyset"></a>`initialPolicySet` | `Asn1Oid.oid list` |  |
| <a name="fld-verify_options.requireexplicitpolicy"></a>`requireExplicitPolicy` | `bool` |  |
| <a name="fld-verify_options.inhibitpolicymapping"></a>`inhibitPolicyMapping` | `bool` |  |
| <a name="fld-verify_options.inhibitanypolicy"></a>`inhibitAnyPolicy` | `bool` |  |
| <a name="fld-verify_options.limits"></a>`limits` | `PkiConfig.limits` |  |

### <a name="type-verify_result"></a>`verify_result`

```sml
type verify_result = {
  valid : bool,
  verifiedChain : X509.certificate list,
  validPolicies : Asn1Oid.oid list,
  ocspStatus : X509Ocsp.cert_status option,
  validScts : int,
  errors : verify_error list
}
```

Verification verdict containing the verified chain (leaf -\> ... -\> root) on success or diagnostics on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify_result.valid"></a>`valid` | `bool` |  |
| <a name="fld-verify_result.verifiedchain"></a>`verifiedChain` | `X509.certificate list` |  |
| <a name="fld-verify_result.validpolicies"></a>`validPolicies` | `Asn1Oid.oid list` |  |
| <a name="fld-verify_result.ocspstatus"></a>`ocspStatus` | `X509Ocsp.cert_status option` |  |
| <a name="fld-verify_result.validscts"></a>`validScts` | `int` |  |
| <a name="fld-verify_result.errors"></a>`errors` | `verify_error list` |  |

### <a name="val-defaultwebpkioptions"></a>`defaultWebPkiOptions`

```sml
val defaultWebPkiOptions : {trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> verify_options
```

`defaultWebPkiOptions {trustStore, verifyTime}` builds strict CA/B Forum WebPKI options (`serverAuth`, min 2048-bit RSA, no SHA-1, no CN fallback).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultwebpkioptions.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-defaultwebpkioptions.verifytime"></a>`verifyTime` | `DateTime.instant` |  |

### <a name="val-defaultpkixoptions"></a>`defaultPkixOptions`

```sml
val defaultPkixOptions : {trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> verify_options
```

`defaultPkixOptions {trustStore, verifyTime}` builds RFC 5280 section 6 PKIX options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultpkixoptions.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-defaultpkixoptions.verifytime"></a>`verifyTime` | `DateTime.instant` |  |

### <a name="val-verify"></a>`verify`

```sml
val verify : verify_options -> X509.certificate -> verify_result
```

`verify opts leaf` builds candidate chains (handling cross-signed intermediates up to `maxPathBuilds`) and validates `leaf` against `opts`.

### <a name="val-verifypins"></a>`verifyPins`

```sml
val verifyPins : {chain : X509.certificate list, spkiPinsSha256 : Word8Vector.vector list} -> bool
```

`verifyPins {chain, spkiPinsSha256}` returns `true` iff pins are empty or a certificate in `chain` matches a pin's SPKI SHA-256 hash.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifypins.chain"></a>`chain` | `X509.certificate list` |  |
| <a name="fld-verifypins.spkipinssha256"></a>`spkiPinsSha256` | `Word8Vector.vector list` |  |

---

<sub>Generated by runedoc from lib/pki/pki\_verify\_sig.sml; do not edit.</sub>
