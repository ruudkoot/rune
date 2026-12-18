# signature QUIC_FRAME

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC_FRAME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_frame\_sig.sml](../../../../lib/quic/quic_frame_sig.sml) |

## Synopsis

```sml
signature QUIC_FRAME
structure QuicFrame :> QUIC_FRAME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuicFrame`](../str/QuicFrame.md) | QuicFrame: RFC 9000 section 19 and RFC 9221 wire codecs and packet-number-space legality checks (docs/plans/lib/http.md, M2). | [lib/quic/quic\_frame.sml](../../../../lib/quic/quic_frame.sml) |

RFC 9000 section 19 and RFC 9221 QUIC frame codecs and packet-number-space
legality checks.

## Interface

<pre>
signature QUIC_FRAME =
sig
  datatype <a href="#type-pn_space">pn_space</a> = <a href="#con-initialspace">InitialSpace</a> | <a href="#con-handshakespace">HandshakeSpace</a> | <a href="#con-appspace">AppSpace</a>
  datatype <a href="#type-ack_range">ack_range</a> = <a href="#con-ackrange">AckRange</a> of {<a href="#fld-ackrange.gap">gap</a> : IntInf.int, <a href="#fld-ackrange.length">length</a> : IntInf.int}
  datatype <a href="#type-ecn_counts">ecn_counts</a> = <a href="#con-ecncounts">EcnCounts</a> of {<a href="#fld-ecncounts.ect0">ect0</a> : IntInf.int, <a href="#fld-ecncounts.ect1">ect1</a> : IntInf.int, <a href="#fld-ecncounts.ce">ce</a> : IntInf.int}
  datatype <a href="#type-frame">frame</a> =
      <a href="#con-padding">Padding</a> of int
    | <a href="#con-ping">Ping</a>
    | <a href="#con-ack">Ack</a> of {
        <a href="#fld-ack.largest">largest</a> : IntInf.int,
        <a href="#fld-ack.delay">delay</a> : IntInf.int,
        <a href="#fld-ack.firstrange">firstRange</a> : IntInf.int,
        <a href="#fld-ack.ranges">ranges</a> : ack_range list,
        <a href="#fld-ack.ecn">ecn</a> : ecn_counts option
      }
    | <a href="#con-resetstream">ResetStream</a> of {<a href="#fld-resetstream.streamid">streamId</a> : IntInf.int, <a href="#fld-resetstream.apperrorcode">appErrorCode</a> : IntInf.int, <a href="#fld-resetstream.finalsize">finalSize</a> : IntInf.int}
    | <a href="#con-stopsending">StopSending</a> of {<a href="#fld-stopsending.streamid">streamId</a> : IntInf.int, <a href="#fld-stopsending.apperrorcode">appErrorCode</a> : IntInf.int}
    | <a href="#con-crypto">Crypto</a> of {<a href="#fld-crypto.offset">offset</a> : IntInf.int, <a href="#fld-crypto.data">data</a> : Word8Vector.vector}
    | <a href="#con-newtoken">NewToken</a> of Word8Vector.vector
    | <a href="#con-stream">Stream</a> of {<a href="#fld-stream.streamid">streamId</a> : IntInf.int, <a href="#fld-stream.offset">offset</a> : IntInf.int, <a href="#fld-stream.fin">fin</a> : bool, <a href="#fld-stream.data">data</a> : Word8Vector.vector}
    | <a href="#con-maxdata">MaxData</a> of IntInf.int
    | <a href="#con-maxstreamdata">MaxStreamData</a> of {<a href="#fld-maxstreamdata.streamid">streamId</a> : IntInf.int, <a href="#fld-maxstreamdata.maxdata">maxData</a> : IntInf.int}
    | <a href="#con-maxstreams">MaxStreams</a> of {<a href="#fld-maxstreams.bidi">bidi</a> : bool, <a href="#fld-maxstreams.maxstreams">maxStreams</a> : IntInf.int}
    | <a href="#con-datablocked">DataBlocked</a> of IntInf.int
    | <a href="#con-streamdatablocked">StreamDataBlocked</a> of {<a href="#fld-streamdatablocked.streamid">streamId</a> : IntInf.int, <a href="#fld-streamdatablocked.limit">limit</a> : IntInf.int}
    | <a href="#con-streamsblocked">StreamsBlocked</a> of {<a href="#fld-streamsblocked.bidi">bidi</a> : bool, <a href="#fld-streamsblocked.limit">limit</a> : IntInf.int}
    | <a href="#con-newconnectionid">NewConnectionId</a> of {
        <a href="#fld-newconnectionid.seqnum">seqNum</a> : IntInf.int,
        <a href="#fld-newconnectionid.retirepriorto">retirePriorTo</a> : IntInf.int,
        <a href="#fld-newconnectionid.cid">cid</a> : Word8Vector.vector,
        <a href="#fld-newconnectionid.resettoken">resetToken</a> : Word8Vector.vector
      }
    | <a href="#con-retireconnectionid">RetireConnectionId</a> of IntInf.int
    | <a href="#con-pathchallenge">PathChallenge</a> of Word8Vector.vector
    | <a href="#con-pathresponse">PathResponse</a> of Word8Vector.vector
    | <a href="#con-connectionclose">ConnectionClose</a> of {
        <a href="#fld-connectionclose.isapp">isApp</a> : bool,
        <a href="#fld-connectionclose.errorcode">errorCode</a> : IntInf.int,
        <a href="#fld-connectionclose.frametype">frameType</a> : IntInf.int option,
        <a href="#fld-connectionclose.reason">reason</a> : string
      }
    | <a href="#con-handshakedone">HandshakeDone</a>
    | <a href="#con-datagram">Datagram</a> of Word8Vector.vector
  val <a href="#val-frametypeid">frameTypeId</a> : frame -&gt; IntInf.int
  val <a href="#val-allowedinspace">allowedInSpace</a> : pn_space * frame -&gt; bool
  val <a href="#val-isackeliciting">isAckEliciting</a> : frame -&gt; bool
  val <a href="#val-pushframe">pushFrame</a> : ByteBuf.t * frame -&gt; unit
  val <a href="#val-encodeframe">encodeFrame</a> : frame -&gt; Word8Vector.vector
  val <a href="#val-encodeframes">encodeFrames</a> : frame list -&gt; Word8Vector.vector
  val <a href="#val-decodeframe">decodeFrame</a> : Word8Vector.vector * int -&gt; frame * int
  val <a href="#val-decodeallframes">decodeAllFrames</a> : pn_space * Word8Vector.vector -&gt; frame list
