(* HttpClient: Unified HTTP/1.1, HTTP/2 (h2/h2c), HTTP/3 (QUIC), and HTTPS
   client with Alt-Svc, safe cross-origin redirects, cookie jar, proxy/CONNECT
   tunnels, automatic decompression, and lib/pki revocation fetchers
   (docs/plans/lib/http.md, M8).

   Implements: HTTP_CLIENT *)
structure HttpClient :> HTTP_CLIENT =
struct
  datatype protocol_policy =
      Auto
    | Http1Only
    | Http2Only
    | Http3Only
    | PreferHttp3

  datatype proxy_config =
      NoProxy
    | HttpProxy of {host : string, port : int, auth : string option}

  type client_config = {
    tls : TlsConfig.client_config option,
    quicVersion : Word32.word,
    resolver : NetResolver.resolver,
    protocolPolicy : protocol_policy,
    enableAltSvc : bool,
    cookieJar : HttpCookie.jar option,
    proxy : proxy_config,
    followRedirects : bool,
    maxRedirects : int,
    autoDecompress : bool,
    defaultHeaders : HttpTypes.headers,
    connectTimeout : Time.time,
    requestTimeout : Time.time,
    limits : HttpLimits.limits,
    clock : unit -> DateTime.instant
  }

  type alt_entry = {origin : string, host : string option, port : int, expiresAt : Time.time}

  structure OriginKey =
  struct
    type hash_key = string
    val hash = Hash.string
    fun same (a : string, b : string) = a = b
  end

  structure AltSvcLru = LruCacheFn (OriginKey)

  type client = {
    cfg : client_config,
    altSvcCache : alt_entry AltSvcLru.cache
  }

  val toLower = Ascii.toLower
  fun isOws (c : char) : bool = c = #" " orelse c = #"\t"
  val trimOws = Ascii.trimWith isOws
  val maxAltSvcEntries = 256
  val maxAltSvcAgeSec = 604800
  val maxInterimResponses = 16
  val maxDecompressLayers = 4

  fun hasCrlfOrNul s =
    CharVector.exists (fn c => c = #"\r" orelse c = #"\n" orelse c = #"\000") s

  fun hasSpaceOrCtl s =
    s = "" orelse CharVector.exists (fn c => Char.ord c <= 0x20 orelse Char.ord c = 0x7F) s

  fun defaultConfig () : client_config = {
    tls = NONE,
    quicVersion = TlsQuic.quicVersion1,
    resolver = NetResolver.system,
    protocolPolicy = Auto,
    enableAltSvc = true,
    cookieJar = NONE,
    proxy = NoProxy,
    followRedirects = true,
    maxRedirects = #maxRedirects HttpLimits.defaults,
    autoDecompress = true,
    defaultHeaders = HttpTypes.headersFromList [("User-Agent", "rune-http/1.0")],
    connectTimeout = Time.fromSeconds (IntInf.fromInt 10),
    requestTimeout = Time.fromSeconds (IntInf.fromInt 30),
    limits = HttpLimits.defaults,
    clock = DateTime.now
  }

  fun new cfg : client = {cfg = cfg, altSvcCache = AltSvcLru.new {maxEntries = maxAltSvcEntries, maxWeight = NONE}}
  fun close (cli : client) = AltSvcLru.clear (#altSvcCache cli)

  fun splitHostPort (scheme : string, authority : string) : string * int =
    let
      val defPort = if scheme = "https" orelse scheme = "wss" then 443 else 80
    in
      case HostPort.fromString authority of
        SOME hp =>
          let
            val {host, port} = HostPort.withDefaultPort (hp, defPort)
            val hStr =
              case host of
                HostPort.Name s => s
              | HostPort.Addr (ip, NONE) => IpAddr.toString ip
              | HostPort.Addr (ip, SOME z) => IpAddr.toString ip ^ "%" ^ z
          in (hStr, port) end
      | NONE => (authority, defPort)
    end

  fun originKey (scheme : string, authority : string) : string =
    let val (h, p) = splitHostPort (scheme, authority)
    in toLower scheme ^ "://" ^ toLower h ^ ":" ^ Int.toString p end

  fun fullUrlOf (req : HttpTypes.request) : string =
    #scheme req ^ "://" ^ #authority req ^ #target req

  fun getTlsConfig (cfg : client_config, alpn : string list) : TlsConfig.client_config =
    let
      val base =
        case #tls cfg of
          SOME tc => tc
        | NONE => TlsConfig.clientSystem ()
    in TlsConfig.withClientAlpn alpn base end

  fun lookupAltH3 (cli : client, orig : string) : (string option * int) option =
    case AltSvcLru.find (#altSvcCache cli, orig) of
      NONE => NONE
    | SOME e =>
        if Time.> (#expiresAt e, NetDeadline.clock ()) then SOME (#host e, #port e)
        else (ignore (AltSvcLru.remove (#altSvcCache cli, orig)); NONE)

  fun recordAltSvc (cli : client, scheme : string, orig : string, hdrs : HttpTypes.headers) =
    if not (#enableAltSvc (#cfg cli)) orelse scheme <> "https" then ()
    else
      case HttpTypes.getHeader (hdrs, "alt-svc") of
        NONE => ()
      | SOME raw =>
          let
            val trimmed = trimOws raw
            val entries = HttpTypes.parseAltSvc trimmed
            val now = NetDeadline.clock ()
          in
            case List.find (fn a => #protocol a = "h3") entries of
              NONE =>
                if toLower trimmed = "clear" then
                  ignore (AltSvcLru.remove (#altSvcCache cli, orig))
                else ()
            | SOME a =>
                if #maxAgeSec a <= 0 then
                  ignore (AltSvcLru.remove (#altSvcCache cli, orig))
                else
                  let
                    val ma = Int.min (maxAltSvcAgeSec, #maxAgeSec a)
                    val exp = Time.+ (now, Time.fromSeconds (IntInf.fromInt ma))
                  in
                    AltSvcLru.insert (#altSvcCache cli, orig, {origin = orig, host = #host a, port = #port a, expiresAt = exp})
                  end
          end

  (* ---- Transport 1: HTTP/1.1 over NetStream ---- *)

  fun sendBodyHttp1 (stream : NetStream.stream, req : HttpTypes.request) =
    let
      val isChunked =
        case HttpTypes.getHeader (#headers req, "transfer-encoding") of
          SOME te => String.isSubstring "chunked" (toLower te)
        | NONE => not (isSome (HttpTypes.bodyLength (#body req)))
    in
      case #body req of
        HttpTypes.Empty =>
          if isChunked then NetStream.writeAll (stream, [Word8VectorSlice.full (Http1.finalChunk (!(#trailers req)))])
          else ()
      | HttpTypes.Bytes v =>
          if Word8Vector.length v = 0 then
            if isChunked then NetStream.writeAll (stream, [Word8VectorSlice.full (Http1.finalChunk (!(#trailers req)))])
            else ()
          else if isChunked then
            NetStream.writeAll (stream, [Word8VectorSlice.full (Http1.encodeChunk v),
                                         Word8VectorSlice.full (Http1.finalChunk (!(#trailers req)))])
          else NetStream.writeAll (stream, [Word8VectorSlice.full v])
      | HttpTypes.Stream {read, close, ...} =>
          let
            fun lp () =
              let val chunk = read 16384
              in
                if Word8Vector.length chunk = 0 then
                  if isChunked then NetStream.writeAll (stream, [Word8VectorSlice.full (Http1.finalChunk (!(#trailers req)))])
                  else ()
                else
                  let val out = if isChunked then Http1.encodeChunk chunk else chunk
                  in NetStream.writeAll (stream, [Word8VectorSlice.full out]); lp () end
              end
          in (lp () handle ex => (close () handle _ => (); raise ex)); (close () handle _ => ()) end
    end

  fun exchangeHttp1 (stream : NetStream.stream, req : HttpTypes.request, limits : HttpLimits.limits) : HttpTypes.response =
    let
      fun run () =
        let
          val headBytes = Http1.serializeRequestHead req
          val () = NetStream.writeAll (stream, [Word8VectorSlice.full headBytes])
          val () = sendBodyHttp1 (stream, req)
          val parser = Http1.newResponseParser (limits, {requestMethod = #method req})
          val rxBuf = Word8Array.array (16384, 0w0)
          val headOpt = ref (NONE : Http1.response_head option)
          val interimCount = ref 0
          val bodyAcc = ByteBuf.new 1024
          val trailersRef = ref (NONE : HttpTypes.headers option)
          val done = ref false

          fun applyEvents [] = ()
            | applyEvents (ev :: rest) =
                (case ev of
                   Http1.Head h =>
                     (* Ignore interim 1xx responses (e.g. 100 Continue, 103 Early Hints) and keep reading final response *)
                     if #status h >= 100 andalso #status h < 200 andalso #status h <> 101 then
                       (interimCount := !interimCount + 1;
                        if !interimCount > maxInterimResponses then
                          HttpError.fail (HttpError.ProtocolError, "HTTP1-1XX-FLOOD", "too many interim 1xx responses")
                        else ())
                     else headOpt := SOME h
                 | Http1.BodyChunk chunk => ByteBuf.pushBytes (bodyAcc, chunk)
                 | Http1.Trailers tr => trailersRef := SOME tr
                 | Http1.MessageDone =>
                     if isSome (!headOpt) then done := true else ();
                 applyEvents rest)

          fun readLoop () =
            if !done then ()
            else
              let val n = NetStream.read (stream, Word8ArraySlice.full rxBuf)
              in
                if n = 0 then
                  (applyEvents (Http1.eofResponse parser); done := true)
                else
                  let val evs = Http1.feedResponse (parser, Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (rxBuf, 0, SOME n))))
                  in applyEvents evs; readLoop () end
              end
          val () = readLoop ()
        in
          case !headOpt of
            NONE => HttpError.fail (HttpError.UnexpectedEof, "HTTP1-NO-RESP", "server closed connection before response")
          | SOME h =>
              let val bVec = ByteBuf.toVector bodyAcc
              in
                {
                  version = #version h,
                  status = #status h,
                  reason = #reason h,
                  headers = #headers h,
                  body = if Word8Vector.length bVec = 0 then HttpTypes.Empty else HttpTypes.Bytes bVec,
                  trailers = trailersRef
                }
              end
        end
      val res = (run () handle ex => (NetStream.close stream handle _ => (); raise ex))
      val () = (NetStream.close stream handle _ => ())
    in res end

  (* ---- Transport 2: HTTP/2 over NetStream (h2 or h2c) ---- *)

  fun exchangeHttp2 (stream : NetStream.stream, req : HttpTypes.request, limits : HttpLimits.limits) : HttpTypes.response =
    let
      fun run () =
        let
          val h2 = Http2.newClient limits
          val bodyBytes = HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes limits} (#body req)
          val hasBody = Word8Vector.length bodyBytes > 0
          val sid = Http2.openRequest (h2, req, {protocol = NONE, endStream = not hasBody})
          val () = if hasBody then Http2.sendData (h2, sid, bodyBytes, {endStream = true}) else ()
          fun flushOut () =
            let val out = Http2.takeOutput h2
            in if Word8Vector.length out > 0 then NetStream.writeAll (stream, [Word8VectorSlice.full out]) else () end
          val () = flushOut ()

          val rxBuf = Word8Array.array (16384, 0w0)
          val respHead = ref (NONE : {status : HttpTypes.status, headers : HttpTypes.headers} option)
          val interimCount = ref 0
          val bodyAcc = ByteBuf.new 1024
          val trailersRef = ref (NONE : HttpTypes.headers option)
          val done = ref false

          fun handleEvs [] = ()
            | handleEvs (ev :: rest) =
                (case ev of
                   Http2.ResponseHead {streamId, status, headers, endStream} =>
                     if streamId = sid then
                       (if status >= 100 andalso status < 200 then
                          (interimCount := !interimCount + 1;
                           if !interimCount > maxInterimResponses then
                             HttpError.fail (HttpError.ProtocolError, "H2-1XX-FLOOD", "too many HTTP/2 interim 1xx responses")
                           else ())
                        else (respHead := SOME {status = status, headers = headers}; if endStream then done := true else ()))
                     else ()
                 | Http2.DataChunk {streamId, data, endStream} =>
                     if streamId = sid then
                       (if Word8Vector.length data > 0 then ByteBuf.pushBytes (bodyAcc, data) else ();
                        if endStream then done := true else ())
                     else ()
                 | Http2.Trailers {streamId, headers} =>
                     if streamId = sid then (trailersRef := SOME headers; done := true) else ()
                 | Http2.StreamReset {streamId, errorCode} =>
                     if streamId = sid then
                       HttpError.fail (HttpError.StreamError errorCode, "H2-RST", "HTTP/2 stream reset by server")
                     else ()
                 | Http2.GoAway {errorCode, ...} =>
                     if not (!done) then
                       HttpError.fail (HttpError.ConnectionError errorCode, "H2-GOAWAY", "HTTP/2 GOAWAY before response completed")
                     else ()
                 | _ => ();
                 handleEvs rest)

          fun readLoop () =
            if !done then ()
            else
              let
                val () = flushOut ()
                val n = NetStream.read (stream, Word8ArraySlice.full rxBuf)
              in
                if n = 0 then
                  if !done then ()
                  else HttpError.fail (HttpError.UnexpectedEof, "H2-EOF", "EOF waiting for HTTP/2 response")
                else
                  let
                    val evs = Http2.feed (h2, Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (rxBuf, 0, SOME n))))
                  in handleEvs evs; flushOut (); readLoop () end
              end
          val () = readLoop ()
          val () = (Http2.sendGoAway (h2, Http2.errNoError, ""); flushOut () handle _ => ())
        in
          case !respHead of
            NONE => HttpError.fail (HttpError.UnexpectedEof, "H2-NO-RESP", "no HTTP/2 response received")
          | SOME {status, headers} =>
              let val bVec = ByteBuf.toVector bodyAcc
              in
                {
                  version = HttpTypes.Http2,
                  status = status,
                  reason = HttpTypes.reasonPhrase status,
                  headers = headers,
                  body = if Word8Vector.length bVec = 0 then HttpTypes.Empty else HttpTypes.Bytes bVec,
                  trailers = trailersRef
                }
              end
        end
      val res = (run () handle ex => (NetStream.close stream handle _ => (); raise ex))
      val () = (NetStream.close stream handle _ => ())
    in res end

  (* ---- Transport 3: HTTP/3 over QUIC ---- *)

  fun connectQuicOrigin (cfg : client_config, originHost : string, targetHost : string, targetPort : int,
                         tlsCfg : TlsConfig.client_config, deadline : NetDeadline.t) : Quic.client =
    if toLower targetHost = toLower originHost then
      Quic.connectHost {
        host = originHost, port = targetPort, resolver = #resolver cfg,
        tls = tlsCfg, version = #quicVersion cfg,
        transportParams = QuicTypes.defaultTransportParams,
        deadline = deadline
      }
    else
      (* RFC 7838 s.2.1/3.1: connect to Alt-Svc targetHost:targetPort while authenticating TLS cert against originHost! *)
      let
        val addrs = NetResolver.lookup (#resolver cfg, {host = targetHost, family = NetResolver.AnyFamily, deadline = deadline})
        fun tryAddrs [] = HttpError.fail (HttpError.ConnectionError Http3.errConnectError, "H3-ALTSVC-CONNECT", "failed to connect to Alt-Svc host")
          | tryAddrs [ip] =
              Quic.connect {
                remote = SockAddr.ip (ip, targetPort),
                host = SOME originHost,
                tls = tlsCfg,
                version = #quicVersion cfg,
                transportParams = QuicTypes.defaultTransportParams,
                deadline = deadline
              }
          | tryAddrs (ip :: rest) =
              Quic.connect {
                remote = SockAddr.ip (ip, targetPort),
                host = SOME originHost,
                tls = tlsCfg,
                version = #quicVersion cfg,
                transportParams = QuicTypes.defaultTransportParams,
                deadline = deadline
              } handle _ => tryAddrs rest
      in tryAddrs addrs end

  fun exchangeHttp3 (cli : client, originHost : string, targetHost : string, targetPort : int,
                     req : HttpTypes.request, deadline : NetDeadline.t) : HttpTypes.response =
    let
      val cfg = #cfg cli
      val tlsCfg = getTlsConfig (cfg, ["h3"])
      val qCli = connectQuicOrigin (cfg, originHost, targetHost, targetPort, tlsCfg, deadline)
      val h3 = Http3.newClient (Quic.clientConn qCli, #limits cfg)
      val () = Http3.ensureControlStreams h3
      val bodyBytes = HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits cfg)} (#body req)
      val hasBody = Word8Vector.length bodyBytes > 0
      val sid = Http3.openRequest (h3, req, {endStream = not hasBody})
      val () = if hasBody then Http3.sendData (h3, sid, bodyBytes, {endStream = true}) else ()
      val () = Quic.flush qCli

      val respHead = ref (NONE : {status : HttpTypes.status, headers : HttpTypes.headers} option)
      val interimCount = ref 0
      val bodyAcc = ByteBuf.new 1024
      val trailersRef = ref (NONE : HttpTypes.headers option)
      val done = ref false

      fun handleH3Evs [] = ()
        | handleH3Evs (ev :: rest) =
            (case ev of
               Http3.ResponseHead {streamId, status, headers, endStream} =>
                 if streamId = sid then
                   (if status >= 100 andalso status < 200 then
                      (interimCount := !interimCount + 1;
                       if !interimCount > maxInterimResponses then
                         HttpError.fail (HttpError.ProtocolError, "H3-1XX-FLOOD", "too many HTTP/3 interim 1xx responses")
                       else ())
                    else (respHead := SOME {status = status, headers = headers}; if endStream then done := true else ()))
                 else ()
             | Http3.DataChunk {streamId, data, endStream} =>
                 if streamId = sid then
                   (if Word8Vector.length data > 0 then ByteBuf.pushBytes (bodyAcc, data) else ();
                    if endStream then done := true else ())
                 else ()
             | Http3.Trailers {streamId, headers} =>
                 if streamId = sid then (trailersRef := SOME headers; done := true) else ()
             | Http3.StreamReset {streamId, errorCode} =>
                 if streamId = sid then HttpError.fail (HttpError.StreamError errorCode, "H3-RST", "HTTP/3 stream reset") else ()
             | _ => ();
             handleH3Evs rest)

      fun pump () =
        if !done then ()
        else if QuicConn.isClosed (Quic.clientConn qCli) then ()
        else if NetDeadline.expired deadline then
          HttpError.fail (HttpError.TimedOut, "H3-TIMEOUT", "HTTP/3 request timed out")
        else
          let
            val qEvs = Quic.step (qCli, deadline)
            val () = List.app (fn qev => handleH3Evs (Http3.onQuicEvent (h3, qev))) qEvs
            val () = Quic.flush qCli
          in pump () end
      val () = (pump () handle ex => (Quic.closeClient (qCli, {isApp = true, errorCode = Http3.errNoError, reason = ""}); raise ex))
      val () = Quic.closeClient (qCli, {isApp = true, errorCode = Http3.errNoError, reason = ""})
    in
      case !respHead of
        NONE => HttpError.fail (HttpError.UnexpectedEof, "H3-NO-RESP", "no HTTP/3 response received")
      | SOME {status, headers} =>
          let val bVec = ByteBuf.toVector bodyAcc
          in
            {
              version = HttpTypes.Http3,
              status = status,
              reason = HttpTypes.reasonPhrase status,
              headers = headers,
              body = if Word8Vector.length bVec = 0 then HttpTypes.Empty else HttpTypes.Bytes bVec,
              trailers = trailersRef
            }
          end
    end

  (* ---- Single-Hop Wire Dispatch (with Proxy/CONNECT, TLS ALPN, and Alt-Svc H3) ---- *)

  fun sendOnce (cli : client, req : HttpTypes.request) : HttpTypes.response =
    let
      val cfg = #cfg cli
      val schL = toLower (#scheme req)
      val () =
        if schL <> "http" andalso schL <> "https" then
          HttpError.fail (HttpError.InvalidUri, "HTTP-URI-SCHEME", "HttpClient only supports http/https schemes: " ^ #scheme req)
        else ()
      val isHttps = (schL = "https")
      val (host, port) = splitHostPort (schL, #authority req)
      val orig = originKey (schL, #authority req)
      val connDl = NetDeadline.after (#connectTimeout cfg)
      val reqDl = NetDeadline.after (#requestTimeout cfg)

      (* Decide whether to attempt HTTP/3 first *)
      val tryH3Target =
        if not isHttps then NONE
        else
          case #protocolPolicy cfg of
            Http3Only => SOME (host, port, false)
          | PreferHttp3 => SOME (host, port, true)
          | Auto =>
              (case lookupAltH3 (cli, orig) of
                 SOME (hOpt, p) => SOME (Option.getOpt (hOpt, host), p, true)
               | NONE => NONE)
          | _ => NONE

      fun doTcp () : HttpTypes.response =
        case (#proxy cfg, isHttps) of
          (HttpProxy {host = pHost, port = pPort, auth}, false) =>
            (* Plain HTTP forward proxy: send absolute-form request target! *)
            let
              val conn = Tcp.connectHost' {
                host = pHost, port = pPort, resolver = #resolver cfg,
                family = NetResolver.AnyFamily, deadline = connDl,
                attemptDelay = Tcp.defaultAttemptDelay, settings = [SockOpt.set (SockOpt.noDelay, true)]
              }
              val () = NetConn.setDeadline (conn, reqDl)
              val stream = NetConn.toStream conn
              val h0 =
                case auth of
                  SOME a => HttpTypes.setHeader (#headers req, "Proxy-Authorization", a)
                | NONE => #headers req
              val proxyReq : HttpTypes.request = {
                version = #version req, method = #method req, scheme = #scheme req,
                authority = #authority req, target = fullUrlOf req,
                headers = h0, body = #body req, trailers = #trailers req,
                remoteAddr = NONE, tlsInfo = NONE
              }
            in exchangeHttp1 (stream, proxyReq, #limits cfg) end
        | (HttpProxy {host = pHost, port = pPort, auth}, true) =>
            (* HTTPS over HTTP CONNECT tunnel, preserving deadlines and buffered bytes into Tls.clientStream *)
            let
              val targetAuth =
                if String.isSubstring ":" host andalso not (String.isPrefix "[" host) then
                  "[" ^ host ^ "]:" ^ Int.toString port
                else host ^ ":" ^ Int.toString port
              val () =
                if host = "" orelse hasSpaceOrCtl targetAuth
                   orelse (case auth of SOME a => hasCrlfOrNul a | NONE => false) then
                  HttpError.fail (HttpError.InvalidHeader, "HTTP-CONNECT-INVALID",
                    "CONNECT authority or Proxy-Authorization contains invalid whitespace, control, or NUL")
                else ()
              val conn = Tcp.connectHost' {
                host = pHost, port = pPort, resolver = #resolver cfg,
                family = NetResolver.AnyFamily, deadline = connDl,
                attemptDelay = Tcp.defaultAttemptDelay, settings = [SockOpt.set (SockOpt.noDelay, true)]
              }
              val () = NetConn.setDeadline (conn, connDl)
              val rawStream = NetConn.toStream conn
              val authLine = case auth of SOME a => "Proxy-Authorization: " ^ a ^ "\r\n" | NONE => ""
              val connectBytes = Byte.stringToBytes ("CONNECT " ^ targetAuth ^ " HTTP/1.1\r\nHost: " ^ targetAuth ^ "\r\n" ^ authLine ^ "\r\n")
              val () = NetStream.writeAll (rawStream, [Word8VectorSlice.full connectBytes])
                handle ex => (NetStream.close rawStream handle _ => (); raise ex)
              (* Read CONNECT response head byte-buffered, preserving any trailing bytes past \r\n\r\n *)
              val p1 = Http1.newResponseParser (#limits cfg, {requestMethod = HttpTypes.Connect})
              val rx = Word8Array.array (4096, 0w0)
              val leftover = ref (Word8Vector.fromList [])
              fun findHeaderEnd (v : Word8Vector.vector) : int option =
                let val n = Word8Vector.length v
                    fun chk i =
                      if i + 4 > n then NONE
                      else if Word8Vector.sub (v, i) = 0w13 andalso Word8Vector.sub (v, i + 1) = 0w10
                              andalso Word8Vector.sub (v, i + 2) = 0w13 andalso Word8Vector.sub (v, i + 3) = 0w10 then
                        SOME (i + 4)
                      else chk (i + 1)
                in chk 0 end
              val acc = ByteBuf.new 512
              fun waitConn () =
                let val n = NetStream.read (rawStream, Word8ArraySlice.full rx)
                in
                  if n = 0 then HttpError.fail (HttpError.UnexpectedEof, "HTTP-PROXY-EOF", "proxy closed during CONNECT")
                  else
                    let
                      val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (rx, 0, SOME n))
                      val () = ByteBuf.pushBytes (acc, chunk)
                      val () =
                        if ByteBuf.length acc > #maxHeaderBytes (#limits cfg) then
                          HttpError.fail (HttpError.LimitExceeded, "HTTP-PROXY-HDR-LIMIT", "proxy CONNECT headers exceeded limit")
                        else ()
                      val all = ByteBuf.toVector acc
                    in
                      case findHeaderEnd all of
                        NONE =>
                          let val _ = Http1.feedResponse (p1, Word8VectorSlice.full chunk)
                          in waitConn () end
                      | SOME endPos =>
                          let
                            val headSlice = Word8VectorSlice.slice (all, 0, SOME endPos)
                            val () =
                              if endPos < Word8Vector.length all then
                                leftover := Word8VectorSlice.vector (Word8VectorSlice.slice (all, endPos, NONE))
                              else ()
                            val pFresh = Http1.newResponseParser (#limits cfg, {requestMethod = HttpTypes.Connect})
                            val evs = Http1.feedResponse (pFresh, headSlice)
                          in
                            case List.find (fn Http1.Head _ => true | _ => false) evs of
                              SOME (Http1.Head h) =>
                                if #status h >= 200 andalso #status h < 300 then ()
                                else HttpError.fail (HttpError.ProtocolError, "HTTP-PROXY-CONNECT", "proxy CONNECT failed with status " ^ Int.toString (#status h))
                            | _ => HttpError.fail (HttpError.InvalidFraming, "HTTP-PROXY-HEAD", "malformed proxy CONNECT response")
                          end
                    end
                end
              val () = (waitConn () handle ex => (NetStream.close rawStream handle _ => (); raise ex))
              val tunnelStream =
                if Word8Vector.length (!leftover) = 0 then rawStream
                else
                  let
                    val bufRef = leftover
                  in
                    NetStream.make {
                      name = "connect(" ^ NetStream.name rawStream ^ ")",
                      read = fn sl =>
                        if Word8Vector.length (!bufRef) > 0 then
                          let
                            val cur = !bufRef
                            val take = Int.min (Word8ArraySlice.length sl, Word8Vector.length cur)
                            val (dst, di, _) = Word8ArraySlice.base sl
                            val () = Word8ArraySlice.copyVec {src = Word8VectorSlice.slice (cur, 0, SOME take), dst = dst, di = di}
                            val () =
                              if take >= Word8Vector.length cur then bufRef := Word8Vector.fromList []
                              else bufRef := Word8VectorSlice.vector (Word8VectorSlice.slice (cur, take, NONE))
                          in take end
                        else NetStream.read (rawStream, sl),
                      write = fn slices => NetStream.write (rawStream, slices),
                      shutdownWrite = fn () => NetStream.shutdownWrite rawStream,
                      close = fn () => NetStream.close rawStream,
                      setReadDeadline = fn d => NetStream.setReadDeadline (rawStream, d),
                      setWriteDeadline = fn d => NetStream.setWriteDeadline (rawStream, d)
                    }
                  end
              val alpn = case #protocolPolicy cfg of Http1Only => ["http/1.1"] | Http2Only => ["h2"] | _ => ["h2", "http/1.1"]
              val tlsConn = Tls.clientStream (getTlsConfig (cfg, alpn), {host = SOME host, stream = tunnelStream})
              val () = (Tls.handshake' (tlsConn, connDl) handle ex => (NetStream.close tunnelStream handle _ => (); raise ex))
              val info = Tls.connectionInfo tlsConn
              val stream = Tls.toStream tlsConn
              val () = NetStream.setReadDeadline (stream, reqDl)
              val () = NetStream.setWriteDeadline (stream, reqDl)
            in
              if #alpnProtocol info = SOME "h2" then exchangeHttp2 (stream, req, #limits cfg)
              else exchangeHttp1 (stream, req, #limits cfg)
            end
        | (NoProxy, false) =>
            let
              val conn = Tcp.connectHost' {
                host = host, port = port, resolver = #resolver cfg,
                family = NetResolver.AnyFamily, deadline = connDl,
                attemptDelay = Tcp.defaultAttemptDelay, settings = [SockOpt.set (SockOpt.noDelay, true)]
              }
              val () = NetConn.setDeadline (conn, reqDl)
              val stream = NetConn.toStream conn
            in
              case #protocolPolicy cfg of
                Http2Only => exchangeHttp2 (stream, req, #limits cfg)
              | _ => exchangeHttp1 (stream, req, #limits cfg)
            end
        | (NoProxy, true) =>
            let
              val alpn =
                case #protocolPolicy cfg of
                  Http1Only => ["http/1.1"]
                | Http2Only => ["h2"]
                | _ => ["h2", "http/1.1"]
              val tlsConn = Tls.connectHost' (getTlsConfig (cfg, alpn), {
                host = host, port = port, resolver = #resolver cfg,
                family = NetResolver.AnyFamily, deadline = connDl,
                attemptDelay = Tcp.defaultAttemptDelay, settings = [SockOpt.set (SockOpt.noDelay, true)]
              })
              val info = Tls.connectionInfo tlsConn
              val stream = Tls.toStream tlsConn
              val () = NetStream.setReadDeadline (stream, reqDl)
              val () = NetStream.setWriteDeadline (stream, reqDl)
            in
              if #alpnProtocol info = SOME "h2" then exchangeHttp2 (stream, req, #limits cfg)
              else exchangeHttp1 (stream, req, #limits cfg)
            end
    in
      case tryH3Target of
        SOME (h3Host, h3Port, allowFallback) =>
          (exchangeHttp3 (cli, host, h3Host, h3Port, req, reqDl)
           handle ex => if allowFallback then doTcp () else raise ex)
      | NONE => doTcp ()
    end

  (* ---- Public Send with Redirects, Cookies, Alt-Svc & Auto-Decompression ---- *)

  fun isCredentialHeader (name : string) : bool =
    let val ln = toLower name
    in ln = "authorization" orelse ln = "proxy-authorization" orelse ln = "cookie" end

  fun sendWithRedirectCheck (cli : client, allowUrl : string -> bool, initialReq : HttpTypes.request) : HttpTypes.response =
    let
      val cfg = #cfg cli
      val () =
        let val u0 = fullUrlOf initialReq
        in
          if allowUrl u0 then ()
          else HttpError.fail (HttpError.InvalidUri, "HTTP-URL-POLICY", "request URL blocked by policy: " ^ u0)
        end
      fun prepareReq (req : HttpTypes.request, crossedOrigin : bool) : HttpTypes.request =
        let
          (* Merge defaultHeaders without clobbering caller's headers or re-leaking credentials after cross-origin redirect *)
          val h0 = List.foldl (fn ((k, v), acc) =>
            if HttpTypes.hasHeader (acc, k) orelse (crossedOrigin andalso isCredentialHeader k) then acc
            else HttpTypes.addHeader (acc, k, v))
            (#headers req) (HttpTypes.headersToList (#defaultHeaders cfg))
          (* Inject Accept-Encoding if autoDecompress and caller didn't set it *)
          val h1 =
            if #autoDecompress cfg andalso not (HttpTypes.hasHeader (h0, "accept-encoding")) then
              HttpTypes.addHeader (h0, "Accept-Encoding", "gzip, deflate, br, zstd")
            else h0
          (* Inject Cookie jar headers *)
          val h2 =
            case #cookieJar cfg of
              NONE => h1
            | SOME jar =>
                if HttpTypes.hasHeader (h1, "cookie") then h1
                else
                  let val pairs = HttpCookie.cookiesForUrl (jar, {url = fullUrlOf req, now = #clock cfg ()})
                  in if null pairs then h1 else HttpTypes.addHeader (h1, "Cookie", HttpCookie.formatCookieHeader pairs) end
        in
          {
            version = #version req, method = #method req, scheme = #scheme req,
            authority = #authority req, target = #target req, headers = h2,
            body = #body req, trailers = #trailers req,
            remoteAddr = #remoteAddr req, tlsInfo = #tlsInfo req
          }
        end

      fun maybeDecompress (resp : HttpTypes.response) : HttpTypes.response =
        if not (#autoDecompress cfg) then resp
        else
          case #body resp of
            HttpTypes.Empty => resp
          | _ =>
              let
                val ceHdrs = HttpTypes.getAllHeaders (#headers resp, "content-encoding")
                val tokens = List.filter (fn s => s <> "")
                  (List.concat (List.map (fn v => List.map trimOws (String.fields (fn c => c = #",") v)) ceHdrs))
              in
                if null tokens then resp
                else if length tokens > maxDecompressLayers then
                  (HttpTypes.closeBody (#body resp);
                   HttpError.fail (HttpError.LimitExceeded, "HTTP-DECOMPRESS-DEPTH", "too many stacked Content-Encoding layers"))
                else
                  let
                    fun parseAll ([], acc) = SOME (List.rev acc)
                      | parseAll (t :: ts, acc) =
                          case HttpBody.encodingFromString t of
                            NONE => NONE
                          | SOME HttpBody.Identity => parseAll (ts, acc)
                          | SOME e => parseAll (ts, e :: acc)
                  in
                    case parseAll (tokens, []) of
                      NONE => resp
                    | SOME [] => resp
                    | SOME encs =>
                        let
                          (* RFC 9110 s.8.4: decode in reverse order of application *)
                          val decBody = List.foldl (fn (enc, b) =>
                            HttpBody.decodeBodyStream {
                              encoding = enc, maxBytes = #maxDecompressedBytes (#limits cfg)
                            } b) (#body resp) (List.rev encs)
                          val h1 = HttpTypes.removeHeader (HttpTypes.removeHeader (#headers resp, "content-encoding"), "content-length")
                        in
                          {
                            version = #version resp, status = #status resp, reason = #reason resp,
                            headers = h1, body = decBody, trailers = #trailers resp
                          }
                        end
                  end
              end

      fun loop (req : HttpTypes.request, hops : int, crossedOrigin : bool) : HttpTypes.response =
        let
          val prep = prepareReq (req, crossedOrigin)
          val curUrl = fullUrlOf prep
          val curOrig = originKey (#scheme prep, #authority prep)
          val resp = sendOnce (cli, prep)
          val () = recordAltSvc (cli, toLower (#scheme prep), curOrig, #headers resp)
          (* Store Set-Cookie headers *)
          val () =
            case #cookieJar cfg of
              NONE => ()
            | SOME jar =>
                let val sc = HttpTypes.getAllHeaders (#headers resp, "set-cookie")
                in if null sc then () else HttpCookie.store (jar, {requestUrl = curUrl, now = #clock cfg (), setCookieHeaders = sc}) end
          val st = #status resp
          val isRedirect = (st = 301 orelse st = 302 orelse st = 303 orelse st = 307 orelse st = 308)
        in
          if not (#followRedirects cfg) orelse not isRedirect then maybeDecompress resp
          else
            case HttpTypes.getHeader (#headers resp, "location") of
              NONE => maybeDecompress resp
            | SOME loc =>
                if hops >= #maxRedirects cfg then
                  (HttpTypes.closeBody (#body resp);
                   HttpError.fail (HttpError.TooManyRedirects, "HTTP-REDIRECT-MAX", "exceeded maxRedirects"))
                else
                  let
                    val () = HttpTypes.closeBody (#body resp)
                    val baseU = Uri.parse (Uri.Rfc3986, curUrl)
                    val relU = Uri.parse (Uri.Rfc3986, loc)
                      handle _ => HttpError.fail (HttpError.InvalidUri, "HTTP-REDIRECT-LOC", "invalid redirect Location: " ^ loc)
                    val nextUrl = Uri.toString (Uri.resolve {base = baseU, reference = relU})
                    val () =
                      if allowUrl nextUrl then ()
                      else HttpError.fail (HttpError.InvalidUri, "HTTP-REDIRECT-POLICY", "redirect target blocked by policy: " ^ nextUrl)
                    val nextBase = HttpTypes.makeRequest {method = #method req, url = nextUrl, headers = #headers req, body = #body req}
                    val () =
                      if #scheme nextBase <> "http" andalso #scheme nextBase <> "https" then
                        HttpError.fail (HttpError.InvalidUri, "HTTP-REDIRECT-SCHEME", "redirect to unsupported scheme: " ^ #scheme nextBase)
                      else ()
                    val nextOrig = originKey (#scheme nextBase, #authority nextBase)
                    val sameOrigin = (curOrig = nextOrig)
                    (* Always strip explicit Host so new authority is used; strip credentials on cross-origin redirect *)
                    val noHostHdrs = HttpTypes.removeHeader (#headers req, "host")
                    val cleanHdrs =
                      if sameOrigin then noHostHdrs
                      else HttpTypes.removeHeader (HttpTypes.removeHeader (HttpTypes.removeHeader (noHostHdrs, "authorization"), "proxy-authorization"), "cookie")
                    val dropBodyHdrs =
                      HttpTypes.removeHeader
                        (HttpTypes.removeHeader
                          (HttpTypes.removeHeader
                            (HttpTypes.removeHeader (cleanHdrs, "content-length"), "content-type"),
                           "transfer-encoding"),
                         "content-encoding")
                    val (nextMethod, nextBody, finalHdrs) =
                      if st = 303 then
                        (HttpTypes.closeBody (#body req);
                         (if #method req = HttpTypes.Head then HttpTypes.Head else HttpTypes.Get, HttpTypes.Empty, dropBodyHdrs))
                      else if (st = 301 orelse st = 302) andalso #method req = HttpTypes.Post then
                        (HttpTypes.closeBody (#body req);
                         (HttpTypes.Get, HttpTypes.Empty, dropBodyHdrs))
                      else (#method req, #body req, cleanHdrs)
                    val nextReq : HttpTypes.request = {
                      version = #version nextBase, method = nextMethod, scheme = #scheme nextBase,
                      authority = #authority nextBase, target = #target nextBase,
                      headers = finalHdrs, body = nextBody, trailers = ref NONE,
                      remoteAddr = NONE, tlsInfo = NONE
                    }
                  in loop (nextReq, hops + 1, crossedOrigin orelse not sameOrigin) end
        end
    in loop (initialReq, 0, false) end

  fun send (cli, req) = sendWithRedirectCheck (cli, fn _ => true, req)

  fun get (cli, url) =
    send (cli, HttpTypes.makeRequest {method = HttpTypes.Get, url = url, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})

  fun post (cli, {url, contentType, body}) =
    send (cli, HttpTypes.makeRequest {
      method = HttpTypes.Post, url = url,
      headers = HttpTypes.headersFromList [("Content-Type", contentType)],
      body = body
    })

  fun makePkiRevocationFetchers (cli : client) = {
    fetchCrl = fn url =>
      (let
         val resp = get (cli, url)
       in
         if #status resp = 200 then
           SOME (HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits (#cfg cli))} (#body resp))
         else (HttpTypes.closeBody (#body resp); NONE)
       end handle _ => NONE),
    fetchOcsp = fn {url, requestDer} =>
      (let
         val resp = post (cli, {url = url, contentType = "application/ocsp-request", body = HttpTypes.Bytes requestDer})
       in
         if #status resp = 200 then
           SOME (HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes (#limits (#cfg cli))} (#body resp))
         else (HttpTypes.closeBody (#body resp); NONE)
       end handle _ => NONE)
  }
end
