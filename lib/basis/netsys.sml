(* NetSys: the system's networking calls, over the primitives `net_*`
   (src/isa/prims.sml; runtime/sys/sys.h, Networking). Each passes its
   arguments on as they are -- a slice as its array, its start and its
   length, read or written in place -- and gives back what the system layer
   answers; the encodings of the answers to the cold calls (names,
   interfaces) are read here.

   Implements: NET_SYS

   Status: extension *)
structure NetSys =
struct
  local
    type bytes = RuneBytes.bytes
    val socket' = _prim "net_socket" : int * int * int * int -> int
    val socketPair' = _prim "net_socketpair" : int * int * int -> int list
    val nonBlocking' = _prim "net_nonblocking" : int * int -> int
    val bind' = _prim "net_bind" : int * string -> int
    val listen' = _prim "net_listen" : int * int -> int
    val connect' = _prim "net_connect" : int * string -> int
    val connectResult' = _prim "net_connect_result" : int -> int
    val accept' = _prim "net_accept" : int * int * bytes -> int
    val recv' = _prim "net_recv" : int * bytes * int * int * int -> int
    val send' = _prim "net_send" : int * string * int * int * int -> int
    val sendBytes' = _prim "net_send_bytes" : int * bytes * int * int * int -> int
    val sendv' = _prim "net_sendv" : int * string list * int list * int -> int
    val recvFrom' = _prim "net_recvfrom" : int * bytes * int * int * int * bytes -> int
    val sendTo' = _prim "net_sendto" : int * string * int * int * int * string -> int
    val sendToBytes' = _prim "net_sendto_bytes" : int * bytes * int * int * int * string -> int
    val recvMsg' = _prim "net_recvmsg" : int * bytes * int * int * int * bytes -> int
    val sendMsg' = _prim "net_sendmsg" : int * string list * int list * int * string -> int
    val recvBatch' = _prim "net_recvmmsg" : int * bytes * int list * int * bytes -> int
    val sendBatch' = _prim "net_sendmmsg" : int * string list * int list * int * string list -> int
    val shutdown' = _prim "net_shutdown" : int * int -> int
    val close' = _prim "net_close" : int -> int
    val localName' = _prim "net_local" : int * bytes -> int
    val peerName' = _prim "net_peer" : int * bytes -> int
    val getOpt' = _prim "net_getopt" : int * int -> int
    val setOpt' = _prim "net_setopt" : int * int * int -> int
    val setOptBytes' = _prim "net_setopt_bytes" : int * int * string -> int
    val getOptBytes' = _prim "net_getopt_bytes" : int * int * bytes -> int
    val wait' = _prim "net_wait" : int * int * int -> int
    val pollerNew' = _prim "net_poller_new" : int -> int
    val pollerCtl' = _prim "net_poller_ctl" : int * int * int * int -> int
    val pollerWait' = _prim "net_poller_wait" : int * bytes * int -> int
    val pollerClose' = _prim "net_poller_close" : int -> int
    val pollerBackend' = _prim "net_poller_backend" : int -> int
    val interfaces' = _prim "net_interfaces" : unit -> string
    val interfaceIndex' = _prim "net_if_index" : string -> int
    val interfaceName' = _prim "net_if_name" : int -> string
    val sendFile' = _prim "net_sendfile" : int * int * int * int -> int
    val icmpEcho' = _prim "net_icmp_echo" : string * string * int * bytes -> int
    val stableBytes' = _prim "net_stable_bytes" : unit -> int

    structure N = RuneNetSys

    fun bytesOf a = Word8Array.bytes a
    fun arrRun sl = let val (a, i, n) = Word8ArraySlice.base sl in (bytesOf a, i, n) end
    fun vecRun sl = let val (v, i, n) = Word8VectorSlice.base sl in (Word8Vector.toString v, i, n) end
    fun pieces slices =
      List.foldr (fn (sl, (vs, runs)) => let val (v, i, n) = vecRun sl in (v :: vs, i :: n :: runs) end)
                 ([], []) slices
    (* microseconds of a limit: ~1 for none, and for one too long to count *)
    fun micros NONE = ~1
      | micros (SOME t) =
          if Time.< (t, Time.zeroTime) then 0
          else IntInf.toInt (Time.toMicroseconds t) handle Overflow => ~1
    val byte = N.byteOf
    val u16 = N.u16
    val u32 = N.u32
  in
    exception Resolver = N.Resolver

    val again = N.again
    fun error r = if r >= 0 then raise Domain else RuneError.fromInt (~r)
    val check = N.checkNamed

    val inet = N.inet
    val inet6 = N.inet6
    val unix = N.unix
    val stream = N.stream
    val dgram = N.dgram
    val raw = N.raw
    val seqpacket = N.seqpacket
    val peek = N.peek
    val oob = N.oob
    val dontRoute = N.dontRoute
    val waitAll = N.waitAll
    val dontWait = N.dontWait
    val readable = N.readable
    val writable = N.writable
    val priority = N.priority
    val hangup = N.hangup
    val failed = N.failed
    val maxAddr = N.maxAddr

    fun addrAt (a, i) =
      let val b = bytesOf a
      in RuneBytes.extract (b, i, N.addrLength (fn k => Char.ord (RuneBytes.sub (b, i + k)))) end

    fun socket (domain, kind, protocol, nb) = socket' (domain, kind, protocol, if nb then 1 else 0)
    fun socketPair (domain, kind, nb) =
      case socketPair' (domain, kind, if nb then 1 else 0) of
        [a, b] => (a, b)
      | [r] => (ignore (check ("socketPair", r)); raise Fail "socketPair")
      | _ => raise Fail "socketPair"
    fun nonBlocking (h, mode) = nonBlocking' (h, case mode of NONE => ~1 | SOME true => 1 | SOME false => 0)
    fun bind (h, a) = bind' (h, a)
    fun listen (h, n) = listen' (h, n)
    fun connect (h, a) = connect' (h, a)
    fun connectResult h = connectResult' h
    fun accept (h, nb, peer) = accept' (h, if nb then 1 else 0, bytesOf peer)
    fun recv (h, sl, flags) = let val (b, i, n) = arrRun sl in recv' (h, b, i, n, flags) end
    fun send (h, sl, flags) = let val (v, i, n) = vecRun sl in send' (h, v, i, n, flags) end
    fun sendArr (h, sl, flags) = let val (b, i, n) = arrRun sl in sendBytes' (h, b, i, n, flags) end
    fun sendv (h, slices, flags) = let val (vs, runs) = pieces slices in sendv' (h, vs, runs, flags) end
    fun recvFrom (h, sl, flags, from) = let val (b, i, n) = arrRun sl in recvFrom' (h, b, i, n, flags, bytesOf from) end
    fun sendTo (h, sl, flags, a) = let val (v, i, n) = vecRun sl in sendTo' (h, v, i, n, flags, a) end
    fun sendArrTo (h, sl, flags, a) = let val (b, i, n) = arrRun sl in sendToBytes' (h, b, i, n, flags, a) end
    fun recvMsg (h, sl, flags, meta) = let val (b, i, n) = arrRun sl in recvMsg' (h, b, i, n, flags, bytesOf meta) end
    fun sendMsg (h, slices, flags, meta) = let val (vs, runs) = pieces slices in sendMsg' (h, vs, runs, flags, meta) end
    fun recvBatch (h, a, runs, flags, meta) =
      recvBatch' (h, bytesOf a, List.foldr (fn ((i, n), acc) => i :: n :: acc) [] runs, flags, bytesOf meta)
    fun sendBatch (h, datagrams : (string * Word8VectorSlice.slice) list, flags) =
      let val (vs, runs) = pieces (List.map #2 datagrams)
      in sendBatch' (h, vs, runs, flags, List.map #1 datagrams) end
    fun shutdown (h, how) = shutdown' (h, how)
    fun close h = close' h
    fun localAddr (h, out) = localName' (h, bytesOf out)
    fun peerAddr (h, out) = peerName' (h, bytesOf out)
    fun sendFile (h, fd, offset, n) =
      sendFile' (h, fd, (Position.toInt offset handle Overflow => ~1), n)

    structure Opt =
    struct
      val reuseAddr = 1
      val reusePort = 2
      val keepAlive = 3
      val keepIdle = 4
      val keepInterval = 5
      val keepCount = 6
      val sendBuffer = 7
      val receiveBuffer = 8
      val broadcast = 9
      val linger = 10
      val error = 11
      val kind = 12
      val bindToDevice = 13
      val noDelay = 14
      val userTimeout = 15
      val notSentLowWater = 16
      val cork = 17
      val fastOpen = 18
      val v6Only = 19
      val ttl = 20
      val trafficClass = 21
      val dontFragment = 22
      val mtu = 23
      val multicastTtl = 24
      val multicastLoop = 25
      val multicastInterface = 26
      val join = 27
      val leave = 28
      val receivePacketInfo = 29
      val receiveTrafficClass = 30
      val receiveHopLimit = 31
      val udpSegment = 32
      val udpGro = 33
      val tcpInfo = 34
      val receiveLowWater = 35
      val oobInline = 36
      val dontRoute = 37
      val debug = 38
      val nread = 39
      val atMark = 40
      val domain = 41
      val exclusiveAddrUse = 42
      val peerCredentials = 43
      val acceptConn = 44
    end

    fun getOpt (h, opt) = getOpt' (h, opt)
    fun setOpt (h, opt, v) = setOpt' (h, opt, v)
    fun setOptBytes (h, opt, v) = setOptBytes' (h, opt, v)
    fun getOptBytes (h, opt, out) = getOptBytes' (h, opt, bytesOf out)

    fun wait (h, events, limit) = wait' (h, events, micros limit)

    structure Poller =
    struct
      fun create portable = pollerNew' (if portable then 1 else 0)
      fun control (p, h, events, token) = pollerCtl' (p, h, events, token)
      fun wait (p, out, limit) = pollerWait' (p, bytesOf out, micros limit)
      fun close p = pollerClose' p
      fun backend p =
        case pollerBackend' p of
          0 => "epoll"
        | 1 => "poll"
        | 2 => "wsapoll"
        | r => (ignore (check ("Poller.backend", r)); "")
    end

    type resolved = {kind : int, protocol : int, address : string}
    val resolve = N.resolve
    val nameInfo = N.nameInfo

    type interface = {name : string, index : int, flags : int, mtu : int, hardware : string,
                      addresses : (int * string) list}

    fun interfaces () =
      let
        val s = interfaces' ()
        val _ = check ("interfaces", N.status s)
        val count = u16 (s, 4)
        val addr = N.addr
        val text = N.text
        fun addresses (0, i, acc) = (List.rev acc, i)
          | addresses (k, i, acc) =
              let val prefix = byte (s, i)
                  val (a, i') = addr (s, i + 1)
              in addresses (k - 1, i', (prefix, a) :: acc) end
        fun one (0, _, acc) = List.rev acc
          | one (k, i, acc) =
              let
                val (name, i) = text (s, i)
                val index = u32 (s, i)
                val flags = u32 (s, i + 4)
                val mtu = u32 (s, i + 8)
                val hw = byte (s, i + 12)
                val hardware = String.substring (s, i + 13, hw)
                val (addrs, i) = addresses (u16 (s, i + 13 + hw), i + 15 + hw, [])
              in
                one (k - 1, i, {name = name, index = index, flags = flags, mtu = mtu,
                                hardware = hardware, addresses = addrs} :: acc)
              end
      in one (count, 6, []) end

    fun interfaceIndex name = interfaceIndex' name
    fun interfaceName i = interfaceName' i

    fun icmpEcho (a, payload, limit, out) = icmpEcho' (a, payload, micros limit, bytesOf out)

    fun fromSocket (RuneSocket.SOCK h) = h
    fun toSocket h = RuneSocket.SOCK h
    fun ioDesc h = RuneIODesc.FD h
    fun stableBytes () = case stableBytes' () of ~1 => NONE | n => SOME n
  end
end
