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
    pendingMigration : {peer : SockAddr.t, challenge : Word8Vector.vector} option ref,
    conn : QuicConn.conn,
    timer : NetLoop.ticket option ref,
    rxTicket : NetLoop.ticket option ref,
    closed : bool ref,
    onEvent : (loop_conn * QuicConn.event -> unit) ref
  }

  type server_entry = {
    lc : loop_conn,
    origDcid : Word8Vector.vector
  }

  type server = {
    lp : NetLoop.loop,
    sock : Udp.socket,
    rxTicket : NetLoop.ticket option ref,
    conns : server_entry list ref,
    closed : bool ref
  }

  val maxUdpRead = 65536
  val maxServerConns = 4096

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
      val remoteStr = SockAddr.toString (#remote cli)
      fun recvMatching () =
        (let val (n, from) = Udp.recvFrom (#sock cli, Word8ArraySlice.full (#rxBuf cli))
         in
           if SockAddr.toString from = remoteStr then
             SOME (Word8ArraySlice.vector (Word8ArraySlice.slice (#rxBuf cli, 0, SOME n)))
           else if NetDeadline.expired waitDl then NONE
           else recvMatching ()
         end
         handle NetError.Error {kind = NetError.TimedOut, ...} => NONE)
      val got = recvMatching ()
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
    if maxBytes < 0 then
      raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = NONE, message = "negative maxBytes cap"}
    else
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

  fun toStream (cli : client, sid : QuicTypes.stream_id) : NetStream.stream =
    let
      val rdDl = ref NetDeadline.never
      val wrDl = ref NetDeadline.never
      val eof = ref false
      val finSent = ref false
      val closedStream = ref false
      fun readFn (sl : Word8ArraySlice.slice) : int =
        let val cap = Word8ArraySlice.length sl
        in
          if cap = 0 orelse !eof orelse !closedStream then 0
          else
            let
              fun lp () =
                let val (chunk, fin) = QuicConn.readStream (#conn cli, sid, cap)
                in
                  if Word8Vector.length chunk > 0 then
                    let
                      val n = Word8Vector.length chunk
                      val (dst, di, _) = Word8ArraySlice.base sl
                      val () = Word8ArraySlice.copyVec {
                        src = Word8VectorSlice.slice (chunk, 0, SOME n),
                        dst = dst,
                        di = di
                      }
                      val () = if fin then eof := true else ()
                    in n end
                  else if fin then (eof := true; 0)
                  else if QuicConn.isClosed (#conn cli) then (eof := true; 0)
                  else if NetDeadline.expired (!rdDl) then
                    raise NetError.Error {kind = NetError.TimedOut, operation = "Quic.toStream.read", address = SOME (#remote cli), transferred = 0}
                  else (ignore (step (cli, !rdDl)); lp ())
                end
            in lp () end
        end
      fun writeFn (slices : Word8VectorSlice.slice list) : int =
        if !closedStream orelse !finSent orelse QuicConn.isClosed (#conn cli) then
          raise NetError.Error {kind = NetError.Closed, operation = "Quic.toStream.write", address = SOME (#remote cli), transferred = 0}
        else if NetDeadline.expired (!wrDl) then
          raise NetError.Error {kind = NetError.TimedOut, operation = "Quic.toStream.write", address = SOME (#remote cli), transferred = 0}
        else
          let
            val nonEmpty = List.filter (fn s => Word8VectorSlice.length s > 0) slices
            val payload = Word8Vector.concat (List.map Word8VectorSlice.vector nonEmpty)
            val total = Word8Vector.length payload
          in
            if total = 0 then 0
            else (QuicConn.writeStream (#conn cli, sid, payload, false); flush cli; total)
          end
      fun shutdownWriteFn () =
        if !finSent orelse !closedStream then ()
        else
          (finSent := true;
           QuicConn.writeStream (#conn cli, sid, Word8Vector.fromList [], true);
           flush cli)
      fun closeFn () =
        if !closedStream then ()
        else
          (if not (!finSent) andalso not (QuicConn.isClosed (#conn cli)) then
             (shutdownWriteFn () handle _ => ())
           else ();
           closedStream := true;
           eof := true)
    in
      NetStream.make {
        name = "quic-stream(" ^ IntInf.toString sid ^ ")",
        read = readFn,
        write = writeFn,
        shutdownWrite = shutdownWriteFn,
        close = closeFn,
        setReadDeadline = fn d => rdDl := d,
        setWriteDeadline = fn d => wrDl := d
      }
    end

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
        lp = lp, sock = sock, ownsSock = true, peer = ref remote, pendingMigration = ref NONE,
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
                 NetError.Done (n, from) =>
                   if !(#closed r) then ()
                   else if SockAddr.toString from <> SockAddr.toString (!(#peer r)) then
                     recvLoop ()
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

  val retryTokenTtlMs : IntInf.int = IntInf.fromInt 30000

  fun encodeU64BE (v : IntInf.int) : Word8Vector.vector =
    let val w = Word64.fromLargeInt v
    in
      Word8Vector.tabulate (8, fn i =>
        Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((7 - i) * 8)), 0wxFF))))
    end

  fun decodeU64BE (bv : Word8Vector.vector, off : int) : IntInf.int =
    let
      fun lp (i, acc) =
        if i = 8 then Word64.toLargeInt acc
        else
          let val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (bv, off + i)))
          in lp (i + 1, Word64.orb (Word64.<< (acc, 0w8), b)) end
    in lp (0, Word64.fromInt 0) end

  (* Length-framed & timestamped Stateless Retry Token (RFC 9000 s8.1.3):
     token = issuedMs(8) || origDcidLen(1) || origDcid || mac(32)
     mac   = HMAC-SHA256(secret, peerLen(2) || peerBytes || origDcidLen(1) || origDcid || retryScidLen(1) || retryScid || issuedMs(8)) *)
  fun makeRetryToken (secret : Word8Vector.vector, peer : SockAddr.t,
                      origDcid : Word8Vector.vector, retryScid : Word8Vector.vector, now : Time.time) : Word8Vector.vector =
    let
      val peerBytes = Byte.stringToBytes (SockAddr.toString peer)
      val plen = Word8Vector.length peerBytes
      val dlen = Word8Vector.length origDcid
      val rlen = Word8Vector.length retryScid
      val issuedBytes = encodeU64BE (Time.toMilliseconds now)
      val msg = Word8Vector.concat [
        Word8Vector.fromList [Word8.fromInt ((plen div 256) mod 256), Word8.fromInt (plen mod 256)],
        peerBytes,
        Word8Vector.fromList [Word8.fromInt (dlen mod 256)],
        origDcid,
        Word8Vector.fromList [Word8.fromInt (rlen mod 256)],
        retryScid,
        issuedBytes
      ]
      val mac = HmacSha256.mac {key = secret, message = msg}
    in
      Word8Vector.concat [issuedBytes, Word8Vector.fromList [Word8.fromInt (dlen mod 256)], origDcid, mac]
    end

  fun verifyRetryToken (secret : Word8Vector.vector, peer : SockAddr.t,
                        retryScid : Word8Vector.vector, token : Word8Vector.vector, now : Time.time) : Word8Vector.vector option =
    let val len = Word8Vector.length token
    in
      if len < 41 then NONE
      else
        let
          val issuedMs = decodeU64BE (token, 0)
          val issuedBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (token, 0, SOME 8))
          val dlen = Word8.toInt (Word8Vector.sub (token, 8))
        in
          if dlen > 20 orelse 9 + dlen + 32 <> len then NONE
          else
            let
              val origDcid = Word8VectorSlice.vector (Word8VectorSlice.slice (token, 9, SOME dlen))
              val mac = Word8VectorSlice.vector (Word8VectorSlice.slice (token, 9 + dlen, SOME 32))
              val peerBytes = Byte.stringToBytes (SockAddr.toString peer)
              val plen = Word8Vector.length peerBytes
              val rlen = Word8Vector.length retryScid
              val msg = Word8Vector.concat [
                Word8Vector.fromList [Word8.fromInt ((plen div 256) mod 256), Word8.fromInt (plen mod 256)],
                peerBytes,
                Word8Vector.fromList [Word8.fromInt dlen],
                origDcid,
                Word8Vector.fromList [Word8.fromInt (rlen mod 256)],
                retryScid,
                issuedBytes
              ]
              val expMac = HmacSha256.mac {key = secret, message = msg}
              val nowMs = Time.toMilliseconds now
              val fresh = IntInf.>= (nowMs, issuedMs) andalso IntInf.<= (IntInf.- (nowMs, issuedMs), retryTokenTtlMs)
            in
              if fresh andalso ConstantTime.equalBytes (mac, expMac) then SOME origDcid else NONE
            end
        end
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

      fun pruneClosed () =
        #conns srv :=
          List.filter (fn {lc = LoopConn r, ...} => not (!(#closed r)) andalso not (QuicConn.isClosed (#conn r)))
            (!(#conns srv))

      fun findConn (hdr : QuicPacket.header_peek, from : SockAddr.t) : loop_conn option =
        let
          val dcid = #dcid hdr
          val fromStr = SockAddr.toString from
          fun active (LoopConn r) = not (!(#closed r)) andalso not (QuicConn.isClosed (#conn r))
        in
          case List.find (fn {lc, ...} => active lc andalso QuicConn.localCid (loopConn lc) = dcid) (!(#conns srv)) of
            SOME {lc, ...} => SOME lc
          | NONE =>
              if #pktType hdr = QuicPacket.Initial then
                Option.map #lc (List.find (fn {lc = (lc as LoopConn r), origDcid} =>
                  active lc andalso origDcid = dcid andalso SockAddr.toString (!(#peer r)) = fromStr) (!(#conns srv)))
              else NONE
        end

      fun handleIncoming (dgram : Word8Vector.vector, from : SockAddr.t) =
        let val now = NetDeadline.clock ()
        in
        case QuicPacket.peekHeader {bytes = dgram, shortDcidLen = cidLen} of
          NONE => ()
        | SOME hdr =>
            (case findConn (hdr, from) of
               SOME (lc as LoopConn r) =>
                 (* Bug #3 fix: authenticate datagram and validate path with PATH_CHALLENGE/PATH_RESPONSE BEFORE migrating #peer *)
                 let
                   val beforeAuth = QuicConn.authenticatedPackets (#conn r)
                   val () = QuicConn.feedDatagram (#conn r, dgram, now)
                   val afterAuth = QuicConn.authenticatedPackets (#conn r)
                 in
                   if afterAuth <= beforeAuth then ()
                   else
                     let
                       val resps = QuicConn.popPathResponses (#conn r)
                       val samePeer = SockAddr.toString from = SockAddr.toString (!(#peer r))
                       val () =
                         if samePeer then ()
                         else
                           case !(#pendingMigration r) of
                             SOME {peer = pPeer, challenge} =>
                               if SockAddr.toString pPeer = SockAddr.toString from
                                  andalso List.exists (fn d => ConstantTime.equalBytes (d, challenge)) resps then
                                 (#peer r := from; #pendingMigration r := NONE)
                               else ()
                           | NONE =>
                               let
                                 val canMigrate =
                                   QuicConn.isEstablished (#conn r)
                                   andalso (case QuicConn.peerTransportParams (#conn r) of
                                              SOME tp => not (#disableActiveMigration tp)
                                            | NONE => true)
                               in
                                 if canMigrate then
                                   let
                                     val chal = CryptoRandom.bytes rng 8
                                     val () = QuicConn.sendPathChallenge (#conn r, chal)
                                     val () = #pendingMigration r := SOME {peer = from, challenge = chal}
                                     val probeDgrams = QuicConn.pollDatagrams (#conn r, now)
                                   in
                                     List.app (fn d => ignore (NetLoop.sendTo (lp, sock, from, Word8VectorSlice.full d, fn _ => ()))) probeDgrams
                                   end
                                 else ()
                               end
                       val () = dispatchEvents lc
                       val () = loopFlush lc
                     in () end
                 end
             | NONE =>
                 (case (#pktType hdr, #version hdr, #scid hdr) of
                    (QuicPacket.Initial, SOME ver, SOME clientScid) =>
                      if Word8Vector.length dgram < 1200 then () (* RFC 9000 s.14.1 ignore under-padded Initials *)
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
                                SOME tok => verifyRetryToken (retrySecret, from, #dcid hdr, tok, now)
                              | NONE => NONE
                        in
                          case validated of
                            NONE =>
                              let
                                val retryScid = CryptoRandom.bytes rng 8
                                val tok = makeRetryToken (retrySecret, from, #dcid hdr, retryScid, now)
                                val retryPkt = QuicPacket.encodeRetry {
                                  version = ver, dcid = clientScid, scid = retryScid,
                                  origDcid = #dcid hdr, token = tok
                                }
                              in ignore (NetLoop.sendTo (lp, sock, from, Word8VectorSlice.full retryPkt, fn _ => ())) end
                          | SOME origDcid =>
                              let
                                val () = pruneClosed ()
                              in
                                if length (!(#conns srv)) >= maxServerConns then ()
                                else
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
                                      lp = lp, sock = sock, ownsSock = false, peer = ref from, pendingMigration = ref NONE,
                                      conn = conn, timer = ref NONE, rxTicket = ref NONE,
                                      closed = ref false, onEvent = ref (fn _ => ())
                                    }
                                    val lc = LoopConn r
                                    val handler = onConn lc
                                    val () = #onEvent r := handler
                                    val () = #conns srv := {lc = lc, origDcid = #dcid hdr} :: !(#conns srv)
                                    val () = QuicConn.feedDatagram (conn, dgram, now)
                                    val () = dispatchEvents lc
                                    val () = loopFlush lc
                                  in () end
                              end
                        end
                  | _ => ()))
        end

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
       List.app (fn {lc = (lc as LoopConn r), ...} => (cancelTimer lc; #closed r := true)) (!(#conns srv));
       #conns srv := [];
       Udp.close (#sock srv))
end
