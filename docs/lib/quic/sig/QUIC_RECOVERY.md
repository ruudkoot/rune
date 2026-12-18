# signature QUIC_RECOVERY

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC_RECOVERY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_recovery\_sig.sml](../../../../lib/quic/quic_recovery_sig.sml) |

## Synopsis

```sml
signature QUIC_RECOVERY
structure QuicRecovery :> QUIC_RECOVERY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuicRecovery`](../str/QuicRecovery.md) | QuicRecovery: RFC 9002 RTT estimation, packet/time-threshold loss detection, PTO scheduling, and NewReno congestion control (docs/plans/lib/http.md, M2). | [lib/quic/quic\_recovery.sml](../../../../lib/quic/quic_recovery.sml) |

RFC 9002 QUIC RTT estimation, packet- and time-threshold loss detection,
Probe Timeout (PTO) scheduling, and NewReno congestion control.

## Interface

<pre>
signature QUIC_RECOVERY =
sig
  type <a href="#type-sent_packet">sent_packet</a> = {
    <a href="#fld-sent_packet.pn">pn</a> : IntInf.int,
    <a href="#fld-sent_packet.space">space</a> : QuicFrame.pn_space,
    <a href="#fld-sent_packet.timesent">timeSent</a> : Time.time,
    <a href="#fld-sent_packet.bytes">bytes</a> : int,
    <a href="#fld-sent_packet.ackeliciting">ackEliciting</a> : bool,
    <a href="#fld-sent_packet.inflight">inFlight</a> : bool,
    <a href="#fld-sent_packet.frames">frames</a> : QuicFrame.frame list
  }
  datatype <a href="#type-timeout_action">timeout_action</a> =
      <a href="#con-lossdetected">LossDetected</a> of sent_packet list
    | <a href="#con-pto">Pto</a> of QuicFrame.pn_space
    | <a href="#con-noaction">NoAction</a>
  type <a href="#type-state">state</a>
  val <a href="#val-new">new</a> : {
    <a href="#fld-new.initialrtt">initialRtt</a> : Time.time,
    <a href="#fld-new.maxdatagramsize">maxDatagramSize</a> : int,
    <a href="#fld-new.maxackdelay">maxAckDelay</a> : Time.time
  } -&gt; state
  val <a href="#val-onpacketsent">onPacketSent</a> : state * sent_packet -&gt; unit
  val <a href="#val-onackreceived">onAckReceived</a> : state * {
    <a href="#fld-onackreceived.space">space</a> : QuicFrame.pn_space,
    <a href="#fld-onackreceived.largest">largest</a> : IntInf.int,
    <a href="#fld-onackreceived.delay">delay</a> : IntInf.int,
    <a href="#fld-onackreceived.firstrange">firstRange</a> : IntInf.int,
    <a href="#fld-onackreceived.ranges">ranges</a> : QuicFrame.ack_range list,
    <a href="#fld-onackreceived.now">now</a> : Time.time,
    <a href="#fld-onackreceived.ackdelayexponent">ackDelayExponent</a> : int
  } -&gt; {newlyAcked : sent_packet list, lost : sent_packet list}
  val <a href="#val-detectlostpackets">detectLostPackets</a> : state * QuicFrame.pn_space * Time.time -&gt; sent_packet list
  val <a href="#val-discardspace">discardSpace</a> : state * QuicFrame.pn_space -&gt; unit
  val <a href="#val-onhandshakeconfirmed">onHandshakeConfirmed</a> : state -&gt; unit
  val <a href="#val-setmaxackdelay">setMaxAckDelay</a> : state * Time.time -&gt; unit
  val <a href="#val-lossdetectiontimer">lossDetectionTimer</a> : state * {<a href="#fld-lossdetectiontimer.peercompletedaddrvalidation">peerCompletedAddrValidation</a> : bool} -&gt; Time.time option
  val <a href="#val-onlossdetectiontimeout">onLossDetectionTimeout</a> : state * {<a href="#fld-onlossdetectiontimeout.now">now</a> : Time.time, <a href="#fld-onlossdetectiontimeout.peercompletedaddrvalidation">peerCompletedAddrValidation</a> : bool} -&gt; timeout_action
  val <a href="#val-largestacked">largestAcked</a> : state * QuicFrame.pn_space -&gt; IntInf.int option
  val <a href="#val-cansend">canSend</a> : state * int -&gt; bool
  val <a href="#val-availablecwnd">availableCwnd</a> : state -&gt; int
  val <a href="#val-cwnd">cwnd</a> : state -&gt; int
  val <a href="#val-bytesinflight">bytesInFlight</a> : state -&gt; int
  val <a href="#val-smoothedrtt">smoothedRtt</a> : state -&gt; Time.time
  val <a href="#val-minrtt">minRtt</a> : state -&gt; Time.time
  val <a href="#val-ptoduration">ptoDuration</a> : state * bool -&gt; Time.time
  val <a href="#val-ptocount">ptoCount</a> : state -&gt; int
  val <a href="#val-inflightframes">inFlightFrames</a> : state * QuicFrame.pn_space -&gt; QuicFrame.frame list
