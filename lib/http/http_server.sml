(* HttpServer: Concurrent NetLoop server for HTTP/1.1, HTTP/2 (h2 & h2c),
   HTTP/3 (QUIC), HTTPS (TlsLoop), and dual-stack TCP+UDP listenAll with
   automatic Alt-Svc (docs/plans/lib/http.md, M8-M9).

   Implements: HTTP_SERVER *)
structure HttpServer :> HTTP_SERVER =
struct
  type handler = HttpTypes.request -> HttpTypes.response

  type server_config = {
    tls : TlsConfig.server_config option,
    enableHttp1 : bool,
    enableHttp2 : bool,
    enableHttp3 : bool,
    advertiseAltSvc : bool,
    autoCompress : bool,
    requireQuicRetry : bool,
    limits : HttpLimits.limits,
    clock : unit -> DateTime.instant
  }

  type server = {
    tcpListener : NetConn.listener option,
    tcpTicket : NetLoop.ticket option ref,
    quicServer : Quic.server option,
    closed : bool ref
  }

  fun defaultConfig () : server_config = {
    tls = NONE,
    enableHttp1 = true,
    enableHttp2 = true,
    enableHttp3 = true,
    advertiseAltSvc = true,
    autoCompress = false,
    requireQuicRetry = false,
    limits = HttpLimits.defaults,
    clock = DateTime.now
  }

  (* Generic async byte transport abstraction unifying raw NetConn.conn and TlsLoop.conn! *)
  type async_transport = {
    read : Word8ArraySlice.slice * (int option -> unit) -> unit,
    write : Word8Vector.vector * (bool -> unit) -> unit,
    close : unit -> unit,
    remoteAddr : SockAddr.t option,
    tlsInfo : TlsTypes.connection_info option,
    scheme : string
  }

  fun wrapTcpTransport (lp : NetLoop.loop, conn : NetConn.conn) : async_transport = {
    read = fn (sl, k) =>
      ignore (NetLoop.read (lp, conn, sl, fn NetError.Done n => k (SOME n) | NetError.Failed _ => k NONE)),
    write = fn (v, k) =>
      if Word8Vector.length v = 0 then k true
      else ignore (NetLoop.write (lp, conn, [Word8VectorSlice.full v], fn NetError.Done () => k true | NetError.Failed _ => k false)),
    close = fn () => (NetConn.close conn handle _ => ()),
    remoteAddr = SOME (NetConn.peerAddr conn) handle _ => NONE,
    tlsInfo = NONE,
    scheme = "http"
  }

  fun wrapTlsTransport (lp : NetLoop.loop, tconn : TlsLoop.conn) : async_transport = {
    read = fn (sl, k) =>
      ignore (TlsLoop.read (lp, tconn, sl, fn TlsLoop.Done n => k (SOME n) | _ => k NONE)),
    write = fn (v, k) =>
      if Word8Vector.length v = 0 then k true
      else ignore (TlsLoop.write (lp, tconn, [Word8VectorSlice.full v], fn TlsLoop.Done () => k true | _ => k false)),
    close = fn () => (TlsLoop.close tconn handle _ => ()),
    remoteAddr = NONE,
    tlsInfo = SOME (TlsLoop.connectionInfo tconn),
    scheme = "https"
  }

  fun isNoBodyStatus (st : int) : bool =
    (st >= 100 andalso st < 200) orelse st = 204 orelse st = 304

  fun addVaryAcceptEncoding (h : HttpTypes.headers) : HttpTypes.headers =
    let
      val hasIt = List.exists (fn v =>
        List.exists (fn tok => Ascii.toLower (Ascii.trim tok) = "accept-encoding")
          (String.fields (fn c => c = #",") v))
        (HttpTypes.getAllHeaders (h, "vary"))
    in if hasIt then h else HttpTypes.addHeader (h, "Vary", "Accept-Encoding") end

  fun finalizeResponse (cfg : server_config, altSvcPort : int option, req : HttpTypes.request, resp0 : HttpTypes.response) : HttpTypes.response =
    let
      val h0 =
        if HttpTypes.hasHeader (#headers resp0, "date") then #headers resp0
        else HttpTypes.addHeader (#headers resp0, "Date", CalendarFormat.toHttpDate (#clock cfg ()))
      val h1 =
        case altSvcPort of
          SOME p =>
            if #advertiseAltSvc cfg andalso not (HttpTypes.hasHeader (h0, "alt-svc")) then
              HttpTypes.addHeader (h0, "Alt-Svc", HttpTypes.formatAltSvc {protocol = "h3", host = NONE, port = p, maxAgeSec = 86400})
            else h0
        | NONE => h0
      val (finalHdrs, finalBody) =
        if #autoCompress cfg andalso not (HttpTypes.hasHeader (h1, "content-encoding"))
           andalso #method req <> HttpTypes.Head andalso not (isNoBodyStatus (#status resp0)) then
          (case HttpTypes.getHeader (#headers req, "accept-encoding") of
             NONE => (h1, #body resp0)
           | SOME ae =>
               let val enc = HttpBody.negotiateEncoding ae
               in
                 case enc of
                   HttpBody.Identity => (h1, #body resp0)
                 | _ =>
                     let
                       val raw = HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits cfg)} (#body resp0)
                     in
                       if Word8Vector.length raw < 64 then (h1, HttpTypes.Bytes raw)
                       else
                         let
                           val comp = HttpBody.compressBytes (enc, raw)
                           val h2 = HttpTypes.setHeader (h1, "Content-Encoding", HttpBody.encodingToString enc)
                           val h3 = HttpTypes.setHeader (h2, "Content-Length", Int.toString (Word8Vector.length comp))
                           val h4 = addVaryAcceptEncoding h3
                         in (h4, HttpTypes.Bytes comp) end
                     end
               end)
        else (h1, #body resp0)
    in
      {
        version = #version resp0, status = #status resp0, reason = #reason resp0,
        headers = finalHdrs, body = finalBody, trailers = #trailers resp0
      }
    end

  fun safeCallHandler (cfg : server_config, altSvcPort : int option, handler : handler, req : HttpTypes.request) : HttpTypes.response =
    let
      val resp0 =
        handler req
        handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
          HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, message)
        | HttpError.Error {message, ...} =>
          HttpTypes.textResponse (HttpTypes.statusBadRequest, message)
        | _ => HttpTypes.textResponse (HttpTypes.statusInternalServerError, "Internal Server Error")
    in finalizeResponse (cfg, altSvcPort, req, resp0) end

  (* ---- HTTP/2 Connection Driver over Async Transport ---- *)

  fun serveHttp2Conn (tr : async_transport, cfg : server_config, altSvcPort : int option,
                      handler : handler, initialBytes : Word8Vector.vector) =
    let
      val h2 = Http2.newServer (#limits cfg)
      val rxBuf = Word8Array.array (16384, 0w0)
      type pending_req = {
        sid : int,
        method : HttpTypes.method,
        scheme : string,
        authority : string,
        target : string,
        headers : HttpTypes.headers,
        body : ByteBuf.t,
        trailers : HttpTypes.headers option ref
      }
      val pending = ref ([] : pending_req list)
      val closed = ref false

      fun flushOut (k : bool -> unit) =
        let val out = Http2.takeOutput h2
        in
          if Word8Vector.length out = 0 then k true
          else #write tr (out, k)
        end

      fun dispatchStream (pr : pending_req) =
        let
          val bodyVec = ByteBuf.toVector (#body pr)
          val req : HttpTypes.request = {
            version = HttpTypes.Http2,
            method = #method pr,
            scheme = #scheme pr,
            authority = #authority pr,
            target = #target pr,
            headers = #headers pr,
            body = if Word8Vector.length bodyVec = 0 then HttpTypes.Empty else HttpTypes.Bytes bodyVec,
            trailers = #trailers pr,
            remoteAddr = #remoteAddr tr,
            tlsInfo = #tlsInfo tr
          }
          val resp0 = safeCallHandler (cfg, altSvcPort, handler, req)
          val (resp, respBytes) =
            if #method req = HttpTypes.Head orelse isNoBodyStatus (#status resp0) then
              (HttpTypes.closeBody (#body resp0); (resp0, Word8Vector.fromList []))
            else
              (resp0, HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits cfg)} (#body resp0))
              handle HttpError.Error _ =>
                let val errR = HttpTypes.textResponse (HttpTypes.statusInternalServerError, "Internal Server Error")
                in (errR, Byte.stringToBytes "Internal Server Error") end
          val hasData = Word8Vector.length respBytes > 0
          val hasTr = isSome (!(#trailers resp))
        in
          Http2.sendResponseHead (h2, #sid pr, resp, {endStream = (not hasData) andalso (not hasTr)});
          if hasData then Http2.sendData (h2, #sid pr, respBytes, {endStream = not hasTr}) else ();
          (case !(#trailers resp) of SOME trs => Http2.sendTrailers (h2, #sid pr, trs) | NONE => ())
        end

      fun handleEvents evs =
        List.app (fn ev =>
          case ev of
            Http2.RequestHead {streamId, method, scheme, authority, target, headers, endStream, ...} =>
              let
                val pr : pending_req = {
                  sid = streamId, method = method, scheme = scheme, authority = authority,
                  target = target, headers = headers, body = ByteBuf.new 256, trailers = ref NONE
                }
              in
                if endStream then dispatchStream pr
                else pending := pr :: !pending
              end
          | Http2.DataChunk {streamId, data, endStream} =>
              (case List.find (fn p => #sid p = streamId) (!pending) of
                 NONE => ()
               | SOME pr =>
                   (if Word8Vector.length data > 0 then ByteBuf.pushBytes (#body pr, data) else ();
                    if endStream then
                      (pending := List.filter (fn p => #sid p <> streamId) (!pending); dispatchStream pr)
                    else ()))
          | Http2.Trailers {streamId, headers} =>
              (case List.find (fn p => #sid p = streamId) (!pending) of
                 NONE => ()
               | SOME pr =>
                   (#trailers pr := SOME headers;
                    pending := List.filter (fn p => #sid p <> streamId) (!pending);
                    dispatchStream pr))
          | Http2.StreamReset {streamId, ...} =>
              pending := List.filter (fn p => #sid p <> streamId) (!pending)
          | Http2.GoAway _ => closed := true
          | _ => ()) evs

      fun readLoop () =
        if !closed orelse Http2.isClosed h2 then #close tr ()
        else
          #read tr (Word8ArraySlice.full rxBuf, fn opt =>
            case opt of
              NONE => #close tr ()
            | SOME 0 => #close tr ()
            | SOME n =>
                let
                  val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (rxBuf, 0, SOME n))
                  val ok =
                    (handleEvents (Http2.feed (h2, Word8VectorSlice.full chunk)); true)
                    handle HttpError.Error _ => (closed := true; false)
                in
                  flushOut (fn wOk => if ok andalso wOk andalso not (!closed) then readLoop () else #close tr ())
                end)

      val () =
        if Word8Vector.length initialBytes > 0 then
          ((handleEvents (Http2.feed (h2, Word8VectorSlice.full initialBytes)))
           handle HttpError.Error _ => closed := true)
        else ()
    in
      flushOut (fn ok => if ok andalso not (!closed) then readLoop () else #close tr ())
    end

  (* ---- HTTP/1.1 (with h2c cleartext detection) Connection Driver ---- *)

  fun serveHttp1Conn (tr : async_transport, cfg : server_config, altSvcPort : int option, handler : handler) =
    let
      val parser = Http1.newRequestParser (#limits cfg)
      val rxBuf = Word8Array.array (16384, 0w0)
      val curHead = ref (NONE : Http1.request_head option)
      val curBody = ByteBuf.new 1024
      val curTrailers = ref (NONE : HttpTypes.headers option)
      val firstPacket = ref true
      val prefaceAcc = ByteBuf.new 24

      fun sendErrorAndClose (st : int, msg : string) =
        let
          val resp = HttpTypes.textResponse (st, msg)
          val h = HttpTypes.setHeader (#headers resp, "Connection", "close")
          val r2 : HttpTypes.response = {
            version = HttpTypes.Http11, status = st, reason = HttpTypes.reasonPhrase st,
            headers = h, body = #body resp, trailers = ref NONE
          }
          val wire = Word8Vector.concat [
            Http1.serializeResponseHead r2,
            HttpTypes.readBodyBytes {maxBytes = 65536} (#body r2)
          ]
        in #write tr (wire, fn _ => #close tr ()) end

      fun serializeFullResponse (req : HttpTypes.request, resp0 : HttpTypes.response, keepAlive : bool) : Word8Vector.vector =
        let
          val noBody0 = #method req = HttpTypes.Head orelse isNoBodyStatus (#status resp0)
          val (resp, bodyBytes) =
            if noBody0 then (HttpTypes.closeBody (#body resp0); (resp0, Word8Vector.fromList []))
            else
              (resp0, HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits cfg)} (#body resp0))
              handle HttpError.Error _ =>
                let val errR = HttpTypes.textResponse (HttpTypes.statusInternalServerError, "Internal Server Error")
                in (errR, Byte.stringToBytes "Internal Server Error") end
          val noBody = #method req = HttpTypes.Head orelse isNoBodyStatus (#status resp)
          val h0 =
            if keepAlive then #headers resp
            else HttpTypes.setHeader (#headers resp, "Connection", "close")
          val useChunked = (not noBody) andalso isSome (!(#trailers resp)) andalso #version resp <> HttpTypes.Http10
        in
          if useChunked then
            let
              val h1 = HttpTypes.setHeader (HttpTypes.removeHeader (h0, "content-length"), "Transfer-Encoding", "chunked")
              val rFinal : HttpTypes.response = {
                version = #version resp, status = #status resp, reason = #reason resp,
                headers = h1, body = HttpTypes.Empty, trailers = #trailers resp
              }
              val headWire = Http1.serializeResponseHead rFinal
              val chunkWire = Http1.encodeChunk bodyBytes
              val endWire = Http1.finalChunk (!(#trailers resp))
            in Word8Vector.concat [headWire, chunkWire, endWire] end
          else
            let
              val hClean = HttpTypes.removeHeader (h0, "transfer-encoding")
              val h1 =
                if noBody then hClean
                else HttpTypes.setHeader (hClean, "Content-Length", Int.toString (Word8Vector.length bodyBytes))
              val rFinal : HttpTypes.response = {
                version = #version resp, status = #status resp, reason = #reason resp,
                headers = h1, body = if Word8Vector.length bodyBytes = 0 then HttpTypes.Empty else HttpTypes.Bytes bodyBytes,
                trailers = ref NONE
              }
              val headWire = Http1.serializeResponseHead rFinal
            in if noBody then headWire else Word8Vector.concat [headWire, bodyBytes] end
        end

      fun readLoop () =
        #read tr (Word8ArraySlice.full rxBuf, fn opt =>
          case opt of
            NONE => #close tr ()
          | SOME 0 => #close tr ()
          | SOME n =>
              let
                val raw = Word8ArraySlice.vector (Word8ArraySlice.slice (rxBuf, 0, SOME n))
                (* Optional h2c cleartext prior-knowledge preface detection on first bytes *)
                val switchedToH2 =
                  if !firstPacket andalso #enableHttp2 cfg andalso #scheme tr = "http" then
                    let
                      val () = ByteBuf.pushBytes (prefaceAcc, raw)
                      val accV = ByteBuf.toVector prefaceAcc
                      val accLen = Word8Vector.length accV
                      val cmpLen = Int.min (24, accLen)
                      val prefMatch =
                        Word8VectorSlice.vector (Word8VectorSlice.slice (accV, 0, SOME cmpLen))
                        = Word8VectorSlice.vector (Word8VectorSlice.slice (Http2.clientPreface, 0, SOME cmpLen))
                    in
                      if prefMatch andalso accLen >= 24 then
                        (firstPacket := false; serveHttp2Conn (tr, cfg, altSvcPort, handler, accV); true)
                      else if prefMatch then
                        (readLoop (); true)
                      else false
                    end
                  else false
              in
                if switchedToH2 then ()
                else if not (#enableHttp1 cfg) then
                  sendErrorAndClose (HttpTypes.statusHttpVersionNotSupported, "HTTP/1.1 disabled")
                else
                  let
                    val feedBytes =
                      if !firstPacket andalso ByteBuf.length prefaceAcc > 0 then
                        let val v = ByteBuf.toVector prefaceAcc in ByteBuf.clear prefaceAcc; firstPacket := false; v end
                      else (firstPacket := false; raw)
                    val outRev = ref ([] : Word8Vector.vector list)
                    val keepOpen = ref true
                    val errStatus = ref (NONE : (int * string) option)
                    val () =
                      (let val evs = Http1.feedRequest (parser, Word8VectorSlice.full feedBytes)
                       in
                         List.app (fn ev =>
                           if not (!keepOpen) then ()
                           else
                             case ev of
                               Http1.Head h =>
                                 (curHead := SOME h; ByteBuf.clear curBody; curTrailers := NONE)
                             | Http1.BodyChunk c => ByteBuf.pushBytes (curBody, c)
                             | Http1.Trailers trs => curTrailers := SOME trs
                             | Http1.MessageDone =>
                                 (case !curHead of
                                    NONE => ()
                                  | SOME h =>
                                      let
                                        val bVec = ByteBuf.toVector curBody
                                        val auth = Option.getOpt (HttpTypes.getHeader (#headers h, "host"), "")
                                        val req : HttpTypes.request = {
                                          version = #version h,
                                          method = #method h,
                                          scheme = #scheme tr,
                                          authority = auth,
                                          target = #target h,
                                          headers = #headers h,
                                          body = if Word8Vector.length bVec = 0 then HttpTypes.Empty else HttpTypes.Bytes bVec,
                                          trailers = ref (!curTrailers),
                                          remoteAddr = #remoteAddr tr,
                                          tlsInfo = #tlsInfo tr
                                        }
                                        val resp = safeCallHandler (cfg, altSvcPort, handler, req)
                                        val ka = #keepAlive h
                                        val wire = serializeFullResponse (req, resp, ka)
                                      in
                                        outRev := wire :: !outRev;
                                        curHead := NONE;
                                        ByteBuf.clear curBody;
                                        if not ka then keepOpen := false else ()
                                      end)) evs
                       end
                       handle HttpError.Error {kind = HttpError.LimitExceeded, code, message} =>
                         let val st =
                               if code = "HTTP1-BODY-LIMIT" then HttpTypes.statusPayloadTooLarge
                               else if code = "HTTP1-LINE-LIMIT" then HttpTypes.statusUriTooLong
                               else HttpTypes.statusRequestHeaderFieldsTooLarge
                         in errStatus := SOME (st, message) end
                       | HttpError.Error {message, ...} =>
                         errStatus := SOME (HttpTypes.statusBadRequest, message))
                  in
                    case !errStatus of
                      SOME (st, msg) => sendErrorAndClose (st, msg)
                    | NONE =>
                        let val toSend = Word8Vector.concat (List.rev (!outRev))
                        in
                          if Word8Vector.length toSend > 0 then
                            #write tr (toSend, fn ok => if ok andalso !keepOpen then readLoop () else #close tr ())
                          else readLoop ()
                        end
                  end
              end)
    in readLoop () end

  (* ---- Public Listeners ---- *)

  fun listenHttp (lp : NetLoop.loop, {addr, config, handler}) : server =
    let
      val listener = Tcp.listen addr
      val closed = ref false
      val ticket = NetLoop.acceptEach (lp, listener, fn outcome =>
        case outcome of
          NetError.Done conn =>
            if !closed then (NetConn.close conn handle _ => ())
            else
              let
                val () = NetConn.set (conn, SockOpt.noDelay, true) handle _ => ()
                val tr = wrapTcpTransport (lp, conn)
              in serveHttp1Conn (tr, config, NONE, handler) end
        | NetError.Failed _ => ())
    in
      {tcpListener = SOME listener, tcpTicket = ref (SOME ticket), quicServer = NONE, closed = closed}
    end

  fun requireTlsCfg (config : server_config, alpn : string list) : TlsConfig.server_config =
    case #tls config of
      NONE => HttpError.fail (HttpError.Unsupported, "HTTP-NO-TLS", "TLS server_config is required for HTTPS / HTTP/3")
    | SOME tc => TlsConfig.withServerAlpn alpn tc

  fun listenHttpsWithAltSvc (lp : NetLoop.loop, {addr, config, handler}, altPort : int option) : server =
    let
      val alpn =
        (if #enableHttp2 config then ["h2"] else [])
        @ (if #enableHttp1 config then ["http/1.1"] else [])
      val tlsCfg = requireTlsCfg (config, alpn)
      val listener = Tcp.listen addr
      val closed = ref false
      val ticket = TlsLoop.acceptEach (lp, tlsCfg, listener, {
        handshakeTimeout = Time.fromSeconds (IntInf.fromInt 10)
      }, fn outcome =>
        case outcome of
          TlsLoop.Done tconn =>
            if !closed then (TlsLoop.close tconn handle _ => ())
            else
              let
                val info = TlsLoop.connectionInfo tconn
                val tr = wrapTlsTransport (lp, tconn)
              in
                if #alpnProtocol info = SOME "h2" then
                  serveHttp2Conn (tr, config, altPort, handler, Word8Vector.fromList [])
                else
                  serveHttp1Conn (tr, config, altPort, handler)
              end
        | _ => ())
    in
      {tcpListener = SOME listener, tcpTicket = ref (SOME ticket), quicServer = NONE, closed = closed}
    end

  fun listenHttps (lp, spec) = listenHttpsWithAltSvc (lp, spec, NONE)

  fun startQuicHttp3 (lp : NetLoop.loop, {addr, config, handler}) : Quic.server =
    let
      val tlsCfg = requireTlsCfg (config, ["h3"])
    in
      Quic.listen (lp, {
        addr = addr,
        tls = tlsCfg,
        versions = [TlsQuic.quicVersion1, TlsQuic.quicVersion2],
        transportParams = QuicTypes.defaultTransportParams,
        requireRetry = #requireQuicRetry config,
        onConn = fn lc =>
          let
            val h3 = Http3.newServer (Quic.loopConn lc, #limits config)
            type h3_req = {
              sid : QuicTypes.stream_id,
              method : HttpTypes.method,
              scheme : string,
              authority : string,
              target : string,
              headers : HttpTypes.headers,
              body : ByteBuf.t,
              trailers : HttpTypes.headers option ref
            }
            val pending = ref ([] : h3_req list)
            fun dispatchH3 (c, pr : h3_req) =
              let
                val bVec = ByteBuf.toVector (#body pr)
                val req : HttpTypes.request = {
                  version = HttpTypes.Http3,
                  method = #method pr,
                  scheme = #scheme pr,
                  authority = #authority pr,
                  target = #target pr,
                  headers = #headers pr,
                  body = if Word8Vector.length bVec = 0 then HttpTypes.Empty else HttpTypes.Bytes bVec,
                  trailers = #trailers pr,
                  remoteAddr = SOME (Quic.loopPeer c),
                  tlsInfo = QuicConn.connectionInfo (Quic.loopConn c)
                }
                val resp0 = safeCallHandler (config, NONE, handler, req)
                val (resp, rBytes) =
                  if #method req = HttpTypes.Head orelse isNoBodyStatus (#status resp0) then
                    (HttpTypes.closeBody (#body resp0); (resp0, Word8Vector.fromList []))
                  else
                    (resp0, HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits config)} (#body resp0))
                    handle HttpError.Error _ =>
                      let val errR = HttpTypes.textResponse (HttpTypes.statusInternalServerError, "Internal Server Error")
                      in (errR, Byte.stringToBytes "Internal Server Error") end
                val hasData = Word8Vector.length rBytes > 0
                val hasTr = isSome (!(#trailers resp))
              in
                Http3.sendResponseHead (h3, #sid pr, resp, {endStream = (not hasData) andalso (not hasTr)});
                if hasData then Http3.sendData (h3, #sid pr, rBytes, {endStream = not hasTr}) else ();
                (case !(#trailers resp) of SOME trs => Http3.sendTrailers (h3, #sid pr, trs) | NONE => ());
                Quic.loopFlush c
              end
          in
            fn (c, qev) =>
              let val evs = (Http3.onQuicEvent (h3, qev) handle HttpError.Error _ => [])
              in
                List.app (fn ev =>
                  case ev of
                    Http3.RequestHead {streamId, method, scheme, authority, target, headers, endStream} =>
                      let
                        val pr : h3_req = {
                          sid = streamId, method = method, scheme = scheme,
                          authority = authority, target = target, headers = headers,
                          body = ByteBuf.new 256, trailers = ref NONE
                        }
                      in
                        if endStream then dispatchH3 (c, pr)
                        else pending := pr :: !pending
                      end
                  | Http3.DataChunk {streamId, data, endStream} =>
                      (case List.find (fn p => #sid p = streamId) (!pending) of
                         NONE => ()
                       | SOME pr =>
                           (if Word8Vector.length data > 0 then ByteBuf.pushBytes (#body pr, data) else ();
                            if endStream then
                              (pending := List.filter (fn p => #sid p <> streamId) (!pending); dispatchH3 (c, pr))
                            else ()))
                  | Http3.Trailers {streamId, headers} =>
                      (case List.find (fn p => #sid p = streamId) (!pending) of
                         NONE => ()
                       | SOME pr =>
                           (#trailers pr := SOME headers;
                            pending := List.filter (fn p => #sid p <> streamId) (!pending);
                            dispatchH3 (c, pr)))
                  | Http3.StreamReset {streamId, ...} =>
                      pending := List.filter (fn p => #sid p <> streamId) (!pending)
                  | _ => ()) evs;
                Quic.loopFlush c
              end
          end
      })
    end

  fun listenHttp3 (lp, spec) : server =
    let val qSrv = startQuicHttp3 (lp, spec)
    in {tcpListener = NONE, tcpTicket = ref NONE, quicServer = SOME qSrv, closed = ref false} end

  fun listenAll (lp : NetLoop.loop, {addr, config, handler}) : server =
    let
      (* Bind TCP first (so port 0 gets an ephemeral port), then bind UDP on the exact same port! *)
      val qSrvRef = ref (NONE : Quic.server option)
      val alpn =
        (if #enableHttp2 config then ["h2"] else [])
        @ (if #enableHttp1 config then ["http/1.1"] else [])
      val tlsCfg = requireTlsCfg (config, alpn)
      val listener = Tcp.listen addr
      val boundTcpAddr = hd (NetConn.listenerAddresses listener)
      val boundPort = Option.getOpt (SockAddr.port boundTcpAddr, 443)
      val udpBindAddr = SockAddr.withPort (boundTcpAddr, boundPort)
      val qSrv =
        if #enableHttp3 config then
          SOME (startQuicHttp3 (lp, {addr = udpBindAddr, config = config, handler = handler}))
        else NONE
      val () = qSrvRef := qSrv
      val altPort = if isSome qSrv then SOME boundPort else NONE
      val closed = ref false
      val ticket = TlsLoop.acceptEach (lp, tlsCfg, listener, {
        handshakeTimeout = Time.fromSeconds (IntInf.fromInt 10)
      }, fn outcome =>
        case outcome of
          TlsLoop.Done tconn =>
            if !closed then (TlsLoop.close tconn handle _ => ())
            else
              let
                val info = TlsLoop.connectionInfo tconn
                val tr = wrapTlsTransport (lp, tconn)
              in
                if #alpnProtocol info = SOME "h2" then
                  serveHttp2Conn (tr, config, altPort, handler, Word8Vector.fromList [])
                else
                  serveHttp1Conn (tr, config, altPort, handler)
              end
        | _ => ())
    in
      {tcpListener = SOME listener, tcpTicket = ref (SOME ticket), quicServer = qSrv, closed = closed}
    end

  fun tcpAddr (srv : server) =
    case #tcpListener srv of
      NONE => NONE
    | SOME l => (case NetConn.listenerAddresses l of a :: _ => SOME a | [] => NONE)
  fun udpAddr (srv : server) = Option.map Quic.serverAddr (#quicServer srv)

  fun shutdown (srv : server) =
    if !(#closed srv) then ()
    else
      (#closed srv := true;
       (case !(#tcpTicket srv) of SOME t => (NetLoop.cancel t; #tcpTicket srv := NONE) | NONE => ());
       (case #tcpListener srv of SOME l => (NetConn.closeListener l handle _ => ()) | NONE => ());
       (case #quicServer srv of SOME q => Quic.closeServer q | NONE => ()))
end
