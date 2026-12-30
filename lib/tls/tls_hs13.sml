(* TlsHs13: Pure sans-I/O RFC 8446 TLS 1.3 client/server handshake and
   post-handshake state machine shared by TlsEngine (TLS records) and TlsQuic
   (RFC 9001 CRYPTO frames) (docs/plans/lib/tls.md, M5). *)
structure TlsHs13 =
struct
  datatype enc_level = Initial | EarlyData | Handshake | Application

  datatype action =
      EmitHandshake of enc_level * Word8Vector.vector
    | EmitDummyCcs
    | SetWriteSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | SetReadSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | SetRecordSizeLimit of int
    | SkipRejectedEarlyData of int
    | HandshakeDone of TlsTypes.connection_info
    | EmitAlert of TlsError.alert_description

  datatype wire_mode =
      TlsMode
    | QuicMode of {localTransportParams : Word8Vector.vector}

  datatype kx_priv =
      KxX25519 of Word8Vector.vector
    | KxX448 of Word8Vector.vector
    | KxEc of Ec.curve * IntInf.int
    | KxFfdhe of Ec.ffdhe_group * IntInf.int

  type kx_pair = {
    group : TlsTypes.named_group,
    priv : kx_priv,
    pubBytes : Word8Vector.vector
  }

  (* Handover payload returned to TlsEngine when a dual-version handshake selects TLS 1.2 *)
  type tls12_client_handover = {
    clientRandom : Word8Vector.vector,
    legacySessionId : Word8Vector.vector,
    offeredSuites : TlsTypes.cipher_suite list,
    offeredGroups : TlsTypes.named_group list,
    offeredSigSchemes : TlsTypes.sig_scheme list,
    offeredSni : string option,
    offeredAlpn : string list,
    offeredTicket : TlsSession.client_ticket option,
    clientHelloFramed : Word8Vector.vector,
    transcript : TlsKeySchedule.transcript,
    serverHello : TlsWire.server_hello,
    serverHelloFramed : Word8Vector.vector
  }

  type tls12_server_handover = {
    clientHello : TlsWire.client_hello,
    clientHelloFramed : Word8Vector.vector,
    clientHelloInfo : TlsConfig.client_hello_info,
    transcript : TlsKeySchedule.transcript
  }

  datatype feed_result =
      Actions of action list
    | HandoverClientTls12 of tls12_client_handover
    | HandoverServerTls12 of tls12_server_handover

  (* ---- Key Exchange Helpers (shared with TlsHs12) ---- *)

  fun generateKx (rng : CryptoRandom.source, g : TlsTypes.named_group) : kx_pair =
    case g of
      TlsTypes.X25519 =>
        let val kp = Ec.x25519GenerateKey rng
        in {group = g, priv = KxX25519 (#privateKey kp), pubBytes = #publicKey kp} end
    | TlsTypes.X448 =>
        let val kp = Ec.x448GenerateKey rng
        in {group = g, priv = KxX448 (#privateKey kp), pubBytes = #publicKey kp} end
    | TlsTypes.Secp256r1 =>
        let val kp = Ec.generateKey rng Ec.P256
        in {group = g, priv = KxEc (Ec.P256, #d kp), pubBytes = Ec.encodePoint Ec.P256 {compressed = false} (#pub kp)} end
    | TlsTypes.Secp384r1 =>
        let val kp = Ec.generateKey rng Ec.P384
        in {group = g, priv = KxEc (Ec.P384, #d kp), pubBytes = Ec.encodePoint Ec.P384 {compressed = false} (#pub kp)} end
    | TlsTypes.Secp521r1 =>
        let val kp = Ec.generateKey rng Ec.P521
        in {group = g, priv = KxEc (Ec.P521, #d kp), pubBytes = Ec.encodePoint Ec.P521 {compressed = false} (#pub kp)} end
    | TlsTypes.Ffdhe2048 =>
        let val kp = Ec.ffdheGenerateKey rng Ec.Ffdhe2048
        in {group = g, priv = KxFfdhe (Ec.Ffdhe2048, #privateKey kp), pubBytes = #publicKeyBytes kp} end
    | TlsTypes.Ffdhe3072 =>
        let val kp = Ec.ffdheGenerateKey rng Ec.Ffdhe3072
        in {group = g, priv = KxFfdhe (Ec.Ffdhe3072, #privateKey kp), pubBytes = #publicKeyBytes kp} end
    | TlsTypes.Ffdhe4096 =>
        let val kp = Ec.ffdheGenerateKey rng Ec.Ffdhe4096
        in {group = g, priv = KxFfdhe (Ec.Ffdhe4096, #privateKey kp), pubBytes = #publicKeyBytes kp} end

  fun isAllZeroBytes (v : Word8Vector.vector) : bool =
    Word8Vector.foldl (fn (b, acc) => Word8.orb (b, acc)) 0w0 v = 0w0

  fun agreeKx (priv : kx_priv, peerPub : Word8Vector.vector) : Word8Vector.vector option =
    let
      val rawOpt =
        case priv of
          KxX25519 s =>
            if Word8Vector.length peerPub <> 32 then NONE
            else Ec.x25519 {scalar32 = s, peerPub32 = peerPub}
        | KxX448 s =>
            if Word8Vector.length peerPub <> 56 then NONE
            else Ec.x448 {scalar56 = s, peerPub56 = peerPub}
        | KxEc (c, d) =>
            let val expectedLen = 1 + 2 * Ec.coordByteLen c
            in
              if Word8Vector.length peerPub <> expectedLen orelse Word8Vector.sub (peerPub, 0) <> 0w4 then NONE
              else Ec.ecdh c {privateScalar = d, peerPublicBytes = peerPub}
            end
        | KxFfdhe (fg, d) =>
            if Word8Vector.length peerPub <> Ec.ffdheByteLen fg then NONE
            else Ec.ffdheAgree fg {privateKey = d, peerPublicBytes = peerPub}
    in
      case rawOpt of
        SOME ss => if Word8Vector.length ss = 0 orelse isAllZeroBytes ss then NONE else SOME ss
      | NONE => NONE
    end

  (* ---- Shared Helpers ---- *)

  fun alertFail (a, code, msg) = TlsError.raiseError (TlsError.LocalAlert a, code, msg)

  fun logSecret (keyLogOpt : (string -> unit) option, label, clientRandom, secret) =
    case keyLogOpt of
      NONE => ()
    | SOME f => f (TlsKeySchedule.formatKeyLogLine {label = label, clientRandom = clientRandom, secret = secret})

  (* Normalize SNI hostname: ASCII/IDNA A-label, no trailing dot; NONE for IP literals! *)
  fun sniHostFor (hostOpt : string option) : string option =
    case hostOpt of
      NONE => NONE
    | SOME raw =>
        let val t = Ascii.trim raw
        in
          if t = "" then NONE
          else
            (case PkiHost.parseHostId t of
               PkiHost.DnsName d => if d = "" orelse String.size d > 255 then NONE else SOME d
             | PkiHost.IpV4 _ => NONE
             | PkiHost.IpV6 _ => NONE)
            handle PkiConfig.PkiError _ => NONE
        end

  fun isTls13AllowedSigScheme (sc : PkiAlg.tls_sig_scheme, isRsaPssCert : bool) : bool =
    case sc of
      PkiAlg.TlsRsaPkcs1Sha256 => false (* RFC 8446 section 4.2.3: forbidden in TLS 1.3 CertificateVerify! *)
    | PkiAlg.TlsRsaPkcs1Sha384 => false
    | PkiAlg.TlsRsaPkcs1Sha512 => false
    | PkiAlg.TlsRsaPssPssSha256 => isRsaPssCert
    | PkiAlg.TlsRsaPssPssSha384 => isRsaPssCert
    | PkiAlg.TlsRsaPssPssSha512 => isRsaPssCert
    | PkiAlg.TlsRsaPssRsaeSha256 => not isRsaPssCert
    | PkiAlg.TlsRsaPssRsaeSha384 => not isRsaPssCert
    | PkiAlg.TlsRsaPssRsaeSha512 => not isRsaPssCert
    | _ => true

  fun keyMatchesTls13Scheme (priv : PkiKey.private_key, leafOpt : X509.certificate option, sc : PkiAlg.tls_sig_scheme) : bool =
    let
      val isPss = case leafOpt of SOME c => X509.isRsaPssPublicKey c | NONE => false
    in
      isTls13AllowedSigScheme (sc, isPss) andalso
      (case (priv, sc) of
         (PkiKey.PrivEd25519 _, PkiAlg.TlsEd25519) => true
       | (PkiKey.PrivEd448 _, PkiAlg.TlsEd448) => true
       | (PkiKey.PrivEc {curve = Ec.P256, ...}, PkiAlg.TlsEcdsaSecp256r1Sha256) => true
       | (PkiKey.PrivEc {curve = Ec.P384, ...}, PkiAlg.TlsEcdsaSecp384r1Sha384) => true
       | (PkiKey.PrivEc {curve = Ec.P521, ...}, PkiAlg.TlsEcdsaSecp521r1Sha512) => true
       | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssRsaeSha256) => not isPss
       | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssRsaeSha384) => not isPss
       | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssRsaeSha512) => not isPss
       | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssPssSha256) => isPss
       | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssPssSha384) => isPss
       | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssPssSha512) => isPss
       | _ => false)
    end

  fun pickTls13SigScheme (localPrefs : TlsTypes.sig_scheme list, peerCodes : Word16.word list, priv : PkiKey.private_key, leafOpt : X509.certificate option) : TlsTypes.sig_scheme option =
    let
      fun offered sc = List.exists (fn w => w = PkiAlg.tlsSchemeCode sc) peerCodes
    in
      List.find (fn sc => offered sc andalso keyMatchesTls13Scheme (priv, leafOpt, sc)) localPrefs
    end

  fun selectAlpn (cfg : TlsConfig.server_view, sniOpt : string option, offered : string list) : string option =
    if null offered then
      if #requireAlpn cfg then alertFail (TlsError.NoApplicationProtocol, "TLS-ALPN-REQ", "client offered no ALPN protocols")
      else NONE
    else
      let
        val chosen =
          case #selectAlpn cfg of
            SOME f => f {serverName = sniOpt, offered = offered}
          | NONE =>
              if null (#alpnProtocols cfg) then NONE
              else List.find (fn p => List.exists (fn o1 => o1 = p) offered) (#alpnProtocols cfg)
      in
        case chosen of
          SOME p =>
            if List.exists (fn o1 => o1 = p) offered then SOME p
            else alertFail (TlsError.InternalError, "TLS-ALPN-SEL", "selectAlpn returned protocol not offered by client")
        | NONE =>
            if #requireAlpn cfg orelse (not (null (#alpnProtocols cfg)) andalso #requireAlpn cfg) then
              alertFail (TlsError.NoApplicationProtocol, "TLS-ALPN-NONE", "no mutually supported ALPN protocol")
            else NONE
      end

  fun runClientCertVerify (cfg : TlsConfig.client_view, hostOpt : string option, chain : X509.certificate list, ocspOpt : Word8Vector.vector option, sctOpt : Word8Vector.vector option) : PkiVerify.verify_result =
    if #insecureSkipVerify cfg then
      {valid = true, verifiedChain = chain, validPolicies = [], ocspStatus = NONE, validScts = 0, errors = []}
    else
      let val now = #clock cfg ()
      in
        case #verifyCertificate cfg of
          SOME f => f {chain = chain, serverName = hostOpt, verifyTime = now, ocspResponse = ocspOpt, sctList = sctOpt, trustStore = #trustStore cfg}
        | NONE =>
            case chain of
              [] => {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
                     errors = [{kind = PkiConfig.UntrustedRoot, depth = 0, message = "empty server certificate chain"}]}
            | _ =>
                case (hostOpt, not (#allowCommonNameFallback cfg), #minRsaBits cfg = 2048,
                      null (#crls cfg), #revocationMode cfg = PkiVerify.StapledOcspOnly,
                      #pkiLimits (#limits cfg) = PkiConfig.defaultLimits) of
                  (SOME hn, true, true, true, true, true) =>
                    Pki.verifyTlsServer {
                      chain = chain, hostName = hn, trustStore = #trustStore cfg, verifyTime = now,
                      stapledOcsp = ocspOpt, tlsSctList = sctOpt, ctLogs = #ctLogs cfg,
                      requireCtScts = #requireCtScts cfg, spkiPinsSha256 = #spkiPinsSha256 cfg
                    }
                | _ =>
                    let
                      val (leaf, inters) = case chain of x :: xs => (x, xs) | [] => raise Fail "unreachable empty chain"
                    in
                      (let
                         val hostIdOpt = Option.map PkiHost.parseHostId hostOpt
                         val opts : PkiVerify.verify_options = {
                           profile = PkiVerify.WebPkiProfile,
                           verifyTime = now,
                           trustStore = #trustStore cfg,
                           intermediates = inters,
                           requiredEku = SOME PkiOid.ekuServerAuth,
                           host = hostIdOpt,
                           allowCommonNameFallback = #allowCommonNameFallback cfg,
                           minRsaBits = #minRsaBits cfg,
                           allowSha1 = false,
                           requireCtScts = #requireCtScts cfg,
                           ctLogs = #ctLogs cfg,
                           stapledOcsp = ocspOpt,
                           tlsSctList = sctOpt,
                           crls = #crls cfg,
                           revocationMode = #revocationMode cfg,
                           fetchCrl = NONE,
                           fetchOcsp = NONE,
                           spkiPinsSha256 = #spkiPinsSha256 cfg,
                           initialPolicySet = [PkiOid.anyPolicy],
                           requireExplicitPolicy = false,
                           inhibitPolicyMapping = false,
                           inhibitAnyPolicy = false,
                           limits = #pkiLimits (#limits cfg)
                         }
                       in PkiVerify.verify opts leaf end)
                      handle PkiConfig.PkiError {kind, message, ...} =>
                        {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
                         errors = [{kind = kind, depth = 0, message = message}]}
                    end
      end

  fun runServerClientCertVerify (cfg : TlsConfig.server_view, chain : X509.certificate list) : PkiVerify.verify_result =
    let val now = #clock cfg ()
    in
      case #verifyClientCertificate cfg of
        SOME f => f {chain = chain, serverName = NONE, verifyTime = now, ocspResponse = NONE, sctList = NONE, trustStore = #clientTrustStore cfg}
      | NONE =>
          case chain of
            [] => {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
                   errors = [{kind = PkiConfig.UntrustedRoot, depth = 0, message = "empty client certificate chain"}]}
          | leaf :: inters =>
              if #pkiLimits (#limits cfg) = PkiConfig.defaultLimits then
                Pki.verifyTlsClient {chain = chain, trustStore = #clientTrustStore cfg, verifyTime = now}
              else
                let
                  val opts : PkiVerify.verify_options = {
                    profile = PkiVerify.WebPkiProfile,
                    verifyTime = now,
                    trustStore = #clientTrustStore cfg,
                    intermediates = inters,
                    requiredEku = SOME PkiOid.ekuClientAuth,
                    host = NONE,
                    allowCommonNameFallback = false,
                    minRsaBits = 2048,
                    allowSha1 = false,
                    requireCtScts = 0,
                    ctLogs = [],
                    stapledOcsp = NONE,
                    tlsSctList = NONE,
                    crls = [],
                    revocationMode = PkiVerify.NoRevocation,
                    fetchCrl = NONE,
                    fetchOcsp = NONE,
                    spkiPinsSha256 = [],
                    initialPolicySet = [PkiOid.anyPolicy],
                    requireExplicitPolicy = false,
                    inhibitPolicyMapping = false,
                    inhibitAnyPolicy = false,
                    limits = #pkiLimits (#limits cfg)
                  }
                in PkiVerify.verify opts leaf end
    end

  (* ---- Client & Server State Machine ---- *)

  datatype client_stage =
      CWaitServerHello
    | CWaitEncryptedExtensions
    | CWaitCertOrCertReq
    | CWaitCertificate
    | CWaitCertVerify
    | CWaitServerFinished
    | CEstablished

  datatype server_stage =
      SWaitClientHello
    | SWaitClientHello2
    | SWaitEndOfEarlyData
    | SWaitClientCert
    | SWaitClientCertVerify
    | SWaitClientFinished
    | SEstablished

  type client_state = {
    cfg : TlsConfig.client_view,
    wireMode : wire_mode,
    hostOpt : string option,
    sniOpt : string option,
    stage : client_stage ref,
    hrrSeen : bool ref,
    clientRandom : Word8Vector.vector,
    clientHelloFramed : Word8Vector.vector,
    legacySessionId : Word8Vector.vector,
    kxList : kx_pair list ref,
    offeredTicket : TlsSession.client_ticket option ref,
    offeredEarlyData : bool ref,
    transcript : TlsKeySchedule.transcript ref,
    suite : TlsTypes.cipher_suite option ref,
    namedGroup : TlsTypes.named_group option ref,
    alpn : string option ref,
    resumed : bool ref,
    earlyDataAccepted : bool ref,
    earlySecret : Word8Vector.vector option ref,
    handshakeSecret : Word8Vector.vector option ref,
    masterSecret : Word8Vector.vector option ref,
    clientHsSecret : Word8Vector.vector option ref,
    serverHsSecret : Word8Vector.vector option ref,
    clientAppSecret : Word8Vector.vector option ref,
    serverAppSecret : Word8Vector.vector option ref,
    exporterMaster : Word8Vector.vector option ref,
    resumptionMaster : Word8Vector.vector option ref,
    serverCertReq : {context : Word8Vector.vector, sigSchemes : Word16.word list, authorities : PkiName.name list} option ref,
    peerCerts : X509.certificate list ref,
    verifiedChain : X509.certificate list ref,
    ocspResp : Word8Vector.vector option ref,
    ocspStatus : X509Ocsp.cert_status option ref,
    sctList : Word8Vector.vector option ref,
    validScts : int ref,
    peerTransportParams : Word8Vector.vector option ref,
    ticketsReceived : int ref,
    keyUpdates : int ref,
    connInfo : TlsTypes.connection_info option ref
  }

  datatype pha_stage =
      PhaNone
    | PhaWaitCert
    | PhaWaitCertVerify
    | PhaWaitFinished

  type server_state = {
    cfg : TlsConfig.server_view,
    wireMode : wire_mode,
    stage : server_stage ref,
    hrrGroup : TlsTypes.named_group option ref,
    hrrSuite : TlsTypes.cipher_suite option ref,
    hrrCookie : Word8Vector.vector option ref,
    clientRandom : Word8Vector.vector ref,
    serverRandom : Word8Vector.vector ref,
    legacySessionId : Word8Vector.vector ref,
    transcript : TlsKeySchedule.transcript ref,
    suite : TlsTypes.cipher_suite option ref,
    namedGroup : TlsTypes.named_group option ref,
    alpn : string option ref,
    sni : string option ref,
    resumed : bool ref,
    earlyDataAccepted : bool ref,
    clientRequestedPha : bool ref,
    phaStage : pha_stage ref,
    pendingPhaCtx : Word8Vector.vector option ref,
    pendingPhaCerts : X509.certificate list ref,
    pendingPhaTranscript : TlsKeySchedule.transcript option ref,
    clientHsSecret : Word8Vector.vector option ref,
    serverHsSecret : Word8Vector.vector option ref,
    clientAppSecret : Word8Vector.vector option ref,
    serverAppSecret : Word8Vector.vector option ref,
    masterSecret : Word8Vector.vector option ref,
    exporterMaster : Word8Vector.vector option ref,
    resumptionMaster : Word8Vector.vector option ref,
    peerCerts : X509.certificate list ref,
    verifiedChain : X509.certificate list ref,
    peerTransportParams : Word8Vector.vector option ref,
    keyUpdates : int ref,
    connInfo : TlsTypes.connection_info option ref
  }

  datatype state =
      Client of client_state
    | Server of server_state

  fun cacheKeyFor (hostOpt : string option, sniOpt : string option) : string option =
    case sniOpt of
      SOME s => SOME s
    | NONE => Option.map (fn h => Ascii.toLower (Ascii.trim h)) hostOpt

  fun buildClientHelloExts (
        cfg : TlsConfig.client_view,
        wireMode : wire_mode,
        sniOpt : string option,
        kxList : kx_pair list,
        cookieOpt : Word8Vector.vector option,
        offerEarly : bool,
        offerPsk : bool,
        allowTls12 : bool
      ) : TlsWire.raw_ext list =
    let
      val versions =
        case wireMode of
          QuicMode _ => [0wx0304]
        | TlsMode =>
            if #minVersion cfg = TlsTypes.Tls13 then [0wx0304]
            else if #maxVersion cfg = TlsTypes.Tls12 then [0wx0303]
            else [0wx0304, 0wx0303]
      val exts = ref ([] : TlsWire.raw_ext list)
      fun add (t, d) = exts := {extType = t, data = d} :: !exts
      val () = case sniOpt of SOME h => add (TlsWire.extServerName, TlsWire.encodeSniClient h) | NONE => ()
      val () = if #requestOcspStaple cfg then add (TlsWire.extStatusRequest, TlsWire.encodeStatusRequestClient ()) else ()
      val () = add (TlsWire.extSupportedGroups, TlsWire.encodeU16List (List.map TlsTypes.groupCode (#namedGroups cfg)))
      val () = if allowTls12 then add (TlsWire.extEcPointFormats, TlsWire.encodeEcPointFormats ()) else ()
      val () = add (TlsWire.extSignatureAlgorithms, TlsWire.encodeU16List (List.map PkiAlg.tlsSchemeCode (#signatureSchemes cfg)))
      val () = if not (null (#alpnProtocols cfg)) then add (TlsWire.extAlpn, TlsWire.encodeAlpn (#alpnProtocols cfg)) else ()
      val () = if #requestSct cfg then add (TlsWire.extSct, Word8Vector.fromList []) else ()
      val () = if allowTls12 then add (TlsWire.extExtendedMasterSecret, Word8Vector.fromList []) else ()
      val () = case #recordSizeLimit cfg of SOME lim => add (TlsWire.extRecordSizeLimit, TlsWire.encodeRecordSizeLimit lim) | NONE => ()
      val () = if allowTls12 then add (TlsWire.extRenegotiationInfo, TlsWire.encodeRenegInfo (Word8Vector.fromList [])) else ()
      val () = if allowTls12 then add (TlsWire.extSessionTicket, Word8Vector.fromList []) else ()
      val () = add (TlsWire.extSupportedVersions, TlsWire.encodeSupportedVersionsClient versions)
      val () = case cookieOpt of SOME ck => add (TlsWire.extCookie, TlsWire.encodeCookie ck) | NONE => ()
      val () =
        if #maxVersion cfg = TlsTypes.Tls13 then
          (add (TlsWire.extPskKeyExchangeModes, TlsWire.encodePskModes [0w1]); (* psk_dhe_ke *)
           (* RFC 9001 section 4.4: clients MUST NOT offer post_handshake_auth in QUIC *)
           if wireMode = TlsMode then add (TlsWire.extPostHandshakeAuth, Word8Vector.fromList []) else ();
           add (TlsWire.extKeyShare, TlsWire.encodeKeyShareClient
                 (List.map (fn kp => {group = TlsTypes.groupCode (#group kp), keyExchange = #pubBytes kp}) kxList)))
        else ()
      val () =
        case wireMode of
          QuicMode {localTransportParams} => add (TlsWire.extQuicTransportParams, localTransportParams)
        | TlsMode => ()
      val () = if offerEarly andalso offerPsk then add (TlsWire.extEarlyData, Word8Vector.fromList []) else ()
    in List.rev (!exts) end

  fun startClient (cfg0 : TlsConfig.client_config, hostArg : string option, wireMode : wire_mode) : state * action list =
    let
      val () = TlsConfig.validateClient cfg0
      val cfg = TlsConfig.inspectClient cfg0
      val () =
        case wireMode of
          QuicMode _ =>
            if #maxVersion cfg <> TlsTypes.Tls13 then
              TlsError.raiseError (TlsError.InvalidConfig "QUIC requires TLS 1.3", "TLS-QUIC-VER", "QUIC requires TLS 1.3")
            else ()
        | TlsMode => ()
      val effectiveHost = case #serverName cfg of SOME s => SOME s | NONE => hostArg
      val sniOpt = sniHostFor effectiveHost
      val rng = #rng cfg
      val clientRandom = CryptoRandom.bytes rng 32
      val allowTls12 = (wireMode = TlsMode) andalso (#minVersion cfg = TlsTypes.Tls12)
      val legacySessionId =
        case wireMode of
          QuicMode _ => Word8Vector.fromList []
        | TlsMode => if #middleboxCompat cfg andalso #maxVersion cfg = TlsTypes.Tls13 then CryptoRandom.bytes rng 32 else Word8Vector.fromList []
      (* Generate ephemeral key share for first preferred group *)
      val kxList =
        if #maxVersion cfg = TlsTypes.Tls13 then [generateKx (rng, hd (#namedGroups cfg))]
        else []
      (* Look up resumable ticket if sessionCache configured *)
      val ticketOpt =
        case (#sessionCache cfg, cacheKeyFor (effectiveHost, sniOpt)) of
          (SOME cache, SOME key) =>
            (case #get cache key of
               NONE => NONE
             | SOME tk =>
                 let
                   val nowWall = #clock cfg ()
                   val (nowSec, _) = DateTime.instantToEpochSeconds nowWall
                   val (issSec, _) = DateTime.instantToEpochSeconds (#issuedWall tk)
                   val ageSec = IntInf.- (nowSec, issSec)
                 in
                   if IntInf.< (ageSec, IntInf.fromInt 0) orelse IntInf.> (ageSec, IntInf.fromInt (#lifetimeSecs tk)) then NONE
                   else if #version tk = TlsTypes.Tls13 andalso #maxVersion cfg = TlsTypes.Tls13 then SOME tk
                   else if #version tk = TlsTypes.Tls12 andalso allowTls12 then SOME tk
                   else NONE
                 end)
        | _ => NONE
      val psk13Opt =
        case ticketOpt of
          SOME tk => if #version tk = TlsTypes.Tls13 then SOME tk else NONE
        | NONE => NONE
      val offerEarly =
        #enableEarlyData cfg andalso
        (case psk13Opt of SOME tk => #maxEarlyData tk > 0 | NONE => false)
      val suiteCodes =
        let
          val baseCodes = List.map TlsTypes.suiteCode (List.filter (fn s =>
            let val sv = TlsTypes.suiteVersion s
            in TlsTypes.versionOrder (sv, #minVersion cfg) <> LESS
               andalso TlsTypes.versionOrder (sv, #maxVersion cfg) <> GREATER
               andalso (case wireMode of QuicMode _ => sv = TlsTypes.Tls13 | TlsMode => true)
            end) (#cipherSuites cfg))
        in
          if allowTls12 then baseCodes @ [TlsWire.emptyRenegInfoScsv] else baseCodes
        end
      val exts = buildClientHelloExts (cfg, wireMode, sniOpt, kxList, NONE, offerEarly, isSome psk13Opt, allowTls12)
      (* If TLS 1.2 session ticket cached, put ticket bytes into extSessionTicket *)
      val extsFinal =
        case ticketOpt of
          SOME tk =>
            if #version tk = TlsTypes.Tls12 andalso Word8Vector.length (#ticket tk) > 0 then
              List.map (fn e => if #extType e = TlsWire.extSessionTicket then {extType = TlsWire.extSessionTicket, data = #ticket tk} else e) exts
            else exts
        | NONE => exts
      val chSid =
        case ticketOpt of
          SOME tk =>
            if #version tk = TlsTypes.Tls12 then
              if Word8Vector.length (#ticket tk) > 0 then
                (* RFC 5077 section 3.4: supply a non-empty session_id so server echo identifies resumption *)
                if Word8Vector.length legacySessionId > 0 then legacySessionId
                else CryptoRandom.bytes rng 32
              else if Word8Vector.length (#sessionId tk) > 0 then #sessionId tk
              else legacySessionId
            else legacySessionId
        | NONE => legacySessionId
      val baseCh : TlsWire.client_hello = {
        legacyVersion = 0wx0303,
        random = clientRandom,
        legacySessionId = chSid,
        cipherSuites = suiteCodes,
        compressionMethods = [0w0],
        extensions = extsFinal,
        pskBindersBytes = NONE
      }
      val (chBytes, earlySecOpt, earlyActions) =
        case psk13Opt of
          NONE => (TlsWire.encodeClientHello baseCh, NONE, [])
        | SOME tk =>
            let
              val h = TlsTypes.suiteHash (#cipherSuite tk)
              val hLen = TlsTypes.suiteHashLen (#cipherSuite tk)
              val es = TlsKeySchedule.earlySecret {hash = h, psk = SOME (#secret tk)}
              val bk = TlsKeySchedule.binderKey {hash = h, earlySecret = es, external = false}
              val fk = TlsKeySchedule.finishedKey {hash = h, baseKey = bk}
              val nowMono = NetDeadline.clock ()
              val ageMs =
                if Time.> (nowMono, #issuedMonotonic tk) then Time.toMilliseconds (Time.- (nowMono, #issuedMonotonic tk))
                else 0
              val obfAge = Word32.+ (Word32.fromLargeInt ageMs, #ageAdd tk)
              val chFramed = TlsWire.encodeClientHelloWithPsk {
                base = baseCh,
                identities = [{identity = #ticket tk, obfuscatedTicketAge = obfAge}],
                binderLens = [hLen],
                computeBinders = fn truncBytes =>
                  let
                    val trTrunc = TlsKeySchedule.updateTranscript (TlsKeySchedule.emptyTranscript, truncBytes)
                    val th = TlsKeySchedule.transcriptHash (trTrunc, h)
                  in [TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = fk, transcriptHash = th}] end
              }
              val ea =
                if offerEarly then
                  let
                    val trCh = TlsKeySchedule.updateTranscript (TlsKeySchedule.emptyTranscript, chFramed)
                    val cets = TlsKeySchedule.clientEarlyTrafficSecret {hash = h, earlySecret = es, chHash = TlsKeySchedule.transcriptHash (trCh, h)}
                    val () = logSecret (#keyLog cfg, "CLIENT_EARLY_TRAFFIC_SECRET", clientRandom, cets)
                  in [SetWriteSecret (EarlyData, #cipherSuite tk, cets)] end
                else []
            in (chFramed, SOME es, ea) end
      val tr1 = TlsKeySchedule.updateTranscript (TlsKeySchedule.emptyTranscript, chBytes)
      val st : client_state = {
        cfg = cfg,
        wireMode = wireMode,
        hostOpt = effectiveHost,
        sniOpt = sniOpt,
        stage = ref CWaitServerHello,
        hrrSeen = ref false,
        clientRandom = clientRandom,
        clientHelloFramed = chBytes,
        legacySessionId = chSid,
        kxList = ref kxList,
        offeredTicket = ref ticketOpt,
        offeredEarlyData = ref offerEarly,
        transcript = ref tr1,
        suite = ref NONE,
        namedGroup = ref NONE,
        alpn = ref NONE,
        resumed = ref false,
        earlyDataAccepted = ref false,
        earlySecret = ref earlySecOpt,
        handshakeSecret = ref NONE,
        masterSecret = ref NONE,
        clientHsSecret = ref NONE,
        serverHsSecret = ref NONE,
        clientAppSecret = ref NONE,
        serverAppSecret = ref NONE,
        exporterMaster = ref NONE,
        resumptionMaster = ref NONE,
        serverCertReq = ref NONE,
        peerCerts = ref [],
        verifiedChain = ref [],
        ocspResp = ref NONE,
        ocspStatus = ref NONE,
        sctList = ref NONE,
        validScts = ref 0,
        peerTransportParams = ref NONE,
        ticketsReceived = ref 0,
        keyUpdates = ref 0,
        connInfo = ref NONE
      }
    in (Client st, EmitHandshake (Initial, chBytes) :: earlyActions) end

  fun startServer (cfg0 : TlsConfig.server_config, wireMode : wire_mode) : state =
    let
      val () = TlsConfig.validateServer cfg0
      val cfg = TlsConfig.inspectServer cfg0
      val () =
        case wireMode of
          QuicMode _ =>
            if #maxVersion cfg <> TlsTypes.Tls13 then
              TlsError.raiseError (TlsError.InvalidConfig "QUIC requires TLS 1.3", "TLS-QUIC-VER", "QUIC requires TLS 1.3")
            else ()
        | TlsMode => ()
      val st : server_state = {
        cfg = cfg,
        wireMode = wireMode,
        stage = ref SWaitClientHello,
        hrrGroup = ref NONE,
        hrrSuite = ref NONE,
        hrrCookie = ref NONE,
        clientRandom = ref (Word8Vector.fromList []),
        serverRandom = ref (Word8Vector.fromList []),
        legacySessionId = ref (Word8Vector.fromList []),
        transcript = ref TlsKeySchedule.emptyTranscript,
        suite = ref NONE,
        namedGroup = ref NONE,
        alpn = ref NONE,
        sni = ref NONE,
        resumed = ref false,
        earlyDataAccepted = ref false,
        clientRequestedPha = ref false,
        phaStage = ref PhaNone,
        pendingPhaCtx = ref NONE,
        pendingPhaCerts = ref [],
        pendingPhaTranscript = ref NONE,
        clientHsSecret = ref NONE,
        serverHsSecret = ref NONE,
        clientAppSecret = ref NONE,
        serverAppSecret = ref NONE,
        masterSecret = ref NONE,
        exporterMaster = ref NONE,
        resumptionMaster = ref NONE,
        peerCerts = ref [],
        verifiedChain = ref [],
        peerTransportParams = ref NONE,
        keyUpdates = ref 0,
        connInfo = ref NONE
      }
    in Server st end

  (* ---- Client Message Processing ---- *)

  fun clientHandleServerHello (st : client_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val sh = TlsWire.decodeServerHello body
      val cfg = #cfg st
      val svOpt = Option.map TlsWire.decodeSupportedVersionsServer (TlsWire.findExt (#extensions sh, TlsWire.extSupportedVersions))
      val () =
        case svOpt of
          SOME v => if v <> 0wx0304 then alertFail (TlsError.IllegalParameter, "TLS-13-SV", "ServerHello supported_versions must be 0x0304") else ()
        | NONE => ()
      val isTls13 = (svOpt = SOME 0wx0304)
    in
      if not isTls13 then
        (* Check if TLS 1.2 handover is permitted *)
        if #random sh = TlsWire.hrrMagic then
          alertFail (TlsError.IllegalParameter, "TLS-13-HRR-VER", "HelloRetryRequest missing supported_versions=0x0304")
        else if #wireMode st <> TlsMode orelse #minVersion cfg <> TlsTypes.Tls12 orelse !(#hrrSeen st) then
          alertFail (TlsError.ProtocolVersion, "TLS-13-VER", "server did not negotiate TLS 1.3")
        else if #legacyVersion sh <> 0wx0303 then
          alertFail (TlsError.ProtocolVersion, "TLS-12-VER", "unsupported server protocol version")
        else
          HandoverClientTls12 {
            clientRandom = #clientRandom st,
            legacySessionId = #legacySessionId st,
            offeredSuites = #cipherSuites cfg,
            offeredGroups = #namedGroups cfg,
            offeredSigSchemes = #signatureSchemes cfg,
            offeredSni = #sniOpt st,
            offeredAlpn = #alpnProtocols cfg,
            offeredTicket = !(#offeredTicket st),
            clientHelloFramed = #clientHelloFramed st,
            transcript = !(#transcript st),
            serverHello = sh,
            serverHelloFramed = framed
          }
      else
        let
          val () = if #maxVersion cfg <> TlsTypes.Tls13 then alertFail (TlsError.ProtocolVersion, "TLS-13-DISALLOWED", "TLS 1.3 disabled in client config") else ()
          val () = if #legacyVersion sh <> 0wx0303 then alertFail (TlsError.IllegalParameter, "TLS-13-SH-VER", "TLS 1.3 ServerHello legacy_version must be 0x0303") else ()
          val () = if #legacySessionIdEcho sh <> #legacySessionId st then alertFail (TlsError.IllegalParameter, "TLS-13-SID-ECHO", "ServerHello legacy_session_id_echo mismatch") else ()
          val suite =
            case TlsTypes.suiteFromCode (#cipherSuite sh) of
              SOME s =>
                if TlsTypes.suiteVersion s = TlsTypes.Tls13 andalso List.exists (fn c => c = s) (#cipherSuites cfg) then s
                else alertFail (TlsError.IllegalParameter, "TLS-13-SUITE", "server selected unoffered cipher suite")
            | NONE => alertFail (TlsError.IllegalParameter, "TLS-13-SUITE", "server selected unknown cipher suite")
          val isHrr = (#random sh = TlsWire.hrrMagic)
        in
          if isHrr then
            let
              val () = if !(#hrrSeen st) then alertFail (TlsError.UnexpectedMessage, "TLS-HRR-TWICE", "received second HelloRetryRequest") else ()
              val () = #hrrSeen st := true
              (* RFC 8446 section 4.1.4: HRR may only contain supported_versions, key_share, cookie *)
              val () = List.app (fn {extType, ...} =>
                if extType = TlsWire.extSupportedVersions orelse extType = TlsWire.extKeyShare orelse extType = TlsWire.extCookie then ()
                else alertFail (TlsError.UnsupportedExtension, "TLS-HRR-EXT", "unpermitted extension in HelloRetryRequest")) (#extensions sh)
              val selGroupCodeOpt = Option.map TlsWire.decodeKeyShareHrr (TlsWire.findExt (#extensions sh, TlsWire.extKeyShare))
              val cookieOpt = Option.map TlsWire.decodeCookie (TlsWire.findExt (#extensions sh, TlsWire.extCookie))
              val () = if not (isSome selGroupCodeOpt) andalso not (isSome cookieOpt) then
                         alertFail (TlsError.IllegalParameter, "TLS-HRR-NOP", "HelloRetryRequest requests neither key_share nor cookie")
                       else ()
              val newKxList =
                case selGroupCodeOpt of
                  NONE => !(#kxList st)
                | SOME gc =>
                    (case TlsTypes.groupFromCode gc of
                       NONE => alertFail (TlsError.IllegalParameter, "TLS-HRR-GRP", "HelloRetryRequest selected unsupported group")
                     | SOME g =>
                         if not (List.exists (fn x => x = g) (#namedGroups cfg)) then
                           alertFail (TlsError.IllegalParameter, "TLS-HRR-GRP", "HelloRetryRequest selected unoffered group")
                         else if List.exists (fn kp => #group kp = g) (!(#kxList st)) then
                           alertFail (TlsError.IllegalParameter, "TLS-HRR-DUP-GRP", "HelloRetryRequest selected group already offered in key_share")
                         else [generateKx (#rng cfg, g)])
              val () = #kxList st := newKxList
              val () = #suite st := SOME suite
              val () = #offeredEarlyData st := false
              val h = TlsTypes.suiteHash suite
              (* RFC 8446 section 4.4.1 transcript compression *)
              val trCompressed = TlsKeySchedule.replaceWithMessageHash (!(#transcript st), h)
              val trAfterHrr = TlsKeySchedule.updateTranscript (trCompressed, framed)
              val allowTls12 = (#wireMode st = TlsMode) andalso (#minVersion cfg = TlsTypes.Tls12)
              val psk13Opt =
                case !(#offeredTicket st) of
                  SOME tk => if #version tk = TlsTypes.Tls13 andalso TlsTypes.suiteHash (#cipherSuite tk) = h then SOME tk else NONE
                | NONE => NONE
              val suiteCodes =
                let val base = List.map TlsTypes.suiteCode (List.filter (fn s =>
                      TlsTypes.versionOrder (TlsTypes.suiteVersion s, #minVersion cfg) <> LESS
                      andalso TlsTypes.versionOrder (TlsTypes.suiteVersion s, #maxVersion cfg) <> GREATER
                      andalso (case #wireMode st of QuicMode _ => TlsTypes.suiteVersion s = TlsTypes.Tls13 | TlsMode => true)) (#cipherSuites cfg))
                in if allowTls12 then base @ [TlsWire.emptyRenegInfoScsv] else base end
              val exts2 = buildClientHelloExts (cfg, #wireMode st, #sniOpt st, newKxList, cookieOpt, false, isSome psk13Opt, allowTls12)
              val ch2Base : TlsWire.client_hello = {
                legacyVersion = 0wx0303, random = #clientRandom st, legacySessionId = #legacySessionId st,
                cipherSuites = suiteCodes, compressionMethods = [0w0], extensions = exts2, pskBindersBytes = NONE
              }
              val ch2Bytes =
                case psk13Opt of
                  NONE => TlsWire.encodeClientHello ch2Base
                | SOME tk =>
                    let
                      val es = TlsKeySchedule.earlySecret {hash = h, psk = SOME (#secret tk)}
                      val () = #earlySecret st := SOME es
                      val fk = TlsKeySchedule.finishedKey {hash = h, baseKey = TlsKeySchedule.binderKey {hash = h, earlySecret = es, external = false}}
                      val nowMono = NetDeadline.clock ()
                      val ageMs = if Time.> (nowMono, #issuedMonotonic tk) then Time.toMilliseconds (Time.- (nowMono, #issuedMonotonic tk)) else 0
                      val obfAge = Word32.+ (Word32.fromLargeInt ageMs, #ageAdd tk)
                    in
                      TlsWire.encodeClientHelloWithPsk {
                        base = ch2Base,
                        identities = [{identity = #ticket tk, obfuscatedTicketAge = obfAge}],
                        binderLens = [TlsTypes.suiteHashLen suite],
                        computeBinders = fn truncBytes =>
                          let val trT = TlsKeySchedule.updateTranscript (trAfterHrr, truncBytes)
                          in [TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = fk, transcriptHash = TlsKeySchedule.transcriptHash (trT, h)}] end
                      }
                    end
              val () = #transcript st := TlsKeySchedule.updateTranscript (trAfterHrr, ch2Bytes)
              val ccsAct = if #wireMode st = TlsMode andalso #middleboxCompat cfg then [EmitDummyCcs] else []
            in Actions (ccsAct @ [EmitHandshake (Initial, ch2Bytes)]) end
          else
            let
              (* Validate suite didn't change after HRR *)
              val () =
                case !(#suite st) of
                  SOME prev => if prev <> suite then alertFail (TlsError.IllegalParameter, "TLS-HRR-SUITE", "ServerHello suite changed after HRR") else ()
                | NONE => ()
              (* RFC 8446 section 4.1.3: ServerHello may only contain supported_versions, key_share, pre_shared_key *)
              val () = List.app (fn {extType, ...} =>
                if extType = TlsWire.extSupportedVersions orelse extType = TlsWire.extKeyShare orelse extType = TlsWire.extPreSharedKey then ()
                else alertFail (TlsError.UnsupportedExtension, "TLS-13-SH-EXT", "unpermitted extension in TLS 1.3 ServerHello")) (#extensions sh)
              val ks =
                case TlsWire.findExt (#extensions sh, TlsWire.extKeyShare) of
                  SOME d => TlsWire.decodeKeyShareServer d
                | NONE => alertFail (TlsError.MissingExtension, "TLS-13-NO-KS", "TLS 1.3 ServerHello missing key_share")
              val kp =
                case List.find (fn k => TlsTypes.groupCode (#group k) = #group ks) (!(#kxList st)) of
                  SOME k => k
                | NONE => alertFail (TlsError.IllegalParameter, "TLS-13-KS-GRP", "ServerHello key_share group not offered by client")
              val sharedSecret =
                case agreeKx (#priv kp, #keyExchange ks) of
                  SOME ss => ss
                | NONE => alertFail (TlsError.IllegalParameter, "TLS-13-KX", "invalid server key_share public key")
              val h = TlsTypes.suiteHash suite
              val pskAccepted =
                case TlsWire.findExt (#extensions sh, TlsWire.extPreSharedKey) of
                  NONE => false
                | SOME d =>
                    let val idx = TlsWire.decodePskServer d
                    in
                      case !(#offeredTicket st) of
                        SOME tk =>
                          if idx = 0 andalso #version tk = TlsTypes.Tls13 andalso TlsTypes.suiteHash (#cipherSuite tk) = h then
                            (#peerCerts st := #peerCertificates tk; #verifiedChain st := #peerCertificates tk; true)
                          else alertFail (TlsError.IllegalParameter, "TLS-13-PSK-IDX", "invalid ServerHello pre_shared_key index or hash mismatch")
                      | NONE => alertFail (TlsError.UnsupportedExtension, "TLS-13-PSK-UNSOL", "unsolicited pre_shared_key in ServerHello")
                    end
              val earlySec =
                if pskAccepted then
                  case !(#earlySecret st) of
                    SOME es => es
                  | NONE => TlsKeySchedule.earlySecret {hash = h, psk = Option.map #secret (!(#offeredTicket st))}
                else TlsKeySchedule.earlySecret {hash = h, psk = NONE}
              val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
              val chToShHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)
              val hsSec = TlsKeySchedule.handshakeSecret {hash = h, earlySecret = earlySec, sharedSecret = sharedSecret}
              val {client = cHs, server = sHs} = TlsKeySchedule.handshakeTrafficSecrets {hash = h, handshakeSecret = hsSec, chToShHash = chToShHash}
              val () = logSecret (#keyLog cfg, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", #clientRandom st, cHs)
              val () = logSecret (#keyLog cfg, "SERVER_HANDSHAKE_TRAFFIC_SECRET", #clientRandom st, sHs)
              val () = #suite st := SOME suite
              val () = #namedGroup st := SOME (#group kp)
              val () = #resumed st := pskAccepted
              val () = #earlySecret st := SOME earlySec
              val () = #handshakeSecret st := SOME hsSec
              val () = #clientHsSecret st := SOME cHs
              val () = #serverHsSecret st := SOME sHs
              val () = #stage st := CWaitEncryptedExtensions
              (* Note: in TLS mode, if 0-RTT early data was sent, client MUST keep EarlyData write key until EndOfEarlyData is sent! *)
              val writeSecAct =
                if #wireMode st = TlsMode andalso !(#offeredEarlyData st) andalso pskAccepted then []
                else [SetWriteSecret (Handshake, suite, cHs)]
              val ccsAct =
                if #wireMode st = TlsMode andalso #middleboxCompat cfg andalso not (!(#hrrSeen st)) then [EmitDummyCcs]
                else []
            in Actions (ccsAct @ [SetReadSecret (Handshake, suite, sHs)] @ writeSecAct) end
        end
    end

  fun clientHandleEncryptedExtensions (st : client_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val exts = TlsWire.decodeEncryptedExtensions body
      val cfg = #cfg st
      val acts = ref ([] : action list)
      val () = List.app (fn {extType, data} =>
        if extType = TlsWire.extServerName then
          if Word8Vector.length data <> 0 then alertFail (TlsError.DecodeError, "TLS-EE-SNI", "non-empty server_name in EncryptedExtensions")
          else if not (isSome (#sniOpt st)) then alertFail (TlsError.UnsupportedExtension, "TLS-EE-SNI", "unsolicited server_name in EncryptedExtensions")
          else ()
        else if extType = TlsWire.extAlpn then
          let val ps = TlsWire.decodeAlpn data
          in
            case ps of
              [p] =>
                if List.exists (fn o1 => o1 = p) (#alpnProtocols cfg) then #alpn st := SOME p
                else alertFail (TlsError.IllegalParameter, "TLS-EE-ALPN", "server selected unoffered ALPN protocol")
            | _ => alertFail (TlsError.DecodeError, "TLS-EE-ALPN", "EncryptedExtensions ALPN must select exactly one protocol")
          end
        else if extType = TlsWire.extRecordSizeLimit then
          let val lim = TlsWire.decodeRecordSizeLimit data
          in
            case #recordSizeLimit cfg of
              SOME _ => acts := SetRecordSizeLimit (Int.min (lim, #maxFragmentLen (#limits cfg))) :: !acts
            | NONE => alertFail (TlsError.UnsupportedExtension, "TLS-EE-RSL", "unsolicited record_size_limit")
          end
        else if extType = TlsWire.extEarlyData then
          if Word8Vector.length data <> 0 then alertFail (TlsError.DecodeError, "TLS-EE-ED", "non-empty early_data in EncryptedExtensions")
          else if not (!(#offeredEarlyData st)) orelse not (!(#resumed st)) then
            alertFail (TlsError.UnsupportedExtension, "TLS-EE-ED", "unsolicited early_data in EncryptedExtensions")
          else #earlyDataAccepted st := true
        else if extType = TlsWire.extQuicTransportParams then
          case #wireMode st of
            QuicMode _ => #peerTransportParams st := SOME data
          | TlsMode => alertFail (TlsError.UnsupportedExtension, "TLS-EE-QTP", "unsolicited quic_transport_parameters")
        else if extType = TlsWire.extSupportedGroups then () (* RFC 8446 section 4.2.7: server may hint supported_groups in EE *)
        else alertFail (TlsError.UnsupportedExtension, "TLS-EE-EXT", "unsolicited extension 0x" ^ Word16.toString extType ^ " in EncryptedExtensions")) exts
      val () =
        if !(#earlyDataAccepted st) then
          case (!(#offeredTicket st), !(#suite st)) of
            (SOME tk, SOME su) =>
              if #cipherSuite tk <> su orelse #alpnProtocol tk <> !(#alpn st) then
                alertFail (TlsError.IllegalParameter, "TLS-EE-ED-MISMATCH", "server accepted early_data with mismatched cipher suite or ALPN")
              else ()
          | _ => alertFail (TlsError.IllegalParameter, "TLS-EE-ED-MISMATCH", "early_data accepted without matching PSK ticket")
        else ()
      val () =
        case (#wireMode st, !(#peerTransportParams st)) of
          (QuicMode _, NONE) => alertFail (TlsError.MissingExtension, "TLS-QUIC-NO-TP", "server omitted quic_transport_parameters")
        | _ => ()
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
      val () = #stage st := (if !(#resumed st) then CWaitServerFinished else CWaitCertOrCertReq)
    in Actions (List.rev (!acts)) end

  fun clientHandleCertificate (st : client_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val cfg = #cfg st
      val lim = #limits cfg
      val {context, entries} = TlsWire.decodeCertificate13 {maxChainBytes = #maxCertChainBytes lim, maxChainLen = #maxCertChainLen lim} body
      val () = if Word8Vector.length context <> 0 then alertFail (TlsError.IllegalParameter, "TLS-CERT-CTX", "server Certificate must have empty context") else ()
      val () = if null entries then alertFail (TlsError.DecodeError, "TLS-CERT-EMPTY", "server sent empty Certificate list") else ()
      val pkiLim = #pkiLimits lim
      val certs = List.map (fn {certDer, ...} =>
        X509.parseDerWith (PkiConfig.WebPkiCompat, pkiLim) certDer
        handle PkiConfig.PkiError {kind, message, ...} => alertFail (TlsError.pkiErrorToAlert kind, "TLS-CERT-PARSE", message)) entries
      fun checkCertExts (isLeaf : bool, exts : TlsWire.raw_ext list) =
        List.app (fn {extType, data} =>
          if extType = TlsWire.extStatusRequest then
            if not (#requestOcspStaple cfg) then alertFail (TlsError.UnsupportedExtension, "TLS-CERT-OCSP", "unsolicited status_request in Certificate")
            else
              let val respOpt = TlsWire.decodeStatusRequestOcsp data
              in if isLeaf then #ocspResp st := respOpt else () end
          else if extType = TlsWire.extSct then
            if not (#requestSct cfg) then alertFail (TlsError.UnsupportedExtension, "TLS-CERT-SCT", "unsolicited SCT in Certificate")
            else if isLeaf then #sctList st := SOME data else ()
          else alertFail (TlsError.UnsupportedExtension, "TLS-CERT-EXT", "unsolicited CertificateEntry extension")) exts
      val () =
        case entries of
          leafE :: moreEs =>
            (checkCertExts (true, #extensions leafE);
             List.app (fn e => checkCertExts (false, #extensions e)) moreEs)
        | [] => ()
      val () = #peerCerts st := certs
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
      val () = #stage st := CWaitCertVerify
    in Actions [] end

  fun clientHandleCertVerify (st : client_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val {sigScheme, sigBytes} = TlsWire.decodeCertificateVerify body
      val suite = Option.valOf (!(#suite st))
      val h = TlsTypes.suiteHash suite
      val leaf = hd (!(#peerCerts st))
      val sc =
        case PkiAlg.tlsSchemeFromCode sigScheme of
          SOME s => s
        | NONE => alertFail (TlsError.IllegalParameter, "TLS-CV-SCHEME", "unknown SignatureScheme in CertificateVerify")
      val () =
        if not (isTls13AllowedSigScheme (sc, X509.isRsaPssPublicKey leaf)) then
          alertFail (TlsError.IllegalParameter, "TLS-CV-SCHEME", "disallowed TLS 1.3 SignatureScheme for leaf certificate key")
        else if not (List.exists (fn offered => offered = sc) (#signatureSchemes (#cfg st))) then
          alertFail (TlsError.IllegalParameter, "TLS-CV-UNOFFERED", "server selected unoffered SignatureScheme in CertificateVerify")
        else ()
      val th = TlsKeySchedule.transcriptHash (!(#transcript st), h)
      val content = TlsKeySchedule.certVerifyInput {isServer = true, transcriptHash = th}
      val sigOk = PkiKey.verifyTlsScheme {key = #publicKey leaf, scheme = sc, data = content, sigBytes = sigBytes}
      val () = if not sigOk then alertFail (TlsError.DecryptError, "TLS-CV-SIG", "server CertificateVerify signature invalid") else ()
      (* Verify X.509 certificate chain, hostname, OCSP staple, CT SCTs, SPKI pins *)
      val vRes = runClientCertVerify (#cfg st, #hostOpt st, !(#peerCerts st), !(#ocspResp st), !(#sctList st))
      val () =
        if not (#valid vRes) then
          let
            val alert = case #errors vRes of e :: _ => TlsError.pkiErrorToAlert (#kind e) | [] => TlsError.BadCertificate
            val msg = case #errors vRes of e :: _ => #message e | [] => "server certificate verification failed"
            val _ = alert
          in raise TlsError.Error {kind = TlsError.CertificateError vRes, code = "TLS-CERT-VERIFY", message = msg} end
        else
          (#verifiedChain st := #verifiedChain vRes;
           #ocspStatus st := #ocspStatus vRes;
           #validScts st := #validScts vRes)
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
      val () = #stage st := CWaitServerFinished
    in Actions [] end

  fun clientHandleServerFinished (st : client_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val cfg = #cfg st
      val suite = Option.valOf (!(#suite st))
      val h = TlsTypes.suiteHash suite
      val hLen = TlsTypes.suiteHashLen suite
      val () = if Word8Vector.length body <> hLen then alertFail (TlsError.DecodeError, "TLS-SF-LEN", "invalid Server Finished length") else ()
      val sHs = Option.valOf (!(#serverHsSecret st))
      val cHs = Option.valOf (!(#clientHsSecret st))
      val fk = TlsKeySchedule.finishedKey {hash = h, baseKey = sHs}
      val expected = TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = fk, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)}
      val () = if not (ConstantTime.equalBytes (expected, body)) then alertFail (TlsError.DecryptError, "TLS-SF-MAC", "Server Finished verify_data mismatch") else ()
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
      val chToSfHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)
      val mSec = TlsKeySchedule.masterSecret {hash = h, handshakeSecret = Option.valOf (!(#handshakeSecret st))}
      val {client = cApp, server = sApp, exporter = expMaster} = TlsKeySchedule.appTrafficSecrets {hash = h, masterSecret = mSec, chToSfHash = chToSfHash}
      val () = logSecret (#keyLog cfg, "CLIENT_TRAFFIC_SECRET_0", #clientRandom st, cApp)
      val () = logSecret (#keyLog cfg, "SERVER_TRAFFIC_SECRET_0", #clientRandom st, sApp)
      val () = logSecret (#keyLog cfg, "EXPORTER_SECRET", #clientRandom st, expMaster)
      val () = #masterSecret st := SOME mSec
      val () = #clientAppSecret st := SOME cApp
      val () = #serverAppSecret st := SOME sApp
      val () = #exporterMaster st := SOME expMaster

      val acts = ref ([SetReadSecret (Application, suite, sApp)] : action list)
      fun emit a = acts := a :: !acts

      (* If 0-RTT early data was offered in TLS mode, send EndOfEarlyData (when accepted) under EarlyData key, then switch write key to Handshake! *)
      val () =
        if #wireMode st = TlsMode andalso !(#offeredEarlyData st) andalso !(#resumed st) then
          (if !(#earlyDataAccepted st) then
             let val eoed = TlsWire.frameHandshake (TlsWire.hsEndOfEarlyData, Word8Vector.fromList [])
             in emit (EmitHandshake (EarlyData, eoed)); #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), eoed) end
           else ();
           emit (SetWriteSecret (Handshake, suite, cHs)))
        else ()

      (* Optional mTLS client Certificate + CertificateVerify *)
      val () =
        case !(#serverCertReq st) of
          NONE => ()
        | SOME {context, sigSchemes, authorities} =>
            let
              val parsedSchemes = List.mapPartial PkiAlg.tlsSchemeFromCode sigSchemes
              val idOpt = #selectClientIdentity cfg {certificateAuthorities = authorities, signatureSchemes = parsedSchemes}
            in
              case idOpt of
                NONE =>
                  let val emptyCert = TlsWire.encodeCertificate13 {context = context, entries = []}
                  in emit (EmitHandshake (Handshake, emptyCert)); #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), emptyCert) end
              | SOME {privateKey, chain} =>
                  if null chain then
                    let val emptyCert = TlsWire.encodeCertificate13 {context = context, entries = []}
                    in emit (EmitHandshake (Handshake, emptyCert)); #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), emptyCert) end
                  else
                    let
                      val leaf = hd chain
                      val sc =
                        case pickTls13SigScheme (#signatureSchemes cfg, sigSchemes, privateKey, SOME leaf) of
                          SOME s => s
                        | NONE => alertFail (TlsError.HandshakeFailure, "TLS-CLI-SIG", "no compatible TLS 1.3 signature scheme for client certificate")
                      val entries = List.map (fn c => {certDer = #rawDer c, extensions = []}) chain
                      val certMsg = TlsWire.encodeCertificate13 {context = context, entries = entries}
                      val () = emit (EmitHandshake (Handshake, certMsg))
                      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), certMsg)
                      val cvIn = TlsKeySchedule.certVerifyInput {isServer = false, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)}
                      val sigBytes = PkiKey.signTlsScheme (#rng cfg) {key = privateKey, scheme = sc, data = cvIn}
                      val cvMsg = TlsWire.encodeCertificateVerify {sigScheme = PkiAlg.tlsSchemeCode sc, sigBytes = sigBytes}
                      val () = emit (EmitHandshake (Handshake, cvMsg))
                      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), cvMsg)
                    in () end
            end

      (* Client Finished *)
      val cFk = TlsKeySchedule.finishedKey {hash = h, baseKey = cHs}
      val cVd = TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = cFk, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)}
      val cfMsg = TlsWire.encodeFinished cVd
      val () = emit (EmitHandshake (Handshake, cfMsg))
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), cfMsg)
      val resMaster = TlsKeySchedule.resumptionMasterSecret {hash = h, masterSecret = mSec, chToCfHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)}
      val () = #resumptionMaster st := SOME resMaster
      val () = emit (SetWriteSecret (Application, suite, cApp))
      val info : TlsTypes.connection_info = {
        version = TlsTypes.Tls13,
        cipherSuite = suite,
        namedGroup = !(#namedGroup st),
        alpnProtocol = !(#alpn st),
        serverName = #sniOpt st,
        peerCertificates = !(#peerCerts st),
        verifiedChain = !(#verifiedChain st),
        ocspResponse = !(#ocspResp st),
        ocspStatus = !(#ocspStatus st),
        sctList = !(#sctList st),
        validScts = !(#validScts st),
        resumed = !(#resumed st),
        earlyDataAccepted = !(#earlyDataAccepted st),
        extendedMasterSecret = true,
        keyUpdates = !(#keyUpdates st)
      }
      val () = #connInfo st := SOME info
      val () = #stage st := CEstablished
      val () = emit (HandshakeDone info)
    in Actions (List.rev (!acts)) end

  fun clientHandlePostHandshake (st : client_state, msgType : Word8.word, body : Word8Vector.vector) : feed_result =
    let
      val cfg = #cfg st
      val suite = Option.valOf (!(#suite st))
      val h = TlsTypes.suiteHash suite
    in
      if msgType = TlsWire.hsNewSessionTicket then
        let
          val () = #ticketsReceived st := !(#ticketsReceived st) + 1
          val () = if !(#ticketsReceived st) > #maxSessionTickets (#limits cfg) then
                     TlsError.raiseError (TlsError.LimitExceeded "NewSessionTicket flood", "TLS-NST-LIMIT", "exceeded maxSessionTickets")
                   else ()
          val nst = TlsWire.decodeNewSessionTicket13 body
          val life =
            if Word32.> (#lifetimeSecs nst, 0w604800) then 604800
            else Word32.toInt (#lifetimeSecs nst)
          val maxEd =
            case TlsWire.findExt (#extensions nst, TlsWire.extEarlyData) of
              SOME d => TlsWire.decodeEarlyDataNst d
            | NONE => 0
          val () =
            if life > 0 then
              case (#sessionCache cfg, cacheKeyFor (#hostOpt st, #sniOpt st), !(#resumptionMaster st)) of
                (SOME cache, SOME key, SOME rm) =>
                  let
                    val psk = TlsKeySchedule.resumptionPsk {hash = h, resumptionMaster = rm, ticketNonce = #nonce nst}
                    val tk : TlsSession.client_ticket = {
                      version = TlsTypes.Tls13,
                      cipherSuite = suite,
                      ticket = #ticket nst,
                      sessionId = Word8Vector.fromList [],
                      secret = psk,
                      ageAdd = #ageAdd nst,
                      lifetimeSecs = life,
                      issuedMonotonic = NetDeadline.clock (),
                      issuedWall = #clock cfg (),
                      maxEarlyData = maxEd,
                      alpnProtocol = !(#alpn st),
                      serverName = #sniOpt st,
                      extendedMasterSecret = true,
                      peerCertificates = !(#peerCerts st)
                    }
                  in #put cache (key, tk) end
              | _ => ()
            else ()
        in Actions [] end
      else if msgType = TlsWire.hsKeyUpdate then
        let
          val () =
            if #wireMode st <> TlsMode then
              alertFail (TlsError.UnexpectedMessage, "TLS-QUIC-KU", "TLS KeyUpdate is forbidden in QUIC (RFC 9001 section 6)")
            else ()
          val () = #keyUpdates st := !(#keyUpdates st) + 1
          val () = if !(#keyUpdates st) > #maxKeyUpdates (#limits cfg) then
                     TlsError.raiseError (TlsError.LimitExceeded "KeyUpdate flood", "TLS-KU-LIMIT", "exceeded maxKeyUpdates")
                   else ()
          val reqPeer = TlsWire.decodeKeyUpdate body
          val nextS = TlsKeySchedule.nextTrafficSecret {hash = h, secret = Option.valOf (!(#serverAppSecret st))}
          val () = #serverAppSecret st := SOME nextS
          val () =
            case !(#connInfo st) of
              SOME i => #connInfo st := SOME {
                version = #version i, cipherSuite = #cipherSuite i, namedGroup = #namedGroup i,
                alpnProtocol = #alpnProtocol i, serverName = #serverName i, peerCertificates = #peerCertificates i,
                verifiedChain = #verifiedChain i, ocspResponse = #ocspResponse i, ocspStatus = #ocspStatus i,
                sctList = #sctList i, validScts = #validScts i, resumed = #resumed i,
                earlyDataAccepted = #earlyDataAccepted i, extendedMasterSecret = #extendedMasterSecret i,
                keyUpdates = !(#keyUpdates st)
              }
            | NONE => ()
          val reply =
            if reqPeer then
              let
                val kuMsg = TlsWire.encodeKeyUpdate false
                val nextC = TlsKeySchedule.nextTrafficSecret {hash = h, secret = Option.valOf (!(#clientAppSecret st))}
                val () = #clientAppSecret st := SOME nextC
              in [EmitHandshake (Application, kuMsg), SetWriteSecret (Application, suite, nextC)] end
            else []
        in Actions (SetReadSecret (Application, suite, nextS) :: reply) end
      else if msgType = TlsWire.hsCertificateRequest then
        (* RFC 8446 section 4.6.2 Post-Handshake Client Authentication *)
        let
          val () =
            if #wireMode st <> TlsMode orelse !(#alpn st) = SOME "h2" then
              alertFail (TlsError.UnexpectedMessage, "TLS-PHA-FORBIDDEN", "post-handshake CertificateRequest forbidden on QUIC or h2")
            else ()
          val {context, extensions} = TlsWire.decodeCertificateRequest13 body
          val () = if Word8Vector.length context = 0 then alertFail (TlsError.IllegalParameter, "TLS-PHA-CTX", "post-handshake CertificateRequest must have non-empty context") else ()
          val sigCodes =
            case TlsWire.findExt (extensions, TlsWire.extSignatureAlgorithms) of
              SOME d => TlsWire.decodeU16List d
            | NONE => alertFail (TlsError.MissingExtension, "TLS-PHA-SIG", "CertificateRequest missing signature_algorithms")
          val auths =
            case TlsWire.findExt (extensions, TlsWire.extCertificateAuthorities) of
              SOME d =>
                (List.map PkiName.parseDer (TlsWire.decodeCertAuthorities d)
                 handle PkiConfig.PkiError {message, ...} => alertFail (TlsError.DecodeError, "TLS-PHA-CA", message))
            | NONE => []
          val crFramed = TlsWire.frameHandshake (TlsWire.hsCertificateRequest, body)
          val trPha0 = TlsKeySchedule.updateTranscript (!(#transcript st), crFramed)
          val idOpt = #selectClientIdentity cfg {certificateAuthorities = auths, signatureSchemes = List.mapPartial PkiAlg.tlsSchemeFromCode sigCodes}
          val (certMsg, trPha1, cvActs, trPha2) =
            case idOpt of
              SOME {privateKey, chain as (leaf :: _)} =>
                let
                  val sc =
                    case pickTls13SigScheme (#signatureSchemes cfg, sigCodes, privateKey, SOME leaf) of
                      SOME s => s
                    | NONE => alertFail (TlsError.HandshakeFailure, "TLS-PHA-SIG", "no compatible scheme for post-handshake client cert")
                  val cm = TlsWire.encodeCertificate13 {context = context, entries = List.map (fn c => {certDer = #rawDer c, extensions = []}) chain}
                  val tr1 = TlsKeySchedule.updateTranscript (trPha0, cm)
                  val cvIn = TlsKeySchedule.certVerifyInput {isServer = false, transcriptHash = TlsKeySchedule.transcriptHash (tr1, h)}
                  val sigBytes = PkiKey.signTlsScheme (#rng cfg) {key = privateKey, scheme = sc, data = cvIn}
                  val cv = TlsWire.encodeCertificateVerify {sigScheme = PkiAlg.tlsSchemeCode sc, sigBytes = sigBytes}
                  val tr2 = TlsKeySchedule.updateTranscript (tr1, cv)
                in (cm, tr1, [EmitHandshake (Application, cv)], tr2) end
            | _ =>
                let val cm = TlsWire.encodeCertificate13 {context = context, entries = []}
                    val tr1 = TlsKeySchedule.updateTranscript (trPha0, cm)
                in (cm, tr1, [], tr1) end
          val _ = trPha1
          val fk = TlsKeySchedule.finishedKey {hash = h, baseKey = Option.valOf (!(#clientAppSecret st))}
          val vd = TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = fk, transcriptHash = TlsKeySchedule.transcriptHash (trPha2, h)}
          val fin = TlsWire.encodeFinished vd
        in Actions ([EmitHandshake (Application, certMsg)] @ cvActs @ [EmitHandshake (Application, fin)]) end
      else alertFail (TlsError.UnexpectedMessage, "TLS-13-POST-HS", "unexpected post-handshake message")
    end

  (* ---- Server Message Processing ---- *)

  fun pickServerSuite (cfg : TlsConfig.server_view, clientCodes : Word16.word list, ver : TlsTypes.version) : TlsTypes.cipher_suite option =
    let
      val srvSuites = List.filter (fn s => TlsTypes.suiteVersion s = ver) (#cipherSuites cfg)
      fun offered s = List.exists (fn w => w = TlsTypes.suiteCode s) clientCodes
    in
      if #preferServerCipherOrder cfg then
        List.find offered srvSuites
      else
        let
          fun findClient [] = NONE
            | findClient (w :: ws) =
                (case TlsTypes.suiteFromCode w of
                   SOME s => if TlsTypes.suiteVersion s = ver andalso List.exists (fn x => x = s) srvSuites then SOME s else findClient ws
                 | NONE => findClient ws)
        in findClient clientCodes end
    end

  fun serverHandleClientHello (st : server_state, framed : Word8Vector.vector, body : Word8Vector.vector, isSecond : bool) : feed_result =
    let
      val ch = TlsWire.decodeClientHello body
      val cfg = #cfg st
      val () = if not (List.exists (fn m => m = 0w0) (#compressionMethods ch)) then
                 alertFail (TlsError.IllegalParameter, "TLS-CH-COMP", "ClientHello must offer null compression")
               else ()
      val clientVersions =
        case TlsWire.findExt (#extensions ch, TlsWire.extSupportedVersions) of
          SOME d => TlsWire.decodeSupportedVersionsClient d
        | NONE => if #legacyVersion ch = 0wx0303 then [0wx0303] else []
      val offers13 = List.exists (fn v => v = 0wx0304) clientVersions
      val offers12 = List.exists (fn v => v = 0wx0303) clientVersions
      val can13 = (#maxVersion cfg = TlsTypes.Tls13) andalso offers13
      val can12 = (#wireMode st = TlsMode) andalso (#minVersion cfg = TlsTypes.Tls12) andalso offers12 andalso (not isSecond)
      val sniOpt =
        case TlsWire.findExt (#extensions ch, TlsWire.extServerName) of
          SOME d => TlsWire.decodeSniClient d
        | NONE => NONE
      val alpnOffered =
        case TlsWire.findExt (#extensions ch, TlsWire.extAlpn) of
          SOME d => TlsWire.decodeAlpn d
        | NONE => []
      val groupsOffered =
        case TlsWire.findExt (#extensions ch, TlsWire.extSupportedGroups) of
          SOME d => TlsWire.decodeU16List d
        | NONE => []
      val sigsOffered =
        case TlsWire.findExt (#extensions ch, TlsWire.extSignatureAlgorithms) of
          SOME d => TlsWire.decodeU16List d
        | NONE => []
      val chi : TlsConfig.client_hello_info = {
        serverName = sniOpt,
        alpnProtocols = alpnOffered,
        supportedVersions = List.mapPartial TlsTypes.versionFromCode clientVersions,
        cipherSuites = #cipherSuites ch,
        namedGroups = groupsOffered,
        signatureSchemes = sigsOffered
      }
    in
      if not can13 then
        if can12 then
          HandoverServerTls12 {
            clientHello = ch,
            clientHelloFramed = framed,
            clientHelloInfo = chi,
            transcript = TlsKeySchedule.updateTranscript (!(#transcript st), framed)
          }
        else alertFail (TlsError.ProtocolVersion, "TLS-SRV-VER", "no mutually supported TLS version")
      else
        let
          val () =
            if #legacyVersion ch <> 0wx0303 then
              alertFail (TlsError.IllegalParameter, "TLS-13-CH-VER", "TLS 1.3 ClientHello legacy_version must be 0x0303")
            else ()
          val () =
            if isSecond andalso #legacySessionId ch <> !(#legacySessionId st) then
              alertFail (TlsError.IllegalParameter, "TLS-HRR-SID", "ClientHello2 legacy_session_id changed after HelloRetryRequest")
            else ()
          val () =
            if #compressionMethods ch <> [0w0] then
              alertFail (TlsError.IllegalParameter, "TLS-13-COMP", "TLS 1.3 ClientHello compression_methods must be [0]")
            else ()
          val () =
            case TlsWire.findExt (#extensions ch, TlsWire.extEarlyData) of
              SOME d => if Word8Vector.length d <> 0 then alertFail (TlsError.DecodeError, "TLS-CH-ED", "non-empty early_data in ClientHello") else ()
            | NONE => ()
          val () =
            case TlsWire.findExt (#extensions ch, TlsWire.extPostHandshakeAuth) of
              SOME d => if Word8Vector.length d <> 0 then alertFail (TlsError.DecodeError, "TLS-CH-PHA", "non-empty post_handshake_auth in ClientHello") else ()
            | NONE => ()
          val () =
            case TlsWire.findExt (#extensions ch, TlsWire.extSct) of
              SOME d => if Word8Vector.length d <> 0 then alertFail (TlsError.DecodeError, "TLS-CH-SCT", "non-empty SCT extension in ClientHello") else ()
            | NONE => ()
          val clientOfferedEarly = isSome (TlsWire.findExt (#extensions ch, TlsWire.extEarlyData))
          val suite =
            case pickServerSuite (cfg, #cipherSuites ch, TlsTypes.Tls13) of
              SOME s => s
            | NONE => alertFail (TlsError.HandshakeFailure, "TLS-13-NO-SUITE", "no mutually supported TLS 1.3 cipher suite")
          val () =
            case !(#hrrSuite st) of
              SOME prev => if prev <> suite then alertFail (TlsError.IllegalParameter, "TLS-HRR-CH2-SUITE", "CH2 did not preserve HRR cipher suite") else ()
            | NONE => ()
          val h = TlsTypes.suiteHash suite
          val () = #clientRandom st := #random ch
          val () = #legacySessionId st := #legacySessionId ch
          val () = #sni st := sniOpt
          val chosenAlpn = selectAlpn (cfg, sniOpt, alpnOffered)
          val () = #alpn st := chosenAlpn
          val () =
            case (#wireMode st, TlsWire.findExt (#extensions ch, TlsWire.extQuicTransportParams)) of
              (QuicMode _, SOME tp) => #peerTransportParams st := SOME tp
            | (QuicMode _, NONE) => alertFail (TlsError.MissingExtension, "TLS-QUIC-NO-TP", "client omitted quic_transport_parameters")
            | _ => ()
          val () =
            #clientRequestedPha st :=
              (#wireMode st = TlsMode andalso isSome (TlsWire.findExt (#extensions ch, TlsWire.extPostHandshakeAuth)))

          (* RFC 8446 section 4.2.8: key_share requires supported_groups, and every key_share group must be in supported_groups *)
          val () =
            if null groupsOffered then
              alertFail (TlsError.MissingExtension, "TLS-13-NO-GROUPS", "TLS 1.3 ClientHello missing supported_groups")
            else ()
          val clientShares =
            case TlsWire.findExt (#extensions ch, TlsWire.extKeyShare) of
              SOME d => TlsWire.decodeKeyShareClient d
            | NONE => alertFail (TlsError.MissingExtension, "TLS-13-NO-KS", "TLS 1.3 ClientHello missing key_share")
          val () =
            List.app (fn ks =>
              if not (List.exists (fn g => g = #group ks) groupsOffered) then
                alertFail (TlsError.IllegalParameter, "TLS-13-KS-UNOFFERED", "ClientHello key_share group not in supported_groups")
              else ()) clientShares
          (* RFC 8446 section 4.2.9: pre_shared_key MUST be accompanied by psk_key_exchange_modes *)
          val () =
            if isSome (TlsWire.findExt (#extensions ch, TlsWire.extPreSharedKey))
               andalso not (isSome (TlsWire.findExt (#extensions ch, TlsWire.extPskKeyExchangeModes))) then
              alertFail (TlsError.MissingExtension, "TLS-13-NO-PSK-MODES", "pre_shared_key offered without psk_key_exchange_modes")
            else ()
          fun findMatchingShare [] = NONE
            | findMatchingShare (g :: gs) =
                (case List.find (fn ks => #group ks = TlsTypes.groupCode g) clientShares of
                   SOME ks => SOME (g, #keyExchange ks)
                 | NONE => findMatchingShare gs)
          val matchedShareOpt = findMatchingShare (#namedGroups cfg)
        in
          case matchedShareOpt of
            NONE =>
              if isSecond then alertFail (TlsError.IllegalParameter, "TLS-HRR-CH2-KS", "CH2 missing requested HelloRetryRequest key_share")
              else
                (* Find first mutually supported group in supported_groups -> emit HelloRetryRequest! *)
                let
                  val hrrGrp =
                    case List.find (fn g => List.exists (fn w => w = TlsTypes.groupCode g) groupsOffered) (#namedGroups cfg) of
                      SOME g => g
                    | NONE => alertFail (TlsError.HandshakeFailure, "TLS-13-NO-GRP", "no mutually supported key-exchange group")
                  val tr1 = TlsKeySchedule.updateTranscript (!(#transcript st), framed)
                  val trComp = TlsKeySchedule.replaceWithMessageHash (tr1, h)
                  val hrrMsg = TlsWire.encodeServerHello {
                    legacyVersion = 0wx0303,
                    random = TlsWire.hrrMagic,
                    legacySessionIdEcho = #legacySessionId ch,
                    cipherSuite = TlsTypes.suiteCode suite,
                    compressionMethod = 0w0,
                    extensions = [
                      {extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsServer 0wx0304},
                      {extType = TlsWire.extKeyShare, data = TlsWire.encodeKeyShareHrr (TlsTypes.groupCode hrrGrp)}
                    ]
                  }
                  val () = #transcript st := TlsKeySchedule.updateTranscript (trComp, hrrMsg)
                  val () = #hrrGroup st := SOME hrrGrp
                  val () = #hrrSuite st := SOME suite
                  val () = #stage st := SWaitClientHello2
                  val ccs = if #wireMode st = TlsMode andalso #middleboxCompat cfg then [EmitDummyCcs] else []
                  val skipActs =
                    if clientOfferedEarly andalso #wireMode st = TlsMode then
                      [SkipRejectedEarlyData (Int.max (#maxEarlyDataBytes cfg, #maxEarlyDataBytes (#limits cfg)))]
                    else []
                in Actions ([EmitHandshake (Initial, hrrMsg)] @ ccs @ skipActs) end
          | SOME (grp, clientPubBytes) =>
              let
                val () =
                  case !(#hrrGroup st) of
                    SOME hg => if hg <> grp then alertFail (TlsError.IllegalParameter, "TLS-HRR-CH2-GRP", "CH2 key_share group did not match HRR") else ()
                  | NONE => ()
                (* Try PSK resumption if server has ticketKeyRing & client offered psk_dhe_ke + pre_shared_key *)
                val pskResult : (int * TlsSession.ticket_state * Word8Vector.vector) option =
                  case (#ticketKeyRing cfg, TlsWire.findExt (#extensions ch, TlsWire.extPskKeyExchangeModes),
                        TlsWire.findExt (#extensions ch, TlsWire.extPreSharedKey), #pskBindersBytes ch) of
                    (SOME ring, SOME modesData, SOME pskData, SOME bindersBytes) =>
                      let
                        val modes = TlsWire.decodePskModes modesData
                        val hasPskDhe = List.exists (fn m => m = 0w1) modes
                      in
                        if not hasPskDhe then NONE
                        else
                          let
                            val {identities, binders, ...} = TlsWire.decodePskClient pskData
                            val (nowSec, _) = DateTime.instantToEpochSeconds (#clock cfg ())
                            val truncCh = Word8VectorSlice.vector (Word8VectorSlice.slice (framed, 0, SOME (Word8Vector.length framed - bindersBytes)))
                            val trTrunc = TlsKeySchedule.updateTranscript (!(#transcript st), truncCh)
                            val thTrunc = TlsKeySchedule.transcriptHash (trTrunc, h)
                            fun tryPsk (_, [], _) = NONE
                              | tryPsk (_, _, []) = NONE
                              | tryPsk (idx, id :: ids, bn :: bns) =
                                  (case TlsSession.openTicket (ring, #identity id, nowSec) of
                                     SOME ts =>
                                       let
                                         val clientCertOk =
                                           case #clientAuth cfg of
                                             TlsConfig.RequireAnyClientCert => isSome (#clientCertDer ts)
                                           | TlsConfig.RequireAndVerifyClientCert => isSome (#clientCertDer ts)
                                           | _ => true
                                       in
                                         if #version ts = TlsTypes.Tls13
                                            andalso TlsTypes.suiteHash (#cipherSuite ts) = h
                                            andalso #serverName ts = sniOpt
                                            andalso clientCertOk then
                                           let
                                             val es = TlsKeySchedule.earlySecret {hash = h, psk = SOME (#secret ts)}
                                             val fk = TlsKeySchedule.finishedKey {hash = h, baseKey = TlsKeySchedule.binderKey {hash = h, earlySecret = es, external = false}}
                                             val expBn = TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = fk, transcriptHash = thTrunc}
                                           in
                                             if ConstantTime.equalBytes (expBn, bn) then SOME (idx, ts, es)
                                             else alertFail (TlsError.DecryptError, "TLS-PSK-BINDER", "PSK binder verification failed")
                                           end
                                         else tryPsk (idx + 1, ids, bns)
                                       end
                                   | NONE => tryPsk (idx + 1, ids, bns))
                          in tryPsk (0, identities, binders) end
                      end
                  | _ => NONE

                val (resumed, pskIdxOpt, earlySec, pskStateOpt) =
                  case pskResult of
                    SOME (idx, ts, es) => (true, SOME idx, es, SOME ts)
                  | NONE => (false, NONE, TlsKeySchedule.earlySecret {hash = h, psk = NONE}, NONE)

                (* Check 0-RTT early_data eligibility *)
                val acceptEarly =
                  resumed andalso (not isSecond) andalso (#maxEarlyDataBytes cfg > 0)
                  andalso isSome (TlsWire.findExt (#extensions ch, TlsWire.extEarlyData))
                  andalso (case pskStateOpt of
                             SOME ts =>
                               #cipherSuite ts = suite
                               andalso #alpnProtocol ts = chosenAlpn
                               andalso #serverName ts = sniOpt
                               andalso #maxEarlyData ts > 0
                               andalso (case #antiReplay cfg of
                                          NONE => true
                                        | SOME ar => TlsSession.checkAndRecordReplay (ar, #secret ts, NetDeadline.clock ()))
                           | NONE => false)

                val srvIdentOpt =
                  if resumed then NONE
                  else
                    let
                      (* RFC 8446 section 4.2.3: signature_algorithms is mandatory when authenticating via certificate *)
                      val () =
                        if null sigsOffered then
                          alertFail (TlsError.MissingExtension, "TLS-13-NO-SIGS", "TLS 1.3 ClientHello missing signature_algorithms")
                        else ()
                    in
                      case #selectIdentity cfg chi of
                        SOME si => SOME si
                      | NONE => alertFail (if isSome sniOpt then TlsError.UnrecognizedName else TlsError.HandshakeFailure,
                                           "TLS-SRV-ID", "no server certificate identity matched ClientHello")
                    end

                val srvKx = generateKx (#rng cfg, grp)
                val sharedSecret =
                  case agreeKx (#priv srvKx, clientPubBytes) of
                    SOME ss => ss
                  | NONE => alertFail (TlsError.IllegalParameter, "TLS-13-CLI-KS", "invalid client key_share public key")
                val srvRand = CryptoRandom.bytes (#rng cfg) 32
                val () = #serverRandom st := srvRand
                val shExts =
                  [{extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsServer 0wx0304},
                   {extType = TlsWire.extKeyShare, data = TlsWire.encodeKeyShareServer {group = TlsTypes.groupCode grp, keyExchange = #pubBytes srvKx}}]
                  @ (case pskIdxOpt of SOME idx => [{extType = TlsWire.extPreSharedKey, data = TlsWire.encodePskServer idx}] | NONE => [])
                val shMsg = TlsWire.encodeServerHello {
                  legacyVersion = 0wx0303, random = srvRand, legacySessionIdEcho = #legacySessionId ch,
                  cipherSuite = TlsTypes.suiteCode suite, compressionMethod = 0w0, extensions = shExts
                }
                val trAfterCh = TlsKeySchedule.updateTranscript (!(#transcript st), framed)
                val trAfterSh = TlsKeySchedule.updateTranscript (trAfterCh, shMsg)
                val chToShHash = TlsKeySchedule.transcriptHash (trAfterSh, h)
                val hsSec = TlsKeySchedule.handshakeSecret {hash = h, earlySecret = earlySec, sharedSecret = sharedSecret}
                val {client = cHs, server = sHs} = TlsKeySchedule.handshakeTrafficSecrets {hash = h, handshakeSecret = hsSec, chToShHash = chToShHash}
                val () = logSecret (#keyLog cfg, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", #random ch, cHs)
                val () = logSecret (#keyLog cfg, "SERVER_HANDSHAKE_TRAFFIC_SECRET", #random ch, sHs)

                val acts = ref ([EmitHandshake (Initial, shMsg)] : action list)
                fun emit a = acts := a :: !acts
                val () = if #wireMode st = TlsMode andalso #middleboxCompat cfg andalso not isSecond then emit EmitDummyCcs else ()
                val () = emit (SetWriteSecret (Handshake, suite, sHs))
                val () =
                  if acceptEarly then
                    let
                      val cets = TlsKeySchedule.clientEarlyTrafficSecret {hash = h, earlySecret = earlySec, chHash = TlsKeySchedule.transcriptHash (trAfterCh, h)}
                      val () = logSecret (#keyLog cfg, "CLIENT_EARLY_TRAFFIC_SECRET", #random ch, cets)
                    in
                      emit (SetReadSecret (EarlyData, suite, cets));
                      (* In QUIC, packet spaces are concurrent: Handshake read secret must also be installed immediately! *)
                      if #wireMode st <> TlsMode then emit (SetReadSecret (Handshake, suite, cHs)) else ()
                    end
                  else
                    (emit (SetReadSecret (Handshake, suite, cHs));
                     if clientOfferedEarly andalso #wireMode st = TlsMode then
                       emit (SkipRejectedEarlyData (Int.max (#maxEarlyDataBytes cfg, #maxEarlyDataBytes (#limits cfg))))
                     else ())

                (* Record size limit negotiation *)
                val peerRecLimOpt = Option.map TlsWire.decodeRecordSizeLimit (TlsWire.findExt (#extensions ch, TlsWire.extRecordSizeLimit))
                val () = case peerRecLimOpt of SOME rl => emit (SetRecordSizeLimit (Int.min (rl, #maxFragmentLen (#limits cfg)))) | NONE => ()

                (* EncryptedExtensions *)
                val eeExts =
                  (if isSome sniOpt then [{extType = TlsWire.extServerName, data = Word8Vector.fromList []}] else [])
                  @ (case chosenAlpn of SOME p => [{extType = TlsWire.extAlpn, data = TlsWire.encodeAlpn [p]}] | NONE => [])
                  @ (case (peerRecLimOpt, #recordSizeLimit cfg) of
                       (SOME _, SOME myLim) => [{extType = TlsWire.extRecordSizeLimit, data = TlsWire.encodeRecordSizeLimit myLim}]
                     | _ => [])
                  @ (if acceptEarly then [{extType = TlsWire.extEarlyData, data = Word8Vector.fromList []}] else [])
                  @ (case #wireMode st of QuicMode {localTransportParams} => [{extType = TlsWire.extQuicTransportParams, data = localTransportParams}] | TlsMode => [])
                val eeMsg = TlsWire.encodeEncryptedExtensions eeExts
                val () = emit (EmitHandshake (Handshake, eeMsg))
                val trRef = ref (TlsKeySchedule.updateTranscript (trAfterSh, eeMsg))

                (* Optional CertificateRequest for mTLS (when not resuming) *)
                val wantClientCert = (not resumed) andalso (#clientAuth cfg <> TlsConfig.NoClientAuth)
                val () =
                  if wantClientCert then
                    let
                      val caNames =
                        case #clientCaNames cfg of
                          SOME ns => ns
                        | NONE => List.map #subject (PkiTrustStore.roots (#clientTrustStore cfg))
                      val crExts =
                        [{extType = TlsWire.extSignatureAlgorithms, data = TlsWire.encodeU16List (List.map PkiAlg.tlsSchemeCode (#signatureSchemes cfg))}]
                        @ (if null caNames then [] else [{extType = TlsWire.extCertificateAuthorities, data = TlsWire.encodeCertAuthorities (List.map PkiName.encodeDer caNames)}])
                      val crMsg = TlsWire.encodeCertificateRequest13 {context = Word8Vector.fromList [], extensions = crExts}
                    in emit (EmitHandshake (Handshake, crMsg)); trRef := TlsKeySchedule.updateTranscript (!trRef, crMsg) end
                  else ()

                (* Server Certificate + CertificateVerify when not resuming *)
                val () =
                  case srvIdentOpt of
                    NONE =>
                      (case pskStateOpt of
                         SOME ts =>
                           (case #clientCertDer ts of
                              SOME der =>
                                let val c = X509.parseDerWith (PkiConfig.WebPkiCompat, #pkiLimits (#limits cfg)) der
                                in #peerCerts st := [c]; #verifiedChain st := [c] end
                            | NONE => ())
                       | NONE => ())
                  | SOME {identity = {privateKey, chain}, ocspStaple, sctList} =>
                      if null chain then alertFail (TlsError.InternalError, "TLS-SRV-CERT", "server identity has empty certificate chain")
                      else
                        let
                          val leaf = hd chain
                          val sc =
                            case pickTls13SigScheme (#signatureSchemes cfg, sigsOffered, privateKey, SOME leaf) of
                              SOME s => s
                            | NONE => alertFail (TlsError.HandshakeFailure, "TLS-SRV-SIG", "no mutually supported TLS 1.3 signature scheme for server key")
                          val clientWantedOcsp = isSome (TlsWire.findExt (#extensions ch, TlsWire.extStatusRequest))
                          val clientWantedSct = isSome (TlsWire.findExt (#extensions ch, TlsWire.extSct))
                          val leafExts =
                            (case (clientWantedOcsp, ocspStaple) of (true, SOME der) => [{extType = TlsWire.extStatusRequest, data = TlsWire.encodeStatusRequestOcsp der}] | _ => [])
                            @ (case (clientWantedSct, sctList) of (true, SOME scts) => [{extType = TlsWire.extSct, data = scts}] | _ => [])
                          val entries =
                            {certDer = #rawDer leaf, extensions = leafExts}
                            :: List.map (fn c => {certDer = #rawDer c, extensions = []}) (tl chain)
                          val certMsg = TlsWire.encodeCertificate13 {context = Word8Vector.fromList [], entries = entries}
                          val () = emit (EmitHandshake (Handshake, certMsg))
                          val () = trRef := TlsKeySchedule.updateTranscript (!trRef, certMsg)
                          val cvIn = TlsKeySchedule.certVerifyInput {isServer = true, transcriptHash = TlsKeySchedule.transcriptHash (!trRef, h)}
                          val sigBytes = PkiKey.signTlsScheme (#rng cfg) {key = privateKey, scheme = sc, data = cvIn}
                          val cvMsg = TlsWire.encodeCertificateVerify {sigScheme = PkiAlg.tlsSchemeCode sc, sigBytes = sigBytes}
                          val () = emit (EmitHandshake (Handshake, cvMsg))
                          val () = trRef := TlsKeySchedule.updateTranscript (!trRef, cvMsg)
                        in () end

                (* Server Finished *)
                val sFk = TlsKeySchedule.finishedKey {hash = h, baseKey = sHs}
                val sfMsg = TlsWire.encodeFinished (TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = sFk, transcriptHash = TlsKeySchedule.transcriptHash (!trRef, h)})
                val () = emit (EmitHandshake (Handshake, sfMsg))
                val () = trRef := TlsKeySchedule.updateTranscript (!trRef, sfMsg)

                val chToSfHash = TlsKeySchedule.transcriptHash (!trRef, h)
                val mSec = TlsKeySchedule.masterSecret {hash = h, handshakeSecret = hsSec}
                val {client = cApp, server = sApp, exporter = expMaster} = TlsKeySchedule.appTrafficSecrets {hash = h, masterSecret = mSec, chToSfHash = chToSfHash}
                val () = logSecret (#keyLog cfg, "CLIENT_TRAFFIC_SECRET_0", #random ch, cApp)
                val () = logSecret (#keyLog cfg, "SERVER_TRAFFIC_SECRET_0", #random ch, sApp)
                val () = logSecret (#keyLog cfg, "EXPORTER_SECRET", #random ch, expMaster)
                val () = emit (SetWriteSecret (Application, suite, sApp))

                val () = #transcript st := !trRef
                val () = #suite st := SOME suite
                val () = #namedGroup st := SOME grp
                val () = #resumed st := resumed
                val () = #earlyDataAccepted st := acceptEarly
                val () = #clientHsSecret st := SOME cHs
                val () = #serverHsSecret st := SOME sHs
                val () = #clientAppSecret st := SOME cApp
                val () = #serverAppSecret st := SOME sApp
                val () = #masterSecret st := SOME mSec
                val () = #exporterMaster st := SOME expMaster
                val () =
                  #stage st := (if acceptEarly andalso #wireMode st = TlsMode then SWaitEndOfEarlyData
                                else if wantClientCert then SWaitClientCert
                                else SWaitClientFinished)
              in Actions (List.rev (!acts)) end
        end
    end

  fun serverHandleClientCert (st : server_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val cfg = #cfg st
      val lim = #limits cfg
      val {context, entries} = TlsWire.decodeCertificate13 {maxChainBytes = #maxCertChainBytes lim, maxChainLen = #maxCertChainLen lim} body
      val () = if Word8Vector.length context <> 0 then alertFail (TlsError.IllegalParameter, "TLS-CLI-CERT-CTX", "handshake client Certificate must have empty context") else ()
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
    in
      if null entries then
        case #clientAuth cfg of
          TlsConfig.RequireAnyClientCert => alertFail (TlsError.CertificateRequired, "TLS-MTLS-REQ", "client certificate required")
        | TlsConfig.RequireAndVerifyClientCert => alertFail (TlsError.CertificateRequired, "TLS-MTLS-REQ", "verified client certificate required")
        | _ => (#stage st := SWaitClientFinished; Actions [])
      else
        let
          val () =
            List.app (fn {extensions, ...} =>
              if not (null extensions) then
                alertFail (TlsError.UnsupportedExtension, "TLS-CLI-CERT-EXT", "unsolicited extension in client CertificateEntry")
              else ()) entries
          val certs = List.map (fn {certDer, ...} =>
            X509.parseDerWith (PkiConfig.WebPkiCompat, #pkiLimits lim) certDer
            handle PkiConfig.PkiError {kind, message, ...} => alertFail (TlsError.pkiErrorToAlert kind, "TLS-CLI-CERT", message)) entries
          val () = #peerCerts st := certs
          val () = #stage st := SWaitClientCertVerify
        in Actions [] end
    end

  fun serverHandleClientCertVerify (st : server_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val {sigScheme, sigBytes} = TlsWire.decodeCertificateVerify body
      val suite = Option.valOf (!(#suite st))
      val h = TlsTypes.suiteHash suite
      val leaf = hd (!(#peerCerts st))
      val sc =
        case PkiAlg.tlsSchemeFromCode sigScheme of
          SOME s => s
        | NONE => alertFail (TlsError.IllegalParameter, "TLS-CLI-CV-SC", "unknown client CertificateVerify SignatureScheme")
      val () = if not (isTls13AllowedSigScheme (sc, X509.isRsaPssPublicKey leaf)) then
                 alertFail (TlsError.IllegalParameter, "TLS-CLI-CV-SC", "disallowed client TLS 1.3 SignatureScheme")
               else if not (List.exists (fn offered => offered = sc) (#signatureSchemes (#cfg st))) then
                 alertFail (TlsError.IllegalParameter, "TLS-CLI-CV-UNOFFERED", "client selected unoffered SignatureScheme in CertificateVerify")
               else ()
      val content = TlsKeySchedule.certVerifyInput {isServer = false, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)}
      val () = if not (PkiKey.verifyTlsScheme {key = #publicKey leaf, scheme = sc, data = content, sigBytes = sigBytes}) then
                 alertFail (TlsError.DecryptError, "TLS-CLI-CV-SIG", "client CertificateVerify signature invalid")
               else ()
      val () =
        case #clientAuth (#cfg st) of
          TlsConfig.VerifyClientCertIfGiven =>
            let val res = runServerClientCertVerify (#cfg st, !(#peerCerts st))
            in
              if not (#valid res) then
                raise TlsError.Error {kind = TlsError.CertificateError res, code = "TLS-MTLS-VERIFY", message = "client certificate verification failed"}
              else #verifiedChain st := #verifiedChain res
            end
        | TlsConfig.RequireAndVerifyClientCert =>
            let val res = runServerClientCertVerify (#cfg st, !(#peerCerts st))
            in
              if not (#valid res) then
                raise TlsError.Error {kind = TlsError.CertificateError res, code = "TLS-MTLS-VERIFY", message = "client certificate verification failed"}
              else #verifiedChain st := #verifiedChain res
            end
        | _ => ()
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
      val () = #stage st := SWaitClientFinished
    in Actions [] end

  fun serverHandleClientFinished (st : server_state, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val cfg = #cfg st
      val suite = Option.valOf (!(#suite st))
      val h = TlsTypes.suiteHash suite
      val hLen = TlsTypes.suiteHashLen suite
      val () = if Word8Vector.length body <> hLen then alertFail (TlsError.DecodeError, "TLS-CF-LEN", "invalid Client Finished length") else ()
      val cHs = Option.valOf (!(#clientHsSecret st))
      val cFk = TlsKeySchedule.finishedKey {hash = h, baseKey = cHs}
      val expected = TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = cFk, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)}
      val () = if not (ConstantTime.equalBytes (expected, body)) then alertFail (TlsError.DecryptError, "TLS-CF-MAC", "Client Finished verify_data mismatch") else ()
      val () = #transcript st := TlsKeySchedule.updateTranscript (!(#transcript st), framed)
      val resMaster = TlsKeySchedule.resumptionMasterSecret {
        hash = h, masterSecret = Option.valOf (!(#masterSecret st)),
        chToCfHash = TlsKeySchedule.transcriptHash (!(#transcript st), h)
      }
      val () = #resumptionMaster st := SOME resMaster
      val cApp = Option.valOf (!(#clientAppSecret st))
      val acts = ref ([SetReadSecret (Application, suite, cApp)] : action list)
      fun emit a = acts := a :: !acts

      (* Emit NewSessionTicket(s) if ticketKeyRing configured *)
      val () =
        case #ticketKeyRing cfg of
          NONE => ()
        | SOME ring =>
            let
              val (nowSec, _) = DateTime.instantToEpochSeconds (#clock cfg ())
              val nTix = #sessionTicketsPerConn cfg
              fun sendOne i =
                if i >= nTix then ()
                else
                  let
                    val nonce = Word8Vector.fromList [Word8.fromInt i]
                    val psk = TlsKeySchedule.resumptionPsk {hash = h, resumptionMaster = resMaster, ticketNonce = nonce}
                    val ageAddBytes = CryptoRandom.bytes (#rng cfg) 4
                    val ageAdd =
                      Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (ageAddBytes, 0))), 0w24),
                      Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (ageAddBytes, 1))), 0w16),
                      Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (ageAddBytes, 2))), 0w8),
                                  Word32.fromInt (Word8.toInt (Word8Vector.sub (ageAddBytes, 3))))))
                    val lifeSecs = 86400
                    val ts : TlsSession.ticket_state = {
                      version = TlsTypes.Tls13,
                      cipherSuite = suite,
                      secret = psk,
                      issuedEpochSecs = nowSec,
                      lifetimeSecs = lifeSecs,
                      ageAdd = ageAdd,
                      maxEarlyData = #maxEarlyDataBytes cfg,
                      alpnProtocol = !(#alpn st),
                      serverName = !(#sni st),
                      extendedMasterSecret = true,
                      clientCertDer = case !(#peerCerts st) of c :: _ => SOME (#rawDer c) | [] => NONE
                    }
                    val ticketBytes = TlsSession.sealTicket (#rng cfg, ring, ts)
                    val nstExts =
                      if #maxEarlyDataBytes cfg > 0 then
                        [{extType = TlsWire.extEarlyData, data = TlsWire.encodeEarlyDataNst (#maxEarlyDataBytes cfg)}]
                      else []
                    val nstMsg = TlsWire.encodeNewSessionTicket13 {
                      lifetimeSecs = Word32.fromInt lifeSecs,
                      ageAdd = ageAdd,
                      nonce = nonce,
                      ticket = ticketBytes,
                      extensions = nstExts
                    }
                  in emit (EmitHandshake (Application, nstMsg)); sendOne (i + 1) end
            in sendOne 0 end

      val info : TlsTypes.connection_info = {
        version = TlsTypes.Tls13,
        cipherSuite = suite,
        namedGroup = !(#namedGroup st),
        alpnProtocol = !(#alpn st),
        serverName = !(#sni st),
        peerCertificates = !(#peerCerts st),
        verifiedChain = !(#verifiedChain st),
        ocspResponse = NONE,
        ocspStatus = NONE,
        sctList = NONE,
        validScts = 0,
        resumed = !(#resumed st),
        earlyDataAccepted = !(#earlyDataAccepted st),
        extendedMasterSecret = true,
        keyUpdates = !(#keyUpdates st)
      }
      val () = #connInfo st := SOME info
      val () = #stage st := SEstablished
      val () = emit (HandshakeDone info)
    in Actions (List.rev (!acts)) end

  fun serverHandlePostHandshake (st : server_state, msgType : Word8.word, framed : Word8Vector.vector, body : Word8Vector.vector) : feed_result =
    let
      val cfg = #cfg st
      val suite = Option.valOf (!(#suite st))
      val h = TlsTypes.suiteHash suite
    in
      if msgType = TlsWire.hsKeyUpdate then
        let
          val () =
            if #wireMode st <> TlsMode then
              alertFail (TlsError.UnexpectedMessage, "TLS-QUIC-KU", "TLS KeyUpdate is forbidden in QUIC (RFC 9001 section 6)")
            else ()
          val () = #keyUpdates st := !(#keyUpdates st) + 1
          val () = if !(#keyUpdates st) > #maxKeyUpdates (#limits cfg) then
                     TlsError.raiseError (TlsError.LimitExceeded "KeyUpdate flood", "TLS-KU-LIMIT", "exceeded maxKeyUpdates")
                   else ()
          val reqPeer = TlsWire.decodeKeyUpdate body
          val nextC = TlsKeySchedule.nextTrafficSecret {hash = h, secret = Option.valOf (!(#clientAppSecret st))}
          val () = #clientAppSecret st := SOME nextC
          val () =
            case !(#connInfo st) of
              SOME i => #connInfo st := SOME {
                version = #version i, cipherSuite = #cipherSuite i, namedGroup = #namedGroup i,
                alpnProtocol = #alpnProtocol i, serverName = #serverName i, peerCertificates = #peerCertificates i,
                verifiedChain = #verifiedChain i, ocspResponse = #ocspResponse i, ocspStatus = #ocspStatus i,
                sctList = #sctList i, validScts = #validScts i, resumed = #resumed i,
                earlyDataAccepted = #earlyDataAccepted i, extendedMasterSecret = #extendedMasterSecret i,
                keyUpdates = !(#keyUpdates st)
              }
            | NONE => ()
          val reply =
            if reqPeer then
              let
                val kuMsg = TlsWire.encodeKeyUpdate false
                val nextS = TlsKeySchedule.nextTrafficSecret {hash = h, secret = Option.valOf (!(#serverAppSecret st))}
                val () = #serverAppSecret st := SOME nextS
              in [EmitHandshake (Application, kuMsg), SetWriteSecret (Application, suite, nextS)] end
            else []
        in Actions (SetReadSecret (Application, suite, nextC) :: reply) end
      else
        case (!(#phaStage st), msgType) of
          (PhaWaitCert, t) =>
            if t = TlsWire.hsCertificate then
              let
                val lim = #limits cfg
                val {context, entries} = TlsWire.decodeCertificate13 {maxChainBytes = #maxCertChainBytes lim, maxChainLen = #maxCertChainLen lim} body
                val () = if SOME context <> !(#pendingPhaCtx st) then alertFail (TlsError.IllegalParameter, "TLS-PHA-CTX", "post-handshake Certificate context mismatch") else ()
                val () =
                  List.app (fn {extensions, ...} =>
                    if not (null extensions) then
                      alertFail (TlsError.UnsupportedExtension, "TLS-PHA-CERT-EXT", "unsolicited extension in post-handshake client CertificateEntry")
                    else ()) entries
                val certs = List.map (fn {certDer, ...} =>
                  X509.parseDerWith (PkiConfig.WebPkiCompat, #pkiLimits lim) certDer
                  handle PkiConfig.PkiError {kind, message, ...} => alertFail (TlsError.pkiErrorToAlert kind, "TLS-PHA-CERT", message)) entries
                val () = #pendingPhaCerts st := certs
                val () = #pendingPhaTranscript st := SOME (TlsKeySchedule.updateTranscript (Option.valOf (!(#pendingPhaTranscript st)), framed))
                val () = #phaStage st := (if null certs then PhaWaitFinished else PhaWaitCertVerify)
              in Actions [] end
            else alertFail (TlsError.UnexpectedMessage, "TLS-PHA-STATE", "expected post-handshake Certificate")
        | (PhaWaitCertVerify, t) =>
            if t = TlsWire.hsCertificateVerify then
              let
                val {sigScheme, sigBytes} = TlsWire.decodeCertificateVerify body
                val leaf = case !(#pendingPhaCerts st) of c :: _ => c | [] => alertFail (TlsError.UnexpectedMessage, "TLS-PHA-CV", "CertificateVerify without Certificate")
                val sc = case PkiAlg.tlsSchemeFromCode sigScheme of SOME s => s | NONE => alertFail (TlsError.IllegalParameter, "TLS-PHA-SC", "unknown scheme")
                val () =
                  if not (isTls13AllowedSigScheme (sc, X509.isRsaPssPublicKey leaf)) then
                    alertFail (TlsError.IllegalParameter, "TLS-PHA-SC", "disallowed post-handshake TLS 1.3 SignatureScheme")
                  else if not (List.exists (fn offered => offered = sc) (#signatureSchemes cfg)) then
                    alertFail (TlsError.IllegalParameter, "TLS-PHA-UNOFFERED", "post-handshake client selected unoffered SignatureScheme")
                  else ()
                val tr = Option.valOf (!(#pendingPhaTranscript st))
                val content = TlsKeySchedule.certVerifyInput {isServer = false, transcriptHash = TlsKeySchedule.transcriptHash (tr, h)}
                val () = if not (PkiKey.verifyTlsScheme {key = #publicKey leaf, scheme = sc, data = content, sigBytes = sigBytes}) then
                           alertFail (TlsError.DecryptError, "TLS-PHA-SIG", "post-handshake CertificateVerify invalid")
                         else ()
                val () = #pendingPhaTranscript st := SOME (TlsKeySchedule.updateTranscript (tr, framed))
                val () = #phaStage st := PhaWaitFinished
              in Actions [] end
            else alertFail (TlsError.UnexpectedMessage, "TLS-PHA-STATE", "expected post-handshake CertificateVerify")
        | (PhaWaitFinished, t) =>
            if t = TlsWire.hsFinished then
              let
                val hLen = TlsTypes.suiteHashLen suite
                val () = if Word8Vector.length body <> hLen then alertFail (TlsError.DecodeError, "TLS-PHA-FIN-LEN", "invalid post-handshake Finished length") else ()
                val tr = Option.valOf (!(#pendingPhaTranscript st))
                val fk = TlsKeySchedule.finishedKey {hash = h, baseKey = Option.valOf (!(#clientAppSecret st))}
                val exp = TlsKeySchedule.finishedVerifyData {hash = h, finishedKey = fk, transcriptHash = TlsKeySchedule.transcriptHash (tr, h)}
                val () = if not (ConstantTime.equalBytes (exp, body)) then alertFail (TlsError.DecryptError, "TLS-PHA-FIN", "post-handshake Finished mismatch") else ()
                val certs = !(#pendingPhaCerts st)
                val vChain =
                  if null certs then []
                  else
                    let val res = runServerClientCertVerify (cfg, certs)
                    in if not (#valid res) then raise TlsError.Error {kind = TlsError.CertificateError res, code = "TLS-PHA-VERIFY", message = "post-handshake client cert invalid"}
                       else #verifiedChain res end
                val () = #peerCerts st := certs
                val () = #verifiedChain st := vChain
                val () = #phaStage st := PhaNone
                val () = #pendingPhaCtx st := NONE
                val () = #pendingPhaCerts st := []
                val () = #pendingPhaTranscript st := NONE
                val () =
                  case !(#connInfo st) of
                    SOME i => #connInfo st := SOME {
                      version = #version i, cipherSuite = #cipherSuite i, namedGroup = #namedGroup i,
                      alpnProtocol = #alpnProtocol i, serverName = #serverName i, peerCertificates = certs,
                      verifiedChain = vChain, ocspResponse = #ocspResponse i, ocspStatus = #ocspStatus i,
                      sctList = #sctList i, validScts = #validScts i, resumed = #resumed i,
                      earlyDataAccepted = #earlyDataAccepted i, extendedMasterSecret = #extendedMasterSecret i,
                      keyUpdates = #keyUpdates i
                    }
                  | NONE => ()
              in Actions [] end
            else alertFail (TlsError.UnexpectedMessage, "TLS-PHA-STATE", "expected post-handshake Finished")
        | (PhaNone, _) => alertFail (TlsError.UnexpectedMessage, "TLS-13-SRV-POST", "unexpected post-handshake message on server")
    end

  (* ---- Unified Handshake Message Dispatcher ---- *)

  fun feedHandshake (st : state, msgType : Word8.word, body : Word8Vector.vector) : feed_result =
    let val framed = TlsWire.frameHandshake (msgType, body)
    in
      case st of
        Client cs =>
          (case (!(#stage cs), msgType) of
             (CWaitServerHello, t) =>
               if t = TlsWire.hsServerHello then clientHandleServerHello (cs, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected ServerHello")
           | (CWaitEncryptedExtensions, t) =>
               if t = TlsWire.hsEncryptedExtensions then clientHandleEncryptedExtensions (cs, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected EncryptedExtensions")
           | (CWaitCertOrCertReq, t) =>
               if t = TlsWire.hsCertificateRequest then
                 let
                   val {context, extensions} = TlsWire.decodeCertificateRequest13 body
                   val () = if Word8Vector.length context <> 0 then alertFail (TlsError.IllegalParameter, "TLS-CR-CTX", "handshake CertificateRequest must have empty context") else ()
                   val sigCodes = case TlsWire.findExt (extensions, TlsWire.extSignatureAlgorithms) of SOME d => TlsWire.decodeU16List d | NONE => alertFail (TlsError.MissingExtension, "TLS-CR-SIG", "CertificateRequest missing signature_algorithms")
                   val auths =
                     case TlsWire.findExt (extensions, TlsWire.extCertificateAuthorities) of
                       SOME d =>
                         (List.map PkiName.parseDer (TlsWire.decodeCertAuthorities d)
                          handle PkiConfig.PkiError {message, ...} => alertFail (TlsError.DecodeError, "TLS-CR-CA", message))
                     | NONE => []
                   val () = #serverCertReq cs := SOME {context = context, sigSchemes = sigCodes, authorities = auths}
                   val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                   val () = #stage cs := CWaitCertificate
                 in Actions [] end
               else if t = TlsWire.hsCertificate then clientHandleCertificate (cs, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected CertificateRequest or Certificate")
           | (CWaitCertificate, t) =>
               if t = TlsWire.hsCertificate then clientHandleCertificate (cs, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected Certificate")
           | (CWaitCertVerify, t) =>
               if t = TlsWire.hsCertificateVerify then clientHandleCertVerify (cs, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected CertificateVerify")
           | (CWaitServerFinished, t) =>
               if t = TlsWire.hsFinished then clientHandleServerFinished (cs, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected Server Finished")
           | (CEstablished, t) => clientHandlePostHandshake (cs, t, body))
      | Server ss =>
          (case (!(#stage ss), msgType) of
             (SWaitClientHello, t) =>
               if t = TlsWire.hsClientHello then serverHandleClientHello (ss, framed, body, false)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected ClientHello")
           | (SWaitClientHello2, t) =>
               if t = TlsWire.hsClientHello then serverHandleClientHello (ss, framed, body, true)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected second ClientHello after HRR")
           | (SWaitEndOfEarlyData, t) =>
               if t = TlsWire.hsEndOfEarlyData then
                 let
                   val () = if Word8Vector.length body <> 0 then alertFail (TlsError.DecodeError, "TLS-EOED", "non-empty EndOfEarlyData") else ()
                   val () = #transcript ss := TlsKeySchedule.updateTranscript (!(#transcript ss), framed)
                   val () = #stage ss := SWaitClientFinished
                   val suite = Option.valOf (!(#suite ss))
                 in Actions [SetReadSecret (Handshake, suite, Option.valOf (!(#clientHsSecret ss)))] end
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected EndOfEarlyData")
           | (SWaitClientCert, t) =>
               if t = TlsWire.hsCertificate then serverHandleClientCert (ss, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected client Certificate")
           | (SWaitClientCertVerify, t) =>
               if t = TlsWire.hsCertificateVerify then serverHandleClientCertVerify (ss, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected client CertificateVerify")
           | (SWaitClientFinished, t) =>
               if t = TlsWire.hsFinished then serverHandleClientFinished (ss, framed, body)
               else alertFail (TlsError.UnexpectedMessage, "TLS-13-STATE", "expected Client Finished")
           | (SEstablished, t) => serverHandlePostHandshake (ss, t, framed, body))
    end

  fun requestKeyUpdate (st : state, requestPeerUpdate : bool) : action list =
    case st of
      Client cs =>
        if #wireMode cs <> TlsMode then
          TlsError.raiseError (TlsError.ProtocolError "TLS KeyUpdate is forbidden in QUIC", "TLS-QUIC-KU", "KeyUpdate forbidden in QUIC")
        else if !(#stage cs) <> CEstablished then
          TlsError.raiseError (TlsError.ProtocolError "cannot KeyUpdate before handshake completes", "TLS-KU-STATE", "handshake not complete")
        else
          let
            val suite = Option.valOf (!(#suite cs))
            val h = TlsTypes.suiteHash suite
            val msg = TlsWire.encodeKeyUpdate requestPeerUpdate
            val nextC = TlsKeySchedule.nextTrafficSecret {hash = h, secret = Option.valOf (!(#clientAppSecret cs))}
            val () = #clientAppSecret cs := SOME nextC
            val () = #keyUpdates cs := !(#keyUpdates cs) + 1
            val () =
              case !(#connInfo cs) of
                SOME i => #connInfo cs := SOME {
                  version = #version i, cipherSuite = #cipherSuite i, namedGroup = #namedGroup i,
                  alpnProtocol = #alpnProtocol i, serverName = #serverName i, peerCertificates = #peerCertificates i,
                  verifiedChain = #verifiedChain i, ocspResponse = #ocspResponse i, ocspStatus = #ocspStatus i,
                  sctList = #sctList i, validScts = #validScts i, resumed = #resumed i,
                  earlyDataAccepted = #earlyDataAccepted i, extendedMasterSecret = #extendedMasterSecret i,
                  keyUpdates = !(#keyUpdates cs)
                }
              | NONE => ()
          in [EmitHandshake (Application, msg), SetWriteSecret (Application, suite, nextC)] end
    | Server ss =>
        if #wireMode ss <> TlsMode then
          TlsError.raiseError (TlsError.ProtocolError "TLS KeyUpdate is forbidden in QUIC", "TLS-QUIC-KU", "KeyUpdate forbidden in QUIC")
        else if !(#stage ss) <> SEstablished then
          TlsError.raiseError (TlsError.ProtocolError "cannot KeyUpdate before handshake completes", "TLS-KU-STATE", "handshake not complete")
        else
          let
            val suite = Option.valOf (!(#suite ss))
            val h = TlsTypes.suiteHash suite
            val msg = TlsWire.encodeKeyUpdate requestPeerUpdate
            val nextS = TlsKeySchedule.nextTrafficSecret {hash = h, secret = Option.valOf (!(#serverAppSecret ss))}
            val () = #serverAppSecret ss := SOME nextS
            val () = #keyUpdates ss := !(#keyUpdates ss) + 1
            val () =
              case !(#connInfo ss) of
                SOME i => #connInfo ss := SOME {
                  version = #version i, cipherSuite = #cipherSuite i, namedGroup = #namedGroup i,
                  alpnProtocol = #alpnProtocol i, serverName = #serverName i, peerCertificates = #peerCertificates i,
                  verifiedChain = #verifiedChain i, ocspResponse = #ocspResponse i, ocspStatus = #ocspStatus i,
                  sctList = #sctList i, validScts = #validScts i, resumed = #resumed i,
                  earlyDataAccepted = #earlyDataAccepted i, extendedMasterSecret = #extendedMasterSecret i,
                  keyUpdates = !(#keyUpdates ss)
                }
              | NONE => ()
          in [EmitHandshake (Application, msg), SetWriteSecret (Application, suite, nextS)] end

  fun requestPostHandshakeAuth (st : state) : action list =
    case st of
      Client _ => TlsError.raiseError (TlsError.ProtocolError "only servers send post-handshake CertificateRequest", "TLS-PHA-ROLE", "client cannot request PHA")
    | Server ss =>
        if #wireMode ss <> TlsMode then
          TlsError.raiseError (TlsError.ProtocolError "post-handshake auth is forbidden in QUIC", "TLS-PHA-QUIC", "post-handshake auth forbidden in QUIC")
        else if !(#stage ss) <> SEstablished then
          TlsError.raiseError (TlsError.ProtocolError "cannot request PHA before established", "TLS-PHA-STATE", "handshake not complete")
        else if !(#phaStage ss) <> PhaNone then
          TlsError.raiseError (TlsError.ProtocolError "post-handshake auth already in progress", "TLS-PHA-BUSY", "post-handshake auth already pending")
        else if !(#alpn ss) = SOME "h2" then
          TlsError.raiseError (TlsError.ProtocolError "RFC 9113 section 9.2.1 forbids post-handshake auth on HTTP/2 (h2)", "TLS-PHA-H2", "post-handshake auth forbidden on h2")
        else if not (!(#clientRequestedPha ss)) then
          TlsError.raiseError (TlsError.Unsupported "peer did not advertise post_handshake_auth", "TLS-PHA-UNSUP", "peer does not support post-handshake auth")
        else
          let
            val cfg = #cfg ss
            val ctx = CryptoRandom.bytes (#rng cfg) 16
            val caNames = case #clientCaNames cfg of SOME ns => ns | NONE => List.map #subject (PkiTrustStore.roots (#clientTrustStore cfg))
            val crExts =
              [{extType = TlsWire.extSignatureAlgorithms, data = TlsWire.encodeU16List (List.map PkiAlg.tlsSchemeCode (#signatureSchemes cfg))}]
              @ (if null caNames then [] else [{extType = TlsWire.extCertificateAuthorities, data = TlsWire.encodeCertAuthorities (List.map PkiName.encodeDer caNames)}])
            val msg = TlsWire.encodeCertificateRequest13 {context = ctx, extensions = crExts}
            val () = #phaStage ss := PhaWaitCert
            val () = #pendingPhaCtx ss := SOME ctx
            val () = #pendingPhaCerts ss := []
            val () = #pendingPhaTranscript ss := SOME (TlsKeySchedule.updateTranscript (!(#transcript ss), msg))
          in [EmitHandshake (Application, msg)] end

  fun exportKeyingMaterial (st : state, {label, context, length}) : Word8Vector.vector =
    let
      val (suiteOpt, expOpt) =
        case st of
          Client cs => (!(#suite cs), !(#exporterMaster cs))
        | Server ss => (!(#suite ss), !(#exporterMaster ss))
    in
      case (suiteOpt, expOpt) of
        (SOME suite, SOME expM) =>
          TlsKeySchedule.exportKeyingMaterial13 {
            hash = TlsTypes.suiteHash suite, exporterMaster = expM,
            label = label, context = Option.getOpt (context, Word8Vector.fromList []), length = length
          }
      | _ => TlsError.raiseError (TlsError.ProtocolError "exporter unavailable before handshake completes", "TLS-EXP-STATE", "handshake not complete")
    end

  fun isEstablished (Client cs) = !(#stage cs) = CEstablished
    | isEstablished (Server ss) = !(#stage ss) = SEstablished

  fun connectionInfo (Client cs) = !(#connInfo cs)
    | connectionInfo (Server ss) = !(#connInfo ss)

  fun peerTransportParams (Client cs) = !(#peerTransportParams cs)
    | peerTransportParams (Server ss) = !(#peerTransportParams ss)

  fun earlyDataOffered (Client cs) = !(#offeredEarlyData cs)
    | earlyDataOffered (Server _) = false

  fun serverAcceptsEarlyData (Server ss) = !(#earlyDataAccepted ss) andalso !(#stage ss) = SWaitEndOfEarlyData
    | serverAcceptsEarlyData (Client _) = false
end