end
</pre>

### <a name="type-pn_space"></a>`pn_space`

```sml
datatype pn_space = InitialSpace | HandshakeSpace | AppSpace
```

QUIC packet number space (RFC 9000 section 12.3).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-initialspace"></a>`InitialSpace` |  |  |
| <a name="con-handshakespace"></a>`HandshakeSpace` |  |  |
| <a name="con-appspace"></a>`AppSpace` |  |  |

### <a name="type-ack_range"></a>`ack_range`

```sml
datatype ack_range = AckRange of {gap : IntInf.int, length : IntInf.int}
```

Additional ACK gap/range entry in an RFC 9000 `ACK` frame.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ackrange"></a>`AckRange` | `{gap : IntInf.int, length : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ackrange.gap"></a>`gap` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ackrange.length"></a>`length` | `IntInf.int` |  |

### <a name="type-ecn_counts"></a>`ecn_counts`

```sml
datatype ecn_counts = EcnCounts of {ect0 : IntInf.int, ect1 : IntInf.int, ce : IntInf.int}
```

ECN counters carried by `ACK_ECN` (`0x03`) frames.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ecncounts"></a>`EcnCounts` | `{ect0 : IntInf.int, ect1 : IntInf.int, ce : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecncounts.ect0"></a>`ect0` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecncounts.ect1"></a>`ect1` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecncounts.ce"></a>`ce` | `IntInf.int` |  |

### <a name="type-frame"></a>`frame`

