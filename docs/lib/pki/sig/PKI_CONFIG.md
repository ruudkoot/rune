# signature PKI_CONFIG

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_config\_sig.sml](../../../../lib/pki/pki_config_sig.sml) |

## Synopsis

```sml
signature PKI_CONFIG
structure PkiConfig :> PKI_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiConfig`](../str/PkiConfig.md) | PkiConfig: PKI parsing policies, DoS limits, and structured error reporting (docs/plans/lib/pki.md, M5). | [lib/pki/pki\_config.sml](../../../../lib/pki/pki_config.sml) |

PKI parsing policies, resource and DoS limits, and structured error reporting.

## Interface

<pre>
signature PKI_CONFIG =
sig
  datatype <a href="#type-parse_policy">parse_policy</a> =
      <a href="#con-strictder">StrictDer</a>
    | <a href="#con-webpkicompat">WebPkiCompat</a>
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-malformedder">MalformedDer</a>
    | <a href="#con-malformedpem">MalformedPem</a>
    | <a href="#con-unsupportedalgorithm">UnsupportedAlgorithm</a>
    | <a href="#con-weakalgorithm">WeakAlgorithm</a>
    | <a href="#con-keymismatch">KeyMismatch</a>
    | <a href="#con-badsignature">BadSignature</a>
    | <a href="#con-expired">Expired</a>
    | <a href="#con-notyetvalid">NotYetValid</a>
    | <a href="#con-untrustedroot">UntrustedRoot</a>
    | <a href="#con-pathtoolong">PathTooLong</a>
    | <a href="#con-nameconstraintviolation">NameConstraintViolation</a>
    | <a href="#con-hostnamemismatch">HostnameMismatch</a>
    | <a href="#con-invalidkeyusage">InvalidKeyUsage</a>
    | <a href="#con-invalidextkeyusage">InvalidExtKeyUsage</a>
    | <a href="#con-criticalunknownextension">CriticalUnknownExtension</a>
    | <a href="#con-revoked">Revoked</a>
    | <a href="#con-ocspinvalid">OcspInvalid</a>
    | <a href="#con-policyviolation">PolicyViolation</a>
    | <a href="#con-securitylimitexceeded">SecurityLimitExceeded</a>
    | <a href="#con-wrongpassword">WrongPassword</a>
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-pkierror">PkiError</a> of {<a href="#fld-pkierror.kind">kind</a> : error_kind, <a href="#fld-pkierror.code">code</a> : string, <a href="#fld-pkierror.message">message</a> : string}
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxcertbytes">maxCertBytes</a> : int,
    <a href="#fld-limits.maxcrlbytes">maxCrlBytes</a> : int,
    <a href="#fld-limits.maxcrlentries">maxCrlEntries</a> : int,
    <a href="#fld-limits.maxextensions">maxExtensions</a> : int,
    <a href="#fld-limits.maxchaindepth">maxChainDepth</a> : int,
    <a href="#fld-limits.maxpathbuilds">maxPathBuilds</a> : int,
    <a href="#fld-limits.maxrsabits">maxRsaBits</a> : int,
    <a href="#fld-limits.maxnameconstraintchecks">maxNameConstraintChecks</a> : int,
    <a href="#fld-limits.maxpbkdf2iterations">maxPbkdf2Iterations</a> : int,
    <a href="#fld-limits.maxscryptn">maxScryptN</a> : int,
    <a href="#fld-limits.maxargon2memorykib">maxArgon2MemoryKiB</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-asn1configfor">asn1ConfigFor</a> : parse_policy * limits -&gt; Asn1Config.config
  val <a href="#val-errorkindtostring">errorKindToString</a> : error_kind -&gt; string
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.kind">kind</a> : error_kind, <a href="#fld-formaterror.code">code</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
  val <a href="#val-nowinstant">nowInstant</a> : unit -&gt; DateTime.instant
end
</pre>

### <a name="type-parse_policy"></a>`parse_policy`

```sml
datatype parse_policy =
    StrictDer
  | WebPkiCompat
```

ASN.1 DER parsing strictness mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strictder"></a>`StrictDer` |  | Strict ITU-T X.690 DER (default for signing, issuance, and PKITS). |
| <a name="con-webpkicompat"></a>`WebPkiCompat` |  | Strict cryptography &amp; extensions with tolerance for legacy root CA quirks. |

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    MalformedDer
  | MalformedPem
  | UnsupportedAlgorithm
  | WeakAlgorithm
  | KeyMismatch
  | BadSignature
  | Expired
  | NotYetValid
  | UntrustedRoot
  | PathTooLong
  | NameConstraintViolation
  | HostnameMismatch
  | InvalidKeyUsage
  | InvalidExtKeyUsage
  | CriticalUnknownExtension
  | Revoked
  | OcspInvalid
  | PolicyViolation
  | SecurityLimitExceeded
  | WrongPassword
  | IoError
