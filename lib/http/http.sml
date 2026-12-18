(* Http: Ergonomic one-shot client and server facade (docs/plans/lib/http.md, M9).

   Implements: HTTP *)
structure Http :> HTTP =
struct
  fun withDefaultClient f =
    let
      val cli = HttpClient.new (HttpClient.defaultConfig ())
      val res = (f cli handle ex => (HttpClient.close cli; raise ex))
      val () = HttpClient.close cli
    in res end

  fun request req = withDefaultClient (fn cli => HttpClient.send (cli, req))

  fun get url = withDefaultClient (fn cli => HttpClient.get (cli, url))

  fun head url =
    request (HttpTypes.makeRequest {method = HttpTypes.Head, url = url, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})

  fun delete url =
    request (HttpTypes.makeRequest {method = HttpTypes.Delete, url = url, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})

  fun post spec = withDefaultClient (fn cli => HttpClient.post (cli, spec))

  fun put {url, contentType, body} =
    request (HttpTypes.makeRequest {
      method = HttpTypes.Put, url = url,
      headers = HttpTypes.headersFromList [("Content-Type", contentType)],
      body = body
    })

  fun serve {addr, handler} =
    let
      val lp = NetLoop.create ()
      val srv = HttpServer.listenHttp (lp, {addr = addr, config = HttpServer.defaultConfig (), handler = handler})
      val () = NetLoop.run lp
      val () = HttpServer.shutdown srv
    in () end

  fun makeTlsCfg (tls : TlsConfig.server_config) : HttpServer.server_config =
    let val d = HttpServer.defaultConfig ()
    in
      {
        tls = SOME tls,
        enableHttp1 = #enableHttp1 d,
        enableHttp2 = #enableHttp2 d,
        enableHttp3 = #enableHttp3 d,
        advertiseAltSvc = #advertiseAltSvc d,
        autoCompress = #autoCompress d,
        requireQuicRetry = #requireQuicRetry d,
        limits = #limits d,
        clock = #clock d
      }
    end

  fun serveTls {addr, tls, handler} =
    let
      val lp = NetLoop.create ()
      val srv = HttpServer.listenHttps (lp, {addr = addr, config = makeTlsCfg tls, handler = handler})
      val () = NetLoop.run lp
      val () = HttpServer.shutdown srv
    in () end

  fun serveAll {addr, tls, handler} =
    let
      val lp = NetLoop.create ()
      val srv = HttpServer.listenAll (lp, {addr = addr, config = makeTlsCfg tls, handler = handler})
      val () = NetLoop.run lp
      val () = HttpServer.shutdown srv
    in () end
end
