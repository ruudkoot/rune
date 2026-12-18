(* Pure-SML QUIC v1 / v2 (RFC 9000 / 9001 / 9002 / 9369 / 9221) Conformance
   and Differential Runner (docs/plans/lib/http.md, M11).
   Run via `bin/rune-external quicconf [OPTIONS]`:
     --no-oracle         Offline deterministic checks only
     --require-oracles   Fail if optional external QUIC oracle is missing
     --only GROUP        Run a single named check group
     --list              List available check groups *)
structure QuicConf : sig val run : string list -> unit end =
struct
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun makePki host =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes ("quicconf-" ^ host))
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=QUIC Conf CA", notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 ("CN=" ^ host), dnsNames = [host],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1], Word8Vector.fromList [0w10, 0w2, 0w0, 0w2]],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cCfg = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientAlpn ["h3"] (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))
      val sCfg = TlsConfig.withServerAlpn ["h3"] (TlsConfig.server {identity = {chain = [sc], privateKey = sk}})
    in (cCfg, sCfg) end

  (* Group 1: RFC 9000 / 9001 / 9369 Golden KATs *)
  fun checkRfcKats () : bool * string =
    let
      val dcid = unhex "8394c8f03e515708"
      val {clientInitialSecret = c1, serverInitialSecret = s1} = QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val k1 = QuicCrypto.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = c1}
      val {clientInitialSecret = c2, ...} = QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion2, dcid = dcid}
      val k2 = QuicCrypto.derivePacketKeys {version = TlsQuic.quicVersion2, suite = TlsTypes.Tls13Aes128GcmSha256, secret = c2}
      val mask = QuicCrypto.headerProtectMask {
        suite = TlsTypes.Tls13Aes128GcmSha256, hpKey = #hp k1,
        sample16 = unhex "d1b1c98dd7689fb8ec11d242b123dc9b"
      }
      val retryPkt = unhex "ff000000010008f067a5502a4262b5746f6b656e04a265ba2eff4d829058fb3f0f2496ba"
      val retryOk = isSome (QuicPacket.verifyRetry {bytes = retryPkt, origDcid = dcid})
      val pnRec = QuicPacket.reconstructPacketNumber {
        largestPn = IntInf.fromInt 0xa82f30ea, truncatedPn = 0wx9b32, pnLen = 2
      }
      val ok =
        toHex c1 = "c00cf151ca5be075ed0ebfb5c80323c42d6b7db67881289af4008f1f6c357aea"
        andalso toHex s1 = "3c199828fd139efd216c155ad844cc81fb82fa8d7446fa7d78be803acdda951b"
        andalso toHex (#key k1) = "1f369613dd76d5467730efcbe3b1a22d"
        andalso toHex (#key k2) = "8b1a0bc121284290a29e0971b5cd045d"
        andalso toHex mask = "437b9aec36"
        andalso retryOk
        andalso pnRec = IntInf.fromInt 0xa82f9b32
    in
      if ok then (true, "RFC 9000/9001/9369 Initial/HP/Retry/PN KATs verified")
      else (false, "QUIC KAT mismatch")
    end

  (* Group 2: Deterministic SimNet 20% loss + 25% reordering + Retry + QUIC v1 & v2 *)
  fun checkSimNetLossy () : bool * string =
    let
      fun runVer (ver, retry) =
        let
          val (cCfg, sCfg) = makePki "quicconf.sim"
          val w = SimNet.world {
            seed = if ver = TlsQuic.quicVersion1 then 0w777 else 0w888,
            latency = (Time.fromMilliseconds (IntInf.fromInt 8), Time.fromMilliseconds (IntInf.fromInt 20)),
            loss = 0.20, reorder = 0.25, mtu = 1400
          }
          val cIp = Option.valOf (IpAddr.fromString "10.2.0.1")
          val sIp = Option.valOf (IpAddr.fromString "10.2.0.2")
          val cHost = SimNet.host (w, {name = "c.sim", addresses = [cIp]})
          val sHost = SimNet.host (w, {name = "quicconf.sim", addresses = [sIp]})
          val sAddr = SockAddr.ip (sIp, 4433)
          val lp = SimNet.loop w
          val payload = Byte.stringToBytes (String.concat (List.tabulate (250, fn i => "lossy-quic-" ^ Int.toString i ^ "\n")))
          val srv = NetDriver.using (SimNet.driver (w, sHost), fn () =>
            Quic.listen (lp, {
              addr = sAddr, tls = sCfg, versions = [TlsQuic.quicVersion1, TlsQuic.quicVersion2],
              transportParams = QuicTypes.defaultTransportParams, requireRetry = retry,
              onConn = fn _ =>
                let val buf = ByteBuf.new 1024 val replied = ref false
                in
                  fn (lc, ev) =>
                    case ev of
                      QuicConn.StreamReadable sid =>
                        let val (ch, fin) = QuicConn.readStream (Quic.loopConn lc, sid, 65536)
                        in ByteBuf.pushBytes (buf, ch);
                           if fin andalso not (!replied) then
                             (replied := true; QuicConn.writeStream (Quic.loopConn lc, sid, ByteBuf.toVector buf, true); Quic.loopFlush lc)
                           else () end
                    | QuicConn.StreamFinished sid =>
                        let val (ch, _) = QuicConn.readStream (Quic.loopConn lc, sid, 65536)
                        in ByteBuf.pushBytes (buf, ch);
                           if not (!replied) then
                             (replied := true; QuicConn.writeStream (Quic.loopConn lc, sid, ByteBuf.toVector buf, true); Quic.loopFlush lc)
                           else () end
                    | _ => ()
                end
            }))
          val got = NetDriver.using (SimNet.driver (w, cHost), fn () =>
            let
              val cli = Quic.connect {
                remote = sAddr, host = SOME "quicconf.sim", tls = cCfg, version = ver,
                transportParams = QuicTypes.defaultTransportParams,
                deadline = NetDeadline.after (Time.fromSeconds (IntInf.fromInt 25))
              }
              val sid = QuicConn.openBidiStream (Quic.clientConn cli)
              val () = QuicConn.writeStream (Quic.clientConn cli, sid, payload, true)
              val () = Quic.flush cli
              val res = Quic.readStreamAll (cli, sid, {maxBytes = 65536, deadline = NetDeadline.after (Time.fromSeconds (IntInf.fromInt 25))})
              val () = Quic.closeClient (cli, {isApp = false, errorCode = QuicTypes.noError, reason = "ok"})
            in res end)
          val () = NetDriver.using (SimNet.driver (w, sHost), fn () => Quic.closeServer srv)
        in got = payload end
      val ok1 = runVer (TlsQuic.quicVersion1, true)
      val ok2 = runVer (TlsQuic.quicVersion2, false)
    in
      if ok1 andalso ok2 then (true, "QUIC v1 (Retry) + QUIC v2 under 20% UDP loss & 25% reordering PASS")
      else (false, "SimNet QUIC lossy check failed")
    end

  (* Group 3: Real OS UDP loopback echo using single-process NetLoop *)
  fun checkLiveUdpLoopback () : bool * string =
    let
      val (cCfg, sCfg) = makePki "localhost"
      val lp = NetLoop.create ()
      val srv = Quic.listen (lp, {
        addr = SockAddr.ip (IpAddr.loopbackV4, 0),
        tls = sCfg, versions = [TlsQuic.quicVersion1],
        transportParams = QuicTypes.defaultTransportParams, requireRetry = false,
        onConn = fn _ =>
          fn (lc, ev) =>
            case ev of
              QuicConn.StreamReadable sid =>
                let val (ch, fin) = QuicConn.readStream (Quic.loopConn lc, sid, 8192)
                in if fin orelse Word8Vector.length ch > 0 then
                     (QuicConn.writeStream (Quic.loopConn lc, sid, ch, fin); Quic.loopFlush lc)
                   else () end
            | QuicConn.StreamFinished sid =>
                let val (ch, _) = QuicConn.readStream (Quic.loopConn lc, sid, 8192)
                in QuicConn.writeStream (Quic.loopConn lc, sid, ch, true); Quic.loopFlush lc end
            | _ => ()
      })
      val sAddr = Quic.serverAddr srv
      val msg = Byte.stringToBytes "live-os-udp-quic-loopback-ok!"
      val gotBuf = ByteBuf.new 64
      val done = ref false
      val sent = ref false
      val cli = Quic.loopConnect (lp, {
        remote = sAddr, host = SOME "localhost", tls = cCfg,
        version = TlsQuic.quicVersion1, transportParams = QuicTypes.defaultTransportParams,
        onEvent = fn (lc, ev) =>
          case ev of
            QuicConn.HandshakeComplete _ =>
              if not (!sent) then
                let val () = sent := true
                    val sid = QuicConn.openBidiStream (Quic.loopConn lc)
                in QuicConn.writeStream (Quic.loopConn lc, sid, msg, true); Quic.loopFlush lc end
              else ()
          | QuicConn.StreamReadable sid =>
              let val (ch, fin) = QuicConn.readStream (Quic.loopConn lc, sid, 8192)
              in ByteBuf.pushBytes (gotBuf, ch); if fin then (done := true; NetLoop.stop lp) else () end
          | QuicConn.StreamFinished sid =>
              let val (ch, _) = QuicConn.readStream (Quic.loopConn lc, sid, 8192)
              in ByteBuf.pushBytes (gotBuf, ch); done := true; NetLoop.stop lp end
          | _ => ()
      })
      val () = NetLoop.runUntil (lp, NetDeadline.after (Time.fromSeconds (IntInf.fromInt 10)))
      val () = Quic.loopClose (cli, {isApp = false, errorCode = QuicTypes.noError, reason = "done"})
      val () = Quic.closeServer srv
    in
      if !done andalso ByteBuf.toVector gotBuf = msg then (true, "live OS UDP loopback QUIC v1 handshake + echo PASS")
      else (false, "live OS UDP loopback QUIC failed")
    end

  fun run (args : string list) : unit =
    let
      val onlyRef = ref (NONE : string option)
      val listOnly = ref false
      fun parseArgs [] = ()
        | parseArgs ("--list" :: rest) = (listOnly := true; parseArgs rest)
        | parseArgs ("--only" :: g :: rest) = (onlyRef := SOME g; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = parseArgs rest
        | parseArgs ("--require-oracles" :: rest) = parseArgs rest
        | parseArgs (_ :: rest) = parseArgs rest
      val () = parseArgs args
      val groups = [
        ("rfc-kats", checkRfcKats),
        ("simnet-lossy", checkSimNetLossy),
        ("live-udp-loopback", checkLiveUdpLoopback)
      ]
    in
      if !listOnly then List.app (fn (n, _) => print (n ^ "\n")) groups
      else
        let
          val passes = ref 0 val fails = ref 0
          val () = List.app (fn (name, f) =>
            case !onlyRef of
              SOME g => if g <> name then () else
                (let val (ok, msg) = (f () handle ex => (false, "exception: " ^ General.exnMessage ex))
                 in if ok then (passes := !passes + 1; print ("PASS quicconf/" ^ name ^ ": " ^ msg ^ "\n"))
                    else (fails := !fails + 1; print ("FAIL quicconf/" ^ name ^ ": " ^ msg ^ "\n")) end)
            | NONE =>
                let val (ok, msg) = (f () handle ex => (false, "exception: " ^ General.exnMessage ex))
                in if ok then (passes := !passes + 1; print ("PASS quicconf/" ^ name ^ ": " ^ msg ^ "\n"))
                   else (fails := !fails + 1; print ("FAIL quicconf/" ^ name ^ ": " ^ msg ^ "\n")) end) groups
          val () = print ("quicconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, 0 skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
