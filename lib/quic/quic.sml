(* Quic: Direct-style (`Udp`) and event-loop (`NetLoop`) QUIC client and server
   drivers over sans-I/O `QuicConn` (docs/plans/lib/http.md, M3).

   Implements: QUIC *)
structure Quic :> QUIC =
struct
  type client = {
    sock : Udp.socket,
    remote : SockAddr.t,
    conn : QuicConn.conn,
    rxBuf : Word8Array.array
  }

  datatype loop_conn = LoopConn of {
    lp : NetLoop.loop,
    sock : Udp.socket,
    ownsSock : bool,
    peer : SockAddr.t ref,
    conn : QuicConn.conn,
    timer : NetLoop.ticket option ref,
    rxTicket : NetLoop.ticket option ref,
    closed : bool ref,
    onEvent : (loop_conn * QuicConn.event -> unit) ref
  }

  type server = {
    lp : NetLoop.loop,
    sock : Udp.socket,
    rxTicket : NetLoop.ticket option ref,
    conns : loop_conn list ref,
    closed : bool ref
  }

  val maxUdpRead = 65536

  fun sockVersion (sa : SockAddr.t) : IpAddr.version =
    case SockAddr.addr sa of
      SOME ip => IpAddr.version ip
    | NONE => IpAddr.V4

  (* ---- Direct-Style Client ---- *)

  fun flush (cli : client) : unit =
    let
      val now = NetDeadline.clock ()
      val dgrams = QuicConn.pollDatagrams (#conn cli, now)
    in
      List.app (fn d =>
        Udp.sendTo (#sock cli, #remote cli, Word8VectorSlice.full d)) dgrams
    end

  fun step (cli : client, deadline : NetDeadline.t) : QuicConn.event list =
    let
      val () = flush cli
      val nextT = QuicConn.nextTimeout (#conn cli)
      val waitDl =
        case nextT of
          NONE => deadline
        | SOME t => NetDeadline.earlier (deadline, NetDeadline.at t)
      val savedRd = Udp.getReadDeadline (#sock cli)
      val () = Udp.setReadDeadline (#sock cli, waitDl)
      val got =
        (let val (n, _) = Udp.recvFrom (#sock cli, Word8ArraySlice.full (#rxBuf cli))
         in SOME (Word8ArraySlice.vector (Word8ArraySlice.slice (#rxBuf cli, 0, SOME n))) end
         handle NetError.Error {kind = NetError.TimedOut, ...} => NONE)
      val () = Udp.setReadDeadline (#sock cli, savedRd)
      val now = NetDeadline.clock ()
      val () =
        case got of
          SOME dgram => QuicConn.feedDatagram (#conn cli, dgram, now)
        | NONE => QuicConn.onTimeout (#conn cli, now)
      val () = flush cli
    in QuicConn.pollEvents (#conn cli) end

  fun connect {remote, host, tls, version, transportParams, deadline} : client =
    let
      val sock = Udp.unbound (sockVersion remote)
      val rng = CryptoRandom.OsRandom
      val conn = QuicConn.newClient {
        tls = tls, host = host, version = version,
        transportParams = transportParams, rng = rng
      }
      val cli : client = {
        sock = sock, remote = remote, conn = conn,
        rxBuf = Word8Array.array (maxUdpRead, 0w0)
      }
      fun hsLoop () =
        if QuicConn.isEstablished conn then ()
        else if QuicConn.isClosed conn then
          (Udp.close sock;
           raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = NONE, message = "QUIC handshake failed"})
        else if NetDeadline.expired deadline then
          (Udp.close sock;
           raise NetError.Error {kind = NetError.TimedOut, operation = "Quic.connect", address = SOME remote, transferred = 0})
        else
          let val _ = step (cli, deadline)
          in hsLoop () end
      val () = hsLoop ()
    in cli end

  fun connectHost {host, port, resolver, tls, version, transportParams, deadline} : client =
    let
      val addrs = NetResolver.lookup (resolver, {host = host, family = NetResolver.AnyFamily, deadline = deadline})
    in
      case addrs of
        [] => raise NetError.Error {kind = NetError.NameNotFound, operation = "Quic.connectHost", address = NONE, transferred = 0}
      | ip :: _ =>
          connect {
            remote = SockAddr.ip (ip, port),
            host = SOME host,
            tls = tls,
            version = version,
            transportParams = transportParams,
            deadline = deadline
          }
    end

  fun clientConn (cli : client) = #conn cli
  fun clientLocalAddr (cli : client) = Udp.localAddr (#sock cli)

  fun readStreamAll (cli : client, sid : QuicTypes.stream_id, {maxBytes, deadline}) : Word8Vector.vector =
    let
      val acc = ByteBuf.new 1024
      fun lp () =
        let
          val (chunk, fin) = QuicConn.readStream (#conn cli, sid, Int.max (1, maxBytes - ByteBuf.length acc + 1))
          val () =
            if ByteBuf.length acc + Word8Vector.length chunk > maxBytes then
              raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = NONE, message = "QUIC stream exceeded maxBytes cap"}
            else ByteBuf.pushBytes (acc, chunk)
        in
          if fin then ByteBuf.toVector acc
          else if QuicConn.isClosed (#conn cli) then ByteBuf.toVector acc
          else if NetDeadline.expired deadline then
            raise NetError.Error {kind = NetError.TimedOut, operation = "Quic.readStreamAll", address = SOME (#remote cli), transferred = ByteBuf.length acc}
          else (ignore (step (cli, deadline)); lp ())
        end
    in lp () end

  fun closeClient (cli : client, spec) : unit =
    (QuicConn.close (#conn cli, spec);
     (flush cli handle _ => ());
     Udp.close (#sock cli))

  (* ---- Event-Loop Client & Multi-Connection Server ---- *)

  fun loopConn (LoopConn lc) = #conn lc
  fun loopPeer (LoopConn lc) = !(#peer lc)

  fun cancelTimer (LoopConn lc) =
    case !(#timer lc) of
      SOME t => (NetLoop.cancel t; #timer lc := NONE)
    | NONE => ()

  fun dispatchEvents (lc as LoopConn r) =
    let val evs = QuicConn.pollEvents (#conn r)
    in List.app (fn ev => !(#onEvent r) (lc, ev)) evs end

  fun armTimer (lc as LoopConn r) : unit =
    (cancelTimer lc;
     if !(#closed r) orelse QuicConn.isClosed (#conn r) then ()
     else
       case QuicConn.nextTimeout (#conn r) of
         NONE => ()
       | SOME target =>
           let
             val now = NetDeadline.clock ()
             val delay = if Time.> (target, now) then Time.- (target, now) else Time.fromMilliseconds (IntInf.fromInt 1)
             val t = NetLoop.after (#lp r, delay, fn () =>
               ( #timer r := NONE;
                 if !(#closed r) then ()
                 else
                   (QuicConn.onTimeout (#conn r, NetDeadline.clock ());
                    dispatchEvents lc;
                    loopFlush lc) ))
           in #timer r := SOME t end)

  and loopFlush (lc as LoopConn r) : unit =
    if !(#closed r) then ()
    else
      let
        val now = NetDeadline.clock ()
        val dgrams = QuicConn.pollDatagrams (#conn r, now)
        val peer = !(#peer r)
        val () = List.app (fn d =>
          ignore (NetLoop.sendTo (#lp r, #sock r, peer, Word8VectorSlice.full d, fn _ => ()))) dgrams
      in armTimer lc end

  fun loopClose (lc as LoopConn r, spec) : unit =
    if !(#closed r) then ()
    else
      (QuicConn.close (#conn r, spec);
       loopFlush lc;
       #closed r := true;
       cancelTimer lc;
       case !(#rxTicket r) of
         SOME t => (NetLoop.cancel t; #rxTicket r := NONE)
       | NONE => ();
       if #ownsSock r then Udp.close (#sock r) else ())

  fun loopConnect (lp : NetLoop.loop, {remote, host, tls, version, transportParams, onEvent}) : loop_conn =
    let
      val sock = Udp.unbound (sockVersion remote)
      val rng = CryptoRandom.OsRandom
      val conn = QuicConn.newClient {
        tls = tls, host = host, version = version,
        transportParams = transportParams, rng = rng
      }
      val rxBuf = Word8Array.array (maxUdpRead, 0w0)
      val r = {
        lp = lp, sock = sock, ownsSock = true, peer = ref remote,
        conn = conn, timer = ref NONE, rxTicket = ref NONE,
        closed = ref false, onEvent = ref onEvent
      }
      val lc = LoopConn r
      fun recvLoop () =
        if !(#closed r) orelse Udp.isClosed sock then ()
        else
          let
            val t = NetLoop.recvFrom (lp, sock, Word8ArraySlice.full rxBuf, fn outcome =>
              (#rxTicket r := NONE;
               case outcome of
                 NetError.Done (n, _) =>
                   if !(#closed r) then ()
                   else
                     let
                       val dgram = Word8ArraySlice.vector (Word8ArraySlice.slice (rxBuf, 0, SOME n))
                       val () = QuicConn.feedDatagram (conn, dgram, NetDeadline.clock ())
                       val () = dispatchEvents lc
                       val () = loopFlush lc
                     in if not (QuicConn.isClosed conn) then recvLoop () else () end
               | NetError.Failed _ => ()))
          in #rxTicket r := SOME t end
      val () = loopFlush lc
      val () = recvLoop ()
    in lc end

  (* Stateless Retry Token: HMAC-SHA256(secret, addrString || origDcid) || origDcid *)
  fun makeRetryToken (secret : Word8Vector.vector, peer : SockAddr.t, origDcid : Word8Vector.vector) : Word8Vector.vector =
    let
      val peerBytes = Byte.stringToBytes (SockAddr.toString peer)
      val msg = Word8Vector.concat [peerBytes, origDcid]
      val mac = Byte.stringToBytes (HmacSha256.mac {key = Byte.bytesToString secret, message = Byte.bytesToString msg})
    in Word8Vector.concat [mac, origDcid] end

  fun verifyRetryToken (secret : Word8Vector.vector, peer : SockAddr.t, token : Word8Vector.vector) : Word8Vector.vector option =
    let val len = Word8Vector.length token
    in
      if len < 32 then NONE
      else
        let
          val mac = Word8VectorSlice.vector (Word8VectorSlice.slice (token, 0, SOME 32))
          val origDcid = Word8VectorSlice.vector (Word8VectorSlice.slice (token, 32, NONE))
          val peerBytes = Byte.stringToBytes (SockAddr.toString peer)
          val expMac = HmacSha256.mac {key = Byte.bytesToString secret, message = Byte.bytesToString (Word8Vector.concat [peerBytes, origDcid])}
        in if HmacSha256.equal (Byte.bytesToString mac, expMac) then SOME origDcid else NONE end
    end

  fun listen (lp : NetLoop.loop, {addr, tls, versions, transportParams, requireRetry, onConn}) : server =
    let
      val sock = Udp.bind addr
      val rng = CryptoRandom.OsRandom
      val retrySecret = CryptoRandom.bytes rng 32
      val rxBuf = Word8Array.array (maxUdpRead, 0w0)
      val srv : server = {
        lp = lp, sock = sock, rxTicket = ref NONE, conns = ref [], closed = ref false
      }
      val cidLen = 8

      fun findByDcid (dcid : Word8Vector.vector) : loop_conn option =
        List.find (fn LoopConn r => not (!(#closed r)) andalso QuicConn.localCid (#conn r) = dcid) (!(#conns srv))

      fun handleIncoming (dgram : Word8Vector.vector, from : SockAddr.t) =
        case QuicPacket.peekHeader {bytes = dgram, shortDcidLen = cidLen} of
          NONE => ()
        | SOME hdr =>
            (case findByDcid (#dcid hdr) of
               SOME (lc as LoopConn r) =>
                 (* Active connection migration: update peer address on valid packets *)
                 let
                   val () = #peer r := from
                   val () = QuicConn.feedDatagram (#conn r, dgram, NetDeadline.clock ())
                   val () = dispatchEvents lc
                   val () = loopFlush lc
                 in () end
             | NONE =>
                 (case (#pktType hdr, #version hdr, #scid hdr) of
                    (QuicPacket.Initial, SOME ver, SOME clientScid) =>
                      if Word8Vector.length dgram < 1200 then () (* RFC 9000 §14.1 ignore under-padded Initials *)
                      else if not (List.exists (fn v => v = ver) versions) then
                        let val vn = QuicPacket.encodeVersionNegotiation {dcid = clientScid, scid = #dcid hdr, versions = versions}
                        in ignore (NetLoop.sendTo (lp, sock, from, Word8VectorSlice.full vn, fn _ => ())) end
                      else
                        let
                          val tokOpt = #token hdr
                          val validated =
                            if not requireRetry then SOME (#dcid hdr)
                            else
                              case tokOpt of
                                SOME tok => verifyRetryToken (retrySecret, from, tok)
                              | NONE => NONE
                        in
                          case validated of
                            NONE =>
                              let
                                val retryScid = CryptoRandom.bytes rng 8
                                val tok = makeRetryToken (retrySecret, from, #dcid hdr)
                                val retryPkt = QuicPacket.encodeRetry {
                                  version = ver, dcid = clientScid, scid = retryScid,
                                  origDcid = #dcid hdr, token = tok
                                }
                              in ignore (NetLoop.sendTo (lp, sock, from, Word8VectorSlice.full retryPkt, fn _ => ())) end
                          | SOME origDcid =>
                              let
                                val tpWithRetry : QuicTypes.transport_params = {
                                  originalDcid = SOME origDcid,
                                  maxIdleTimeoutMs = #maxIdleTimeoutMs transportParams,
                                  statelessResetToken = #statelessResetToken transportParams,
                                  maxUdpPayloadSize = #maxUdpPayloadSize transportParams,
                                  initialMaxData = #initialMaxData transportParams,
                                  initialMaxStreamDataBidiLocal = #initialMaxStreamDataBidiLocal transportParams,
                                  initialMaxStreamDataBidiRemote = #initialMaxStreamDataBidiRemote transportParams,
                                  initialMaxStreamDataUni = #initialMaxStreamDataUni transportParams,
                                  initialMaxStreamsBidi = #initialMaxStreamsBidi transportParams,
                                  initialMaxStreamsUni = #initialMaxStreamsUni transportParams,
                                  ackDelayExponent = #ackDelayExponent transportParams,
                                  maxAckDelayMs = #maxAckDelayMs transportParams,
                                  disableActiveMigration = #disableActiveMigration transportParams,
                                  activeConnectionIdLimit = #activeConnectionIdLimit transportParams,
                                  initialSourceCid = NONE,
                                  retrySourceCid = if requireRetry then SOME (#dcid hdr) else NONE,
                                  maxDatagramFrameSize = #maxDatagramFrameSize transportParams
                                }
                                val conn = QuicConn.newServer ({
                                  tls = tls, version = ver, transportParams = tpWithRetry,
                                  rng = rng, addrValidated = requireRetry
                                }, {clientDcid = #dcid hdr, clientScid = clientScid})
                                val r = {
                                  lp = lp, sock = sock, ownsSock = false, peer = ref from,
                                  conn = conn, timer = ref NONE, rxTicket = ref NONE,
                                  closed = ref false, onEvent = ref (fn _ => ())
                                }
                                val lc = LoopConn r
                                val handler = onConn lc
                                val () = #onEvent r := handler
                                val () = #conns srv := lc :: !(#conns srv)
                                val () = QuicConn.feedDatagram (conn, dgram, NetDeadline.clock ())
                                val () = dispatchEvents lc
                                val () = loopFlush lc
                              in () end
                        end
                  | _ => ()))

      fun recvLoop () =
        if !(#closed srv) orelse Udp.isClosed sock then ()
        else
          let
            val t = NetLoop.recvFrom (lp, sock, Word8ArraySlice.full rxBuf, fn outcome =>
              (#rxTicket srv := NONE;
               case outcome of
                 NetError.Done (n, from) =>
                   if !(#closed srv) then ()
                   else
                     (handleIncoming (Word8ArraySlice.vector (Word8ArraySlice.slice (rxBuf, 0, SOME n)), from);
                      recvLoop ())
               | NetError.Failed _ => ()))
          in #rxTicket srv := SOME t end
      val () = recvLoop ()
    in srv end

  fun serverAddr (srv : server) = Udp.localAddr (#sock srv)

  fun closeServer (srv : server) : unit =
    if !(#closed srv) then ()
    else
      (#closed srv := true;
       case !(#rxTicket srv) of
         SOME t => (NetLoop.cancel t; #rxTicket srv := NONE)
       | NONE => ();
       List.app (fn lc as LoopConn r => (cancelTimer lc; #closed r := true)) (!(#conns srv));
       #conns srv := [];
       Udp.close (#sock srv))
end
