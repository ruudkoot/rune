# signature TLS_ERROR

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_error\_sig.sml](../../../../lib/tls/tls_error_sig.sml) |

## Synopsis

```sml
signature TLS_ERROR
structure TlsError :> TLS_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsError`](../str/TlsError.md) | TlsError: TLS alert descriptions, structured errors, and PKI-to-alert mappings (docs/plans/lib/tls.md, M2). | [lib/tls/tls\_error.sml](../../../../lib/tls/tls_error.sml) |

TLS alert descriptions (RFC 8446 section 6 &amp; IANA TLS Alert Registry),
structured TLS/PKI error reporting, and PKI-to-alert mappings.

## Interface

<pre>
signature TLS_ERROR =
sig
  datatype <a href="#type-alert_level">alert_level</a> = <a href="#con-warning">Warning</a> | <a href="#con-fatal">Fatal</a>
  datatype <a href="#type-alert_description">alert_description</a> =
      <a href="#con-closenotify">CloseNotify</a>
    | <a href="#con-unexpectedmessage">UnexpectedMessage</a>
    | <a href="#con-badrecordmac">BadRecordMac</a>
    | <a href="#con-recordoverflow">RecordOverflow</a>
    | <a href="#con-handshakefailure">HandshakeFailure</a>
    | <a href="#con-badcertificate">BadCertificate</a>
    | <a href="#con-unsupportedcertificate">UnsupportedCertificate</a>
    | <a href="#con-certificaterevoked">CertificateRevoked</a>
    | <a href="#con-certificateexpired">CertificateExpired</a>
    | <a href="#con-certificateunknown">CertificateUnknown</a>
    | <a href="#con-illegalparameter">IllegalParameter</a>
    | <a href="#con-unknownca">UnknownCa</a>
    | <a href="#con-accessdenied">AccessDenied</a>
    | <a href="#con-decodeerror">DecodeError</a>
    | <a href="#con-decrypterror">DecryptError</a>
    | <a href="#con-protocolversion">ProtocolVersion</a>
    | <a href="#con-insufficientsecurity">InsufficientSecurity</a>
    | <a href="#con-internalerror">InternalError</a>
    | <a href="#con-inappropriatefallback">InappropriateFallback</a>
    | <a href="#con-usercanceled">UserCanceled</a>
    | <a href="#con-norenegotiation">NoRenegotiation</a>
    | <a href="#con-missingextension">MissingExtension</a>
    | <a href="#con-unsupportedextension">UnsupportedExtension</a>
    | <a href="#con-unrecognizedname">UnrecognizedName</a>
    | <a href="#con-badcertificatestatusresponse">BadCertificateStatusResponse</a>
    | <a href="#con-unknownpskidentity">UnknownPskIdentity</a>
    | <a href="#con-certificaterequired">CertificateRequired</a>
    | <a href="#con-noapplicationprotocol">NoApplicationProtocol</a>
    | <a href="#con-unknownalert">UnknownAlert</a> of Word8.word
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-localalert">LocalAlert</a> of alert_description
    | <a href="#con-remotealert">RemoteAlert</a> of alert_description
    | <a href="#con-certificateerror">CertificateError</a> of PkiVerify.verify_result
    | <a href="#con-handshakefailed">HandshakeFailed</a> of string
    | <a href="#con-protocolerror">ProtocolError</a> of string
    | <a href="#con-invalidconfig">InvalidConfig</a> of string
    | <a href="#con-limitexceeded">LimitExceeded</a> of string
    | <a href="#con-unexpectedeof">UnexpectedEof</a>
    | <a href="#con-closed">Closed</a>
    | <a href="#con-unsupported">Unsupported</a> of string
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.kind">kind</a> : error_kind,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string
  }
  exception <a href="#exn-error">Error</a> of error
  val <a href="#val-alerttobyte">alertToByte</a> : alert_description -&gt; Word8.word
  val <a href="#val-alertfrombyte">alertFromByte</a> : Word8.word -&gt; alert_description
  val <a href="#val-alerttostring">alertToString</a> : alert_description -&gt; string
  val <a href="#val-pkierrortoalert">pkiErrorToAlert</a> : PkiConfig.error_kind -&gt; alert_description
  val <a href="#val-kindtostring">kindToString</a> : error_kind -&gt; string
  val <a href="#val-tostring">toString</a> : error -&gt; string
  val <a href="#val-topretty">toPretty</a> : error -&gt; unit Pretty.doc
  val <a href="#val-raiseerror">raiseError</a> : error_kind * string * string -&gt; 'a
