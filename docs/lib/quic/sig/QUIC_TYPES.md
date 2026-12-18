# signature QUIC_TYPES

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC_TYPES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_types\_sig.sml](../../../../lib/quic/quic_types_sig.sml) |

## Synopsis

```sml
signature QUIC_TYPES
structure QuicTypes :> QUIC_TYPES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuicTypes`](../str/QuicTypes.md) | QuicTypes: RFC 9000 variable-length integers, stream ID helpers, transport error codes, and transport parameter wire codecs (docs/plans/lib/http.md, M2). | [lib/quic/quic\_types.sml](../../../../lib/quic/quic_types.sml) |

RFC 9000 core QUIC primitives: 62-bit variable-length integers, stream ID
classification, transport error codes, and transport parameters (`0x0039`).

## Contents

[RFC 9000 Section 20.1 Transport Error Codes](#rfc-9000-section-201-transport-error-codes) &middot;
[RFC 9000 Section 16 Variable-Length Integers](#rfc-9000-section-16-variable-length-integers) &middot;
[RFC 9000 Section 2.1 Stream IDs](#rfc-9000-section-21-stream-ids) &middot;
[RFC 9000 Section 18 &amp; RFC 9221 Transport Parameters](#rfc-9000-section-18--rfc-9221-transport-parameters)

## Interface

<pre>
signature QUIC_TYPES =
sig
  exception <a href="#exn-quicerror">QuicError</a> of {<a href="#fld-quicerror.code">code</a> : IntInf.int, <a href="#fld-quicerror.frametype">frameType</a> : IntInf.int option, <a href="#fld-quicerror.message">message</a> : string}
  type <a href="#type-stream_id">stream_id</a> = IntInf.int
  val <a href="#val-maxvarint">maxVarInt</a> : IntInf.int
  val <a href="#val-maxcidlen">maxCidLen</a> : int
  val <a href="#val-noerror">noError</a> : IntInf.int
  val <a href="#val-internalerror">internalError</a> : IntInf.int
  val <a href="#val-connectionrefused">connectionRefused</a> : IntInf.int
  val <a href="#val-flowcontrolerror">flowControlError</a> : IntInf.int
  val <a href="#val-streamlimiterror">streamLimitError</a> : IntInf.int
  val <a href="#val-streamstateerror">streamStateError</a> : IntInf.int
  val <a href="#val-finalsizeerror">finalSizeError</a> : IntInf.int
  val <a href="#val-frameencodingerror">frameEncodingError</a> : IntInf.int
  val <a href="#val-transportparametererror">transportParameterError</a> : IntInf.int
  val <a href="#val-connectionidlimiterror">connectionIdLimitError</a> : IntInf.int
  val <a href="#val-protocolviolation">protocolViolation</a> : IntInf.int
  val <a href="#val-invalidtoken">invalidToken</a> : IntInf.int
  val <a href="#val-applicationerror">applicationError</a> : IntInf.int
  val <a href="#val-cryptobufferexceeded">cryptoBufferExceeded</a> : IntInf.int
  val <a href="#val-keyupdateerror">keyUpdateError</a> : IntInf.int
  val <a href="#val-aeadlimitreached">aeadLimitReached</a> : IntInf.int
  val <a href="#val-noviablepath">noViablePath</a> : IntInf.int
  val <a href="#val-cryptoerror">cryptoError</a> : Word8.word -&gt; IntInf.int
  val <a href="#val-varintsize">varIntSize</a> : IntInf.int -&gt; int
  val <a href="#val-pushvarint">pushVarInt</a> : ByteBuf.t * IntInf.int -&gt; unit
  val <a href="#val-encodevarint">encodeVarInt</a> : IntInf.int -&gt; Word8Vector.vector
  val <a href="#val-decodevarint">decodeVarInt</a> : Word8Vector.vector * int -&gt; IntInf.int * int
  val <a href="#val-isclientinitiated">isClientInitiated</a> : stream_id -&gt; bool
  val <a href="#val-isserverinitiated">isServerInitiated</a> : stream_id -&gt; bool
  val <a href="#val-isbidi">isBidi</a> : stream_id -&gt; bool
  val <a href="#val-isuni">isUni</a> : stream_id -&gt; bool
  val <a href="#val-makestreamid">makeStreamId</a> : {<a href="#fld-makestreamid.client">client</a> : bool, <a href="#fld-makestreamid.bidi">bidi</a> : bool, <a href="#fld-makestreamid.seq">seq</a> : IntInf.int} -&gt; stream_id
  type <a href="#type-transport_params">transport_params</a> = {
    <a href="#fld-transport_params.originaldcid">originalDcid</a> : Word8Vector.vector option,
    <a href="#fld-transport_params.maxidletimeoutms">maxIdleTimeoutMs</a> : IntInf.int,
    <a href="#fld-transport_params.statelessresettoken">statelessResetToken</a> : Word8Vector.vector option,
    <a href="#fld-transport_params.maxudppayloadsize">maxUdpPayloadSize</a> : int,
    <a href="#fld-transport_params.initialmaxdata">initialMaxData</a> : IntInf.int,
    <a href="#fld-transport_params.initialmaxstreamdatabidilocal">initialMaxStreamDataBidiLocal</a> : IntInf.int,
    <a href="#fld-transport_params.initialmaxstreamdatabidiremote">initialMaxStreamDataBidiRemote</a> : IntInf.int,
    <a href="#fld-transport_params.initialmaxstreamdatauni">initialMaxStreamDataUni</a> : IntInf.int,
    <a href="#fld-transport_params.initialmaxstreamsbidi">initialMaxStreamsBidi</a> : IntInf.int,
    <a href="#fld-transport_params.initialmaxstreamsuni">initialMaxStreamsUni</a> : IntInf.int,
    <a href="#fld-transport_params.ackdelayexponent">ackDelayExponent</a> : int,
    <a href="#fld-transport_params.maxackdelayms">maxAckDelayMs</a> : int,
    <a href="#fld-transport_params.disableactivemigration">disableActiveMigration</a> : bool,
    <a href="#fld-transport_params.activeconnectionidlimit">activeConnectionIdLimit</a> : int,
    <a href="#fld-transport_params.initialsourcecid">initialSourceCid</a> : Word8Vector.vector option,
    <a href="#fld-transport_params.retrysourcecid">retrySourceCid</a> : Word8Vector.vector option,
    <a href="#fld-transport_params.maxdatagramframesize">maxDatagramFrameSize</a> : IntInf.int option
  }
  val <a href="#val-defaulttransportparams">defaultTransportParams</a> : transport_params
  val <a href="#val-encodetransportparams">encodeTransportParams</a> : transport_params -&gt; Word8Vector.vector
  val <a href="#val-decodetransportparams">decodeTransportParams</a> : {<a href="#fld-decodetransportparams.isserverparams">isServerParams</a> : bool, <a href="#fld-decodetransportparams.bytes">bytes</a> : Word8Vector.vector} -&gt; transport_params
end
</pre>

### <a name="exn-quicerror"></a>`QuicError`

```sml
exception QuicError of {code : IntInf.int, frameType : IntInf.int option, message : string}
```

QUIC transport or protocol failure carrying the RFC 9000 wire error code, optional offending frame type, and human-readable diagnostic message.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quicerror.code"></a>`code` | `IntInf.int` |  |
| <a name="fld-quicerror.frametype"></a>`frameType` | `IntInf.int option` |  |
| <a name="fld-quicerror.message"></a>`message` | `string` |  |

### <a name="type-stream_id"></a>`stream_id`

```sml
type stream_id = IntInf.int
```

QUIC 62-bit stream identifier (RFC 9000 section 2.1).

### <a name="val-maxvarint"></a>`maxVarInt`

```sml
val maxVarInt : IntInf.int
```

Maximum representable QUIC variable-length integer (`2^62 - 1`).

### <a name="val-maxcidlen"></a>`maxCidLen`

```sml
val maxCidLen : int
```

Maximum QUIC connection ID length in bytes (`20`, RFC 9000 section 17.2).

## RFC 9000 Section 20.1 Transport Error Codes

### <a name="val-noerror"></a>`noError`

```sml
val noError : IntInf.int
```

`NO_ERROR` (`0x00`): clean connection closure.

### <a name="val-internalerror"></a>`internalError`

```sml
val internalError : IntInf.int
```

`INTERNAL_ERROR` (`0x01`): implementation error.

### <a name="val-connectionrefused"></a>`connectionRefused`

```sml
val connectionRefused : IntInf.int
```

`CONNECTION_REFUSED` (`0x02`): server refused connection.

### <a name="val-flowcontrolerror"></a>`flowControlError`

```sml
val flowControlError : IntInf.int
```

`FLOW_CONTROL_ERROR` (`0x03`): peer exceeded connection or stream flow-control limit.

### <a name="val-streamlimiterror"></a>`streamLimitError`

```sml
val streamLimitError : IntInf.int
```

`STREAM_LIMIT_ERROR` (`0x04`): peer exceeded advertised stream count limit.

### <a name="val-streamstateerror"></a>`streamStateError`

```sml
val streamStateError : IntInf.int
```

`STREAM_STATE_ERROR` (`0x05`): frame illegal for the stream's current state or direction.

### <a name="val-finalsizeerror"></a>`finalSizeError`

```sml
val finalSizeError : IntInf.int
```

`FINAL_SIZE_ERROR` (`0x06`): conflicting or exceeded stream final size.

### <a name="val-frameencodingerror"></a>`frameEncodingError`

```sml
val frameEncodingError : IntInf.int
```

`FRAME_ENCODING_ERROR` (`0x07`): malformed QUIC frame encoding.

### <a name="val-transportparametererror"></a>`transportParameterError`

```sml
val transportParameterError : IntInf.int
```

`TRANSPORT_PARAMETER_ERROR` (`0x08`): invalid or malformed QUIC transport parameter.

### <a name="val-connectionidlimiterror"></a>`connectionIdLimitError`

```sml
val connectionIdLimitError : IntInf.int
```

`CONNECTION_ID_LIMIT_ERROR` (`0x09`): peer exceeded `active_connection_id_limit`.

### <a name="val-protocolviolation"></a>`protocolViolation`

```sml
val protocolViolation : IntInf.int
```

`PROTOCOL_VIOLATION` (`0x0a`): generic QUIC protocol violation.

### <a name="val-invalidtoken"></a>`invalidToken`

```sml
val invalidToken : IntInf.int
```

`INVALID_TOKEN` (`0x0b`): invalid Retry or `NEW_TOKEN` token.

### <a name="val-applicationerror"></a>`applicationError`

```sml
val applicationError : IntInf.int
```

`APPLICATION_ERROR` (`0x0c`): application-layer error signaled via transport close.

### <a name="val-cryptobufferexceeded"></a>`cryptoBufferExceeded`

```sml
val cryptoBufferExceeded : IntInf.int
```

`CRYPTO_BUFFER_EXCEEDED` (`0x0d`): incoming `CRYPTO` reassembly buffer cap exceeded.

### <a name="val-keyupdateerror"></a>`keyUpdateError`

```sml
val keyUpdateError : IntInf.int
```

`KEY_UPDATE_ERROR` (`0x0e`): invalid key phase update.

### <a name="val-aeadlimitreached"></a>`aeadLimitReached`

```sml
val aeadLimitReached : IntInf.int
```

`AEAD_LIMIT_REACHED` (`0x0f`): packet AEAD confidentiality or integrity limit reached.

### <a name="val-noviablepath"></a>`noViablePath`

```sml
val noViablePath : IntInf.int
```

`NO_VIABLE_PATH` (`0x10`): no viable network path remains.

### <a name="val-cryptoerror"></a>`cryptoError`

```sml
val cryptoError : Word8.word -> IntInf.int
```

`cryptoError alertByte` constructs the RFC 9001 [`CRYPTO_ERROR`](../../crypto/sig/CRYPTO_ERROR.md) transport error code (`0x0100 + alertByte`).

## RFC 9000 Section 16 Variable-Length Integers

### <a name="val-varintsize"></a>`varIntSize`

```sml
val varIntSize : IntInf.int -> int
```

`varIntSize n` returns the encoded byte length (`1`, `2`, `4`, or `8`) for `n` in `[0, maxVarInt]`.

**Raises** [`QuicError`](#exn-quicerror) (`INTERNAL_ERROR`) if `n < 0` or `n > maxVarInt`.

### <a name="val-pushvarint"></a>`pushVarInt`

```sml
val pushVarInt : ByteBuf.t * IntInf.int -> unit
```

`pushVarInt (buf, n)` appends the RFC 9000 variable-length encoding of `n` to `buf`.

### <a name="val-encodevarint"></a>`encodeVarInt`

```sml
val encodeVarInt : IntInf.int -> Word8Vector.vector
```

`encodeVarInt n` encodes `n` as a 1-, 2-, 4-, or 8-byte RFC 9000 variable-length integer.

**Example** `QuicTypes.encodeVarInt (IntInf.fromInt 15293) = Word8Vector.fromList [0wx7b, 0wxbd]`

### <a name="val-decodevarint"></a>`decodeVarInt`

```sml
val decodeVarInt : Word8Vector.vector * int -> IntInf.int * int
```

`decodeVarInt (v, off)` decodes an RFC 9000 variable-length integer starting at byte offset `off`, returning `(value, nextOffset)`.

**Raises** [`QuicError`](#exn-quicerror) (`FRAME_ENCODING_ERROR`) if truncated.

## RFC 9000 Section 2.1 Stream IDs

### <a name="val-isclientinitiated"></a>`isClientInitiated`

```sml
val isClientInitiated : stream_id -> bool
```

`isClientInitiated sid` is `true` iff bit 0 of `sid` is 0 (client-initiated stream).

**Example** `QuicTypes.isClientInitiated (IntInf.fromInt 0) = true`

### <a name="val-isserverinitiated"></a>`isServerInitiated`

```sml
val isServerInitiated : stream_id -> bool
```

`isServerInitiated sid` is `true` iff bit 0 of `sid` is 1 (server-initiated stream).

**Example** `QuicTypes.isServerInitiated (IntInf.fromInt 1) = true`

### <a name="val-isbidi"></a>`isBidi`

```sml
val isBidi : stream_id -> bool
```

`isBidi sid` is `true` iff bit 1 of `sid` is 0 (bidirectional stream).

**Example** `QuicTypes.isBidi (IntInf.fromInt 4) = true`

### <a name="val-isuni"></a>`isUni`

```sml
val isUni : stream_id -> bool
```

`isUni sid` is `true` iff bit 1 of `sid` is 1 (unidirectional stream).

**Example** `QuicTypes.isUni (IntInf.fromInt 2) = true`

### <a name="val-makestreamid"></a>`makeStreamId`

```sml
val makeStreamId : {client : bool, bidi : bool, seq : IntInf.int} -> stream_id
```

`makeStreamId {client, bidi, seq}` builds the RFC 9000 stream ID for 0-based sequence number `seq`.

**Example** `QuicTypes.makeStreamId {client = true, bidi = false, seq = IntInf.fromInt 1} = IntInf.fromInt 6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makestreamid.client"></a>`client` | `bool` |  |
| <a name="fld-makestreamid.bidi"></a>`bidi` | `bool` |  |
| <a name="fld-makestreamid.seq"></a>`seq` | `IntInf.int` |  |

## RFC 9000 Section 18 &amp; RFC 9221 Transport Parameters

### <a name="type-transport_params"></a>`transport_params`

```sml
type transport_params = {
  originalDcid : Word8Vector.vector option,
  maxIdleTimeoutMs : IntInf.int,
  statelessResetToken : Word8Vector.vector option,
  maxUdpPayloadSize : int,
  initialMaxData : IntInf.int,
  initialMaxStreamDataBidiLocal : IntInf.int,
  initialMaxStreamDataBidiRemote : IntInf.int,
  initialMaxStreamDataUni : IntInf.int,
  initialMaxStreamsBidi : IntInf.int,
  initialMaxStreamsUni : IntInf.int,
  ackDelayExponent : int,
  maxAckDelayMs : int,
  disableActiveMigration : bool,
  activeConnectionIdLimit : int,
  initialSourceCid : Word8Vector.vector option,
  retrySourceCid : Word8Vector.vector option,
  maxDatagramFrameSize : IntInf.int option
}
```

Decoded or configured QUIC transport parameters carried in TLS extension `0x0039`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transport_params.originaldcid"></a>`originalDcid` | `Word8Vector.vector option` |  |
| <a name="fld-transport_params.maxidletimeoutms"></a>`maxIdleTimeoutMs` | `IntInf.int` |  |
| <a name="fld-transport_params.statelessresettoken"></a>`statelessResetToken` | `Word8Vector.vector option` |  |
| <a name="fld-transport_params.maxudppayloadsize"></a>`maxUdpPayloadSize` | `int` |  |
| <a name="fld-transport_params.initialmaxdata"></a>`initialMaxData` | `IntInf.int` |  |
| <a name="fld-transport_params.initialmaxstreamdatabidilocal"></a>`initialMaxStreamDataBidiLocal` | `IntInf.int` |  |
| <a name="fld-transport_params.initialmaxstreamdatabidiremote"></a>`initialMaxStreamDataBidiRemote` | `IntInf.int` |  |
| <a name="fld-transport_params.initialmaxstreamdatauni"></a>`initialMaxStreamDataUni` | `IntInf.int` |  |
| <a name="fld-transport_params.initialmaxstreamsbidi"></a>`initialMaxStreamsBidi` | `IntInf.int` |  |
| <a name="fld-transport_params.initialmaxstreamsuni"></a>`initialMaxStreamsUni` | `IntInf.int` |  |
| <a name="fld-transport_params.ackdelayexponent"></a>`ackDelayExponent` | `int` |  |
| <a name="fld-transport_params.maxackdelayms"></a>`maxAckDelayMs` | `int` |  |
| <a name="fld-transport_params.disableactivemigration"></a>`disableActiveMigration` | `bool` |  |
| <a name="fld-transport_params.activeconnectionidlimit"></a>`activeConnectionIdLimit` | `int` |  |
| <a name="fld-transport_params.initialsourcecid"></a>`initialSourceCid` | `Word8Vector.vector option` |  |
| <a name="fld-transport_params.retrysourcecid"></a>`retrySourceCid` | `Word8Vector.vector option` |  |
| <a name="fld-transport_params.maxdatagramframesize"></a>`maxDatagramFrameSize` | `IntInf.int option` |  |

### <a name="val-defaulttransportparams"></a>`defaultTransportParams`

```sml
val defaultTransportParams : transport_params
```

Safe default QUIC transport parameters (30 s idle timeout, 1 MiB connection window, 256 KiB stream window, 100 streams, datagrams enabled).

### <a name="val-encodetransportparams"></a>`encodeTransportParams`

```sml
val encodeTransportParams : transport_params -> Word8Vector.vector
```

`encodeTransportParams tp` encodes `tp` into raw RFC 9000 section 18 wire bytes for TLS extension `0x0039`.

### <a name="val-decodetransportparams"></a>`decodeTransportParams`

```sml
val decodeTransportParams : {isServerParams : bool, bytes : Word8Vector.vector} -> transport_params
```

`decodeTransportParams {isServerParams, bytes}` decodes and validates RFC 9000 transport parameters.

Rejects duplicate IDs, client-forbidden server-only parameters, and out-of-range values.

**Raises** [`QuicError`](#exn-quicerror) (`TRANSPORT_PARAMETER_ERROR`) on malformed or illegal parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodetransportparams.isserverparams"></a>`isServerParams` | `bool` |  |
| <a name="fld-decodetransportparams.bytes"></a>`bytes` | `Word8Vector.vector` |  |

## See also

[`QUIC_FRAME`](../sig/QUIC_FRAME.md), [`QUIC_PACKET`](../sig/QUIC_PACKET.md), [`QUIC_CONN`](../sig/QUIC_CONN.md)

---

<sub>Generated by runedoc from lib/quic/quic\_types\_sig.sml; do not edit.</sub>
