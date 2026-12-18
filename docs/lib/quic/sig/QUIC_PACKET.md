# signature QUIC_PACKET

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC_PACKET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_packet\_sig.sml](../../../../lib/quic/quic_packet_sig.sml) |

## Synopsis

```sml
signature QUIC_PACKET
structure QuicPacket :> QUIC_PACKET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuicPacket`](../str/QuicPacket.md) | QuicPacket: QUIC v1 and v2 long/short packet encoding, RFC 9000 Appendix A packet number reconstruction, RFC 9001 header protection + AEAD sealing and opening, coalesced datagram splitting, Version Negotiation, and Retry Integrity Tags (docs/plans/lib/http.md, M2). | [lib/quic/quic\_packet.sml](../../../../lib/quic/quic_packet.sml) |

RFC 9000, RFC 9001, and RFC 9369 QUIC v1/v2 packet headers, packet number
encoding/reconstruction, AEAD + header protection sealing/opening, coalesced
datagram splitting, Version Negotiation, and Retry Integrity Tags.

## Interface

<pre>
signature QUIC_PACKET =
sig
  datatype <a href="#type-packet_type">packet_type</a> = <a href="#con-initial">Initial</a> | <a href="#con-zerortt">ZeroRtt</a> | <a href="#con-handshake">Handshake</a> | <a href="#con-retry">Retry</a> | <a href="#con-versionnegotiation">VersionNegotiation</a> | <a href="#con-short">Short</a>
  type <a href="#type-header_peek">header_peek</a> = {
    <a href="#fld-header_peek.pkttype">pktType</a> : packet_type,
    <a href="#fld-header_peek.version">version</a> : Word32.word option,
    <a href="#fld-header_peek.dcid">dcid</a> : Word8Vector.vector,
    <a href="#fld-header_peek.scid">scid</a> : Word8Vector.vector option,
    <a href="#fld-header_peek.token">token</a> : Word8Vector.vector option,
    <a href="#fld-header_peek.pnoffset">pnOffset</a> : int,
    <a href="#fld-header_peek.payloadend">payloadEnd</a> : int
  }
  type <a href="#type-opened_packet">opened_packet</a> = {
    <a href="#fld-opened_packet.pkttype">pktType</a> : packet_type,
    <a href="#fld-opened_packet.version">version</a> : Word32.word option,
    <a href="#fld-opened_packet.dcid">dcid</a> : Word8Vector.vector,
    <a href="#fld-opened_packet.scid">scid</a> : Word8Vector.vector option,
    <a href="#fld-opened_packet.token">token</a> : Word8Vector.vector option,
    <a href="#fld-opened_packet.packetnumber">packetNumber</a> : IntInf.int,
    <a href="#fld-opened_packet.keyphase">keyPhase</a> : bool,
    <a href="#fld-opened_packet.spinbit">spinBit</a> : bool,
    <a href="#fld-opened_packet.payload">payload</a> : Word8Vector.vector
  }
  val <a href="#val-encodepacketnumber">encodePacketNumber</a> : {<a href="#fld-encodepacketnumber.pn">pn</a> : IntInf.int, <a href="#fld-encodepacketnumber.largestacked">largestAcked</a> : IntInf.int option} -&gt; Word32.word * int
  val <a href="#val-reconstructpacketnumber">reconstructPacketNumber</a> : {<a href="#fld-reconstructpacketnumber.largestpn">largestPn</a> : IntInf.int, <a href="#fld-reconstructpacketnumber.truncatedpn">truncatedPn</a> : Word32.word, <a href="#fld-reconstructpacketnumber.pnlen">pnLen</a> : int} -&gt; IntInf.int
  val <a href="#val-peekheader">peekHeader</a> : {<a href="#fld-peekheader.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-peekheader.shortdcidlen">shortDcidLen</a> : int} -&gt; header_peek option
  val <a href="#val-splitcoalesceddatagram">splitCoalescedDatagram</a> : {<a href="#fld-splitcoalesceddatagram.datagram">datagram</a> : Word8Vector.vector, <a href="#fld-splitcoalesceddatagram.shortdcidlen">shortDcidLen</a> : int} -&gt; Word8Vector.vector list
  val <a href="#val-sealprotectedpacket">sealProtectedPacket</a> : {
    <a href="#fld-sealprotectedpacket.cipher">cipher</a> : QuicCrypto.packet_cipher,
    <a href="#fld-sealprotectedpacket.pkttype">pktType</a> : packet_type,
    <a href="#fld-sealprotectedpacket.version">version</a> : Word32.word,
    <a href="#fld-sealprotectedpacket.dcid">dcid</a> : Word8Vector.vector,
    <a href="#fld-sealprotectedpacket.scid">scid</a> : Word8Vector.vector,
    <a href="#fld-sealprotectedpacket.token">token</a> : Word8Vector.vector,
    <a href="#fld-sealprotectedpacket.packetnumber">packetNumber</a> : IntInf.int,
    <a href="#fld-sealprotectedpacket.largestacked">largestAcked</a> : IntInf.int option,
    <a href="#fld-sealprotectedpacket.keyphase">keyPhase</a> : bool,
    <a href="#fld-sealprotectedpacket.spinbit">spinBit</a> : bool,
    <a href="#fld-sealprotectedpacket.payload">payload</a> : Word8Vector.vector,
    <a href="#fld-sealprotectedpacket.mintotalsize">minTotalSize</a> : int option
  } -&gt; Word8Vector.vector
  val <a href="#val-peekunprotectedkeyphase">peekUnprotectedKeyPhase</a> : {
    <a href="#fld-peekunprotectedkeyphase.cipher">cipher</a> : QuicCrypto.packet_cipher,
    <a href="#fld-peekunprotectedkeyphase.bytes">bytes</a> : Word8Vector.vector,
    <a href="#fld-peekunprotectedkeyphase.shortdcidlen">shortDcidLen</a> : int
  } -&gt; bool option
  val <a href="#val-openprotectedpacket">openProtectedPacket</a> : {
    <a href="#fld-openprotectedpacket.cipher">cipher</a> : QuicCrypto.packet_cipher,
    <a href="#fld-openprotectedpacket.bytes">bytes</a> : Word8Vector.vector,
    <a href="#fld-openprotectedpacket.shortdcidlen">shortDcidLen</a> : int,
    <a href="#fld-openprotectedpacket.largestpn">largestPn</a> : IntInf.int option
  } -&gt; opened_packet option
  val <a href="#val-encodeversionnegotiation">encodeVersionNegotiation</a> : {
    <a href="#fld-encodeversionnegotiation.dcid">dcid</a> : Word8Vector.vector,
    <a href="#fld-encodeversionnegotiation.scid">scid</a> : Word8Vector.vector,
    <a href="#fld-encodeversionnegotiation.versions">versions</a> : Word32.word list
  } -&gt; Word8Vector.vector
  val <a href="#val-decodeversionnegotiation">decodeVersionNegotiation</a> : Word8Vector.vector -&gt; {
    <a href="#fld-decodeversionnegotiation.dcid">dcid</a> : Word8Vector.vector,
    <a href="#fld-decodeversionnegotiation.scid">scid</a> : Word8Vector.vector,
    <a href="#fld-decodeversionnegotiation.versions">versions</a> : Word32.word list
  } option
  val <a href="#val-encoderetry">encodeRetry</a> : {
    <a href="#fld-encoderetry.version">version</a> : Word32.word,
    <a href="#fld-encoderetry.dcid">dcid</a> : Word8Vector.vector,
    <a href="#fld-encoderetry.scid">scid</a> : Word8Vector.vector,
    <a href="#fld-encoderetry.origdcid">origDcid</a> : Word8Vector.vector,
    <a href="#fld-encoderetry.token">token</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-verifyretry">verifyRetry</a> : {
    <a href="#fld-verifyretry.bytes">bytes</a> : Word8Vector.vector,
    <a href="#fld-verifyretry.origdcid">origDcid</a> : Word8Vector.vector
  } -&gt; {
    version : Word32.word,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector,
    token : Word8Vector.vector
  } option
