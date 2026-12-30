(* Implements: NET_DRIVER

   The driver of the system's sockets (`sync`) is the only code of the
   library that names NetSys's calls that move data or wait (R1 of
   docs/plans/lib/net.md): every other structure goes through a driver. *)
structure NetDriver :> NET_DRIVER =
struct
  type sock = int
  datatype domain = Inet | Inet6 | Local
  datatype kind = Stream | Dgram | Raw

  type received = {source : SockAddr.t, destination : IpAddr.t option, interface : int option,
                   trafficClass : int option, hopLimit : int option, truncated : bool,
                   segmentSize : int option}
  type sending = {destination : SockAddr.t option, source : IpAddr.t option, interface : int option,
                  trafficClass : int option, segmentSize : int option}
  type interface = {name : string, index : int, up : bool, running : bool, loopback : bool,
                    multicast : bool, pointToPoint : bool, broadcast : bool, mtu : int option,
                    hardware : Word8Vector.vector, addresses : {addr : IpAddr.t, prefixLength : int} list}
  type poller = {update : sock * int * int -> unit,
                 wait : NetDeadline.t * int -> (int * int) list,
                 close : unit -> unit}
  type echo = {rtt : Time.time, hopLimit : int option, from : IpAddr.t}

  type t =
    {name : string,
     now : unit -> Time.time,
     sleep : NetDeadline.t -> unit,
     socket : domain * kind * int -> sock,
     socketPair : unit -> sock * sock,
     bind : sock * SockAddr.t -> unit,
     listen : sock * int -> unit,
     accept : sock * NetDeadline.t -> sock * SockAddr.t,
     tryAccept : sock -> (sock * SockAddr.t) option,
     connect : sock * SockAddr.t * NetDeadline.t -> unit,
     startConnect : sock * SockAddr.t -> bool,
     finishConnect : sock * SockAddr.t -> unit,
     recv : sock * Word8ArraySlice.slice * NetDeadline.t -> int,
     tryRecv : sock * Word8ArraySlice.slice -> int option,
     send : sock * Word8VectorSlice.slice list * NetDeadline.t -> int,
     trySend : sock * Word8VectorSlice.slice list -> int option,
     sendArr : sock * Word8ArraySlice.slice * NetDeadline.t -> int,
     recvFrom : sock * Word8ArraySlice.slice * NetDeadline.t -> int * SockAddr.t,
     tryRecvFrom : sock * Word8ArraySlice.slice -> (int * SockAddr.t) option,
     sendTo : sock * SockAddr.t * Word8VectorSlice.slice * NetDeadline.t -> int,
     trySendTo : sock * SockAddr.t * Word8VectorSlice.slice -> int option,
     recvMsg : sock * Word8ArraySlice.slice * NetDeadline.t -> int * received,
     sendMsg : sock * sending * Word8VectorSlice.slice list * NetDeadline.t -> int,
     recvBatch : sock * Word8ArraySlice.slice list * NetDeadline.t -> (int * SockAddr.t) list,
     sendBatch : sock * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -> int,
     shutdown : sock * int -> unit,
     close : sock -> unit,
     localAddr : sock -> SockAddr.t,
     peerAddr : sock -> SockAddr.t,
     getOpt : sock * int -> int,
     setOpt : sock * int * int -> unit,
     setOptBytes : sock * int * string -> unit,
     getOptBytes : sock * int * int -> Word8Vector.vector,
     poller : unit -> poller,
     resolve : {host : string, family : int, passive : bool} -> IpAddr.t list,
     reverse : IpAddr.t -> string list,
     interfaces : unit -> interface list,
     interfaceIndex : string -> int option,
     interfaceName : int -> string option,
     sendFile : sock * int * Position.int * int * NetDeadline.t -> int,
     icmpEcho : IpAddr.t * Word8Vector.vector * NetDeadline.t -> echo option}

  val readable = NetSys.readable
  val writable = NetSys.writable
  val hangup = NetSys.hangup
  val failed = NetSys.failed

  fun fail (operation, r, address) =
    raise NetError.Error {kind = NetError.fromSysError (NetSys.error r), operation = operation,
                          address = address, transferred = 0}
  fun timedOut (operation, address) = NetError.raiseKind (NetError.TimedOut, operation, address)

  local
    (* the slice's bytes as a string, for the records of a message *)
    fun arrayBytes (a, n) = Byte.unpackString (Word8ArraySlice.slice (a, 0, SOME n))

    (* Wait for h to be ready for ev, or raise TimedOut once d has passed. *)
    fun await (operation, h, ev, d, address) =
      let
        fun loop () =
          case NetDeadline.remaining d of
            SOME t =>
              if t = Time.zeroTime then timedOut (operation, address)
              else
                let val r = NetSys.wait (h, ev, SOME t)
                in if r < 0 then fail (operation, r, address) else if r = 0 then loop () else () end
          | NONE =>
              let val r = NetSys.wait (h, ev, NONE)
              in if r < 0 then fail (operation, r, address) else if r = 0 then loop () else () end
      in loop () end

    (* The operation f until it does not have to wait: its result, waiting
       for ev between tries. A deadline that has passed fails it before it
       is tried, though it would not have waited, so that a deadline set in
       the past stops every operation in its direction (R4). *)
    fun retry (operation, h, ev, d, address) f =
      let
        fun loop () =
          let val r = f ()
          in
            if r >= 0 then r
            else if NetSys.again r then (await (operation, h, ev, d, address); loop ())
            else fail (operation, r, address)
          end
      in if NetDeadline.expired d then timedOut (operation, address) else loop () end
    fun once (operation, address) f =
      let val r = f ()
      in if r >= 0 then SOME r else if NetSys.again r then NONE else fail (operation, r, address) end

    fun domainOf Inet = NetSys.inet
      | domainOf Inet6 = NetSys.inet6
      | domainOf Local = NetSys.unix
    fun kindOf Stream = NetSys.stream
      | kindOf Dgram = NetSys.dgram
      | kindOf Raw = NetSys.raw

    fun addressBuffer () = Word8Array.array (NetSys.maxAddr, 0w0)
    fun decoded (operation, s) =
      case NetCodec.decode s of
        SOME a => a
      | NONE => SockAddr.Unix ""

    fun splitAt (k, xs) =
      let
        fun go (0, rest, acc) = (List.rev acc, rest)
          | go (_, [], acc) = (List.rev acc, [])
          | go (n, x :: rest, acc) = go (n - 1, rest, x :: acc)
      in go (k, xs, []) end

    fun firstPieces (xs, k) = #1 (splitAt (k, xs))

    fun send1 (_, []) = 0
      | send1 (h, [sl]) = NetSys.send (h, sl, 0)
      | send1 (h, slices) = NetSys.sendv (h, firstPieces (slices, 1024), 0)

    fun received (n, meta) : int * received =
      let
        val mlen = Word8Array.length meta
        fun at i = Word8.toInt (Word8Array.sub (meta, i))
        val length =
          if mlen < 2 then 0
          else Int.min (mlen, at 0 * 256 + at 1)
        val s = if length < 2 then "" else arrayBytes (meta, length)
        val (source, k) = if length < 2 then (NONE, 0) else NetCodec.decodeAt (s, 2)
        val records = if length < 2 then [] else NetCodec.records (s, 2 + k, length)
        fun find t = List.find (fn (t', _) => t = t') records
        val (destination, interface) =
          case find 1 of
            SOME (_, v) =>
              if size v >= 4 then (NetCodec.ipOf (String.extract (v, 4, NONE)), SOME (NetCodec.u32 (v, 0)))
              else (NONE, NONE)
          | NONE => (NONE, NONE)
      in
        (n, {source = case source of SOME a => a | NONE => SockAddr.Unix "",
             destination = destination, interface = interface,
             trafficClass = Option.mapPartial (fn (_, v) => if size v >= 1 then SOME (NetCodec.byte (v, 0)) else NONE) (find 2),
             hopLimit = Option.mapPartial (fn (_, v) => if size v >= 1 then SOME (NetCodec.byte (v, 0)) else NONE) (find 3),
             truncated = isSome (find 5),
             segmentSize = Option.mapPartial (fn (_, v) => if size v >= 2 then SOME (NetCodec.u16 (v, 0)) else NONE) (find 4)})
      end

    fun sendingMeta ({destination, source, interface, trafficClass, segmentSize} : sending) =
      let
        val dest = case destination of SOME a => NetCodec.encode a | NONE => NetCodec.none
        val family = case (destination, source) of
                       (SOME (SockAddr.Ip {addr, ...}), _) => SOME (IpAddr.version addr)
                     | (_, SOME a) => SOME (IpAddr.version a)
                     | _ => NONE
        val pktinfo =
          case (source, interface) of
            (NONE, NONE) => ""
          | _ =>
              let
                val from = case (source, family) of
                             (SOME a, _) => a
                           | (NONE, SOME IpAddr.V6) => IpAddr.anyV6
                           | _ => IpAddr.anyV4
                val v = NetCodec.be32 (getOpt (interface, 0)) ^ NetCodec.encodeIp from
              in "\001" ^ String.str (Char.chr (size v)) ^ v end
        val tclass =
          case trafficClass of
            SOME t =>
              if t < 0 orelse t > 255 then NetError.raiseKind (NetError.Other NONE, "send", destination)
              else "\002\001" ^ String.str (Char.chr t)
          | NONE => ""
        val segment =
          case segmentSize of
            SOME n =>
              if n < 0 orelse n > 65535 then NetError.raiseKind (NetError.Other NONE, "send", destination)
              else "\004\002" ^ NetCodec.be16 n
          | NONE => ""
      in dest ^ pktinfo ^ tclass ^ segment end

    fun resolverError k =
      NetError.raiseKind (case k of 1 => NetError.NameNotFound | 2 => NetError.NameTemporary | _ => NetError.NameFailure,
                          "resolve", NONE)

    fun distinct [] = []
      | distinct (x :: r) = x :: distinct (List.filter (fn y => y <> x) r)

    fun interfaceOf {name, index, flags, mtu, hardware, addresses} : interface =
      let fun bit b = (flags div b) mod 2 = 1
      in
        {name = name, index = index, up = bit 1, running = bit 2, loopback = bit 4, multicast = bit 8,
         pointToPoint = bit 16, broadcast = bit 32, mtu = if mtu > 0 then SOME mtu else NONE,
         hardware = Byte.stringToBytes hardware,
         addresses = List.mapPartial (fn (p, a) => Option.map (fn ip => {addr = ip, prefixLength = p}) (NetCodec.ipOf a))
                                     addresses}
      end

    (* A set with nothing in it, which the driver sleeps in: a wait the
       user's interrupt ends (NetSys.Poller.wait). *)
    val sleeper = Atomic.new ~1
    (* the ticket that names it: of two fibers that make one at once the
       second closes its own and takes the first's *)
    fun ensureSleeper () =
      let val k = Atomic.ticket sleeper
      in
        if Atomic.value k >= 0 then k
        else
          let val p = NetSys.Poller.create false
          in
            if p < 0 then fail ("sleep", p, NONE)
            else if Atomic.compareAndSet (sleeper, k, p) then ()
            else ignore (NetSys.Poller.close p);
            ensureSleeper ()
          end
      end
    fun sleep d =
      let
        val records = Word8Array.array (8, 0w0)
        fun waitOnce (tOpt, retried) =
          let
            val k = ensureSleeper ()
            val r = NetSys.Poller.wait (Atomic.value k, records, tOpt)
          in
            if r >= 0 then ()
            else if not retried andalso NetError.fromSysError (NetSys.error r) = NetError.Closed then
              (ignore (Atomic.compareAndSet (sleeper, k, ~1)); waitOnce (tOpt, true))
            else fail ("sleep", r, NONE)
          end
        fun loop () =
          case NetDeadline.remaining d of
            SOME t =>
              if Time.<= (t, Time.zeroTime) then ()
              else (waitOnce (SOME t, false); loop ())
          | NONE => (waitOnce (NONE, false); loop ())
      in loop () end

    fun newPoller () : poller =
      let
        val p = NetSys.Poller.create false
        val () = if p < 0 then fail ("poller", p, NONE) else ()
        val closed = ref false
        val records = ref (Word8Array.array (64 * 8, 0w0))
        fun update (h, events, token) =
          if !closed then NetError.raiseKind (NetError.Closed, "poll", NONE)
          else
            let val r = NetSys.Poller.control (p, h, events, token)
            in if r < 0 then fail ("poll", r, NONE) else () end
        fun wait (d, max) =
          if !closed then NetError.raiseKind (NetError.Closed, "poll", NONE)
          else if max <= 0 then []
          else
            let
              val cap = Int.min (max, 1048576)
              val () = if Word8Array.length (!records) < 8 * cap then records := Word8Array.array (8 * cap, 0w0) else ()
              val n = NetSys.Poller.wait (p, !records, NetDeadline.remaining d)
              val () = if n < 0 then fail ("poll", n, NONE) else ()
              fun word i = LargeWord.toInt (PackWord32Big.subArr (!records, i))
            in List.tabulate (Int.min (n, cap), fn i => (word (2 * i), word (2 * i + 1))) end
        fun close () =
          if !closed then ()
          else (closed := true; ignore (NetSys.Poller.close p))
      in {update = update, wait = wait, close = close} end

    fun syncConnect (h, a, d) =
      if NetDeadline.expired d then timedOut ("connect", SOME a)
      else
        let val r = NetSys.connect (h, NetCodec.encode a)
        in
          if r >= 0 then ()
          else if NetSys.again r then
            let
              val () = await ("connect", h, NetSys.writable, d, SOME a)
                       handle e as NetError.Error {kind = NetError.TimedOut, ...} =>
                         (* a refusal WSAPoll did not report is still a refusal *)
                         let val c = NetSys.connectResult h in if c < 0 then fail ("connect", c, SOME a) else raise e end
              val c = NetSys.connectResult h
            in if c < 0 then fail ("connect", c, SOME a) else () end
          else fail ("connect", r, SOME a)
        end

    fun batchRuns slices =
      case slices of
        [] => NONE
      | first :: _ =>
          let
            val (base, _, _) = Word8ArraySlice.base first
            fun same sl = let val (b, _, _) = Word8ArraySlice.base sl in b = base end
          in
            if List.all same slices
            then SOME (base, List.map (fn sl => let val (_, i, n) = Word8ArraySlice.base sl in (i, n) end) slices)
            else NONE
          end
  in
    val sync : t =
      {name = "sync",
       now = Runtime.clock,
       sleep = sleep,
       socket = fn (domain, kind, protocol) =>
         let val r = NetSys.socket (domainOf domain, kindOf kind, protocol, true)
         in if r < 0 then fail ("socket", r, NONE) else r end,
       socketPair = fn () =>
         NetSys.socketPair (NetSys.unix, NetSys.stream, true)
         handle OS.SysErr (_, SOME e) => NetError.raiseKind (NetError.fromSysError e, "socketPair", NONE)
              | OS.SysErr (_, NONE) => NetError.raiseKind (NetError.Other NONE, "socketPair", NONE),
       bind = fn (h, a) => let val r = NetSys.bind (h, NetCodec.encode a) in if r < 0 then fail ("bind", r, SOME a) else () end,
       listen = fn (h, n) => let val r = NetSys.listen (h, n) in if r < 0 then fail ("listen", r, NONE) else () end,
       accept = fn (h, d) =>
         let
           val buffer = addressBuffer ()
           val r = retry ("accept", h, NetSys.readable, d, NONE) (fn () => NetSys.accept (h, true, buffer))
         in (r, decoded ("accept", NetSys.addrAt (buffer, 0))) end,
       tryAccept = fn h =>
         let val buffer = addressBuffer ()
         in Option.map (fn r => (r, decoded ("accept", NetSys.addrAt (buffer, 0))))
                       (once ("accept", NONE) (fn () => NetSys.accept (h, true, buffer)))
         end,
       connect = syncConnect,
       startConnect = fn (h, a) =>
         let val r = NetSys.connect (h, NetCodec.encode a)
         in if r >= 0 then true else if NetSys.again r then false else fail ("connect", r, SOME a) end,
       finishConnect = fn (h, a) =>
         let val c = NetSys.connectResult h in if c < 0 then fail ("connect", c, SOME a) else () end,
       recv = fn (h, sl, d) => retry ("read", h, NetSys.readable, d, NONE) (fn () => NetSys.recv (h, sl, 0)),
       tryRecv = fn (h, sl) => once ("read", NONE) (fn () => NetSys.recv (h, sl, 0)),
       send = fn (h, slices, d) => retry ("write", h, NetSys.writable, d, NONE) (fn () => send1 (h, slices)),
       trySend = fn (h, slices) => once ("write", NONE) (fn () => send1 (h, slices)),
       sendArr = fn (h, sl, d) => retry ("write", h, NetSys.writable, d, NONE) (fn () => NetSys.sendArr (h, sl, 0)),
       recvFrom = fn (h, sl, d) =>
         let
           val buffer = addressBuffer ()
           val n = retry ("receive", h, NetSys.readable, d, NONE) (fn () => NetSys.recvFrom (h, sl, 0, buffer))
         in (n, decoded ("receive", NetSys.addrAt (buffer, 0))) end,
       tryRecvFrom = fn (h, sl) =>
         let val buffer = addressBuffer ()
         in Option.map (fn n => (n, decoded ("receive", NetSys.addrAt (buffer, 0))))
                       (once ("receive", NONE) (fn () => NetSys.recvFrom (h, sl, 0, buffer)))
         end,
       sendTo = fn (h, a, sl, d) =>
         let val enc = NetCodec.encode a
         in retry ("send", h, NetSys.writable, d, SOME a) (fn () => NetSys.sendTo (h, sl, 0, enc)) end,
       trySendTo = fn (h, a, sl) =>
         let val enc = NetCodec.encode a
         in once ("send", SOME a) (fn () => NetSys.sendTo (h, sl, 0, enc)) end,
       recvMsg = fn (h, sl, d) =>
         let
           val meta = Word8Array.array (512, 0w0)
           val n = retry ("receive", h, NetSys.readable, d, NONE) (fn () => NetSys.recvMsg (h, sl, 0, meta))
         in received (n, meta) end,
       sendMsg = fn (h, sending, slices, d) =>
         let
           val meta = sendingMeta sending
           val pieces =
             if List.length slices > 1024 then [Word8VectorSlice.full (Word8VectorSlice.concat slices)]
             else slices
         in retry ("send", h, NetSys.writable, d, #destination sending) (fn () => NetSys.sendMsg (h, pieces, 0, meta)) end,
       recvBatch = fn (h, slices, d) =>
         (case batchRuns slices of
            SOME (base, runs) =>
              let
                val (chunk0, rest0) = splitAt (64, runs)
                val meta = Word8Array.array (List.length chunk0 * (5 + NetSys.maxAddr), 0w0)
                val mlen = Word8Array.length meta
                fun at i = Word8.toInt (Word8Array.sub (meta, i))
                fun parseMeta (k, i, acc) =
                  if k <= 0 orelse mlen - i < 6 then List.rev acc
                  else
                    let
                      val len = ((at i * 256 + at (i + 1)) * 256 + at (i + 2)) * 256 + at (i + 3)
                      val a = NetSys.addrAt (meta, i + 5)
                    in parseMeta (k - 1, i + 5 + size a, (len, decoded ("receive", a)) :: acc) end
                val n0 = retry ("receive", h, NetSys.readable, d, NONE) (fn () => NetSys.recvBatch (h, base, chunk0, 0, meta))
                val got0 = parseMeta (n0, 0, [])
                fun drain ([], accRev) = List.concat (List.rev accRev)
                  | drain (rem, accRev) =
                      let val (ch, more) = splitAt (64, rem)
                      in
                        case once ("receive", NONE) (fn () => NetSys.recvBatch (h, base, ch, 0, meta)) of
                          NONE => List.concat (List.rev accRev)
                        | SOME k =>
                            let val got = parseMeta (k, 0, [])
                            in if k < List.length ch then List.concat (List.rev (got :: accRev))
                               else drain (more, got :: accRev)
                            end
                      end
              in
                if n0 < List.length chunk0 orelse null rest0 then got0
                else drain (rest0, [got0])
              end
          | NONE =>
              (* slices of several arrays: one datagram at a time *)
              (case slices of
                 [] => []
               | first :: rest =>
                   let
                     val buffer = addressBuffer ()
                     val n = retry ("receive", h, NetSys.readable, d, NONE) (fn () => NetSys.recvFrom (h, first, 0, buffer))
                     val one = (n, decoded ("receive", NetSys.addrAt (buffer, 0)))
                     fun more [] = []
                       | more (sl :: r) =
                           case once ("receive", NONE) (fn () => NetSys.recvFrom (h, sl, 0, buffer)) of
                             SOME k => (k, decoded ("receive", NetSys.addrAt (buffer, 0))) :: more r
                           | NONE => []
                   in one :: more rest end)),
       sendBatch = fn (h, datagrams, d) =>
         let val encoded = List.map (fn (a, sl) => (NetCodec.encode a, sl)) datagrams
         in
           case encoded of
             [] => 0
           | _ =>
               let
                 val (chunk0, rest0) = splitAt (64, encoded)
                 val n0 = retry ("send", h, NetSys.writable, d, NONE) (fn () => NetSys.sendBatch (h, chunk0, 0))
                 fun drain ([], total) = total
                   | drain (rem, total) =
                       let val (ch, more) = splitAt (64, rem)
                       in
                         (case once ("send", NONE) (fn () => NetSys.sendBatch (h, ch, 0)) of
                            NONE => total
                          | SOME k => if k < List.length ch then total + k else drain (more, total + k))
                         handle NetError.Error {kind, operation, address, transferred} =>
                           raise NetError.Error {kind = kind, operation = operation, address = address,
                                                 transferred = total + transferred}
                       end
               in if n0 < List.length chunk0 orelse null rest0 then n0 else drain (rest0, n0) end
         end,
       shutdown = fn (h, how) => let val r = NetSys.shutdown (h, how) in if r < 0 then fail ("shutdown", r, NONE) else () end,
       close = fn h => let val r = NetSys.close h in if r < 0 then fail ("close", r, NONE) else () end,
       localAddr = fn h =>
         let val buffer = addressBuffer ()
             val r = NetSys.localAddr (h, buffer)
         in if r < 0 then fail ("localAddr", r, NONE) else decoded ("localAddr", NetSys.addrAt (buffer, 0)) end,
       peerAddr = fn h =>
         let val buffer = addressBuffer ()
             val r = NetSys.peerAddr (h, buffer)
         in if r < 0 then fail ("peerAddr", r, NONE) else decoded ("peerAddr", NetSys.addrAt (buffer, 0)) end,
       getOpt = fn (h, opt) => let val r = NetSys.getOpt (h, opt) in if r < 0 then fail ("getOpt", r, NONE) else r end,
       setOpt = fn (h, opt, v) => let val r = NetSys.setOpt (h, opt, v) in if r < 0 then fail ("setOpt", r, NONE) else () end,
       setOptBytes = fn (h, opt, v) =>
         let val r = NetSys.setOptBytes (h, opt, v) in if r < 0 then fail ("setOpt", r, NONE) else () end,
       getOptBytes = fn (h, opt, cap) =>
         let
           val out = Word8Array.array (Int.max (cap, 0), 0w0)
           val r = NetSys.getOptBytes (h, opt, out)
         in if r < 0 then fail ("getOpt", r, NONE)
            else Word8ArraySlice.vector (Word8ArraySlice.slice (out, 0, SOME (Int.min (r, Word8Array.length out))))
         end,
       poller = newPoller,
       (* the families the machine has first (AI_ADDRCONFIG), and all of
          them where that leaves nothing: glibc counts no loopback address,
          so that a machine with only its loopback interface -- a container,
          a namespace -- would otherwise find no name at all *)
       resolve = fn {host, family, passive} =>
         let
           fun ask flags =
             List.mapPartial (fn {address, ...} => NetCodec.ipOf address)
               (#results (NetSys.resolve {host = host, service = "", family = family, kind = 1,
                                          flags = (if passive then 1 else 0) + flags}))
           val found =
             (case ask 8 handle NetSys.Resolver k => if k = 1 orelse k = 4 then [] else raise NetSys.Resolver k of
                [] => ask 0
              | some => some)
             handle NetSys.Resolver k => resolverError k
                  | OS.SysErr (_, SOME e) => NetError.raiseKind (NetError.fromSysError e, "resolve", NONE)
                  | OS.SysErr (_, NONE) => NetError.raiseKind (NetError.Other NONE, "resolve", NONE)
         in
           if null found then resolverError 1 else distinct found
         end,
       reverse = fn a =>
         ([#1 (NetSys.nameInfo (NetCodec.encodeIp a, 4))]
          handle NetSys.Resolver 1 => []
               | NetSys.Resolver k => resolverError k
               | OS.SysErr (_, SOME e) => NetError.raiseKind (NetError.fromSysError e, "reverse", NONE)
               | OS.SysErr (_, NONE) => NetError.raiseKind (NetError.Other NONE, "reverse", NONE)),
       interfaces = fn () =>
         (List.map interfaceOf (NetSys.interfaces ())
          handle OS.SysErr (_, SOME e) => NetError.raiseKind (NetError.fromSysError e, "interfaces", NONE)
               | OS.SysErr (_, NONE) => NetError.raiseKind (NetError.Other NONE, "interfaces", NONE)),
       interfaceIndex = fn name => (case NetSys.interfaceIndex name of 0 => NONE | i => if i < 0 then NONE else SOME i),
       interfaceName = fn i => (case NetSys.interfaceName i of "" => NONE | n => SOME n),
       sendFile = fn (h, fd, offset, n, d) =>
         retry ("sendFile", h, NetSys.writable, d, NONE) (fn () => NetSys.sendFile (h, fd, offset, n)),
       icmpEcho = fn (a, payload, d) =>
         let
           val out = Word8Array.array (5 + NetSys.maxAddr, 0w0)
           val r = NetSys.icmpEcho (NetCodec.encodeIp a, Byte.bytesToString payload, NetDeadline.remaining d, out)
         in
           if r >= 0 then
             let
               fun at i = Word8.toInt (Word8Array.sub (out, i))
               val micros = ((at 0 * 256 + at 1) * 256 + at 2) * 256 + at 3
               val from = getOpt (NetCodec.ipOf (NetSys.addrAt (out, 5)), a)
             in SOME {rtt = Time.fromMicroseconds (IntInf.fromInt micros),
                      hopLimit = if at 4 = 0 then NONE else SOME (at 4), from = from}
             end
           else if NetError.fromSysError (NetSys.error r) = NetError.Unsupported then NONE
           else if NetError.fromSysError (NetSys.error r) = NetError.TimedOut then timedOut ("echo", SOME (SockAddr.ip (a, 0)))
           else fail ("echo", r, SOME (SockAddr.ip (a, 0)))
         end}
  end

  (* the driver of the calling fiber: `using` in one changes no other's *)
  val currentDriver : t Fiber.key = Fiber.key ()
  fun current () = getOpt (Fiber.getLocal currentDriver, sync)
  fun using (d : t, f) =
    let
      val old = current ()
      fun set d = (Fiber.setLocal (currentDriver, d); Fiber.setLocal (NetClock.now, #now d))
      fun restore () = set old
    in
      set d;
      (f () before restore ()) handle e => (restore (); raise e)
    end
end
