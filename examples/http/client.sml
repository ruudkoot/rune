(* Example: HttpClient with cookies, redirects, and automatic Brotli/Gzip decompression over SimNet. *)
structure HttpClientExample =
struct
  fun main () =
    let
      val w = SimNet.world {seed = 0w1, latency = (Time.fromMilliseconds (IntInf.fromInt 2), Time.fromMilliseconds (IntInf.fromInt 5)), loss = 0.0, reorder = 0.0, mtu = 1500}
      val ip1 = Option.valOf (IpAddr.fromString "10.9.0.1")
      val ip2 = Option.valOf (IpAddr.fromString "10.9.0.2")
      val hCli = SimNet.host (w, {name = "cli", addresses = [ip1]})
      val hSrv = SimNet.host (w, {name = "api.local", addresses = [ip2]})
      val lp = SimNet.loop w
      val router =
        HttpRouter.use (HttpRouter.compress ())
          (HttpRouter.get ("/greet/:name", fn ctx =>
             HttpTypes.jsonResponse (HttpTypes.statusOk,
               Json.Object [("hello", Json.String (Option.getOpt (HttpRouter.param (ctx, "name"), "world")))])) HttpRouter.empty)
      val srv = NetDriver.using (SimNet.driver (w, hSrv), fn () =>
        HttpServer.listenHttp (lp, {addr = SockAddr.ip (ip2, 8080), config = HttpServer.defaultConfig (), handler = HttpRouter.toHandler router}))
      val msg = NetDriver.using (SimNet.driver (w, hCli), fn () =>
        let
          val d = HttpClient.defaultConfig ()
          val cli = HttpClient.new {
            tls = NONE, quicVersion = TlsQuic.quicVersion1, resolver = SimNet.resolver w,
            protocolPolicy = HttpClient.Auto, enableAltSvc = false, cookieJar = SOME (HttpCookie.newJar ()),
            proxy = HttpClient.NoProxy, followRedirects = true, maxRedirects = 5,
            autoDecompress = true, defaultHeaders = #defaultHeaders d,
            connectTimeout = #connectTimeout d, requestTimeout = #requestTimeout d,
            limits = #limits d, clock = #clock d
          }
          val resp = HttpClient.get (cli, "http://api.local:8080/greet/rune")
        in HttpTypes.readBodyText {maxBytes = 4096} (#body resp) end)
      val () = NetDriver.using (SimNet.driver (w, hSrv), fn () => HttpServer.shutdown srv)
    in
      print ("client received: " ^ msg ^ "\n")
    end
end
val () = HttpClientExample.main ()