end
</pre>

### <a name="type-sent_packet"></a>`sent_packet`

```sml
type sent_packet = {
  pn : IntInf.int,
  space : QuicFrame.pn_space,
  timeSent : Time.time,
  bytes : int,
  ackEliciting : bool,
  inFlight : bool,
  frames : QuicFrame.frame list
}
```

Metadata recorded for each in-flight QUIC packet awaiting acknowledgement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sent_packet.pn"></a>`pn` | `IntInf.int` |  |
| <a name="fld-sent_packet.space"></a>`space` | `QuicFrame.pn_space` |  |
| <a name="fld-sent_packet.timesent"></a>`timeSent` | `Time.time` |  |
| <a name="fld-sent_packet.bytes"></a>`bytes` | `int` |  |
| <a name="fld-sent_packet.ackeliciting"></a>`ackEliciting` | `bool` |  |
| <a name="fld-sent_packet.inflight"></a>`inFlight` | `bool` |  |
| <a name="fld-sent_packet.frames"></a>`frames` | `QuicFrame.frame list` |  |

### <a name="type-timeout_action"></a>`timeout_action`

```sml
datatype timeout_action =
    LossDetected of sent_packet list
  | Pto of QuicFrame.pn_space
  | NoAction
```

Action produced when the RFC 9002 loss detection timer fires.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lossdetected"></a>`LossDetected` | `sent_packet list` |  |
| <a name="con-pto"></a>`Pto` | `QuicFrame.pn_space` |  |
| <a name="con-noaction"></a>`NoAction` |  |  |

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable RFC 9002 loss recovery and NewReno congestion control state.

### <a name="val-new"></a>`new`

```sml
val new : {
  initialRtt : Time.time,
  maxDatagramSize : int,
  maxAckDelay : Time.time
} -> state
```

