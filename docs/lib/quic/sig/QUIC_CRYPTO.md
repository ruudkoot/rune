# signature QUIC_CRYPTO

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC_CRYPTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_crypto\_sig.sml](../../../../lib/quic/quic_crypto_sig.sml) |

## Synopsis

```sml
signature QUIC_CRYPTO
structure QuicCrypto :> QUIC_CRYPTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuicCrypto`](../str/QuicCrypto.md) | QuicCrypto: RFC 9001 (QUIC v1) and RFC 9369 (QUIC v2) Initial secret, packet key/IV/HP derivation, 1-RTT key rotation (preserving HP per RFC 9001 section 6.1), AEAD sealing/opening, and Retry Integrity Tag. | [lib/quic/quic\_crypto.sml](../../../../lib/quic/quic_crypto.sml) |

RFC 9001 (QUIC-TLS v1) and RFC 9369 (QUIC v2) Initial secrets, packet
AEAD ciphers, header-protection masks, 1-RTT key updates, and Retry
Integrity Tag computation.

## Interface

<pre>
signature QUIC_CRYPTO =
sig
  type <a href="#type-packet_cipher">packet_cipher</a>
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
  val <a href="#val-rotatepacketcipher">rotatePacketCipher</a> : {
    <a href="#fld-rotatepacketcipher.version">version</a> : Word32.word,
    <a href="#fld-rotatepacketcipher.suite">suite</a> : TlsTypes.cipher_suite,
    <a href="#fld-rotatepacketcipher.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-rotatepacketcipher.keephpfrom">keepHpFrom</a> : packet_cipher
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

### <a name="type-packet_cipher"></a>`packet_cipher`

```sml
type packet_cipher
```

Pre-expanded QUIC per-encryption-level packet protection context (AEAD + header protection).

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

### <a name="val-headerprotectmask"></a>`headerProtectMask`

```sml
val headerProtectMask : {
  suite : TlsTypes.cipher_suite,
  hpKey : Word8Vector.vector,
  sample16 : Word8Vector.vector
} -> Word8Vector.vector
```

`headerProtectMask {suite, hpKey, sample16}` computes the 5-byte QUIC header-protection mask over 16-byte `sample16` using [`Aes.encryptBlock`](../../crypto/sig/AES.md#val-encryptblock) or [`ChaCha20.block`](../../crypto/sig/CHACHA20.md#val-block).

**Example** `Word8Vector.length (QuicCrypto.headerProtectMask {suite = TlsTypes.Tls13Aes128GcmSha256, hpKey = Word8Vector.tabulate (16, fn _ => 0w0), sample16 = Word8Vector.tabulate (16, fn _ => 0w0)}) = 5`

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

### <a name="val-rotatepacketcipher"></a>`rotatePacketCipher`

```sml
val rotatePacketCipher : {
  version : Word32.word,
  suite : TlsTypes.cipher_suite,
  secret : Word8Vector.vector,
  keepHpFrom : packet_cipher
} -> packet_cipher
```

`rotatePacketCipher {version, suite, secret, keepHpFrom}` builds the next 1-RTT AEAD cipher while keeping header-protection `hp` constant per RFC 9001 section 6.1.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotatepacketcipher.version"></a>`version` | `Word32.word` |  |
| <a name="fld-rotatepacketcipher.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-rotatepacketcipher.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-rotatepacketcipher.keephpfrom"></a>`keepHpFrom` | `packet_cipher` |  |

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

[`QUIC_PACKET`](../sig/QUIC_PACKET.md), [`QUIC_CONN`](../sig/QUIC_CONN.md), `TLS_QUIC`

---

<sub>Generated by runedoc from lib/quic/quic\_crypto\_sig.sml; do not edit.</sub>
