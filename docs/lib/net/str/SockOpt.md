# structure SockOpt

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **SockOpt**

|  |  |
| --- | --- |
| Signature | [`SOCK_OPT`](../sig/SOCK_OPT.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/net/sockopt.sml](../../../../lib/net/sockopt.sml) |

## Synopsis

```sml
structure SockOpt :> SOCK_OPT
```

## Members

What each means is on [`SOCK_OPT`](../sig/SOCK_OPT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`key`](../sig/SOCK_OPT.md#type-key) | *a type of its own* |
| type | [`setting`](../sig/SOCK_OPT.md#type-setting) | *a type of its own* |
| val | [`apply`](../sig/SOCK_OPT.md#val-apply) | `setting * {accept : int * NetDeadline.t -> int * SockAddr.t, bind : int * SockAddr.t -> unit, close : int -> unit, connect : int * SockAddr.t * NetDeadline.t -> unit, finishConnect : int * SockAddr.t -> unit, getOpt : int * int -> int, getOptBytes : int * int * int -> Word8Vector.vector, icmpEcho : IpAddr.t * Word8Vector.vector * NetDeadline.t -> {from : IpAddr.t, hopLimit : int option, rtt : Time.time} option, interfaceIndex : string -> int option, interfaceName : int -> string option, interfaces : unit -> {addresses : {addr : IpAddr.t, prefixLength : int} list, broadcast : bool, hardware : Word8Vector.vector, index : int, loopback : bool, mtu : int option, multicast : bool, name : string, pointToPoint : bool, running : bool, up : bool} list, listen : int * int -> unit, localAddr : int -> SockAddr.t, name : string, now : unit -> Time.time, peerAddr : int -> SockAddr.t, poller : unit -> {close : unit -> unit, update : int * int * int -> unit, wait : NetDeadline.t * int -> (int * int) list}, recv : int * Word8ArraySlice.slice * NetDeadline.t -> int, recvBatch : int * Word8ArraySlice.slice list * NetDeadline.t -> (int * SockAddr.t) list, recvFrom : int * Word8ArraySlice.slice * NetDeadline.t -> int * SockAddr.t, recvMsg : int * Word8ArraySlice.slice * NetDeadline.t -> int * {destination : IpAddr.t option, hopLimit : int option, interface : int option, segmentSize : int option, source : SockAddr.t, trafficClass : int option, truncated : bool}, resolve : {family : int, host : string, passive : bool} -> IpAddr.t list, reverse : IpAddr.t -> string list, send : int * Word8VectorSlice.slice list * NetDeadline.t -> int, sendArr : int * Word8ArraySlice.slice * NetDeadline.t -> int, sendBatch : int * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -> int, sendFile : int * int * Position.int * int * NetDeadline.t -> int, sendMsg : int * {destination : SockAddr.t option, interface : int option, segmentSize : int option, source : IpAddr.t option, trafficClass : int option} * Word8VectorSlice.slice list * NetDeadline.t -> int, sendTo : int * SockAddr.t * Word8VectorSlice.slice * NetDeadline.t -> int, setOpt : int * int * int -> unit, setOptBytes : int * int * string -> unit, shutdown : int * int -> unit, sleep : NetDeadline.t -> unit, socket : NetDriver.domain * NetDriver.kind * int -> int, socketPair : unit -> int * int, startConnect : int * SockAddr.t -> bool, tryAccept : int -> (int * SockAddr.t) option, tryRecv : int * Word8ArraySlice.slice -> int option, tryRecvFrom : int * Word8ArraySlice.slice -> (int * SockAddr.t) option, trySend : int * Word8VectorSlice.slice list -> int option, trySendTo : int * SockAddr.t * Word8VectorSlice.slice -> int option} * int -> unit` |
| val | [`bindDevice`](../sig/SOCK_OPT.md#val-binddevice) | `string key` |
| val | [`broadcast`](../sig/SOCK_OPT.md#val-broadcast) | `bool key` |
| val | [`cork`](../sig/SOCK_OPT.md#val-cork) | `bool key` |
| val | [`dontFragment`](../sig/SOCK_OPT.md#val-dontfragment) | `bool key` |
| val | [`exclusiveAddress`](../sig/SOCK_OPT.md#val-exclusiveaddress) | `bool key` |
| val | [`fastOpen`](../sig/SOCK_OPT.md#val-fastopen) | `int key` |
| val | [`keepAlive`](../sig/SOCK_OPT.md#val-keepalive) | `bool key` |
| val | [`keepAliveCount`](../sig/SOCK_OPT.md#val-keepalivecount) | `int key` |
| val | [`keepAliveIdle`](../sig/SOCK_OPT.md#val-keepaliveidle) | `Time.time key` |
| val | [`keepAliveInterval`](../sig/SOCK_OPT.md#val-keepaliveinterval) | `Time.time key` |
| val | [`linger`](../sig/SOCK_OPT.md#val-linger) | `Time.time option key` |
| val | [`multicastInterface`](../sig/SOCK_OPT.md#val-multicastinterface) | `int key` |
| val | [`multicastLoop`](../sig/SOCK_OPT.md#val-multicastloop) | `bool key` |
| val | [`multicastTtl`](../sig/SOCK_OPT.md#val-multicastttl) | `int key` |
| val | [`name`](../sig/SOCK_OPT.md#val-name) | `'a key -> string` |
| val | [`noDelay`](../sig/SOCK_OPT.md#val-nodelay) | `bool key` |
| val | [`notSentLowWater`](../sig/SOCK_OPT.md#val-notsentlowwater) | `int key` |
| val | [`pathMtu`](../sig/SOCK_OPT.md#val-pathmtu) | `int key` |
| val | [`pendingError`](../sig/SOCK_OPT.md#val-pendingerror) | `NetError.kind option key` |
| val | [`read`](../sig/SOCK_OPT.md#val-read) | `'a key * {accept : int * NetDeadline.t -> int * SockAddr.t, bind : int * SockAddr.t -> unit, close : int -> unit, connect : int * SockAddr.t * NetDeadline.t -> unit, finishConnect : int * SockAddr.t -> unit, getOpt : int * int -> int, getOptBytes : int * int * int -> Word8Vector.vector, icmpEcho : IpAddr.t * Word8Vector.vector * NetDeadline.t -> {from : IpAddr.t, hopLimit : int option, rtt : Time.time} option, interfaceIndex : string -> int option, interfaceName : int -> string option, interfaces : unit -> {addresses : {addr : IpAddr.t, prefixLength : int} list, broadcast : bool, hardware : Word8Vector.vector, index : int, loopback : bool, mtu : int option, multicast : bool, name : string, pointToPoint : bool, running : bool, up : bool} list, listen : int * int -> unit, localAddr : int -> SockAddr.t, name : string, now : unit -> Time.time, peerAddr : int -> SockAddr.t, poller : unit -> {close : unit -> unit, update : int * int * int -> unit, wait : NetDeadline.t * int -> (int * int) list}, recv : int * Word8ArraySlice.slice * NetDeadline.t -> int, recvBatch : int * Word8ArraySlice.slice list * NetDeadline.t -> (int * SockAddr.t) list, recvFrom : int * Word8ArraySlice.slice * NetDeadline.t -> int * SockAddr.t, recvMsg : int * Word8ArraySlice.slice * NetDeadline.t -> int * {destination : IpAddr.t option, hopLimit : int option, interface : int option, segmentSize : int option, source : SockAddr.t, trafficClass : int option, truncated : bool}, resolve : {family : int, host : string, passive : bool} -> IpAddr.t list, reverse : IpAddr.t -> string list, send : int * Word8VectorSlice.slice list * NetDeadline.t -> int, sendArr : int * Word8ArraySlice.slice * NetDeadline.t -> int, sendBatch : int * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -> int, sendFile : int * int * Position.int * int * NetDeadline.t -> int, sendMsg : int * {destination : SockAddr.t option, interface : int option, segmentSize : int option, source : IpAddr.t option, trafficClass : int option} * Word8VectorSlice.slice list * NetDeadline.t -> int, sendTo : int * SockAddr.t * Word8VectorSlice.slice * NetDeadline.t -> int, setOpt : int * int * int -> unit, setOptBytes : int * int * string -> unit, shutdown : int * int -> unit, sleep : NetDeadline.t -> unit, socket : NetDriver.domain * NetDriver.kind * int -> int, socketPair : unit -> int * int, startConnect : int * SockAddr.t -> bool, tryAccept : int -> (int * SockAddr.t) option, tryRecv : int * Word8ArraySlice.slice -> int option, tryRecvFrom : int * Word8ArraySlice.slice -> (int * SockAddr.t) option, trySend : int * Word8VectorSlice.slice list -> int option, trySendTo : int * SockAddr.t * Word8VectorSlice.slice -> int option} * int -> 'a` |
| val | [`receiveBuffer`](../sig/SOCK_OPT.md#val-receivebuffer) | `int key` |
| val | [`receiveHopLimit`](../sig/SOCK_OPT.md#val-receivehoplimit) | `bool key` |
| val | [`receivePacketInfo`](../sig/SOCK_OPT.md#val-receivepacketinfo) | `bool key` |
| val | [`receiveTrafficClass`](../sig/SOCK_OPT.md#val-receivetrafficclass) | `bool key` |
| val | [`reuseAddress`](../sig/SOCK_OPT.md#val-reuseaddress) | `bool key` |
| val | [`reusePort`](../sig/SOCK_OPT.md#val-reuseport) | `bool key` |
| val | [`sendBuffer`](../sig/SOCK_OPT.md#val-sendbuffer) | `int key` |
| val | [`set`](../sig/SOCK_OPT.md#val-set) | `'a key * 'a -> setting` |
| val | [`trafficClass`](../sig/SOCK_OPT.md#val-trafficclass) | `int key` |
| val | [`ttl`](../sig/SOCK_OPT.md#val-ttl) | `int key` |
| val | [`udpGro`](../sig/SOCK_OPT.md#val-udpgro) | `bool key` |
| val | [`udpSegment`](../sig/SOCK_OPT.md#val-udpsegment) | `int key` |
| val | [`userTimeout`](../sig/SOCK_OPT.md#val-usertimeout) | `Time.time key` |
| val | [`v6Only`](../sig/SOCK_OPT.md#val-v6only) | `bool key` |

---

<sub>Generated by runedoc from lib/net/sockopt.sml; do not edit.</sub>
