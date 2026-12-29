(* A world as a heap of events on a virtual clock.

   Implements: SIM_NET *)
structure SimNet :> SIM_NET =
struct
  (* Each event is a function that the clock calls when it gets there: a
     segment of a stream reaching the other end, a datagram, a refusal
     coming back, an echo. A socket is a record of the world's, numbered
     across all of its hosts, so that one poller -- the shared loop's --
     waits on the sockets of every host. A stream sends its segments
     through a queue of its own, its wire, which holds them while a
     partition lasts, so that they arrive in order. A wait runs the loop a
     step or the network an instant at a time, so that whoever waits sees
     what it waits for at the instant it happens. *)

  structure E = NetError
  structure D = NetDriver
  structure O = NetSys.Opt

  exception Stuck of string

  (* ---- queues *)
  structure Queue =
  struct
    type 'a t = {front : 'a list ref, back : 'a list ref, len : int ref}
    fun new () : 'a t = {front = ref [], back = ref [], len = ref 0}
    fun push ({back, len, ...} : 'a t, x) = (back := x :: !back; len := !len + 1)
    fun settle ({front, back, ...} : 'a t) =
      case !front of [] => (front := List.rev (!back); back := []) | _ => ()
    fun peek (q as {front, ...} : 'a t) = (settle q; case !front of x :: _ => SOME x | [] => NONE)
    fun pop (q as {front, len, ...} : 'a t) =
      (settle q; case !front of x :: r => (front := r; len := !len - 1; SOME x) | [] => NONE)
    fun isEmpty ({len, ...} : 'a t) = !len = 0
    fun toList ({front, back, ...} : 'a t) = !front @ List.rev (!back)
    fun length ({len, ...} : 'a t) = !len
    fun clear ({front, back, len} : 'a t) = (front := []; back := []; len := 0)
  end

  (* ---- time *)
  val zero = Time.zeroTime
  val maxTime : Time.time = Time.fromMicroseconds (IntInf.fromInt (valOf Int.maxInt))
  fun later (a, b) = if Time.< (a, b) then b else a
  fun addTime (a, b) = Time.+ (a, b) handle Time.Time => maxTime
  fun fromMicrosClamped (us : IntInf.int) : Time.time =
    if IntInf.<= (us, IntInf.fromInt 0) then zero
    else (Time.fromMicroseconds us handle Time.Time => maxTime)
  fun timeText t =
    let
      val n = Time.toMicroseconds t
      val f = IntInf.toString (IntInf.rem (n, 1000000))
    in IntInf.toString (IntInf.quot (n, 1000000)) ^ "." ^ CharVector.tabulate (6 - size f, fn _ => #"0") ^ f end

  (* ---- the world *)
  (* a syn carries how many times it has been sent again *)
  datatype segment = Syn of int | SynAck | Data of Word8Vector.vector | Fin | Rst

  datatype state = Idle | Listening | Connecting | Open | Failed of E.kind | Shut

  (* a segment on its way: when it arrives (moved on by a partition), and to
     which host *)
  type item = {at : Time.time ref, seg : segment, dst : int}

  type datagram = {data : Word8Vector.vector, source : SockAddr.t, dest : IpAddr.t option,
                   trafficClass : int, hopLimit : int, interface : int}

  (* a socket: `peer` is the socket at the other end of a stream; `unread`
     the bytes of `inbox` (the first `offset` of its first vector read);
     `outstanding` the bytes written that the peer has not read; `told`
     whether a reset has been reported by a read *)
  type sock = {id : int, host : int, domain : D.domain, kind : D.kind,
               localAddr : SockAddr.t option ref, remote : SockAddr.t option ref,
               state : state ref, peer : int ref, opts : (int * int) list ref, pending : int ref,
               inbox : Word8Vector.vector Queue.t, offset : int ref, unread : int ref,
               eof : bool ref, reset : bool ref, told : bool ref, readShut : bool ref, writeShut : bool ref,
               outstanding : int ref, wire : item Queue.t, last : Time.time ref, stalled : bool ref,
               datagrams : datagram Queue.t, queued : int ref,
               backlog : int ref, accepts : int Queue.t, retransmits : int ref}

  (* a host: `socks` the sockets with an address, in the order they took it *)
  type node = {id : int, stamp : unit ref, name : string, addresses : IpAddr.t list, nextPort : int ref,
               socks : int list ref, driver : D.t option ref}

  type host = node

  type event = {at : Time.time, seq : int, run : unit -> unit}

  type path = {latency : Time.time, loss : real, bandwidth : int option}

  (* `progress` counts what changes the world, so that a wait knows whether
     the loop's step did anything; `inLoop` is set while the world runs its
     loop, which a function of it must not run again *)
  type world = {stamp : unit ref, rng : Random.gen ref, latency : Time.time * Time.time, loss : real,
                reorder : real, mtu : int, clock : Time.time ref,
                heap : event array ref, size : int ref, seq : int ref,
                nodes : node option array ref, nodeCount : int ref,
                links : (int * int * path) list ref,
                busy : (int * int * Time.time ref) list ref, partitions : (int list * int list) list ref,
                socks : sock option array ref, next : int ref,
                stalled : int list ref, held : (unit -> unit) list ref,
                lines : string list ref, progress : int ref,
                loop : NetLoop.loop option ref, inLoop : bool ref, loopStalled : bool ref, wdriver : D.t option ref}

  (* the first socket's number: above every descriptor of the system, so
     that one given to NetSys by mistake is no socket of the program's *)
  val firstSock = 16777216

  fun touch (w : world) = #progress w := !(#progress w) + 1
  fun nodeOf (w : world, id) = valOf (Array.sub (!(#nodes w), id))
  fun nodesList (w : world) = List.tabulate (!(#nodeCount w), fn i => nodeOf (w, i))
  fun sockAt (w : world, id) = valOf (Array.sub (!(#socks w), id - firstSock))
  fun peerOf (w, s : sock) = if !(#peer s) < 0 then NONE else SOME (sockAt (w, !(#peer s)))

  fun note (w : world, who, text) =
    #lines w := (timeText (!(#clock w)) ^ " " ^ (case who of SOME h => #name (nodeOf (w, h)) ^ ": " | NONE => "") ^ text)
                :: !(#lines w)

  (* ---- draws *)
  fun draw (w : world) = let val (x, g) = Random.real (!(#rng w)) in #rng w := g; x end
  fun drawUpTo (w : world, n) = let val (x, g) = Random.int (0, n) (!(#rng w)) in #rng w := g; x end

  (* ---- the heap of events *)
  val noEvent : event = {at = zero, seq = 0, run = fn () => ()}
  fun before' (a : event, b : event) = Time.< (#at a, #at b) orelse (#at a = #at b andalso #seq a < #seq b)

  fun schedule (w : world, at, f) =
    let
      val e = {at = later (at, !(#clock w)), seq = !(#seq w), run = f}
      val () = #seq w := !(#seq w) + 1
      val () =
        if !(#size w) = Array.length (!(#heap w)) then
          let val bigger = Array.array (2 * !(#size w), noEvent)
          in Array.copy {src = !(#heap w), dst = bigger, di = 0}; #heap w := bigger end
        else ()
      val h = !(#heap w)
      fun up i =
        if i = 0 then Array.update (h, 0, e)
        else
          let val parent = (i - 1) div 2
          in if before' (e, Array.sub (h, parent)) then (Array.update (h, i, Array.sub (h, parent)); up parent)
             else Array.update (h, i, e)
          end
    in up (!(#size w)); #size w := !(#size w) + 1 end

  fun top (w : world) = if !(#size w) = 0 then NONE else SOME (Array.sub (!(#heap w), 0))

  fun pop (w : world) =
    let
      val h = !(#heap w)
      val first = Array.sub (h, 0)
      val n = !(#size w) - 1
      val last = Array.sub (h, n)
      fun down i =
        let
          val l = 2 * i + 1 and r = 2 * i + 2
          val least = if l < n andalso before' (Array.sub (h, l), last) then l else ~1
          val least = if r < n andalso before' (Array.sub (h, r), if least < 0 then last else Array.sub (h, least))
                      then r else least
        in
          if least < 0 then Array.update (h, i, last)
          else (Array.update (h, i, Array.sub (h, least)); down least)
        end
    in #size w := n; Array.update (h, n, noEvent); if n > 0 then down 0 else (); first end

  (* ---- paths *)
  fun linkOf (w : world, a, b) =
    Option.map #3 (List.find (fn (x, y, _) => (x = a andalso y = b) orelse (x = b andalso y = a)) (!(#links w)))

  (* the latency of a datagram or segment from a to b, drawn *)
  fun delay (w : world, a, b) =
    if a = b then zero
    else
      case linkOf (w, a, b) of
        SOME {latency, ...} => latency
      | NONE =>
          let val (lo, hi) = #latency w
          in
            if lo = hi then lo
            else
              let
                val diff = IntInf.- (Time.toMicroseconds hi, Time.toMicroseconds lo)
                val offset =
                  if IntInf.<= (diff, IntInf.fromInt (valOf Int.maxInt)) then
                    IntInf.fromInt (drawUpTo (w, IntInf.toInt diff))
                  else
                    let val (r, g) = Random.word64 (!(#rng w))
                    in #rng w := g; IntInf.rem (Word64.toLargeInt r, IntInf.+ (diff, IntInf.fromInt 1)) end
              in addTime (lo, fromMicrosClamped offset) end
          end

  fun greatestDelay (w : world, a, b) =
    case linkOf (w, a, b) of SOME {latency, ...} => latency | NONE => #2 (#latency w)

  fun roundTrip (w : world, a, b) =
    if a = b then zero
    else case linkOf (w, a, b) of
           SOME {latency, ...} => addTime (latency, latency)
         | NONE => addTime (#1 (#latency w), #2 (#latency w))

  fun lost (w : world, a, b) =
    a <> b andalso
    (let val p = case linkOf (w, a, b) of SOME {loss, ...} => loss | NONE => #loss w
     in p > 0.0 andalso draw w < p end)

  (* when the last of `bytes` leaves a for b, on a link of limited bandwidth *)
  fun departure (w : world, a, b, bytes) =
    case (a = b, linkOf (w, a, b)) of
      (false, SOME {bandwidth = SOME bw, ...}) =>
        let
          val busy =
            case List.find (fn (x, y, _) => x = a andalso y = b) (!(#busy w)) of
              SOME (_, _, r) => r
            | NONE => let val r = ref zero in #busy w := (a, b, r) :: !(#busy w); r end
          val start = later (!(#clock w), !busy)
          val bwI = IntInf.fromInt bw
          val durUs = IntInf.div (IntInf.+ (IntInf.* (IntInf.fromInt bytes, IntInf.fromInt 1000000),
                                            IntInf.- (bwI, IntInf.fromInt 1)), bwI)
          val done = addTime (start, fromMicrosClamped durUs)
        in busy := done; done end
    | _ => !(#clock w)

  fun partitioned (w : world, a, b) =
    let fun mem (x, l) = List.exists (fn y => y = x) l
    in a <> b andalso List.exists (fn (g, h) => (mem (a, g) andalso mem (b, h)) orelse (mem (a, h) andalso mem (b, g)))
                                  (!(#partitions w))
    end

  (* ---- addresses *)
  fun isLoop a = IpAddr.isLoopback (IpAddr.unmap a)
  fun isAny a = a = IpAddr.anyV4 orelse a = IpAddr.anyV6
  fun present (D.Inet6, a) = IpAddr.toMapped a
    | present (_, a) = a
  fun presentEnd (domain, SockAddr.Ip {addr, port, ...}) = SockAddr.ip (present (domain, IpAddr.unmap addr), port)
    | presentEnd (_, a) = a
  fun addrText NONE = "?"
    | addrText (SOME (SockAddr.Unix "")) = "(unnamed)"
    | addrText (SOME a) = SockAddr.toString a
  fun ends (s : sock) = addrText (!(#localAddr s)) ^ " -> " ^ addrText (!(#remote s))
  fun sameEnd (SockAddr.Ip {addr = x, port = p, ...}, SockAddr.Ip {addr = y, port = q, ...}) =
        IpAddr.unmap x = IpAddr.unmap y andalso p = q
    | sameEnd (a, b) = a = b

  fun ownerOf (w : world, a) =
    let
      val a = IpAddr.unmap a
      val n = !(#nodeCount w)
      val arr = !(#nodes w)
      fun scan i =
        if i >= n then NONE
        else
          let val nd = valOf (Array.sub (arr, i)) in
            if List.exists (fn b => b = a) (#addresses nd) then SOME (#id nd)
            else scan (i + 1)
          end
    in scan 0 end

  (* the host an address of `from` reaches, if any *)
  fun route (w, from, a) = if isLoop a then SOME from else ownerOf (w, a)

  (* the address `from` sends to `a` from *)
  fun sourceFor (w, from, a) =
    let
      val a = IpAddr.unmap a
      val mine = #addresses (nodeOf (w, from))
    in
      if IpAddr.isLoopback a then SOME (case IpAddr.version a of IpAddr.V4 => IpAddr.loopbackV4 | IpAddr.V6 => IpAddr.loopbackV6)
      else if List.exists (fn b => b = a) mine then SOME a
      else List.find (fn b => IpAddr.version b = IpAddr.version a) mine
    end

  (* ---- options, by the numbers of NetSys.Opt *)
  fun errno name = case OS.syserror name of SOME e => SysWord.toInt (Posix.Error.toWord e) | NONE => 0
  fun inval () = E.Other (OS.syserror "inval")

  val defaults =
    [(O.reuseAddr, 0), (O.reusePort, 0), (O.keepAlive, 0), (O.keepIdle, 7200), (O.keepInterval, 75),
     (O.keepCount, 9), (O.sendBuffer, 65536), (O.receiveBuffer, 65536), (O.broadcast, 0), (O.linger, 0),
     (O.noDelay, 0), (O.userTimeout, 0), (O.notSentLowWater, 0), (O.cork, 0), (O.fastOpen, 0), (O.v6Only, 0),
     (O.ttl, 64), (O.trafficClass, 0), (O.dontFragment, 0), (O.multicastTtl, 1), (O.multicastLoop, 1),
     (O.multicastInterface, 0), (O.receivePacketInfo, 0), (O.receiveTrafficClass, 0), (O.receiveHopLimit, 0),
     (O.udpSegment, 0), (O.udpGro, 0), (O.receiveLowWater, 1), (O.oobInline, 0), (O.dontRoute, 0), (O.debug, 0)]

  fun opt (s : sock, key) =
    case List.find (fn (k, _) => k = key) (!(#opts s)) of
      SOME (_, v) => v
    | NONE => (case List.find (fn (k, _) => k = key) defaults of SOME (_, v) => v | NONE => 0)

  fun v6Only s = opt (s, O.v6Only) <> 0

  (* ---- sockets *)
  fun newSock (w : world, host, domain, kind) : sock =
    let
      val id = !(#next w)
      val s = {id = id, host = host, domain = domain, kind = kind, localAddr = ref NONE, remote = ref NONE,
               state = ref Idle, peer = ref ~1, opts = ref [], pending = ref 0,
               inbox = Queue.new (), offset = ref 0, unread = ref 0,
               eof = ref false, reset = ref false, told = ref false, readShut = ref false, writeShut = ref false,
               outstanding = ref 0, wire = Queue.new (), last = ref zero, stalled = ref false,
               datagrams = Queue.new (), queued = ref 0, backlog = ref 0, accepts = Queue.new (), retransmits = ref 0}
      val () =
        if id - firstSock >= Array.length (!(#socks w)) then
          let val bigger = Array.array (2 * Array.length (!(#socks w)), NONE)
          in Array.copy {src = !(#socks w), dst = bigger, di = 0}; #socks w := bigger end
        else ()
    in Array.update (!(#socks w), id - firstSock, SOME s); #next w := id + 1; touch w; s end

  (* the socket of a handle the program holds *)
  fun live (w : world, h, operation) =
    let fun closed () = E.raiseKind (E.Closed, operation, NONE)
    in
      if h < firstSock orelse h >= !(#next w) then closed ()
      else case Array.sub (!(#socks w), h - firstSock) of
             SOME (s : sock) => (case !(#state s) of Shut => closed () | _ => s)
           | NONE => closed ()
    end

  fun unbind (w, s : sock) =
    let val n = nodeOf (w, #host s)
    in #socks n := List.filter (fn id => id <> #id s) (!(#socks n)) end

  (* how well the address of s takes a datagram or connection to `dest`: 2
     exactly, 1 by a wildcard, 0 not *)
  fun takes (s : sock, dest) =
    case (!(#localAddr s), dest) of
      (SOME (SockAddr.Ip {addr = b, port = p, ...}), SockAddr.Ip {addr = d, port = q, ...}) =>
        if p <> q then 0
        else
          let val d = IpAddr.unmap d
          in
            if b = IpAddr.anyV4 then (if IpAddr.version d = IpAddr.V4 then 1 else 0)
            else if b = IpAddr.anyV6 then (if IpAddr.version d = IpAddr.V6 orelse not (v6Only s) then 1 else 0)
            else if IpAddr.unmap b = d then 2
            else 0
          end
    | (SOME (SockAddr.Unix p), SockAddr.Unix q) => if p = q andalso p <> "" then 2 else 0
    | (SOME (SockAddr.UnixAbstract p), SockAddr.UnixAbstract q) => if p = q then 2 else 0
    | _ => 0

  (* the socket of host `h` of the kind that takes `dest`, the best first *)
  fun findBound (w, h, kind, dest, wanted) =
    let
      fun score id =
        let val s = sockAt (w, id)
        in
          if #kind s <> kind orelse not (wanted s) then NONE
          else case takes (s, dest) of
                 0 => NONE
               | k => SOME (k + (if isSome (!(#remote s)) andalso kind = D.Dgram then 2 else 0), s)
        end
      val found = List.mapPartial score (!(#socks (nodeOf (w, h))))
      val best = List.foldl (fn ((k, s), NONE) => SOME (k, s)
                              | ((k, s), SOME (k', s')) => if k > k' then SOME (k, s) else SOME (k', s'))
                            NONE found
    in Option.map #2 best end

  (* whether s taking `a` collides with what t has *)
  fun collides (s : sock, a, t : sock) =
    let
      fun wild (u, z, owner) =
        (u = IpAddr.anyV4 andalso IpAddr.version (IpAddr.unmap z) = IpAddr.V4)
        orelse (u = IpAddr.anyV6 andalso (IpAddr.version z = IpAddr.V6 orelse not (v6Only owner)))
      val overlap =
        case (a, !(#localAddr t)) of
          (SockAddr.Ip {addr = x, port = p, ...}, SOME (SockAddr.Ip {addr = y, port = q, ...})) =>
            p = q andalso (IpAddr.unmap x = IpAddr.unmap y orelse wild (x, y, s) orelse wild (y, x, t))
        | (SockAddr.Unix p, SOME (SockAddr.Unix q)) => p = q andalso p <> ""
        | (SockAddr.UnixAbstract p, SOME (SockAddr.UnixAbstract q)) => p = q
        | _ => false
      fun reuse o' = opt (s, o') <> 0 andalso opt (t, o') <> 0
    in
      #kind s = #kind t andalso overlap andalso not (reuse O.reusePort)
      andalso (case !(#state t) of Listening => true | _ => not (reuse O.reuseAddr))
    end

  fun ephemeral (w, s : sock) =
    let
      val n = nodeOf (w, #host s)
      fun used p =
        List.exists (fn id => let val t = sockAt (w, id)
                              in #kind t = #kind s andalso (case !(#localAddr t) of SOME (SockAddr.Ip {port, ...}) => port = p | _ => false)
                              end)
                    (!(#socks n))
      fun next k =
        if k >= 16384 then E.raiseKind (E.AddressInUse, "bind", NONE)
        else
          let val p = !(#nextPort n)
          in #nextPort n := (if p >= 65535 then 49152 else p + 1); if used p then next (k + 1) else p end
    in next 0 end

  fun wildcard (s : sock) =
    case #domain s of
      D.Inet => SockAddr.ip (IpAddr.anyV4, 0)
    | D.Inet6 => SockAddr.ip (IpAddr.anyV6, 0)
    | D.Local => SockAddr.Unix ""

  fun bindTo (w, s : sock, a) =
    let
      val n = nodeOf (w, #host s)
      fun unavailable () = E.raiseKind (E.AddressNotAvailable, "bind", SOME a)
      val () = if isSome (!(#localAddr s)) then E.raiseKind (inval (), "bind", SOME a) else ()
      val () =
        case (#domain s, a) of
          (D.Local, SockAddr.Unix _) => ()
        | (D.Local, SockAddr.UnixAbstract _) => ()
        | (D.Inet, SockAddr.Ip {addr, ...}) => if IpAddr.version addr = IpAddr.V4 then () else unavailable ()
        | (D.Inet6, SockAddr.Ip {addr, ...}) => if IpAddr.version addr = IpAddr.V6 then () else unavailable ()
        | _ => E.raiseKind (E.Unsupported, "bind", SOME a)
      val () =
        case a of
          SockAddr.Ip {addr, ...} =>
            if isAny addr orelse isLoop addr orelse List.exists (fn b => b = IpAddr.unmap addr) (#addresses n) then ()
            else unavailable ()
        | _ => ()
      val a = case a of
                SockAddr.Ip {addr, port = 0, flow, scope} => SockAddr.Ip {addr = addr, port = ephemeral (w, s), flow = flow, scope = scope}
              | _ => a
      val () = if List.exists (fn id => id <> #id s andalso collides (s, a, sockAt (w, id))) (!(#socks n))
               then E.raiseKind (E.AddressInUse, "bind", SOME a) else ()
    in
      #localAddr s := SOME a;
      #socks n := !(#socks n) @ [#id s];
      touch w
    end

  (* ---- streams on the network *)
  fun segText seg =
    case seg of
      Syn _ => "syn"
    | SynAck => "syn-ack"
    | Data v => Int.toString (Word8Vector.length v) ^ " bytes"
    | Fin => "fin"
    | Rst => "reset"

  fun hostOfPeer (w, s : sock) = case peerOf (w, s) of SOME p => #host p | NONE => #host s

  (* send seg on the wire of s to host dst: it arrives after the path's
     latency, and after those before it; one lost is sent again *)
  fun push (w : world, s : sock, seg, dst) =
    let
      val src = #host s
      val bytes = case seg of Data v => Word8Vector.length v | _ => 0
      val base = addTime (departure (w, src, dst, bytes), delay (w, src, dst))
      fun resend (t, rto, k) =
        if k < 6 andalso lost (w, src, dst) then
          (#retransmits s := !(#retransmits s) + 1;
           note (w, SOME src, segText seg ^ " " ^ ends s ^ " lost, sent again");
           resend (addTime (t, rto), addTime (rto, rto), k + 1))
        else t
      val at = later (resend (base, Time.fromMilliseconds 200, 0), !(#last s))
    in
      #last s := at;
      Queue.push (#wire s, {at = ref at, seg = seg, dst = dst});
      schedule (w, at, fn () => deliver (w, s))
    end

  (* what is due on the wire of s, arrived, unless a partition holds it *)
  and deliver (w : world, s : sock) =
    case Queue.peek (#wire s) of
      NONE => ()
    | SOME {at, seg, dst} =>
        if Time.< (!(#clock w), !at) then ()
        else if partitioned (w, #host s, dst) then
          if !(#stalled s) then ()
          else (#stalled s := true;
                #stalled w := #id s :: !(#stalled w);
                note (w, SOME (#host s), segText seg ^ " " ^ ends s ^ " held by a partition"))
        else (ignore (Queue.pop (#wire s)); arrive (w, s, seg, dst); deliver (w, s))

  and arrive (w, s : sock, seg, dst) =
    case seg of
      Syn k => synArrives (w, s, dst, k)
    | SynAck =>
        (case peerOf (w, s) of
           SOME c =>
             (case !(#state c) of
                Connecting => (#state c := Open; note (w, SOME (#host c), "connected " ^ ends c))
              | Shut => push (w, c, Rst, #host s)
              | _ => ())
         | NONE => ())
    | Data v =>
        (case peerOf (w, s) of
           SOME d =>
             (case !(#state d) of
                Open =>
                  if !(#readShut d) then #outstanding s := !(#outstanding s) - Word8Vector.length v
                  else (Queue.push (#inbox d, v);
                        #unread d := !(#unread d) + Word8Vector.length v;
                        note (w, SOME dst, segText seg ^ " " ^ ends s))
              | Shut =>
                  if !(#reset d) then ()
                  else (note (w, SOME dst, segText seg ^ " " ^ ends s ^ " to a closed socket");
                        push (w, d, Rst, #host s))
              | _ => ())
         | NONE => ())
    | Fin =>
        (case peerOf (w, s) of
           SOME d => (case !(#state d) of
                        Open => (#eof d := true; note (w, SOME dst, "fin " ^ ends s))
                      | _ => ())
         | NONE => ())
    | Rst =>
        (case peerOf (w, s) of
           SOME d => (case !(#state d) of
                        Shut => ()
                      | Connecting =>
                          (#state d := Failed E.Reset;
                           #reset d := true;
                           #pending d := errno "connreset";
                           note (w, SOME dst, "reset " ^ ends s))
                      | _ => (#reset d := true; #pending d := errno "connreset"; note (w, SOME dst, "reset " ^ ends s)))
         | NONE => ())

  and synArrives (w, c : sock, h, k) =
    let
      val remote = valOf (!(#remote c))
      val text = "syn " ^ ends c
      fun listening (t : sock) = case !(#state t) of Listening => true | _ => false
    in
      case findBound (w, h, D.Stream, remote, listening) of
        NONE => (note (w, SOME h, text ^ " refused"); refuse (w, c, h))
      | SOME l =>
          if Queue.length (#accepts l) >= !(#backlog l) then
            (* the client sends it again a second later, then two, ..., and
               after six times gives up as Linux does (tcp_syn_retries) *)
            let val at = addTime (!(#clock w), Time.fromSeconds (IntInf.pow (2, k)))
            in
              note (w, SOME h, text ^ " dropped: the backlog is full");
              if k >= 6 then
                schedule (w, at, fn () =>
                                   case !(#state c) of
                                     Connecting =>
                                       (#state c := Failed E.TimedOut;
                                        #pending c := errno "timedout";
                                        Queue.clear (#wire c);
                                        note (w, SOME (#host c), "connect " ^ ends c ^ " timed out"))
                                   | _ => ())
              else
                (#last c := later (at, !(#last c));
                 Queue.push (#wire c, {at = ref at, seg = Syn (k + 1), dst = h});
                 schedule (w, at, fn () => deliver (w, c)))
            end
          else
            let
              val s = newSock (w, h, #domain l, D.Stream)
              val n = nodeOf (w, h)
            in
              #localAddr s := SOME (presentEnd (#domain l, remote));
              #remote s := SOME (presentEnd (#domain l, valOf (!(#localAddr c))));
              #opts s := !(#opts l);
              #state s := Open;
              #peer s := #id c;
              #peer c := #id s;
              #socks n := !(#socks n) @ [#id s];
              Queue.push (#accepts l, #id s);
              note (w, SOME h, text ^ " accepted");
              push (w, s, SynAck, #host c)
            end
    end

  (* the refusal of a connection, from host `from` back to c *)
  and refuse (w : world, c : sock, from) =
    let
      fun back () =
        if partitioned (w, from, #host c) then
          #held w := (fn () => schedule (w, addTime (!(#clock w), delay (w, from, #host c)), back)) :: !(#held w)
        else
          case !(#state c) of
            Connecting =>
              (#state c := Failed E.Refused;
               #pending c := errno "connrefused";
               note (w, SOME (#host c), "refused " ^ ends c))
          | _ => ()
    in schedule (w, addTime (!(#clock w), delay (w, from, #host c)), back) end

  (* ---- datagrams on the network *)
  fun datagramArrives (w : world, from, to, dest, g : datagram, text) =
    if partitioned (w, from, to) then note (w, SOME to, "datagram " ^ text ^ " lost: partitioned")
    else
      let
        fun hears (t : sock) = case !(#remote t) of NONE => true | SOME r => sameEnd (r, #source g)
      in
        case findBound (w, to, D.Dgram, dest, hears) of
          NONE => note (w, SOME to, "datagram " ^ text ^ " dropped: nothing bound")
        | SOME r =>
            if !(#queued r) + Word8Vector.length (#data g) > opt (r, O.receiveBuffer) then
              note (w, SOME to, "datagram " ^ text ^ " dropped: the receive buffer is full")
            else
              (Queue.push (#datagrams r, {data = #data g, source = presentEnd (#domain r, #source g),
                                          dest = Option.map (fn a => present (#domain r, a)) (#dest g),
                                          trafficClass = #trafficClass g, hopLimit = #hopLimit g,
                                          interface = #interface g});
               #queued r := !(#queued r) + Word8Vector.length (#data g);
               note (w, SOME to, "datagram " ^ text))
      end

  (* ---- the clock *)

  (* the events due now, run *)
  fun runDue (w : world) =
    case top w of
      SOME e => if Time.< (!(#clock w), #at e) then () else (ignore (pop w); #run e (); runDue w)
    | NONE => ()

  (* the next instant of the world, no later than `cap`: its events run, or
     the clock moved to `cap`; false where nothing happened *)
  fun advanceOnce (w : world, cap) =
    let
      fun jump () =
        case cap of
          SOME c => if Time.< (!(#clock w), c) then (#clock w := c; touch w; true) else false
        | NONE => false
    in
      case top w of
        SOME e =>
          if (case cap of NONE => true | SOME c => not (Time.< (c, #at e))) then
            (if Time.< (!(#clock w), #at e) then #clock w := #at e else ();
             runDue w;
             touch w;
             true)
          else jump ()
      | NONE => jump ()
    end

  fun expired (w : world, d) =
    case NetDeadline.instant d of NONE => false | SOME t => not (Time.< (!(#clock w), t))

  fun withLoop (w : world, f) =
    (#inLoop w := true; (f () before #inLoop w := false) handle e => (#inLoop w := false; raise e))

  (* a step of the world for whoever waits until `cap`: a step of the loop,
     or the next instant of the network where the loop did nothing *)
  fun step (w : world, cap, operation) =
    let
      val p0 = !(#progress w)
      val t0 = !(#clock w)
      val loopDidWork =
        case (!(#loop w), !(#wdriver w)) of
          (SOME l, SOME d) =>
            if !(#inLoop w) then false
            else
              let
                val hadPending = NetLoop.pending l > 0
                val () = #loopStalled w := false
                val () = withLoop (w, fn () => NetDriver.using (d, fn () => NetLoop.runOnce (l, cap)))
              in
                hadPending andalso not (!(#loopStalled w))
                andalso (!(#progress w) <> p0 orelse !(#clock w) <> t0 orelse NetLoop.pending l > 0)
              end
        | _ => false
    in
      if !(#progress w) <> p0 orelse !(#clock w) <> t0 orelse loopDidWork then ()
      else if advanceOnce (w, NetDeadline.instant cap) then ()
      else case NetDeadline.instant cap of
             NONE => raise Stuck (operation ^ " waits for ever: nothing is left to happen in the world")
           | SOME _ => ()
    end

  (* the result of `try`, running the world until it has one *)
  fun waitFor (w, operation, address, d, try) =
    if expired (w, d) then E.raiseKind (E.TimedOut, operation, address)
    else
      let
        fun go () =
          case try () of
            SOME v => v
          | NONE => if expired (w, d) then E.raiseKind (E.TimedOut, operation, address)
                    else (step (w, d, operation); go ())
      in go () end

  (* ---- readiness *)
  fun room (w, s : sock) =
    case peerOf (w, s) of
      SOME p => opt (s, O.sendBuffer) + opt (p, O.receiveBuffer) - !(#outstanding s)
    | NONE => 0

  fun readiness (w, s : sock) =
    case (#kind s, !(#state s)) of
      (_, Shut) => 0
    | (D.Stream, Listening) => if Queue.isEmpty (#accepts s) then 0 else D.readable
    | (D.Stream, Failed _) => D.writable + D.failed + D.hangup
    | (D.Stream, Open) =>
        if !(#reset s) then D.readable + D.writable + D.failed + D.hangup
        else
          (if !(#unread s) > 0 orelse !(#eof s) orelse !(#readShut s) then D.readable else 0)
          + (if !(#writeShut s) orelse room (w, s) > 0 then D.writable else 0)
          + (if !(#eof s) andalso !(#writeShut s) then D.hangup else 0)
    | (D.Stream, _) => 0
    | _ => (if Queue.isEmpty (#datagrams s) then 0 else D.readable) + D.writable

  fun readinessOf (w : world, h) =
    if h < firstSock orelse h >= !(#next w) then 0
    else case Array.sub (!(#socks w), h - firstSock) of SOME s => readiness (w, s) | NONE => 0

  (* ---- the operations *)
  fun takeInbox (w, s : sock, sl) =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      fun go k =
        if k >= len then k
        else
          case Queue.peek (#inbox s) of
            NONE => k
          | SOME v =>
              let
                val off = !(#offset s)
                val m = Int.min (len - k, Word8Vector.length v - off)
              in
                Word8ArraySlice.copyVec {src = Word8VectorSlice.slice (v, off, SOME m), dst = arr, di = start + k};
                if off + m = Word8Vector.length v then (ignore (Queue.pop (#inbox s)); #offset s := 0)
                else #offset s := off + m;
                go (k + m)
              end
      val n = go 0
    in
      #unread s := !(#unread s) - n;
      (case peerOf (w, s) of SOME p => #outstanding p := !(#outstanding p) - n | NONE => ());
      touch w;
      n
    end

  fun streamRecv (w, s : sock, sl, operation) =
    case !(#state s) of
      Open =>
        if !(#unread s) > 0 then SOME (takeInbox (w, s, sl))
        else if !(#reset s) andalso not (!(#told s)) then (#told s := true; #pending s := 0; E.raiseKind (E.Reset, operation, NONE))
        else if !(#eof s) orelse !(#readShut s) orelse !(#reset s) then SOME 0
        else NONE
    | Connecting => NONE
    | Failed k => E.raiseKind (k, operation, NONE)
    | _ => E.raiseKind (E.NotConnected, operation, NONE)

  fun datagramRecv (w, s : sock, sl) =
    case Queue.pop (#datagrams s) of
      NONE => NONE
    | SOME (g : datagram) =>
        let
          val (arr, start, len) = Word8ArraySlice.base sl
          val n = Int.min (len, Word8Vector.length (#data g))
        in
          Word8ArraySlice.copyVec {src = Word8VectorSlice.slice (#data g, 0, SOME n), dst = arr, di = start};
          #queued s := !(#queued s) - Word8Vector.length (#data g);
          touch w;
          SOME (n, g)
        end

  fun takeSlices (_, 0, acc) = List.rev acc
    | takeSlices ([], _, acc) = List.rev acc
    | takeSlices (sl :: rest, left, acc) =
        let val k = Word8VectorSlice.length sl in
          if k = 0 then takeSlices (rest, left, acc)
          else if k <= left then takeSlices (rest, left - k, sl :: acc)
          else List.rev (Word8VectorSlice.subslice (sl, 0, SOME left) :: acc)
        end

  fun gather (slices, n) = Word8VectorSlice.concat (takeSlices (slices, n, []))

  fun total slices = List.foldl (fn (sl, k) => k + Word8VectorSlice.length sl) 0 slices

  fun streamSend (w, s : sock, slices) =
    case !(#state s) of
      Open =>
        if !(#reset s) orelse !(#writeShut s) then E.raiseKind (E.Reset, "write", NONE)
        else
          let
            val all = total slices
            val r = room (w, s)
          in
            if all = 0 then SOME 0
            else if r <= 0 then NONE
            else
              let val n = Int.min (r, all)
              in
                #outstanding s := !(#outstanding s) + n;
                push (w, s, Data (gather (slices, n)), hostOfPeer (w, s));
                touch w;
                SOME n
              end
          end
    | Connecting => NONE
    | Failed k => E.raiseKind (k, "write", NONE)
    | _ => E.raiseKind (E.NotConnected, "write", NONE)

  (* send one datagram from s to dest (NONE: its peer): its length *)
  fun datagramSend (w : world, s : sock, dest, bytes, trafficClass) =
    let
      val operation = "send"
      val n = Word8Vector.length bytes
      val dest = case dest of
                   SOME a => a
                 | NONE => (case !(#remote s) of SOME a => a | NONE => E.raiseKind (E.NotConnected, operation, NONE))
      fun fail kind = E.raiseKind (kind, operation, SOME dest)
      val from = #host s
      val (to, target, source) =
        case dest of
          SockAddr.Ip {addr, port, ...} =>
            let
              val target = IpAddr.unmap addr
              val () =
                case (#domain s, IpAddr.version addr, IpAddr.version target) of
                  (D.Inet, IpAddr.V6, _) => fail E.Unsupported
                | (D.Inet6, _, IpAddr.V4) => if v6Only s then fail E.NetworkUnreachable else ()
                | (D.Local, _, _) => fail E.Unsupported
                | _ => ()
              val () = if n > #mtu w
                       then raise E.Error {kind = E.MessageTooLong, operation = operation, address = SOME dest, transferred = 0}
                       else ()
              val () = if isSome (!(#localAddr s)) then () else bindTo (w, s, wildcard s)
              val (bound, port') = case !(#localAddr s) of
                                     SOME (SockAddr.Ip {addr, port, ...}) => (addr, port)
                                   | _ => (IpAddr.anyV4, 0)
              val src = if isAny bound then sourceFor (w, from, target) else SOME (IpAddr.unmap bound)
              val src = case src of SOME a => a | NONE => fail E.NetworkUnreachable
            in (route (w, from, target), SOME target, SockAddr.ip (src, port')) end
        | _ =>
            (case #domain s of
               D.Local => (SOME from, NONE, getOpt (!(#localAddr s), SockAddr.Unix ""))
             | _ => fail E.Unsupported)
      val text = Int.toString n ^ " bytes " ^ addrText (SOME source) ^ " -> " ^ addrText (SOME dest)
    in
      touch w;
      (case to of
         NONE => note (w, SOME from, "datagram " ^ text ^ " lost: no such host")
       | SOME to =>
           if lost (w, from, to) then note (w, SOME from, "datagram " ^ text ^ " lost")
           else
             let
               val extra = if from <> to andalso #reorder w > 0.0 andalso draw w < #reorder w
                           then greatestDelay (w, from, to) else zero
               val at = addTime (addTime (departure (w, from, to, n), delay (w, from, to)), extra)
               val g = {data = bytes, source = source, dest = target, trafficClass = trafficClass,
                        hopLimit = opt (s, O.ttl), interface = if from = to then 1 else 2}
               val dest' = case (dest, target) of
                             (SockAddr.Ip {port, ...}, SOME t) => SockAddr.ip (t, port)
                           | _ => dest
             in schedule (w, at, fn () => datagramArrives (w, from, to, dest', g, text)) end);
      n
    end

  fun recvAny (w, s : sock, sl) =
    case #kind s of
      D.Stream => streamRecv (w, s, sl, "read")
    | _ => Option.map #1 (datagramRecv (w, s, sl))

  fun sendAny (w, s : sock, slices) =
    case #kind s of
      D.Stream => streamSend (w, s, slices)
    | _ => SOME (datagramSend (w, s, NONE, Word8VectorSlice.concat slices, opt (s, O.trafficClass)))

  fun recvFromAny (w, s : sock, sl) =
    case #kind s of
      D.Stream => Option.map (fn n => (n, getOpt (!(#remote s), SockAddr.Unix ""))) (streamRecv (w, s, sl, "receive"))
    | _ => Option.map (fn (n, g) => (n, #source g)) (datagramRecv (w, s, sl))

  fun receivedOf (s : sock, g : datagram, room') : D.received =
    let val info = opt (s, O.receivePacketInfo) <> 0
    in
      {source = #source g,
       destination = if info then #dest g else NONE,
       interface = if info then SOME (#interface g) else NONE,
       trafficClass = if opt (s, O.receiveTrafficClass) <> 0 then SOME (#trafficClass g) else NONE,
       hopLimit = if opt (s, O.receiveHopLimit) <> 0 then SOME (#hopLimit g) else NONE,
       truncated = Word8Vector.length (#data g) > room',
       segmentSize = NONE}
    end

  (* begin a connection: true where it is made at once *)
  fun startConnect (w : world, s : sock, a) =
    let
      fun fail kind = E.raiseKind (kind, "connect", SOME a)
      val from = #host s
    in
      case (#kind s, !(#state s)) of
        (D.Dgram, _) =>
          (case (#domain s, a) of
             (D.Local, SockAddr.Ip _) => fail E.Unsupported
           | (D.Local, _) => (#remote s := SOME a; touch w; true)
           | (_, SockAddr.Ip {addr, ...}) =>
               let
                 val target = IpAddr.unmap addr
                 val () = case (#domain s, IpAddr.version addr) of (D.Inet, IpAddr.V6) => fail E.Unsupported | _ => ()
                 val () = if isSome (!(#localAddr s)) then () else bindTo (w, s, wildcard s)
                 val () =
                   case !(#localAddr s) of
                     SOME (SockAddr.Ip {addr = bound, port, ...}) =>
                       if isAny bound then
                         (case sourceFor (w, from, target) of
                            SOME src => #localAddr s := SOME (SockAddr.ip (present (#domain s, src), port))
                          | NONE => fail E.NetworkUnreachable)
                       else ()
                   | _ => ()
               in #remote s := SOME a; touch w; true end
           | _ => fail E.Unsupported)
      | (D.Stream, Idle) =>
          let
            val dst =
              case (#domain s, a) of
                (D.Local, SockAddr.Ip _) => fail E.Unsupported
              | (D.Local, _) =>
                  (if isSome (!(#localAddr s)) then () else #localAddr s := SOME (SockAddr.Unix "");
                   SOME from)
              | (_, SockAddr.Ip {addr, ...}) =>
                  let
                    val target = IpAddr.unmap addr
                    val () = case (#domain s, IpAddr.version addr) of (D.Inet, IpAddr.V6) => fail E.Unsupported | _ => ()
                    val () = if IpAddr.version target = IpAddr.V4 andalso #domain s = D.Inet6 andalso v6Only s
                             then fail E.NetworkUnreachable else ()
                    val () = if isSome (!(#localAddr s)) then () else bindTo (w, s, wildcard s)
                    val () =
                      case !(#localAddr s) of
                        SOME (SockAddr.Ip {addr = bound, port, ...}) =>
                          if isAny bound then
                            (case sourceFor (w, from, target) of
                               SOME src => #localAddr s := SOME (SockAddr.ip (present (#domain s, src), port))
                             | NONE => fail E.NetworkUnreachable)
                          else ()
                      | _ => ()
                  in route (w, from, target) end
              | _ => fail E.Unsupported
          in
            #remote s := SOME a;
            #state s := Connecting;
            touch w;
            note (w, SOME from, "connect " ^ ends s ^ (if isSome dst then "" else ": no such host"));
            (case dst of SOME h => push (w, s, Syn 0, h) | NONE => ());
            false
          end
      | (D.Stream, Connecting) => false
      | (D.Stream, Open) => fail (E.Other (OS.syserror "isconn"))
      | (D.Stream, Failed k) => fail k
      | _ => fail (inval ())
    end

  fun connectResult (s : sock, a) =
    case !(#state s) of
      Open => SOME ()
    | Connecting => NONE
    | Failed k => (#pending s := 0; E.raiseKind (k, "connect", SOME a))
    | _ => E.raiseKind (E.NotConnected, "connect", SOME a)

  fun acceptOne (w, s : sock) =
    case !(#state s) of
      Listening =>
        (case Queue.pop (#accepts s) of
           SOME id => (touch w; SOME (id, getOpt (!(#remote (sockAt (w, id))), SockAddr.Unix "")))
         | NONE => NONE)
    | _ => E.raiseKind (inval (), "accept", NONE)

  fun closeSock (w : world, s : sock) =
    (case (#kind s, !(#state s)) of
       (D.Stream, Open) =>
         if !(#reset s) then ()
         else if opt (s, O.linger) = 1 orelse !(#unread s) > 0 then
           (note (w, SOME (#host s), "abort " ^ ends s); push (w, s, Rst, hostOfPeer (w, s)))
         else if !(#writeShut s) then ()
         else push (w, s, Fin, hostOfPeer (w, s))
     | (D.Stream, Connecting) => Queue.clear (#wire s)
     | (D.Stream, Listening) =>
         let
           fun drain () =
             case Queue.pop (#accepts s) of
               SOME id =>
                 let val q = sockAt (w, id)
                 in
                   if !(#reset q) then () else push (w, q, Rst, hostOfPeer (w, q));
                   #state q := Shut;
                   unbind (w, q);
                   drain ()
                 end
             | NONE => ()
         in drain () end
     | _ => ();
     #state s := Shut;
     unbind (w, s);
     Queue.clear (#inbox s);
     #unread s := 0;
     #offset s := 0;
     Queue.clear (#datagrams s);
     #queued s := 0;
     touch w)

  fun shutdownSock (w, s : sock, how) =
    case (#kind s, !(#state s)) of
      (D.Stream, Open) =>
        (if (how = 1 orelse how = 2) andalso not (!(#writeShut s)) then
           (#writeShut s := true; if !(#reset s) then () else push (w, s, Fin, hostOfPeer (w, s)))
         else ();
         if how = 0 orelse how = 2 then #readShut s := true else ();
         touch w)
    | (D.Dgram, _) => if isSome (!(#remote s)) then () else E.raiseKind (E.NotConnected, "shutdown", NONE)
    | _ => E.raiseKind (E.NotConnected, "shutdown", NONE)

  fun getOption (w : world, s : sock, key) =
    if key = O.error then let val v = !(#pending s) in #pending s := 0; v end
    else if key = O.kind then (case #kind s of D.Stream => NetSys.stream | D.Dgram => NetSys.dgram | D.Raw => NetSys.raw)
    else if key = O.domain then (case #domain s of D.Inet => NetSys.inet | D.Inet6 => NetSys.inet6 | D.Local => NetSys.unix)
    else if key = O.acceptConn then (case !(#state s) of Listening => 1 | _ => 0)
    else if key = O.nread then
      (case #kind s of
         D.Stream => !(#unread s)
       | _ => (case Queue.peek (#datagrams s) of SOME g => Word8Vector.length (#data g) | NONE => 0))
    else if key = O.mtu then #mtu w
    else if key = O.atMark then 0
    else
      case List.find (fn (k, _) => k = key) (!(#opts s)) of
        SOME (_, v) => v
      | NONE => (case List.find (fn (k, _) => k = key) defaults of
                   SOME (_, v) => v
                 | NONE => E.raiseKind (E.Unsupported, "getOpt", NONE))

  fun setOption (s : sock, key, v) =
    if List.exists (fn (k, _) => k = key) defaults then
      let
        val v' =
          if key = O.linger then (if v < 0 then 0 else v + 1)
          else if key = O.sendBuffer orelse key = O.receiveBuffer then Int.max (1, v)
          else v
      in
        #opts s := (key, v') :: List.filter (fn (k, _) => k <> key) (!(#opts s))
      end
    else E.raiseKind (E.Unsupported, "setOpt", NONE)

  fun be32Inf (n : IntInf.int) =
    let
      val zeroI = IntInf.fromInt 0
      val maxU32 = valOf (IntInf.fromString "4294967295")
      val clamped =
        if IntInf.< (n, zeroI) then zeroI
        else if IntInf.> (n, maxU32) then maxU32
        else n
      val b3 = IntInf.toInt (IntInf.rem (clamped, IntInf.fromInt 256))
      val q1 = IntInf.quot (clamped, IntInf.fromInt 256)
      val b2 = IntInf.toInt (IntInf.rem (q1, IntInf.fromInt 256))
      val q2 = IntInf.quot (q1, IntInf.fromInt 256)
      val b1 = IntInf.toInt (IntInf.rem (q2, IntInf.fromInt 256))
      val b0 = IntInf.toInt (IntInf.quot (q2, IntInf.fromInt 256))
    in [Word8.fromInt b0, Word8.fromInt b1, Word8.fromInt b2, Word8.fromInt b3] end

  (* what TCP_INFO says of a connection: its round trip, the window, the
     segment and the segments sent again *)
  fun tcpInfo (w : world, s : sock, cap) =
    if cap < 0 then E.raiseKind (inval (), "getOpt", NONE)
    else
      case (#kind s, peerOf (w, s)) of
        (D.Stream, SOME p) =>
          let
            val rtt = Time.toMicroseconds (roundTrip (w, #host s, #host p))
            val window = IntInf.+ (IntInf.fromInt (opt (s, O.sendBuffer)), IntInf.fromInt (opt (p, O.receiveBuffer)))
            val two32 = valOf (IntInf.fromString "4294967296")
            val winHi = IntInf.quot (window, two32)
            val winLo = IntInf.rem (window, two32)
            val mss = IntInf.fromInt (Int.max (0, #mtu w - 40))
            val v = Word8Vector.fromList (be32Inf rtt @ be32Inf (IntInf.fromInt 0) @ be32Inf winHi @ be32Inf winLo
                                          @ be32Inf mss @ be32Inf (IntInf.fromInt (!(#retransmits s))))
          in if Word8Vector.length v <= cap then v else Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME cap)) end
      | _ => E.raiseKind (E.Unsupported, "getOpt", NONE)

  (* ---- names *)
  fun lower s = String.map Char.toLower s
  fun stripDot s = if size s > 0 andalso String.sub (s, size s - 1) = #"." then String.substring (s, 0, size s - 1) else s

  fun resolveName (w : world) {host, family, passive = _} =
    let
      val n = lower (stripDot host)
      fun fits a = family = 0 orelse (family = 1 andalso IpAddr.version a = IpAddr.V4)
                   orelse (family = 2 andalso IpAddr.version a = IpAddr.V6)
      val found =
        case IpAddr.fromString host of
          SOME a => [a]
        | NONE =>
            if n = "localhost" orelse String.isSuffix ".localhost" n then [IpAddr.loopbackV6, IpAddr.loopbackV4]
            else List.concat (List.map #addresses (List.filter (fn (x : node) => lower (#name x) = n) (nodesList w)))
      val wanted = List.filter fits found
    in if null wanted then E.raiseKind (E.NameNotFound, "resolve", NONE) else wanted end

  fun reverseName (w : world) a =
    let val a = IpAddr.unmap a
    in
      if IpAddr.isLoopback a then ["localhost"]
      else List.map #name (List.filter (fn (n : node) => List.exists (fn b => b = a) (#addresses n)) (nodesList w))
    end

  fun interfacesOf (w : world, n : node) : D.interface list =
    [{name = "lo", index = 1, up = true, running = true, loopback = true, multicast = false, pointToPoint = false,
      broadcast = false, mtu = SOME 65536, hardware = Word8Vector.tabulate (6, fn _ => 0w0),
      addresses = [{addr = IpAddr.loopbackV4, prefixLength = 8}, {addr = IpAddr.loopbackV6, prefixLength = 128}]},
     {name = "eth0", index = 2, up = true, running = true, loopback = false, multicast = true, pointToPoint = false,
      broadcast = true, mtu = SOME (#mtu w),
      hardware = Word8Vector.fromList [0wx02, 0w0, 0w0, 0w0, Word8.fromInt ((#id n + 1) div 256 mod 256),
                                       Word8.fromInt ((#id n + 1) mod 256)],
      addresses = List.map (fn a => {addr = a, prefixLength = case IpAddr.version a of IpAddr.V4 => 24 | IpAddr.V6 => 64})
                           (#addresses n)}]

  (* an echo of ICMP from n to a: answered after the path's round trip *)
  fun echo (w : world, n : node, a, d) =
    if expired (w, d) then E.raiseKind (E.TimedOut, "echo", SOME (SockAddr.ip (a, 0)))
    else
      let
        val from = #id n
        val start = !(#clock w)
        val answer = ref NONE
        val text = "echo " ^ IpAddr.toString a
        val () =
          case route (w, from, a) of
            NONE => note (w, SOME from, text ^ " lost: no such host")
          | SOME to =>
              let
                fun back () =
                  if partitioned (w, to, from) orelse lost (w, to, from) then note (w, SOME from, text ^ " reply lost")
                  else (answer := SOME (!(#clock w)); note (w, SOME from, text ^ " answered"))
                fun there () =
                  if partitioned (w, from, to) orelse lost (w, from, to) then note (w, SOME to, text ^ " lost")
                  else schedule (w, addTime (!(#clock w), delay (w, to, from)), back)
              in schedule (w, addTime (!(#clock w), delay (w, from, to)), there) end
      in
        touch w;
        waitFor (w, "echo", SOME (SockAddr.ip (a, 0)), d,
                 fn () => Option.map (fn t => {rtt = Time.- (t, start), hopLimit = SOME 64, from = IpAddr.unmap a}) (!answer))
      end

  (* ---- pollers: the shared loop's (`direct` false) runs the world one
     instant a wait; any other waits until a socket is ready *)
  fun newPoller (w : world, direct) () : D.poller =
    let
      val closed = ref false
      val entries : (int * int * int) option array ref = ref (Array.array (16, NONE))
      val count = ref 0
      val indexOf : int array ref = ref (Array.array (64, ~1))
      val cursor = ref 0
      fun ensureIndex slot =
        if slot >= Array.length (!indexOf) then
          let
            fun nextLen cap = if cap > slot then cap else nextLen (2 * cap)
            val bigger = Array.array (nextLen (Array.length (!indexOf)), ~1)
          in Array.copy {src = !indexOf, dst = bigger, di = 0}; indexOf := bigger end
        else ()
      fun ensureEntries need =
        if need >= Array.length (!entries) then
          let val bigger = Array.array (2 * Array.length (!entries), NONE)
          in Array.copy {src = !entries, dst = bigger, di = 0}; entries := bigger end
        else ()
      fun update (h, events, token) =
        let
          val () = if !closed then E.raiseKind (E.Closed, "poll", NONE) else ()
          val () = if h < firstSock orelse h >= !(#next w) then E.raiseKind (E.Unsupported, "poll", NONE) else ()
          val slot = h - firstSock
          val () = ensureIndex slot
          val pos = Array.sub (!indexOf, slot)
        in
          if events = 0 then
            if pos < 0 then ()
            else
              let
                val last = !count - 1
                val () = count := last
                val () = Array.update (!indexOf, slot, ~1)
              in
                if pos < last then
                  case Array.sub (!entries, last) of
                    SOME (ent as (lh, _, _)) =>
                      (Array.update (!entries, pos, SOME ent);
                       Array.update (!indexOf, lh - firstSock, pos);
                       Array.update (!entries, last, NONE))
                  | NONE => Array.update (!entries, pos, NONE)
                else Array.update (!entries, last, NONE);
                if !cursor >= !count then cursor := 0 else ()
              end
          else if pos >= 0 then
            Array.update (!entries, pos, SOME (h, events, token))
          else
            let val idx = !count in
              ensureEntries idx;
              Array.update (!entries, idx, SOME (h, events, token));
              Array.update (!indexOf, slot, idx);
              count := idx + 1
            end
        end
      val always = Word.orb (Word.fromInt D.hangup, Word.fromInt D.failed)
      fun ready max =
        let
          val () = if !closed then E.raiseKind (E.Closed, "poll", NONE) else ()
          val n = !count
        in
          if max <= 0 orelse n = 0 then []
          else
            let
              val start = if !cursor >= n then 0 else !cursor
              val arr = !entries
              fun go (scanned, idx, left, acc) =
                if scanned >= n then (cursor := 0; List.rev acc)
                else if left = 0 then (cursor := idx; List.rev acc)
                else
                  let val nextIdx = if idx + 1 >= n then 0 else idx + 1 in
                    case Array.sub (arr, idx) of
                      NONE => go (scanned + 1, nextIdx, left, acc)
                    | SOME (h, events, token) =>
                        let val seen = Word.toInt (Word.andb (Word.fromInt (readinessOf (w, h)),
                                                              Word.orb (Word.fromInt events, always)))
                        in
                          if seen = 0 then go (scanned + 1, nextIdx, left, acc)
                          else go (scanned + 1, nextIdx, left - 1, (token, seen) :: acc)
                        end
                  end
            in go (0, start, max, []) end
        end
      fun wait (d, max) =
        let val () = if !closed then E.raiseKind (E.Closed, "poll", NONE) else () in
          if max <= 0 then []
          else if direct then
            let
              fun go () =
                case ready max of
                  [] => if expired (w, d) then [] else (step (w, d, "poll"); go ())
                | r => r
            in go () end
          else
            case ready max of
              [] =>
                if expired (w, d) then []
                else
                  (if advanceOnce (w, NetDeadline.instant d) then ()
                   else (#loopStalled w := true;
                         case !(#loop w) of SOME l => NetLoop.stop l | NONE => ());
                   ready max)
            | r => r
        end
      fun close () =
        if !closed then ()
        else (closed := true; entries := Array.array (0, NONE); indexOf := Array.array (0, ~1); count := 0; cursor := 0)
    in {update = update, wait = wait, close = close} end

  (* ---- drivers: a host's (SOME n), or the world's own (NONE), which makes
     no sockets; `shared` is that of the world's loop alone, whose waits run
     the world one instant at a time *)
  fun makeDriver (w : world, node : node option, name, shared) : D.t =
    let
      fun mine operation =
        case node of
          SOME n => n
        | NONE => E.raiseKind (E.Unsupported, operation ^ " by the world's own driver (name a host: SimNet.driver)", NONE)
      fun get (h, operation) = live (w, h, operation)
      fun sleep d =
        if not shared then
          let
            fun go () =
              if expired (w, d) then ()
              else (step (w, d, "sleep"); go ())
          in go () end
        else if expired (w, d) then ()
        else if advanceOnce (w, NetDeadline.instant d) then ()
        else (#loopStalled w := true; case !(#loop w) of SOME l => NetLoop.stop l | NONE => ())
      fun recvFrom (h, sl, d) =
        (ignore (get (h, "receive"));
         waitFor (w, "receive", NONE, d, fn () => recvFromAny (w, get (h, "receive"), sl)))
      fun sendTo (h, a, sl, d) =
        let val s = get (h, "send")
        in
          if expired (w, d) then E.raiseKind (E.TimedOut, "send", SOME a)
          else datagramSend (w, s, SOME a, Word8VectorSlice.vector sl, opt (s, O.trafficClass))
        end
      fun send (h, slices, d) =
        (ignore (get (h, "write"));
         waitFor (w, "write", NONE, d, fn () => sendAny (w, get (h, "write"), slices)))
    in
      {name = name,
       now = fn () => !(#clock w),
       sleep = sleep,
       socket = fn (domain, kind, protocol) =>
         let val n = mine "socket"
         in
           case kind of
             D.Raw => E.raiseKind (E.Unsupported, "socket", NONE)
           | D.Dgram => if protocol = 1 orelse protocol = 58 then E.raiseKind (E.Unsupported, "socket", NONE)
                        else #id (newSock (w, #id n, domain, kind))
           | D.Stream => #id (newSock (w, #id n, domain, kind))
         end,
       socketPair = fn () =>
         let
           val n = mine "socketPair"
           val a = newSock (w, #id n, D.Local, D.Stream)
           val b = newSock (w, #id n, D.Local, D.Stream)
           fun join (x : sock, y : sock) =
             (#state x := Open; #peer x := #id y; #localAddr x := SOME (SockAddr.Unix ""); #remote x := SOME (SockAddr.Unix ""))
         in join (a, b); join (b, a); (#id a, #id b) end,
       bind = fn (h, a) => bindTo (w, get (h, "bind"), a),
       listen = fn (h, backlog) =>
         let val s = get (h, "listen")
         in
           case (#kind s, !(#state s)) of
             (D.Stream, Idle) =>
               (case (#domain s, !(#localAddr s)) of
                  (D.Local, NONE) => E.raiseKind (inval (), "listen", NONE)
                | (_, NONE) => bindTo (w, s, wildcard s)
                | _ => ();
                #state s := Listening;
                #backlog s := Int.max (backlog, 1);
                touch w;
                note (w, SOME (#host s), "listen " ^ addrText (!(#localAddr s))))
           | (D.Stream, Listening) => #backlog s := Int.max (backlog, 1)
           | (D.Stream, _) => E.raiseKind (inval (), "listen", NONE)
           | _ => E.raiseKind (E.Unsupported, "listen", NONE)
         end,
       accept = fn (h, d) =>
         (ignore (get (h, "accept"));
          waitFor (w, "accept", NONE, d, fn () => acceptOne (w, get (h, "accept")))),
       tryAccept = fn h => acceptOne (w, get (h, "accept")),
       connect = fn (h, a, d) =>
         let val s = get (h, "connect") in
           if expired (w, d) then E.raiseKind (E.TimedOut, "connect", SOME a)
           else if startConnect (w, s, a) then ()
           else waitFor (w, "connect", SOME a, d, fn () => connectResult (get (h, "connect"), a))
         end,
       startConnect = fn (h, a) => startConnect (w, get (h, "connect"), a),
       finishConnect = fn (h, a) =>
         let val s = get (h, "connect")
         in case !(#state s) of Failed k => (#pending s := 0; E.raiseKind (k, "connect", SOME a)) | _ => () end,
       recv = fn (h, sl, d) =>
         (ignore (get (h, "read"));
          waitFor (w, "read", NONE, d, fn () => recvAny (w, get (h, "read"), sl))),
       tryRecv = fn (h, sl) => recvAny (w, get (h, "read"), sl),
       send = send,
       trySend = fn (h, slices) => sendAny (w, get (h, "write"), slices),
       sendArr = fn (h, sl, d) => send (h, [Word8VectorSlice.full (Word8ArraySlice.vector sl)], d),
       recvFrom = recvFrom,
       tryRecvFrom = fn (h, sl) => recvFromAny (w, get (h, "receive"), sl),
       sendTo = sendTo,
       trySendTo = fn (h, a, sl) => SOME (sendTo (h, a, sl, NetDeadline.never)),
       recvMsg = fn (h, sl, d) =>
         (ignore (get (h, "receive"));
          waitFor (w, "receive", NONE, d,
                   fn () => let val s = get (h, "receive")
                            in Option.map (fn (n, g) => (n, receivedOf (s, g, Word8ArraySlice.length sl))) (datagramRecv (w, s, sl)) end)),
       sendMsg = fn (h, sending : D.sending, slices, d) =>
         let val s = get (h, "send")
         in
           if expired (w, d) then E.raiseKind (E.TimedOut, "send", #destination sending)
           else datagramSend (w, s, #destination sending, Word8VectorSlice.concat slices,
                              getOpt (#trafficClass sending, opt (s, O.trafficClass)))
         end,
       recvBatch = fn (h, slices, d) =>
         (case slices of
            [] => (ignore (get (h, "receive")); [])
          | first :: rest =>
              let
                val one = recvFrom (h, first, d)
                fun more [] = []
                  | more (sl :: r) =
                      case recvFromAny (w, get (h, "receive"), sl) of
                        SOME got => got :: more r
                      | NONE => []
              in one :: more rest end),
       sendBatch = fn (h, datagrams, d) =>
         let
           val () = ignore (get (h, "send"))
           fun go ([], k) = k
             | go ((a, sl) :: rest, k) =
                 (case (ignore (sendTo (h, a, sl, d)); NONE) handle e => SOME e of
                    NONE => go (rest, k + 1)
                  | SOME e => if k = 0 then raise e else k)
         in go (datagrams, 0) end,
       shutdown = fn (h, how) => shutdownSock (w, get (h, "shutdown"), how),
       close = fn h => closeSock (w, get (h, "close")),
       localAddr = fn h => let val s = get (h, "localAddr") in getOpt (!(#localAddr s), wildcard s) end,
       peerAddr = fn h =>
         let val s = get (h, "peerAddr")
         in
           case (#kind s, !(#state s), !(#remote s)) of
             (D.Stream, Open, SOME a) => a
           | (D.Dgram, _, SOME a) => a
           | _ => E.raiseKind (E.NotConnected, "peerAddr", NONE)
         end,
       getOpt = fn (h, key) => getOption (w, get (h, "getOpt"), key),
       setOpt = fn (h, key, v) => setOption (get (h, "setOpt"), key, v),
       setOptBytes = fn (h, _, _) => (ignore (get (h, "setOpt")); E.raiseKind (E.Unsupported, "setOpt", NONE)),
       getOptBytes = fn (h, key, cap) =>
         let val s = get (h, "getOpt")
         in if key = O.tcpInfo then tcpInfo (w, s, cap) else E.raiseKind (E.Unsupported, "getOpt", NONE) end,
       poller = newPoller (w, not shared),
       resolve = resolveName w,
       reverse = reverseName w,
       interfaces = fn () => case node of SOME n => interfacesOf (w, n) | NONE => [],
       interfaceIndex = fn name => (case name of "lo" => SOME 1 | "eth0" => SOME 2 | _ => NONE),
       interfaceName = fn i => (case i of 1 => SOME "lo" | 2 => SOME "eth0" | _ => NONE),
       sendFile = fn _ => E.raiseKind (E.Unsupported, "sendFile", NONE),
       icmpEcho = fn (a, _, d) => case node of SOME n => SOME (echo (w, n, a, d)) | NONE => NONE}
    end

  (* ---- the world *)
  fun probability p = p >= 0.0 andalso p <= 1.0

  fun world {seed, latency = (lo, hi), loss, reorder, mtu} =
    let
      val () = if Time.< (lo, zero) orelse Time.< (hi, lo) orelse not (probability loss)
                  orelse not (probability reorder) orelse mtu < 1
               then raise Domain else ()
      val w : world =
        {stamp = ref (), rng = ref (Random.fromSeed seed), latency = (lo, hi), loss = loss, reorder = reorder, mtu = mtu,
         clock = ref zero, heap = ref (Array.array (64, noEvent)), size = ref 0, seq = ref 0,
         nodes = ref (Array.array (16, NONE)), nodeCount = ref 0,
         links = ref [], busy = ref [], partitions = ref [],
         socks = ref (Array.array (64, NONE)), next = ref firstSock, stalled = ref [], held = ref [],
         lines = ref [], progress = ref 0, loop = ref NONE, inLoop = ref false, loopStalled = ref false, wdriver = ref NONE}
    in #wdriver w := SOME (makeDriver (w, NONE, "sim", false)); w end

  fun mineOrDomain (w : world, n : node) = if #stamp n = #stamp w then () else raise Domain

  fun host (w : world, {name, addresses}) =
    let
      val addresses = List.map IpAddr.unmap addresses
      fun checkUnique [] = ()
        | checkUnique (a :: rest) =
            if isSome (ownerOf (w, a)) orelse List.exists (fn b => b = a) rest then
              E.raiseKind (E.AddressInUse, "host " ^ name, SOME (SockAddr.ip (a, 0)))
            else checkUnique rest
      val () = checkUnique addresses
      val id = !(#nodeCount w)
      val n = {id = id, stamp = #stamp w, name = name, addresses = addresses,
               nextPort = ref 49152, socks = ref [], driver = ref NONE}
      val () =
        if id >= Array.length (!(#nodes w)) then
          let val bigger = Array.array (2 * Array.length (!(#nodes w)), NONE)
          in Array.copy {src = !(#nodes w), dst = bigger, di = 0}; #nodes w := bigger end
        else ()
    in Array.update (!(#nodes w), id, SOME n); #nodeCount w := id + 1; n end

  fun driver (w, n : node) =
    (mineOrDomain (w, n);
     case !(#driver n) of
       SOME d => d
     | NONE => let val d = makeDriver (w, SOME n, "sim:" ^ #name n, false) in #driver n := SOME d; d end)

  fun worldDriver (w : world) = valOf (!(#wdriver w))

  fun loop (w : world) =
    case !(#loop w) of
      SOME l => l
    | NONE =>
        let val l = NetDriver.using (makeDriver (w, NONE, "sim", true), NetLoop.create)
        in #loop w := SOME l; l end

  fun resolver w =
    NetResolver.custom
      {name = "sim",
       lookup = fn {host, family, ...} =>
         resolveName w {host = host, passive = false,
                        family = case family of NetResolver.AnyFamily => 0 | NetResolver.OnlyV4 => 1 | NetResolver.OnlyV6 => 2},
       reverse = fn (a, _) => reverseName w a}

  fun link (w : world, a : node, b : node, path as {latency, loss, bandwidth}) =
    (mineOrDomain (w, a);
     mineOrDomain (w, b);
     if Time.< (latency, zero) orelse not (probability loss)
        orelse (case bandwidth of SOME n => n < 1 | NONE => false)
     then raise Domain else ();
     #links w := (#id a, #id b, path)
                 :: List.filter (fn (x, y, _) => not ((x = #id a andalso y = #id b) orelse (x = #id b andalso y = #id a)))
                                (!(#links w)))

  fun partition (w : world, side, other) =
    (List.app (fn n => mineOrDomain (w, n)) (side @ other);
     #partitions w := !(#partitions w) @ [(List.map #id side, List.map #id other)];
     touch w;
     note (w, NONE, "partition " ^ String.concatWith " " (List.map #name side) ^ " | "
                    ^ String.concatWith " " (List.map #name other)))

  fun heal (w : world) =
    let
      fun again id =
        let
          val s = sockAt (w, id)
          val () = #stalled s := false
          val items = Queue.toList (#wire s)
        in
          case items of
            [] => ()
          | {dst, at, ...} :: _ =>
              let
                val t0 = addTime (!(#clock w), delay (w, #host s, dst))
                val last = List.foldl (fn ({at, ...} : item, t) => (at := later (!at, t); !at)) t0 items
              in
                #last s := later (last, !(#last s));
                schedule (w, !at, fn () => deliver (w, s))
              end
        end
      val stalled = List.rev (!(#stalled w))
      val held = List.rev (!(#held w))
    in
      #partitions w := [];
      #stalled w := [];
      #held w := [];
      note (w, NONE, "heal");
      List.app again stalled;
      List.app (fn f => f ()) held;
      touch w
    end

  fun now (w : world) = !(#clock w)
  fun trace (w : world) = List.rev (!(#lines w))

  (* the loop run with what is ready, the clock where it is *)
  fun runReady (w : world) =
    case !(#loop w) of
      SOME l => if !(#inLoop w) then () else withLoop (w, fn () => NetLoop.runOnce (l, NetDeadline.now ()))
    | NONE => ()

  fun run (w : world, f) =
    NetDriver.using (worldDriver w, fn () =>
      let
        val result = f ()
        fun drain () = if advanceOnce (w, NONE) then drain () else ()
      in
        (case !(#loop w) of
           SOME l => if !(#inLoop w) then () else withLoop (w, fn () => NetLoop.run l)
         | NONE => ());
        drain ();
        result
      end)

  fun advance (w : world, t) =
    NetDriver.using (worldDriver w, fn () =>
      let
        val target = addTime (!(#clock w), later (t, zero))
        fun go () = if Time.< (!(#clock w), target) then (step (w, NetDeadline.at target, "advance"); go ()) else ()
        fun settle () =
          (runDue w;
           runReady w;
           case top w of
             SOME e => if not (Time.< (target, #at e)) then settle () else ()
           | NONE => ())
      in
        go ();
        settle ()
      end)
end
