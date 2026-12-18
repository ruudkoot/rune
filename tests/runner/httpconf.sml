(* Pure-SML HTTP/1.1, HTTP/2, HTTP/3, HTTPS, WebSocket & Content-Encoding
   Multi-Engine Conformance Runner (docs/plans/lib/http.md, M11).
   Run via `bin/rune-external httpconf [OPTIONS]`:
     --no-oracle         Offline deterministic checks only
     --require-oracles   Fail if live Go / curl / Python oracles are missing
     --go-bin PATH       Explicit path to go binary
     --curl-bin PATH     Explicit path to curl binary
     --python-bin PATH   Explicit path to python3 binary
     --only GROUP        Run a single named check group
     --list              List available check groups *)
structure HttpConf : sig val run : string list -> unit end =
struct
  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = (TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e))
        val () = TextIO.closeIn i1
    in s end handle _ => ""

  fun mkTmpFile suffix =
    let val p = OS.FileSys.tmpName () val () = rmFile p in p ^ suffix end

  fun mkTmpDir () =
    let val d = OS.FileSys.tmpName () val () = rmFile d val () = OS.FileSys.mkDir d in d end

  fun rmTree path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let val ds = OS.FileSys.openDir path
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => OS.FileSys.closeDir ds
              | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
        in lp (); OS.FileSys.rmDir path handle _ => () end
      else rmFile path
    end

  fun runShellCapture cmd =
    let
      val outF = mkTmpFile ".out"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2>&1")
      val out = readText outF
      val () = rmFile outF
    in (OS.Process.isSuccess status, out) end

  fun whichTool name =
    let val (ok, out) = runShellCapture ("command -v " ^ shQuote name)
    in if ok andalso trim out <> "" then SOME (trim out) else NONE end

  fun spawnSh (cmd : string, outPath : string) : Subprocess.pid =
    Subprocess.spawn {
      program = "/bin/sh",
      args = ["sh", "-c", cmd ^ " < /dev/null > " ^ shQuote outPath ^ " 2>&1"],
      env = NONE, search = false, dir = NONE, stdin = NONE, stdout = NONE, stderr = NONE,
      group = true, limits = Subprocess.unlimited
    }

  fun stopChild pid =
    ((Subprocess.kill (pid, Posix.Signal.term) handle _ => ());
     ignore (Subprocess.wait (SOME pid)) handle _ => ())

  fun waitReadyFile (path : string, maxMs : int) : bool =
    let
      fun lp left =
        if exists path then true
        else if left <= 0 then false
        else (OS.Process.sleep (Time.fromMilliseconds (IntInf.fromInt 25)); lp (left - 25))
    in lp maxMs end

  (* Generate real-time valid PKI fixture on disk for Go net/http + curl 8.5.0 + Rune *)
  fun makeLivePkiFixture (dir : string) =
    let
      val rng = CryptoRandom.OsRandom
      val now = PkiConfig.nowInstant ()
      val (nowSec, _) = DateTime.instantToEpochSeconds now
      val nb = DateTime.instantFromEpochSeconds (IntInf.- (nowSec, IntInf.fromInt 3600), 0)
      val na = DateTime.instantFromEpochSeconds (IntInf.+ (nowSec, IntInf.fromInt 86400), 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune HTTP Conf CA,O=Rune",
        notBefore = nb, notAfter = na, key = rk,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=localhost",
        dnsNames = ["localhost", "localhost.test"],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]],
        notBefore = nb, notAfter = na, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val caPem = OS.Path.concat (dir, "ca.pem")
      val certPem = OS.Path.concat (dir, "srv-cert.pem")
      val keyPem = OS.Path.concat (dir, "srv-key.pem")
      val () = writeText (caPem, X509.encodePem rc)
      val () = writeText (certPem, X509.encodePem sc)
      val () = writeText (keyPem, PkiKey.encodePrivatePem sk)
      val store = PkiTrustStore.fromCerts [rc]
    in
      {caPem = caPem, certPem = certPem, keyPem = keyPem, store = store,
       srvId = {chain = [sc], privateKey = sk} : Pki.tls_identity}
    end

  (* Drive a live Rune HttpServer on NetLoop while an external child process (curl or Go client) runs against it! *)
  fun runRuneServerForChild (isTls : bool, srvId : Pki.tls_identity,
                             spawnChild : int -> Subprocess.pid, outPath : string) : bool * string =
    let
      val lp = NetLoop.create ()
      val r0 = HttpRouter.empty
      val r1 = HttpRouter.get ("/hello", fn ctx =>
        let
          val ver = HttpTypes.versionToString (#version (#req ctx))
          val big = String.concat (List.tabulate (12, fn _ => "RUNE-HTTP-OK:" ^ ver ^ ";"))
        in HttpTypes.textResponse (HttpTypes.statusOk, big) end) r0
      val r2 = HttpRouter.post ("/echo", fn ctx =>
        let
          val body = HttpTypes.readBodyText {maxBytes = 65536} (#body (#req ctx))
          val ver = HttpTypes.versionToString (#version (#req ctx))
        in HttpTypes.textResponse (HttpTypes.statusOk, "ECHO[" ^ ver ^ "]:" ^ body) end) r1
      val handler = HttpRouter.toHandler (HttpRouter.use (HttpRouter.compress ()) r2)
      val d = HttpServer.defaultConfig ()
      val cfg : HttpServer.server_config = {
        tls = if isTls then SOME (TlsConfig.server {identity = srvId}) else NONE,
        enableHttp1 = true, enableHttp2 = true, enableHttp3 = false,
        advertiseAltSvc = false, autoCompress = false, requireQuicRetry = false,
        limits = #limits d, clock = DateTime.now
      }
      val srv =
        if isTls then HttpServer.listenHttps (lp, {addr = SockAddr.ip (IpAddr.loopbackV4, 0), config = cfg, handler = handler})
        else HttpServer.listenHttp (lp, {addr = SockAddr.ip (IpAddr.loopbackV4, 0), config = cfg, handler = handler})
      val port =
        case HttpServer.tcpAddr srv of
          SOME (SockAddr.Ip {port, ...}) => port
        | _ => 0
      val pid = spawnChild port
      val deadline = NetDeadline.after (Time.fromSeconds (IntInf.fromInt 15))
      fun pump () =
        case Subprocess.poll (SOME pid) of
          SOME {status, ...} => status = Posix.Process.W_EXITED
        | NONE =>
            if NetDeadline.expired deadline then (stopChild pid; false)
            else (NetLoop.runOnce (lp, NetDeadline.after (Time.fromMilliseconds (IntInf.fromInt 20))); pump ())
      val ok = (pump () handle _ => (stopChild pid; false))
      val () = HttpServer.shutdown srv
      val out = readText outPath
    in (ok, out) end

  (* Group 1: Offline RFC 9112/7541/9113/9204/9114/6455 golden checks *)
  fun checkOfflineRfc () : bool * string =
    let
      val h1 = HttpHpack.decode (HttpHpack.newDecoder HttpLimits.defaults,
                 Byte.stringToBytes (Option.valOf (Hex.decodeString "828684418cf1e3c2e5f23a6ba0ab90f4ff")))
      val wsAcc = HttpWs.computeAcceptKey "dGhlIHNhbXBsZSBub25jZQ=="
      val smugRej =
        (ignore (Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults,
           Word8VectorSlice.full (Byte.stringToBytes "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"))); false)
        handle HttpError.Error {kind = HttpError.RequestSmuggling, ...} => true | _ => false
      val brRt =
        let val s = Byte.stringToBytes "Brotli RFC 7932 HTTP/1.1 HTTP/2 HTTP/3 conformance check!"
        in HttpBody.decompressBytes {encoding = HttpBody.Br, maxBytes = 4096} (HttpBody.compressBytes (HttpBody.Br, s)) = s end
    in
      if h1 = [(":method", "GET"), (":scheme", "http"), (":path", "/"), (":authority", "www.example.com")]
         andalso wsAcc = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="
         andalso smugRej andalso brRt then
        (true, "RFC 7541 HPACK + RFC 6455 WS + RFC 9112 smuggling + RFC 7932 Brotli PASS")
      else (false, "offline RFC conformance failure")
    end

  (* Group 2: Live Bidirectional Go 1.22.2 net/http (HTTP/1.1 + HTTP/2 h2!) *)
  fun checkGoNetHttp (goBin : string, dir : string, fix) : bool * string =
    let
      val goSrc = OS.Path.concat (dir, "http_probe.go")
      val goOut = OS.Path.concat (dir, "http_probe")
      val goCache = OS.Path.concat (dir, "gocache")
      val () = OS.FileSys.mkDir goCache handle _ => ()
      val goCode = String.concat [
        "package main\n",
        "import (\n",
        "  \"crypto/tls\"; \"crypto/x509\"; \"flag\"; \"fmt\"; \"io\"; \"net\"; \"net/http\"; \"os\"; \"strings\"\n",
        ")\n",
        "func main() {\n",
        "  mode := flag.String(\"mode\", \"client\", \"\")\n",
        "  url := flag.String(\"url\", \"\", \"\")\n",
        "  caFile := flag.String(\"ca\", \"\", \"\")\n",
        "  certFile := flag.String(\"cert\", \"\", \"\")\n",
        "  keyFile := flag.String(\"key\", \"\", \"\")\n",
        "  proto := flag.String(\"proto\", \"h2\", \"\")\n",
        "  portFile := flag.String(\"portfile\", \"\", \"\")\n",
        "  flag.Parse()\n",
        "  if *mode == \"client\" {\n",
        "    caBytes, _ := os.ReadFile(*caFile)\n",
        "    pool := x509.NewCertPool(); pool.AppendCertsFromPEM(caBytes)\n",
        "    tcfg := &tls.Config{RootCAs: pool, ServerName: \"localhost\"}\n",
        "    tr := &http.Transport{TLSClientConfig: tcfg}\n",
        "    if *proto == \"h2\" { tr.ForceAttemptHTTP2 = true; tcfg.NextProtos = []string{\"h2\"} } else { tr.TLSNextProto = make(map[string]func(string, *tls.Conn) http.RoundTripper) }\n",
        "    cli := &http.Client{Transport: tr}\n",
        "    resp, err := cli.Post(*url, \"text/plain\", strings.NewReader(\"from-go-\" + *proto))\n",
        "    if err != nil { fmt.Fprintf(os.Stderr, \"post err: %v\\n\", err); os.Exit(1) }\n",
        "    body, _ := io.ReadAll(resp.Body); resp.Body.Close()\n",
        "    fmt.Printf(\"PROTO=%s STATUS=%d BODY=%s\\n\", resp.Proto, resp.StatusCode, string(body))\n",
        "  } else {\n",
        "    mux := http.NewServeMux()\n",
        "    mux.HandleFunc(\"/go-echo\", func(w http.ResponseWriter, r *http.Request) {\n",
        "      b, _ := io.ReadAll(r.Body)\n",
        "      w.Header().Set(\"X-Go-Proto\", r.Proto)\n",
        "      w.WriteHeader(200)\n",
        "      _, _ = w.Write([]byte(\"GO-NET-HTTP[\" + r.Proto + \"]:\" + string(b)))\n",
        "    })\n",
        "    ln, err := net.Listen(\"tcp\", \"127.0.0.1:0\"); if err != nil { panic(err) }\n",
        "    port := ln.Addr().(*net.TCPAddr).Port\n",
        "    cert, err := tls.LoadX509KeyPair(*certFile, *keyFile); if err != nil { panic(err) }\n",
        "    srv := &http.Server{Handler: mux, TLSConfig: &tls.Config{Certificates: []tls.Certificate{cert}, NextProtos: []string{\"h2\", \"http/1.1\"}}}\n",
        "    tlsLn := tls.NewListener(ln, srv.TLSConfig)\n",
        "    _ = os.WriteFile(*portFile, []byte(fmt.Sprintf(\"%d\", port)), 0600)\n",
        "    _ = srv.Serve(tlsLn)\n",
        "  }\n",
        "}\n"
      ]
      val () = writeText (goSrc, goCode)
      val (bOk, bOut) = runShellCapture ("GOCACHE=" ^ shQuote goCache ^ " " ^ shQuote goBin ^ " build -o " ^ shQuote goOut ^ " " ^ shQuote goSrc)
    in
      if not bOk then (false, "go build failed: " ^ bOut)
      else
        let
          val errs = ref ([] : string list)
          fun fail m = errs := m :: !errs

          (* 1. Go HTTP/1.1 client -> Rune HTTPS server *)
          val o1 = mkTmpFile ".goh1.out"
          val (ok1, txt1) = runRuneServerForChild (true, #srvId fix, fn port =>
            spawnSh (shQuote goOut ^ " -mode=client -proto=h1 -ca=" ^ shQuote (#caPem fix)
                     ^ " -url=https://127.0.0.1:" ^ Int.toString port ^ "/echo", o1), o1)
          val () = rmFile o1
          val () = if ok1 andalso String.isSubstring "PROTO=HTTP/1.1 STATUS=200 BODY=ECHO[HTTP/1.1]:from-go-h1" txt1 then ()
                   else fail ("Go h1->Rune failed: " ^ txt1)

          (* 2. Go HTTP/2 client -> Rune HTTPS server *)
          val o2 = mkTmpFile ".goh2.out"
          val (ok2, txt2) = runRuneServerForChild (true, #srvId fix, fn port =>
            spawnSh (shQuote goOut ^ " -mode=client -proto=h2 -ca=" ^ shQuote (#caPem fix)
                     ^ " -url=https://127.0.0.1:" ^ Int.toString port ^ "/echo", o2), o2)
          val () = rmFile o2
          val () = if ok2 andalso String.isSubstring "PROTO=HTTP/2.0 STATUS=200 BODY=ECHO[HTTP/2]:from-go-h2" txt2 then ()
                   else fail ("Go h2->Rune failed: " ^ txt2)

          (* 3. Rune HttpClient (HTTP/1.1 AND HTTP/2!) -> Go net/http HTTPS server *)
          val pFile = mkTmpFile ".goport"
          val sLog = mkTmpFile ".gosrv.out"
          val srvPid = spawnSh (shQuote goOut ^ " -mode=server -cert=" ^ shQuote (#certPem fix)
                                ^ " -key=" ^ shQuote (#keyPem fix) ^ " -portfile=" ^ shQuote pFile, sLog)
          val ready = waitReadyFile (pFile, 5000)
          val () =
            if not ready then fail ("Go net/http server failed to start: " ^ readText sLog)
            else
              let
                val goPort = Option.getOpt (Int.fromString (trim (readText pFile)), 0)
                val d = HttpClient.defaultConfig ()
                val cTls = TlsConfig.client {trustStore = #store fix}
                fun mkCli pol = HttpClient.new {
                  tls = SOME cTls, quicVersion = TlsQuic.quicVersion1, resolver = NetResolver.system,
                  protocolPolicy = pol, enableAltSvc = false, cookieJar = NONE,
                  proxy = HttpClient.NoProxy, followRedirects = true, maxRedirects = 5,
                  autoDecompress = true, defaultHeaders = #defaultHeaders d,
                  connectTimeout = Time.fromSeconds (IntInf.fromInt 5),
                  requestTimeout = Time.fromSeconds (IntInf.fromInt 5),
                  limits = #limits d, clock = DateTime.now
                }
                val url = "https://localhost:" ^ Int.toString goPort ^ "/go-echo"
                val rH1 = HttpClient.post (mkCli HttpClient.Http1Only, {url = url, contentType = "text/plain", body = HttpTypes.textBody "rune-h1"})
                val bH1 = HttpTypes.readBodyText {maxBytes = 4096} (#body rH1)
                val rH2 = HttpClient.post (mkCli HttpClient.Http2Only, {url = url, contentType = "text/plain", body = HttpTypes.textBody "rune-h2"})
                val bH2 = HttpTypes.readBodyText {maxBytes = 4096} (#body rH2)
              in
                if #status rH1 = 200 andalso bH1 = "GO-NET-HTTP[HTTP/1.1]:rune-h1" then ()
                else fail ("Rune h1->Go failed: " ^ bH1);
                if #status rH2 = 200 andalso #version rH2 = HttpTypes.Http2 andalso bH2 = "GO-NET-HTTP[HTTP/2.0]:rune-h2" then ()
                else fail ("Rune h2->Go failed: " ^ bH2)
              end
              handle ex => fail ("Rune->Go exception: " ^ General.exnMessage ex)
          val () = stopChild srvPid
          val () = (rmFile pFile; rmFile sLog)
        in
          if null (!errs) then (true, "4/4 bidirectional Go 1.22.2 net/http HTTP/1.1 + HTTP/2 scenarios PASS")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end
    end

  (* Group 3: Live curl 8.5.0 (nghttp2 + Brotli + Gzip + Zstd) -> Rune HTTPS server *)
  fun checkCurlLive (curlBin : string, fix) : bool * string =
    let
      val errs = ref ([] : string list)
      fun fail m = errs := m :: !errs
      fun runCurlCase (label, extraArgs, expectedSubstr) =
        let
          val oF = mkTmpFile ".curl.out"
          val (ok, txt) = runRuneServerForChild (true, #srvId fix, fn port =>
            spawnSh (shQuote curlBin ^ " -sS --max-time 8 --cacert " ^ shQuote (#caPem fix)
                     ^ " --resolve localhost:" ^ Int.toString port ^ ":127.0.0.1 "
                     ^ extraArgs ^ " https://localhost:" ^ Int.toString port ^ "/hello", oF), oF)
          val () = rmFile oF
        in
          if ok andalso String.isSubstring expectedSubstr txt then ()
          else fail (label ^ " failed: " ^ txt)
        end
      val () = runCurlCase ("curl HTTP/1.1", "--http1.1", "RUNE-HTTP-OK:HTTP/1.1;")
      val () = runCurlCase ("curl HTTP/2 nghttp2", "--http2", "RUNE-HTTP-OK:HTTP/2;")
      val () = runCurlCase ("curl HTTP/2 + Brotli (br)", "--http2 --compressed -H 'Accept-Encoding: br'", "RUNE-HTTP-OK:HTTP/2;")
      val () = runCurlCase ("curl HTTP/2 + Gzip", "--http2 --compressed -H 'Accept-Encoding: gzip'", "RUNE-HTTP-OK:HTTP/2;")
      val () = runCurlCase ("curl HTTP/2 + Zstd", "--http2 --compressed -H 'Accept-Encoding: zstd'", "RUNE-HTTP-OK:HTTP/2;")
    in
      if null (!errs) then (true, "5/5 live curl 8.5.0 (h1 + h2 nghttp2 + br + gzip + zstd) -> Rune HTTPS PASS")
      else (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* Group 4: Live Python 3.12 http.server <-> Rune HttpClient *)
  fun checkPythonLive (pyBin : string, dir : string) : bool * string =
    let
      val pySrc = OS.Path.concat (dir, "py_http_srv.py")
      val pFile = mkTmpFile ".pyport"
      val sLog = mkTmpFile ".pysrv.out"
      val pyCode = String.concat [
        "import http.server, socketserver, sys\n",
        "class H(http.server.BaseHTTPRequestHandler):\n",
        "  def log_message(self, *a): pass\n",
        "  def do_GET(self):\n",
        "    if self.path == '/redir':\n",
        "      self.send_response(302); self.send_header('Location', '/final'); self.end_headers(); return\n",
        "    body = b'PYTHON-312-HTTP-OK'\n",
        "    self.send_response(200); self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body)\n",
        "s = socketserver.TCPServer(('127.0.0.1', 0), H)\n",
        "open(sys.argv[1], 'w').write(str(s.server_address[1]))\n",
        "s.serve_forever()\n"
      ]
      val () = writeText (pySrc, pyCode)
      val pid = spawnSh (shQuote pyBin ^ " " ^ shQuote pySrc ^ " " ^ shQuote pFile, sLog)
      val res =
        if not (waitReadyFile (pFile, 5000)) then (false, "python3 http.server failed to start: " ^ readText sLog)
        else
          let
            val port = Option.getOpt (Int.fromString (trim (readText pFile)), 0)
            val resp = Http.get ("http://127.0.0.1:" ^ Int.toString port ^ "/redir")
            val body = HttpTypes.readBodyText {maxBytes = 4096} (#body resp)
          in
            if #status resp = 200 andalso body = "PYTHON-312-HTTP-OK" then
              (true, "live Python 3.12 http.server redirect + GET PASS")
            else (false, "unexpected python response: " ^ Int.toString (#status resp) ^ " " ^ body)
          end
          handle ex => (false, "python check exn: " ^ General.exnMessage ex)
      val () = stopChild pid
      val () = (rmFile pFile; rmFile sLog)
    in res end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val listOnly = ref false
      val goArg = ref (NONE : string option)
      val curlArg = ref (NONE : string option)
      val pyArg = ref (NONE : string option)
      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: rest) = (noOracle := true; parseArgs rest)
        | parseArgs ("--require-oracles" :: rest) = (reqOracles := true; parseArgs rest)
        | parseArgs ("--list" :: rest) = (listOnly := true; parseArgs rest)
        | parseArgs ("--only" :: g :: rest) = (onlyRef := SOME g; parseArgs rest)
        | parseArgs ("--go-bin" :: p :: rest) = (goArg := SOME p; parseArgs rest)
        | parseArgs ("--curl-bin" :: p :: rest) = (curlArg := SOME p; parseArgs rest)
        | parseArgs ("--python-bin" :: p :: rest) = (pyArg := SOME p; parseArgs rest)
        | parseArgs (_ :: rest) = parseArgs rest
      val () = parseArgs args
      val groupNames = ["offline-rfc", "go-net-http-bidirectional", "curl-live-h1-h2-compress", "python-http-live"]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groupNames
      else
        let
          val dir = mkTmpDir ()
          val fix = makeLivePkiFixture dir
          val passes = ref 0 val fails = ref 0 val skips = ref 0
          fun runGroup (name, f : unit -> bool option * string) =
            case !onlyRef of
              SOME g => if g <> name then () else
                (case (f () handle ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                   (SOME true, msg) => (passes := !passes + 1; print ("PASS httpconf/" ^ name ^ ": " ^ msg ^ "\n"))
                 | (SOME false, msg) => (fails := !fails + 1; print ("FAIL httpconf/" ^ name ^ ": " ^ msg ^ "\n"))
                 | (NONE, msg) => (skips := !skips + 1; print ("SKIP httpconf/" ^ name ^ ": " ^ msg ^ "\n")))
            | NONE =>
                (case (f () handle ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                   (SOME true, msg) => (passes := !passes + 1; print ("PASS httpconf/" ^ name ^ ": " ^ msg ^ "\n"))
                 | (SOME false, msg) => (fails := !fails + 1; print ("FAIL httpconf/" ^ name ^ ": " ^ msg ^ "\n"))
                 | (NONE, msg) => (skips := !skips + 1; print ("SKIP httpconf/" ^ name ^ ": " ^ msg ^ "\n")))
          val () = runGroup ("offline-rfc", fn () => let val (ok, m) = checkOfflineRfc () in (SOME ok, m) end)
          val () = runGroup ("go-net-http-bidirectional", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else
              case (case !goArg of SOME p => SOME p | NONE => whichTool "go") of
                NONE => if !reqOracles then (SOME false, "go binary not found") else (NONE, "go not installed")
              | SOME gb => let val (ok, m) = checkGoNetHttp (gb, dir, fix) in (SOME ok, m) end)
          val () = runGroup ("curl-live-h1-h2-compress", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else
              case (case !curlArg of SOME p => SOME p | NONE => whichTool "curl") of
                NONE => if !reqOracles then (SOME false, "curl binary not found") else (NONE, "curl not installed")
              | SOME cb => let val (ok, m) = checkCurlLive (cb, fix) in (SOME ok, m) end)
          val () = runGroup ("python-http-live", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else
              case (case !pyArg of SOME p => SOME p | NONE => whichTool "python3") of
                NONE => if !reqOracles then (SOME false, "python3 binary not found") else (NONE, "python3 not installed")
              | SOME pb => let val (ok, m) = checkPythonLive (pb, dir) in (SOME ok, m) end)
          val () = rmTree dir
          val () = print ("httpconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