end
</pre>

### <a name="type-alert_level"></a>`alert_level`

```sml
datatype alert_level = Warning | Fatal
```

TLS alert severity level on the wire (`1` \= warning, `2` \= fatal).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-warning"></a>`Warning` |  |  |
| <a name="con-fatal"></a>`Fatal` |  |  |

### <a name="type-alert_description"></a>`alert_description`

```sml
datatype alert_description =
    CloseNotify
  | UnexpectedMessage
  | BadRecordMac
  | RecordOverflow
  | HandshakeFailure
  | BadCertificate
  | UnsupportedCertificate
  | CertificateRevoked
  | CertificateExpired
  | CertificateUnknown
  | IllegalParameter
  | UnknownCa
  | AccessDenied
  | DecodeError
  | DecryptError
  | ProtocolVersion
  | InsufficientSecurity
  | InternalError
  | InappropriateFallback
  | UserCanceled
  | NoRenegotiation
  | MissingExtension
  | UnsupportedExtension
  | UnrecognizedName
  | BadCertificateStatusResponse
  | UnknownPskIdentity
  | CertificateRequired
  | NoApplicationProtocol
  | UnknownAlert of Word8.word
```

IANA TLS alert descriptions for TLS 1.3 and TLS 1.2.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-closenotify"></a>`CloseNotify` |  |  |
| <a name="con-unexpectedmessage"></a>`UnexpectedMessage` |  |  |
| <a name="con-badrecordmac"></a>`BadRecordMac` |  |  |
| <a name="con-recordoverflow"></a>`RecordOverflow` |  |  |
| <a name="con-handshakefailure"></a>`HandshakeFailure` |  |  |
| <a name="con-badcertificate"></a>`BadCertificate` |  |  |
| <a name="con-unsupportedcertificate"></a>`UnsupportedCertificate` |  |  |
| <a name="con-certificaterevoked"></a>`CertificateRevoked` |  |  |
| <a name="con-certificateexpired"></a>`CertificateExpired` |  |  |
| <a name="con-certificateunknown"></a>`CertificateUnknown` |  |  |
| <a name="con-illegalparameter"></a>`IllegalParameter` |  |  |
| <a name="con-unknownca"></a>`UnknownCa` |  |  |
| <a name="con-accessdenied"></a>`AccessDenied` |  |  |
| <a name="con-decodeerror"></a>`DecodeError` |  |  |
| <a name="con-decrypterror"></a>`DecryptError` |  |  |
| <a name="con-protocolversion"></a>`ProtocolVersion` |  |  |
| <a name="con-insufficientsecurity"></a>`InsufficientSecurity` |  |  |
| <a name="con-internalerror"></a>`InternalError` |  |  |
| <a name="con-inappropriatefallback"></a>`InappropriateFallback` |  |  |
| <a name="con-usercanceled"></a>`UserCanceled` |  |  |
| <a name="con-norenegotiation"></a>`NoRenegotiation` |  |  |
| <a name="con-missingextension"></a>`MissingExtension` |  |  |
| <a name="con-unsupportedextension"></a>`UnsupportedExtension` |  |  |
| <a name="con-unrecognizedname"></a>`UnrecognizedName` |  |  |
| <a name="con-badcertificatestatusresponse"></a>`BadCertificateStatusResponse` |  |  |
| <a name="con-unknownpskidentity"></a>`UnknownPskIdentity` |  |  |
| <a name="con-certificaterequired"></a>`CertificateRequired` |  |  |
| <a name="con-noapplicationprotocol"></a>`NoApplicationProtocol` |  |  |
| <a name="con-unknownalert"></a>`UnknownAlert` | `Word8.word` |  |

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    LocalAlert of alert_description
  | RemoteAlert of alert_description
  | CertificateError of PkiVerify.verify_result
  | HandshakeFailed of string
  | ProtocolError of string
  | InvalidConfig of string
  | LimitExceeded of string
  | UnexpectedEof
  | Closed
  | Unsupported of string
