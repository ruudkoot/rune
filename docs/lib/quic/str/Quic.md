# structure Quic

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **Quic**

|  |  |
| --- | --- |
| Signature | [`QUIC`](../sig/QUIC.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/quic/quic.sml](../../../../lib/quic/quic.sml) |

## Synopsis

```sml
structure Quic :> QUIC
```

Quic: Direct-style ([`Udp`](../../net/str/Udp.md)) and event-loop ([`NetLoop`](../../net/str/NetLoop.md)) QUIC client and server
drivers over sans-I/O [`QuicConn`](../str/QuicConn.md) (docs/plans/lib/http.md, M3).

## Members

What each means is on [`QUIC`](../sig/QUIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`client`](../sig/QUIC.md#type-client) | *a type of its own* |
| type | [`loop_conn`](../sig/QUIC.md#type-loop_conn) | *a type of its own* |
| type | [`server`](../sig/QUIC.md#type-server) | *a type of its own* |
| val | [`clientConn`](../sig/QUIC.md#val-clientconn) | `client -> QuicConn.conn` |
| val | [`clientLocalAddr`](../sig/QUIC.md#val-clientlocaladdr) | `client -> SockAddr.t` |
| val | [`closeClient`](../sig/QUIC.md#val-closeclient) | `client * {errorCode : IntInf.int, isApp : bool, reason : string} -> unit` |
| val | [`closeServer`](../sig/QUIC.md#val-closeserver) | `server -> unit` |
| val | [`connect`](../sig/QUIC.md#val-connect) | `{deadline : NetDeadline.t, host : string option, remote : SockAddr.t, tls : TlsConfig.client_config, transportParams : {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option}, version : Word32.word} -> client` |
| val | [`connectHost`](../sig/QUIC.md#val-connecthost) | `{deadline : NetDeadline.t, host : string, port : int, resolver : NetResolver.resolver, tls : TlsConfig.client_config, transportParams : {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option}, version : Word32.word} -> client` |
| val | [`flush`](../sig/QUIC.md#val-flush) | `client -> unit` |
| val | [`listen`](../sig/QUIC.md#val-listen) | `NetLoop.loop * {addr : SockAddr.t, onConn : loop_conn -> loop_conn * QuicConn.event -> unit, requireRetry : bool, tls : TlsConfig.server_config, transportParams : {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option}, versions : Word32.word list} -> server` |
| val | [`loopClose`](../sig/QUIC.md#val-loopclose) | `loop_conn * {errorCode : IntInf.int, isApp : bool, reason : string} -> unit` |
| val | [`loopConn`](../sig/QUIC.md#val-loopconn) | `loop_conn -> QuicConn.conn` |
| val | [`loopConnect`](../sig/QUIC.md#val-loopconnect) | `NetLoop.loop * {host : string option, onEvent : loop_conn * QuicConn.event -> unit, remote : SockAddr.t, tls : TlsConfig.client_config, transportParams : {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option}, version : Word32.word} -> loop_conn` |
| val | [`loopFlush`](../sig/QUIC.md#val-loopflush) | `loop_conn -> unit` |
| val | [`loopPeer`](../sig/QUIC.md#val-looppeer) | `loop_conn -> SockAddr.t` |
| val | [`readStreamAll`](../sig/QUIC.md#val-readstreamall) | `client * IntInf.int * {deadline : NetDeadline.t, maxBytes : int} -> Word8Vector.vector` |
| val | [`serverAddr`](../sig/QUIC.md#val-serveraddr) | `server -> SockAddr.t` |
| val | [`step`](../sig/QUIC.md#val-step) | `client * NetDeadline.t -> QuicConn.event list` |
| val | [`toStream`](../sig/QUIC.md#val-tostream) | `client * IntInf.int -> NetStream.stream` |

---

<sub>Generated by runedoc from lib/quic/quic.sml; do not edit.</sub>