```sml
datatype frame =
    Padding of int
  | Ping
  | Ack of {
      largest : IntInf.int,
      delay : IntInf.int,
      firstRange : IntInf.int,
      ranges : ack_range list,
      ecn : ecn_counts option
    }
  | ResetStream of {streamId : IntInf.int, appErrorCode : IntInf.int, finalSize : IntInf.int}
  | StopSending of {streamId : IntInf.int, appErrorCode : IntInf.int}
  | Crypto of {offset : IntInf.int, data : Word8Vector.vector}
  | NewToken of Word8Vector.vector
  | Stream of {streamId : IntInf.int, offset : IntInf.int, fin : bool, data : Word8Vector.vector}
  | MaxData of IntInf.int
  | MaxStreamData of {streamId : IntInf.int, maxData : IntInf.int}
  | MaxStreams of {bidi : bool, maxStreams : IntInf.int}
  | DataBlocked of IntInf.int
  | StreamDataBlocked of {streamId : IntInf.int, limit : IntInf.int}
  | StreamsBlocked of {bidi : bool, limit : IntInf.int}
  | NewConnectionId of {
      seqNum : IntInf.int,
      retirePriorTo : IntInf.int,
      cid : Word8Vector.vector,
      resetToken : Word8Vector.vector
    }
  | RetireConnectionId of IntInf.int
  | PathChallenge of Word8Vector.vector
  | PathResponse of Word8Vector.vector
  | ConnectionClose of {
      isApp : bool,
      errorCode : IntInf.int,
      frameType : IntInf.int option,
      reason : string
    }
  | HandshakeDone
  | Datagram of Word8Vector.vector
```

