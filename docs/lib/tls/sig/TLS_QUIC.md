# signature TLS_QUIC

[Transport Layer Security](../README.md) &rsaquo; Protocols &rsaquo; **TLS_QUIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_quic\_sig.sml](../../../../lib/tls/tls_quic_sig.sml) |

## Synopsis

```sml
signature TLS_QUIC
structure TlsQuic :> TLS_QUIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsQuic`](../str/TlsQuic.md) | TlsQuic: RFC 9001 (QUIC v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake adapter reusing TlsHs13 over per-encryption-level CRYPTO frames, plus Initial/packet/ key-update/Retry Integrity Tag/pre-expanded packet cipher derivation (docs/plans/lib/tls.md, M7; docs/plans/lib/http.md, M1). | [lib/tls/tls\_quic.sml](../../../../lib/tls/tls_quic.sml) |

RFC 9001 (QUIC-TLS v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake engine over
QUIC `CRYPTO` frames, plus Initial secret, packet key/IV, and AES/ChaCha20
header-protection mask derivation for future HTTP/3 and QUIC stacks.

## Contents

[RFC 9001 &amp; RFC 9369 Key and Header-Protection Derivation](#rfc-9001--rfc-9369-key-and-header-protection-derivation)

## Interface

<pre>
signature TLS_QUIC =
sig
  datatype <a href="#type-enc_level">enc_level</a> = <a href="#con-initial">Initial</a> | <a href="#con-earlydata">EarlyData</a> | <a href="#con-handshake">Handshake</a> | <a href="#con-application">Application</a>
  datatype <a href="#type-quic_event">quic_event</a> =
      <a href="#con-cryptodata">CryptoData</a> of enc_level * Word8Vector.vector
    | <a href="#con-writesecret">WriteSecret</a> of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | <a href="#con-readsecret">ReadSecret</a> of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | <a href="#con-handshakecomplete">HandshakeComplete</a> of TlsTypes.connection_info
    | <a href="#con-alert">Alert</a> of TlsError.alert_description
  type <a href="#type-quic_engine">quic_engine</a>
  val <a href="#val-quicversion1">quicVersion1</a> : Word32.word
  val <a href="#val-quicversion2">quicVersion2</a> : Word32.word
  val <a href="#val-newclient">newClient</a> : TlsConfig.client_config * {<a href="#fld-newclient.host">host</a> : string option, <a href="#fld-newclient.transportparams">transportParams</a> : Word8Vector.vector} -&gt; quic_engine
  val <a href="#val-newserver">newServer</a> : TlsConfig.server_config * {<a href="#fld-newserver.transportparams">transportParams</a> : Word8Vector.vector} -&gt; quic_engine
  val <a href="#val-feedcrypto">feedCrypto</a> : quic_engine * enc_level * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-pollevents">pollEvents</a> : quic_engine -&gt; quic_event list
  val <a href="#val-peertransportparams">peerTransportParams</a> : quic_engine -&gt; Word8Vector.vector option
  val <a href="#val-connectioninfo">connectionInfo</a> : quic_engine -&gt; TlsTypes.connection_info option
  val <a href="#val-exportkeyingmaterial">exportKeyingMaterial</a> : quic_engine * {<a href="#fld-exportkeyingmaterial.label">label</a> : string, <a href="#fld-exportkeyingmaterial.context">context</a> : Word8Vector.vector option, <a href="#fld-exportkeyingmaterial.length">length</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-deriveinitialsecrets">deriveInitialSecrets</a> : {<a href="#fld-deriveinitialsecrets.version">version</a> : Word32.word, <a href="#fld-deriveinitialsecrets.dcid">dcid</a> : Word8Vector.vector} -&gt; {
    clientInitialSecret : Word8Vector.vector,
    serverInitialSecret : Word8Vector.vector
  }
  val <a href="#val-derivepacketkeys">derivePacketKeys</a> : {
    <a href="#fld-derivepacketkeys.version">version</a> : Word32.word,
    <a href="#fld-derivepacketkeys.suite">suite</a> : TlsTypes.cipher_suite,
    <a href="#fld-derivepacketkeys.secret">secret</a> : Word8Vector.vector
  } -&gt; {
    key : Word8Vector.vector,
    iv : Word8Vector.vector,
    hp : Word8Vector.vector
  }
  type <a href="#type-packet_cipher">packet_cipher</a>
  val <a href="#val-headerprotectmask">headerProtectMask</a> : {
    <a href="#fld-headerprotectmask.suite">suite</a> : TlsTypes.cipher_suite,
    <a href="#fld-headerprotectmask.hpkey">hpKey</a> : Word8Vector.vector,
    <a href="#fld-headerprotectmask.sample16">sample16</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-nextpacketsecret">nextPacketSecret</a> : {
    <a href="#fld-nextpacketsecret.version">version</a> : Word32.word,
    <a href="#fld-nextpacketsecret.suite">suite</a> : TlsTypes.cipher_suite,
    <a href="#fld-nextpacketsecret.secret">secret</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-retryintegritytag">retryIntegrityTag</a> : {
    <a href="#fld-retryintegritytag.version">version</a> : Word32.word,
    <a href="#fld-retryintegritytag.origdcid">origDcid</a> : Word8Vector.vector,
    <a href="#fld-retryintegritytag.retrypacketwithouttag">retryPacketWithoutTag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-preparepacketcipher">preparePacketCipher</a> : {
    <a href="#fld-preparepacketcipher.version">version</a> : Word32.word,
    <a href="#fld-preparepacketcipher.suite">suite</a> : TlsTypes.cipher_suite,
    <a href="#fld-preparepacketcipher.secret">secret</a> : Word8Vector.vector
  } -&gt; packet_cipher
  val <a href="#val-sealpacket">sealPacket</a> : packet_cipher * {
    <a href="#fld-sealpacket.packetnumber">packetNumber</a> : Word64.word,
    <a href="#fld-sealpacket.header">header</a> : Word8Vector.vector,
    <a href="#fld-sealpacket.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-openpacket">openPacket</a> : packet_cipher * {
    <a href="#fld-openpacket.packetnumber">packetNumber</a> : Word64.word,
    <a href="#fld-openpacket.header">header</a> : Word8Vector.vector,
    <a href="#fld-openpacket.ciphertextandtag">ciphertextAndTag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector option
  val <a href="#val-packethpmask">packetHpMask</a> : packet_cipher * Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

### <a name="type-enc_level"></a>`enc_level`

```sml
datatype enc_level = Initial | EarlyData | Handshake | Application
```

QUIC packet number space / encryption level (RFC 9001 section 2.1).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-initial"></a>`Initial` |  |  |
| <a name="con-earlydata"></a>`EarlyData` |  |  |
| <a name="con-handshake"></a>`Handshake` |  |  |
| <a name="con-application"></a>`Application` |  |  |

### <a name="type-quic_event"></a>`quic_event`

```sml
datatype quic_event =
    CryptoData of enc_level * Word8Vector.vector
  | WriteSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
  | ReadSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
  | HandshakeComplete of TlsTypes.connection_info
  | Alert of TlsError.alert_description
```

Events produced by the sans-I/O QUIC-TLS handshake engine.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cryptodata"></a>`CryptoData` | `enc_level * Word8Vector.vector` |  |
| <a name="con-writesecret"></a>`WriteSecret` | `enc_level * TlsTypes.cipher_suite * Word8Vector.vector` |  |
| <a name="con-readsecret"></a>`ReadSecret` | `enc_level * TlsTypes.cipher_suite * Word8Vector.vector` |  |
| <a name="con-handshakecomplete"></a>`HandshakeComplete` | `TlsTypes.connection_info` |  |
| <a name="con-alert"></a>`Alert` | `TlsError.alert_description` |  |

### <a name="type-quic_engine"></a>`quic_engine`

```sml
type quic_engine
```

Mutable sans-I/O RFC 9001 QUIC-TLS handshake engine.

### <a name="val-quicversion1"></a>`quicVersion1`

```sml
val quicVersion1 : Word32.word
```

QUIC version 1 wire identifier (`0x00000001`, RFC 9000 / RFC 9001).

### <a name="val-quicversion2"></a>`quicVersion2`

```sml
val quicVersion2 : Word32.word
```

QUIC version 2 wire identifier (`0x6b3343cf`, RFC 9369).

### <a name="val-newclient"></a>`newClient`

```sml
val newClient : TlsConfig.client_config * {host : string option, transportParams : Word8Vector.vector} -> quic_engine
```

`newClient (cfg, {host, transportParams})` creates a QUIC-TLS client engine carrying `quic_transport_parameters` (`0x0039`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newclient.host"></a>`host` | `string option` |  |
| <a name="fld-newclient.transportparams"></a>`transportParams` | `Word8Vector.vector` |  |

### <a name="val-newserver"></a>`newServer`

```sml
val newServer : TlsConfig.server_config * {transportParams : Word8Vector.vector} -> quic_engine
```

`newServer (cfg, {transportParams})` creates a QUIC-TLS server engine carrying `quic_transport_parameters` (`0x0039`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newserver.transportparams"></a>`transportParams` | `Word8Vector.vector` |  |

### <a name="val-feedcrypto"></a>`feedCrypto`

```sml
val feedCrypto : quic_engine * enc_level * Word8VectorSlice.slice -> unit
```

`feedCrypto (q, level, slice)` feeds incoming QUIC `CRYPTO` frame bytes at encryption level `level`.

### <a name="val-pollevents"></a>`pollEvents`

```sml
val pollEvents : quic_engine -> quic_event list
```

`pollEvents q` drains all queued [`quic_event`](#type-quic_event) values produced since the last poll.

### <a name="val-peertransportparams"></a>`peerTransportParams`

```sml
val peerTransportParams : quic_engine -> Word8Vector.vector option
```

`peerTransportParams q` returns the peer's raw `quic_transport_parameters` extension bytes once received.

### <a name="val-connectioninfo"></a>`connectionInfo`

```sml
val connectionInfo : quic_engine -> TlsTypes.connection_info option
```

`connectionInfo q` returns `SOME info` once the QUIC-TLS handshake completes.

### <a name="val-exportkeyingmaterial"></a>`exportKeyingMaterial`

```sml
val exportKeyingMaterial : quic_engine * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
```

`exportKeyingMaterial (q, spec)` derives RFC 8446 section 7.5 exporter keying material once established.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportkeyingmaterial.label"></a>`label` | `string` |  |
| <a name="fld-exportkeyingmaterial.context"></a>`context` | `Word8Vector.vector option` |  |
| <a name="fld-exportkeyingmaterial.length"></a>`length` | `int` |  |

## RFC 9001 &amp; RFC 9369 Key and Header-Protection Derivation

### <a name="val-deriveinitialsecrets"></a>`deriveInitialSecrets`

```sml
val deriveInitialSecrets : {version : Word32.word, dcid : Word8Vector.vector} -> {
  clientInitialSecret : Word8Vector.vector,
  serverInitialSecret : Word8Vector.vector
}
```

`deriveInitialSecrets {version, dcid}` derives `{clientInitialSecret, serverInitialSecret}` from destination connection ID `dcid` for QUIC v1 or v2.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deriveinitialsecrets.version"></a>`version` | `Word32.word` |  |
| <a name="fld-deriveinitialsecrets.dcid"></a>`dcid` | `Word8Vector.vector` |  |

### <a name="val-derivepacketkeys"></a>`derivePacketKeys`

```sml
val derivePacketKeys : {
  version : Word32.word,
  suite : TlsTypes.cipher_suite,
  secret : Word8Vector.vector
} -> {
  key : Word8Vector.vector,
  iv : Word8Vector.vector,
  hp : Word8Vector.vector
}
```

`derivePacketKeys {version, suite, secret}` derives QUIC packet `{key, iv, hp}` (`"quic key"`/`"quic iv"`/`"quic hp"`, or `"quicv2 ..."` for v2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivepacketkeys.version"></a>`version` | `Word32.word` |  |
| <a name="fld-derivepacketkeys.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-derivepacketkeys.secret"></a>`secret` | `Word8Vector.vector` |  |

### <a name="type-packet_cipher"></a>`packet_cipher`

```sml
type packet_cipher
```

Pre-expanded QUIC per-encryption-level packet protection context (AEAD + header protection).

### <a name="val-headerprotectmask"></a>`headerProtectMask`

```sml
val headerProtectMask : {
  suite : TlsTypes.cipher_suite,
  hpKey : Word8Vector.vector,
  sample16 : Word8Vector.vector
} -> Word8Vector.vector
```

`headerProtectMask {suite, hpKey, sample16}` computes the 5-byte QUIC header-protection mask over 16-byte `sample16` using [`Aes.encryptBlock`](../../crypto/sig/AES.md#val-encryptblock) or [`ChaCha20.block`](../../crypto/sig/CHACHA20.md#val-block).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-headerprotectmask.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-headerprotectmask.hpkey"></a>`hpKey` | `Word8Vector.vector` |  |
| <a name="fld-headerprotectmask.sample16"></a>`sample16` | `Word8Vector.vector` |  |

### <a name="val-nextpacketsecret"></a>`nextPacketSecret`

```sml
val nextPacketSecret : {
  version : Word32.word,
  suite : TlsTypes.cipher_suite,
  secret : Word8Vector.vector
} -> Word8Vector.vector
```

`nextPacketSecret {version, suite, secret}` derives the next 1-RTT QUIC key-update secret (`"quic ku"` for v1, `"quicv2 ku"` for v2, RFC 9001 section 6.1).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nextpacketsecret.version"></a>`version` | `Word32.word` |  |
| <a name="fld-nextpacketsecret.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-nextpacketsecret.secret"></a>`secret` | `Word8Vector.vector` |  |

### <a name="val-retryintegritytag"></a>`retryIntegrityTag`

```sml
val retryIntegrityTag : {
  version : Word32.word,
  origDcid : Word8Vector.vector,
  retryPacketWithoutTag : Word8Vector.vector
} -> Word8Vector.vector
```

`retryIntegrityTag {version, origDcid, retryPacketWithoutTag}` computes the 16-byte RFC 9001 section 5.8 / RFC 9369 section 3.3.3 Retry Integrity Tag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-retryintegritytag.version"></a>`version` | `Word32.word` |  |
| <a name="fld-retryintegritytag.origdcid"></a>`origDcid` | `Word8Vector.vector` |  |
| <a name="fld-retryintegritytag.retrypacketwithouttag"></a>`retryPacketWithoutTag` | `Word8Vector.vector` |  |

### <a name="val-preparepacketcipher"></a>`preparePacketCipher`

```sml
val preparePacketCipher : {
  version : Word32.word,
  suite : TlsTypes.cipher_suite,
  secret : Word8Vector.vector
} -> packet_cipher
```

`preparePacketCipher {version, suite, secret}` pre-expands packet AEAD ([`CryptoAead.ctx`](../../crypto/sig/CRYPTO_AEAD.md#type-ctx)) and header-protection key schedules once per key phase.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-preparepacketcipher.version"></a>`version` | `Word32.word` |  |
| <a name="fld-preparepacketcipher.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-preparepacketcipher.secret"></a>`secret` | `Word8Vector.vector` |  |

### <a name="val-sealpacket"></a>`sealPacket`

```sml
val sealPacket : packet_cipher * {
  packetNumber : Word64.word,
  header : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> Word8Vector.vector
```

`sealPacket (c, {packetNumber, header, plaintext})` encrypts and authenticates a QUIC packet payload returning `ciphertext || tag`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sealpacket.packetnumber"></a>`packetNumber` | `Word64.word` |  |
| <a name="fld-sealpacket.header"></a>`header` | `Word8Vector.vector` |  |
| <a name="fld-sealpacket.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-openpacket"></a>`openPacket`

```sml
val openPacket : packet_cipher * {
  packetNumber : Word64.word,
  header : Word8Vector.vector,
  ciphertextAndTag : Word8Vector.vector
} -> Word8Vector.vector option
```

`openPacket (c, {packetNumber, header, ciphertextAndTag})` verifies the AEAD tag and decrypts a QUIC packet payload, returning [`NONE`](../../net/sig/NET_DEADLINE.md#val-never) on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openpacket.packetnumber"></a>`packetNumber` | `Word64.word` |  |
| <a name="fld-openpacket.header"></a>`header` | `Word8Vector.vector` |  |
| <a name="fld-openpacket.ciphertextandtag"></a>`ciphertextAndTag` | `Word8Vector.vector` |  |

### <a name="val-packethpmask"></a>`packetHpMask`

```sml
val packetHpMask : packet_cipher * Word8Vector.vector -> Word8Vector.vector
```

`packetHpMask (c, sample16)` computes the 5-byte QUIC header-protection mask using pre-expanded key schedules on `c`.

## See also

[`TLS_ENGINE`](../sig/TLS_ENGINE.md), [`TLS_KEY_SCHEDULE`](../sig/TLS_KEY_SCHEDULE.md), [`TLS_CONFIG`](../sig/TLS_CONFIG.md)

---

<sub>Generated by runedoc from lib/tls/tls\_quic\_sig.sml; do not edit.</sub>