```

Structured category of a TLS protocol, alert, verification, or configuration failure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-localalert"></a>`LocalAlert` | `alert_description` |  |
| <a name="con-remotealert"></a>`RemoteAlert` | `alert_description` |  |
| <a name="con-certificateerror"></a>`CertificateError` | `PkiVerify.verify_result` |  |
| <a name="con-handshakefailed"></a>`HandshakeFailed` | `string` |  |
| <a name="con-protocolerror"></a>`ProtocolError` | `string` |  |
| <a name="con-invalidconfig"></a>`InvalidConfig` | `string` |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` | `string` |  |
| <a name="con-unexpectedeof"></a>`UnexpectedEof` |  |  |
| <a name="con-closed"></a>`Closed` |  |  |
| <a name="con-unsupported"></a>`Unsupported` | `string` |  |

### <a name="type-error"></a>`error`

```sml
type error = {
  kind : error_kind,
  code : string,
  message : string
}
```

Full TLS failure diagnostic payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of error
```

Raised on TLS protocol errors, fatal alerts, certificate verification failures, or limit breaches.

### <a name="val-alerttobyte"></a>`alertToByte`

```sml
val alertToByte : alert_description -> Word8.word
```

`alertToByte d` encodes `d` to its single-byte IANA wire code.

**Example** `TlsError.alertToByte TlsError.CloseNotify = 0w0 andalso TlsError.alertToByte TlsError.NoApplicationProtocol = 0w120`

### <a name="val-alertfrombyte"></a>`alertFromByte`

```sml
val alertFromByte : Word8.word -> alert_description
```

`alertFromByte b` decodes a wire alert byte into [`alert_description`](#type-alert_description).

**Example** `TlsError.alertFromByte 0w20 = TlsError.BadRecordMac`

### <a name="val-alerttostring"></a>`alertToString`

```sml
val alertToString : alert_description -> string
```

`alertToString d` returns a concise human-readable name for `d`.

**Example** `TlsError.alertToString TlsError.UnknownCa = "unknown_ca"`

### <a name="val-pkierrortoalert"></a>`pkiErrorToAlert`

```sml
val pkiErrorToAlert : PkiConfig.error_kind -> alert_description
```

`pkiErrorToAlert k` maps a `lib/pki` verification failure kind to its RFC 8446 section 6.2 TLS alert.

**Example** `TlsError.pkiErrorToAlert PkiConfig.Expired = TlsError.CertificateExpired`

### <a name="val-kindtostring"></a>`kindToString`

```sml
val kindToString : error_kind -> string
```

`kindToString k` returns a concise human-readable label for `k`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : error -> string
```

`toString e` formats `e` as a single human-readable diagnostic string.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : error -> unit Pretty.doc
```

`toPretty e` formats `e` as a `lib/pretty` document.

### <a name="val-raiseerror"></a>`raiseError`

```sml
val raiseError : error_kind * string * string -> 'a
```

`raiseError (kind, code, message)` raises `Error {kind, code, message}`.

## See also

[`TLS_TYPES`](../sig/TLS_TYPES.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), [`TLS`](../sig/TLS.md)

---

<sub>Generated by runedoc from lib/tls/tls\_error\_sig.sml; do not edit.</sub>
