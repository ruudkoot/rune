# structure NetSys

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; [Structures](../structures.md) &rsaquo; **NetSys**

|  |  |
| --- | --- |
| Signature | [`NET_SYS`](../sig/NET_SYS.md) |
| Status | extension |
| Members | 66 |
| Tests | 68 checks |
| Source | [lib/basis/netsys.sml](../../../../lib/basis/netsys.sml) |

## Synopsis

```sml
structure NetSys :> NET_SYS
```

NetSys: the system's networking calls, over the primitives `net_*`
(src/isa/prims.sml; runtime/sys/sys.h, Networking). Each passes its
arguments on as they are -- a slice as its array, its start and its
length, read or written in place -- and gives back what the system layer
answers; the encodings of the answers to the cold calls (names,
interfaces) are read here.

## Members

What each means is on [`NET_SYS`](../sig/NET_SYS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`interface`](../sig/NET_SYS.md#type-interface) | `{addresses : (int * string) list, flags : int, hardware : string, index : int, mtu : int, name : string}` |
| type | [`resolved`](../sig/NET_SYS.md#type-resolved) | `{address : string, kind : int, protocol : int}` |
| exception | [`Resolver`](../sig/NET_SYS.md#exn-resolver) | `of int` |
| val | [`accept`](../sig/NET_SYS.md#val-accept) | `int * bool * Word8Array.array -> int` |
| val | [`addrAt`](../sig/NET_SYS.md#val-addrat) | `Word8Array.array * int -> string` |
| val | [`again`](../sig/NET_SYS.md#val-again) | `int -> bool` |
| val | [`bind`](../sig/NET_SYS.md#val-bind) | `int * string -> int` |
| val | [`check`](../sig/NET_SYS.md#val-check) | `string * int -> int` |
| val | [`close`](../sig/NET_SYS.md#val-close) | `int -> int` |
| val | [`connect`](../sig/NET_SYS.md#val-connect) | `int * string -> int` |
| val | [`connectResult`](../sig/NET_SYS.md#val-connectresult) | `int -> int` |
| val | [`dgram`](../sig/NET_SYS.md#val-dgram) | `int` |
| val | [`dontRoute`](../sig/NET_SYS.md#val-dontroute) | `int` |
| val | [`dontWait`](../sig/NET_SYS.md#val-dontwait) | `int` |
| val | [`error`](../sig/NET_SYS.md#val-error) | `int -> RuneFailure.syserror` |
| val | [`failed`](../sig/NET_SYS.md#val-failed) | `int` |
| val | [`fromSocket`](../sig/NET_SYS.md#val-fromsocket) | `('a, 'b) RuneSocket.sock -> int` |
| val | [`getOpt`](../sig/NET_SYS.md#val-getopt) | `int * int -> int` |
| val | [`getOptBytes`](../sig/NET_SYS.md#val-getoptbytes) | `int * int * Word8Array.array -> int` |
| val | [`hangup`](../sig/NET_SYS.md#val-hangup) | `int` |
| val | [`icmpEcho`](../sig/NET_SYS.md#val-icmpecho) | `string * string * Time.time option * Word8Array.array -> int` |
| val | [`inet`](../sig/NET_SYS.md#val-inet) | `int` |
| val | [`inet6`](../sig/NET_SYS.md#val-inet6) | `int` |
| val | [`interfaceIndex`](../sig/NET_SYS.md#val-interfaceindex) | `string -> int` |
| val | [`interfaceName`](../sig/NET_SYS.md#val-interfacename) | `int -> string` |
| val | [`interfaces`](../sig/NET_SYS.md#val-interfaces) | `unit -> interface list` |
| val | [`ioDesc`](../sig/NET_SYS.md#val-iodesc) | `int -> RuneIODesc.iodesc` |
| val | [`listen`](../sig/NET_SYS.md#val-listen) | `int * int -> int` |
| val | [`localAddr`](../sig/NET_SYS.md#val-localaddr) | `int * Word8Array.array -> int` |
| val | [`maxAddr`](../sig/NET_SYS.md#val-maxaddr) | `int` |
| val | [`nameInfo`](../sig/NET_SYS.md#val-nameinfo) | `string * int -> string * string` |
| val | [`nonBlocking`](../sig/NET_SYS.md#val-nonblocking) | `int * bool option -> int` |
| val | [`oob`](../sig/NET_SYS.md#val-oob) | `int` |
| val | [`peek`](../sig/NET_SYS.md#val-peek) | `int` |
| val | [`peerAddr`](../sig/NET_SYS.md#val-peeraddr) | `int * Word8Array.array -> int` |
| val | [`priority`](../sig/NET_SYS.md#val-priority) | `int` |
| val | [`raw`](../sig/NET_SYS.md#val-raw) | `int` |
| val | [`readable`](../sig/NET_SYS.md#val-readable) | `int` |
| val | [`recv`](../sig/NET_SYS.md#val-recv) | `int * Word8ArraySlice.slice * int -> int` |
| val | [`recvBatch`](../sig/NET_SYS.md#val-recvbatch) | `int * Word8Array.array * (int * int) list * int * Word8Array.array -> int` |
| val | [`recvFrom`](../sig/NET_SYS.md#val-recvfrom) | `int * Word8ArraySlice.slice * int * Word8Array.array -> int` |
| val | [`recvMsg`](../sig/NET_SYS.md#val-recvmsg) | `int * Word8ArraySlice.slice * int * Word8Array.array -> int` |
| val | [`resolve`](../sig/NET_SYS.md#val-resolve) | `{family : int, flags : int, host : string, kind : int, service : string} -> {canonical : string option, results : resolved list}` |
| val | [`send`](../sig/NET_SYS.md#val-send) | `int * Word8VectorSlice.slice * int -> int` |
| val | [`sendArr`](../sig/NET_SYS.md#val-sendarr) | `int * Word8ArraySlice.slice * int -> int` |
| val | [`sendArrTo`](../sig/NET_SYS.md#val-sendarrto) | `int * Word8ArraySlice.slice * int * string -> int` |
| val | [`sendBatch`](../sig/NET_SYS.md#val-sendbatch) | `int * (string * Word8VectorSlice.slice) list * int -> int` |
| val | [`sendFile`](../sig/NET_SYS.md#val-sendfile) | `int * int * Position.int * int -> int` |
| val | [`sendMsg`](../sig/NET_SYS.md#val-sendmsg) | `int * Word8VectorSlice.slice list * int * string -> int` |
| val | [`sendTo`](../sig/NET_SYS.md#val-sendto) | `int * Word8VectorSlice.slice * int * string -> int` |
| val | [`sendv`](../sig/NET_SYS.md#val-sendv) | `int * Word8VectorSlice.slice list * int -> int` |
| val | [`seqpacket`](../sig/NET_SYS.md#val-seqpacket) | `int` |
| val | [`setOpt`](../sig/NET_SYS.md#val-setopt) | `int * int * int -> int` |
| val | [`setOptBytes`](../sig/NET_SYS.md#val-setoptbytes) | `int * int * string -> int` |
| val | [`shutdown`](../sig/NET_SYS.md#val-shutdown) | `int * int -> int` |
| val | [`socket`](../sig/NET_SYS.md#val-socket) | `int * int * int * bool -> int` |
| val | [`socketPair`](../sig/NET_SYS.md#val-socketpair) | `int * int * bool -> int * int` |
| val | [`stableBytes`](../sig/NET_SYS.md#val-stablebytes) | `unit -> int option` |
| val | [`stream`](../sig/NET_SYS.md#val-stream) | `int` |
| val | [`toSocket`](../sig/NET_SYS.md#val-tosocket) | `int -> ('a, 'b) RuneSocket.sock` |
| val | [`unix`](../sig/NET_SYS.md#val-unix) | `int` |
| val | [`wait`](../sig/NET_SYS.md#val-wait) | `int * int * Time.time option -> int` |
| val | [`waitAll`](../sig/NET_SYS.md#val-waitall) | `int` |
| val | [`writable`](../sig/NET_SYS.md#val-writable) | `int` |
| structure | [`Opt`](../str/NetSys.Opt.md) |  |
| structure | [`Poller`](../str/NetSys.Poller.md) |  |

---

<sub>Generated by runedoc from lib/basis/netsys.sml; do not edit.</sub>
