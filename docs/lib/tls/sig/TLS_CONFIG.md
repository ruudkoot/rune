# signature TLS_CONFIG

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 71 of 71 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_config\_sig.sml](../../../../lib/tls/tls_config_sig.sml) |

## Synopsis

```sml
signature TLS_CONFIG
structure TlsConfig :> TLS_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsConfig`](../str/TlsConfig.md) | TlsConfig: Client and server TLS configurations, DoS limits, dynamic SNI/ALPN selectors, mTLS policies, and SSLKEYLOGFILE helper (docs/plans/lib/tls.md, M2). | [lib/tls/tls\_config.sml](../../../../lib/tls/tls_config.sml) |

Client and server TLS 1.3 / TLS 1.2 configuration builders, DoS limits,
dynamic SNI/ALPN identity selection, mTLS policies, and opt-in NSS
`SSLKEYLOGFILE` diagnostic hooks.

## Contents

[Client Builders](#client-builders) &middot;
[Server Builders](#server-builders) &middot;
[Diagnostics](#diagnostics)

## Interface

<pre>
signature TLS_CONFIG =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxhandshakebytes">maxHandshakeBytes</a> : int,
    <a href="#fld-limits.maxcertchainbytes">maxCertChainBytes</a> : int,
    <a href="#fld-limits.maxcertchainlen">maxCertChainLen</a> : int,
    <a href="#fld-limits.maxfragmentlen">maxFragmentLen</a> : int,
    <a href="#fld-limits.maxemptyrecords">maxEmptyRecords</a> : int,
    <a href="#fld-limits.maxsessiontickets">maxSessionTickets</a> : int,
    <a href="#fld-limits.maxkeyupdates">maxKeyUpdates</a> : int,
    <a href="#fld-limits.maxearlydatabytes">maxEarlyDataBytes</a> : int,
    <a href="#fld-limits.pkilimits">pkiLimits</a> : PkiConfig.limits
  }
  type <a href="#type-verify_context">verify_context</a> = {
    <a href="#fld-verify_context.chain">chain</a> : X509.certificate list,
    <a href="#fld-verify_context.servername">serverName</a> : string option,
    <a href="#fld-verify_context.verifytime">verifyTime</a> : DateTime.instant,
    <a href="#fld-verify_context.ocspresponse">ocspResponse</a> : Word8Vector.vector option,
    <a href="#fld-verify_context.sctlist">sctList</a> : Word8Vector.vector option,
    <a href="#fld-verify_context.truststore">trustStore</a> : PkiTrustStore.store
  }
  type <a href="#type-client_cert_request">client_cert_request</a> = {
    <a href="#fld-client_cert_request.certificateauthorities">certificateAuthorities</a> : PkiName.name list,
    <a href="#fld-client_cert_request.signatureschemes">signatureSchemes</a> : TlsTypes.sig_scheme list
  }
  type <a href="#type-server_identity">server_identity</a> = {
    <a href="#fld-server_identity.identity">identity</a> : Pki.tls_identity,
    <a href="#fld-server_identity.ocspstaple">ocspStaple</a> : Word8Vector.vector option,
    <a href="#fld-server_identity.sctlist">sctList</a> : Word8Vector.vector option
  }
  type <a href="#type-client_hello_info">client_hello_info</a> = {
    <a href="#fld-client_hello_info.servername">serverName</a> : string option,
    <a href="#fld-client_hello_info.alpnprotocols">alpnProtocols</a> : string list,
    <a href="#fld-client_hello_info.supportedversions">supportedVersions</a> : TlsTypes.version list,
    <a href="#fld-client_hello_info.ciphersuites">cipherSuites</a> : Word16.word list,
    <a href="#fld-client_hello_info.namedgroups">namedGroups</a> : Word16.word list,
    <a href="#fld-client_hello_info.signatureschemes">signatureSchemes</a> : Word16.word list
  }
  datatype <a href="#type-client_auth_mode">client_auth_mode</a> =
      <a href="#con-noclientauth">NoClientAuth</a>
    | <a href="#con-requestclientcert">RequestClientCert</a>
    | <a href="#con-requireanyclientcert">RequireAnyClientCert</a>
    | <a href="#con-verifyclientcertifgiven">VerifyClientCertIfGiven</a>
    | <a href="#con-requireandverifyclientcert">RequireAndVerifyClientCert</a>
  type <a href="#type-client_view">client_view</a> = {
    <a href="#fld-client_view.minversion">minVersion</a> : TlsTypes.version,
    <a href="#fld-client_view.maxversion">maxVersion</a> : TlsTypes.version,
    <a href="#fld-client_view.ciphersuites">cipherSuites</a> : TlsTypes.cipher_suite list,
    <a href="#fld-client_view.namedgroups">namedGroups</a> : TlsTypes.named_group list,
    <a href="#fld-client_view.signatureschemes">signatureSchemes</a> : TlsTypes.sig_scheme list,
    <a href="#fld-client_view.alpnprotocols">alpnProtocols</a> : string list,
    <a href="#fld-client_view.servername">serverName</a> : string option,
    <a href="#fld-client_view.truststore">trustStore</a> : PkiTrustStore.store,
    <a href="#fld-client_view.selectclientidentity">selectClientIdentity</a> : client_cert_request -&gt; Pki.tls_identity option,
    <a href="#fld-client_view.sessioncache">sessionCache</a> : TlsSession.client_cache option,
    <a href="#fld-client_view.enableearlydata">enableEarlyData</a> : bool,
    <a href="#fld-client_view.requestocspstaple">requestOcspStaple</a> : bool,
    <a href="#fld-client_view.requestsct">requestSct</a> : bool,
    <a href="#fld-client_view.ctlogs">ctLogs</a> : PkiCt.ct_log list,
    <a href="#fld-client_view.requirectscts">requireCtScts</a> : int,
    <a href="#fld-client_view.spkipinssha256">spkiPinsSha256</a> : Word8Vector.vector list,
    <a href="#fld-client_view.revocationmode">revocationMode</a> : PkiVerify.revocation_mode,
    <a href="#fld-client_view.crls">crls</a> : X509Crl.crl list,
    <a href="#fld-client_view.allowcommonnamefallback">allowCommonNameFallback</a> : bool,
    <a href="#fld-client_view.minrsabits">minRsaBits</a> : int,
    <a href="#fld-client_view.requireextendedmastersecret">requireExtendedMasterSecret</a> : bool,
    <a href="#fld-client_view.requireclosenotify">requireCloseNotify</a> : bool,
    <a href="#fld-client_view.verifycertificate">verifyCertificate</a> : (verify_context -&gt; PkiVerify.verify_result) option,
    <a href="#fld-client_view.insecureskipverify">insecureSkipVerify</a> : bool,
    <a href="#fld-client_view.recordsizelimit">recordSizeLimit</a> : int option,
    <a href="#fld-client_view.middleboxcompat">middleboxCompat</a> : bool,
    <a href="#fld-client_view.rng">rng</a> : CryptoRandom.source,
    <a href="#fld-client_view.clock">clock</a> : unit -&gt; DateTime.instant,
    <a href="#fld-client_view.keylog">keyLog</a> : (string -&gt; unit) option,
    <a href="#fld-client_view.limits">limits</a> : limits
  }
  type <a href="#type-server_view">server_view</a> = {
    <a href="#fld-server_view.minversion">minVersion</a> : TlsTypes.version,
    <a href="#fld-server_view.maxversion">maxVersion</a> : TlsTypes.version,
    <a href="#fld-server_view.ciphersuites">cipherSuites</a> : TlsTypes.cipher_suite list,
    <a href="#fld-server_view.namedgroups">namedGroups</a> : TlsTypes.named_group list,
    <a href="#fld-server_view.signatureschemes">signatureSchemes</a> : TlsTypes.sig_scheme list,
    <a href="#fld-server_view.selectidentity">selectIdentity</a> : client_hello_info -&gt; server_identity option,
    <a href="#fld-server_view.alpnprotocols">alpnProtocols</a> : string list,
    <a href="#fld-server_view.selectalpn">selectAlpn</a> : ({serverName : string option, offered : string list} -&gt; string option) option,
    <a href="#fld-server_view.requirealpn">requireAlpn</a> : bool,
    <a href="#fld-server_view.clientauth">clientAuth</a> : client_auth_mode,
    <a href="#fld-server_view.clienttruststore">clientTrustStore</a> : PkiTrustStore.store,
    <a href="#fld-server_view.clientcanames">clientCaNames</a> : PkiName.name list option,
    <a href="#fld-server_view.verifyclientcertificate">verifyClientCertificate</a> : (verify_context -&gt; PkiVerify.verify_result) option,
    <a href="#fld-server_view.ticketkeyring">ticketKeyRing</a> : TlsSession.ticket_key_ring option,
    <a href="#fld-server_view.sessionticketsperconn">sessionTicketsPerConn</a> : int,
    <a href="#fld-server_view.sessioncache">sessionCache</a> : TlsSession.server_session_cache option,
    <a href="#fld-server_view.maxearlydatabytes">maxEarlyDataBytes</a> : int,
    <a href="#fld-server_view.antireplay">antiReplay</a> : TlsSession.anti_replay option,
    <a href="#fld-server_view.preferservercipherorder">preferServerCipherOrder</a> : bool,
    <a href="#fld-server_view.requireextendedmastersecret">requireExtendedMasterSecret</a> : bool,
    <a href="#fld-server_view.requireclosenotify">requireCloseNotify</a> : bool,
    <a href="#fld-server_view.recordsizelimit">recordSizeLimit</a> : int option,
    <a href="#fld-server_view.middleboxcompat">middleboxCompat</a> : bool,
    <a href="#fld-server_view.rng">rng</a> : CryptoRandom.source,
    <a href="#fld-server_view.clock">clock</a> : unit -&gt; DateTime.instant,
    <a href="#fld-server_view.keylog">keyLog</a> : (string -&gt; unit) option,
    <a href="#fld-server_view.limits">limits</a> : limits
  }
  type <a href="#type-client_config">client_config</a>
  type <a href="#type-server_config">server_config</a>
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-client">client</a> : {<a href="#fld-client.truststore">trustStore</a> : PkiTrustStore.store} -&gt; client_config
  val <a href="#val-clientsystem">clientSystem</a> : unit -&gt; client_config
  val <a href="#val-withclientversions">withClientVersions</a> : TlsTypes.version * TlsTypes.version -&gt; client_config -&gt; client_config
  val <a href="#val-withclienttls13only">withClientTls13Only</a> : client_config -&gt; client_config
  val <a href="#val-withclientsuites">withClientSuites</a> : TlsTypes.cipher_suite list -&gt; client_config -&gt; client_config
  val <a href="#val-withclientgroups">withClientGroups</a> : TlsTypes.named_group list -&gt; client_config -&gt; client_config
  val <a href="#val-withclientsigschemes">withClientSigSchemes</a> : TlsTypes.sig_scheme list -&gt; client_config -&gt; client_config
  val <a href="#val-withclientalpn">withClientAlpn</a> : string list -&gt; client_config -&gt; client_config
  val <a href="#val-withclientservername">withClientServerName</a> : string option -&gt; client_config -&gt; client_config
  val <a href="#val-withclientidentity">withClientIdentity</a> : Pki.tls_identity -&gt; client_config -&gt; client_config
  val <a href="#val-withclientidentityselector">withClientIdentitySelector</a> : (client_cert_request -&gt; Pki.tls_identity option) -&gt; client_config -&gt; client_config
  val <a href="#val-withclientsessioncache">withClientSessionCache</a> : TlsSession.client_cache option -&gt; client_config -&gt; client_config
  val <a href="#val-withclientearlydata">withClientEarlyData</a> : bool -&gt; client_config -&gt; client_config
  val <a href="#val-withclientocspstapling">withClientOcspStapling</a> : bool -&gt; client_config -&gt; client_config
  val <a href="#val-withclientct">withClientCt</a> : {<a href="#fld-withclientct.logs">logs</a> : PkiCt.ct_log list, <a href="#fld-withclientct.requirescts">requireScts</a> : int} -&gt; client_config -&gt; client_config
  val <a href="#val-withclientspkipins">withClientSpkiPins</a> : Word8Vector.vector list -&gt; client_config -&gt; client_config
  val <a href="#val-withclientrevocation">withClientRevocation</a> : {<a href="#fld-withclientrevocation.mode">mode</a> : PkiVerify.revocation_mode, <a href="#fld-withclientrevocation.crls">crls</a> : X509Crl.crl list} -&gt; client_config -&gt; client_config
  val <a href="#val-withclientrequireems">withClientRequireEms</a> : bool -&gt; client_config -&gt; client_config
  val <a href="#val-withclientrequireclosenotify">withClientRequireCloseNotify</a> : bool -&gt; client_config -&gt; client_config
  val <a href="#val-withclientverifier">withClientVerifier</a> : (verify_context -&gt; PkiVerify.verify_result) option -&gt; client_config -&gt; client_config
  val <a href="#val-withclientinsecureskipverify">withClientInsecureSkipVerify</a> : bool -&gt; client_config -&gt; client_config
  val <a href="#val-withclientrecordsizelimit">withClientRecordSizeLimit</a> : int option -&gt; client_config -&gt; client_config
  val <a href="#val-withclientmiddleboxcompat">withClientMiddleboxCompat</a> : bool -&gt; client_config -&gt; client_config
  val <a href="#val-withclientrng">withClientRng</a> : CryptoRandom.source -&gt; client_config -&gt; client_config
  val <a href="#val-withclientclock">withClientClock</a> : (unit -&gt; DateTime.instant) -&gt; client_config -&gt; client_config
  val <a href="#val-withclientkeylog">withClientKeyLog</a> : (string -&gt; unit) option -&gt; client_config -&gt; client_config
  val <a href="#val-withclientlimits">withClientLimits</a> : limits -&gt; client_config -&gt; client_config
  val <a href="#val-inspectclient">inspectClient</a> : client_config -&gt; client_view
  val <a href="#val-validateclient">validateClient</a> : client_config -&gt; unit
  val <a href="#val-staticidentity">staticIdentity</a> : Pki.tls_identity -&gt; server_identity
  val <a href="#val-snimap">sniMap</a> : {<a href="#fld-snimap.default">default</a> : server_identity option, <a href="#fld-snimap.hosts">hosts</a> : (string * server_identity) list} -&gt; (client_hello_info -&gt; server_identity option)
  val <a href="#val-server">server</a> : {<a href="#fld-server.identity">identity</a> : Pki.tls_identity} -&gt; server_config
  val <a href="#val-serverdynamic">serverDynamic</a> : {<a href="#fld-serverdynamic.selectidentity">selectIdentity</a> : client_hello_info -&gt; server_identity option} -&gt; server_config
  val <a href="#val-withserveridentity">withServerIdentity</a> : server_identity -&gt; server_config -&gt; server_config
  val <a href="#val-withserverversions">withServerVersions</a> : TlsTypes.version * TlsTypes.version -&gt; server_config -&gt; server_config
  val <a href="#val-withservertls13only">withServerTls13Only</a> : server_config -&gt; server_config
  val <a href="#val-withserversuites">withServerSuites</a> : TlsTypes.cipher_suite list -&gt; server_config -&gt; server_config
  val <a href="#val-withservergroups">withServerGroups</a> : TlsTypes.named_group list -&gt; server_config -&gt; server_config
  val <a href="#val-withserversigschemes">withServerSigSchemes</a> : TlsTypes.sig_scheme list -&gt; server_config -&gt; server_config
  val <a href="#val-withserveralpn">withServerAlpn</a> : string list -&gt; server_config -&gt; server_config
  val <a href="#val-withserveralpnselector">withServerAlpnSelector</a> : ({<a href="#fld-withserveralpnselector.servername">serverName</a> : string option, <a href="#fld-withserveralpnselector.offered">offered</a> : string list} -&gt; string option) option -&gt; server_config -&gt; server_config
  val <a href="#val-withserverrequirealpn">withServerRequireAlpn</a> : bool -&gt; server_config -&gt; server_config
  val <a href="#val-withserverclientauth">withServerClientAuth</a> : {
    <a href="#fld-withserverclientauth.mode">mode</a> : client_auth_mode,
    <a href="#fld-withserverclientauth.truststore">trustStore</a> : PkiTrustStore.store,
    <a href="#fld-withserverclientauth.canames">caNames</a> : PkiName.name list option
  } -&gt; server_config -&gt; server_config
  val <a href="#val-withserverclientverifier">withServerClientVerifier</a> : (verify_context -&gt; PkiVerify.verify_result) option -&gt; server_config -&gt; server_config
  val <a href="#val-withserverticketkeyring">withServerTicketKeyRing</a> : TlsSession.ticket_key_ring option -&gt; server_config -&gt; server_config
  val <a href="#val-withserversessiontickets">withServerSessionTickets</a> : int -&gt; server_config -&gt; server_config
  val <a href="#val-withserversessioncache">withServerSessionCache</a> : TlsSession.server_session_cache option -&gt; server_config -&gt; server_config
  val <a href="#val-withserverearlydata">withServerEarlyData</a> : {<a href="#fld-withserverearlydata.maxbytes">maxBytes</a> : int, <a href="#fld-withserverearlydata.antireplay">antiReplay</a> : TlsSession.anti_replay option} -&gt; server_config -&gt; server_config
  val <a href="#val-withserverprefercipherorder">withServerPreferCipherOrder</a> : bool -&gt; server_config -&gt; server_config
  val <a href="#val-withserverrequireems">withServerRequireEms</a> : bool -&gt; server_config -&gt; server_config
  val <a href="#val-withserverrequireclosenotify">withServerRequireCloseNotify</a> : bool -&gt; server_config -&gt; server_config
  val <a href="#val-withserverrecordsizelimit">withServerRecordSizeLimit</a> : int option -&gt; server_config -&gt; server_config
  val <a href="#val-withservermiddleboxcompat">withServerMiddleboxCompat</a> : bool -&gt; server_config -&gt; server_config
  val <a href="#val-withserverrng">withServerRng</a> : CryptoRandom.source -&gt; server_config -&gt; server_config
  val <a href="#val-withserverclock">withServerClock</a> : (unit -&gt; DateTime.instant) -&gt; server_config -&gt; server_config
  val <a href="#val-withserverkeylog">withServerKeyLog</a> : (string -&gt; unit) option -&gt; server_config -&gt; server_config
  val <a href="#val-withserverlimits">withServerLimits</a> : limits -&gt; server_config -&gt; server_config
  val <a href="#val-inspectserver">inspectServer</a> : server_config -&gt; server_view
  val <a href="#val-validateserver">validateServer</a> : server_config -&gt; unit
  val <a href="#val-keylogtofile">keyLogToFile</a> : string -&gt; (string -&gt; unit)
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxHandshakeBytes : int,
  maxCertChainBytes : int,
  maxCertChainLen : int,
  maxFragmentLen : int,
  maxEmptyRecords : int,
  maxSessionTickets : int,
  maxKeyUpdates : int,
  maxEarlyDataBytes : int,
  pkiLimits : PkiConfig.limits
}
```

Adversarial memory and protocol control-plane bounds enforced by [`TlsEngine`](../str/TlsEngine.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxhandshakebytes"></a>`maxHandshakeBytes` | `int` |  |
| <a name="fld-limits.maxcertchainbytes"></a>`maxCertChainBytes` | `int` |  |
| <a name="fld-limits.maxcertchainlen"></a>`maxCertChainLen` | `int` |  |
| <a name="fld-limits.maxfragmentlen"></a>`maxFragmentLen` | `int` |  |
| <a name="fld-limits.maxemptyrecords"></a>`maxEmptyRecords` | `int` |  |
| <a name="fld-limits.maxsessiontickets"></a>`maxSessionTickets` | `int` |  |
| <a name="fld-limits.maxkeyupdates"></a>`maxKeyUpdates` | `int` |  |
| <a name="fld-limits.maxearlydatabytes"></a>`maxEarlyDataBytes` | `int` |  |
| <a name="fld-limits.pkilimits"></a>`pkiLimits` | `PkiConfig.limits` |  |

### <a name="type-verify_context"></a>`verify_context`

```sml
type verify_context = {
  chain : X509.certificate list,
  serverName : string option,
  verifyTime : DateTime.instant,
  ocspResponse : Word8Vector.vector option,
  sctList : Word8Vector.vector option,
  trustStore : PkiTrustStore.store
}
```

Context supplied to custom certificate verification hooks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify_context.chain"></a>`chain` | `X509.certificate list` |  |
| <a name="fld-verify_context.servername"></a>`serverName` | `string option` |  |
| <a name="fld-verify_context.verifytime"></a>`verifyTime` | `DateTime.instant` |  |
| <a name="fld-verify_context.ocspresponse"></a>`ocspResponse` | `Word8Vector.vector option` |  |
| <a name="fld-verify_context.sctlist"></a>`sctList` | `Word8Vector.vector option` |  |
| <a name="fld-verify_context.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |

### <a name="type-client_cert_request"></a>`client_cert_request`

```sml
type client_cert_request = {
  certificateAuthorities : PkiName.name list,
  signatureSchemes : TlsTypes.sig_scheme list
}
```

Server `CertificateRequest` hints passed to a client's dynamic mTLS identity selector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_cert_request.certificateauthorities"></a>`certificateAuthorities` | `PkiName.name list` |  |
| <a name="fld-client_cert_request.signatureschemes"></a>`signatureSchemes` | `TlsTypes.sig_scheme list` |  |

### <a name="type-server_identity"></a>`server_identity`

```sml
type server_identity = {
  identity : Pki.tls_identity,
  ocspStaple : Word8Vector.vector option,
  sctList : Word8Vector.vector option
}
```

Server identity bundle (private key, certificate chain, and optional stapled OCSP/SCTs).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server_identity.identity"></a>`identity` | `Pki.tls_identity` |  |
| <a name="fld-server_identity.ocspstaple"></a>`ocspStaple` | `Word8Vector.vector option` |  |
| <a name="fld-server_identity.sctlist"></a>`sctList` | `Word8Vector.vector option` |  |

### <a name="type-client_hello_info"></a>`client_hello_info`

```sml
type client_hello_info = {
  serverName : string option,
  alpnProtocols : string list,
  supportedVersions : TlsTypes.version list,
  cipherSuites : Word16.word list,
  namedGroups : Word16.word list,
  signatureSchemes : Word16.word list
}
```

Parsed `ClientHello` summary handed to server SNI/ALPN identity selectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_hello_info.servername"></a>`serverName` | `string option` |  |
| <a name="fld-client_hello_info.alpnprotocols"></a>`alpnProtocols` | `string list` |  |
| <a name="fld-client_hello_info.supportedversions"></a>`supportedVersions` | `TlsTypes.version list` |  |
| <a name="fld-client_hello_info.ciphersuites"></a>`cipherSuites` | `Word16.word list` |  |
| <a name="fld-client_hello_info.namedgroups"></a>`namedGroups` | `Word16.word list` |  |
| <a name="fld-client_hello_info.signatureschemes"></a>`signatureSchemes` | `Word16.word list` |  |

### <a name="type-client_auth_mode"></a>`client_auth_mode`

```sml
datatype client_auth_mode =
    NoClientAuth
  | RequestClientCert
  | RequireAnyClientCert
  | VerifyClientCertIfGiven
  | RequireAndVerifyClientCert
```

Server mutual TLS (mTLS) client certificate enforcement policy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noclientauth"></a>`NoClientAuth` |  |  |
| <a name="con-requestclientcert"></a>`RequestClientCert` |  |  |
| <a name="con-requireanyclientcert"></a>`RequireAnyClientCert` |  |  |
| <a name="con-verifyclientcertifgiven"></a>`VerifyClientCertIfGiven` |  |  |
| <a name="con-requireandverifyclientcert"></a>`RequireAndVerifyClientCert` |  |  |

### <a name="type-client_view"></a>`client_view`

```sml
type client_view = {
  minVersion : TlsTypes.version,
  maxVersion : TlsTypes.version,
  cipherSuites : TlsTypes.cipher_suite list,
  namedGroups : TlsTypes.named_group list,
  signatureSchemes : TlsTypes.sig_scheme list,
  alpnProtocols : string list,
  serverName : string option,
  trustStore : PkiTrustStore.store,
  selectClientIdentity : client_cert_request -> Pki.tls_identity option,
  sessionCache : TlsSession.client_cache option,
  enableEarlyData : bool,
  requestOcspStaple : bool,
  requestSct : bool,
  ctLogs : PkiCt.ct_log list,
  requireCtScts : int,
  spkiPinsSha256 : Word8Vector.vector list,
  revocationMode : PkiVerify.revocation_mode,
  crls : X509Crl.crl list,
  allowCommonNameFallback : bool,
  minRsaBits : int,
  requireExtendedMasterSecret : bool,
  requireCloseNotify : bool,
  verifyCertificate : (verify_context -> PkiVerify.verify_result) option,
  insecureSkipVerify : bool,
  recordSizeLimit : int option,
  middleboxCompat : bool,
  rng : CryptoRandom.source,
  clock : unit -> DateTime.instant,
  keyLog : (string -> unit) option,
  limits : limits
}
```

Read-only view of all client configuration fields (for protocol engines and inspection).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_view.minversion"></a>`minVersion` | `TlsTypes.version` |  |
| <a name="fld-client_view.maxversion"></a>`maxVersion` | `TlsTypes.version` |  |
| <a name="fld-client_view.ciphersuites"></a>`cipherSuites` | `TlsTypes.cipher_suite list` |  |
| <a name="fld-client_view.namedgroups"></a>`namedGroups` | `TlsTypes.named_group list` |  |
| <a name="fld-client_view.signatureschemes"></a>`signatureSchemes` | `TlsTypes.sig_scheme list` |  |
| <a name="fld-client_view.alpnprotocols"></a>`alpnProtocols` | `string list` |  |
| <a name="fld-client_view.servername"></a>`serverName` | `string option` |  |
| <a name="fld-client_view.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-client_view.selectclientidentity"></a>`selectClientIdentity` | `client_cert_request -> Pki.tls_identity option` |  |
| <a name="fld-client_view.sessioncache"></a>`sessionCache` | `TlsSession.client_cache option` |  |
| <a name="fld-client_view.enableearlydata"></a>`enableEarlyData` | `bool` |  |
| <a name="fld-client_view.requestocspstaple"></a>`requestOcspStaple` | `bool` |  |
| <a name="fld-client_view.requestsct"></a>`requestSct` | `bool` |  |
| <a name="fld-client_view.ctlogs"></a>`ctLogs` | `PkiCt.ct_log list` |  |
| <a name="fld-client_view.requirectscts"></a>`requireCtScts` | `int` |  |
| <a name="fld-client_view.spkipinssha256"></a>`spkiPinsSha256` | `Word8Vector.vector list` |  |
| <a name="fld-client_view.revocationmode"></a>`revocationMode` | `PkiVerify.revocation_mode` |  |
| <a name="fld-client_view.crls"></a>`crls` | `X509Crl.crl list` |  |
| <a name="fld-client_view.allowcommonnamefallback"></a>`allowCommonNameFallback` | `bool` |  |
| <a name="fld-client_view.minrsabits"></a>`minRsaBits` | `int` |  |
| <a name="fld-client_view.requireextendedmastersecret"></a>`requireExtendedMasterSecret` | `bool` |  |
| <a name="fld-client_view.requireclosenotify"></a>`requireCloseNotify` | `bool` |  |
| <a name="fld-client_view.verifycertificate"></a>`verifyCertificate` | `(verify_context -> PkiVerify.verify_result) option` |  |
| <a name="fld-client_view.insecureskipverify"></a>`insecureSkipVerify` | `bool` |  |
| <a name="fld-client_view.recordsizelimit"></a>`recordSizeLimit` | `int option` |  |
| <a name="fld-client_view.middleboxcompat"></a>`middleboxCompat` | `bool` |  |
| <a name="fld-client_view.rng"></a>`rng` | `CryptoRandom.source` |  |
| <a name="fld-client_view.clock"></a>`clock` | `unit -> DateTime.instant` |  |
| <a name="fld-client_view.keylog"></a>`keyLog` | `(string -> unit) option` |  |
| <a name="fld-client_view.limits"></a>`limits` | `limits` |  |

### <a name="type-server_view"></a>`server_view`

```sml
type server_view = {
  minVersion : TlsTypes.version,
  maxVersion : TlsTypes.version,
  cipherSuites : TlsTypes.cipher_suite list,
  namedGroups : TlsTypes.named_group list,
  signatureSchemes : TlsTypes.sig_scheme list,
  selectIdentity : client_hello_info -> server_identity option,
  alpnProtocols : string list,
  selectAlpn : ({serverName : string option, offered : string list} -> string option) option,
  requireAlpn : bool,
  clientAuth : client_auth_mode,
  clientTrustStore : PkiTrustStore.store,
  clientCaNames : PkiName.name list option,
  verifyClientCertificate : (verify_context -> PkiVerify.verify_result) option,
  ticketKeyRing : TlsSession.ticket_key_ring option,
  sessionTicketsPerConn : int,
  sessionCache : TlsSession.server_session_cache option,
  maxEarlyDataBytes : int,
  antiReplay : TlsSession.anti_replay option,
  preferServerCipherOrder : bool,
  requireExtendedMasterSecret : bool,
  requireCloseNotify : bool,
  recordSizeLimit : int option,
  middleboxCompat : bool,
  rng : CryptoRandom.source,
  clock : unit -> DateTime.instant,
  keyLog : (string -> unit) option,
  limits : limits
}
```

Read-only view of all server configuration fields (for protocol engines and inspection).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server_view.minversion"></a>`minVersion` | `TlsTypes.version` |  |
| <a name="fld-server_view.maxversion"></a>`maxVersion` | `TlsTypes.version` |  |
| <a name="fld-server_view.ciphersuites"></a>`cipherSuites` | `TlsTypes.cipher_suite list` |  |
| <a name="fld-server_view.namedgroups"></a>`namedGroups` | `TlsTypes.named_group list` |  |
| <a name="fld-server_view.signatureschemes"></a>`signatureSchemes` | `TlsTypes.sig_scheme list` |  |
| <a name="fld-server_view.selectidentity"></a>`selectIdentity` | `client_hello_info -> server_identity option` |  |
| <a name="fld-server_view.alpnprotocols"></a>`alpnProtocols` | `string list` |  |
| <a name="fld-server_view.selectalpn"></a>`selectAlpn` | `({serverName : string option, offered : string list} -> string option) option` |  |
| <a name="fld-server_view.requirealpn"></a>`requireAlpn` | `bool` |  |
| <a name="fld-server_view.clientauth"></a>`clientAuth` | `client_auth_mode` |  |
| <a name="fld-server_view.clienttruststore"></a>`clientTrustStore` | `PkiTrustStore.store` |  |
| <a name="fld-server_view.clientcanames"></a>`clientCaNames` | `PkiName.name list option` |  |
| <a name="fld-server_view.verifyclientcertificate"></a>`verifyClientCertificate` | `(verify_context -> PkiVerify.verify_result) option` |  |
| <a name="fld-server_view.ticketkeyring"></a>`ticketKeyRing` | `TlsSession.ticket_key_ring option` |  |
| <a name="fld-server_view.sessionticketsperconn"></a>`sessionTicketsPerConn` | `int` |  |
| <a name="fld-server_view.sessioncache"></a>`sessionCache` | `TlsSession.server_session_cache option` |  |
| <a name="fld-server_view.maxearlydatabytes"></a>`maxEarlyDataBytes` | `int` |  |
| <a name="fld-server_view.antireplay"></a>`antiReplay` | `TlsSession.anti_replay option` |  |
| <a name="fld-server_view.preferservercipherorder"></a>`preferServerCipherOrder` | `bool` |  |
| <a name="fld-server_view.requireextendedmastersecret"></a>`requireExtendedMasterSecret` | `bool` |  |
| <a name="fld-server_view.requireclosenotify"></a>`requireCloseNotify` | `bool` |  |
| <a name="fld-server_view.recordsizelimit"></a>`recordSizeLimit` | `int option` |  |
| <a name="fld-server_view.middleboxcompat"></a>`middleboxCompat` | `bool` |  |
| <a name="fld-server_view.rng"></a>`rng` | `CryptoRandom.source` |  |
| <a name="fld-server_view.clock"></a>`clock` | `unit -> DateTime.instant` |  |
| <a name="fld-server_view.keylog"></a>`keyLog` | `(string -> unit) option` |  |
| <a name="fld-server_view.limits"></a>`limits` | `limits` |  |

### <a name="type-client_config"></a>`client_config`

```sml
type client_config
```

Opaque client TLS configuration.

### <a name="type-server_config"></a>`server_config`

```sml
type server_config
```

Opaque server TLS configuration.

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default safe adversarial DoS limits (64 KiB handshake/cert chain, 16 KiB fragments, 32 empty records, 8 tickets, 32 key updates).

**Example** `#maxFragmentLen TlsConfig.defaultLimits = 16384`

## Client Builders

### <a name="val-client"></a>`client`

```sml
val client : {trustStore : PkiTrustStore.store} -> client_config
```

`client {trustStore}` creates a secure default client configuration (TLS 1.2..1.3, WebPKI verification, OCSP stapling requested).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |

### <a name="val-clientsystem"></a>`clientSystem`

```sml
val clientSystem : unit -> client_config
```

`clientSystem ()` creates a client configuration using the host operating system's trusted root CAs (`PkiTrustStore.loadSystem ()`).

### <a name="val-withclientversions"></a>`withClientVersions`

```sml
val withClientVersions : TlsTypes.version * TlsTypes.version -> client_config -> client_config
```

`withClientVersions (minV, maxV) cfg` restricts the client's supported protocol version range.

### <a name="val-withclienttls13only"></a>`withClientTls13Only`

```sml
val withClientTls13Only : client_config -> client_config
```

`withClientTls13Only cfg` restricts the client strictly to TLS 1.3.

### <a name="val-withclientsuites"></a>`withClientSuites`

```sml
val withClientSuites : TlsTypes.cipher_suite list -> client_config -> client_config
```

`withClientSuites suites cfg` sets the client's offered cipher suite list.

### <a name="val-withclientgroups"></a>`withClientGroups`

```sml
val withClientGroups : TlsTypes.named_group list -> client_config -> client_config
```

`withClientGroups groups cfg` sets the client's offered `NamedGroup` preference order.

### <a name="val-withclientsigschemes"></a>`withClientSigSchemes`

```sml
val withClientSigSchemes : TlsTypes.sig_scheme list -> client_config -> client_config
```

`withClientSigSchemes schemes cfg` sets the client's offered `SignatureScheme` preference order.

### <a name="val-withclientalpn"></a>`withClientAlpn`

```sml
val withClientAlpn : string list -> client_config -> client_config
```

`withClientAlpn protos cfg` sets the client's ALPN protocol list (e.g. `["h2", "http/1.1"]`).

### <a name="val-withclientservername"></a>`withClientServerName`

```sml
val withClientServerName : string option -> client_config -> client_config
```

`withClientServerName sniOpt cfg` sets or clears an explicit SNI / verification server name override.

### <a name="val-withclientidentity"></a>`withClientIdentity`

```sml
val withClientIdentity : Pki.tls_identity -> client_config -> client_config
```

`withClientIdentity id cfg` configures a static mTLS client certificate and private key.

### <a name="val-withclientidentityselector"></a>`withClientIdentitySelector`

```sml
val withClientIdentitySelector : (client_cert_request -> Pki.tls_identity option) -> client_config -> client_config
```

`withClientIdentitySelector f cfg` configures a dynamic mTLS client certificate selector invoked on `CertificateRequest`.

### <a name="val-withclientsessioncache"></a>`withClientSessionCache`

```sml
val withClientSessionCache : TlsSession.client_cache option -> client_config -> client_config
```

`withClientSessionCache cacheOpt cfg` attaches or removes a resumable session ticket cache.

### <a name="val-withclientearlydata"></a>`withClientEarlyData`

```sml
val withClientEarlyData : bool -> client_config -> client_config
```

`withClientEarlyData enable cfg` enables or disables opt-in TLS 1.3 0-RTT early data (default `false`).

### <a name="val-withclientocspstapling"></a>`withClientOcspStapling`

```sml
val withClientOcspStapling : bool -> client_config -> client_config
```

`withClientOcspStapling req cfg` sets whether the client sends `status_request` (default `true`).

### <a name="val-withclientct"></a>`withClientCt`

```sml
val withClientCt : {logs : PkiCt.ct_log list, requireScts : int} -> client_config -> client_config
```

`withClientCt {logs, requireScts} cfg` configures Certificate Transparency log keys and minimum distinct valid SCT count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withclientct.logs"></a>`logs` | `PkiCt.ct_log list` |  |
| <a name="fld-withclientct.requirescts"></a>`requireScts` | `int` |  |

### <a name="val-withclientspkipins"></a>`withClientSpkiPins`

```sml
val withClientSpkiPins : Word8Vector.vector list -> client_config -> client_config
```

`withClientSpkiPins pins cfg` configures required SPKI SHA-256 certificate pins.

### <a name="val-withclientrevocation"></a>`withClientRevocation`

```sml
val withClientRevocation : {mode : PkiVerify.revocation_mode, crls : X509Crl.crl list} -> client_config -> client_config
```

`withClientRevocation {mode, crls} cfg` sets client revocation mode (`NoRevocation`, `StapledOcspOnly`, `SoftFail`, `HardFail`) and CRLs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withclientrevocation.mode"></a>`mode` | `PkiVerify.revocation_mode` |  |
| <a name="fld-withclientrevocation.crls"></a>`crls` | `X509Crl.crl list` |  |

### <a name="val-withclientrequireems"></a>`withClientRequireEms`

```sml
val withClientRequireEms : bool -> client_config -> client_config
```

`withClientRequireEms req cfg` sets whether TLS 1.2 Extended Master Secret (RFC 7627) is mandatory (default `true`).

### <a name="val-withclientrequireclosenotify"></a>`withClientRequireCloseNotify`

```sml
val withClientRequireCloseNotify : bool -> client_config -> client_config
```

`withClientRequireCloseNotify req cfg` sets whether peer EOF without `close_notify` raises `UnexpectedEof` (default `false`).

### <a name="val-withclientverifier"></a>`withClientVerifier`

```sml
val withClientVerifier : (verify_context -> PkiVerify.verify_result) option -> client_config -> client_config
```

`withClientVerifier fOpt cfg` sets a custom server certificate verification callback overriding default [`PkiVerify`](../../pki/str/PkiVerify.md).

### <a name="val-withclientinsecureskipverify"></a>`withClientInsecureSkipVerify`

```sml
val withClientInsecureSkipVerify : bool -> client_config -> client_config
```

`withClientInsecureSkipVerify skip cfg` disables server certificate verification (development and testing only; default `false`).

### <a name="val-withclientrecordsizelimit"></a>`withClientRecordSizeLimit`

```sml
val withClientRecordSizeLimit : int option -> client_config -> client_config
```

`withClientRecordSizeLimit limOpt cfg` configures RFC 8449 `record_size_limit` (`64..16384`).

### <a name="val-withclientmiddleboxcompat"></a>`withClientMiddleboxCompat`

```sml
val withClientMiddleboxCompat : bool -> client_config -> client_config
```

`withClientMiddleboxCompat compat cfg` enables or disables RFC 8446 Appendix D.4 middlebox compatibility (default `true`).

### <a name="val-withclientrng"></a>`withClientRng`

```sml
val withClientRng : CryptoRandom.source -> client_config -> client_config
```

`withClientRng rng cfg` sets the client's cryptographic randomness source (`OsRandom` or deterministic `Drbg`).

### <a name="val-withclientclock"></a>`withClientClock`

```sml
val withClientClock : (unit -> DateTime.instant) -> client_config -> client_config
```

`withClientClock clk cfg` sets the client's explicit UTC wall-clock source for certificate/OCSP/ticket validity.

### <a name="val-withclientkeylog"></a>`withClientKeyLog`

```sml
val withClientKeyLog : (string -> unit) option -> client_config -> client_config
```

`withClientKeyLog logOpt cfg` attaches an opt-in NSS `SSLKEYLOGFILE` diagnostic callback.

### <a name="val-withclientlimits"></a>`withClientLimits`

```sml
val withClientLimits : limits -> client_config -> client_config
```

`withClientLimits lim cfg` overrides the client's adversarial DoS bounds.

### <a name="val-inspectclient"></a>`inspectClient`

```sml
val inspectClient : client_config -> client_view
```

`inspectClient cfg` returns the read-only [`client_view`](#type-client_view) of `cfg`.

### <a name="val-validateclient"></a>`validateClient`

```sml
val validateClient : client_config -> unit
```

`validateClient cfg` checks `cfg` for invalid version ranges, empty suites/groups, or invalid limits.

**Raises** [`TlsError.Error`](../sig/TLS_ERROR.md#exn-error) (`InvalidConfig`) on configuration errors.

## Server Builders

### <a name="val-staticidentity"></a>`staticIdentity`

```sml
val staticIdentity : Pki.tls_identity -> server_identity
```

`staticIdentity id` wraps a [`Pki.tls_identity`](../../pki/sig/PKI.md#type-tls_identity) into a [`server_identity`](#type-server_identity) with no stapled OCSP or SCTs.

### <a name="val-snimap"></a>`sniMap`

```sml
val sniMap : {default : server_identity option, hosts : (string * server_identity) list} -> (client_hello_info -> server_identity option)
```

`sniMap {default, hosts}` builds an SNI selector mapping lowercase/IDN hostnames (and optional wildcard keys) to [`server_identity`](#type-server_identity) values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snimap.default"></a>`default` | `server_identity option` |  |
| <a name="fld-snimap.hosts"></a>`hosts` | `(string * server_identity) list` |  |

### <a name="val-server"></a>`server`

```sml
val server : {identity : Pki.tls_identity} -> server_config
```

`server {identity}` creates a secure default server configuration serving a single static [`Pki.tls_identity`](../../pki/sig/PKI.md#type-tls_identity).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server.identity"></a>`identity` | `Pki.tls_identity` |  |

### <a name="val-serverdynamic"></a>`serverDynamic`

```sml
val serverDynamic : {selectIdentity : client_hello_info -> server_identity option} -> server_config
```

`serverDynamic {selectIdentity}` creates a server configuration selecting identities dynamically per `ClientHello` (SNI/ALPN/ACME).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serverdynamic.selectidentity"></a>`selectIdentity` | `client_hello_info -> server_identity option` |  |

### <a name="val-withserveridentity"></a>`withServerIdentity`

```sml
val withServerIdentity : server_identity -> server_config -> server_config
```

`withServerIdentity id cfg` replaces the server's identity selector with a single [`server_identity`](#type-server_identity) (including optional OCSP staple / SCTs).

### <a name="val-withserverversions"></a>`withServerVersions`

```sml
val withServerVersions : TlsTypes.version * TlsTypes.version -> server_config -> server_config
```

`withServerVersions (minV, maxV) cfg` restricts the server's supported protocol version range.

### <a name="val-withservertls13only"></a>`withServerTls13Only`

```sml
val withServerTls13Only : server_config -> server_config
```

`withServerTls13Only cfg` restricts the server strictly to TLS 1.3.

### <a name="val-withserversuites"></a>`withServerSuites`

```sml
val withServerSuites : TlsTypes.cipher_suite list -> server_config -> server_config
```

`withServerSuites suites cfg` sets the server's supported cipher suite preference order.

### <a name="val-withservergroups"></a>`withServerGroups`

```sml
val withServerGroups : TlsTypes.named_group list -> server_config -> server_config
```

`withServerGroups groups cfg` sets the server's supported key-exchange groups.

### <a name="val-withserversigschemes"></a>`withServerSigSchemes`

```sml
val withServerSigSchemes : TlsTypes.sig_scheme list -> server_config -> server_config
```

`withServerSigSchemes schemes cfg` sets the server's supported signature schemes.

### <a name="val-withserveralpn"></a>`withServerAlpn`

```sml
val withServerAlpn : string list -> server_config -> server_config
```

`withServerAlpn protos cfg` sets the server's ordered ALPN protocol list (e.g. `["h2", "http/1.1"]`).

### <a name="val-withserveralpnselector"></a>`withServerAlpnSelector`

```sml
val withServerAlpnSelector : ({serverName : string option, offered : string list} -> string option) option -> server_config -> server_config
```

`withServerAlpnSelector fOpt cfg` installs a dynamic ALPN selection callback.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withserveralpnselector.servername"></a>`serverName` | `string option` |  |
| <a name="fld-withserveralpnselector.offered"></a>`offered` | `string list` |  |

### <a name="val-withserverrequirealpn"></a>`withServerRequireAlpn`

```sml
val withServerRequireAlpn : bool -> server_config -> server_config
```

`withServerRequireAlpn req cfg` causes the server to abort with `no_application_protocol` (120) when no ALPN matches.

### <a name="val-withserverclientauth"></a>`withServerClientAuth`

```sml
val withServerClientAuth : {
  mode : client_auth_mode,
  trustStore : PkiTrustStore.store,
  caNames : PkiName.name list option
} -> server_config -> server_config
```

`withServerClientAuth {mode, trustStore, caNames} cfg` configures mTLS client certificate authentication.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withserverclientauth.mode"></a>`mode` | `client_auth_mode` |  |
| <a name="fld-withserverclientauth.truststore"></a>`trustStore` | `PkiTrustStore.store` |  |
| <a name="fld-withserverclientauth.canames"></a>`caNames` | `PkiName.name list option` |  |

### <a name="val-withserverclientverifier"></a>`withServerClientVerifier`

```sml
val withServerClientVerifier : (verify_context -> PkiVerify.verify_result) option -> server_config -> server_config
```

`withServerClientVerifier fOpt cfg` overrides default mTLS client certificate verification.

### <a name="val-withserverticketkeyring"></a>`withServerTicketKeyRing`

```sml
val withServerTicketKeyRing : TlsSession.ticket_key_ring option -> server_config -> server_config
```

`withServerTicketKeyRing ringOpt cfg` configures the server's rotating stateless session ticket key ring.

### <a name="val-withserversessiontickets"></a>`withServerSessionTickets`

```sml
val withServerSessionTickets : int -> server_config -> server_config
```

`withServerSessionTickets n cfg` sets how many TLS 1.3 `NewSessionTicket` messages the server sends after handshake (`0..8`, default `2`).

### <a name="val-withserversessioncache"></a>`withServerSessionCache`

```sml
val withServerSessionCache : TlsSession.server_session_cache option -> server_config -> server_config
```

`withServerSessionCache cacheOpt cfg` attaches a server-side TLS 1.2 `session_id` cache.

### <a name="val-withserverearlydata"></a>`withServerEarlyData`

```sml
val withServerEarlyData : {maxBytes : int, antiReplay : TlsSession.anti_replay option} -> server_config -> server_config
```

`withServerEarlyData {maxBytes, antiReplay} cfg` enables opt-in server TLS 1.3 0-RTT early data with anti-replay protection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withserverearlydata.maxbytes"></a>`maxBytes` | `int` |  |
| <a name="fld-withserverearlydata.antireplay"></a>`antiReplay` | `TlsSession.anti_replay option` |  |

### <a name="val-withserverprefercipherorder"></a>`withServerPreferCipherOrder`

```sml
val withServerPreferCipherOrder : bool -> server_config -> server_config
```

`withServerPreferCipherOrder pref cfg` sets whether the server prefers its own cipher order over the client's (default `true`).

### <a name="val-withserverrequireems"></a>`withServerRequireEms`

```sml
val withServerRequireEms : bool -> server_config -> server_config
```

`withServerRequireEms req cfg` sets whether TLS 1.2 Extended Master Secret is mandatory (default `true`).

### <a name="val-withserverrequireclosenotify"></a>`withServerRequireCloseNotify`

```sml
val withServerRequireCloseNotify : bool -> server_config -> server_config
```

`withServerRequireCloseNotify req cfg` sets whether peer EOF without `close_notify` raises `UnexpectedEof` (default `false`).

### <a name="val-withserverrecordsizelimit"></a>`withServerRecordSizeLimit`

```sml
val withServerRecordSizeLimit : int option -> server_config -> server_config
```

`withServerRecordSizeLimit limOpt cfg` configures RFC 8449 `record_size_limit` (`64..16384`).

### <a name="val-withservermiddleboxcompat"></a>`withServerMiddleboxCompat`

```sml
val withServerMiddleboxCompat : bool -> server_config -> server_config
```

`withServerMiddleboxCompat compat cfg` enables or disables RFC 8446 Appendix D.4 dummy CCS emission (default `true`).

### <a name="val-withserverrng"></a>`withServerRng`

```sml
val withServerRng : CryptoRandom.source -> server_config -> server_config
```

`withServerRng rng cfg` sets the server's cryptographic randomness source.

### <a name="val-withserverclock"></a>`withServerClock`

```sml
val withServerClock : (unit -> DateTime.instant) -> server_config -> server_config
```

`withServerClock clk cfg` sets the server's explicit UTC wall-clock source.

### <a name="val-withserverkeylog"></a>`withServerKeyLog`

```sml
val withServerKeyLog : (string -> unit) option -> server_config -> server_config
```

`withServerKeyLog logOpt cfg` attaches an opt-in NSS `SSLKEYLOGFILE` diagnostic callback.

### <a name="val-withserverlimits"></a>`withServerLimits`

```sml
val withServerLimits : limits -> server_config -> server_config
```

`withServerLimits lim cfg` overrides the server's adversarial DoS bounds.

### <a name="val-inspectserver"></a>`inspectServer`

```sml
val inspectServer : server_config -> server_view
```

`inspectServer cfg` returns the read-only [`server_view`](#type-server_view) of `cfg`.

### <a name="val-validateserver"></a>`validateServer`

```sml
val validateServer : server_config -> unit
```

`validateServer cfg` checks `cfg` for invalid version ranges, empty suites/groups, or invalid limits.

**Raises** [`TlsError.Error`](../sig/TLS_ERROR.md#exn-error) (`InvalidConfig`) on configuration errors.

## Diagnostics

### <a name="val-keylogtofile"></a>`keyLogToFile`

```sml
val keyLogToFile : string -> (string -> unit)
```

`keyLogToFile path` returns a key-log callback appending NSS `SSLKEYLOGFILE` lines to `path`.

## See also

[`TLS_TYPES`](../sig/TLS_TYPES.md), [`TLS_SESSION`](../sig/TLS_SESSION.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), [`TLS`](../sig/TLS.md), [`TLS_LOOP`](../sig/TLS_LOOP.md)

---

<sub>Generated by runedoc from lib/tls/tls\_config\_sig.sml; do not edit.</sub>
