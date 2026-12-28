(* TlsHs12: Pure sans-I/O RFC 5246 TLS 1.2 PFS+AEAD client/server handshake
   state machine with RFC 5746 renegotiation_info, RFC 7507 FALLBACK_SCSV,
   RFC 7627 Extended Master Secret, RFC 8446 section 4.1.3 downgrade sentinels,
   RFC 5077 stateless tickets, OCSP stapling, and mTLS (docs/plans/lib/tls.md, M6). *)
structure TlsHs12 =
struct
  datatype action =
      EmitHandshake of Word8Vector.vector
    | EmitCcs
    | SetWriteCipher of TlsRecord.cipher_state
    | SetReadCipher of TlsRecord.cipher_state
    | SetRecordSizeLimit of int
    | HandshakeDone of TlsTypes.connection_info

  fun alertFail (a, code, msg) = TlsError.raiseError (TlsError.LocalAlert a, code, msg)

  (* Pick a TLS 1.2 SignatureScheme compatible with key and peer list *)
  fun keyMatchesTls12Scheme (priv : PkiKey.private_key, sc : PkiAlg.tls_sig_scheme) : bool =
    case (priv, sc) of
      (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssRsaeSha256) => true
    | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssRsaeSha384) => true
    | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPssRsaeSha512) => true
    | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPkcs1Sha256) => true
    | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPkcs1Sha384) => true
    | (PkiKey.PrivRsa _, PkiAlg.TlsRsaPkcs1Sha512) => true
    | (PkiKey.PrivEc _, PkiAlg.TlsEcdsaSecp256r1Sha256) => true
    | (PkiKey.PrivEc _, PkiAlg.TlsEcdsaSecp384r1Sha384) => true
    | (PkiKey.PrivEc _, PkiAlg.TlsEcdsaSecp521r1Sha512) => true
    | (PkiKey.PrivEd25519 _, PkiAlg.TlsEd25519) => true
    | (PkiKey.PrivEd448 _, PkiAlg.TlsEd448) => true
    | _ => false

  fun pickTls12SigScheme (localPrefs : TlsTypes.sig_scheme list, peerCodes : Word16.word list, priv : PkiKey.private_key) : TlsTypes.sig_scheme option =
    let
      fun offered sc = null peerCodes orelse List.exists (fn w => w = PkiAlg.tlsSchemeCode sc) peerCodes
    in List.find (fn sc => offered sc andalso keyMatchesTls12Scheme (priv, sc)) localPrefs end

  fun verifyTls12Sig (pub : PkiKey.public_key, code : Word16.word, data : Word8Vector.vector, sigBytes : Word8Vector.vector) : bool =
    case PkiAlg.tlsSchemeFromCode code of
      NONE => false
    | SOME sc => PkiKey.verify {key = pub, alg = PkiAlg.tlsSchemeToSigAlg sc, data = data, sigBytes = sigBytes}

  fun signTls12 (rng : CryptoRandom.source, priv : PkiKey.private_key, sc : TlsTypes.sig_scheme, data : Word8Vector.vector) : Word8Vector.vector =
    PkiKey.sign rng {key = priv, alg = PkiAlg.tlsSchemeToSigAlg sc, data = data}

  fun randomStartExplicit (rng : CryptoRandom.source) : Word64.word =
    let
      val b = CryptoRandom.bytes rng 8
      fun bi i = Word64.fromInt (Word8.toInt (Word8Vector.sub (b, i)))
    in
      Word64.orb (Word64.<< (bi 0, 0w56),
      Word64.orb (Word64.<< (bi 1, 0w48),
      Word64.orb (Word64.<< (bi 2, 0w40),
      Word64.orb (Word64.<< (bi 3, 0w32),
      Word64.orb (Word64.<< (bi 4, 0w24),
      Word64.orb (Word64.<< (bi 5, 0w16),
      Word64.orb (Word64.<< (bi 6, 0w8), bi 7)))))))
    end

  fun makeCipherStates (rng, suite, masterSecret, cRand, sRand) =
    let
      val {clientKey, serverKey, clientIv, serverIv} = TlsKeySchedule.tls12KeyBlock {
        suite = suite, masterSecret = masterSecret, clientRandom = cRand, serverRandom = sRand
      }
      val aead = TlsTypes.suiteAead suite
      val cState = TlsRecord.tls12AeadState {aead = aead, key = clientKey, implicitIv = clientIv, explicitNonceStart = randomStartExplicit rng}
      val sState = TlsRecord.tls12AeadState {aead = aead, key = serverKey, implicitIv = serverIv, explicitNonceStart = randomStartExplicit rng}
    in {client = cState, server = sState} end

  datatype c_stage =
      C12WaitCert
    | C12WaitCertStatusOrSke
    | C12WaitSke
    | C12WaitCertReqOrDone
    | C12WaitDone
    | C12WaitTicketOrCcs
    | C12WaitServerCcs
    | C12WaitServerFin
    | C12Established

  datatype s_stage =
      S12WaitClientCert
    | S12WaitCke
    | S12WaitClientCv
    | S12WaitClientCcs
    | S12WaitClientFin
    | S12Established

  type client12 = {
    cfg : TlsConfig.client_view,
    hostOpt : string option,
    sniOpt : string option,
    clientRandom : Word8Vector.vector,
    serverRandom : Word8Vector.vector,
    sessionId : Word8Vector.vector,
    suite : TlsTypes.cipher_suite,
    ems : bool,
    alpn : string option,
    expectCertStatus : bool,
    expectTicket : bool,
    resumed : bool ref,
    stage : c_stage ref,
    transcript : TlsKeySchedule.transcript ref,
    namedGroup : TlsTypes.named_group option ref,
    serverPubPoint : Word8Vector.vector option ref,
    certReq : TlsWire.cert_request12 option ref,
    rawMsgsRev : Word8Vector.vector list ref,
    peerCerts : X509.certificate list ref,
    verifiedChain : X509.certificate list ref,
    ocspResp : Word8Vector.vector option ref,
    ocspStatus : X509Ocsp.cert_status option ref,
    sctList : Word8Vector.vector option ref,
    validScts : int ref,
    masterSecret : Word8Vector.vector option ref,
    pendingServerCipher : TlsRecord.cipher_state option ref,
    pendingTicket : Word8Vector.vector option ref,
    pendingTicketLife : int ref,
    connInfo : TlsTypes.connection_info option ref
  }

  type server12 = {
    cfg : TlsConfig.server_view,
    clientRandom : Word8Vector.vector,
    serverRandom : Word8Vector.vector,
    sessionId : Word8Vector.vector,
    suite : TlsTypes.cipher_suite,
    ems : bool,
    alpn : string option,
    sni : string option,
    resumed : bool,
    clientOfferedTicket : bool,
    stage : s_stage ref,
    transcript : TlsKeySchedule.transcript ref,
    kxPair : TlsHs13.kx_pair option,
    rawMsgsRev : Word8Vector.vector list ref,
    peerCerts : X509.certificate list ref,
    verifiedChain : X509.certificate list ref,
    masterSecret : Word8Vector.vector option ref,
    pendingClientCipher : TlsRecord.cipher_state option ref,
    pendingServerCipher : TlsRecord.cipher_state option ref,
    connInfo : TlsTypes.connection_info option ref
  }

  datatype state =
      Client12 of client12
    | Server12 of server12

  (* ---- Client TLS 1.2 Entry ---- *)

  fun fromClientHandover (cfg : TlsConfig.client_view, hostOpt : string option, ho : TlsHs13.tls12_client_handover) : state * action list =
    let
      val sh = #serverHello ho
      val sRand = #random sh
      val () =
        if sRand = TlsWire.hrrMagic then
          alertFail (TlsError.IllegalParameter, "TLS-12-HRR", "HelloRetryRequest magic random forbidden in TLS 1.2 ServerHello")
        else ()
      (* RFC 8446 section 4.1.3 downgrade sentinel check *)
      val () =
        if #maxVersion cfg = TlsTypes.Tls13 then
          let val tail8 = Word8VectorSlice.vector (Word8VectorSlice.slice (sRand, 24, SOME 8))
          in
            if tail8 = TlsWire.downgrade12Sentinel orelse tail8 = TlsWire.downgrade11Sentinel then
              alertFail (TlsError.IllegalParameter, "TLS-DOWNGRADE", "detected TLS 1.3-to-1.2 downgrade sentinel in ServerHello.random")
            else ()
          end
        else ()
      val suite =
        case TlsTypes.suiteFromCode (#cipherSuite sh) of
          SOME s =>
            if TlsTypes.suiteVersion s = TlsTypes.Tls12 andalso List.exists (fn c => c = s) (#offeredSuites ho) then s
            else alertFail (TlsError.IllegalParameter, "TLS-12-SUITE", "server selected unoffered or non-AEAD TLS 1.2 cipher suite")
        | NONE => alertFail (TlsError.IllegalParameter, "TLS-12-SUITE", "server selected unsupported TLS 1.2 cipher suite")
      (* RFC 5746 renegotiation_info must be present & empty *)
      val () =
        case TlsWire.findExt (#extensions sh, TlsWire.extRenegotiationInfo) of
          SOME d =>
            if Word8Vector.length (TlsWire.decodeRenegInfo d) <> 0 then
              alertFail (TlsError.HandshakeFailure, "TLS-12-RENEG", "non-empty renegotiation_info on initial TLS 1.2 handshake")
            else ()
        | NONE => alertFail (TlsError.HandshakeFailure, "TLS-12-RENEG", "server omitted RFC 5746 renegotiation_info")
      (* Validate all extensions present in TLS 1.2 ServerHello (reject unsolicited/TLS 1.3-only extensions & non-empty flag payloads) *)
      val () = List.app (fn {extType, data} =>
        if extType = TlsWire.extRenegotiationInfo then ()
        else if extType = TlsWire.extExtendedMasterSecret then
          if Word8Vector.length data <> 0 then alertFail (TlsError.DecodeError, "TLS-12-EMS", "non-empty extended_master_secret in ServerHello") else ()
        else if extType = TlsWire.extServerName then
          if Word8Vector.length data <> 0 then alertFail (TlsError.DecodeError, "TLS-12-SNI", "non-empty server_name in ServerHello")
          else if not (isSome (#offeredSni ho)) then alertFail (TlsError.UnsupportedExtension, "TLS-12-SNI", "unsolicited server_name in ServerHello")
          else ()
        else if extType = TlsWire.extAlpn then
          if null (#offeredAlpn ho) then alertFail (TlsError.UnsupportedExtension, "TLS-12-ALPN", "unsolicited ALPN in ServerHello") else ()
        else if extType = TlsWire.extSct then
          if not (#requestSct cfg) then alertFail (TlsError.UnsupportedExtension, "TLS-12-SCT", "unsolicited SCT in ServerHello") else ()
        else if extType = TlsWire.extStatusRequest then
          if Word8Vector.length data <> 0 then alertFail (TlsError.DecodeError, "TLS-12-OCSP", "non-empty status_request in ServerHello")
          else if not (#requestOcspStaple cfg) then alertFail (TlsError.UnsupportedExtension, "TLS-12-OCSP", "unsolicited status_request in ServerHello")
          else ()
        else if extType = TlsWire.extSessionTicket then
          if Word8Vector.length data <> 0 then alertFail (TlsError.DecodeError, "TLS-12-TICKET", "non-empty session_ticket in ServerHello") else ()
        else if extType = TlsWire.extRecordSizeLimit then
          if not (isSome (#recordSizeLimit cfg)) then alertFail (TlsError.UnsupportedExtension, "TLS-12-RSL", "unsolicited record_size_limit") else ()
        else if extType = TlsWire.extEcPointFormats then ()
        else alertFail (TlsError.UnsupportedExtension, "TLS-12-SH-EXT", "unsolicited extension 0x" ^ Word16.toString extType ^ " in TLS 1.2 ServerHello")) (#extensions sh)
      val ems = isSome (TlsWire.findExt (#extensions sh, TlsWire.extExtendedMasterSecret))
      val () = if #requireExtendedMasterSecret cfg andalso not ems then
                 alertFail (TlsError.HandshakeFailure, "TLS-12-EMS", "server did not negotiate RFC 7627 Extended Master Secret")
               else ()
      val alpn =
        case TlsWire.findExt (#extensions sh, TlsWire.extAlpn) of
          NONE => NONE
        | SOME d =>
            (case TlsWire.decodeAlpn d of
               [p] => if List.exists (fn o1 => o1 = p) (#offeredAlpn ho) then SOME p
                      else alertFail (TlsError.IllegalParameter, "TLS-12-ALPN", "server selected unoffered ALPN protocol")
             | _ => alertFail (TlsError.DecodeError, "TLS-12-ALPN", "ServerHello ALPN must select one protocol"))
      val sctOpt = TlsWire.findExt (#extensions sh, TlsWire.extSct)
      val expectCertStatus = isSome (TlsWire.findExt (#extensions sh, TlsWire.extStatusRequest))
      val expectTicket = isSome (TlsWire.findExt (#extensions sh, TlsWire.extSessionTicket))
      val rslActs =
        case (TlsWire.findExt (#extensions sh, TlsWire.extRecordSizeLimit), #recordSizeLimit cfg) of
          (SOME d, SOME _) => [SetRecordSizeLimit (Int.min (TlsWire.decodeRecordSizeLimit d, #maxFragmentLen (#limits cfg)))]
        | (SOME _, NONE) => alertFail (TlsError.UnsupportedExtension, "TLS-12-RSL", "unsolicited record_size_limit")
        | _ => []

      val tr = TlsKeySchedule.updateTranscript (#transcript ho, #serverHelloFramed ho)

      (* Check if abbreviated resumption matches offered TLS 1.2 ticket *)
      val resumedTicketOpt =
        case #offeredTicket ho of
          SOME tk =>
            if #version tk = TlsTypes.Tls12 andalso #cipherSuite tk = suite andalso #extendedMasterSecret tk = ems
               andalso #serverName tk = #offeredSni ho
               andalso Word8Vector.length (#legacySessionIdEcho sh) > 0 andalso #legacySessionIdEcho sh = #legacySessionId ho then
              SOME tk
            else NONE
        | NONE => NONE

      val (isResumed, initStage, mSecOpt, pendingSrvOpt, initCerts) =
        case resumedTicketOpt of
          SOME tk =>
            if Word8Vector.length (#legacySessionIdEcho sh) > 0 andalso #legacySessionIdEcho sh = #legacySessionId ho then
              let
                val {server = sC, ...} = makeCipherStates (#rng cfg, suite, #secret tk, #clientRandom ho, sRand)
                val () = TlsHs13.logSecret (#keyLog cfg, "CLIENT_RANDOM", #clientRandom ho, #secret tk)
              in (true, if expectTicket then C12WaitTicketOrCcs else C12WaitServerCcs, SOME (#secret tk), SOME sC, #peerCertificates tk) end
            else (false, C12WaitCert, NONE, NONE, [])
        | NONE => (false, C12WaitCert, NONE, NONE, [])

      val st : client12 = {
        cfg = cfg,
        hostOpt = hostOpt,
        sniOpt = #offeredSni ho,
        clientRandom = #clientRandom ho,
        serverRandom = sRand,
        sessionId = #legacySessionIdEcho sh,
        suite = suite,
        ems = ems,
        alpn = alpn,
        expectCertStatus = expectCertStatus,
        expectTicket = expectTicket,
        resumed = ref isResumed,
        stage = ref initStage,
        transcript = ref tr,
        namedGroup = ref NONE,
        serverPubPoint = ref NONE,
        certReq = ref NONE,
        rawMsgsRev = ref [#serverHelloFramed ho, #clientHelloFramed ho],
        peerCerts = ref initCerts,
        verifiedChain = ref initCerts,
        ocspResp = ref NONE,
        ocspStatus = ref NONE,
        sctList = ref sctOpt,
        validScts = ref 0,
        masterSecret = ref mSecOpt,
        pendingServerCipher = ref pendingSrvOpt,
        pendingTicket = ref NONE,
        pendingTicketLife = ref 0,
        connInfo = ref NONE
      }
    in (Client12 st, rslActs) end

  (* ---- Server TLS 1.2 Entry ---- *)

  fun pickServer12Suite (cfg : TlsConfig.server_view, clientCodes : Word16.word list, leafPub : PkiKey.public_key) : TlsTypes.cipher_suite option =
    let
      val wantAuth =
        case leafPub of
          PkiKey.PubRsa _ => TlsTypes.AuthRsa
        | _ => TlsTypes.AuthEcdsa
      val srvSuites = List.filter (fn s => TlsTypes.suiteVersion s = TlsTypes.Tls12 andalso TlsTypes.suiteAuth s = wantAuth) (#cipherSuites cfg)
      fun offered s = List.exists (fn w => w = TlsTypes.suiteCode s) clientCodes
    in
      if #preferServerCipherOrder cfg then List.find offered srvSuites
      else
        let
          fun lp [] = NONE
            | lp (w :: ws) =
                (case TlsTypes.suiteFromCode w of
                   SOME s => if List.exists (fn x => x = s) srvSuites then SOME s else lp ws
                 | NONE => lp ws)
        in lp clientCodes end
    end

  fun fromServerHandover (cfg : TlsConfig.server_view, ho : TlsHs13.tls12_server_handover) : state * action list =
    let
      val ch = #clientHello ho
      val chi = #clientHelloInfo ho
      (* RFC 7507 TLS_FALLBACK_SCSV check *)
      val () =
        if #maxVersion cfg = TlsTypes.Tls13 andalso List.exists (fn w => w = TlsWire.fallbackScsv) (#cipherSuites ch) then
          alertFail (TlsError.InappropriateFallback, "TLS-12-FALLBACK", "client sent TLS_FALLBACK_SCSV while server supports TLS 1.3")
        else ()
      (* RFC 5746 renegotiation_info or SCSV check *)
      val hasReneg =
        isSome (TlsWire.findExt (#extensions ch, TlsWire.extRenegotiationInfo))
        orelse List.exists (fn w => w = TlsWire.emptyRenegInfoScsv) (#cipherSuites ch)
      val () =
        case TlsWire.findExt (#extensions ch, TlsWire.extRenegotiationInfo) of
          SOME d => if Word8Vector.length (TlsWire.decodeRenegInfo d) <> 0 then alertFail (TlsError.HandshakeFailure, "TLS-12-RENEG", "non-empty client renegotiation_info") else ()
        | NONE => ()
      val () =
        case TlsWire.findExt (#extensions ch, TlsWire.extExtendedMasterSecret) of
          SOME d => if Word8Vector.length d <> 0 then alertFail (TlsError.DecodeError, "TLS-12-EMS", "non-empty client extended_master_secret") else ()
        | NONE => ()
      val () =
        case TlsWire.findExt (#extensions ch, TlsWire.extSct) of
          SOME d => if Word8Vector.length d <> 0 then alertFail (TlsError.DecodeError, "TLS-12-SCT", "non-empty client SCT extension") else ()
        | NONE => ()
      val ems = isSome (TlsWire.findExt (#extensions ch, TlsWire.extExtendedMasterSecret))
      val () = if #requireExtendedMasterSecret cfg andalso not ems then
                 alertFail (TlsError.HandshakeFailure, "TLS-12-EMS", "client omitted required RFC 7627 Extended Master Secret")
               else ()
      val sniOpt = #serverName chi
      val chosenAlpn = TlsHs13.selectAlpn (cfg, sniOpt, #alpnProtocols chi)
      val clientOfferedTicket = isSome (TlsWire.findExt (#extensions ch, TlsWire.extSessionTicket))
      val clientWantedOcsp = isSome (TlsWire.findExt (#extensions ch, TlsWire.extStatusRequest))
      val clientWantedSct = isSome (TlsWire.findExt (#extensions ch, TlsWire.extSct))

      (* Generate serverRandom with RFC 8446 section 4.1.3 downgrade sentinel if TLS 1.3 is also enabled *)
      val rawRand = CryptoRandom.bytes (#rng cfg) 32
      val serverRandom =
        if #maxVersion cfg = TlsTypes.Tls13 then
          Word8Vector.concat [Word8VectorSlice.vector (Word8VectorSlice.slice (rawRand, 0, SOME 24)), TlsWire.downgrade12Sentinel]
        else rawRand

      val (nowSec, _) = DateTime.instantToEpochSeconds (#clock cfg ())

      (* Try RFC 5077 stateless ticket resumption or server session_id cache *)
      val resumedStateOpt : TlsSession.ticket_state option =
        let
          val fromTicket =
            case (#ticketKeyRing cfg, TlsWire.findExt (#extensions ch, TlsWire.extSessionTicket)) of
              (SOME ring, SOME rawTk) =>
                if Word8Vector.length rawTk > 0 then TlsSession.openTicket (ring, rawTk, nowSec) else NONE
            | _ => NONE
          val cand =
            case fromTicket of
              SOME ts => SOME ts
            | NONE =>
                case #sessionCache cfg of
                  SOME sc => if Word8Vector.length (#legacySessionId ch) > 0 then TlsSession.serverCacheGet (sc, #legacySessionId ch, nowSec) else NONE
                | NONE => NONE
        in
          case cand of
            SOME ts =>
              let
                val clientCertOk =
                  case #clientAuth cfg of
                    TlsConfig.RequireAnyClientCert => isSome (#clientCertDer ts)
                  | TlsConfig.RequireAndVerifyClientCert => isSome (#clientCertDer ts)
                  | _ => true
              in
                if #version ts = TlsTypes.Tls12 andalso #extendedMasterSecret ts = ems
                   andalso #serverName ts = sniOpt andalso clientCertOk
                   andalso List.exists (fn w => w = TlsTypes.suiteCode (#cipherSuite ts)) (#cipherSuites ch) then SOME ts
                else NONE
              end
          | NONE => NONE
        end

      val peerRslOpt = Option.map TlsWire.decodeRecordSizeLimit (TlsWire.findExt (#extensions ch, TlsWire.extRecordSizeLimit))
      val rslActs = case peerRslOpt of SOME rl => [SetRecordSizeLimit (Int.min (rl, #maxFragmentLen (#limits cfg)))] | NONE => []
    in
      case resumedStateOpt of
        SOME ts =>
          (* Abbreviated TLS 1.2 resumed handshake *)
          let
            val suite = #cipherSuite ts
            val sid = #legacySessionId ch
            val shExts =
              (if hasReneg then [{extType = TlsWire.extRenegotiationInfo, data = TlsWire.encodeRenegInfo (Word8Vector.fromList [])}] else [])
              @ (if ems then [{extType = TlsWire.extExtendedMasterSecret, data = Word8Vector.fromList []}] else [])
              @ (case chosenAlpn of SOME p => [{extType = TlsWire.extAlpn, data = TlsWire.encodeAlpn [p]}] | NONE => [])
              @ (case (peerRslOpt, #recordSizeLimit cfg) of (SOME _, SOME myLim) => [{extType = TlsWire.extRecordSizeLimit, data = TlsWire.encodeRecordSizeLimit myLim}] | _ => [])
            val shMsg = TlsWire.encodeServerHello {
              legacyVersion = 0wx0303, random = serverRandom, legacySessionIdEcho = sid,
              cipherSuite = TlsTypes.suiteCode suite, compressionMethod = 0w0, extensions = shExts
            }
            val tr1 = TlsKeySchedule.updateTranscript (#transcript ho, shMsg)
            val mSec = #secret ts
            val () = TlsHs13.logSecret (#keyLog cfg, "CLIENT_RANDOM", #random ch, mSec)
            val {client = cC, server = sC} = makeCipherStates (#rng cfg, suite, mSec, #random ch, serverRandom)
            val h = TlsTypes.suiteHash suite
            val sfVd = TlsKeySchedule.tls12VerifyData {hash = h, masterSecret = mSec, isClient = false, transcriptHash = TlsKeySchedule.transcriptHash (tr1, h)}
            val sfMsg = TlsWire.encodeFinished sfVd
            val tr2 = TlsKeySchedule.updateTranscript (tr1, sfMsg)
            val peerCs =
              case #clientCertDer ts of
                SOME der => [X509.parseDerWith (PkiConfig.WebPkiCompat, #pkiLimits (#limits cfg)) der]
              | NONE => []
            val st : server12 = {
              cfg = cfg, clientRandom = #random ch, serverRandom = serverRandom, sessionId = sid,
              suite = suite, ems = ems, alpn = chosenAlpn, sni = sniOpt, resumed = true,
              clientOfferedTicket = clientOfferedTicket, stage = ref S12WaitClientCcs,
              transcript = ref tr2, kxPair = NONE, rawMsgsRev = ref [], peerCerts = ref peerCs, verifiedChain = ref peerCs,
              masterSecret = ref (SOME mSec), pendingClientCipher = ref (SOME cC),
              pendingServerCipher = ref (SOME sC), connInfo = ref NONE
            }
          in (Server12 st, rslActs @ [EmitHandshake shMsg, EmitCcs, SetWriteCipher sC, EmitHandshake sfMsg]) end
      | NONE =>
          (* Full TLS 1.2 ECDHE-AEAD handshake *)
          let
            val srvId =
              case #selectIdentity cfg chi of
                SOME si => si
              | NONE => alertFail (if isSome sniOpt then TlsError.UnrecognizedName else TlsError.HandshakeFailure, "TLS-12-ID", "no server identity matched ClientHello")
            val {privateKey, chain} = #identity srvId
            val leaf = case chain of c :: _ => c | [] => alertFail (TlsError.InternalError, "TLS-12-CERT", "empty server certificate chain")
            val suite =
              case pickServer12Suite (cfg, #cipherSuites ch, #publicKey leaf) of
                SOME s => s
              | NONE => alertFail (TlsError.HandshakeFailure, "TLS-12-SUITE", "no mutually supported TLS 1.2 ECDHE-AEAD suite")
            val ecdheGroups = List.filter (fn g => not (TlsTypes.isFfdheGroup g)) (#namedGroups cfg)
            val grp =
              case List.find (fn g => null (#namedGroups chi) orelse List.exists (fn w => w = TlsTypes.groupCode g) (#namedGroups chi)) ecdheGroups of
                SOME g => g
              | NONE => alertFail (TlsError.HandshakeFailure, "TLS-12-GRP", "no mutually supported ECDHE curve")
            val sigScheme =
              case pickTls12SigScheme (#signatureSchemes cfg, #signatureSchemes chi, privateKey) of
                SOME sc => sc
              | NONE => alertFail (TlsError.HandshakeFailure, "TLS-12-SIG", "no mutually supported TLS 1.2 signature algorithm")
            val sid = if isSome (#sessionCache cfg) then CryptoRandom.bytes (#rng cfg) 32 else Word8Vector.fromList []
            val sendOcsp = clientWantedOcsp andalso isSome (#ocspStaple srvId)
            val sendTicket = clientOfferedTicket andalso isSome (#ticketKeyRing cfg)
            val shExts =
              (if hasReneg then [{extType = TlsWire.extRenegotiationInfo, data = TlsWire.encodeRenegInfo (Word8Vector.fromList [])}] else [])
              @ (if ems then [{extType = TlsWire.extExtendedMasterSecret, data = Word8Vector.fromList []}] else [])
              @ (if isSome sniOpt then [{extType = TlsWire.extServerName, data = Word8Vector.fromList []}] else [])
              @ (case chosenAlpn of SOME p => [{extType = TlsWire.extAlpn, data = TlsWire.encodeAlpn [p]}] | NONE => [])
              @ (if sendOcsp then [{extType = TlsWire.extStatusRequest, data = Word8Vector.fromList []}] else [])
              @ (case (clientWantedSct, #sctList srvId) of (true, SOME scts) => [{extType = TlsWire.extSct, data = scts}] | _ => [])
              @ (if sendTicket then [{extType = TlsWire.extSessionTicket, data = Word8Vector.fromList []}] else [])
              @ (case (peerRslOpt, #recordSizeLimit cfg) of (SOME _, SOME myLim) => [{extType = TlsWire.extRecordSizeLimit, data = TlsWire.encodeRecordSizeLimit myLim}] | _ => [])
              @ [{extType = TlsWire.extEcPointFormats, data = TlsWire.encodeEcPointFormats ()}]
            val shMsg = TlsWire.encodeServerHello {
              legacyVersion = 0wx0303, random = serverRandom, legacySessionIdEcho = sid,
              cipherSuite = TlsTypes.suiteCode suite, compressionMethod = 0w0, extensions = shExts
            }
            val certMsg = TlsWire.encodeCertificate12 (List.map #rawDer chain)
            val ocspMsgs =
              case (sendOcsp, #ocspStaple srvId) of
                (true, SOME der) => [TlsWire.encodeCertificateStatus12 der]
              | _ => []
            val kx = TlsHs13.generateKx (#rng cfg, grp)
            val gCode = TlsTypes.groupCode grp
            val paramsBytes =
              Word8Vector.concat [
                Word8Vector.fromList [0w3, Word8.fromInt (Word16.toInt gCode div 256), Word8.fromInt (Word16.toInt gCode mod 256),
                                      Word8.fromInt (Word8Vector.length (#pubBytes kx))],
                #pubBytes kx
              ]
            val skeSignedData = Word8Vector.concat [#random ch, serverRandom, paramsBytes]
            val skeSig = signTls12 (#rng cfg, privateKey, sigScheme, skeSignedData)
            val skeMsg = TlsWire.encodeServerKeyExchangeEcdhe {
              namedCurve = gCode, publicPoint = #pubBytes kx, sigScheme = PkiAlg.tlsSchemeCode sigScheme, sigBytes = skeSig
            }
            val wantClientCert = (#clientAuth cfg <> TlsConfig.NoClientAuth)
            val crMsgs =
              if wantClientCert then
                let
                  val caNames = case #clientCaNames cfg of SOME ns => ns | NONE => List.map #subject (PkiTrustStore.roots (#clientTrustStore cfg))
                in [TlsWire.encodeCertificateRequest12 {
                      certTypes = [0w1, 0w64], (* rsa_sign, ecdsa_sign *)
                      sigSchemes = List.map PkiAlg.tlsSchemeCode (#signatureSchemes cfg),
                      authorities = List.map PkiName.encodeDer caNames
                    }] end
              else []
            val shdMsg = TlsWire.frameHandshake (TlsWire.hsServerHelloDone, Word8Vector.fromList [])
            val allMsgs = [shMsg, certMsg] @ ocspMsgs @ [skeMsg] @ crMsgs @ [shdMsg]
            val trFinal = List.foldl (fn (m, tr) => TlsKeySchedule.updateTranscript (tr, m)) (#transcript ho) allMsgs
            val rawInitRev = if wantClientCert then List.rev (#clientHelloFramed ho :: allMsgs) else []
            val st : server12 = {
              cfg = cfg, clientRandom = #random ch, serverRandom = serverRandom, sessionId = sid,
              suite = suite, ems = ems, alpn = chosenAlpn, sni = sniOpt, resumed = false,
              clientOfferedTicket = sendTicket, stage = ref (if wantClientCert then S12WaitClientCert else S12WaitCke),
              transcript = ref trFinal, kxPair = SOME kx, rawMsgsRev = ref rawInitRev, peerCerts = ref [], verifiedChain = ref [],
              masterSecret = ref NONE, pendingClientCipher = ref NONE, pendingServerCipher = ref NONE,
              connInfo = ref NONE
            }
          in (Server12 st, rslActs @ List.map EmitHandshake allMsgs) end
    end

  (* ---- Client & Server Message Handlers ---- *)

  fun feedChangeCipherSpec (st : state) : action list =
    case st of
      Client12 cs =>
        if !(#stage cs) = C12WaitServerCcs orelse !(#stage cs) = C12WaitTicketOrCcs then
          case !(#pendingServerCipher cs) of
            SOME sC => (#stage cs := C12WaitServerFin; [SetReadCipher sC])
          | NONE => alertFail (TlsError.UnexpectedMessage, "TLS-12-CCS", "unexpected ChangeCipherSpec without pending cipher")
        else alertFail (TlsError.UnexpectedMessage, "TLS-12-CCS", "unexpected ChangeCipherSpec from server")
    | Server12 ss =>
        if !(#stage ss) = S12WaitClientCcs then
          case !(#pendingClientCipher ss) of
            SOME cC => (#stage ss := S12WaitClientFin; [SetReadCipher cC])
          | NONE => alertFail (TlsError.UnexpectedMessage, "TLS-12-CCS", "unexpected client ChangeCipherSpec")
        else alertFail (TlsError.UnexpectedMessage, "TLS-12-CCS", "unexpected ChangeCipherSpec from client")

  fun clientFinishHandshake (cs : client12) : action list =
    let
      val cfg = #cfg cs
      val h = TlsTypes.suiteHash (#suite cs)
      val grp = Option.valOf (!(#namedGroup cs))
      val srvPub = Option.valOf (!(#serverPubPoint cs))
      val kx = TlsHs13.generateKx (#rng cfg, grp)
      val preMaster =
        case TlsHs13.agreeKx (#priv kx, srvPub) of
          SOME ss => ss
        | NONE => alertFail (TlsError.IllegalParameter, "TLS-12-KX", "invalid server ECDHE point")

      val acts = ref ([] : action list)
      fun emit a = acts := a :: !acts

      (* Optional mTLS Client Certificate *)
      val chosenClientId : (Pki.tls_identity * TlsTypes.sig_scheme) option =
        case !(#certReq cs) of
          NONE => NONE
        | SOME cr =>
            let
              val auths =
                List.map PkiName.parseDer (#authorities cr)
                handle PkiConfig.PkiError {message, ...} => alertFail (TlsError.DecodeError, "TLS-12-CR-CA", message)
              val schemes = List.mapPartial PkiAlg.tlsSchemeFromCode (#sigSchemes cr)
            in
              case #selectClientIdentity cfg {certificateAuthorities = auths, signatureSchemes = schemes} of
                SOME (id as {privateKey, chain as (_ :: _)}) =>
                  (case pickTls12SigScheme (#signatureSchemes cfg, #sigSchemes cr, privateKey) of
                     SOME sc =>
                       let val cm = TlsWire.encodeCertificate12 (List.map #rawDer chain)
                       in emit (EmitHandshake cm); #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), cm); #rawMsgsRev cs := cm :: !(#rawMsgsRev cs); SOME (id, sc) end
                   | NONE =>
                       let val cm = TlsWire.encodeCertificate12 []
                       in emit (EmitHandshake cm); #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), cm); #rawMsgsRev cs := cm :: !(#rawMsgsRev cs); NONE end)
              | _ =>
                  let val cm = TlsWire.encodeCertificate12 []
                  in emit (EmitHandshake cm); #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), cm); #rawMsgsRev cs := cm :: !(#rawMsgsRev cs); NONE end
            end

      val ckeMsg = TlsWire.encodeClientKeyExchangeEcdhe (#pubBytes kx)
      val () = emit (EmitHandshake ckeMsg)
      val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), ckeMsg)
      val () = #rawMsgsRev cs := ckeMsg :: !(#rawMsgsRev cs)
      val sessionHash = TlsKeySchedule.transcriptHash (!(#transcript cs), h)

      val mSec =
        if #ems cs then
          TlsKeySchedule.tls12ExtendedMasterSecret {hash = h, preMaster = preMaster, sessionHash = sessionHash}
        else
          TlsKeySchedule.tls12MasterSecret {hash = h, preMaster = preMaster, clientRandom = #clientRandom cs, serverRandom = #serverRandom cs}
      val () = #masterSecret cs := SOME mSec
      val () = TlsHs13.logSecret (#keyLog cfg, "CLIENT_RANDOM", #clientRandom cs, mSec)

      (* Optional mTLS Client CertificateVerify: RFC 5246 section 7.4.8 signs exact handshake messages up to ClientKeyExchange *)
      val () =
        case chosenClientId of
          SOME ({privateKey, ...}, sc) =>
            let
              val hsBytes = Word8Vector.concat (List.rev (!(#rawMsgsRev cs)))
              val sigBytes = signTls12 (#rng cfg, privateKey, sc, hsBytes)
              val cvMsg = TlsWire.encodeCertificateVerify {sigScheme = PkiAlg.tlsSchemeCode sc, sigBytes = sigBytes}
            in emit (EmitHandshake cvMsg); #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), cvMsg) end
        | NONE => ()
      val () = #rawMsgsRev cs := []

      val {client = cC, server = sC} = makeCipherStates (#rng cfg, #suite cs, mSec, #clientRandom cs, #serverRandom cs)
      val () = #pendingServerCipher cs := SOME sC
      val () = emit EmitCcs
      val () = emit (SetWriteCipher cC)
      val cfVd = TlsKeySchedule.tls12VerifyData {hash = h, masterSecret = mSec, isClient = true, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript cs), h)}
      val cfMsg = TlsWire.encodeFinished cfVd
      val () = emit (EmitHandshake cfMsg)
      val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), cfMsg)
      val () = #stage cs := (if #expectTicket cs then C12WaitTicketOrCcs else C12WaitServerCcs)
    in List.rev (!acts) end

  fun feedHandshake (st : state, msgType : Word8.word, body : Word8Vector.vector) : action list =
    let val framed = TlsWire.frameHandshake (msgType, body)
    in
      case st of
        Client12 cs =>
          let val cfg = #cfg cs val h = TlsTypes.suiteHash (#suite cs)
          in
            case (!(#stage cs), msgType) of
              (C12WaitCert, t) =>
                if t = TlsWire.hsCertificate then
                  let
                    val lim = #limits cfg
                    val ders = TlsWire.decodeCertificate12 {maxChainBytes = #maxCertChainBytes lim, maxChainLen = #maxCertChainLen lim} body
                    val () = if null ders then alertFail (TlsError.DecodeError, "TLS-12-CERT", "empty server Certificate") else ()
                    val certs = List.map (fn d =>
                      X509.parseDerWith (PkiConfig.WebPkiCompat, #pkiLimits lim) d
                      handle PkiConfig.PkiError {kind, message, ...} => alertFail (TlsError.pkiErrorToAlert kind, "TLS-12-CERT", message)) ders
                    val () = #peerCerts cs := certs
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #rawMsgsRev cs := framed :: !(#rawMsgsRev cs)
                    val () = #stage cs := (if #expectCertStatus cs then C12WaitCertStatusOrSke else C12WaitSke)
                  in [] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected TLS 1.2 Certificate")
            | (C12WaitCertStatusOrSke, t) =>
                if t = TlsWire.hsCertificateStatus then
                  let
                    val der = TlsWire.decodeCertificateStatus12 body
                    val () = #ocspResp cs := SOME der
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #rawMsgsRev cs := framed :: !(#rawMsgsRev cs)
                    val () = #stage cs := C12WaitSke
                  in [] end
                else if t = TlsWire.hsServerKeyExchange then
                  (#stage cs := C12WaitSke; feedHandshake (st, msgType, body))
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected CertificateStatus or ServerKeyExchange")
            | (C12WaitSke, t) =>
                if t = TlsWire.hsServerKeyExchange then
                  let
                    val ske = TlsWire.decodeServerKeyExchangeEcdhe body
                    val grp =
                      case TlsTypes.groupFromCode (#namedCurve ske) of
                        SOME g => if not (TlsTypes.isFfdheGroup g) andalso List.exists (fn x => x = g) (#namedGroups cfg) then g
                                  else alertFail (TlsError.IllegalParameter, "TLS-12-CURVE", "server selected unoffered ECDHE curve")
                      | NONE => alertFail (TlsError.IllegalParameter, "TLS-12-CURVE", "unsupported TLS 1.2 ECDHE curve")
                    val leaf = hd (!(#peerCerts cs))
                    val authOk =
                      case (TlsTypes.suiteAuth (#suite cs), #publicKey leaf) of
                        (TlsTypes.AuthRsa, PkiKey.PubRsa _) => true
                      | (TlsTypes.AuthEcdsa, PkiKey.PubEc _) => true
                      | (TlsTypes.AuthEcdsa, PkiKey.PubEd25519 _) => true
                      | (TlsTypes.AuthEcdsa, PkiKey.PubEd448 _) => true
                      | (TlsTypes.AuthAny, _) => true
                      | _ => false
                    val () =
                      if not authOk then
                        alertFail (TlsError.IllegalParameter, "TLS-12-AUTH-KEY", "server certificate key type does not match negotiated cipher suite")
                      else ()
                    val () =
                      if not (List.exists (fn s => PkiAlg.tlsSchemeCode s = #sigScheme ske) (#signatureSchemes cfg)) then
                        alertFail (TlsError.IllegalParameter, "TLS-12-SKE-UNOFFERED", "server selected unoffered signature algorithm in ServerKeyExchange")
                      else ()
                    val signedData = Word8Vector.concat [#clientRandom cs, #serverRandom cs, #paramsBytes ske]
                    val () = if not (verifyTls12Sig (#publicKey leaf, #sigScheme ske, signedData, #sigBytes ske)) then
                               alertFail (TlsError.DecryptError, "TLS-12-SKE-SIG", "ServerKeyExchange signature verification failed")
                             else ()
                    val vRes = TlsHs13.runClientCertVerify (cfg, #hostOpt cs, !(#peerCerts cs), !(#ocspResp cs), !(#sctList cs))
                    val () =
                      if not (#valid vRes) then
                        let val msg = case #errors vRes of e :: _ => #message e | [] => "server certificate verification failed"
                        in raise TlsError.Error {kind = TlsError.CertificateError vRes, code = "TLS-12-CERT-VERIFY", message = msg} end
                      else
                        (#verifiedChain cs := #verifiedChain vRes;
                         #ocspStatus cs := #ocspStatus vRes;
                         #validScts cs := #validScts vRes)
                    val () = #namedGroup cs := SOME grp
                    val () = #serverPubPoint cs := SOME (#publicPoint ske)
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #rawMsgsRev cs := framed :: !(#rawMsgsRev cs)
                    val () = #stage cs := C12WaitCertReqOrDone
                  in [] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected TLS 1.2 ServerKeyExchange")
            | (C12WaitCertReqOrDone, t) =>
                if t = TlsWire.hsCertificateRequest then
                  let
                    val cr = TlsWire.decodeCertificateRequest12 body
                    val () = #certReq cs := SOME cr
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #rawMsgsRev cs := framed :: !(#rawMsgsRev cs)
                    val () = #stage cs := C12WaitDone
                  in [] end
                else if t = TlsWire.hsServerHelloDone then
                  let
                    val () = if Word8Vector.length body <> 0 then alertFail (TlsError.DecodeError, "TLS-12-SHD", "non-empty ServerHelloDone") else ()
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #rawMsgsRev cs := framed :: !(#rawMsgsRev cs)
                  in clientFinishHandshake cs end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected CertificateRequest or ServerHelloDone")
            | (C12WaitDone, t) =>
                if t = TlsWire.hsServerHelloDone then
                  let
                    val () = if Word8Vector.length body <> 0 then alertFail (TlsError.DecodeError, "TLS-12-SHD", "non-empty ServerHelloDone") else ()
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #rawMsgsRev cs := framed :: !(#rawMsgsRev cs)
                  in clientFinishHandshake cs end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected ServerHelloDone")
            | (C12WaitTicketOrCcs, t) =>
                if t = TlsWire.hsNewSessionTicket then
                  let
                    val {lifetimeHint, ticket} = TlsWire.decodeNewSessionTicket12 body
                    val life =
                      if Word32.> (lifetimeHint, 0w604800) then 604800
                      else Word32.toInt lifetimeHint
                    val () = if Word8Vector.length ticket > 0 then (#pendingTicket cs := SOME ticket; #pendingTicketLife cs := life) else ()
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val () = #stage cs := C12WaitServerCcs
                  in [] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected NewSessionTicket")
            | (C12WaitServerFin, t) =>
                if t = TlsWire.hsFinished then
                  let
                    val () = if Word8Vector.length body <> 12 then alertFail (TlsError.DecodeError, "TLS-12-SF-LEN", "TLS 1.2 Server Finished must be 12 bytes") else ()
                    val mSec = Option.valOf (!(#masterSecret cs))
                    val exp = TlsKeySchedule.tls12VerifyData {hash = h, masterSecret = mSec, isClient = false, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript cs), h)}
                    val () = if not (ConstantTime.equalBytes (exp, body)) then alertFail (TlsError.DecryptError, "TLS-12-SF", "TLS 1.2 Server Finished mismatch") else ()
                    val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), framed)
                    val extraActs =
                      if !(#resumed cs) then
                        let
                          val {client = cC, ...} = makeCipherStates (#rng cfg, #suite cs, mSec, #clientRandom cs, #serverRandom cs)
                          val cfVd = TlsKeySchedule.tls12VerifyData {hash = h, masterSecret = mSec, isClient = true, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript cs), h)}
                          val cfMsg = TlsWire.encodeFinished cfVd
                          val () = #transcript cs := TlsKeySchedule.updateTranscript (!(#transcript cs), cfMsg)
                        in [EmitCcs, SetWriteCipher cC, EmitHandshake cfMsg] end
                      else []
                    (* Cache TLS 1.2 ticket or session_id *)
                    val () =
                      case (#sessionCache cfg, TlsHs13.cacheKeyFor (#hostOpt cs, #sniOpt cs)) of
                        (SOME cache, SOME key) =>
                          let
                            val tkBytes = Option.getOpt (!(#pendingTicket cs), Word8Vector.fromList [])
                            val life = if !(#pendingTicketLife cs) > 0 then !(#pendingTicketLife cs) else 86400
                          in
                            if Word8Vector.length tkBytes > 0 orelse Word8Vector.length (#sessionId cs) > 0 then
                              #put cache (key, {
                                version = TlsTypes.Tls12, cipherSuite = #suite cs, ticket = tkBytes,
                                sessionId = #sessionId cs, secret = mSec, ageAdd = 0w0, lifetimeSecs = life,
                                issuedMonotonic = NetDeadline.clock (), issuedWall = #clock cfg (), maxEarlyData = 0,
                                alpnProtocol = #alpn cs, serverName = #sniOpt cs, extendedMasterSecret = #ems cs,
                                peerCertificates = !(#peerCerts cs)
                              })
                            else ()
                          end
                      | _ => ()
                    val info : TlsTypes.connection_info = {
                      version = TlsTypes.Tls12, cipherSuite = #suite cs, namedGroup = !(#namedGroup cs),
                      alpnProtocol = #alpn cs, serverName = #sniOpt cs, peerCertificates = !(#peerCerts cs),
                      verifiedChain = !(#verifiedChain cs), ocspResponse = !(#ocspResp cs), ocspStatus = !(#ocspStatus cs),
                      sctList = !(#sctList cs), validScts = !(#validScts cs), resumed = !(#resumed cs),
                      earlyDataAccepted = false, extendedMasterSecret = #ems cs, keyUpdates = 0
                    }
                    val () = #connInfo cs := SOME info
                    val () = #stage cs := C12Established
                  in extraActs @ [HandshakeDone info] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected TLS 1.2 Server Finished")
            | (C12Established, _) =>
                (* RFC 5746 / D3: strictly refuse TLS 1.2 renegotiation (HelloRequest or otherwise) *)
                alertFail (TlsError.NoRenegotiation, "TLS-12-NORENEG", "TLS 1.2 renegotiation is forbidden")
            | _ => alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "unexpected TLS 1.2 handshake message")
          end
      | Server12 ss =>
          let val cfg = #cfg ss val h = TlsTypes.suiteHash (#suite ss)
          in
            case (!(#stage ss), msgType) of
              (S12WaitClientCert, t) =>
                if t = TlsWire.hsCertificate then
                  let
                    val lim = #limits cfg
                    val ders = TlsWire.decodeCertificate12 {maxChainBytes = #maxCertChainBytes lim, maxChainLen = #maxCertChainLen lim} body
                    val () = #transcript ss := TlsKeySchedule.updateTranscript (!(#transcript ss), framed)
                    val () = if not (null (!(#rawMsgsRev ss))) then #rawMsgsRev ss := framed :: !(#rawMsgsRev ss) else ()
                  in
                    if null ders then
                      case #clientAuth cfg of
                        TlsConfig.RequireAnyClientCert => alertFail (TlsError.CertificateRequired, "TLS-12-MTLS", "client certificate required")
                      | TlsConfig.RequireAndVerifyClientCert => alertFail (TlsError.CertificateRequired, "TLS-12-MTLS", "client certificate required")
                      | _ => (#stage ss := S12WaitCke; [])
                    else
                      let
                        val certs = List.map (fn d =>
                          X509.parseDerWith (PkiConfig.WebPkiCompat, #pkiLimits lim) d
                          handle PkiConfig.PkiError {kind, message, ...} => alertFail (TlsError.pkiErrorToAlert kind, "TLS-12-CLI-CERT", message)) ders
                        val () = #peerCerts ss := certs
                        val () = #stage ss := S12WaitCke
                      in [] end
                  end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected client Certificate")
            | (S12WaitCke, t) =>
                if t = TlsWire.hsClientKeyExchange then
                  let
                    val cliPub = TlsWire.decodeClientKeyExchangeEcdhe body
                    val kx = Option.valOf (#kxPair ss)
                    val preMaster =
                      case TlsHs13.agreeKx (#priv kx, cliPub) of
                        SOME p => p
                      | NONE => alertFail (TlsError.IllegalParameter, "TLS-12-CLI-KX", "invalid client ECDHE public point")
                    val () = #transcript ss := TlsKeySchedule.updateTranscript (!(#transcript ss), framed)
                    val () = if not (null (!(#rawMsgsRev ss))) then #rawMsgsRev ss := framed :: !(#rawMsgsRev ss) else ()
                    val sessionHash = TlsKeySchedule.transcriptHash (!(#transcript ss), h)
                    val mSec =
                      if #ems ss then
                        TlsKeySchedule.tls12ExtendedMasterSecret {hash = h, preMaster = preMaster, sessionHash = sessionHash}
                      else
                        TlsKeySchedule.tls12MasterSecret {hash = h, preMaster = preMaster, clientRandom = #clientRandom ss, serverRandom = #serverRandom ss}
                    val () = #masterSecret ss := SOME mSec
                    val () = TlsHs13.logSecret (#keyLog cfg, "CLIENT_RANDOM", #clientRandom ss, mSec)
                    val {client = cC, server = sC} = makeCipherStates (#rng cfg, #suite ss, mSec, #clientRandom ss, #serverRandom ss)
                    val () = #pendingClientCipher ss := SOME cC
                    val () = #pendingServerCipher ss := SOME sC
                    val () = #stage ss := (if null (!(#peerCerts ss)) then S12WaitClientCcs else S12WaitClientCv)
                  in [] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected ClientKeyExchange")
            | (S12WaitClientCv, t) =>
                if t = TlsWire.hsCertificateVerify then
                  let
                    val {sigScheme, sigBytes} = TlsWire.decodeCertificateVerify body
                    val () =
                      if not (List.exists (fn s => PkiAlg.tlsSchemeCode s = sigScheme) (#signatureSchemes cfg)) then
                        alertFail (TlsError.IllegalParameter, "TLS-12-CLI-CV-UNOFFERED", "client selected unoffered signature algorithm in CertificateVerify")
                      else ()
                    val leaf = hd (!(#peerCerts ss))
                    val hsBytes = Word8Vector.concat (List.rev (!(#rawMsgsRev ss)))
                    val () = #rawMsgsRev ss := []
                    val () =
                      if not (verifyTls12Sig (#publicKey leaf, sigScheme, hsBytes, sigBytes)) then
                        alertFail (TlsError.DecryptError, "TLS-12-CLI-CV", "TLS 1.2 client CertificateVerify signature invalid")
                      else ()
                    val () =
                      case #clientAuth cfg of
                        TlsConfig.VerifyClientCertIfGiven =>
                          let val res = TlsHs13.runServerClientCertVerify (cfg, !(#peerCerts ss))
                          in if not (#valid res) then raise TlsError.Error {kind = TlsError.CertificateError res, code = "TLS-12-MTLS", message = "client cert invalid"}
                             else #verifiedChain ss := #verifiedChain res end
                      | TlsConfig.RequireAndVerifyClientCert =>
                          let val res = TlsHs13.runServerClientCertVerify (cfg, !(#peerCerts ss))
                          in if not (#valid res) then raise TlsError.Error {kind = TlsError.CertificateError res, code = "TLS-12-MTLS", message = "client cert invalid"}
                             else #verifiedChain ss := #verifiedChain res end
                      | _ => ()
                    val () = #transcript ss := TlsKeySchedule.updateTranscript (!(#transcript ss), framed)
                    val () = #stage ss := S12WaitClientCcs
                  in [] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected client CertificateVerify")
            | (S12WaitClientFin, t) =>
                if t = TlsWire.hsFinished then
                  let
                    val () = if Word8Vector.length body <> 12 then alertFail (TlsError.DecodeError, "TLS-12-CF-LEN", "TLS 1.2 Client Finished must be 12 bytes") else ()
                    val mSec = Option.valOf (!(#masterSecret ss))
                    val exp = TlsKeySchedule.tls12VerifyData {hash = h, masterSecret = mSec, isClient = true, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript ss), h)}
                    val () = if not (ConstantTime.equalBytes (exp, body)) then alertFail (TlsError.DecryptError, "TLS-12-CF", "TLS 1.2 Client Finished mismatch") else ()
                    val () = #transcript ss := TlsKeySchedule.updateTranscript (!(#transcript ss), framed)
                    val (nowSec, _) = DateTime.instantToEpochSeconds (#clock cfg ())
                    val tsState : TlsSession.ticket_state = {
                      version = TlsTypes.Tls12, cipherSuite = #suite ss, secret = mSec,
                      issuedEpochSecs = nowSec, lifetimeSecs = 86400, ageAdd = 0w0, maxEarlyData = 0,
                      alpnProtocol = #alpn ss, serverName = #sni ss, extendedMasterSecret = #ems ss,
                      clientCertDer = case !(#peerCerts ss) of c :: _ => SOME (#rawDer c) | [] => NONE
                    }
                    val () =
                      case #sessionCache cfg of
                        SOME sc => if Word8Vector.length (#sessionId ss) > 0 then TlsSession.serverCachePut (sc, #sessionId ss, tsState) else ()
                      | NONE => ()
                    val replyActs =
                      if #resumed ss then []
                      else
                        let
                          val nstActs =
                            case (#clientOfferedTicket ss, #ticketKeyRing cfg) of
                              (true, SOME ring) =>
                                let val tk = TlsSession.sealTicket (#rng cfg, ring, tsState)
                                    val msg = TlsWire.encodeNewSessionTicket12 {lifetimeHint = 0w86400, ticket = tk}
                                in #transcript ss := TlsKeySchedule.updateTranscript (!(#transcript ss), msg); [EmitHandshake msg] end
                            | _ => []
                          val sC = Option.valOf (!(#pendingServerCipher ss))
                          val sfVd = TlsKeySchedule.tls12VerifyData {hash = h, masterSecret = mSec, isClient = false, transcriptHash = TlsKeySchedule.transcriptHash (!(#transcript ss), h)}
                          val sfMsg = TlsWire.encodeFinished sfVd
                        in nstActs @ [EmitCcs, SetWriteCipher sC, EmitHandshake sfMsg] end
                    val info : TlsTypes.connection_info = {
                      version = TlsTypes.Tls12, cipherSuite = #suite ss,
                      namedGroup = Option.map #group (#kxPair ss),
                      alpnProtocol = #alpn ss, serverName = #sni ss, peerCertificates = !(#peerCerts ss),
                      verifiedChain = !(#verifiedChain ss), ocspResponse = NONE, ocspStatus = NONE,
                      sctList = NONE, validScts = 0, resumed = #resumed ss,
                      earlyDataAccepted = false, extendedMasterSecret = #ems ss, keyUpdates = 0
                    }
                    val () = #connInfo ss := SOME info
                    val () = #stage ss := S12Established
                  in replyActs @ [HandshakeDone info] end
                else alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "expected TLS 1.2 Client Finished")
            | (S12Established, _) =>
                alertFail (TlsError.NoRenegotiation, "TLS-12-NORENEG", "TLS 1.2 renegotiation is forbidden")
            | _ => alertFail (TlsError.UnexpectedMessage, "TLS-12-STATE", "unexpected TLS 1.2 handshake message")
          end
    end

  fun exportKeyingMaterial (st : state, {label, context, length}) =
    let
      val (suite, cR, sR, mOpt) =
        case st of
          Client12 cs => (#suite cs, #clientRandom cs, #serverRandom cs, !(#masterSecret cs))
        | Server12 ss => (#suite ss, #clientRandom ss, #serverRandom ss, !(#masterSecret ss))
    in
      case mOpt of
        SOME m => TlsKeySchedule.exportKeyingMaterial12 {
          hash = TlsTypes.suiteHash suite, masterSecret = m, clientRandom = cR, serverRandom = sR,
          label = label, context = context, length = length
        }
      | NONE => TlsError.raiseError (TlsError.ProtocolError "exporter unavailable before handshake completes", "TLS-EXP-STATE", "handshake not complete")
    end

  fun isEstablished (Client12 cs) = !(#stage cs) = C12Established
    | isEstablished (Server12 ss) = !(#stage ss) = S12Established

  fun connectionInfo (Client12 cs) = !(#connInfo cs)
    | connectionInfo (Server12 ss) = !(#connInfo ss)
end
