(* requires: NetSys Socket Word8Array Word8ArraySlice Word8VectorSlice OS Position Time *)
(* NET_SYS is Rune's extension: the members and their types. *)
structure TestNetSysSig =
struct
  structure N : NET_SYS = NetSys
  val () = T.check ("NetSys:NET_SYS/results", fn () =>
        let
          val _ : int -> bool = N.again
          val _ : int -> OS.syserror = N.error
          val _ : string * int -> int = N.check
          val _ : int list = [N.inet, N.inet6, N.unix, N.stream, N.dgram, N.raw, N.seqpacket, N.peek, N.oob,
                              N.dontRoute, N.waitAll, N.dontWait, N.readable, N.writable, N.priority, N.hangup,
                              N.failed, N.maxAddr]
          val _ : Word8Array.array * int -> string = N.addrAt
        in true end)
  val () = T.check ("NetSys:NET_SYS/sockets", fn () =>
        let
          val _ : int * int * int * bool -> int = N.socket
          val _ : int * int * bool -> int * int = N.socketPair
          val _ : int * bool option -> int = N.nonBlocking
          val _ : int * string -> int = N.bind
          val _ : int * int -> int = N.listen
          val _ : int * string -> int = N.connect
          val _ : int -> int = N.connectResult
          val _ : int * bool * Word8Array.array -> int = N.accept
          val _ : int * Word8ArraySlice.slice * int -> int = N.recv
          val _ : int * Word8VectorSlice.slice * int -> int = N.send
          val _ : int * Word8ArraySlice.slice * int -> int = N.sendArr
          val _ : int * Word8VectorSlice.slice list * int -> int = N.sendv
          val _ : int * Word8ArraySlice.slice * int * Word8Array.array -> int = N.recvFrom
          val _ : int * Word8VectorSlice.slice * int * string -> int = N.sendTo
          val _ : int * Word8ArraySlice.slice * int * string -> int = N.sendArrTo
          val _ : int * Word8ArraySlice.slice * int * Word8Array.array -> int = N.recvMsg
          val _ : int * Word8VectorSlice.slice list * int * string -> int = N.sendMsg
          val _ : int * Word8Array.array * (int * int) list * int * Word8Array.array -> int = N.recvBatch
          val _ : int * (string * Word8VectorSlice.slice) list * int -> int = N.sendBatch
          val _ : int * int -> int = N.shutdown
          val _ : int -> int = N.close
          val _ : int * Word8Array.array -> int = N.localAddr
          val _ : int * Word8Array.array -> int = N.peerAddr
          val _ : int * int * Position.int * int -> int = N.sendFile
        in true end)
  val () = T.check ("NetSys:NET_SYS/options", fn () =>
        let
          val _ : int list = [N.Opt.reuseAddr, N.Opt.reusePort, N.Opt.keepAlive, N.Opt.keepIdle, N.Opt.keepInterval,
                              N.Opt.keepCount, N.Opt.sendBuffer, N.Opt.receiveBuffer, N.Opt.broadcast, N.Opt.linger,
                              N.Opt.error, N.Opt.kind, N.Opt.bindToDevice, N.Opt.noDelay, N.Opt.userTimeout,
                              N.Opt.notSentLowWater, N.Opt.cork, N.Opt.fastOpen, N.Opt.v6Only, N.Opt.ttl,
                              N.Opt.trafficClass, N.Opt.dontFragment, N.Opt.mtu, N.Opt.multicastTtl,
                              N.Opt.multicastLoop, N.Opt.multicastInterface, N.Opt.join, N.Opt.leave,
                              N.Opt.receivePacketInfo, N.Opt.receiveTrafficClass, N.Opt.receiveHopLimit,
                              N.Opt.udpSegment, N.Opt.udpGro, N.Opt.tcpInfo, N.Opt.receiveLowWater, N.Opt.oobInline,
                              N.Opt.dontRoute, N.Opt.debug, N.Opt.nread, N.Opt.atMark, N.Opt.domain,
                              N.Opt.exclusiveAddrUse, N.Opt.peerCredentials, N.Opt.acceptConn]
          val _ : int * int -> int = N.getOpt
          val _ : int * int * int -> int = N.setOpt
          val _ : int * int * string -> int = N.setOptBytes
          val _ : int * int * Word8Array.array -> int = N.getOptBytes
        in true end)
  val () = T.check ("NetSys:NET_SYS/waiting", fn () =>
        let
          val _ : int * int * Time.time option -> int = N.wait
          val _ : bool -> int = N.Poller.create
          val _ : int * int * int * int -> int = N.Poller.control
          val _ : int * Word8Array.array * Time.time option -> int = N.Poller.wait
          val _ : int -> int = N.Poller.close
          val _ : int -> string = N.Poller.backend
        in true end)
  val () = T.check ("NetSys:NET_SYS/names", fn () =>
        let
          val _ : int -> exn = N.Resolver
          val _ : {host : string, service : string, family : int, kind : int, flags : int}
                  -> {canonical : string option, results : N.resolved list} = N.resolve
          val _ : N.resolved -> {kind : int, protocol : int, address : string} = fn r => r
          val _ : string * int -> string * string = N.nameInfo
          val _ : unit -> N.interface list = N.interfaces
          val _ : N.interface -> {name : string, index : int, flags : int, mtu : int, hardware : string,
                                  addresses : (int * string) list} = fn i => i
          val _ : string -> int = N.interfaceIndex
          val _ : int -> string = N.interfaceName
          val _ : string * string * Time.time option * Word8Array.array -> int = N.icmpEcho
        in true end)
  val () = T.check ("NetSys:NET_SYS/basis", fn () =>
        let
          val _ : (INetSock.inet, Socket.dgram) Socket.sock -> int = N.fromSocket
          val _ : int -> (INetSock.inet, Socket.dgram) Socket.sock = N.toSocket
          val _ : int -> OS.IO.iodesc = N.ioDesc
          val _ : unit -> int option = N.stableBytes
        in true end)
end
