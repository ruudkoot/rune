(* TlsLoop: Non-blocking concurrent TLS 1.3 and TLS 1.2 driver over NetLoop and
   TlsEngine, 100% deterministic under SimNet (docs/plans/lib/tls.md, M9).

   Implements: TLS_LOOP *)
structure TlsLoop :> TLS_LOOP =
struct
  datatype 'a outcome =
      Done of 'a
    | NetFailed of NetError.error
    | TlsFailed of TlsError.error

  type read_waiter = {
    slice : Word8ArraySlice.slice,
    cb : int outcome -> unit,
    alive : bool ref
  }

  type write_waiter = {
    cb : unit outcome -> unit,
    alive : bool ref
  }

  type conn = {
    loop : NetLoop.loop,
    tcp : NetConn.conn,
    engine : TlsEngine.engine,
    requireCloseNotify : bool,
    readBuf : Word8Array.array,
    wireReadTicket : NetLoop.ticket option ref,
    wireWriteTicket : NetLoop.ticket option ref,
    readWaiters : read_waiter Queue.t ref,
    writeWaiters : write_waiter Queue.t ref,
    peerEof : bool ref,
    closed : bool ref,
    fatalTls : TlsError.error option ref
  }

  fun cancelOpt r =
    case !r of
      SOME t => (r := NONE; NetLoop.cancel t)
    | NONE => ()

  fun completeRead (w : read_waiter, res) =
    if !(#alive w) then (#alive w := false; #cb w res) else ()

  fun completeWrite (w : write_waiter, res) =
    if !(#alive w) then (#alive w := false; #cb w res) else ()

  fun failAll (c : conn, failR : int outcome, failW : unit outcome) =
    let
      val rs = Queue.toList (!(#readWaiters c))
      val ws = Queue.toList (!(#writeWaiters c))
      val () = (#readWaiters c := Queue.empty; #writeWaiters c := Queue.empty)
      val () = cancelOpt (#wireReadTicket c)
      val () = cancelOpt (#wireWriteTicket c)
      val () = List.app (fn w => completeRead (w, failR)) rs
      val () = List.app (fn w => completeWrite (w, failW)) ws
    in () end

  fun pumpWrite (c : conn) =
    if isSome (!(#wireWriteTicket c)) orelse !(#closed c) then ()
    else if not (TlsEngine.hasWireOut (#engine c)) then
      let
        val ws = Queue.toList (!(#writeWaiters c))
        val () = #writeWaiters c := Queue.empty
      in List.app (fn w => completeWrite (w, Done ())) ws end
    else
      let
        val bytes = TlsEngine.takeWire (#engine c)
        val batchWaiters = Queue.toList (!(#writeWaiters c))
        val () = #writeWaiters c := Queue.empty
        val t = NetLoop.write (#loop c, #tcp c, [Word8VectorSlice.full bytes], fn out =>
          (#wireWriteTicket c := NONE;
           case out of
             NetError.Done () =>
               (List.app (fn w => completeWrite (w, Done ())) batchWaiters;
                if TlsEngine.hasWireOut (#engine c) then pumpWrite c else ())
           | NetError.Failed err =>
               (List.app (fn w => completeWrite (w, NetFailed err)) batchWaiters;
                let val more = Queue.toList (!(#writeWaiters c))
                in #writeWaiters c := Queue.empty; List.app (fn w => completeWrite (w, NetFailed err)) more end)))
      in #wireWriteTicket c := SOME t end

  fun deliverReaders (c : conn) =
    let
      fun lp () =
        case Queue.dequeue (!(#readWaiters c)) of
          NONE => ()
        | SOME (w, rest) =>
            if not (!(#alive w)) then (#readWaiters c := rest; lp ())
            else if TlsEngine.availableApp (#engine c) > 0 then
              let
                val () = #readWaiters c := rest
                val want = Word8ArraySlice.length (#slice w)
                val got = TlsEngine.takeApp (#engine c, want)
                val k = Word8Vector.length got
                val (arr, baseOff, _) = Word8ArraySlice.base (#slice w)
                val () = Word8ArraySlice.copyVec {src = Word8VectorSlice.full got, dst = arr, di = baseOff}
              in completeRead (w, Done k); lp () end
            else if TlsEngine.peerSentCloseNotify (#engine c) orelse !(#peerEof c) then
              let
                val () = #readWaiters c := rest
                val res =
                  if TlsEngine.peerSentCloseNotify (#engine c) then Done 0
                  else if #requireCloseNotify c orelse TlsEngine.hasPartialData (#engine c) then
                    TlsFailed {kind = TlsError.UnexpectedEof, code = "TLS-EOF", message = "transport EOF without TLS close_notify"}
                  else Done 0
              in completeRead (w, res); lp () end
            else ()
    in lp () end

  fun pumpRead (c : conn) =
    if isSome (!(#wireReadTicket c)) orelse !(#closed c) orelse isSome (!(#fatalTls c)) then ()
    else if Queue.isEmpty (!(#readWaiters c)) then ()
    else if TlsEngine.availableApp (#engine c) > 0 orelse TlsEngine.peerSentCloseNotify (#engine c) orelse !(#peerEof c) then
      deliverReaders c
    else
      let
        val t = NetLoop.read (#loop c, #tcp c, Word8ArraySlice.full (#readBuf c), fn out =>
          (#wireReadTicket c := NONE;
           case out of
             NetError.Failed err =>
               let val rs = Queue.toList (!(#readWaiters c))
               in #readWaiters c := Queue.empty; List.app (fn w => completeRead (w, NetFailed err)) rs end
           | NetError.Done 0 =>
               (#peerEof c := true; deliverReaders c)
           | NetError.Done n =>
               let
                 val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (#readBuf c, 0, SOME n))
               in
                 (TlsEngine.feedWire (#engine c, Word8VectorSlice.full chunk);
                  pumpWrite c;
                  deliverReaders c;
                  pumpRead c)
                 handle TlsError.Error err =>
                   (#fatalTls c := SOME err;
                    let
                      val rs = Queue.toList (!(#readWaiters c))
                      val ws = Queue.toList (!(#writeWaiters c))
                      val () = (#readWaiters c := Queue.empty; #writeWaiters c := Queue.empty)
                      val () = cancelOpt (#wireReadTicket c)
                      val () = pumpWrite c
                      val () = List.app (fn w => completeRead (w, TlsFailed err)) rs
                      val () = List.app (fn w => completeWrite (w, TlsFailed err)) ws
                    in () end)
               end))
      in #wireReadTicket c := SOME t end

  (* ---- Non-Blocking Handshake Driver ---- *)

  fun driveAsyncHandshake (
        loop : NetLoop.loop,
        tcp : NetConn.conn,
        engine : TlsEngine.engine,
        reqCn : bool,
        deadline : NetDeadline.t,
        cb : conn outcome -> unit
      ) : NetLoop.ticket =
    let
      val done = ref false
      val readBuf = Word8Array.array (16645, 0w0)
      val activeTicket = ref (NONE : NetLoop.ticket option)
      val timerTicket = ref (NONE : NetLoop.ticket option)

      fun cleanup () = (cancelOpt activeTicket; cancelOpt timerTicket)

      fun finish res =
        if !done then ()
        else
          (done := true;
           cleanup ();
           (case res of Done _ => () | _ => (NetConn.close tcp handle NetError.Error _ => ()));
           NetLoop.defer (loop, fn () => cb res))

      val () =
        case NetDeadline.remaining deadline of
          NONE => ()
        | SOME dur =>
            if dur = Time.zeroTime then
              finish (NetFailed {kind = NetError.TimedOut, operation = "tls handshake", address = NONE, transferred = 0})
            else
              timerTicket := SOME (NetLoop.after (loop, dur, fn () =>
                finish (NetFailed {kind = NetError.TimedOut, operation = "tls handshake", address = NONE, transferred = 0})))

      fun flushAlertAndFail err =
        if !done then ()
        else if TlsEngine.hasWireOut engine then
          let val alertBytes = TlsEngine.takeWire engine
          in
            activeTicket := SOME (NetLoop.write (loop, tcp, [Word8VectorSlice.full alertBytes], fn _ =>
              (activeTicket := NONE; finish (TlsFailed err))))
          end
        else finish (TlsFailed err)

      fun step () =
        if !done then ()
        else if TlsEngine.hasWireOut engine then
          let val out = TlsEngine.takeWire engine
          in
            activeTicket := SOME (NetLoop.write (loop, tcp, [Word8VectorSlice.full out], fn res =>
              (activeTicket := NONE;
               case res of
                 NetError.Done () => step ()
               | NetError.Failed err => finish (NetFailed err))))
          end
        else if TlsEngine.isEstablished engine then
          let
            val c : conn = {
              loop = loop, tcp = tcp, engine = engine, requireCloseNotify = reqCn,
              readBuf = readBuf, wireReadTicket = ref NONE, wireWriteTicket = ref NONE,
              readWaiters = ref Queue.empty, writeWaiters = ref Queue.empty, peerEof = ref false,
              closed = ref false, fatalTls = ref NONE
            }
          in finish (Done c) end
        else if TlsEngine.peerSentCloseNotify engine then
          finish (TlsFailed {kind = TlsError.UnexpectedEof, code = "TLS-HS-EOF", message = "peer sent close_notify during handshake"})
        else
          activeTicket := SOME (NetLoop.read (loop, tcp, Word8ArraySlice.full readBuf, fn res =>
            (activeTicket := NONE;
             case res of
               NetError.Failed err => finish (NetFailed err)
             | NetError.Done 0 =>
                 finish (TlsFailed {kind = TlsError.UnexpectedEof, code = "TLS-HS-EOF", message = "transport EOF during TLS handshake"})
             | NetError.Done n =>
                 let val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (readBuf, 0, SOME n))
                 in
                   (TlsEngine.feedWire (engine, Word8VectorSlice.full chunk); step ())
                   handle TlsError.Error err => flushAlertAndFail err
                 end)))

      val () = if not (!done) then NetLoop.defer (loop, step) else ()
    in
      NetLoop.ticket (fn () =>
        finish (NetFailed {kind = NetError.Cancelled, operation = "tls handshake", address = NONE, transferred = 0}))
    end

  fun upgradeClient (loop, cfg, {host, conn, deadline}, cb) =
    let
      val engine = TlsEngine.newClient (cfg, {host = host})
      val reqCn = #requireCloseNotify (TlsConfig.inspectClient cfg)
    in driveAsyncHandshake (loop, conn, engine, reqCn, deadline, cb) end

  fun upgradeServer (loop, cfg, {conn, deadline}, cb) =
    let
      val engine = TlsEngine.newServer cfg
      val reqCn = #requireCloseNotify (TlsConfig.inspectServer cfg)
    in driveAsyncHandshake (loop, conn, engine, reqCn, deadline, cb) end

  fun accept (loop, cfg, listener, {handshakeDeadline}, cb) =
    let
      val () = TlsConfig.validateServer cfg
      val done = ref false
      val innerTicket = ref (NONE : NetLoop.ticket option)
      val t = NetLoop.accept (loop, listener, fn out =>
        if !done then ()
        else
          case out of
            NetError.Failed err => (done := true; cb (NetFailed err))
          | NetError.Done tcp =>
              (NetConn.set (tcp, SockOpt.noDelay, true) handle NetError.Error _ => ();
               innerTicket := SOME (upgradeServer (loop, cfg, {conn = tcp, deadline = handshakeDeadline}, fn res =>
                 (done := true; cb res)))))
      val () = innerTicket := SOME t
    in
      NetLoop.ticket (fn () =>
        if !done then ()
        else (done := true; cancelOpt innerTicket;
              NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls accept", address = NONE, transferred = 0}))))
    end

  fun acceptEach (loop, cfg, listener, {handshakeTimeout}, cb) =
    let
      val () = TlsConfig.validateServer cfg
      val cancelled = ref false
      val nextId = ref 0
      val inflight = ref (IntMap.empty : NetLoop.ticket IntMap.map)
      val acceptTicket = NetLoop.acceptEach (loop, listener, fn out =>
        if !cancelled then ()
        else
          case out of
            NetError.Failed err => cb (NetFailed err)
          | NetError.Done tcp =>
              let
                val id = !nextId
                val () = nextId := id + 1
                val finished = ref false
                val () = (NetConn.set (tcp, SockOpt.noDelay, true) handle NetError.Error _ => ())
                val dl = if handshakeTimeout = Time.zeroTime then NetDeadline.never else NetDeadline.after handshakeTimeout
                val ht = upgradeServer (loop, cfg, {conn = tcp, deadline = dl}, fn res =>
                  (finished := true;
                   inflight := IntMap.remove (!inflight, id);
                   if !cancelled then
                     (case res of Done c => (NetConn.close (#tcp c) handle _ => ()) | _ => ())
                   else cb res))
              in if not (!finished) then inflight := IntMap.insert (!inflight, id, ht) else () end)
    in
      NetLoop.ticket (fn () =>
        if !cancelled then ()
        else (cancelled := true; NetLoop.cancel acceptTicket;
              List.app NetLoop.cancel (IntMap.values (!inflight)); inflight := IntMap.empty))
    end

  fun connect (loop, cfg, {host, remote, deadline, settings}, cb) =
    let
      val () = TlsConfig.validateClient cfg
      val done = ref false
      val innerTicket = ref (NONE : NetLoop.ticket option)
      val settings' = SockOpt.set (SockOpt.noDelay, true) :: settings
      val t = NetLoop.connect (loop, {remote = remote, deadline = deadline, settings = settings'}, fn out =>
        if !done then ()
        else
          case out of
            NetError.Failed err => (done := true; cb (NetFailed err))
          | NetError.Done tcp =>
              innerTicket := SOME (upgradeClient (loop, cfg, {host = host, conn = tcp, deadline = deadline}, fn res =>
                (done := true; cb res))))
      val () = innerTicket := SOME t
    in
      NetLoop.ticket (fn () =>
        if !done then ()
        else (done := true; cancelOpt innerTicket;
              NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls connect", address = NONE, transferred = 0}))))
    end

  fun connectHost (loop, cfg, {host, port, resolver, deadline}, cb) =
    let
      val () = TlsConfig.validateClient cfg
      val done = ref false
      val innerTicket = ref (NONE : NetLoop.ticket option)
      val t = NetLoop.connectHost (loop, {host = host, port = port, resolver = resolver, deadline = deadline}, fn out =>
        if !done then ()
        else
          case out of
            NetError.Failed err => (done := true; cb (NetFailed err))
          | NetError.Done tcp =>
              (NetConn.set (tcp, SockOpt.noDelay, true) handle NetError.Error _ => ();
               innerTicket := SOME (upgradeClient (loop, cfg, {host = SOME host, conn = tcp, deadline = deadline}, fn res =>
                 (done := true; cb res)))))
      val () = innerTicket := SOME t
    in
      NetLoop.ticket (fn () =>
        if !done then ()
        else (done := true; cancelOpt innerTicket;
              NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls connectHost", address = NONE, transferred = 0}))))
    end

  fun read (loop, c : conn, sl : Word8ArraySlice.slice, cb : int outcome -> unit) : NetLoop.ticket =
    if !(#closed c) then
      (NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Closed, operation = "tls read", address = NONE, transferred = 0}));
       NetLoop.ticket (fn () => ()))
    else
      case !(#fatalTls c) of
        SOME err => (NetLoop.defer (loop, fn () => cb (TlsFailed err)); NetLoop.ticket (fn () => ()))
      | NONE =>
          if Word8ArraySlice.length sl = 0 then
            (NetLoop.defer (loop, fn () => cb (Done 0)); NetLoop.ticket (fn () => ()))
          else
            let
              val alive = ref true
              val w : read_waiter = {slice = sl, cb = cb, alive = alive}
              val () = #readWaiters c := Queue.enqueue (!(#readWaiters c), w)
              val () = NetLoop.defer (loop, fn () => (deliverReaders c; pumpRead c))
            in
              NetLoop.ticket (fn () =>
                if !alive then
                  (alive := false;
                   NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls read", address = NONE, transferred = 0})))
                else ())
            end

  fun write (loop, c : conn, slices : Word8VectorSlice.slice list, cb : unit outcome -> unit) : NetLoop.ticket =
    if !(#closed c) then
      (NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Closed, operation = "tls write", address = NONE, transferred = 0}));
       NetLoop.ticket (fn () => ()))
    else
      case !(#fatalTls c) of
        SOME err => (NetLoop.defer (loop, fn () => cb (TlsFailed err)); NetLoop.ticket (fn () => ()))
      | NONE =>
          let
            val alive = ref true
            val w : write_waiter = {cb = cb, alive = alive}
            val ok =
              (List.app (fn sl => if Word8VectorSlice.length sl > 0 then ignore (TlsEngine.writeApp (#engine c, sl)) else ()) slices; true)
              handle TlsError.Error err =>
                ((case #kind err of TlsError.Closed => () | _ => #fatalTls c := SOME err);
                 NetLoop.defer (loop, fn () => cb (TlsFailed err));
                 false)
          in
            if not ok then NetLoop.ticket (fn () => ())
            else
              (#writeWaiters c := Queue.enqueue (!(#writeWaiters c), w);
               NetLoop.defer (loop, fn () => pumpWrite c);
               NetLoop.ticket (fn () =>
                 if !alive then
                   (alive := false;
                    NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls write", address = NONE, transferred = 0})))
                 else ()))
          end

  fun shutdownWrite (loop, c : conn, cb : unit outcome -> unit) : NetLoop.ticket =
    if !(#closed c) then
      (NetLoop.defer (loop, fn () => cb (Done ())); NetLoop.ticket (fn () => ()))
    else
      let
        val alive = ref true
        val () = TlsEngine.sendCloseNotify (#engine c)
        val w : write_waiter = {
          alive = alive,
          cb = fn res => (NetConn.shutdownWrite (#tcp c) handle NetError.Error _ => (); cb res)
        }
        val () = #writeWaiters c := Queue.enqueue (!(#writeWaiters c), w)
        val () = NetLoop.defer (loop, fn () => pumpWrite c)
      in
        NetLoop.ticket (fn () =>
          if !alive then
            (alive := false;
             NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls shutdownWrite", address = NONE, transferred = 0})))
          else ())
      end

  fun close (c : conn) =
    if !(#closed c) then ()
    else
      (#closed c := true;
       failAll (c,
         NetFailed {kind = NetError.Closed, operation = "tls read", address = NONE, transferred = 0},
         NetFailed {kind = NetError.Closed, operation = "tls write", address = NONE, transferred = 0});
       NetConn.close (#tcp c) handle NetError.Error _ => ())

  fun abort (c : conn) =
    if !(#closed c) then ()
    else
      (#closed c := true;
       failAll (c,
         NetFailed {kind = NetError.Closed, operation = "tls read", address = NONE, transferred = 0},
         NetFailed {kind = NetError.Closed, operation = "tls write", address = NONE, transferred = 0});
       NetConn.abort (#tcp c) handle NetError.Error _ => ())

  fun isClosed (c : conn) = !(#closed c)
  fun peerSentCloseNotify (c : conn) = TlsEngine.peerSentCloseNotify (#engine c)

  fun setReadDeadline (c : conn, d) = NetConn.setReadDeadline (#tcp c, d)
  fun setWriteDeadline (c : conn, d) = NetConn.setWriteDeadline (#tcp c, d)
  fun setDeadline (c : conn, d) = NetConn.setDeadline (#tcp c, d)
  fun localAddr (c : conn) = NetConn.localAddr (#tcp c)
  fun peerAddr (c : conn) = NetConn.peerAddr (#tcp c)

  fun connectionInfo (c : conn) =
    case TlsEngine.connectionInfo (#engine c) of
      SOME info => info
    | NONE => TlsError.raiseError (TlsError.ProtocolError "connectionInfo unavailable", "TLS-INFO", "handshake incomplete")

  fun keyUpdate (loop, c : conn, opts, cb) =
    if !(#closed c) then
      (NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Closed, operation = "tls keyUpdate", address = NONE, transferred = 0}));
       NetLoop.ticket (fn () => ()))
    else
      let
        val alive = ref true
        val ok =
          (TlsEngine.requestKeyUpdate (#engine c, opts); true)
          handle TlsError.Error err => (NetLoop.defer (loop, fn () => cb (TlsFailed err)); false)
      in
        if not ok then NetLoop.ticket (fn () => ())
        else
          let val w : write_waiter = {cb = cb, alive = alive}
          in
            #writeWaiters c := Queue.enqueue (!(#writeWaiters c), w);
            NetLoop.defer (loop, fn () => pumpWrite c);
            NetLoop.ticket (fn () =>
              if !alive then
                (alive := false;
                 NetLoop.defer (loop, fn () => cb (NetFailed {kind = NetError.Cancelled, operation = "tls keyUpdate", address = NONE, transferred = 0})))
              else ())
          end
      end

  fun exportKeyingMaterial (c : conn, spec) = TlsEngine.exportKeyingMaterial (#engine c, spec)
end
