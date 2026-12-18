# signature TLS_WIRE

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_WIRE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 125 of 125 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_wire\_sig.sml](../../../../lib/tls/tls_wire_sig.sml) |

## Synopsis

```sml
signature TLS_WIRE
structure TlsWire :> TLS_WIRE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsWire`](../str/TlsWire.md) | TlsWire: Strict binary wire codecs for TLS 1.3 (RFC 8446) and TLS 1.2 (RFC 5246) handshake messages and extensions (docs/plans/lib/tls.md, M3). | [lib/tls/tls\_wire.sml](../../../../lib/tls/tls_wire.sml) |

Strict binary wire codecs for TLS 1.3 (RFC 8446) and TLS 1.2 (RFC 5246)
records, handshake messages, and all 21 supported extensions.

## Contents

[Well-Known Wire Constants &amp; Extension Codes](#well-known-wire-constants--extension-codes) &middot;
[Content Types, Alerts &amp; Handshake Framing](#content-types-alerts--handshake-framing) &middot;
[Extension Codecs](#extension-codecs) &middot;
[Handshake Message Codecs](#handshake-message-codecs)

## Interface

<pre>
signature TLS_WIRE =
sig
  datatype <a href="#type-content_type">content_type</a> =
      <a href="#con-ctchangecipherspec">CtChangeCipherSpec</a>
    | <a href="#con-ctalert">CtAlert</a>
    | <a href="#con-cthandshake">CtHandshake</a>
    | <a href="#con-ctapplicationdata">CtApplicationData</a>
  type <a href="#type-raw_ext">raw_ext</a> = {
    <a href="#fld-raw_ext.exttype">extType</a> : Word16.word,
    <a href="#fld-raw_ext.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-key_share_entry">key_share_entry</a> = {
    <a href="#fld-key_share_entry.group">group</a> : Word16.word,
    <a href="#fld-key_share_entry.keyexchange">keyExchange</a> : Word8Vector.vector
  }
  type <a href="#type-psk_identity">psk_identity</a> = {
    <a href="#fld-psk_identity.identity">identity</a> : Word8Vector.vector,
    <a href="#fld-psk_identity.obfuscatedticketage">obfuscatedTicketAge</a> : Word32.word
  }
  type <a href="#type-client_hello">client_hello</a> = {
    <a href="#fld-client_hello.legacyversion">legacyVersion</a> : Word16.word,
    <a href="#fld-client_hello.random">random</a> : Word8Vector.vector,
    <a href="#fld-client_hello.legacysessionid">legacySessionId</a> : Word8Vector.vector,
    <a href="#fld-client_hello.ciphersuites">cipherSuites</a> : Word16.word list,
    <a href="#fld-client_hello.compressionmethods">compressionMethods</a> : Word8.word list,
    <a href="#fld-client_hello.extensions">extensions</a> : raw_ext list,
    <a href="#fld-client_hello.pskbindersbytes">pskBindersBytes</a> : int option
  }
  type <a href="#type-server_hello">server_hello</a> = {
    <a href="#fld-server_hello.legacyversion">legacyVersion</a> : Word16.word,
    <a href="#fld-server_hello.random">random</a> : Word8Vector.vector,
    <a href="#fld-server_hello.legacysessionidecho">legacySessionIdEcho</a> : Word8Vector.vector,
    <a href="#fld-server_hello.ciphersuite">cipherSuite</a> : Word16.word,
    <a href="#fld-server_hello.compressionmethod">compressionMethod</a> : Word8.word,
    <a href="#fld-server_hello.extensions">extensions</a> : raw_ext list
  }
  type <a href="#type-cert_entry13">cert_entry13</a> = {
    <a href="#fld-cert_entry13.certder">certDer</a> : Word8Vector.vector,
    <a href="#fld-cert_entry13.extensions">extensions</a> : raw_ext list
  }
  type <a href="#type-new_session_ticket13">new_session_ticket13</a> = {
    <a href="#fld-new_session_ticket13.lifetimesecs">lifetimeSecs</a> : Word32.word,
    <a href="#fld-new_session_ticket13.ageadd">ageAdd</a> : Word32.word,
    <a href="#fld-new_session_ticket13.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-new_session_ticket13.ticket">ticket</a> : Word8Vector.vector,
    <a href="#fld-new_session_ticket13.extensions">extensions</a> : raw_ext list
  }
  type <a href="#type-new_session_ticket12">new_session_ticket12</a> = {
    <a href="#fld-new_session_ticket12.lifetimehint">lifetimeHint</a> : Word32.word,
    <a href="#fld-new_session_ticket12.ticket">ticket</a> : Word8Vector.vector
  }
  type <a href="#type-server_key_exchange_ecdhe">server_key_exchange_ecdhe</a> = {
    <a href="#fld-server_key_exchange_ecdhe.namedcurve">namedCurve</a> : Word16.word,
    <a href="#fld-server_key_exchange_ecdhe.publicpoint">publicPoint</a> : Word8Vector.vector,
    <a href="#fld-server_key_exchange_ecdhe.paramsbytes">paramsBytes</a> : Word8Vector.vector,
    <a href="#fld-server_key_exchange_ecdhe.sigscheme">sigScheme</a> : Word16.word,
    <a href="#fld-server_key_exchange_ecdhe.sigbytes">sigBytes</a> : Word8Vector.vector
  }
  type <a href="#type-cert_request12">cert_request12</a> = {
    <a href="#fld-cert_request12.certtypes">certTypes</a> : Word8.word list,
    <a href="#fld-cert_request12.sigschemes">sigSchemes</a> : Word16.word list,
    <a href="#fld-cert_request12.authorities">authorities</a> : Word8Vector.vector list
  }
  type <a href="#type-cert_request13">cert_request13</a> = {
    <a href="#fld-cert_request13.context">context</a> : Word8Vector.vector,
    <a href="#fld-cert_request13.extensions">extensions</a> : raw_ext list
  }
  val <a href="#val-hrrmagic">hrrMagic</a> : Word8Vector.vector
  val <a href="#val-downgrade12sentinel">downgrade12Sentinel</a> : Word8Vector.vector
  val <a href="#val-downgrade11sentinel">downgrade11Sentinel</a> : Word8Vector.vector
  val <a href="#val-emptyreneginfoscsv">emptyRenegInfoScsv</a> : Word16.word
  val <a href="#val-fallbackscsv">fallbackScsv</a> : Word16.word
  val <a href="#val-extservername">extServerName</a> : Word16.word
  val <a href="#val-extstatusrequest">extStatusRequest</a> : Word16.word
  val <a href="#val-extsupportedgroups">extSupportedGroups</a> : Word16.word
  val <a href="#val-extecpointformats">extEcPointFormats</a> : Word16.word
  val <a href="#val-extsignaturealgorithms">extSignatureAlgorithms</a> : Word16.word
  val <a href="#val-extalpn">extAlpn</a> : Word16.word
  val <a href="#val-extsct">extSct</a> : Word16.word
  val <a href="#val-extextendedmastersecret">extExtendedMasterSecret</a> : Word16.word
  val <a href="#val-extrecordsizelimit">extRecordSizeLimit</a> : Word16.word
  val <a href="#val-extsessionticket">extSessionTicket</a> : Word16.word
  val <a href="#val-extpresharedkey">extPreSharedKey</a> : Word16.word
  val <a href="#val-extearlydata">extEarlyData</a> : Word16.word
  val <a href="#val-extsupportedversions">extSupportedVersions</a> : Word16.word
  val <a href="#val-extcookie">extCookie</a> : Word16.word
  val <a href="#val-extpskkeyexchangemodes">extPskKeyExchangeModes</a> : Word16.word
  val <a href="#val-extcertificateauthorities">extCertificateAuthorities</a> : Word16.word
  val <a href="#val-extposthandshakeauth">extPostHandshakeAuth</a> : Word16.word
  val <a href="#val-extsignaturealgorithmscert">extSignatureAlgorithmsCert</a> : Word16.word
  val <a href="#val-extkeyshare">extKeyShare</a> : Word16.word
  val <a href="#val-extquictransportparams">extQuicTransportParams</a> : Word16.word
  val <a href="#val-extrenegotiationinfo">extRenegotiationInfo</a> : Word16.word
  val <a href="#val-hsclienthello">hsClientHello</a> : Word8.word
  val <a href="#val-hsserverhello">hsServerHello</a> : Word8.word
  val <a href="#val-hsnewsessionticket">hsNewSessionTicket</a> : Word8.word
  val <a href="#val-hsendofearlydata">hsEndOfEarlyData</a> : Word8.word
  val <a href="#val-hsencryptedextensions">hsEncryptedExtensions</a> : Word8.word
  val <a href="#val-hscertificate">hsCertificate</a> : Word8.word
  val <a href="#val-hsserverkeyexchange">hsServerKeyExchange</a> : Word8.word
  val <a href="#val-hscertificaterequest">hsCertificateRequest</a> : Word8.word
  val <a href="#val-hsserverhellodone">hsServerHelloDone</a> : Word8.word
  val <a href="#val-hscertificateverify">hsCertificateVerify</a> : Word8.word
  val <a href="#val-hsclientkeyexchange">hsClientKeyExchange</a> : Word8.word
  val <a href="#val-hsfinished">hsFinished</a> : Word8.word
  val <a href="#val-hscertificatestatus">hsCertificateStatus</a> : Word8.word
  val <a href="#val-hskeyupdate">hsKeyUpdate</a> : Word8.word
  val <a href="#val-contenttypetobyte">contentTypeToByte</a> : content_type -&gt; Word8.word
  val <a href="#val-contenttypefrombyte">contentTypeFromByte</a> : Word8.word -&gt; content_type option
  val <a href="#val-encodealert">encodeAlert</a> : TlsError.alert_level * TlsError.alert_description -&gt; Word8Vector.vector
  val <a href="#val-decodealert">decodeAlert</a> : Word8Vector.vector -&gt; (TlsError.alert_level * TlsError.alert_description) option
  val <a href="#val-framehandshake">frameHandshake</a> : Word8.word * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-findext">findExt</a> : raw_ext list * Word16.word -&gt; Word8Vector.vector option
  val <a href="#val-checknoduplicateexts">checkNoDuplicateExts</a> : raw_ext list -&gt; unit
  val <a href="#val-encodesniclient">encodeSniClient</a> : string -&gt; Word8Vector.vector
  val <a href="#val-decodesniclient">decodeSniClient</a> : Word8Vector.vector -&gt; string option
  val <a href="#val-encodesupportedversionsclient">encodeSupportedVersionsClient</a> : Word16.word list -&gt; Word8Vector.vector
  val <a href="#val-decodesupportedversionsclient">decodeSupportedVersionsClient</a> : Word8Vector.vector -&gt; Word16.word list
  val <a href="#val-encodesupportedversionsserver">encodeSupportedVersionsServer</a> : Word16.word -&gt; Word8Vector.vector
  val <a href="#val-decodesupportedversionsserver">decodeSupportedVersionsServer</a> : Word8Vector.vector -&gt; Word16.word
  val <a href="#val-encodeu16list">encodeU16List</a> : Word16.word list -&gt; Word8Vector.vector
  val <a href="#val-decodeu16list">decodeU16List</a> : Word8Vector.vector -&gt; Word16.word list
  val <a href="#val-encodealpn">encodeAlpn</a> : string list -&gt; Word8Vector.vector
  val <a href="#val-decodealpn">decodeAlpn</a> : Word8Vector.vector -&gt; string list
  val <a href="#val-encodekeyshareclient">encodeKeyShareClient</a> : key_share_entry list -&gt; Word8Vector.vector
  val <a href="#val-decodekeyshareclient">decodeKeyShareClient</a> : Word8Vector.vector -&gt; key_share_entry list
  val <a href="#val-encodekeyshareserver">encodeKeyShareServer</a> : key_share_entry -&gt; Word8Vector.vector
  val <a href="#val-decodekeyshareserver">decodeKeyShareServer</a> : Word8Vector.vector -&gt; key_share_entry
  val <a href="#val-encodekeysharehrr">encodeKeyShareHrr</a> : Word16.word -&gt; Word8Vector.vector
  val <a href="#val-decodekeysharehrr">decodeKeyShareHrr</a> : Word8Vector.vector -&gt; Word16.word
  val <a href="#val-encodepskmodes">encodePskModes</a> : Word8.word list -&gt; Word8Vector.vector
  val <a href="#val-decodepskmodes">decodePskModes</a> : Word8Vector.vector -&gt; Word8.word list
  val <a href="#val-encodepskclient">encodePskClient</a> : {<a href="#fld-encodepskclient.identities">identities</a> : psk_identity list, <a href="#fld-encodepskclient.binders">binders</a> : Word8Vector.vector list} -&gt; Word8Vector.vector
  val <a href="#val-decodepskclient">decodePskClient</a> : Word8Vector.vector -&gt; {<a href="#fld-decodepskclient.identities">identities</a> : psk_identity list, <a href="#fld-decodepskclient.binders">binders</a> : Word8Vector.vector list, <a href="#fld-decodepskclient.binderstotalbytes">bindersTotalBytes</a> : int}
  val <a href="#val-encodepskserver">encodePskServer</a> : int -&gt; Word8Vector.vector
  val <a href="#val-decodepskserver">decodePskServer</a> : Word8Vector.vector -&gt; int
  val <a href="#val-encodestatusrequestclient">encodeStatusRequestClient</a> : unit -&gt; Word8Vector.vector
  val <a href="#val-encodestatusrequestocsp">encodeStatusRequestOcsp</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodestatusrequestocsp">decodeStatusRequestOcsp</a> : Word8Vector.vector -&gt; Word8Vector.vector option
  val <a href="#val-encodecookie">encodeCookie</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodecookie">decodeCookie</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encoderecordsizelimit">encodeRecordSizeLimit</a> : int -&gt; Word8Vector.vector
  val <a href="#val-decoderecordsizelimit">decodeRecordSizeLimit</a> : Word8Vector.vector -&gt; int
  val <a href="#val-encodecertauthorities">encodeCertAuthorities</a> : Word8Vector.vector list -&gt; Word8Vector.vector
  val <a href="#val-decodecertauthorities">decodeCertAuthorities</a> : Word8Vector.vector -&gt; Word8Vector.vector list
  val <a href="#val-encodeearlydatanst">encodeEarlyDataNst</a> : int -&gt; Word8Vector.vector
  val <a href="#val-decodeearlydatanst">decodeEarlyDataNst</a> : Word8Vector.vector -&gt; int
  val <a href="#val-encodereneginfo">encodeRenegInfo</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodereneginfo">decodeRenegInfo</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodeecpointformats">encodeEcPointFormats</a> : unit -&gt; Word8Vector.vector
  val <a href="#val-encodeclienthello">encodeClientHello</a> : client_hello -&gt; Word8Vector.vector
  val <a href="#val-encodeclienthellowithpsk">encodeClientHelloWithPsk</a> : {
    <a href="#fld-encodeclienthellowithpsk.base">base</a> : client_hello,
    <a href="#fld-encodeclienthellowithpsk.identities">identities</a> : psk_identity list,
    <a href="#fld-encodeclienthellowithpsk.binderlens">binderLens</a> : int list,
    <a href="#fld-encodeclienthellowithpsk.computebinders">computeBinders</a> : Word8Vector.vector -&gt; Word8Vector.vector list
  } -&gt; Word8Vector.vector
  val <a href="#val-decodeclienthello">decodeClientHello</a> : Word8Vector.vector -&gt; client_hello
  val <a href="#val-encodeserverhello">encodeServerHello</a> : server_hello -&gt; Word8Vector.vector
  val <a href="#val-decodeserverhello">decodeServerHello</a> : Word8Vector.vector -&gt; server_hello
  val <a href="#val-encodeencryptedextensions">encodeEncryptedExtensions</a> : raw_ext list -&gt; Word8Vector.vector
  val <a href="#val-decodeencryptedextensions">decodeEncryptedExtensions</a> : Word8Vector.vector -&gt; raw_ext list
  val <a href="#val-encodecertificate13">encodeCertificate13</a> : {<a href="#fld-encodecertificate13.context">context</a> : Word8Vector.vector, <a href="#fld-encodecertificate13.entries">entries</a> : cert_entry13 list} -&gt; Word8Vector.vector
  val <a href="#val-decodecertificate13">decodeCertificate13</a> : {<a href="#fld-decodecertificate13.maxchainbytes">maxChainBytes</a> : int, <a href="#fld-decodecertificate13.maxchainlen">maxChainLen</a> : int} -&gt; Word8Vector.vector -&gt; {context : Word8Vector.vector, entries : cert_entry13 list}
  val <a href="#val-encodecertificate12">encodeCertificate12</a> : Word8Vector.vector list -&gt; Word8Vector.vector
  val <a href="#val-decodecertificate12">decodeCertificate12</a> : {<a href="#fld-decodecertificate12.maxchainbytes">maxChainBytes</a> : int, <a href="#fld-decodecertificate12.maxchainlen">maxChainLen</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector list
  val <a href="#val-encodecertificateverify">encodeCertificateVerify</a> : {<a href="#fld-encodecertificateverify.sigscheme">sigScheme</a> : Word16.word, <a href="#fld-encodecertificateverify.sigbytes">sigBytes</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-decodecertificateverify">decodeCertificateVerify</a> : Word8Vector.vector -&gt; {<a href="#fld-decodecertificateverify.sigscheme">sigScheme</a> : Word16.word, <a href="#fld-decodecertificateverify.sigbytes">sigBytes</a> : Word8Vector.vector}
  val <a href="#val-encodecertificaterequest13">encodeCertificateRequest13</a> : cert_request13 -&gt; Word8Vector.vector
  val <a href="#val-decodecertificaterequest13">decodeCertificateRequest13</a> : Word8Vector.vector -&gt; cert_request13
  val <a href="#val-encodecertificaterequest12">encodeCertificateRequest12</a> : cert_request12 -&gt; Word8Vector.vector
  val <a href="#val-decodecertificaterequest12">decodeCertificateRequest12</a> : Word8Vector.vector -&gt; cert_request12
  val <a href="#val-encodeserverkeyexchangeecdhe">encodeServerKeyExchangeEcdhe</a> : {<a href="#fld-encodeserverkeyexchangeecdhe.namedcurve">namedCurve</a> : Word16.word, <a href="#fld-encodeserverkeyexchangeecdhe.publicpoint">publicPoint</a> : Word8Vector.vector, <a href="#fld-encodeserverkeyexchangeecdhe.sigscheme">sigScheme</a> : Word16.word, <a href="#fld-encodeserverkeyexchangeecdhe.sigbytes">sigBytes</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-decodeserverkeyexchangeecdhe">decodeServerKeyExchangeEcdhe</a> : Word8Vector.vector -&gt; server_key_exchange_ecdhe
  val <a href="#val-encodeclientkeyexchangeecdhe">encodeClientKeyExchangeEcdhe</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodeclientkeyexchangeecdhe">decodeClientKeyExchangeEcdhe</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodecertificatestatus12">encodeCertificateStatus12</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodecertificatestatus12">decodeCertificateStatus12</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodenewsessionticket13">encodeNewSessionTicket13</a> : new_session_ticket13 -&gt; Word8Vector.vector
  val <a href="#val-decodenewsessionticket13">decodeNewSessionTicket13</a> : Word8Vector.vector -&gt; new_session_ticket13
  val <a href="#val-encodenewsessionticket12">encodeNewSessionTicket12</a> : new_session_ticket12 -&gt; Word8Vector.vector
  val <a href="#val-decodenewsessionticket12">decodeNewSessionTicket12</a> : Word8Vector.vector -&gt; new_session_ticket12
  val <a href="#val-encodefinished">encodeFinished</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodekeyupdate">encodeKeyUpdate</a> : bool -&gt; Word8Vector.vector
  val <a href="#val-decodekeyupdate">decodeKeyUpdate</a> : Word8Vector.vector -&gt; bool
end
</pre>

### <a name="type-content_type"></a>`content_type`

```sml
datatype content_type =
    CtChangeCipherSpec
  | CtAlert
  | CtHandshake
  | CtApplicationData
```

TLS record content type byte (`20..23`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ctchangecipherspec"></a>`CtChangeCipherSpec` |  |  |
| <a name="con-ctalert"></a>`CtAlert` |  |  |
| <a name="con-cthandshake"></a>`CtHandshake` |  |  |
| <a name="con-ctapplicationdata"></a>`CtApplicationData` |  |  |

### <a name="type-raw_ext"></a>`raw_ext`

```sml
type raw_ext = {
  extType : Word16.word,
  data : Word8Vector.vector
}
```

Raw `(typeCode, payload)` TLS extension entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_ext.exttype"></a>`extType` | `Word16.word` |  |
| <a name="fld-raw_ext.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-key_share_entry"></a>`key_share_entry`

```sml
type key_share_entry = {
  group : Word16.word,
  keyExchange : Word8Vector.vector
}
```

Single `KeyShareEntry` (`group`, `keyExchange`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-key_share_entry.group"></a>`group` | `Word16.word` |  |
| <a name="fld-key_share_entry.keyexchange"></a>`keyExchange` | `Word8Vector.vector` |  |

### <a name="type-psk_identity"></a>`psk_identity`

```sml
type psk_identity = {
  identity : Word8Vector.vector,
  obfuscatedTicketAge : Word32.word
}
```

Single `PskIdentity` (`identity`, `obfuscatedTicketAge`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-psk_identity.identity"></a>`identity` | `Word8Vector.vector` |  |
| <a name="fld-psk_identity.obfuscatedticketage"></a>`obfuscatedTicketAge` | `Word32.word` |  |

### <a name="type-client_hello"></a>`client_hello`

```sml
type client_hello = {
  legacyVersion : Word16.word,
  random : Word8Vector.vector,
  legacySessionId : Word8Vector.vector,
  cipherSuites : Word16.word list,
  compressionMethods : Word8.word list,
  extensions : raw_ext list,
  pskBindersBytes : int option
}
```

Parsed TLS `ClientHello` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_hello.legacyversion"></a>`legacyVersion` | `Word16.word` |  |
| <a name="fld-client_hello.random"></a>`random` | `Word8Vector.vector` |  |
| <a name="fld-client_hello.legacysessionid"></a>`legacySessionId` | `Word8Vector.vector` |  |
| <a name="fld-client_hello.ciphersuites"></a>`cipherSuites` | `Word16.word list` |  |
| <a name="fld-client_hello.compressionmethods"></a>`compressionMethods` | `Word8.word list` |  |
| <a name="fld-client_hello.extensions"></a>`extensions` | `raw_ext list` |  |
| <a name="fld-client_hello.pskbindersbytes"></a>`pskBindersBytes` | `int option` |  |

### <a name="type-server_hello"></a>`server_hello`

```sml
type server_hello = {
  legacyVersion : Word16.word,
  random : Word8Vector.vector,
  legacySessionIdEcho : Word8Vector.vector,
  cipherSuite : Word16.word,
  compressionMethod : Word8.word,
  extensions : raw_ext list
}
```

Parsed TLS `ServerHello` / `HelloRetryRequest` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server_hello.legacyversion"></a>`legacyVersion` | `Word16.word` |  |
| <a name="fld-server_hello.random"></a>`random` | `Word8Vector.vector` |  |
| <a name="fld-server_hello.legacysessionidecho"></a>`legacySessionIdEcho` | `Word8Vector.vector` |  |
| <a name="fld-server_hello.ciphersuite"></a>`cipherSuite` | `Word16.word` |  |
| <a name="fld-server_hello.compressionmethod"></a>`compressionMethod` | `Word8.word` |  |
| <a name="fld-server_hello.extensions"></a>`extensions` | `raw_ext list` |  |

### <a name="type-cert_entry13"></a>`cert_entry13`

```sml
type cert_entry13 = {
  certDer : Word8Vector.vector,
  extensions : raw_ext list
}
```

Single TLS 1.3 `CertificateEntry` (`certDer`, per-entry `extensions`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cert_entry13.certder"></a>`certDer` | `Word8Vector.vector` |  |
| <a name="fld-cert_entry13.extensions"></a>`extensions` | `raw_ext list` |  |

### <a name="type-new_session_ticket13"></a>`new_session_ticket13`

```sml
type new_session_ticket13 = {
  lifetimeSecs : Word32.word,
  ageAdd : Word32.word,
  nonce : Word8Vector.vector,
  ticket : Word8Vector.vector,
  extensions : raw_ext list
}
```

Parsed TLS 1.3 `NewSessionTicket` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-new_session_ticket13.lifetimesecs"></a>`lifetimeSecs` | `Word32.word` |  |
| <a name="fld-new_session_ticket13.ageadd"></a>`ageAdd` | `Word32.word` |  |
| <a name="fld-new_session_ticket13.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-new_session_ticket13.ticket"></a>`ticket` | `Word8Vector.vector` |  |
| <a name="fld-new_session_ticket13.extensions"></a>`extensions` | `raw_ext list` |  |

### <a name="type-new_session_ticket12"></a>`new_session_ticket12`

```sml
type new_session_ticket12 = {
  lifetimeHint : Word32.word,
  ticket : Word8Vector.vector
}
```

Parsed TLS 1.2 RFC 5077 `NewSessionTicket` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-new_session_ticket12.lifetimehint"></a>`lifetimeHint` | `Word32.word` |  |
| <a name="fld-new_session_ticket12.ticket"></a>`ticket` | `Word8Vector.vector` |  |

### <a name="type-server_key_exchange_ecdhe"></a>`server_key_exchange_ecdhe`

```sml
type server_key_exchange_ecdhe = {
  namedCurve : Word16.word,
  publicPoint : Word8Vector.vector,
  paramsBytes : Word8Vector.vector,
  sigScheme : Word16.word,
  sigBytes : Word8Vector.vector
}
```

Parsed TLS 1.2 ECDHE `ServerKeyExchange` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server_key_exchange_ecdhe.namedcurve"></a>`namedCurve` | `Word16.word` |  |
| <a name="fld-server_key_exchange_ecdhe.publicpoint"></a>`publicPoint` | `Word8Vector.vector` |  |
| <a name="fld-server_key_exchange_ecdhe.paramsbytes"></a>`paramsBytes` | `Word8Vector.vector` |  |
| <a name="fld-server_key_exchange_ecdhe.sigscheme"></a>`sigScheme` | `Word16.word` |  |
| <a name="fld-server_key_exchange_ecdhe.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="type-cert_request12"></a>`cert_request12`

```sml
type cert_request12 = {
  certTypes : Word8.word list,
  sigSchemes : Word16.word list,
  authorities : Word8Vector.vector list
}
```

Parsed TLS 1.2 `CertificateRequest` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cert_request12.certtypes"></a>`certTypes` | `Word8.word list` |  |
| <a name="fld-cert_request12.sigschemes"></a>`sigSchemes` | `Word16.word list` |  |
| <a name="fld-cert_request12.authorities"></a>`authorities` | `Word8Vector.vector list` |  |

### <a name="type-cert_request13"></a>`cert_request13`

```sml
type cert_request13 = {
  context : Word8Vector.vector,
  extensions : raw_ext list
}
```

Parsed TLS 1.3 `CertificateRequest` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cert_request13.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-cert_request13.extensions"></a>`extensions` | `raw_ext list` |  |

## Well-Known Wire Constants &amp; Extension Codes

### <a name="val-hrrmagic"></a>`hrrMagic`

```sml
val hrrMagic : Word8Vector.vector
```

32-byte RFC 8446 section 4.1.3 `HelloRetryRequest` sentinel random.

### <a name="val-downgrade12sentinel"></a>`downgrade12Sentinel`

```sml
val downgrade12Sentinel : Word8Vector.vector
```

8-byte RFC 8446 section 4.1.3 TLS 1.2 downgrade sentinel (`DOWNGRD\x01`).

### <a name="val-downgrade11sentinel"></a>`downgrade11Sentinel`

```sml
val downgrade11Sentinel : Word8Vector.vector
```

8-byte RFC 8446 section 4.1.3 TLS 1.1-or-lower downgrade sentinel (`DOWNGRD\x00`).

### <a name="val-emptyreneginfoscsv"></a>`emptyRenegInfoScsv`

```sml
val emptyRenegInfoScsv : Word16.word
```

`TLS_EMPTY_RENEGOTIATION_INFO_SCSV` (`0x00FF`).

### <a name="val-fallbackscsv"></a>`fallbackScsv`

```sml
val fallbackScsv : Word16.word
```

`TLS_FALLBACK_SCSV` (`0x5600`).

### <a name="val-extservername"></a>`extServerName`

```sml
val extServerName : Word16.word
```

IANA extension code `0` (`server_name`).

### <a name="val-extstatusrequest"></a>`extStatusRequest`

```sml
val extStatusRequest : Word16.word
```

IANA extension code `5` (`status_request`).

### <a name="val-extsupportedgroups"></a>`extSupportedGroups`

```sml
val extSupportedGroups : Word16.word
```

IANA extension code `10` (`supported_groups`).

### <a name="val-extecpointformats"></a>`extEcPointFormats`

```sml
val extEcPointFormats : Word16.word
```

IANA extension code `11` (`ec_point_formats`).

### <a name="val-extsignaturealgorithms"></a>`extSignatureAlgorithms`

```sml
val extSignatureAlgorithms : Word16.word
```

IANA extension code `13` (`signature_algorithms`).

### <a name="val-extalpn"></a>`extAlpn`

```sml
val extAlpn : Word16.word
```

IANA extension code `16` (`application_layer_protocol_negotiation`).

### <a name="val-extsct"></a>`extSct`

```sml
val extSct : Word16.word
```

IANA extension code `18` (`signed_certificate_timestamp`).

### <a name="val-extextendedmastersecret"></a>`extExtendedMasterSecret`

```sml
val extExtendedMasterSecret : Word16.word
```

IANA extension code `23` (`extended_master_secret`).

### <a name="val-extrecordsizelimit"></a>`extRecordSizeLimit`

```sml
val extRecordSizeLimit : Word16.word
```

IANA extension code `28` (`record_size_limit`).

### <a name="val-extsessionticket"></a>`extSessionTicket`

```sml
val extSessionTicket : Word16.word
```

IANA extension code `35` (`session_ticket`).

### <a name="val-extpresharedkey"></a>`extPreSharedKey`

```sml
val extPreSharedKey : Word16.word
```

IANA extension code `41` (`pre_shared_key`).

### <a name="val-extearlydata"></a>`extEarlyData`

```sml
val extEarlyData : Word16.word
```

IANA extension code `42` (`early_data`).

### <a name="val-extsupportedversions"></a>`extSupportedVersions`

```sml
val extSupportedVersions : Word16.word
```

IANA extension code `43` (`supported_versions`).

### <a name="val-extcookie"></a>`extCookie`

```sml
val extCookie : Word16.word
```

IANA extension code `44` (`cookie`).

### <a name="val-extpskkeyexchangemodes"></a>`extPskKeyExchangeModes`

```sml
val extPskKeyExchangeModes : Word16.word
```

IANA extension code `45` (`psk_key_exchange_modes`).

### <a name="val-extcertificateauthorities"></a>`extCertificateAuthorities`

```sml
val extCertificateAuthorities : Word16.word
```

IANA extension code `47` (`certificate_authorities`).

### <a name="val-extposthandshakeauth"></a>`extPostHandshakeAuth`

```sml
val extPostHandshakeAuth : Word16.word
```

IANA extension code `49` (`post_handshake_auth`).

### <a name="val-extsignaturealgorithmscert"></a>`extSignatureAlgorithmsCert`

```sml
val extSignatureAlgorithmsCert : Word16.word
```

IANA extension code `50` (`signature_algorithms_cert`).

### <a name="val-extkeyshare"></a>`extKeyShare`

```sml
val extKeyShare : Word16.word
```

IANA extension code `51` (`key_share`).

### <a name="val-extquictransportparams"></a>`extQuicTransportParams`

```sml
val extQuicTransportParams : Word16.word
```

IANA extension code `57` (`quic_transport_parameters`).

### <a name="val-extrenegotiationinfo"></a>`extRenegotiationInfo`

```sml
val extRenegotiationInfo : Word16.word
```

IANA extension code `0xFF01` (`renegotiation_info`).

### <a name="val-hsclienthello"></a>`hsClientHello`

```sml
val hsClientHello : Word8.word
```

Handshake message type `1` ([`client_hello`](#type-client_hello)).

### <a name="val-hsserverhello"></a>`hsServerHello`

```sml
val hsServerHello : Word8.word
```

Handshake message type `2` ([`server_hello`](#type-server_hello)).

### <a name="val-hsnewsessionticket"></a>`hsNewSessionTicket`

```sml
val hsNewSessionTicket : Word8.word
```

Handshake message type `4` (`new_session_ticket`).

### <a name="val-hsendofearlydata"></a>`hsEndOfEarlyData`

```sml
val hsEndOfEarlyData : Word8.word
```

Handshake message type `5` (`end_of_early_data`).

### <a name="val-hsencryptedextensions"></a>`hsEncryptedExtensions`

```sml
val hsEncryptedExtensions : Word8.word
```

Handshake message type `8` (`encrypted_extensions`).

### <a name="val-hscertificate"></a>`hsCertificate`

```sml
val hsCertificate : Word8.word
```

Handshake message type `11` (`certificate`).

### <a name="val-hsserverkeyexchange"></a>`hsServerKeyExchange`

```sml
val hsServerKeyExchange : Word8.word
```

Handshake message type `12` (`server_key_exchange`).

### <a name="val-hscertificaterequest"></a>`hsCertificateRequest`

```sml
val hsCertificateRequest : Word8.word
```

Handshake message type `13` (`certificate_request`).

### <a name="val-hsserverhellodone"></a>`hsServerHelloDone`

```sml
val hsServerHelloDone : Word8.word
```

Handshake message type `14` (`server_hello_done`).

### <a name="val-hscertificateverify"></a>`hsCertificateVerify`

```sml
val hsCertificateVerify : Word8.word
```

Handshake message type `15` (`certificate_verify`).

### <a name="val-hsclientkeyexchange"></a>`hsClientKeyExchange`

```sml
val hsClientKeyExchange : Word8.word
```

Handshake message type `16` (`client_key_exchange`).

### <a name="val-hsfinished"></a>`hsFinished`

```sml
val hsFinished : Word8.word
```

Handshake message type `20` (`finished`).

### <a name="val-hscertificatestatus"></a>`hsCertificateStatus`

```sml
val hsCertificateStatus : Word8.word
```

Handshake message type `22` (`certificate_status`).

### <a name="val-hskeyupdate"></a>`hsKeyUpdate`

```sml
val hsKeyUpdate : Word8.word
```

Handshake message type `24` (`key_update`).

## Content Types, Alerts &amp; Handshake Framing

### <a name="val-contenttypetobyte"></a>`contentTypeToByte`

```sml
val contentTypeToByte : content_type -> Word8.word
```

`contentTypeToByte ct` encodes `ct` to its wire byte (`20..23`).

### <a name="val-contenttypefrombyte"></a>`contentTypeFromByte`

```sml
val contentTypeFromByte : Word8.word -> content_type option
```

`contentTypeFromByte b` decodes a wire record content type byte.

### <a name="val-encodealert"></a>`encodeAlert`

```sml
val encodeAlert : TlsError.alert_level * TlsError.alert_description -> Word8Vector.vector
```

`encodeAlert (level, desc)` encodes a 2-byte TLS Alert record payload.

### <a name="val-decodealert"></a>`decodeAlert`

```sml
val decodeAlert : Word8Vector.vector -> (TlsError.alert_level * TlsError.alert_description) option
```

`decodeAlert payload` decodes a 2-byte TLS Alert record payload.

### <a name="val-framehandshake"></a>`frameHandshake`

```sml
val frameHandshake : Word8.word * Word8Vector.vector -> Word8Vector.vector
```

`frameHandshake (msgType, body)` wraps `body` with the 4-byte TLS handshake header (`type(1) || len(3)`).

## Extension Codecs

### <a name="val-findext"></a>`findExt`

```sml
val findExt : raw_ext list * Word16.word -> Word8Vector.vector option
```

`findExt (exts, code)` returns the first extension matching `code`.

### <a name="val-checknoduplicateexts"></a>`checkNoDuplicateExts`

```sml
val checkNoDuplicateExts : raw_ext list -> unit
```

`checkNoDuplicateExts exts` raises `LocalAlert IllegalParameter` if any extension type appears twice.

### <a name="val-encodesniclient"></a>`encodeSniClient`

```sml
val encodeSniClient : string -> Word8Vector.vector
```

`encodeSniClient host` encodes an RFC 6066 `server_name` client extension payload.

### <a name="val-decodesniclient"></a>`decodeSniClient`

```sml
val decodeSniClient : Word8Vector.vector -> string option
```

`decodeSniClient data` decodes the host\_name from a client `server_name` extension.

### <a name="val-encodesupportedversionsclient"></a>`encodeSupportedVersionsClient`

```sml
val encodeSupportedVersionsClient : Word16.word list -> Word8Vector.vector
```

`encodeSupportedVersionsClient vs` encodes `supported_versions` for `ClientHello`.

### <a name="val-decodesupportedversionsclient"></a>`decodeSupportedVersionsClient`

```sml
val decodeSupportedVersionsClient : Word8Vector.vector -> Word16.word list
```

`decodeSupportedVersionsClient data` decodes `ClientHello` `supported_versions`.

### <a name="val-encodesupportedversionsserver"></a>`encodeSupportedVersionsServer`

```sml
val encodeSupportedVersionsServer : Word16.word -> Word8Vector.vector
```

`encodeSupportedVersionsServer v` encodes the 2-byte `ServerHello` `supported_versions`.

### <a name="val-decodesupportedversionsserver"></a>`decodeSupportedVersionsServer`

```sml
val decodeSupportedVersionsServer : Word8Vector.vector -> Word16.word
```

`decodeSupportedVersionsServer data` decodes the 2-byte `ServerHello` `supported_versions`.

### <a name="val-encodeu16list"></a>`encodeU16List`

```sml
val encodeU16List : Word16.word list -> Word8Vector.vector
```

`encodeU16List xs` encodes a 2-byte length-prefixed list of 16-bit codes (`supported_groups`, `signature_algorithms`).

### <a name="val-decodeu16list"></a>`decodeU16List`

```sml
val decodeU16List : Word8Vector.vector -> Word16.word list
```

`decodeU16List data` decodes a 2-byte length-prefixed list of 16-bit codes.

### <a name="val-encodealpn"></a>`encodeAlpn`

```sml
val encodeAlpn : string list -> Word8Vector.vector
```

`encodeAlpn protos` encodes an RFC 7306 ALPN protocol list extension payload.

### <a name="val-decodealpn"></a>`decodeAlpn`

```sml
val decodeAlpn : Word8Vector.vector -> string list
```

`decodeAlpn data` decodes an RFC 7306 ALPN protocol list (rejecting empty protocol names).

### <a name="val-encodekeyshareclient"></a>`encodeKeyShareClient`

```sml
val encodeKeyShareClient : key_share_entry list -> Word8Vector.vector
```

`encodeKeyShareClient entries` encodes a `ClientHello` `key_share` extension payload.

### <a name="val-decodekeyshareclient"></a>`decodeKeyShareClient`

```sml
val decodeKeyShareClient : Word8Vector.vector -> key_share_entry list
```

`decodeKeyShareClient data` decodes a `ClientHello` `key_share` extension payload.

### <a name="val-encodekeyshareserver"></a>`encodeKeyShareServer`

```sml
val encodeKeyShareServer : key_share_entry -> Word8Vector.vector
```

`encodeKeyShareServer entry` encodes a `ServerHello` `key_share` entry.

### <a name="val-decodekeyshareserver"></a>`decodeKeyShareServer`

```sml
val decodeKeyShareServer : Word8Vector.vector -> key_share_entry
```

`decodeKeyShareServer data` decodes a `ServerHello` `key_share` entry.

### <a name="val-encodekeysharehrr"></a>`encodeKeyShareHrr`

```sml
val encodeKeyShareHrr : Word16.word -> Word8Vector.vector
```

`encodeKeyShareHrr group` encodes a 2-byte `HelloRetryRequest` `key_share` group.

### <a name="val-decodekeysharehrr"></a>`decodeKeyShareHrr`

```sml
val decodeKeyShareHrr : Word8Vector.vector -> Word16.word
```

`decodeKeyShareHrr data` decodes a 2-byte `HelloRetryRequest` `key_share` group.

### <a name="val-encodepskmodes"></a>`encodePskModes`

```sml
val encodePskModes : Word8.word list -> Word8Vector.vector
```

`encodePskModes modes` encodes `psk_key_exchange_modes` (`[0w1]` for `psk_dhe_ke`).

### <a name="val-decodepskmodes"></a>`decodePskModes`

```sml
val decodePskModes : Word8Vector.vector -> Word8.word list
```

`decodePskModes data` decodes `psk_key_exchange_modes`.

### <a name="val-encodepskclient"></a>`encodePskClient`

```sml
val encodePskClient : {identities : psk_identity list, binders : Word8Vector.vector list} -> Word8Vector.vector
```

`encodePskClient {identities, binders}` encodes a `ClientHello` `pre_shared_key` extension payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepskclient.identities"></a>`identities` | `psk_identity list` |  |
| <a name="fld-encodepskclient.binders"></a>`binders` | `Word8Vector.vector list` |  |

### <a name="val-decodepskclient"></a>`decodePskClient`

```sml
val decodePskClient : Word8Vector.vector -> {identities : psk_identity list, binders : Word8Vector.vector list, bindersTotalBytes : int}
```

`decodePskClient data` decodes a `ClientHello` `pre_shared_key` extension payload and returns its binder section byte width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodepskclient.identities"></a>`identities` | `psk_identity list` |  |
| <a name="fld-decodepskclient.binders"></a>`binders` | `Word8Vector.vector list` |  |
| <a name="fld-decodepskclient.binderstotalbytes"></a>`bindersTotalBytes` | `int` |  |

### <a name="val-encodepskserver"></a>`encodePskServer`

```sml
val encodePskServer : int -> Word8Vector.vector
```

`encodePskServer idx` encodes a 2-byte `ServerHello` `pre_shared_key` selected identity index.

### <a name="val-decodepskserver"></a>`decodePskServer`

```sml
val decodePskServer : Word8Vector.vector -> int
```

`decodePskServer data` decodes a 2-byte `ServerHello` `pre_shared_key` selected identity index.

### <a name="val-encodestatusrequestclient"></a>`encodeStatusRequestClient`

```sml
val encodeStatusRequestClient : unit -> Word8Vector.vector
```

`encodeStatusRequestClient ()` encodes an RFC 6066 empty OCSP `status_request` extension payload.

### <a name="val-encodestatusrequestocsp"></a>`encodeStatusRequestOcsp`

```sml
val encodeStatusRequestOcsp : Word8Vector.vector -> Word8Vector.vector
```

`encodeStatusRequestOcsp der` encodes an RFC 6066 / RFC 8446 `CertificateStatus` OCSP extension payload.

### <a name="val-decodestatusrequestocsp"></a>`decodeStatusRequestOcsp`

```sml
val decodeStatusRequestOcsp : Word8Vector.vector -> Word8Vector.vector option
```

`decodeStatusRequestOcsp data` decodes an OCSP response from a `status_request` extension payload.

### <a name="val-encodecookie"></a>`encodeCookie`

```sml
val encodeCookie : Word8Vector.vector -> Word8Vector.vector
```

`encodeCookie bytes` encodes an RFC 8446 `cookie` extension payload.

### <a name="val-decodecookie"></a>`decodeCookie`

```sml
val decodeCookie : Word8Vector.vector -> Word8Vector.vector
```

`decodeCookie data` decodes an RFC 8446 `cookie` extension payload.

### <a name="val-encoderecordsizelimit"></a>`encodeRecordSizeLimit`

```sml
val encodeRecordSizeLimit : int -> Word8Vector.vector
```

`encodeRecordSizeLimit lim` encodes a 2-byte RFC 8449 `record_size_limit` payload.

### <a name="val-decoderecordsizelimit"></a>`decodeRecordSizeLimit`

```sml
val decodeRecordSizeLimit : Word8Vector.vector -> int
```

`decodeRecordSizeLimit data` decodes a 2-byte RFC 8449 `record_size_limit` payload.

### <a name="val-encodecertauthorities"></a>`encodeCertAuthorities`

```sml
val encodeCertAuthorities : Word8Vector.vector list -> Word8Vector.vector
```

`encodeCertAuthorities derNames` encodes an RFC 8446 `certificate_authorities` extension payload.

### <a name="val-decodecertauthorities"></a>`decodeCertAuthorities`

```sml
val decodeCertAuthorities : Word8Vector.vector -> Word8Vector.vector list
```

`decodeCertAuthorities data` decodes DER Distinguished Names from `certificate_authorities`.

### <a name="val-encodeearlydatanst"></a>`encodeEarlyDataNst`

```sml
val encodeEarlyDataNst : int -> Word8Vector.vector
```

`encodeEarlyDataNst maxBytes` encodes the 4-byte `max_early_data_size` payload inside `NewSessionTicket`.

### <a name="val-decodeearlydatanst"></a>`decodeEarlyDataNst`

```sml
val decodeEarlyDataNst : Word8Vector.vector -> int
```

`decodeEarlyDataNst data` decodes the 4-byte `max_early_data_size` payload inside `NewSessionTicket`.

### <a name="val-encodereneginfo"></a>`encodeRenegInfo`

```sml
val encodeRenegInfo : Word8Vector.vector -> Word8Vector.vector
```

`encodeRenegInfo bytes` encodes RFC 5746 `renegotiation_info` (`[0w0]` for initial handshake).

### <a name="val-decodereneginfo"></a>`decodeRenegInfo`

```sml
val decodeRenegInfo : Word8Vector.vector -> Word8Vector.vector
```

`decodeRenegInfo data` decodes RFC 5746 `renegotiation_info`.

### <a name="val-encodeecpointformats"></a>`encodeEcPointFormats`

```sml
val encodeEcPointFormats : unit -> Word8Vector.vector
```

`encodeEcPointFormats ()` encodes RFC 8422 `ec_point_formats` (`[uncompressed]`).

## Handshake Message Codecs

### <a name="val-encodeclienthello"></a>`encodeClientHello`

```sml
val encodeClientHello : client_hello -> Word8Vector.vector
```

`encodeClientHello ch` encodes a framed `ClientHello` handshake message (with 4-byte header).

### <a name="val-encodeclienthellowithpsk"></a>`encodeClientHelloWithPsk`

```sml
val encodeClientHelloWithPsk : {
  base : client_hello,
  identities : psk_identity list,
  binderLens : int list,
  computeBinders : Word8Vector.vector -> Word8Vector.vector list
} -> Word8Vector.vector
```

`encodeClientHelloWithPsk spec` encodes a framed `ClientHello` with `pre_shared_key` last and computed PSK binders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeclienthellowithpsk.base"></a>`base` | `client_hello` |  |
| <a name="fld-encodeclienthellowithpsk.identities"></a>`identities` | `psk_identity list` |  |
| <a name="fld-encodeclienthellowithpsk.binderlens"></a>`binderLens` | `int list` |  |
| <a name="fld-encodeclienthellowithpsk.computebinders"></a>`computeBinders` | `Word8Vector.vector -> Word8Vector.vector list` |  |

### <a name="val-decodeclienthello"></a>`decodeClientHello`

```sml
val decodeClientHello : Word8Vector.vector -> client_hello
```

`decodeClientHello body` strictly parses a `ClientHello` body (without 4-byte header).

### <a name="val-encodeserverhello"></a>`encodeServerHello`

```sml
val encodeServerHello : server_hello -> Word8Vector.vector
```

`encodeServerHello sh` encodes a framed `ServerHello` / `HelloRetryRequest` handshake message.

### <a name="val-decodeserverhello"></a>`decodeServerHello`

```sml
val decodeServerHello : Word8Vector.vector -> server_hello
```

`decodeServerHello body` strictly parses a `ServerHello` / `HelloRetryRequest` body.

### <a name="val-encodeencryptedextensions"></a>`encodeEncryptedExtensions`

```sml
val encodeEncryptedExtensions : raw_ext list -> Word8Vector.vector
```

`encodeEncryptedExtensions exts` encodes a framed TLS 1.3 `EncryptedExtensions` message.

### <a name="val-decodeencryptedextensions"></a>`decodeEncryptedExtensions`

```sml
val decodeEncryptedExtensions : Word8Vector.vector -> raw_ext list
```

`decodeEncryptedExtensions body` strictly parses a TLS 1.3 `EncryptedExtensions` body.

### <a name="val-encodecertificate13"></a>`encodeCertificate13`

```sml
val encodeCertificate13 : {context : Word8Vector.vector, entries : cert_entry13 list} -> Word8Vector.vector
```

`encodeCertificate13 {context, entries}` encodes a framed TLS 1.3 `Certificate` message.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodecertificate13.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-encodecertificate13.entries"></a>`entries` | `cert_entry13 list` |  |

### <a name="val-decodecertificate13"></a>`decodeCertificate13`

```sml
val decodeCertificate13 : {maxChainBytes : int, maxChainLen : int} -> Word8Vector.vector -> {context : Word8Vector.vector, entries : cert_entry13 list}
```

`decodeCertificate13 {maxChainBytes, maxChainLen} body` parses a TLS 1.3 `Certificate` body enforcing chain bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodecertificate13.maxchainbytes"></a>`maxChainBytes` | `int` |  |
| <a name="fld-decodecertificate13.maxchainlen"></a>`maxChainLen` | `int` |  |

### <a name="val-encodecertificate12"></a>`encodeCertificate12`

```sml
val encodeCertificate12 : Word8Vector.vector list -> Word8Vector.vector
```

`encodeCertificate12 certs` encodes a framed TLS 1.2 `Certificate` message.

### <a name="val-decodecertificate12"></a>`decodeCertificate12`

```sml
val decodeCertificate12 : {maxChainBytes : int, maxChainLen : int} -> Word8Vector.vector -> Word8Vector.vector list
```

`decodeCertificate12 {maxChainBytes, maxChainLen} body` parses a TLS 1.2 `Certificate` body enforcing chain bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodecertificate12.maxchainbytes"></a>`maxChainBytes` | `int` |  |
| <a name="fld-decodecertificate12.maxchainlen"></a>`maxChainLen` | `int` |  |

### <a name="val-encodecertificateverify"></a>`encodeCertificateVerify`

```sml
val encodeCertificateVerify : {sigScheme : Word16.word, sigBytes : Word8Vector.vector} -> Word8Vector.vector
```

`encodeCertificateVerify {sigScheme, sigBytes}` encodes a framed `CertificateVerify` message.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodecertificateverify.sigscheme"></a>`sigScheme` | `Word16.word` |  |
| <a name="fld-encodecertificateverify.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="val-decodecertificateverify"></a>`decodeCertificateVerify`

```sml
val decodeCertificateVerify : Word8Vector.vector -> {sigScheme : Word16.word, sigBytes : Word8Vector.vector}
```

`decodeCertificateVerify body` strictly parses a `CertificateVerify` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodecertificateverify.sigscheme"></a>`sigScheme` | `Word16.word` |  |
| <a name="fld-decodecertificateverify.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="val-encodecertificaterequest13"></a>`encodeCertificateRequest13`

```sml
val encodeCertificateRequest13 : cert_request13 -> Word8Vector.vector
```

`encodeCertificateRequest13 cr` encodes a framed TLS 1.3 `CertificateRequest` message.

### <a name="val-decodecertificaterequest13"></a>`decodeCertificateRequest13`

```sml
val decodeCertificateRequest13 : Word8Vector.vector -> cert_request13
```

`decodeCertificateRequest13 body` strictly parses a TLS 1.3 `CertificateRequest` body.

### <a name="val-encodecertificaterequest12"></a>`encodeCertificateRequest12`

```sml
val encodeCertificateRequest12 : cert_request12 -> Word8Vector.vector
```

`encodeCertificateRequest12 cr` encodes a framed TLS 1.2 `CertificateRequest` message.

### <a name="val-decodecertificaterequest12"></a>`decodeCertificateRequest12`

```sml
val decodeCertificateRequest12 : Word8Vector.vector -> cert_request12
```

`decodeCertificateRequest12 body` strictly parses a TLS 1.2 `CertificateRequest` body.

### <a name="val-encodeserverkeyexchangeecdhe"></a>`encodeServerKeyExchangeEcdhe`

```sml
val encodeServerKeyExchangeEcdhe : {namedCurve : Word16.word, publicPoint : Word8Vector.vector, sigScheme : Word16.word, sigBytes : Word8Vector.vector} -> Word8Vector.vector
```

`encodeServerKeyExchangeEcdhe ske` encodes a framed TLS 1.2 ECDHE `ServerKeyExchange` message.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeserverkeyexchangeecdhe.namedcurve"></a>`namedCurve` | `Word16.word` |  |
| <a name="fld-encodeserverkeyexchangeecdhe.publicpoint"></a>`publicPoint` | `Word8Vector.vector` |  |
| <a name="fld-encodeserverkeyexchangeecdhe.sigscheme"></a>`sigScheme` | `Word16.word` |  |
| <a name="fld-encodeserverkeyexchangeecdhe.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="val-decodeserverkeyexchangeecdhe"></a>`decodeServerKeyExchangeEcdhe`

```sml
val decodeServerKeyExchangeEcdhe : Word8Vector.vector -> server_key_exchange_ecdhe
```

`decodeServerKeyExchangeEcdhe body` strictly parses a TLS 1.2 ECDHE `ServerKeyExchange` body.

### <a name="val-encodeclientkeyexchangeecdhe"></a>`encodeClientKeyExchangeEcdhe`

```sml
val encodeClientKeyExchangeEcdhe : Word8Vector.vector -> Word8Vector.vector
```

`encodeClientKeyExchangeEcdhe point` encodes a framed TLS 1.2 ECDHE `ClientKeyExchange` message.

### <a name="val-decodeclientkeyexchangeecdhe"></a>`decodeClientKeyExchangeEcdhe`

```sml
val decodeClientKeyExchangeEcdhe : Word8Vector.vector -> Word8Vector.vector
```

`decodeClientKeyExchangeEcdhe body` parses a TLS 1.2 ECDHE `ClientKeyExchange` body.

### <a name="val-encodecertificatestatus12"></a>`encodeCertificateStatus12`

```sml
val encodeCertificateStatus12 : Word8Vector.vector -> Word8Vector.vector
```

`encodeCertificateStatus12 ocspDer` encodes a framed TLS 1.2 `CertificateStatus` OCSP message.

### <a name="val-decodecertificatestatus12"></a>`decodeCertificateStatus12`

```sml
val decodeCertificateStatus12 : Word8Vector.vector -> Word8Vector.vector
```

`decodeCertificateStatus12 body` parses a TLS 1.2 `CertificateStatus` body.

### <a name="val-encodenewsessionticket13"></a>`encodeNewSessionTicket13`

```sml
val encodeNewSessionTicket13 : new_session_ticket13 -> Word8Vector.vector
```

`encodeNewSessionTicket13 nst` encodes a framed TLS 1.3 `NewSessionTicket` message.

### <a name="val-decodenewsessionticket13"></a>`decodeNewSessionTicket13`

```sml
val decodeNewSessionTicket13 : Word8Vector.vector -> new_session_ticket13
```

`decodeNewSessionTicket13 body` strictly parses a TLS 1.3 `NewSessionTicket` body.

### <a name="val-encodenewsessionticket12"></a>`encodeNewSessionTicket12`

```sml
val encodeNewSessionTicket12 : new_session_ticket12 -> Word8Vector.vector
```

`encodeNewSessionTicket12 nst` encodes a framed TLS 1.2 RFC 5077 `NewSessionTicket` message.

### <a name="val-decodenewsessionticket12"></a>`decodeNewSessionTicket12`

```sml
val decodeNewSessionTicket12 : Word8Vector.vector -> new_session_ticket12
```

`decodeNewSessionTicket12 body` strictly parses a TLS 1.2 RFC 5077 `NewSessionTicket` body.

### <a name="val-encodefinished"></a>`encodeFinished`

```sml
val encodeFinished : Word8Vector.vector -> Word8Vector.vector
```

`encodeFinished verifyData` encodes a framed `Finished` handshake message.

### <a name="val-encodekeyupdate"></a>`encodeKeyUpdate`

```sml
val encodeKeyUpdate : bool -> Word8Vector.vector
```

`encodeKeyUpdate requestPeerUpdate` encodes a framed TLS 1.3 `KeyUpdate` message (`0` or `1`).

### <a name="val-decodekeyupdate"></a>`decodeKeyUpdate`

```sml
val decodeKeyUpdate : Word8Vector.vector -> bool
```

`decodeKeyUpdate body` strictly parses a 1-byte `KeyUpdate` body (`false` \= 0, `true` \= 1).

## See also

[`TLS_RECORD`](../sig/TLS_RECORD.md), [`TLS_KEY_SCHEDULE`](../sig/TLS_KEY_SCHEDULE.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md)

---

<sub>Generated by runedoc from lib/tls/tls\_wire\_sig.sml; do not edit.</sub>