All 21 RFC 9000 and RFC 9221 QUIC frames.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-padding"></a>`Padding` | `int` |  |
| <a name="con-ping"></a>`Ping` |  |  |
| <a name="con-ack"></a>`Ack` | `{ largest : IntInf.int, delay : IntInf.int, firstRange : IntInf.int, ranges : ack_range list, ecn : ecn_counts option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ack.largest"></a>`largest` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ack.delay"></a>`delay` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ack.firstrange"></a>`firstRange` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ack.ranges"></a>`ranges` | `ack_range list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ack.ecn"></a>`ecn` | `ecn_counts option` |  |
| <a name="con-resetstream"></a>`ResetStream` | `{streamId : IntInf.int, appErrorCode : IntInf.int, finalSize : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resetstream.streamid"></a>`streamId` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resetstream.apperrorcode"></a>`appErrorCode` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resetstream.finalsize"></a>`finalSize` | `IntInf.int` |  |
| <a name="con-stopsending"></a>`StopSending` | `{streamId : IntInf.int, appErrorCode : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stopsending.streamid"></a>`streamId` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stopsending.apperrorcode"></a>`appErrorCode` | `IntInf.int` |  |
| <a name="con-crypto"></a>`Crypto` | `{offset : IntInf.int, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-crypto.offset"></a>`offset` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-crypto.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-newtoken"></a>`NewToken` | `Word8Vector.vector` |  |
| <a name="con-stream"></a>`Stream` | `{streamId : IntInf.int, offset : IntInf.int, fin : bool, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.streamid"></a>`streamId` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.offset"></a>`offset` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.fin"></a>`fin` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-maxdata"></a>`MaxData` | `IntInf.int` |  |
| <a name="con-maxstreamdata"></a>`MaxStreamData` | `{streamId : IntInf.int, maxData : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maxstreamdata.streamid"></a>`streamId` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maxstreamdata.maxdata"></a>`maxData` | `IntInf.int` |  |
| <a name="con-maxstreams"></a>`MaxStreams` | `{bidi : bool, maxStreams : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maxstreams.bidi"></a>`bidi` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maxstreams.maxstreams"></a>`maxStreams` | `IntInf.int` |  |
| <a name="con-datablocked"></a>`DataBlocked` | `IntInf.int` |  |
| <a name="con-streamdatablocked"></a>`StreamDataBlocked` | `{streamId : IntInf.int, limit : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamdatablocked.streamid"></a>`streamId` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamdatablocked.limit"></a>`limit` | `IntInf.int` |  |
| <a name="con-streamsblocked"></a>`StreamsBlocked` | `{bidi : bool, limit : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamsblocked.bidi"></a>`bidi` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamsblocked.limit"></a>`limit` | `IntInf.int` |  |
| <a name="con-newconnectionid"></a>`NewConnectionId` | `{ seqNum : IntInf.int, retirePriorTo : IntInf.int, cid : Word8Vector.vector, resetToken : Word8Vector.vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-newconnectionid.seqnum"></a>`seqNum` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-newconnectionid.retirepriorto"></a>`retirePriorTo` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-newconnectionid.cid"></a>`cid` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-newconnectionid.resettoken"></a>`resetToken` | `Word8Vector.vector` |  |
| <a name="con-retireconnectionid"></a>`RetireConnectionId` | `IntInf.int` |  |
| <a name="con-pathchallenge"></a>`PathChallenge` | `Word8Vector.vector` |  |
| <a name="con-pathresponse"></a>`PathResponse` | `Word8Vector.vector` |  |
| <a name="con-connectionclose"></a>`ConnectionClose` | `{ isApp : bool, errorCode : IntInf.int, frameType : IntInf.int option, reason : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connectionclose.isapp"></a>`isApp` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connectionclose.errorcode"></a>`errorCode` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connectionclose.frametype"></a>`frameType` | `IntInf.int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connectionclose.reason"></a>`reason` | `string` |  |
| <a name="con-handshakedone"></a>`HandshakeDone` |  |  |
| <a name="con-datagram"></a>`Datagram` | `Word8Vector.vector` |  |

### <a name="val-frametypeid"></a>`frameTypeId`

```sml
val frameTypeId : frame -> IntInf.int
```

`frameTypeId f` returns the RFC 9000 wire frame type identifier of `f`.

### <a name="val-allowedinspace"></a>`allowedInSpace`

```sml
val allowedInSpace : pn_space * frame -> bool
```

`allowedInSpace (space, f)` returns `true` iff `f` is permitted in packet number space `space` per RFC 9000 Table 3.

### <a name="val-isackeliciting"></a>`isAckEliciting`

```sml
val isAckEliciting : frame -> bool
```

`isAckEliciting f` returns `true` iff `f` elicits an `ACK` (all frames except [`Padding`](#con-padding), [`Ack`](#con-ack), and [`ConnectionClose`](#con-connectionclose), RFC 9002 section 2).

### <a name="val-pushframe"></a>`pushFrame`

```sml
val pushFrame : ByteBuf.t * frame -> unit
```

`pushFrame (buf, f)` appends the wire encoding of `f` to `buf`.

### <a name="val-encodeframe"></a>`encodeFrame`

```sml
val encodeFrame : frame -> Word8Vector.vector
```

`encodeFrame f` encodes a single frame `f` to bytes.

### <a name="val-encodeframes"></a>`encodeFrames`

```sml
val encodeFrames : frame list -> Word8Vector.vector
```

`encodeFrames fs` encodes a list of frames `fs` contiguously.

### <a name="val-decodeframe"></a>`decodeFrame`

```sml
val decodeFrame : Word8Vector.vector * int -> frame * int
```

`decodeFrame (v, off)` decodes one frame starting at byte offset `off`, returning `(frame, nextOffset)`.

**Raises** [`QuicTypes.QuicError`](../sig/QUIC_TYPES.md#exn-quicerror) (`FRAME_ENCODING_ERROR`) on malformed or unknown frame types.

### <a name="val-decodeallframes"></a>`decodeAllFrames`

```sml
val decodeAllFrames : pn_space * Word8Vector.vector -> frame list
```

`decodeAllFrames (space, payload)` decodes all frames in a packet payload and enforces RFC 9000 Table 3 legality for `space`.

**Raises** [`QuicTypes.QuicError`](../sig/QUIC_TYPES.md#exn-quicerror) (`PROTOCOL_VIOLATION` or `FRAME_ENCODING_ERROR`) on illegal, empty, or malformed payloads.

## See also

[`QUIC_TYPES`](../sig/QUIC_TYPES.md), [`QUIC_PACKET`](../sig/QUIC_PACKET.md), [`QUIC_CONN`](../sig/QUIC_CONN.md)

---

<sub>Generated by runedoc from lib/quic/quic\_frame\_sig.sml; do not edit.</sub>