`new {initialRtt, maxDatagramSize, maxAckDelay}` initializes recovery state (RFC 9002 defaults: `333 ms`, `1200` bytes, `25 ms`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-new.initialrtt"></a>`initialRtt` | `Time.time` |  |
| <a name="fld-new.maxdatagramsize"></a>`maxDatagramSize` | `int` |  |
| <a name="fld-new.maxackdelay"></a>`maxAckDelay` | `Time.time` |  |

### <a name="val-onpacketsent"></a>`onPacketSent`

```sml
val onPacketSent : state * sent_packet -> unit
```

`onPacketSent (st, pkt)` records a transmitted packet in its packet number space and updates [`bytesInFlight`](#val-bytesinflight).

### <a name="val-onackreceived"></a>`onAckReceived`

```sml
val onAckReceived : state * {
  space : QuicFrame.pn_space,
  largest : IntInf.int,
  delay : IntInf.int,
  firstRange : IntInf.int,
  ranges : QuicFrame.ack_range list,
  now : Time.time,
  ackDelayExponent : int
} -> {newlyAcked : sent_packet list, lost : sent_packet list}
```

`onAckReceived (st, {space, ack, now, ackDelayExponent})` processes an incoming `ACK` frame, updates RTT/NewReno cwnd, and returns `{newlyAcked, lost}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onackreceived.space"></a>`space` | `QuicFrame.pn_space` |  |
| <a name="fld-onackreceived.largest"></a>`largest` | `IntInf.int` |  |
| <a name="fld-onackreceived.delay"></a>`delay` | `IntInf.int` |  |
| <a name="fld-onackreceived.firstrange"></a>`firstRange` | `IntInf.int` |  |
| <a name="fld-onackreceived.ranges"></a>`ranges` | `QuicFrame.ack_range list` |  |
| <a name="fld-onackreceived.now"></a>`now` | `Time.time` |  |
| <a name="fld-onackreceived.ackdelayexponent"></a>`ackDelayExponent` | `int` |  |

### <a name="val-detectlostpackets"></a>`detectLostPackets`

```sml
val detectLostPackets : state * QuicFrame.pn_space * Time.time -> sent_packet list
```

`detectLostPackets (st, space, now)` scans `space` for packets exceeding packet or time loss thresholds.

### <a name="val-discardspace"></a>`discardSpace`

```sml
val discardSpace : state * QuicFrame.pn_space -> unit
```

`discardSpace (st, space)` discards in-flight accounting for `space` when Initial or Handshake keys are dropped (RFC 9002 section 6.2.2).

### <a name="val-onhandshakeconfirmed"></a>`onHandshakeConfirmed`

```sml
val onHandshakeConfirmed : state -> unit
```

`onHandshakeConfirmed st` marks handshake confirmation for RFC 9002 PTO and ACK-delay accounting.

### <a name="val-setmaxackdelay"></a>`setMaxAckDelay`

```sml
val setMaxAckDelay : state * Time.time -> unit
```

`setMaxAckDelay (st, d)` updates the peer's advertised `max_ack_delay` once transport parameters arrive.

### <a name="val-lossdetectiontimer"></a>`lossDetectionTimer`

```sml
val lossDetectionTimer : state * {peerCompletedAddrValidation : bool} -> Time.time option
```

`lossDetectionTimer (st, {peerCompletedAddrValidation})` computes the next RFC 9002 loss or PTO timer deadline, if any.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lossdetectiontimer.peercompletedaddrvalidation"></a>`peerCompletedAddrValidation` | `bool` |  |

### <a name="val-onlossdetectiontimeout"></a>`onLossDetectionTimeout`

```sml
val onLossDetectionTimeout : state * {now : Time.time, peerCompletedAddrValidation : bool} -> timeout_action
```

`onLossDetectionTimeout (st, {now, peerCompletedAddrValidation})` executes the expired RFC 9002 timer and returns lost packets or the space requiring a PTO probe.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onlossdetectiontimeout.now"></a>`now` | `Time.time` |  |
| <a name="fld-onlossdetectiontimeout.peercompletedaddrvalidation"></a>`peerCompletedAddrValidation` | `bool` |  |

### <a name="val-largestacked"></a>`largestAcked`

```sml
val largestAcked : state * QuicFrame.pn_space -> IntInf.int option
```

`largestAcked (st, space)` returns the highest packet number acknowledged by the peer in `space`.

### <a name="val-cansend"></a>`canSend`

```sml
val canSend : state * int -> bool
```

`canSend (st, bytes)` returns `true` iff `bytesInFlight + bytes <= cwnd` (or `bytesInFlight = 0`).

### <a name="val-availablecwnd"></a>`availableCwnd`

```sml
val availableCwnd : state -> int
```

`availableCwnd st` returns `max(0, cwnd - bytesInFlight)`.

### <a name="val-cwnd"></a>`cwnd`

```sml
val cwnd : state -> int
```

`cwnd st` returns the current NewReno congestion window in bytes.

### <a name="val-bytesinflight"></a>`bytesInFlight`

```sml
val bytesInFlight : state -> int
```

`bytesInFlight st` returns the total unacknowledged in-flight bytes across all active spaces.

### <a name="val-smoothedrtt"></a>`smoothedRtt`

```sml
val smoothedRtt : state -> Time.time
```

`smoothedRtt st` returns the current smoothed RTT estimate.

### <a name="val-minrtt"></a>`minRtt`

```sml
val minRtt : state -> Time.time
```

`minRtt st` returns the minimum observed RTT sample.

### <a name="val-ptoduration"></a>`ptoDuration`

```sml
val ptoDuration : state * bool -> Time.time
```

`ptoDuration (st, includeMaxAckDelay)` returns the current base Probe Timeout duration (`srtt + max(4 * rttvar, 1ms)` plus optional `maxAckDelay`).

### <a name="val-ptocount"></a>`ptoCount`

```sml
val ptoCount : state -> int
```

`ptoCount st` returns the consecutive PTO backoff exponent.

### <a name="val-inflightframes"></a>`inFlightFrames`

```sml
val inFlightFrames : state * QuicFrame.pn_space -> QuicFrame.frame list
```

`inFlightFrames (st, space)` returns the frames of all currently unacknowledged packets in `space` (for PTO probing).

## See also

[`QUIC_FRAME`](../sig/QUIC_FRAME.md), [`QUIC_CONN`](../sig/QUIC_CONN.md)

---

<sub>Generated by runedoc from lib/quic/quic\_recovery\_sig.sml; do not edit.</sub>