end
</pre>

### <a name="type-packet_type"></a>`packet_type`

```sml
datatype packet_type = Initial | ZeroRtt | Handshake | Retry | VersionNegotiation | Short
```

QUIC packet kind (RFC 9000 section 17 &amp; RFC 9369 section 3.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-initial"></a>`Initial` |  |  |
| <a name="con-zerortt"></a>`ZeroRtt` |  |  |
| <a name="con-handshake"></a>`Handshake` |  |  |
| <a name="con-retry"></a>`Retry` |  |  |
| <a name="con-versionnegotiation"></a>`VersionNegotiation` |  |  |
| <a name="con-short"></a>`Short` |  |  |

### <a name="type-header_peek"></a>`header_peek`

```sml
type header_peek = {
  pktType : packet_type,
  version : Word32.word option,
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector option,
  token : Word8Vector.vector option,
  pnOffset : int,
  payloadEnd : int
}
```

Unprotected header metadata peeked from a raw QUIC packet prior to decryption.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_peek.pkttype"></a>`pktType` | `packet_type` |  |
| <a name="fld-header_peek.version"></a>`version` | `Word32.word option` |  |
| <a name="fld-header_peek.dcid"></a>`dcid` | `Word8Vector.vector` |  |
| <a name="fld-header_peek.scid"></a>`scid` | `Word8Vector.vector option` |  |
| <a name="fld-header_peek.token"></a>`token` | `Word8Vector.vector option` |  |
| <a name="fld-header_peek.pnoffset"></a>`pnOffset` | `int` |  |
| <a name="fld-header_peek.payloadend"></a>`payloadEnd` | `int` |  |

### <a name="type-opened_packet"></a>`opened_packet`

```sml
type opened_packet = {
  pktType : packet_type,
  version : Word32.word option,
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector option,
  token : Word8Vector.vector option,
  packetNumber : IntInf.int,
  keyPhase : bool,
  spinBit : bool,
  payload : Word8Vector.vector
}
```

Decrypted and header-unprotected QUIC packet.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opened_packet.pkttype"></a>`pktType` | `packet_type` |  |
| <a name="fld-opened_packet.version"></a>`version` | `Word32.word option` |  |
| <a name="fld-opened_packet.dcid"></a>`dcid` | `Word8Vector.vector` |  |
| <a name="fld-opened_packet.scid"></a>`scid` | `Word8Vector.vector option` |  |
| <a name="fld-opened_packet.token"></a>`token` | `Word8Vector.vector option` |  |
| <a name="fld-opened_packet.packetnumber"></a>`packetNumber` | `IntInf.int` |  |
| <a name="fld-opened_packet.keyphase"></a>`keyPhase` | `bool` |  |
| <a name="fld-opened_packet.spinbit"></a>`spinBit` | `bool` |  |
| <a name="fld-opened_packet.payload"></a>`payload` | `Word8Vector.vector` |  |

### <a name="val-encodepacketnumber"></a>`encodePacketNumber`

```sml
val encodePacketNumber : {pn : IntInf.int, largestAcked : IntInf.int option} -> Word32.word * int
```

`encodePacketNumber {pn, largestAcked}` computes minimal RFC 9000 Appendix A.2 `(truncatedPn, pnLen)` in `1..4` bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepacketnumber.pn"></a>`pn` | `IntInf.int` |  |
| <a name="fld-encodepacketnumber.largestacked"></a>`largestAcked` | `IntInf.int option` |  |

### <a name="val-reconstructpacketnumber"></a>`reconstructPacketNumber`

```sml
val reconstructPacketNumber : {largestPn : IntInf.int, truncatedPn : Word32.word, pnLen : int} -> IntInf.int
```

`reconstructPacketNumber {largestPn, truncatedPn, pnLen}` implements RFC 9000 Appendix A.3 packet number reconstruction.

**Example** `QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 0xa82f30ea, truncatedPn = 0wx9b32, pnLen = 2} = IntInf.fromInt 0xa82f9b32`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reconstructpacketnumber.largestpn"></a>`largestPn` | `IntInf.int` |  |
| <a name="fld-reconstructpacketnumber.truncatedpn"></a>`truncatedPn` | `Word32.word` |  |
| <a name="fld-reconstructpacketnumber.pnlen"></a>`pnLen` | `int` |  |

### <a name="val-peekheader"></a>`peekHeader`

```sml
val peekHeader : {bytes : Word8Vector.vector, shortDcidLen : int} -> header_peek option
```

`peekHeader {bytes, shortDcidLen}` inspects the unprotected prefix of a QUIC packet to identify its type, version, DCID/SCID, and packet boundaries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peekheader.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-peekheader.shortdcidlen"></a>`shortDcidLen` | `int` |  |

### <a name="val-splitcoalesceddatagram"></a>`splitCoalescedDatagram`

```sml
val splitCoalescedDatagram : {datagram : Word8Vector.vector, shortDcidLen : int} -> Word8Vector.vector list
```

`splitCoalescedDatagram {datagram, shortDcidLen}` splits a UDP datagram containing one or more coalesced QUIC packets (RFC 9000 section 12.2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitcoalesceddatagram.datagram"></a>`datagram` | `Word8Vector.vector` |  |
| <a name="fld-splitcoalesceddatagram.shortdcidlen"></a>`shortDcidLen` | `int` |  |

### <a name="val-sealprotectedpacket"></a>`sealProtectedPacket`

```sml
val sealProtectedPacket : {
  cipher : QuicCrypto.packet_cipher,
  pktType : packet_type,
  version : Word32.word,
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector,
  token : Word8Vector.vector,
  packetNumber : IntInf.int,
  largestAcked : IntInf.int option,
  keyPhase : bool,
  spinBit : bool,
  payload : Word8Vector.vector,
  minTotalSize : int option
} -> Word8Vector.vector
```

`sealProtectedPacket spec` constructs, AEAD-seals, and header-protects a QUIC v1 or v2 packet using pre-expanded [`QuicCrypto.packet_cipher`](../sig/QUIC_CRYPTO.md#type-packet_cipher).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sealprotectedpacket.cipher"></a>`cipher` | `QuicCrypto.packet_cipher` |  |
| <a name="fld-sealprotectedpacket.pkttype"></a>`pktType` | `packet_type` |  |
| <a name="fld-sealprotectedpacket.version"></a>`version` | `Word32.word` |  |
| <a name="fld-sealprotectedpacket.dcid"></a>`dcid` | `Word8Vector.vector` |  |
| <a name="fld-sealprotectedpacket.scid"></a>`scid` | `Word8Vector.vector` |  |
| <a name="fld-sealprotectedpacket.token"></a>`token` | `Word8Vector.vector` |  |
| <a name="fld-sealprotectedpacket.packetnumber"></a>`packetNumber` | `IntInf.int` |  |
| <a name="fld-sealprotectedpacket.largestacked"></a>`largestAcked` | `IntInf.int option` |  |
| <a name="fld-sealprotectedpacket.keyphase"></a>`keyPhase` | `bool` |  |
| <a name="fld-sealprotectedpacket.spinbit"></a>`spinBit` | `bool` |  |
| <a name="fld-sealprotectedpacket.payload"></a>`payload` | `Word8Vector.vector` |  |
| <a name="fld-sealprotectedpacket.mintotalsize"></a>`minTotalSize` | `int option` |  |

### <a name="val-peekunprotectedkeyphase"></a>`peekUnprotectedKeyPhase`

```sml
val peekUnprotectedKeyPhase : {
  cipher : QuicCrypto.packet_cipher,
  bytes : Word8Vector.vector,
  shortDcidLen : int
} -> bool option
```

`peekUnprotectedKeyPhase spec` unmasks the Short packet header's key-phase bit using `cipher` without running AEAD decryption.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peekunprotectedkeyphase.cipher"></a>`cipher` | `QuicCrypto.packet_cipher` |  |
| <a name="fld-peekunprotectedkeyphase.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-peekunprotectedkeyphase.shortdcidlen"></a>`shortDcidLen` | `int` |  |

### <a name="val-openprotectedpacket"></a>`openProtectedPacket`

```sml
val openProtectedPacket : {
  cipher : QuicCrypto.packet_cipher,
  bytes : Word8Vector.vector,
  shortDcidLen : int,
  largestPn : IntInf.int option
} -> opened_packet option
```

`openProtectedPacket spec` removes RFC 9001 header protection, reconstructs the packet number, checks reserved bits, and AEAD-decrypts the payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openprotectedpacket.cipher"></a>`cipher` | `QuicCrypto.packet_cipher` |  |
| <a name="fld-openprotectedpacket.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-openprotectedpacket.shortdcidlen"></a>`shortDcidLen` | `int` |  |
| <a name="fld-openprotectedpacket.largestpn"></a>`largestPn` | `IntInf.int option` |  |

### <a name="val-encodeversionnegotiation"></a>`encodeVersionNegotiation`

```sml
val encodeVersionNegotiation : {
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector,
  versions : Word32.word list
} -> Word8Vector.vector
```

`encodeVersionNegotiation {dcid, scid, versions}` encodes an RFC 9000 section 17.2.1 Version Negotiation packet.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeversionnegotiation.dcid"></a>`dcid` | `Word8Vector.vector` |  |
| <a name="fld-encodeversionnegotiation.scid"></a>`scid` | `Word8Vector.vector` |  |
| <a name="fld-encodeversionnegotiation.versions"></a>`versions` | `Word32.word list` |  |

### <a name="val-decodeversionnegotiation"></a>`decodeVersionNegotiation`

```sml
val decodeVersionNegotiation : Word8Vector.vector -> {
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector,
  versions : Word32.word list
} option
```

`decodeVersionNegotiation bytes` decodes a Version Negotiation packet returning `{dcid, scid, versions}` or [`NONE`](../../net/sig/NET_DEADLINE.md#val-never).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodeversionnegotiation.dcid"></a>`dcid` | `Word8Vector.vector` |  |
| <a name="fld-decodeversionnegotiation.scid"></a>`scid` | `Word8Vector.vector` |  |
| <a name="fld-decodeversionnegotiation.versions"></a>`versions` | `Word32.word list` |  |

### <a name="val-encoderetry"></a>`encodeRetry`

```sml
val encodeRetry : {
  version : Word32.word,
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector,
  origDcid : Word8Vector.vector,
  token : Word8Vector.vector
} -> Word8Vector.vector
```

`encodeRetry {version, dcid, scid, origDcid, token}` encodes a QUIC v1 or v2 Retry packet with its RFC 9001 / RFC 9369 Retry Integrity Tag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encoderetry.version"></a>`version` | `Word32.word` |  |
| <a name="fld-encoderetry.dcid"></a>`dcid` | `Word8Vector.vector` |  |
| <a name="fld-encoderetry.scid"></a>`scid` | `Word8Vector.vector` |  |
| <a name="fld-encoderetry.origdcid"></a>`origDcid` | `Word8Vector.vector` |  |
| <a name="fld-encoderetry.token"></a>`token` | `Word8Vector.vector` |  |

### <a name="val-verifyretry"></a>`verifyRetry`

```sml
val verifyRetry : {
  bytes : Word8Vector.vector,
  origDcid : Word8Vector.vector
} -> {
  version : Word32.word,
  dcid : Word8Vector.vector,
  scid : Word8Vector.vector,
  token : Word8Vector.vector
} option
```

`verifyRetry {bytes, origDcid}` parses a Retry packet and verifies its 16-byte Retry Integrity Tag in constant time.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyretry.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-verifyretry.origdcid"></a>`origDcid` | `Word8Vector.vector` |  |

## See also

[`QUIC_TYPES`](../sig/QUIC_TYPES.md), [`QUIC_FRAME`](../sig/QUIC_FRAME.md), `TLS_QUIC`

---

<sub>Generated by runedoc from lib/quic/quic\_packet\_sig.sml; do not edit.</sub>
