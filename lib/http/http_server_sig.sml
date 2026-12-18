(* Concurrent single-threaded `NetLoop` HTTP/1.1, HTTP/2 (`h2`/`h2c`), HTTP/3
   (QUIC UDP), HTTPS (`TlsLoop`), and dual-stack TCP+UDP (`listenAll` with
   automatic `Alt-Svc`) server.

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP_ROUTER`, `HTTP_CLIENT`, `HTTP`, `NET_LOOP` *)
signature HTTP_SERVER =
sig
  (* Unified request handler invoked across HTTP/1.1, HTTP/2, and HTTP/3. *)
  type handler = HttpTypes.request -> HttpTypes.response

  (* Server configuration controlling TLS, enabled protocols, `Alt-Svc` advertisement, compression, limits, and wall clock. *)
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

  (* Running HTTP/HTTPS/HTTP3 server bound to a `NetLoop.loop`. *)
  type server

  (* `defaultConfig ()` returns a safe default `server_config` (`enableHttp1 = true`, `enableHttp2 = true`, `enableHttp3 = true`, `advertiseAltSvc = true`). *)
  val defaultConfig : unit -> server_config

  (* `listenHttp (lp, {addr, config, handler})` starts a cleartext TCP server supporting HTTP/1.1 keep-alive and HTTP/2 cleartext prior-knowledge (`h2c`). *)
  val listenHttp : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server

  (* `listenHttps (lp, {addr, config, handler})` starts a TLS TCP server (`TlsLoop`) negotiating `h2` and `http/1.1` via ALPN.

     Raises: `HttpError.Error` (`Unsupported`) if `#tls config` is `NONE`. *)
  val listenHttps : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server

  (* `listenHttp3 (lp, {addr, config, handler})` starts a QUIC UDP HTTP/3 server (`Quic.listen` with ALPN `["h3"]`).

     Raises: `HttpError.Error` (`Unsupported`) if `#tls config` is `NONE`. *)
  val listenHttp3 : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server

  (* `listenAll (lp, {addr, config, handler})` binds TCP HTTPS (HTTP/1.1 + HTTP/2) and UDP QUIC (HTTP/3) on the same port in `lp`.

     Automatically injects `Alt-Svc: h3=":port"; ma=86400` on TCP responses when `#advertiseAltSvc config` is `true`. *)
  val listenAll : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server

  (* `tcpAddr srv` returns the bound TCP socket address of `srv`, if TCP is active. *)
  val tcpAddr : server -> SockAddr.t option

  (* `udpAddr srv` returns the bound UDP QUIC socket address of `srv`, if HTTP/3 is active. *)
  val udpAddr : server -> SockAddr.t option

  (* `shutdown srv` cancels all acceptors/listeners and closes underlying sockets. *)
  val shutdown : server -> unit
end