```

Structured PKI error category.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-malformedder"></a>`MalformedDer` |  |  |
| <a name="con-malformedpem"></a>`MalformedPem` |  |  |
| <a name="con-unsupportedalgorithm"></a>`UnsupportedAlgorithm` |  |  |
| <a name="con-weakalgorithm"></a>`WeakAlgorithm` |  |  |
| <a name="con-keymismatch"></a>`KeyMismatch` |  |  |
| <a name="con-badsignature"></a>`BadSignature` |  |  |
| <a name="con-expired"></a>`Expired` |  |  |
| <a name="con-notyetvalid"></a>`NotYetValid` |  |  |
| <a name="con-untrustedroot"></a>`UntrustedRoot` |  |  |
| <a name="con-pathtoolong"></a>`PathTooLong` |  |  |
| <a name="con-nameconstraintviolation"></a>`NameConstraintViolation` |  |  |
| <a name="con-hostnamemismatch"></a>`HostnameMismatch` |  |  |
| <a name="con-invalidkeyusage"></a>`InvalidKeyUsage` |  |  |
| <a name="con-invalidextkeyusage"></a>`InvalidExtKeyUsage` |  |  |
| <a name="con-criticalunknownextension"></a>`CriticalUnknownExtension` |  |  |
| <a name="con-revoked"></a>`Revoked` |  |  |
| <a name="con-ocspinvalid"></a>`OcspInvalid` |  |  |
| <a name="con-policyviolation"></a>`PolicyViolation` |  |  |
| <a name="con-securitylimitexceeded"></a>`SecurityLimitExceeded` |  |  |
| <a name="con-wrongpassword"></a>`WrongPassword` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-pkierror"></a>`PkiError`

```sml
exception PkiError of {kind : error_kind, code : string, message : string}
```

Raised on malformed DER/PEM, unsupported algorithms, password failures, or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pkierror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-pkierror.code"></a>`code` | `string` |  |
| <a name="fld-pkierror.message"></a>`message` | `string` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxCertBytes : int,
  maxCrlBytes : int,
  maxCrlEntries : int,
  maxExtensions : int,
  maxChainDepth : int,
  maxPathBuilds : int,
  maxRsaBits : int,
  maxNameConstraintChecks : int,
  maxPbkdf2Iterations : int,
  maxScryptN : int,
  maxArgon2MemoryKiB : int
}
```

Adversarial DoS bounds enforced across parsing, path building, and key derivation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxcertbytes"></a>`maxCertBytes` | `int` |  |
| <a name="fld-limits.maxcrlbytes"></a>`maxCrlBytes` | `int` |  |
| <a name="fld-limits.maxcrlentries"></a>`maxCrlEntries` | `int` |  |
| <a name="fld-limits.maxextensions"></a>`maxExtensions` | `int` |  |
| <a name="fld-limits.maxchaindepth"></a>`maxChainDepth` | `int` |  |
| <a name="fld-limits.maxpathbuilds"></a>`maxPathBuilds` | `int` |  |
| <a name="fld-limits.maxrsabits"></a>`maxRsaBits` | `int` |  |
| <a name="fld-limits.maxnameconstraintchecks"></a>`maxNameConstraintChecks` | `int` |  |
| <a name="fld-limits.maxpbkdf2iterations"></a>`maxPbkdf2Iterations` | `int` |  |
| <a name="fld-limits.maxscryptn"></a>`maxScryptN` | `int` |  |
| <a name="fld-limits.maxargon2memorykib"></a>`maxArgon2MemoryKiB` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default safe PKI DoS bounds.

**Example** `#maxChainDepth PkiConfig.defaultLimits = 10`

### <a name="val-asn1configfor"></a>`asn1ConfigFor`

```sml
val asn1ConfigFor : parse_policy * limits -> Asn1Config.config
```

`asn1ConfigFor (policy, lim)` derives the [`Asn1Config.config`](../../asn1/sig/ASN1_CONFIG.md#type-config) corresponding to `policy` and `lim`.

### <a name="val-errorkindtostring"></a>`errorKindToString`

```sml
val errorKindToString : error_kind -> string
```

`errorKindToString k` returns a concise diagnostic name for `k`.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {kind : error_kind, code : string, message : string} -> string
```

`formatError e` formats a [`PkiError`](#exn-pkierror) payload as a human-readable string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-formaterror.code"></a>`code` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

### <a name="val-nowinstant"></a>`nowInstant`

```sml
val nowInstant : unit -> DateTime.instant
```

`nowInstant ()` converts `Time.now ()` into a `lib/calendar` [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

---

<sub>Generated by runedoc from lib/pki/pki\_config\_sig.sml; do not edit.</sub>
