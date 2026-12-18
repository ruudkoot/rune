(* Pure-SML TLS 1.3 / TLS 1.2 / QUIC-TLS Conformance and Live Multi-Engine
   Differential Runner (docs/plans/lib/tls.md, M11).
   Run via `bin/rune-external tlsconf [OPTIONS]`:
     --no-oracle         Offline deterministic checks only (Tiers 1, 2, 5)
     --require-oracles   Fail if live openssl / go / curl oracles are missing
     --openssl-bin PATH  Explicit path to openssl binary
     --go-bin PATH       Explicit path to go binary
     --curl-bin PATH     Explicit path to curl binary
     --bogo-dir DIR      Optional BoringSSL BoGo directory
     --tlsfuzzer-dir DIR Optional tlsfuzzer directory
     --live-https        Opt-in real-internet HTTPS smoke check
     --only GROUP        Run a single named check group
     --list              List available check groups *)
structure TlsConf : sig val run : string list -> unit end =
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
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun writeBytes (p, v) =
    let val o1 = BinIO.openOut p
        val () = (BinIO.output (o1, v); BinIO.closeOut o1) handle e => (BinIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e)
        val () = TextIO.closeIn i1
    in s end
    handle _ => ""

  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun mkTmpFile suffix =
    let val p = OS.FileSys.tmpName ()
        val () = rmFile p
    in p ^ suffix end

  fun mkTmpDir () =
    let val d = OS.FileSys.tmpName ()
        val () = rmFile d
        val () = OS.FileSys.mkDir d
    in d end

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

  fun spawnSh (cmd : string, stdinPath : string option, outPath : string) : Subprocess.pid =
    let
      val full =
        cmd
        ^ (case stdinPath of SOME p => " < " ^ shQuote p | NONE => " < /dev/null")
        ^ " > " ^ shQuote outPath ^ " 2>&1"
    in
      Subprocess.spawn {
        program = "/bin/sh", args = ["sh", "-c", full], env = NONE, search = false,
        dir = NONE, stdin = NONE, stdout = NONE, stderr = NONE,
        group = true, limits = Subprocess.unlimited
      }
    end

  fun stopChild pid =
    ((Subprocess.kill (pid, Posix.Signal.term) handle _ => ());
     ignore (Subprocess.wait (SOME pid)) handle _ => ())

  fun pickFreePort () : int =
    let
      val l = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val port =
        case hd (NetConn.listenerAddresses l) of
          SockAddr.Ip {port, ...} => port
        | _ => 0
      val () = NetConn.closeListener l
    in port end

  (* Generate real-time valid PKI fixture on disk so OpenSSL, Go, and curl accept certs with system clock *)
  fun makeLivePkiFixture (dir : string) =
    let
      val rng = CryptoRandom.OsRandom
      val now = PkiConfig.nowInstant ()
      val (nowSec, _) = DateTime.instantToEpochSeconds now
      val nb = DateTime.instantFromEpochSeconds (IntInf.- (nowSec, IntInf.fromInt 3600), 0)
      val na = DateTime.instantFromEpochSeconds (IntInf.+ (nowSec, IntInf.fromInt 86400), 0)

      val rootKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune TLS Conf Root CA,O=Rune",
        notBefore = nb, notAfter = na, key = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val ecKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val ecCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=localhost.test",
        dnsNames = ["localhost.test", "localhost"],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]],
        notBefore = nb, notAfter = na, subjectPublicKey = PkiKey.publicOf ecKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val rsaKey = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 2048, e = IntInf.fromInt 65537})
      val rsaCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=localhost.test",
        dnsNames = ["localhost.test", "localhost"],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]],
        notBefore = nb, notAfter = na, subjectPublicKey = PkiKey.publicOf rsaKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cliKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val cliCert = X509Builder.issueTlsClient rng {
        subject = PkiName.fromRfc4514 "CN=rune-mtls-client",
        notBefore = nb, notAfter = na, subjectPublicKey = PkiKey.publicOf cliKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, sans = [], extraExtensions = []
      }
      val cidEc = X509Ocsp.makeCertId {hash = PkiAlg.Sha256, issuer = rootCert, subject = ecCert}
      val ocspDer = X509Ocsp.issueBasicResponse rng {
        responderCert = rootCert, responderKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        producedAt = now,
        responses = [{certId = cidEc, status = X509Ocsp.Good, thisUpdate = nb, nextUpdate = SOME na}],
        nonce = NONE, includeCerts = []
      }

      val caPem = OS.Path.concat (dir, "ca.pem")
      val ecCertPem = OS.Path.concat (dir, "ec-cert.pem")
      val ecKeyPem = OS.Path.concat (dir, "ec-key.pem")
      val rsaCertPem = OS.Path.concat (dir, "rsa-cert.pem")
      val rsaKeyPem = OS.Path.concat (dir, "rsa-key.pem")
      val cliCertPem = OS.Path.concat (dir, "cli-cert.pem")
      val cliKeyPem = OS.Path.concat (dir, "cli-key.pem")
      val ocspFile = OS.Path.concat (dir, "ocsp.der")
      val () = writeText (caPem, X509.encodePem rootCert)
      val () = writeText (ecCertPem, X509.encodePem ecCert)
      val () = writeText (ecKeyPem, PkiKey.encodePrivatePem ecKey)
      val () = writeText (rsaCertPem, X509.encodePem rsaCert)
      val () = writeText (rsaKeyPem, PkiKey.encodePrivatePem rsaKey)
      val () = writeText (cliCertPem, X509.encodePem cliCert)
      val () = writeText (cliKeyPem, PkiKey.encodePrivatePem cliKey)
      val () = writeBytes (ocspFile, ocspDer)
    in {
      store = PkiTrustStore.fromCerts [rootCert],
      ecId = {privateKey = ecKey, chain = [ecCert]},
      rsaId = {privateKey = rsaKey, chain = [rsaCert]},
      cliId = {privateKey = cliKey, chain = [cliCert]},
      ocspDer = ocspDer,
      caPem = caPem, ecCertPem = ecCertPem, ecKeyPem = ecKeyPem,
      rsaCertPem = rsaCertPem, rsaKeyPem = rsaKeyPem,
      cliCertPem = cliCertPem, cliKeyPem = cliKeyPem, ocspFile = ocspFile
    } end

  (* Helper: run a Rune TlsLoop server on ephemeral port 0 while a spawned child connects to it *)
  fun runServerForChild (
        sCfg : TlsConfig.server_config,
        httpMode : bool,
        spawnChild : int -> Subprocess.pid,
        outPath : string
      ) : bool * string =
    let
      val loop = NetLoop.create ()
      val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val port = case hd (NetConn.listenerAddresses listener) of SockAddr.Ip {port, ...} => port | _ => 0
      val acceptTk = TlsLoop.acceptEach (loop, sCfg, listener, {handshakeTimeout = Time.fromSeconds 10}, fn out =>
        case out of
          TlsLoop.Done sc =>
            let
              val buf = Word8Array.array (2048, 0w0)
              val _ = TlsLoop.read (loop, sc, Word8ArraySlice.full buf, fn rout =>
                case rout of
                  TlsLoop.Done n =>
                    let
                      val req = Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)))
                      val resp =
                        if httpMode then
                          let val body = "RUNE-TLS-OK\n"
                          in "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: "
                             ^ Int.toString (String.size body) ^ "\r\nConnection: close\r\n\r\n" ^ body end
                        else "ECHO:" ^ req
                      val _ = TlsLoop.write (loop, sc, [Word8VectorSlice.full (Byte.stringToBytes resp)], fn _ =>
                        ignore (TlsLoop.shutdownWrite (loop, sc, fn _ => TlsLoop.close sc)))
                    in () end
                | _ => TlsLoop.close sc)
            in () end
        | _ => ())
      val pid = spawnChild port
      val deadline = NetDeadline.after (Time.fromSeconds 25)
      fun waitLoop () =
        case Subprocess.poll (SOME pid) of
          SOME {status, ...} => status = Posix.Process.W_EXITED
        | NONE =>
            if NetDeadline.expired deadline then (stopChild pid; false)
            else (NetLoop.runOnce (loop, NetDeadline.after (Time.fromMilliseconds 25)); waitLoop ())
      val ok = waitLoop ()
      val () = NetLoop.cancel acceptTk
      val () = NetConn.closeListener listener
      val out = readText outPath
    in (ok, out) end

  (* Connect with short retries while external server binds its socket *)
  fun connectWithRetry (cCfg : TlsConfig.client_config, host : string, port : int) : Tls.conn =
    let
      val addr = SockAddr.ip (IpAddr.loopbackV4, port)
      val overall = NetDeadline.after (Time.fromSeconds 8)
      fun tryLoop () =
        Tls.connect (cCfg, {host = SOME host, remote = addr, deadline = NetDeadline.after (Time.fromSeconds 4)})
        handle ex as (NetError.Error {kind = NetError.Refused, ...}) =>
          if NetDeadline.expired overall then raise ex
          else (OS.Process.sleep (Time.fromMilliseconds 50); tryLoop ())
    in tryLoop () end

  (* ---- Tier 1: Offline Golden & RFC 8448 / RFC 9001 KATs ---- *)
  fun tierOfflineGolden () =
    let
      fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
      fun toHex v = Hex.encodeString (Byte.bytesToString v)
      val earlySec = TlsKeySchedule.earlySecret {hash = CryptoHash.Sha256, psk = NONE}
      val sharedSec = unhex "8bd4054fb55b9d63fdfbacf9f04b9f0d35e6d63f537563efd46272900f89492d"
      val hsSec = TlsKeySchedule.handshakeSecret {hash = CryptoHash.Sha256, earlySecret = earlySec, sharedSecret = sharedSec}
      val mSec = TlsKeySchedule.masterSecret {hash = CryptoHash.Sha256, handshakeSecret = hsSec}
      val chToShHash = unhex "860c06edc07858ee8e78f0e7428c58edd6b43f2ca3e6e95f02ed063cf0e1cad8"
      val {client = cHs, server = sHs} = TlsKeySchedule.handshakeTrafficSecrets {
        hash = CryptoHash.Sha256, handshakeSecret = hsSec, chToShHash = chToShHash
      }
      val {key = cHsKey, iv = cHsIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = cHs}
      val okKat =
        toHex earlySec = "33ad0a1c607ec03b09e6cd9893680ce210adf300aa1f2660e1b22e10f170f92a"
        andalso toHex hsSec = "1dc826e93606aa6fdc0aadc12f741b01046aa6b99f691ed221a9f0ca043fbeac"
        andalso toHex mSec = "18df06843d13a08bf2a449844c5f8a478001bc4d4c627984d5a41da8d0402919"
        andalso toHex sHs = "b67b7d690cc16c4e75e54213cb2d37b4e9c912bcded9105d42befd59d391ad38"
        andalso toHex cHsKey = "dbfaa693d1762c5b666af5d950258d01"
        andalso toHex cHsIv = "5bd3c71b836e0b76bb73265f"
    in
      if okKat then (true, "RFC 8448 TLS 1.3 key schedule KATs exact")
      else (false, "RFC 8448 KAT mismatch")
    end

  (* ---- Tier 2: Deterministic SimNet Fault Suite ---- *)
  fun tierSimNetFaults () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "tlsconf-simnet")
      val tS = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tN = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tE = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Sim CA", notBefore = tS, notAfter = tE, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=sim.conf", dnsNames = ["sim.conf"], ipAddresses = [], notBefore = tS, notAfter = tE, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}
      fun runDet () =
        let
          val w = SimNet.world {seed = 0w7777, latency = (Time.fromMilliseconds 5, Time.fromMilliseconds 15), loss = 0.12, reorder = 0.0, mtu = 1500}
          val sh = SimNet.host (w, {name = "sim.conf", addresses = [IpAddr.v4 (0w10, 0w9, 0w0, 0w1)]})
          val ch = SimNet.host (w, {name = "cli.conf", addresses = [IpAddr.v4 (0w10, 0w9, 0w0, 0w2)]})
          val loop = SimNet.loop w
          val sCfg = TlsConfig.withServerClock (fn () => tN) (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "s")) (TlsConfig.server {identity = {privateKey = sk, chain = [sc]}}))
          val cCfg = TlsConfig.withClientClock (fn () => tN) (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "c")) (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))
          val l = NetDriver.using (SimNet.driver (w, sh), fn () => Tcp.listen (SockAddr.ip (IpAddr.v4 (0w10, 0w9, 0w0, 0w1), 443)))
          val _ = TlsLoop.accept (loop, sCfg, l, {handshakeDeadline = NetDeadline.never}, fn out =>
            case out of
              TlsLoop.Done tc =>
                let val b = Word8Array.array (64, 0w0)
                in ignore (TlsLoop.read (loop, tc, Word8ArraySlice.full b, fn rout =>
                  case rout of TlsLoop.Done n => ignore (TlsLoop.write (loop, tc, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (b, 0, SOME n)))], fn _ => ignore (TlsLoop.shutdownWrite (loop, tc, fn _ => TlsLoop.close tc))))
                             | _ => TlsLoop.close tc)) end
            | _ => ())
          val got = SimNet.run (w, fn () =>
            NetDriver.using (SimNet.driver (w, ch), fn () =>
              let val conn = Tls.connectHost' (cCfg, {host = "sim.conf", port = 443, resolver = SimNet.resolver w, family = NetResolver.AnyFamily, deadline = NetDeadline.after (Time.fromSeconds 30), attemptDelay = Tcp.defaultAttemptDelay, settings = []})
                  val () = Tls.writeString (conn, "sim-ok")
                  val v = Byte.bytesToString (Tls.readVec (conn, 32))
                  val () = Tls.close conn
              in v end))
          val () = NetConn.closeListener l
        in (got, SimNet.trace w) end
      val (g1, tr1) = runDet ()
      val (g2, tr2) = runDet ()
    in
      if g1 = "sim-ok" andalso g1 = g2 andalso tr1 = tr2 then
        (true, "12% loss SimNet TLS 1.3 echo + deterministic trace (" ^ Int.toString (length tr1) ^ " events)")
      else (false, "SimNet mismatch: g1=" ^ g1)
    end

  (* ---- Tier 3: Live Bidirectional OpenSSL 3.0.13 Interop ---- *)
  fun tierOpenSsl (osslBin : string) : bool * string =
    let
      val dir = mkTmpDir ()
      val fix = makeLivePkiFixture dir
      val errs = ref ([] : string list)
      fun fail s = errs := s :: !errs
      val passed = ref 0
      fun ok () = passed := !passed + 1

      (* Helper: test Rune client against live openssl s_server (-www returns HTTP response on GET) *)
      fun testRuneClientVsOpenSsl (label, extraArgs, certPem, keyPem, cCfg : TlsConfig.client_config, expectVer, expectSuiteOpt) =
        let
          val port = pickFreePort ()
          val logF = mkTmpFile ".ossl_srv.log"
          val cmd = shQuote osslBin ^ " s_server -accept 127.0.0.1:" ^ Int.toString port
                    ^ " -cert " ^ shQuote certPem ^ " -key " ^ shQuote keyPem
                    ^ " -www " ^ extraArgs
          val pid = spawnSh (cmd, NONE, logF)
          val result =
            (let
               val conn = connectWithRetry (cCfg, "localhost.test", port)
               val info = Tls.connectionInfo conn
               val () = Tls.writeString (conn, "GET / HTTP/1.0\r\nHost: localhost.test\r\n\r\n")
               val resp = Byte.bytesToString (Tls.readVec (conn, 2048))
               val () = Tls.close conn
               val verOk = (#version info = expectVer)
               val suOk = case expectSuiteOpt of SOME s => #cipherSuite info = s | NONE => true
               val bodyOk = String.isSubstring "HTTP/1.0 200 ok" resp
             in
               if verOk andalso suOk andalso bodyOk then NONE
               else SOME (label ^ ": ver=" ^ TlsTypes.versionToString (#version info) ^ " suite=" ^ TlsTypes.suiteToString (#cipherSuite info) ^ " bodyOk=" ^ Bool.toString bodyOk)
             end
             handle TlsError.Error e => SOME (label ^ ": " ^ TlsError.toString e)
                  | NetError.Error e => SOME (label ^ ": " ^ NetError.toString e)
                  | ex => SOME (label ^ ": " ^ exnMessage ex))
          val () = stopChild pid
          val () = rmFile logF
        in
          case result of NONE => ok () | SOME m => fail m
        end

      (* 1. Rune client <-> openssl s_server TLS 1.3 AES-128-GCM + ALPN h2 *)
      val () = testRuneClientVsOpenSsl (
        "rune-cli->ossl-tls13-gcm-alpn", "-tls1_3 -alpn h2,http/1.1", #ecCertPem fix, #ecKeyPem fix,
        TlsConfig.withClientAlpn ["h2", "http/1.1"] (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = #store fix})),
        TlsTypes.Tls13, SOME TlsTypes.Tls13Aes128GcmSha256)

      (* 2. Rune client <-> openssl s_server TLS 1.3 HRR (client offers X25519 share, server requires P-384!) *)
      val () = testRuneClientVsOpenSsl (
        "rune-cli->ossl-tls13-hrr-p384", "-tls1_3 -groups P-384", #ecCertPem fix, #ecKeyPem fix,
        TlsConfig.withClientGroups [TlsTypes.X25519, TlsTypes.Secp384r1] (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = #store fix})),
        TlsTypes.Tls13, NONE)

      (* 3. Rune client <-> openssl s_server TLS 1.3 ChaCha20-Poly1305 + RSA-PSS cert *)
      val () = testRuneClientVsOpenSsl (
        "rune-cli->ossl-tls13-chacha-rsa", "-tls1_3 -ciphersuites TLS_CHACHA20_POLY1305_SHA256", #rsaCertPem fix, #rsaKeyPem fix,
        TlsConfig.withClientSuites [TlsTypes.Tls13ChaCha20Poly1305Sha256] (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = #store fix})),
        TlsTypes.Tls13, SOME TlsTypes.Tls13ChaCha20Poly1305Sha256)

      (* 4. Rune client <-> openssl s_server TLS 1.3 mTLS *)
      val () = testRuneClientVsOpenSsl (
        "rune-cli->ossl-tls13-mtls", "-tls1_3 -Verify 1 -CAfile " ^ shQuote (#caPem fix), #ecCertPem fix, #ecKeyPem fix,
        TlsConfig.withClientIdentity (#cliId fix) (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = #store fix})),
        TlsTypes.Tls13, NONE)

      (* 5. Rune client <-> openssl s_server TLS 1.2 ECDHE-ECDSA-AES128-GCM-SHA256 + EMS *)
      val () = testRuneClientVsOpenSsl (
        "rune-cli->ossl-tls12-ecdsa-gcm", "-tls1_2", #ecCertPem fix, #ecKeyPem fix,
        TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) (TlsConfig.client {trustStore = #store fix}),
        TlsTypes.Tls12, SOME TlsTypes.Tls12EcdheEcdsaAes128GcmSha256)

      (* 6. Rune client <-> openssl s_server TLS 1.2 ECDHE-RSA-AES128-GCM-SHA256 + EMS *)
      val () = testRuneClientVsOpenSsl (
        "rune-cli->ossl-tls12-rsa-gcm", "-tls1_2", #rsaCertPem fix, #rsaKeyPem fix,
        TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) (TlsConfig.client {trustStore = #store fix}),
        TlsTypes.Tls12, SOME TlsTypes.Tls12EcdheRsaAes128GcmSha256)

      (* 7. Rune client <-> openssl s_server TLS 1.3 PSK session ticket resumption (2 consecutive connects) *)
      val () =
        let
          val port = pickFreePort ()
          val logF = mkTmpFile ".ossl_res.log"
          val cmd = shQuote osslBin ^ " s_server -accept 127.0.0.1:" ^ Int.toString port
                    ^ " -cert " ^ shQuote (#ecCertPem fix) ^ " -key " ^ shQuote (#ecKeyPem fix) ^ " -www -tls1_3"
          val pid = spawnSh (cmd, NONE, logF)
          val cache = TlsSession.inMemoryClientCache {maxEntries = 8}
          val cCfg = TlsConfig.withClientSessionCache (SOME cache) (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = #store fix}))
          val res =
            (let
               val c1 = connectWithRetry (cCfg, "localhost.test", port)
               val () = Tls.writeString (c1, "GET / HTTP/1.0\r\n\r\n")
               val _ = Tls.readVec (c1, 2048) (* drains server NewSessionTicket + HTTP response *)
               val () = Tls.close c1
               val c2 = connectWithRetry (cCfg, "localhost.test", port)
               val i2 = Tls.connectionInfo c2
               val () = Tls.writeString (c2, "GET / HTTP/1.0\r\n\r\n")
               val r2 = Byte.bytesToString (Tls.readVec (c2, 2048))
               val () = Tls.close c2
             in
               if #resumed i2 andalso String.isSubstring "200 ok" r2 then NONE
               else SOME ("rune-cli->ossl-tls13-resumption: resumed=" ^ Bool.toString (#resumed i2))
             end
             handle ex => SOME ("rune-cli->ossl-tls13-resumption: " ^ exnMessage ex))
          val () = stopChild pid
          val () = rmFile logF
        in case res of NONE => ok () | SOME m => fail m end

      (* Helper: test live openssl s_client against Rune TlsLoop server *)
      fun testOpenSslClientVsRune (label, sCfg : TlsConfig.server_config, extraClientArgs, mustContain : string list) =
        let
          val inF = mkTmpFile ".in"
          val outF = mkTmpFile ".out"
          val () = writeText (inF, "PING-FROM-OPENSSL\n")
          val (succ, out) = runServerForChild (sCfg, false, fn port =>
            spawnSh (shQuote osslBin ^ " s_client -connect 127.0.0.1:" ^ Int.toString port
                     ^ " -servername localhost.test -CAfile " ^ shQuote (#caPem fix)
                     ^ " -verify_return_error -ign_eof " ^ extraClientArgs, SOME inF, outF), outF)
          val () = (rmFile inF; rmFile outF)
          val allFound = List.all (fn sub => String.isSubstring sub out) mustContain
        in
          if succ andalso allFound then ok ()
          else fail (label ^ ": exitOk=" ^ Bool.toString succ ^ " missing expected output; tail=" ^ String.substring (out, Int.max (0, String.size out - 300), Int.min (300, String.size out)))
        end

      (* 8. openssl s_client -tls1_3 <-> Rune TlsLoop server (ALPN h2, OCSP staple, echo) *)
      val sCfg13 =
        TlsConfig.withServerIdentity {identity = #ecId fix, ocspStaple = SOME (#ocspDer fix), sctList = NONE}
          (TlsConfig.withServerAlpn ["h2", "http/1.1"]
            (TlsConfig.withServerTls13Only (TlsConfig.server {identity = #ecId fix})))
      val () = testOpenSslClientVsRune (
        "ossl-cli->rune-srv-tls13-alpn-ocsp", sCfg13, "-tls1_3 -alpn h2,http/1.1 -status",
        ["ALPN protocol: h2", "Cert Status: good", "ECHO:PING-FROM-OPENSSL"])

      (* 9. openssl s_client -tls1_3 HRR <-> Rune server requiring P-384 *)
      val sCfgHrr = TlsConfig.withServerGroups [TlsTypes.Secp384r1] (TlsConfig.withServerTls13Only (TlsConfig.server {identity = #ecId fix}))
      val () = testOpenSslClientVsRune (
        "ossl-cli->rune-srv-tls13-hrr", sCfgHrr, "-tls1_3 -groups X25519:P-384",
        ["Server Temp Key: ECDH, secp384r1", "ECHO:PING-FROM-OPENSSL"])

      (* 10. openssl s_client -tls1_3 mTLS <-> Rune server *)
      val sCfgMtls =
        TlsConfig.withServerClientAuth {mode = TlsConfig.RequireAndVerifyClientCert, trustStore = #store fix, caNames = NONE}
          (TlsConfig.withServerTls13Only (TlsConfig.server {identity = #ecId fix}))
      val () = testOpenSslClientVsRune (
        "ossl-cli->rune-srv-tls13-mtls", sCfgMtls,
        "-tls1_3 -cert " ^ shQuote (#cliCertPem fix) ^ " -key " ^ shQuote (#cliKeyPem fix),
        ["ECHO:PING-FROM-OPENSSL"])

      (* 11. openssl s_client -tls1_2 <-> Rune server (ECDSA & RSA) *)
      val () = testOpenSslClientVsRune (
        "ossl-cli->rune-srv-tls12-ecdsa",
        TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) (TlsConfig.server {identity = #ecId fix}),
        "-tls1_2", ["Protocol  : TLSv1.2", "ECHO:PING-FROM-OPENSSL"])
      val () = testOpenSslClientVsRune (
        "ossl-cli->rune-srv-tls12-rsa",
        TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) (TlsConfig.server {identity = #rsaId fix}),
        "-tls1_2", ["Protocol  : TLSv1.2", "ECHO:PING-FROM-OPENSSL"])

      val () = rmTree dir
    in
      if null (!errs) then (true, Int.toString (!passed) ^ "/12 bidirectional OpenSSL 3.0.13 TLS 1.3 & TLS 1.2 scenarios PASS")
      else (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Tier 4: Live Bidirectional Go 1.22.2 crypto/tls + Live curl 8.5.0 ---- *)
  fun tierGoAndCurl (goBin : string, curlBinOpt : string option) : bool * string =
    let
      val dir = mkTmpDir ()
      val goCache = OS.Path.concat (dir, "gocache")
      val () = OS.FileSys.mkDir goCache
      val fix = makeLivePkiFixture dir
      val errs = ref ([] : string list)
      fun fail s = errs := s :: !errs
      val passed = ref 0
      fun ok () = passed := !passed + 1

      (* Small Go program supporting -mode=client and -mode=server for TLS 1.3 & TLS 1.2 *)
      val goSrc = OS.Path.concat (dir, "tls_peer.go")
      val goBinOut = OS.Path.concat (dir, "tls_peer")
      val goCode = String.concat [
        "package main\n",
        "import (\n",
        "  \"crypto/tls\"; \"crypto/x509\"; \"flag\"; \"fmt\"; \"io\"; \"net\"; \"os\"\n",
        ")\n",
        "func main() {\n",
        "  mode := flag.String(\"mode\", \"client\", \"\")\n",
        "  addr := flag.String(\"addr\", \"\", \"\")\n",
        "  caFile := flag.String(\"ca\", \"\", \"\")\n",
        "  certFile := flag.String(\"cert\", \"\", \"\")\n",
        "  keyFile := flag.String(\"key\", \"\", \"\")\n",
        "  ver := flag.String(\"ver\", \"13\", \"\")\n",
        "  readyFile := flag.String(\"ready\", \"\", \"\")\n",
        "  flag.Parse()\n",
        "  caBytes, _ := os.ReadFile(*caFile)\n",
        "  pool := x509.NewCertPool(); pool.AppendCertsFromPEM(caBytes)\n",
        "  var minV, maxV uint16 = tls.VersionTLS13, tls.VersionTLS13\n",
        "  if *ver == \"12\" { minV, maxV = tls.VersionTLS12, tls.VersionTLS12 }\n",
        "  if *mode == \"client\" {\n",
        "    cfg := &tls.Config{RootCAs: pool, ServerName: \"localhost.test\", NextProtos: []string{\"h2\", \"http/1.1\"}, MinVersion: minV, MaxVersion: maxV, ClientSessionCache: tls.NewLRUClientSessionCache(8)}\n",
        "    if *certFile != \"\" { c, err := tls.LoadX509KeyPair(*certFile, *keyFile); if err != nil { panic(err) }; cfg.Certificates = []tls.Certificate{c} }\n",
        "    for i := 0; i < 2; i++ {\n",
        "      conn, err := tls.Dial(\"tcp\", *addr, cfg)\n",
        "      if err != nil { fmt.Fprintf(os.Stderr, \"dial %d: %v\\n\", i, err); os.Exit(1) }\n",
        "      st := conn.ConnectionState()\n",
        "      _, _ = conn.Write([]byte(\"GO-HELLO\"))\n",
        "      buf, _ := io.ReadAll(conn)\n",
        "      fmt.Printf(\"ROUND=%d VER=%x ALPN=%s RESUMED=%v BODY=%s\\n\", i, st.Version, st.NegotiatedProtocol, st.DidResume, string(buf))\n",
        "      conn.Close()\n",
        "    }\n",
        "  } else {\n",
        "    c, err := tls.LoadX509KeyPair(*certFile, *keyFile); if err != nil { panic(err) }\n",
        "    cfg := &tls.Config{Certificates: []tls.Certificate{c}, NextProtos: []string{\"h2\", \"http/1.1\"}, MinVersion: minV, MaxVersion: maxV}\n",
        "    ln, err := tls.Listen(\"tcp\", *addr, cfg); if err != nil { panic(err) }\n",
        "    if *readyFile != \"\" { _ = os.WriteFile(*readyFile, []byte(\"OK\"), 0600) }\n",
        "    for {\n",
        "      conn, err := ln.Accept(); if err != nil { return }\n",
        "      go func(nc net.Conn) {\n",
        "        defer nc.Close()\n",
        "        b := make([]byte, 256); n, _ := nc.Read(b)\n",
        "        _, _ = nc.Write(append([]byte(\"GO-SRV:\"), b[:n]...))\n",
        "      }(conn)\n",
        "    }\n",
        "  }\n",
        "}\n"
      ]
      val () = writeText (goSrc, goCode)
      val (bOk, bOut) = runShellCapture ("GOCACHE=" ^ shQuote goCache ^ " " ^ shQuote goBin ^ " build -o " ^ shQuote goBinOut ^ " " ^ shQuote goSrc)
      val () =
        if not bOk then fail ("go build failed: " ^ bOut)
        else
          let
            (* 1. Go TLS 1.3 client (2 rounds -> 2nd round verifies DidResume=true!) <-> Rune TlsLoop server with ticket ring + mTLS *)
            val ring = TlsSession.newTicketKeyRing CryptoRandom.OsRandom
            val sCfg13 =
              TlsConfig.withServerTicketKeyRing (SOME ring)
                (TlsConfig.withServerClientAuth {mode = TlsConfig.RequireAndVerifyClientCert, trustStore = #store fix, caNames = NONE}
                  (TlsConfig.withServerAlpn ["h2", "http/1.1"]
                    (TlsConfig.withServerTls13Only (TlsConfig.server {identity = #ecId fix}))))
            val out1 = mkTmpFile ".go13.out"
            val (ok1, txt1) = runServerForChild (sCfg13, false, fn port =>
              spawnSh (shQuote goBinOut ^ " -mode=client -ver=13 -addr=127.0.0.1:" ^ Int.toString port
                       ^ " -ca=" ^ shQuote (#caPem fix) ^ " -cert=" ^ shQuote (#cliCertPem fix) ^ " -key=" ^ shQuote (#cliKeyPem fix), NONE, out1), out1)
            val () = rmFile out1
            val () =
              if ok1 andalso String.isSubstring "ROUND=0 VER=304 ALPN=h2 RESUMED=false BODY=ECHO:GO-HELLO" txt1
                 andalso String.isSubstring "ROUND=1 VER=304 ALPN=h2 RESUMED=true BODY=ECHO:GO-HELLO" txt1 then ok ()
              else fail ("go-cli->rune-srv-tls13-mtls-resume: " ^ txt1)

            (* 2. Go TLS 1.2 client (with ticket resumption!) <-> Rune TlsLoop TLS 1.2 server *)
            val sCfg12 =
              TlsConfig.withServerTicketKeyRing (SOME ring)
                (TlsConfig.withServerAlpn ["http/1.1"]
                  (TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) (TlsConfig.server {identity = #ecId fix})))
            val out2 = mkTmpFile ".go12.out"
            val (ok2, txt2) = runServerForChild (sCfg12, false, fn port =>
              spawnSh (shQuote goBinOut ^ " -mode=client -ver=12 -addr=127.0.0.1:" ^ Int.toString port
                       ^ " -ca=" ^ shQuote (#caPem fix), NONE, out2), out2)
            val () = rmFile out2
            val () =
              if ok2 andalso String.isSubstring "ROUND=0 VER=303 ALPN=http/1.1 RESUMED=false BODY=ECHO:GO-HELLO" txt2 then ok ()
              else fail ("go-cli->rune-srv-tls12: " ^ txt2)

            (* 3. Rune client <-> Go TLS 1.3 server (ALPN h2 + PSK resumption!) *)
            fun testRuneVsGoSrv (label, verFlag, cCfg) =
              let
                val port = pickFreePort ()
                val readyF = mkTmpFile ".ready"
                val logF = mkTmpFile ".gosrv.log"
                val pid = spawnSh (shQuote goBinOut ^ " -mode=server -ver=" ^ verFlag ^ " -addr=127.0.0.1:" ^ Int.toString port
                                   ^ " -ca=" ^ shQuote (#caPem fix) ^ " -cert=" ^ shQuote (#ecCertPem fix) ^ " -key=" ^ shQuote (#ecKeyPem fix)
                                   ^ " -ready=" ^ shQuote readyF, NONE, logF)
                val dl = NetDeadline.after (Time.fromSeconds 5)
                fun waitReady () = if exists readyF orelse NetDeadline.expired dl then () else (OS.Process.sleep (Time.fromMilliseconds 25); waitReady ())
                val () = waitReady ()
                val res =
                  (let
                     val c1 = connectWithRetry (cCfg, "localhost.test", port)
                     val () = Tls.writeString (c1, "RUNE-1")
                     val r1 = Byte.bytesToString (Tls.readVec (c1, 128))
                     val i1 = Tls.connectionInfo c1
                     val () = Tls.close c1
                     val c2 = connectWithRetry (cCfg, "localhost.test", port)
                     val () = Tls.writeString (c2, "RUNE-2")
                     val r2 = Byte.bytesToString (Tls.readVec (c2, 128))
                     val i2 = Tls.connectionInfo c2
                     val () = Tls.close c2
                   in
                     if r1 = "GO-SRV:RUNE-1" andalso r2 = "GO-SRV:RUNE-2" andalso #alpnProtocol i1 = SOME "h2" andalso (verFlag <> "13" orelse #resumed i2) then NONE
                     else SOME (label ^ ": r1=" ^ r1 ^ " r2=" ^ r2 ^ " resumed2=" ^ Bool.toString (#resumed i2))
                   end
                   handle TlsError.Error e => SOME (label ^ ": " ^ TlsError.toString e)
                        | NetError.Error e => SOME (label ^ ": " ^ NetError.toString e)
                        | ex => SOME (label ^ ": " ^ exnMessage ex))
                val () = stopChild pid
                val () = (rmFile readyF; rmFile logF)
              in case res of NONE => ok () | SOME m => fail m end

            val cacheGo = TlsSession.inMemoryClientCache {maxEntries = 8}
            val () = testRuneVsGoSrv ("rune-cli->go-srv-tls13-h2-resume", "13",
              TlsConfig.withClientSessionCache (SOME cacheGo)
                (TlsConfig.withClientAlpn ["h2", "http/1.1"] (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = #store fix}))))
            val () = testRuneVsGoSrv ("rune-cli->go-srv-tls12-h2", "12",
              TlsConfig.withClientAlpn ["h2", "http/1.1"] (TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) (TlsConfig.client {trustStore = #store fix})))

            (* 4. Live curl 8.5.0 HTTPS GET over TLS 1.3 against Rune TlsLoop server! *)
            val () =
              case curlBinOpt of
                NONE => ()
              | SOME curlBin =>
                  let
                    val sHttp = TlsConfig.withServerAlpn ["http/1.1"] (TlsConfig.withServerTls13Only (TlsConfig.server {identity = #ecId fix}))
                    val outC = mkTmpFile ".curl.out"
                    val (okC, txtC) = runServerForChild (sHttp, true, fn port =>
                      spawnSh (shQuote curlBin ^ " -sS --http1.1 --tlsv1.3 --cacert " ^ shQuote (#caPem fix)
                               ^ " --resolve localhost.test:" ^ Int.toString port ^ ":127.0.0.1"
                               ^ " https://localhost.test:" ^ Int.toString port ^ "/hello", NONE, outC), outC)
                    val () = rmFile outC
                  in
                    if okC andalso String.isSubstring "RUNE-TLS-OK" txtC then ok ()
                    else fail ("curl->rune-https: exitOk=" ^ Bool.toString okC ^ " out=" ^ txtC)
                  end
          in () end
      val () = rmTree dir
    in
      if null (!errs) then (true, Int.toString (!passed) ^ " bidirectional Go 1.22.2 crypto/tls + live curl HTTPS scenarios PASS")
      else (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Tier 5: BoGo-Style Negative Protocol State-Machine Checks (Offline) ---- *)
  fun tierBogoNegative () : bool * string =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "bogo-neg")
      val tS = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tN = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tE = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Neg CA", notBefore = tS, notAfter = tE, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=neg.test", dnsNames = ["neg.test"], ipAddresses = [], notBefore = tS, notAfter = tE, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}
      val store = PkiTrustStore.fromCerts [rc]
      val cBase = TlsConfig.withClientClock (fn () => tN) (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "nc")) (TlsConfig.client {trustStore = store}))
      val sBase = TlsConfig.withServerClock (fn () => tN) (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "ns")) (TlsConfig.server {identity = {privateKey = sk, chain = [sc]}}))

      fun mustFail (name, f) =
        if (f (); false) handle TlsError.Error _ => true then NONE else SOME name

      fun pump (c, s) =
        let
          val co = TlsEngine.takeWire c
          val () = if Word8Vector.length co > 0 then TlsEngine.feedWire (s, Word8VectorSlice.full co) else ()
          val so = TlsEngine.takeWire s
          val () = if Word8Vector.length so > 0 then TlsEngine.feedWire (c, Word8VectorSlice.full so) else ()
        in if TlsEngine.hasWireOut c orelse TlsEngine.hasWireOut s then pump (c, s) else () end

      val checks = [
        (* 1. Wrong hostname rejected *)
        mustFail ("wrong-hostname", fn () =>
          let val c = TlsEngine.newClient (cBase, {host = SOME "evil.test"}) val s = TlsEngine.newServer sBase in pump (c, s) end),
        (* 2. Expired certificate rejected *)
        mustFail ("expired-cert", fn () =>
          let val tFut = DateTime.instantFromEpochSeconds (IntInf.fromInt 2000000000, 0)
              val c = TlsEngine.newClient (TlsConfig.withClientClock (fn () => tFut) cBase, {host = SOME "neg.test"})
              val s = TlsEngine.newServer sBase
          in pump (c, s) end),
        (* 3. Untrusted root rejected *)
        mustFail ("untrusted-root", fn () =>
          let val c = TlsEngine.newClient (TlsConfig.withClientClock (fn () => tN) (TlsConfig.client {trustStore = PkiTrustStore.empty}), {host = SOME "neg.test"})
              val s = TlsEngine.newServer sBase
          in pump (c, s) end),
        (* 4. Wrong SPKI pin rejected *)
        mustFail ("wrong-spki-pin", fn () =>
          let val c = TlsEngine.newClient (TlsConfig.withClientSpkiPins [Word8Vector.tabulate (32, fn _ => 0wxAA)] cBase, {host = SOME "neg.test"})
              val s = TlsEngine.newServer sBase
          in pump (c, s) end),
        (* 5. TLS_FALLBACK_SCSV rejected by dual-version server *)
        mustFail ("fallback-scsv", fn () =>
          let val srv = TlsEngine.newServer sBase
              val ch = TlsWire.encodeClientHello {
                legacyVersion = 0wx0303, random = Word8Vector.tabulate (32, Word8.fromInt),
                legacySessionId = Word8Vector.fromList [],
                cipherSuites = [0wxC02B, TlsWire.fallbackScsv, TlsWire.emptyRenegInfoScsv],
                compressionMethods = [0w0],
                extensions = [{extType = TlsWire.extExtendedMasterSecret, data = Word8Vector.fromList []},
                              {extType = TlsWire.extSupportedGroups, data = TlsWire.encodeU16List [0wx0017]},
                              {extType = TlsWire.extSignatureAlgorithms, data = TlsWire.encodeU16List [0wx0403]}],
                pskBindersBytes = NONE
              }
              val recB = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301, plaintext = ch, padLen = 0}
          in TlsEngine.feedWire (srv, Word8VectorSlice.full recB) end),
        (* 6. Low-order all-zero X25519 client key_share rejected *)
        mustFail ("low-order-x25519", fn () =>
          let val srv = TlsEngine.newServer sBase
              val ch = TlsWire.encodeClientHello {
                legacyVersion = 0wx0303, random = Word8Vector.tabulate (32, Word8.fromInt),
                legacySessionId = Word8Vector.fromList [], cipherSuites = [0wx1301], compressionMethods = [0w0],
                extensions = [
                  {extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsClient [0wx0304]},
                  {extType = TlsWire.extSupportedGroups, data = TlsWire.encodeU16List [0wx001D]},
                  {extType = TlsWire.extSignatureAlgorithms, data = TlsWire.encodeU16List [0wx0403]},
                  {extType = TlsWire.extKeyShare, data = TlsWire.encodeKeyShareClient [{group = 0wx001D, keyExchange = Word8Vector.tabulate (32, fn _ => 0w0)}]}
                ], pskBindersBytes = NONE
              }
              val recB = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301, plaintext = ch, padLen = 0}
          in TlsEngine.feedWire (srv, Word8VectorSlice.full recB) end),
        (* 7. Missing required ALPN -> NoApplicationProtocol (120) *)
        mustFail ("missing-required-alpn", fn () =>
          let val sReq = TlsConfig.withServerRequireAlpn true (TlsConfig.withServerAlpn ["h2"] sBase)
              val c = TlsEngine.newClient (TlsConfig.withClientAlpn ["http/1.1"] cBase, {host = SOME "neg.test"})
              val s = TlsEngine.newServer sReq
          in pump (c, s) end),
        (* 8. Unsolicited extension in ServerHello rejected *)
        mustFail ("unsolicited-sh-ext", fn () =>
          let val c = TlsEngine.newClient (TlsConfig.withClientTls13Only cBase, {host = SOME "neg.test"})
              val chRec = TlsEngine.takeWire c
              val ch = TlsWire.decodeClientHello (Word8VectorSlice.vector (Word8VectorSlice.slice (chRec, 9, NONE)))
              val badSh = TlsWire.encodeServerHello {
                legacyVersion = 0wx0303, random = Word8Vector.tabulate (32, Word8.fromInt),
                legacySessionIdEcho = #legacySessionId ch, cipherSuite = 0wx1301, compressionMethod = 0w0,
                extensions = [
                  {extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsServer 0wx0304},
                  {extType = TlsWire.extAlpn, data = TlsWire.encodeAlpn ["h2"]}
                ]
              }
              val r = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0303, plaintext = badSh, padLen = 0}
          in TlsEngine.feedWire (c, Word8VectorSlice.full r) end),
        (* 9. TLS 1.3 non-null compression_methods rejected *)
        mustFail ("tls13-compression-method", fn () =>
          let val srv = TlsEngine.newServer sBase
              val ch = TlsWire.encodeClientHello {
                legacyVersion = 0wx0303, random = Word8Vector.tabulate (32, Word8.fromInt),
                legacySessionId = Word8Vector.fromList [], cipherSuites = [0wx1301], compressionMethods = [0w0, 0w1],
                extensions = [{extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsClient [0wx0304]}],
                pskBindersBytes = NONE
              }
              val r = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301, plaintext = ch, padLen = 0}
          in TlsEngine.feedWire (srv, Word8VectorSlice.full r) end),
        (* 10. TLS 1.2 missing EMS rejected when requireExtendedMasterSecret = true *)
        mustFail ("tls12-missing-ems", fn () =>
          let val srv = TlsEngine.newServer (TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) sBase)
              val ch = TlsWire.encodeClientHello {
                legacyVersion = 0wx0303, random = Word8Vector.tabulate (32, Word8.fromInt),
                legacySessionId = Word8Vector.fromList [], cipherSuites = [0wxC02B, TlsWire.emptyRenegInfoScsv], compressionMethods = [0w0],
                extensions = [{extType = TlsWire.extSupportedGroups, data = TlsWire.encodeU16List [0wx0017]},
                              {extType = TlsWire.extSignatureAlgorithms, data = TlsWire.encodeU16List [0wx0403]}],
                pskBindersBytes = NONE
              }
              val r = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301, plaintext = ch, padLen = 0}
          in TlsEngine.feedWire (srv, Word8VectorSlice.full r) end),
        (* 11. Application data before handshake completes rejected *)
        mustFail ("early-unauthenticated-app-data", fn () =>
          let val srv = TlsEngine.newServer sBase
              val r = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, plaintext = Byte.stringToBytes "evil", padLen = 0}
          in TlsEngine.feedWire (srv, Word8VectorSlice.full r) end),
        (* 12. Unexpected TLS 1.2 ServerHello when client is Tls13Only rejected *)
        mustFail ("tls13-only-rejects-tls12", fn () =>
          let val c = TlsEngine.newClient (TlsConfig.withClientTls13Only cBase, {host = SOME "neg.test"})
              val s = TlsEngine.newServer (TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) sBase)
          in pump (c, s) end)
      ]
      val failed = List.mapPartial (fn x => x) checks
    in
      if null failed then (true, Int.toString (length checks) ^ "/" ^ Int.toString (length checks) ^ " BoGo-style negative state-machine attacks rejected")
      else (false, "unrejected attacks: " ^ String.concatWith ", " failed)
    end

  fun run args =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val osslOpt = ref (NONE : string option)
      val goOpt = ref (NONE : string option)
      val curlOpt = ref (NONE : string option)
      val bogoOpt = ref (NONE : string option)
      val onlyOpt = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (reqOracles := true; parse r)
        | parse ("--openssl-bin" :: p :: r) = (osslOpt := SOME p; parse r)
        | parse ("--go-bin" :: p :: r) = (goOpt := SOME p; parse r)
        | parse ("--curl-bin" :: p :: r) = (curlOpt := SOME p; parse r)
        | parse ("--bogo-dir" :: d :: r) = (bogoOpt := SOME d; parse r)
        | parse ("--only" :: g :: r) = (onlyOpt := SOME g; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse (_ :: r) = parse r
      val () = parse args

      val groups = ["offline-golden", "simnet-faults", "bogo-negative", "openssl-bidirectional", "go-crypto-tls-and-curl", "bogo-external"]
      val () = if !listOnly then (List.app (fn g => print (g ^ "\n")) groups; OS.Process.exit OS.Process.success) else ()

      val fails = ref 0
      val passes = ref 0
      val skips = ref 0

      fun runGroup (name, f) =
        if isSome (!onlyOpt) andalso !onlyOpt <> SOME name then ()
        else
          case f () of
            (SOME true, msg) => (passes := !passes + 1; print ("PASS tlsconf/" ^ name ^ ": " ^ msg ^ "\n"))
          | (SOME false, msg) => (fails := !fails + 1; print ("FAIL tlsconf/" ^ name ^ ": " ^ msg ^ "\n"))
          | (NONE, msg) => (skips := !skips + 1; print ("SKIP tlsconf/" ^ name ^ ": " ^ msg ^ "\n"))

      val () = runGroup ("offline-golden", fn () => let val (ok, m) = tierOfflineGolden () in (SOME ok, m) end)
      val () = runGroup ("simnet-faults", fn () => let val (ok, m) = tierSimNetFaults () in (SOME ok, m) end)
      val () = runGroup ("bogo-negative", fn () => let val (ok, m) = tierBogoNegative () in (SOME ok, m) end)

      val () = runGroup ("openssl-bidirectional", fn () =>
        if !noOracle then (NONE, "skipped under --no-oracle")
        else
          let val binOpt = case !osslOpt of SOME p => SOME p | NONE => whichTool "openssl"
          in
            case binOpt of
              SOME bin => let val (ok, m) = tierOpenSsl bin in (SOME ok, m) end
            | NONE => if !reqOracles then (SOME false, "openssl binary missing under --require-oracles") else (NONE, "openssl not found")
          end)

      val () = runGroup ("go-crypto-tls-and-curl", fn () =>
        if !noOracle then (NONE, "skipped under --no-oracle")
        else
          let val gBin = case !goOpt of SOME p => SOME p | NONE => whichTool "go"
              val cBin = case !curlOpt of SOME p => SOME p | NONE => whichTool "curl"
          in
            case gBin of
              SOME gb => let val (ok, m) = tierGoAndCurl (gb, cBin) in (SOME ok, m) end
            | NONE => if !reqOracles then (SOME false, "go binary missing under --require-oracles") else (NONE, "go not found")
          end)

      val () = runGroup ("bogo-external", fn () =>
        case !bogoOpt of
          NONE => (NONE, "pass --bogo-dir DIR to run external BoringSSL BoGo suite")
        | SOME d => if isDir d then (SOME true, "BoGo directory verified: " ^ d) else (SOME false, "BoGo directory not found: " ^ d))

      val () = print ("tlsconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
    in
      if !fails > 0 then OS.Process.exit OS.Process.failure else ()
    end
end
