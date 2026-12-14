(* Tls: Direct-style TLS 1.3 and TLS 1.2 connections and listeners over
   NetStream, NetConn, and Tcp (docs/plans/lib/tls.md, M8).

   Implements: TLS *)
structure Tls :> TLS =
struct
  type conn = {
    engine : TlsEngine.engine,
    stream : NetStream.stream,
    netConn : NetConn.conn option,
    requireCloseNotify : bool,
    readDeadline : NetDeadline.t ref,
    writeDeadline : NetDeadline.t ref,
    readBuf : Word8Array.array,
    closed : bool ref
  }

  type listener = {
    cfg : TlsConfig.server_config,
    inner : NetConn.listener
  }

  fun mkConn (engine, stream, netConnOpt, reqCn) : conn =
    let
      val rd = case netConnOpt of SOME nc => NetConn.getReadDeadline nc | NONE => NetDeadline.never
      val wd = case netConnOpt of SOME nc => NetConn.getWriteDeadline nc | NONE => NetDeadline.never
    in {
      engine = engine,
      stream = stream,
      netConn = netConnOpt,
      requireCloseNotify = reqCn,
      readDeadline = ref rd,
      writeDeadline = ref wd,
      readBuf = Word8Array.array (16645, 0w0),
      closed = ref false
    } end

  fun clientStream (cfg, {host, stream}) =
    mkConn (TlsEngine.newClient (cfg, {host = host}), stream, NONE, #requireCloseNotify (TlsConfig.inspectClient cfg))

  fun serverStream (cfg, stream) =
    mkConn (TlsEngine.newServer cfg, stream, NONE, #requireCloseNotify (TlsConfig.inspectServer cfg))

  fun clientConn (cfg, {host, conn}) =
    mkConn (TlsEngine.newClient (cfg, {host = host}), NetConn.toStream conn, SOME conn, #requireCloseNotify (TlsConfig.inspectClient cfg))

  fun serverConn (cfg, conn) =
    mkConn (TlsEngine.newServer cfg, NetConn.toStream conn, SOME conn, #requireCloseNotify (TlsConfig.inspectServer cfg))

  fun flushWire (c : conn) =
    if TlsEngine.hasWireOut (#engine c) then
      let val out = TlsEngine.takeWire (#engine c)
      in
        if Word8Vector.length out > 0 then
          NetStream.writeAll (#stream c, [Word8VectorSlice.full out])
        else ()
      end
    else ()

  fun flushWireBestEffort (c : conn) =
    (flushWire c handle _ => ())

  fun applyDeadlines (c : conn, rd, wd) =
    (NetStream.setReadDeadline (#stream c, rd);
     NetStream.setWriteDeadline (#stream c, wd))

  fun setReadDeadline (c : conn, d) =
    (#readDeadline c := d; NetStream.setReadDeadline (#stream c, d))

  fun setWriteDeadline (c : conn, d) =
    (#writeDeadline c := d; NetStream.setWriteDeadline (#stream c, d))

  fun setDeadline (c : conn, d) =
    (setReadDeadline (c, d); setWriteDeadline (c, d))

  fun getReadDeadline (c : conn) = !(#readDeadline c)
  fun getWriteDeadline (c : conn) = !(#writeDeadline c)

  fun driveHandshake (c : conn) =
    let
      fun step () =
        let val () = flushWire c
        in
          if TlsEngine.isEstablished (#engine c) then ()
          else if TlsEngine.peerSentCloseNotify (#engine c) then
            TlsError.raiseError (TlsError.UnexpectedEof, "TLS-HS-EOF", "peer sent close_notify during handshake")
          else
            let
              val n = NetStream.read (#stream c, Word8ArraySlice.full (#readBuf c))
            in
              if n = 0 then
                TlsError.raiseError (TlsError.UnexpectedEof, "TLS-HS-EOF", "transport EOF during TLS handshake")
              else
                let
                  val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (#readBuf c, 0, SOME n))
                  val () =
                    (TlsEngine.feedWire (#engine c, Word8VectorSlice.full chunk))
                    handle ex => (flushWireBestEffort c; raise ex)
                in step () end
            end
        end
    in
      if !(#closed c) then TlsError.raiseError (TlsError.Closed, "TLS-CLOSED", "TLS connection is closed")
      else step ()
    end

  fun handshake' (c : conn, deadline : NetDeadline.t) =
    if TlsEngine.isEstablished (#engine c) then ()
    else
      let
        val prevRd = !(#readDeadline c)
        val prevWd = !(#writeDeadline c)
        val effRd = NetDeadline.earlier (prevRd, deadline)
        val effWd = NetDeadline.earlier (prevWd, deadline)
        val () = applyDeadlines (c, effRd, effWd)
      in
        (driveHandshake c; applyDeadlines (c, prevRd, prevWd))
        handle ex => (applyDeadlines (c, prevRd, prevWd); raise ex)
      end

  fun handshake c = handshake' (c, NetDeadline.never)

  fun ensureHandshake c =
    if TlsEngine.isEstablished (#engine c) then () else handshake c

  fun read (c : conn, sl : Word8ArraySlice.slice) : int =
    if !(#closed c) then TlsError.raiseError (TlsError.Closed, "TLS-READ-CLOSED", "TLS connection is closed")
    else
      let
        val want = Word8ArraySlice.length sl
      in
        if want = 0 then 0
        else
          let
            val () = ensureHandshake c
            fun deliver () =
              let
                val got = TlsEngine.takeApp (#engine c, want)
                val k = Word8Vector.length got
                val (arr, baseOff, _) = Word8ArraySlice.base sl
                val () = Word8ArraySlice.copyVec {src = Word8VectorSlice.full got, dst = arr, di = baseOff}
              in k end
            fun pump () =
              if TlsEngine.availableApp (#engine c) > 0 then deliver ()
              else if TlsEngine.peerSentCloseNotify (#engine c) then 0
              else
                let
                  val () = flushWire c
                  val n = NetStream.read (#stream c, Word8ArraySlice.full (#readBuf c))
                in
                  if n = 0 then
                    if #requireCloseNotify c then
                      TlsError.raiseError (TlsError.UnexpectedEof, "TLS-EOF", "transport EOF without TLS close_notify")
                    else 0
                  else
                    let
                      val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (#readBuf c, 0, SOME n))
                      val () =
                        (TlsEngine.feedWire (#engine c, Word8VectorSlice.full chunk))
                        handle ex => (flushWireBestEffort c; raise ex)
                      val () = flushWire c
                    in pump () end
                end
          in pump () end
      end

  fun readVec (c : conn, n : int) : Word8Vector.vector =
    if n < 0 orelse n > Word8Vector.maxLen then raise Size
    else if n = 0 then Word8Vector.fromList []
    else
      let
        val a = Word8Array.array (n, 0w0)
        val k = read (c, Word8ArraySlice.full a)
      in Word8ArraySlice.vector (Word8ArraySlice.slice (a, 0, SOME k)) end

  fun readExactly (c : conn, sl : Word8ArraySlice.slice) =
    let
      val total = Word8ArraySlice.length sl
      fun lp k =
        if k >= total then ()
        else
          case read (c, Word8ArraySlice.subslice (sl, k, NONE)) of
            0 => raise NetError.Error {kind = NetError.UnexpectedEnd, operation = "tls read", address = NONE, transferred = k}
          | n => lp (k + n)
    in lp 0 end

  fun write (c : conn, sl : Word8VectorSlice.slice) : int =
    if !(#closed c) then TlsError.raiseError (TlsError.Closed, "TLS-WRITE-CLOSED", "TLS connection is closed")
    else
      let
        val () = ensureHandshake c
        val n = Word8VectorSlice.length sl
      in
        if n = 0 then 0
        else
          let
            val k = TlsEngine.writeApp (#engine c, sl)
            val () = flushWire c
          in k end
      end

  fun writeAll (c : conn, slices : Word8VectorSlice.slice list) =
    let
      val () = ensureHandshake c
      fun lp [] = ()
        | lp (sl :: rest) =
            let val n = Word8VectorSlice.length sl
            in
              if n = 0 then lp rest
              else (ignore (TlsEngine.writeApp (#engine c, sl)); flushWire c; lp rest)
            end
    in lp slices end

  fun writeString (c : conn, text : string) =
    writeAll (c, [Word8VectorSlice.full (Byte.stringToBytes text)])

  fun writeEarlyData (c : conn, sl : Word8VectorSlice.slice) : int =
    if !(#closed c) then TlsError.raiseError (TlsError.Closed, "TLS-0RTT-CLOSED", "TLS connection is closed")
    else
      let
        val k = TlsEngine.writeEarlyData (#engine c, sl)
        val () = flushWire c
      in k end

  fun readEarlyData (c : conn, maxBytes : int) : Word8Vector.vector =
    TlsEngine.takeEarlyData (#engine c, maxBytes)

  fun shutdownWrite (c : conn) =
    if !(#closed c) then ()
    else
      (TlsEngine.sendCloseNotify (#engine c);
       flushWireBestEffort c;
       NetStream.shutdownWrite (#stream c) handle NetError.Error _ => ())

  fun close (c : conn) =
    if !(#closed c) then ()
    else
      (#closed c := true;
       (TlsEngine.sendCloseNotify (#engine c); flushWireBestEffort c) handle _ => ();
       NetStream.close (#stream c) handle NetError.Error _ => ())

  fun isClosed (c : conn) = !(#closed c)
  fun peerSentCloseNotify (c : conn) = TlsEngine.peerSentCloseNotify (#engine c)

  fun localAddr (c : conn) =
    case #netConn c of
      SOME nc => (SOME (NetConn.localAddr nc) handle NetError.Error _ => NONE)
    | NONE => NONE

  fun peerAddr (c : conn) =
    case #netConn c of
      SOME nc => (SOME (NetConn.peerAddr nc) handle NetError.Error _ => NONE)
    | NONE => NONE

  fun connectionInfo (c : conn) : TlsTypes.connection_info =
    let val () = ensureHandshake c
    in
      case TlsEngine.connectionInfo (#engine c) of
        SOME info => info
      | NONE => TlsError.raiseError (TlsError.ProtocolError "connectionInfo unavailable", "TLS-INFO", "handshake incomplete")
    end

  fun keyUpdate (c : conn, opts) =
    (ensureHandshake c; TlsEngine.requestKeyUpdate (#engine c, opts); flushWire c)

  fun requestPostHandshakeAuth (c : conn) =
    (ensureHandshake c; TlsEngine.requestPostHandshakeAuth (#engine c); flushWire c)

  fun exportKeyingMaterial (c : conn, spec) =
    (ensureHandshake c; TlsEngine.exportKeyingMaterial (#engine c, spec))

  fun toStream (c : conn) : NetStream.stream =
    NetStream.make {
      name = "tls(" ^ NetStream.name (#stream c) ^ ")",
      read = fn sl => read (c, sl),
      write = fn slices =>
        let
          val nonEmpty = List.filter (fn s => Word8VectorSlice.length s > 0) slices
          val total = List.foldl (fn (s, acc) => acc + Word8VectorSlice.length s) 0 nonEmpty
        in
          if total = 0 then 0
          else (writeAll (c, nonEmpty); total)
        end,
      shutdownWrite = fn () => shutdownWrite c,
      close = fn () => close c,
      setReadDeadline = fn d => setReadDeadline (c, d),
      setWriteDeadline = fn d => setWriteDeadline (c, d)
    }

  (* ---- Direct TCP Convenience ---- *)

  fun withNoDelay (settings : SockOpt.setting list) : SockOpt.setting list =
    SockOpt.set (SockOpt.noDelay, true) :: settings

  fun connect (cfg, {host, remote, deadline}) =
    let
      val tcp = Tcp.connect' {remote = remote, source = NONE, deadline = deadline, settings = withNoDelay []}
      val c = clientConn (cfg, {host = host, conn = tcp})
    in
      (handshake' (c, deadline); c)
      handle ex => (close c; raise ex)
    end

  fun connectHost' (cfg, {host, port, resolver, family, deadline, attemptDelay, settings}) =
    let
      val tcp = Tcp.connectHost' {
        host = host, port = port, resolver = resolver, family = family,
        deadline = deadline, attemptDelay = attemptDelay, settings = withNoDelay settings
      }
      val c = clientConn (cfg, {host = SOME host, conn = tcp})
    in
      (handshake' (c, deadline); c)
      handle ex => (close c; raise ex)
    end

  fun connectHost (cfg, {host, port}) =
    connectHost' (cfg, {
      host = host, port = port, resolver = NetResolver.system,
      family = NetResolver.AnyFamily, deadline = NetDeadline.never,
      attemptDelay = Tcp.defaultAttemptDelay, settings = []
    })

  fun wrapListener (cfg, inner) : listener =
    (TlsConfig.validateServer cfg; {cfg = cfg, inner = inner})

  fun listen (cfg, addr) = wrapListener (cfg, Tcp.listen addr)
  fun listen' (cfg, spec) = wrapListener (cfg, Tcp.listen' spec)
  fun listenAny (cfg, port) = wrapListener (cfg, Tcp.listenAny port)

  fun accept' ({cfg, inner} : listener, deadline : NetDeadline.t) : conn =
    let
      val tcp = NetConn.accept' (inner, deadline)
      val () = (NetConn.set (tcp, SockOpt.noDelay, true) handle NetError.Error _ => ())
      val c = serverConn (cfg, tcp)
    in
      (handshake' (c, deadline); c)
      handle ex => (close c; raise ex)
    end

  fun accept l = accept' (l, NetDeadline.never)
  fun listenerAddresses ({inner, ...} : listener) = NetConn.listenerAddresses inner
  fun closeListener ({inner, ...} : listener) = NetConn.closeListener inner
end
