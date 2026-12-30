(* QuicConn: Pure sans-I/O RFC 9000 / 9001 / 9002 / 9369 / 9221 QUIC connection
   state machine (docs/plans/lib/http.md, M3).

   Implements: QUIC_CONN *)
structure QuicConn :> QUIC_CONN =
struct
  datatype event =
      HandshakeComplete of TlsTypes.connection_info
    | StreamReadable of QuicTypes.stream_id
    | StreamFinished of QuicTypes.stream_id
    | StreamReset of QuicTypes.stream_id * IntInf.int
    | StopSending of QuicTypes.stream_id * IntInf.int
    | DatagramReceived of Word8Vector.vector
    | Closed of {isApp : bool, errorCode : IntInf.int, reason : string}

  type client_config = {
    tls : TlsConfig.client_config,
    host : string option,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    rng : CryptoRandom.source
  }

  type server_config = {
    tls : TlsConfig.server_config,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    rng : CryptoRandom.source,
    addrValidated : bool
  }

  type level_state = {
    sendCipher : QuicCrypto.packet_cipher option ref,
    recvCipher : QuicCrypto.packet_cipher option ref,
    nextSendPn : IntInf.int ref,
    largestRecvPn : IntInf.int option ref,
    largestRecvTime : Time.time option ref,
    recvPns : IntInf.int list ref, (* descending unique PNs *)
    ackNeeded : bool ref,
    discarded : bool ref,
    cryptoOut : ByteBuf.t,
    cryptoOutOff : int ref,
    cryptoRetransmitHead : (int * Word8Vector.vector) option ref,
    cryptoRetransmit : (int * Word8Vector.vector) Queue.t ref,
    cryptoInChunks : (int * Word8Vector.vector) list ref,
    cryptoInContig : int ref
  }

  type stream_state = {
    id : QuicTypes.stream_id,
    (* Send side *)
    sendBuf : ByteBuf.t,
    sendStartOff : IntInf.int ref, (* offset of byte 0 in sendBuf *)
    sendNextOff : IntInf.int ref,  (* next unsent stream offset *)
    sendFin : bool ref,
    sendFinSent : bool ref,
    sendMaxData : IntInf.int ref,
    sendRetransmitHead : (IntInf.int * bool * Word8Vector.vector) option ref,
    sendRetransmit : (IntInf.int * bool * Word8Vector.vector) Queue.t ref,
    sendReset : IntInf.int option ref,
    (* Receive side *)
    recvChunks : (IntInf.int * Word8Vector.vector) list ref,
    recvContigOff : IntInf.int ref,
    recvReady : ByteBuf.t,
    recvReadyPos : int ref,
    recvFinalSize : IntInf.int option ref,
    recvMaxData : IntInf.int ref,
    recvWindow : IntInf.int,
    recvFinNotified : bool ref,
    recvReset : IntInf.int option ref
  }

  type conn = {
    isClient : bool,
    version : Word32.word,
    rng : CryptoRandom.source,
    tls : TlsQuic.quic_engine,
    localCid : Word8Vector.vector,
    remoteCid : Word8Vector.vector ref,
    origDcid : Word8Vector.vector,
    peerInitialScid : Word8Vector.vector option ref,
    retryScid : Word8Vector.vector option ref,
    retryToken : Word8Vector.vector ref,
    retryReceived : bool ref,
    localParams : QuicTypes.transport_params,
    peerParams : QuicTypes.transport_params option ref,
    initLvl : level_state,
    hsLvl : level_state,
    appLvl : level_state,
    appWriteSecret : Word8Vector.vector option ref,
    appReadSecret : Word8Vector.vector option ref,
    appSuite : TlsTypes.cipher_suite option ref,
    appKeyPhase : bool ref,
    appKeyUpdatePending : bool ref,
    appMinPnInPhase : IntInf.int option ref,
    appSealedInPhase : IntInf.int ref,
    appPrevRecvCipher : QuicCrypto.packet_cipher option ref,
    appPrevDiscardAt : Time.time option ref,
    aeadDecryptFails : IntInf.int ref,
    recovery : QuicRecovery.state,
    streams : stream_state list ref,
    nextBidiSeq : IntInf.int ref,
    nextUniSeq : IntInf.int ref,
    peerMaxBidiStreams : IntInf.int ref,
    peerMaxUniStreams : IntInf.int ref,
    localMaxBidiStreams : IntInf.int ref,
    localMaxUniStreams : IntInf.int ref,
    connSendData : IntInf.int ref,
    peerMaxData : IntInf.int ref,
    connRecvData : IntInf.int ref,
    connConsumedData : IntInf.int ref,
    localMaxData : IntInf.int ref,
    peerResetTokens : Word8Vector.vector list ref,
    peerActiveCids : (IntInf.int * Word8Vector.vector * Word8Vector.vector) list ref,
    peerRetirePriorTo : IntInf.int ref,
    pendingAppCtrl : QuicFrame.frame Queue.t ref,
    pendingDatagrams : Word8Vector.vector Queue.t ref,
    recvDatagrams : Word8Vector.vector Queue.t ref,
    recvDatagramCount : int ref,
    events : event list ref,
    established : bool ref,
    handshakeConfirmed : bool ref,
    handshakeDoneSent : bool ref,
    closed : bool ref,
    closeSent : bool ref,
    pendingClose : QuicFrame.frame option ref,
    addrValidated : bool ref,
    bytesRecvUnval : IntInf.int ref,
    bytesSentUnval : IntInf.int ref,
    lastActivity : Time.time option ref,
    ptoProbeSpace : QuicFrame.pn_space option ref,
    ptoProbesLeft : int ref,
    recvAuthCount : int ref,
    recvPathResponses : Word8Vector.vector Queue.t ref
  }

  fun popHeadQueue (headRef : 'a option ref, qRef : 'a Queue.t ref) : ('a * ('a -> unit)) option =
    case !headRef of
      SOME x => (headRef := NONE; SOME (x, fn tail => headRef := SOME tail))
    | NONE =>
        case Queue.dequeue (!qRef) of
          NONE => NONE
        | SOME (x, rest) => (qRef := rest; SOME (x, fn tail => headRef := SOME tail))

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val maxCryptoBuf = 65536
  val maxChunkPayload = 1000
  val maxOooChunks = 1024
  val maxRecvDatagrams = 256

  fun aeadConfidentialityLimit (suiteOpt : TlsTypes.cipher_suite option) : IntInf.int =
    case suiteOpt of
      SOME TlsTypes.Tls13ChaCha20Poly1305Sha256 => IntInf.<< (i1, 0w62)
    | _ => IntInf.<< (i1, 0w23)

  fun aeadIntegrityLimit (suiteOpt : TlsTypes.cipher_suite option) : IntInf.int =
    case suiteOpt of
      SOME TlsTypes.Tls13ChaCha20Poly1305Sha256 => IntInf.<< (i1, 0w36)
    | SOME TlsTypes.Tls13Aes128CcmSha256 => IntInf.<< (i1, 0w21)
    | SOME TlsTypes.Tls13Aes128Ccm8Sha256 => IntInf.<< (i1, 0w21)
    | _ => IntInf.<< (i1, 0w52)

  fun recordAeadFail (c : conn) : unit =
    let
      val nextFails = IntInf.+ (!(#aeadDecryptFails c), i1)
      val () = #aeadDecryptFails c := nextFails
      val lim = aeadIntegrityLimit (!(#appSuite c))
    in
      if IntInf.>= (nextFails, lim) then
        if not (!(#closed c)) then
          (#closed c := true;
           #pendingClose c := SOME (QuicFrame.ConnectionClose {
             isApp = false, errorCode = QuicTypes.aeadLimitReached, frameType = NONE,
             reason = "AEAD integrity limit reached"
           });
           #events c := Closed {isApp = false, errorCode = QuicTypes.aeadLimitReached, reason = "AEAD integrity limit reached"} :: !(#events c))
        else ()
      else ()
    end

  fun newLevel () : level_state = {
    sendCipher = ref NONE,
    recvCipher = ref NONE,
    nextSendPn = ref i0,
    largestRecvPn = ref NONE,
    largestRecvTime = ref NONE,
    recvPns = ref [],
    ackNeeded = ref false,
    discarded = ref false,
    cryptoOut = ByteBuf.new 512,
    cryptoOutOff = ref 0,
    cryptoRetransmitHead = ref NONE,
    cryptoRetransmit = ref Queue.empty,
    cryptoInChunks = ref [],
    cryptoInContig = ref 0
  }

  fun levelOf (c : conn, sp : QuicFrame.pn_space) : level_state =
    case sp of
      QuicFrame.InitialSpace => #initLvl c
    | QuicFrame.HandshakeSpace => #hsLvl c
    | QuicFrame.AppSpace => #appLvl c

  fun spaceOfEnc (lvl : TlsQuic.enc_level) : QuicFrame.pn_space =
    case lvl of
      TlsQuic.Initial => QuicFrame.InitialSpace
    | TlsQuic.Handshake => QuicFrame.HandshakeSpace
    | _ => QuicFrame.AppSpace

  fun pushEvent (c : conn, ev : event) = #events c := ev :: !(#events c)

  fun queueClose (c : conn, isApp : bool, code : IntInf.int, ft : IntInf.int option, reason : string) =
    if !(#closed c) then ()
    else
      (#closed c := true;
       #pendingClose c := SOME (QuicFrame.ConnectionClose {
         isApp = isApp, errorCode = code, frameType = ft, reason = reason
       });
       pushEvent (c, Closed {isApp = isApp, errorCode = code, reason = reason}))

  fun installInitialKeys (c : conn, dcid : Word8Vector.vector) =
    let
      val {clientInitialSecret, serverInitialSecret} =
        QuicCrypto.deriveInitialSecrets {version = #version c, dcid = dcid}
      val (sendSec, recvSec) =
        if #isClient c then (clientInitialSecret, serverInitialSecret)
        else (serverInitialSecret, clientInitialSecret)
      val sc = QuicCrypto.preparePacketCipher {
        version = #version c, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sendSec
      }
      val rc = QuicCrypto.preparePacketCipher {
        version = #version c, suite = TlsTypes.Tls13Aes128GcmSha256, secret = recvSec
      }
    in
      #sendCipher (#initLvl c) := SOME sc;
      #recvCipher (#initLvl c) := SOME rc
    end

  fun drainTlsEvents (c : conn) =
    let
      val evs = TlsQuic.pollEvents (#tls c)
      (* Check peer transport parameters as soon as TLS exposes them *)
      val () =
        case (!(#peerParams c), TlsQuic.peerTransportParams (#tls c)) of
          (NONE, SOME rawTp) =>
            (let
               val tp = QuicTypes.decodeTransportParams {isServerParams = #isClient c, bytes = rawTp}
               (* RFC 9000 section 7.3: authenticate peer Connection IDs *)
               val () =
                 case (!(#peerInitialScid c), #initialSourceCid tp) of
                   (SOME expScid, SOME gotScid) =>
                     if expScid <> gotScid then
                       raise QuicTypes.QuicError {
                         code = QuicTypes.transportParameterError, frameType = NONE,
                         message = "peer initial_source_connection_id mismatch"
                       }
                     else ()
                 | (SOME _, NONE) =>
                     raise QuicTypes.QuicError {
                       code = QuicTypes.transportParameterError, frameType = NONE,
                       message = "peer omitted required initial_source_connection_id"
                     }
                 | _ => ()
               val () =
                 if #isClient c then
                   (case #originalDcid tp of
                      SOME od =>
                        if od <> #origDcid c then
                          raise QuicTypes.QuicError {
                            code = QuicTypes.transportParameterError, frameType = NONE,
                            message = "server original_destination_connection_id mismatch"
                          }
                        else ()
                    | NONE =>
                        raise QuicTypes.QuicError {
                          code = QuicTypes.transportParameterError, frameType = NONE,
                          message = "server omitted required original_destination_connection_id"
                        };
                    case (!(#retryScid c), #retrySourceCid tp) of
                      (NONE, NONE) => ()
                    | (SOME expRetry, SOME gotRetry) =>
                        if expRetry <> gotRetry then
                          raise QuicTypes.QuicError {
                            code = QuicTypes.transportParameterError, frameType = NONE,
                            message = "server retry_source_connection_id mismatch"
                          }
                        else ()
                    | (NONE, SOME _) =>
                        raise QuicTypes.QuicError {
                          code = QuicTypes.transportParameterError, frameType = NONE,
                          message = "server sent unexpected retry_source_connection_id without Retry"
                        }
                    | (SOME _, NONE) =>
                        raise QuicTypes.QuicError {
                          code = QuicTypes.transportParameterError, frameType = NONE,
                          message = "server omitted required retry_source_connection_id after Retry"
                        })
                 else ()
               val () =
                 case #statelessResetToken tp of
                   SOME tok => #peerResetTokens c := tok :: !(#peerResetTokens c)
                 | NONE => ()
             in
               #peerParams c := SOME tp;
               #peerMaxData c := #initialMaxData tp;
               #peerMaxBidiStreams c := #initialMaxStreamsBidi tp;
               #peerMaxUniStreams c := #initialMaxStreamsUni tp;
               QuicRecovery.setMaxAckDelay (#recovery c, Time.fromMilliseconds (IntInf.fromInt (#maxAckDelayMs tp)))
             end handle QuicTypes.QuicError {code, frameType, message} =>
               queueClose (c, false, code, frameType, message))
        | _ => ()
    in
      List.app (fn ev =>
        case ev of
          TlsQuic.CryptoData (encLvl, bytes) =>
            let val lvl = levelOf (c, spaceOfEnc encLvl)
            in ByteBuf.pushBytes (#cryptoOut lvl, bytes) end
        | TlsQuic.WriteSecret (encLvl, suite, sec) =>
            let
              val lvl = levelOf (c, spaceOfEnc encLvl)
              val pc = QuicCrypto.preparePacketCipher {version = #version c, suite = suite, secret = sec}
            in
              #sendCipher lvl := SOME pc;
              case encLvl of
                TlsQuic.Application => (#appWriteSecret c := SOME sec; #appSuite c := SOME suite)
              | _ => ()
            end
        | TlsQuic.ReadSecret (encLvl, suite, sec) =>
            let
              val lvl = levelOf (c, spaceOfEnc encLvl)
              val pc = QuicCrypto.preparePacketCipher {version = #version c, suite = suite, secret = sec}
            in
              #recvCipher lvl := SOME pc;
              case encLvl of
                TlsQuic.Application => (#appReadSecret c := SOME sec; #appSuite c := SOME suite)
              | _ => ()
            end
        | TlsQuic.HandshakeComplete info =>
            if not (!(#established c)) then
              (#established c := true;
               pushEvent (c, HandshakeComplete info);
               if not (#isClient c) then
                 (* Server confirms handshake upon completing TLS and sends HANDSHAKE_DONE *)
                 (#handshakeConfirmed c := true;
                  QuicRecovery.onHandshakeConfirmed (#recovery c);
                  #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), QuicFrame.HandshakeDone);
                  #handshakeDoneSent c := true)
               else ())
            else ()
        | TlsQuic.Alert alertDesc =>
            let val ab = TlsError.alertToByte alertDesc
            in queueClose (c, false, QuicTypes.cryptoError ab, NONE, TlsError.alertToString alertDesc) end) evs
    end

  fun makeConn {isClient, version, rng, tls, localCid, remoteCid, origDcid, localParams, addrValidated} : conn =
    let
      val c : conn = {
        isClient = isClient,
        version = version,
        rng = rng,
        tls = tls,
        localCid = localCid,
        remoteCid = ref remoteCid,
        origDcid = origDcid,
        peerInitialScid = ref (if isClient then NONE else SOME remoteCid),
        retryScid = ref NONE,
        retryToken = ref (Word8Vector.fromList []),
        retryReceived = ref false,
        localParams = localParams,
        peerParams = ref NONE,
        initLvl = newLevel (),
        hsLvl = newLevel (),
        appLvl = newLevel (),
        appWriteSecret = ref NONE,
        appReadSecret = ref NONE,
        appSuite = ref NONE,
        appKeyPhase = ref false,
        appKeyUpdatePending = ref false,
        appMinPnInPhase = ref NONE,
        appSealedInPhase = ref i0,
        appPrevRecvCipher = ref NONE,
        appPrevDiscardAt = ref NONE,
        aeadDecryptFails = ref i0,
        recovery = QuicRecovery.new {
          initialRtt = Time.fromMilliseconds (IntInf.fromInt 100),
          maxDatagramSize = 1200,
          maxAckDelay = Time.fromMilliseconds (IntInf.fromInt 25)
        },
        streams = ref [],
        nextBidiSeq = ref i0,
        nextUniSeq = ref i0,
        peerMaxBidiStreams = ref i0,
        peerMaxUniStreams = ref i0,
        localMaxBidiStreams = ref (#initialMaxStreamsBidi localParams),
        localMaxUniStreams = ref (#initialMaxStreamsUni localParams),
        connSendData = ref i0,
        peerMaxData = ref i0,
        connRecvData = ref i0,
        connConsumedData = ref i0,
        localMaxData = ref (#initialMaxData localParams),
        peerResetTokens = ref [],
        peerActiveCids = ref [(i0, remoteCid, Word8Vector.fromList [])],
        peerRetirePriorTo = ref i0,
        pendingAppCtrl = ref Queue.empty,
        pendingDatagrams = ref Queue.empty,
        recvDatagrams = ref Queue.empty,
        recvDatagramCount = ref 0,
        events = ref [],
        established = ref false,
        handshakeConfirmed = ref false,
        handshakeDoneSent = ref false,
        closed = ref false,
        closeSent = ref false,
        pendingClose = ref NONE,
        addrValidated = ref addrValidated,
        bytesRecvUnval = ref i0,
        bytesSentUnval = ref i0,
        lastActivity = ref NONE,
        ptoProbeSpace = ref NONE,
        ptoProbesLeft = ref 0,
        recvAuthCount = ref 0,
        recvPathResponses = ref Queue.empty
      }
      val () = installInitialKeys (c, origDcid)
      val () = drainTlsEvents c
    in c end

  fun newClient ({tls, host, version, transportParams, rng} : client_config) : conn =
    let
      val lcid = CryptoRandom.bytes rng 8
      val odcid = CryptoRandom.bytes rng 8
      val tp : QuicTypes.transport_params = {
        originalDcid = NONE,
        maxIdleTimeoutMs = #maxIdleTimeoutMs transportParams,
        statelessResetToken = NONE,
        maxUdpPayloadSize = #maxUdpPayloadSize transportParams,
        initialMaxData = #initialMaxData transportParams,
        initialMaxStreamDataBidiLocal = #initialMaxStreamDataBidiLocal transportParams,
        initialMaxStreamDataBidiRemote = #initialMaxStreamDataBidiRemote transportParams,
        initialMaxStreamDataUni = #initialMaxStreamDataUni transportParams,
        initialMaxStreamsBidi = #initialMaxStreamsBidi transportParams,
        initialMaxStreamsUni = #initialMaxStreamsUni transportParams,
        ackDelayExponent = #ackDelayExponent transportParams,
        maxAckDelayMs = #maxAckDelayMs transportParams,
        disableActiveMigration = #disableActiveMigration transportParams,
        activeConnectionIdLimit = #activeConnectionIdLimit transportParams,
        initialSourceCid = SOME lcid,
        retrySourceCid = NONE,
        maxDatagramFrameSize = #maxDatagramFrameSize transportParams
      }
      val rawTp = QuicTypes.encodeTransportParams tp
      val qTls = TlsQuic.newClient (tls, {host = host, transportParams = rawTp})
    in
      makeConn {
        isClient = true, version = version, rng = rng, tls = qTls,
        localCid = lcid, remoteCid = odcid, origDcid = odcid,
        localParams = tp, addrValidated = true
      }
    end

  fun newServer ({tls, version, transportParams, rng, addrValidated} : server_config,
                 {clientDcid, clientScid}) : conn =
    let
      val lcid = CryptoRandom.bytes rng 8
      val effectiveOrigDcid = Option.getOpt (#originalDcid transportParams, clientDcid)
      val tp : QuicTypes.transport_params = {
        originalDcid = SOME effectiveOrigDcid,
        maxIdleTimeoutMs = #maxIdleTimeoutMs transportParams,
        statelessResetToken = #statelessResetToken transportParams,
        maxUdpPayloadSize = #maxUdpPayloadSize transportParams,
        initialMaxData = #initialMaxData transportParams,
        initialMaxStreamDataBidiLocal = #initialMaxStreamDataBidiLocal transportParams,
        initialMaxStreamDataBidiRemote = #initialMaxStreamDataBidiRemote transportParams,
        initialMaxStreamDataUni = #initialMaxStreamDataUni transportParams,
        initialMaxStreamsBidi = #initialMaxStreamsBidi transportParams,
        initialMaxStreamsUni = #initialMaxStreamsUni transportParams,
        ackDelayExponent = #ackDelayExponent transportParams,
        maxAckDelayMs = #maxAckDelayMs transportParams,
        disableActiveMigration = #disableActiveMigration transportParams,
        activeConnectionIdLimit = #activeConnectionIdLimit transportParams,
        initialSourceCid = SOME lcid,
        retrySourceCid = #retrySourceCid transportParams,
        maxDatagramFrameSize = #maxDatagramFrameSize transportParams
      }
      val rawTp = QuicTypes.encodeTransportParams tp
      val qTls = TlsQuic.newServer (tls, {transportParams = rawTp})
    in
      makeConn {
        isClient = false, version = version, rng = rng, tls = qTls,
        localCid = lcid, remoteCid = clientScid, origDcid = clientDcid,
        localParams = tp, addrValidated = addrValidated
      }
    end

  fun localCid (c : conn) = #localCid c
  fun remoteCid (c : conn) = !(#remoteCid c)
  fun version (c : conn) = #version c

  (* ---- Stream Table & Out-of-Order Reassembly ---- *)

  fun findStream (c : conn, sid : QuicTypes.stream_id) : stream_state option =
    List.find (fn s => #id s = sid) (!(#streams c))

  fun initialSendMaxForStream (c : conn, sid : QuicTypes.stream_id) : IntInf.int =
    case !(#peerParams c) of
      NONE => i0
    | SOME pp =>
        let val localInit = (QuicTypes.isClientInitiated sid = #isClient c)
        in
          if QuicTypes.isUni sid then #initialMaxStreamDataUni pp
          else if localInit then #initialMaxStreamDataBidiRemote pp
          else #initialMaxStreamDataBidiLocal pp
        end

  fun initialRecvMaxForStream (c : conn, sid : QuicTypes.stream_id) : IntInf.int =
    let
      val lp = #localParams c
      val localInit = (QuicTypes.isClientInitiated sid = #isClient c)
    in
      if QuicTypes.isUni sid then #initialMaxStreamDataUni lp
      else if localInit then #initialMaxStreamDataBidiLocal lp
      else #initialMaxStreamDataBidiRemote lp
    end

  fun getOrCreateStream (c : conn, sid : QuicTypes.stream_id) : stream_state =
    case findStream (c, sid) of
      SOME s => s
    | NONE =>
        let
          val recvWin = initialRecvMaxForStream (c, sid)
          val s : stream_state = {
            id = sid,
            sendBuf = ByteBuf.new 256,
            sendStartOff = ref i0,
            sendNextOff = ref i0,
            sendFin = ref false,
            sendFinSent = ref false,
            sendMaxData = ref (initialSendMaxForStream (c, sid)),
            sendRetransmitHead = ref NONE,
            sendRetransmit = ref Queue.empty,
            sendReset = ref NONE,
            recvChunks = ref [],
            recvContigOff = ref i0,
            recvReady = ByteBuf.new 256,
            recvReadyPos = ref 0,
            recvFinalSize = ref NONE,
            recvMaxData = ref recvWin,
            recvWindow = recvWin,
            recvFinNotified = ref false,
            recvReset = ref NONE
          }
        in #streams c := s :: !(#streams c); s end

  (* Iterative non-overlapping chunk insertion: drops bytes <= contig or already covered
     by existing chunks, keeping chunks sorted and disjoint (immune to overlap OOM & stack overflow). *)
  fun insertChunkNonOverlap (contig : IntInf.int, off0 : IntInf.int, data0 : Word8Vector.vector,
                             chunks : (IntInf.int * Word8Vector.vector) list)
      : (IntInf.int * Word8Vector.vector) list * bool =
    let
      val len0 = IntInf.fromInt (Word8Vector.length data0)
      val end0 = IntInf.+ (off0, len0)
    in
      if Word8Vector.length data0 = 0 orelse IntInf.<= (end0, contig) then (chunks, true)
      else
        let
          val (startOff, startData) =
            if IntInf.< (off0, contig) then
              let val skip = IntInf.toInt (IntInf.- (contig, off0))
              in (contig, Word8VectorSlice.vector (Word8VectorSlice.slice (data0, skip, NONE))) end
            else (off0, data0)
          fun loop (curOff, curData, remChunks, accRev, count) =
            let val curLen = Word8Vector.length curData
            in
              if curLen = 0 then
                (List.revAppend (accRev, remChunks), count + length remChunks <= maxOooChunks)
              else
                case remChunks of
                  [] =>
                    if count + 1 > maxOooChunks then (List.rev accRev, false)
                    else (List.rev ((curOff, curData) :: accRev), true)
                | (cOff, cData) :: rest =>
                    let
                      val cEnd = IntInf.+ (cOff, IntInf.fromInt (Word8Vector.length cData))
                      val curEnd = IntInf.+ (curOff, IntInf.fromInt curLen)
                    in
                      if IntInf.<= (cEnd, curOff) then
                        loop (curOff, curData, rest, (cOff, cData) :: accRev, count + 1)
                      else if IntInf.<= (curEnd, cOff) then
                        if count + 1 + length remChunks > maxOooChunks then (List.revAppend (accRev, remChunks), false)
                        else (List.revAppend ((curOff, curData) :: accRev, remChunks), true)
                      else
                        let
                          val (accRev1, count1) =
                            if IntInf.< (curOff, cOff) then
                              let
                                val prefixLen = IntInf.toInt (IntInf.- (cOff, curOff))
                                val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (curData, 0, SOME prefixLen))
                              in ((curOff, prefix) :: accRev, count + 1) end
                            else (accRev, count)
                          val accRev2 = (cOff, cData) :: accRev1
                          val count2 = count1 + 1
                        in
                          if IntInf.<= (curEnd, cEnd) then
                            (List.revAppend (accRev2, rest), count2 + length rest <= maxOooChunks)
                          else
                            let
                              val skip = IntInf.toInt (IntInf.- (cEnd, curOff))
                              val tail = Word8VectorSlice.vector (Word8VectorSlice.slice (curData, skip, NONE))
                            in loop (cEnd, tail, rest, accRev2, count2) end
                        end
                    end
            end
        in loop (startOff, startData, chunks, [], 0) end
    end

  fun drainContigChunks (contig : IntInf.int, chunks : (IntInf.int * Word8Vector.vector) list,
                         onBytes : Word8VectorSlice.slice -> unit)
      : IntInf.int * (IntInf.int * Word8Vector.vector) list =
    case chunks of
      [] => (contig, [])
    | (off, data) :: rest =>
        if IntInf.> (off, contig) then (contig, chunks)
        else
          let
            val len = IntInf.fromInt (Word8Vector.length data)
            val endOff = IntInf.+ (off, len)
          in
            if IntInf.<= (endOff, contig) then
              (* Fully duplicate/overlapping *)
              drainContigChunks (contig, rest, onBytes)
            else
              let
                val skip = IntInf.toInt (IntInf.- (contig, off))
                val take = Word8Vector.length data - skip
                val () = onBytes (Word8VectorSlice.slice (data, skip, SOME take))
              in drainContigChunks (endOff, rest, onBytes) end
          end

  (* ---- Received Packet Number Tracking & ACK Frame Generation ---- *)

  fun recordRecvPn (lvl : level_state, pn : IntInf.int, now : Time.time) : bool =
    let
      (* Insert descending; return false if duplicate *)
      fun ins [] = ([pn], true)
        | ins (x :: xs) =
            if pn = x then (x :: xs, false)
            else if IntInf.> (pn, x) then (pn :: x :: xs, true)
            else let val (xs', added) = ins xs in (x :: xs', added) end
      val (pns', isNew) = ins (!(#recvPns lvl))
    in
      if not isNew then false
      else
        let
          (* Keep at most 1024 recent PNs bounded in RAM *)
          fun takeN (0, _) = []
            | takeN (_, []) = []
            | takeN (k, y :: ys) = y :: takeN (k - 1, ys)
          val () = #recvPns lvl := takeN (1024, pns')
          val () =
            case !(#largestRecvPn lvl) of
              NONE => (#largestRecvPn lvl := SOME pn; #largestRecvTime lvl := SOME now)
            | SOME lp =>
                if IntInf.> (pn, lp) then (#largestRecvPn lvl := SOME pn; #largestRecvTime lvl := SOME now)
                else ()
        in true end
    end

  fun buildAckFrame (c : conn, lvl : level_state, now : Time.time) : QuicFrame.frame option =
    case !(#recvPns lvl) of
      [] => NONE
    | largest :: rest =>
        let
          (* Collapse descending PNs into contiguous [lo, hi] blocks *)
          fun toBlocks (hi, lo, [], acc) = List.rev ((lo, hi) :: acc)
            | toBlocks (hi, lo, p :: ps, acc) =
                if IntInf.+ (p, i1) = lo then toBlocks (hi, p, ps, acc)
                else toBlocks (p, p, ps, (lo, hi) :: acc)
          val blocks = toBlocks (largest, largest, rest, [])
          val (lo0, hi0) = hd blocks
          val firstRange = IntInf.- (hi0, lo0)
          fun toRanges (_, [], acc) = List.rev acc
            | toRanges (prevLo, (lo, hi) :: bs, acc) =
                let
                  val gap = IntInf.- (IntInf.- (prevLo, hi), IntInf.fromInt 2)
                  val rlen = IntInf.- (hi, lo)
                in toRanges (lo, bs, QuicFrame.AckRange {gap = gap, length = rlen} :: acc) end
          val ranges = toRanges (lo0, tl blocks, [])
          val delayUs =
            case !(#largestRecvTime lvl) of
              NONE => i0
            | SOME t => if Time.> (now, t) then Time.toMicroseconds (Time.- (now, t)) else i0
          val ackDelayEnc = IntInf.~>> (delayUs, Word.fromInt (#ackDelayExponent (#localParams c)))
        in
          SOME (QuicFrame.Ack {
            largest = largest,
            delay = ackDelayEnc,
            firstRange = firstRange,
            ranges = ranges,
            ecn = NONE
          })
        end

  (* ---- Retransmission Helper ---- *)

  fun requeueLostPacket (c : conn, pkt : QuicRecovery.sent_packet) : unit =
    let val lvl = levelOf (c, #space pkt)
    in
      if !(#discarded lvl) then ()
      else
        List.app (fn f =>
          case f of
            QuicFrame.Crypto {offset, data} =>
              #cryptoRetransmit lvl := Queue.enqueue (!(#cryptoRetransmit lvl), (IntInf.toInt offset, data))
          | QuicFrame.Stream {streamId, offset, fin, data} =>
              (case findStream (c, streamId) of
                 SOME s => #sendRetransmit s := Queue.enqueue (!(#sendRetransmit s), (offset, fin, data))
               | NONE => ())
          | QuicFrame.ResetStream _ => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | QuicFrame.StopSending _ => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | QuicFrame.MaxData _ => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | QuicFrame.MaxStreamData _ => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | QuicFrame.MaxStreams _ => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | QuicFrame.HandshakeDone => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | QuicFrame.PathResponse _ => #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), f)
          | _ => ()) (#frames pkt)
    end

  (* ---- Incoming Frame Dispatch ---- *)

  fun streamPrevHigh (s : stream_state) : IntInf.int =
    List.foldl (fn ((o0, d0), mx) => IntInf.max (mx, IntInf.+ (o0, IntInf.fromInt (Word8Vector.length d0))))
      (!(#recvContigOff s)) (!(#recvChunks s))

  fun handleFrame (c : conn, sp : QuicFrame.pn_space, f : QuicFrame.frame, now : Time.time) : unit =
    case f of
      QuicFrame.Padding _ => ()
    | QuicFrame.Ping => ()
    | QuicFrame.Ack {largest, delay, firstRange, ranges, ...} =>
        let
          val lvl = levelOf (c, sp)
          (* RFC 9000 s13.1: ACK for an unsent packet number is a PROTOCOL_VIOLATION *)
          val () =
            if IntInf.>= (largest, !(#nextSendPn lvl)) then
              raise QuicTypes.QuicError {
                code = QuicTypes.protocolViolation,
                frameType = SOME (QuicFrame.frameTypeId f),
                message = "ACK acknowledges unsent packet number"
              }
            else ()
          val exp = case !(#peerParams c) of SOME pp => #ackDelayExponent pp | NONE => 3
          val {lost, ...} = QuicRecovery.onAckReceived (#recovery c, {
            space = sp, largest = largest, delay = delay,
            firstRange = firstRange, ranges = ranges, now = now, ackDelayExponent = exp
          })
          val () = List.app (fn lp => requeueLostPacket (c, lp)) lost
          (* Once client's Handshake packet is acked (or server receives Handshake ACK after HS done), discard old spaces *)
          val () =
            case sp of
              QuicFrame.HandshakeSpace =>
                if not (#isClient c) andalso !(#established c) andalso not (!(#discarded (#hsLvl c))) then
                  (#discarded (#hsLvl c) := true; QuicRecovery.discardSpace (#recovery c, QuicFrame.HandshakeSpace))
                else ()
            | _ => ()
        in () end
    | QuicFrame.Crypto {offset, data} =>
        let
          val lvl = levelOf (c, sp)
          val contig = !(#cryptoInContig lvl)
          val contigInf = IntInf.fromInt contig
          val endOffInf = IntInf.+ (offset, IntInf.fromInt (Word8Vector.length data))
          (* Check CRYPTO buffer bound in IntInf before any IntInf.toInt conversion (prevents Overflow DoS) *)
          val () =
            if IntInf.> (IntInf.- (endOffInf, contigInf), IntInf.fromInt maxCryptoBuf) then
              raise QuicTypes.QuicError {code = QuicTypes.cryptoBufferExceeded, frameType = SOME (IntInf.fromInt 0x06), message = "CRYPTO reassembly buffer exceeded"}
            else ()
          val (ins, okChunks) =
            insertChunkNonOverlap (contigInf, offset, data, List.map (fn (o0, d0) => (IntInf.fromInt o0, d0)) (!(#cryptoInChunks lvl)))
          val () =
            if not okChunks then
              raise QuicTypes.QuicError {code = QuicTypes.cryptoBufferExceeded, frameType = SOME (IntInf.fromInt 0x06), message = "CRYPTO out-of-order chunk limit exceeded"}
            else ()
          val readyBuf = ByteBuf.new 256
          val (newContig, remChunks) = drainContigChunks (contigInf, ins, fn sl => ByteBuf.pushSlice (readyBuf, sl))
          val () = #cryptoInContig lvl := IntInf.toInt newContig
          val () = #cryptoInChunks lvl := List.map (fn (o0, d0) => (IntInf.toInt o0, d0)) remChunks
          val ready = ByteBuf.toVector readyBuf
        in
          if Word8Vector.length ready > 0 then
            let
              val encLvl =
                case sp of
                  QuicFrame.InitialSpace => TlsQuic.Initial
                | QuicFrame.HandshakeSpace => TlsQuic.Handshake
                | QuicFrame.AppSpace => TlsQuic.Application
              val () =
                (TlsQuic.feedCrypto (#tls c, encLvl, Word8VectorSlice.full ready);
                 drainTlsEvents c)
                handle TlsError.Error {kind, message, ...} =>
                  let
                    val ab =
                      case kind of
                        TlsError.LocalAlert a => TlsError.alertToByte a
                      | TlsError.RemoteAlert a => TlsError.alertToByte a
                      | _ => 0wx50
                  in queueClose (c, false, QuicTypes.cryptoError ab, SOME (IntInf.fromInt 0x06), message) end
            in () end
          else ()
        end
    | QuicFrame.Stream {streamId, offset, fin, data} =>
        let
          val peerInit = (QuicTypes.isClientInitiated streamId <> #isClient c)
          val seq = IntInf.div (streamId, IntInf.fromInt 4)
          val () =
            if QuicTypes.isUni streamId andalso not peerInit then
              raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (QuicFrame.frameTypeId f), message = "peer sent STREAM frame on locally-initiated unidirectional stream"}
            else if not peerInit andalso IntInf.>= (seq, !(#nextBidiSeq c)) then
              raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (QuicFrame.frameTypeId f), message = "peer sent STREAM frame on unopened locally-initiated stream"}
            else if peerInit then
              let
                val lim = if QuicTypes.isBidi streamId then !(#localMaxBidiStreams c) else !(#localMaxUniStreams c)
              in
                if IntInf.>= (seq, lim) then
                  raise QuicTypes.QuicError {code = QuicTypes.streamLimitError, frameType = SOME (QuicFrame.frameTypeId f), message = "peer exceeded MAX_STREAMS limit"}
                else ()
              end
            else ()
          val s = getOrCreateStream (c, streamId)
          val dataLen = IntInf.fromInt (Word8Vector.length data)
          val endOff = IntInf.+ (offset, dataLen)
          (* Validate FINAL_SIZE_ERROR (RFC 9000 section 4.5) *)
          val prevHigh = streamPrevHigh s
          val () =
            case !(#recvFinalSize s) of
              NONE =>
                if fin then
                  (if IntInf.< (endOff, prevHigh) then
                     raise QuicTypes.QuicError {code = QuicTypes.finalSizeError, frameType = SOME (QuicFrame.frameTypeId f), message = "stream FIN final size below previously received offset"}
                   else #recvFinalSize s := SOME endOff)
                else ()
            | SOME fs =>
                if (fin andalso endOff <> fs) orelse IntInf.> (endOff, fs) then
                  raise QuicTypes.QuicError {code = QuicTypes.finalSizeError, frameType = SOME (QuicFrame.frameTypeId f), message = "conflicting or exceeded stream final size"}
                else ()
          (* Enforce per-stream and connection flow control *)
          val () =
            if IntInf.> (endOff, !(#recvMaxData s)) then
              raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = SOME (QuicFrame.frameTypeId f), message = "peer exceeded stream MAX_STREAM_DATA"}
            else ()
          val newHigh = IntInf.max (prevHigh, endOff)
          val delta = IntInf.- (newHigh, prevHigh)
          val () =
            if IntInf.> (delta, i0) then
              (if IntInf.> (IntInf.+ (!(#connRecvData c), delta), !(#localMaxData c)) then
                 raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = SOME (QuicFrame.frameTypeId f), message = "peer exceeded connection MAX_DATA"}
               else #connRecvData c := IntInf.+ (!(#connRecvData c), delta))
            else ()
          val prevContig = !(#recvContigOff s)
          val (ins, okChunks) =
            if Word8Vector.length data > 0 then insertChunkNonOverlap (prevContig, offset, data, !(#recvChunks s))
            else (!(#recvChunks s), true)
          val () =
            if not okChunks then
              raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = SOME (QuicFrame.frameTypeId f), message = "STREAM out-of-order chunk limit exceeded"}
            else ()
          val (newContig, rem) = drainContigChunks (prevContig, ins, fn sl => ByteBuf.pushSlice (#recvReady s, sl))
          val () = #recvContigOff s := newContig
          val () = #recvChunks s := rem
          val () = if IntInf.> (newContig, prevContig) then pushEvent (c, StreamReadable streamId) else ()
          val () =
            case !(#recvFinalSize s) of
              SOME fs =>
                if newContig = fs andalso not (!(#recvFinNotified s)) then
                  (#recvFinNotified s := true; pushEvent (c, StreamFinished streamId))
                else ()
            | NONE => ()
        in () end
    | QuicFrame.ResetStream {streamId, appErrorCode, finalSize} =>
        let
          val peerInit = (QuicTypes.isClientInitiated streamId <> #isClient c)
          val seq = IntInf.div (streamId, IntInf.fromInt 4)
          val () =
            if QuicTypes.isUni streamId andalso not peerInit then
              raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM on locally-initiated unidirectional stream"}
            else if not peerInit andalso IntInf.>= (seq, !(#nextBidiSeq c)) then
              raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM on unopened locally-initiated stream"}
            else if peerInit then
              let val lim = if QuicTypes.isBidi streamId then !(#localMaxBidiStreams c) else !(#localMaxUniStreams c)
              in
                if IntInf.>= (seq, lim) then
                  raise QuicTypes.QuicError {code = QuicTypes.streamLimitError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM exceeded MAX_STREAMS limit"}
                else ()
              end
            else ()
          val s = getOrCreateStream (c, streamId)
          val prevHigh = streamPrevHigh s
          val () =
            if IntInf.< (finalSize, prevHigh) then
              raise QuicTypes.QuicError {code = QuicTypes.finalSizeError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM final size below received data"}
            else if IntInf.> (finalSize, !(#recvMaxData s)) then
              raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM final size exceeds MAX_STREAM_DATA"}
            else ()
          val () =
            case !(#recvFinalSize s) of
              SOME fs =>
                if fs <> finalSize then
                  raise QuicTypes.QuicError {code = QuicTypes.finalSizeError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM final size mismatch"}
                else ()
            | NONE => #recvFinalSize s := SOME finalSize
          val delta = IntInf.- (finalSize, prevHigh)
          val () =
            if IntInf.> (delta, i0) then
              (if IntInf.> (IntInf.+ (!(#connRecvData c), delta), !(#localMaxData c)) then
                 raise QuicTypes.QuicError {code = QuicTypes.flowControlError, frameType = SOME (IntInf.fromInt 0x04), message = "RESET_STREAM final size exceeds connection MAX_DATA"}
               else
                 (#connRecvData c := IntInf.+ (!(#connRecvData c), delta);
                  #connConsumedData c := IntInf.+ (!(#connConsumedData c), delta)))
            else ()
          val () = #recvReset s := SOME appErrorCode
        in pushEvent (c, StreamReset (streamId, appErrorCode)) end
    | QuicFrame.StopSending {streamId, appErrorCode} =>
        let
          val peerInit = (QuicTypes.isClientInitiated streamId <> #isClient c)
          val seq = IntInf.div (streamId, IntInf.fromInt 4)
          val () =
            if QuicTypes.isUni streamId andalso peerInit then
              raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (IntInf.fromInt 0x05), message = "STOP_SENDING on receive-only stream"}
            else if not peerInit then
              let val nextLocal = if QuicTypes.isBidi streamId then !(#nextBidiSeq c) else !(#nextUniSeq c)
              in
                if IntInf.>= (seq, nextLocal) then
                  raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (IntInf.fromInt 0x05), message = "STOP_SENDING on unopened locally-initiated stream"}
                else ()
              end
            else ()
        in pushEvent (c, StopSending (streamId, appErrorCode)) end
    | QuicFrame.MaxData md =>
        if IntInf.> (md, !(#peerMaxData c)) then #peerMaxData c := md else ()
    | QuicFrame.MaxStreamData {streamId, maxData} =>
        let
          val peerInit = (QuicTypes.isClientInitiated streamId <> #isClient c)
          val seq = IntInf.div (streamId, IntInf.fromInt 4)
          val () =
            if QuicTypes.isUni streamId andalso peerInit then
              raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (IntInf.fromInt 0x11), message = "MAX_STREAM_DATA on receive-only stream"}
            else if not peerInit then
              let val nextLocal = if QuicTypes.isBidi streamId then !(#nextBidiSeq c) else !(#nextUniSeq c)
              in
                if IntInf.>= (seq, nextLocal) then
                  raise QuicTypes.QuicError {code = QuicTypes.streamStateError, frameType = SOME (IntInf.fromInt 0x11), message = "MAX_STREAM_DATA on unopened locally-initiated stream"}
                else ()
              end
            else ()
          val s = getOrCreateStream (c, streamId)
        in if IntInf.> (maxData, !(#sendMaxData s)) then #sendMaxData s := maxData else () end
    | QuicFrame.MaxStreams {bidi, maxStreams} =>
        if bidi then
          (if IntInf.> (maxStreams, !(#peerMaxBidiStreams c)) then #peerMaxBidiStreams c := maxStreams else ())
        else
          (if IntInf.> (maxStreams, !(#peerMaxUniStreams c)) then #peerMaxUniStreams c := maxStreams else ())
    | QuicFrame.PathChallenge d =>
        #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), QuicFrame.PathResponse d)
    | QuicFrame.PathResponse d =>
        #recvPathResponses c := Queue.enqueue (!(#recvPathResponses c), d)
    | QuicFrame.HandshakeDone =>
        if #isClient c then
          (#handshakeConfirmed c := true;
           QuicRecovery.onHandshakeConfirmed (#recovery c);
           if not (!(#discarded (#hsLvl c))) then
             (#discarded (#hsLvl c) := true; QuicRecovery.discardSpace (#recovery c, QuicFrame.HandshakeSpace))
           else ())
        else
          raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = SOME (IntInf.fromInt 0x1e), message = "client sent HANDSHAKE_DONE"}
    | QuicFrame.ConnectionClose {isApp, errorCode, reason, ...} =>
        if not (!(#closed c)) then
          (#closed c := true;
           pushEvent (c, Closed {isApp = isApp, errorCode = errorCode, reason = reason}))
        else ()
    | QuicFrame.Datagram d =>
        (case #maxDatagramFrameSize (#localParams c) of
           NONE =>
             raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = SOME (IntInf.fromInt 0x31), message = "DATAGRAM received when max_datagram_frame_size not advertised"}
         | SOME maxSz =>
             let
               val dLen = Word8Vector.length d
               val frameSize = IntInf.fromInt (1 + QuicTypes.varIntSize (IntInf.fromInt dLen) + dLen)
             in
               if maxSz = i0 orelse IntInf.> (frameSize, maxSz) then
                 raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = SOME (IntInf.fromInt 0x31), message = "DATAGRAM frame exceeds max_datagram_frame_size"}
               else if !(#recvDatagramCount c) < maxRecvDatagrams then
                 (#recvDatagrams c := Queue.enqueue (!(#recvDatagrams c), d);
                  #recvDatagramCount c := !(#recvDatagramCount c) + 1;
                  pushEvent (c, DatagramReceived d))
               else ()
             end)
    | QuicFrame.NewToken _ =>
        if not (#isClient c) then
          raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = SOME (IntInf.fromInt 0x07), message = "client sent NEW_TOKEN"}
        else ()
    | QuicFrame.DataBlocked _ => ()
    | QuicFrame.StreamDataBlocked _ => ()
    | QuicFrame.StreamsBlocked _ => ()
    | QuicFrame.NewConnectionId {seqNum, retirePriorTo, cid, resetToken} =>
        let
          val () =
            if IntInf.> (retirePriorTo, !(#peerRetirePriorTo c)) then
              (#peerRetirePriorTo c := retirePriorTo;
               #peerActiveCids c := List.filter (fn (sn, _, _) => IntInf.>= (sn, retirePriorTo)) (!(#peerActiveCids c)))
            else ()
          val already = List.find (fn (sn, _, _) => sn = seqNum) (!(#peerActiveCids c))
        in
          case already of
            SOME (_, oldCid, oldTok) =>
              if oldCid <> cid orelse oldTok <> resetToken then
                raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = SOME (IntInf.fromInt 0x18), message = "conflicting NEW_CONNECTION_ID for existing sequence number"}
              else ()
          | NONE =>
              if IntInf.< (seqNum, !(#peerRetirePriorTo c)) then ()
              else
                let val nextActive = (seqNum, cid, resetToken) :: !(#peerActiveCids c)
                in
                  if length nextActive > #activeConnectionIdLimit (#localParams c) then
                    raise QuicTypes.QuicError {code = QuicTypes.connectionIdLimitError, frameType = SOME (IntInf.fromInt 0x18), message = "peer exceeded active_connection_id_limit"}
                  else
                    (#peerActiveCids c := nextActive;
                     #peerResetTokens c := resetToken :: !(#peerResetTokens c))
                end
        end
    | QuicFrame.RetireConnectionId seq =>
        if IntInf.> (seq, i0) then
          raise QuicTypes.QuicError {code = QuicTypes.protocolViolation, frameType = SOME (IntInf.fromInt 0x19), message = "RETIRE_CONNECTION_ID references unissued sequence number"}
        else ()

  (* ---- Incoming Datagram Processing ---- *)

  fun isStatelessReset (c : conn, datagram : Word8Vector.vector) : bool =
    let
      val len = Word8Vector.length datagram
      val tokens = !(#peerResetTokens c)
    in
      if null tokens orelse len < 21 then false
      else
        let
          val b0 = Word8.toInt (Word8Vector.sub (datagram, 0))
          val isShortForm = b0 < 128 andalso (b0 div 64) mod 2 = 1
        in
          if not isShortForm then false
          else
            let
              val tail16 = Word8VectorSlice.vector (Word8VectorSlice.slice (datagram, len - 16, SOME 16))
            in
              List.foldl (fn (tok, acc) =>
                let val eq = ConstantTime.equalBytes (tok, tail16)
                in acc orelse eq end) false tokens
            end
        end
    end

  fun scheduleOldKeyDiscard (c : conn, now : Time.time) : unit =
    let
      val pto3 = Time.fromMicroseconds (IntInf.* (IntInf.fromInt 3, Time.toMicroseconds (QuicRecovery.ptoDuration (#recovery c, true))))
    in
      #appPrevDiscardAt c := SOME (Time.+ (now, pto3))
    end

  fun expireOldKeys (c : conn, now : Time.time) : unit =
    case !(#appPrevDiscardAt c) of
      SOME t =>
        if Time.>= (now, t) then
          (#appPrevRecvCipher c := NONE; #appPrevDiscardAt c := NONE)
        else ()
    | NONE => ()

  fun tryOpenPacket (c : conn, pktBytes : Word8Vector.vector, sp : QuicFrame.pn_space, now : Time.time) : QuicPacket.opened_packet option =
    let
      val lvl = levelOf (c, sp)
      val scidLen = Word8Vector.length (#localCid c)
      val () = if sp = QuicFrame.AppSpace then expireOldKeys (c, now) else ()
    in
      case !(#recvCipher lvl) of
        NONE => NONE
      | SOME rc =>
          if sp <> QuicFrame.AppSpace then
            (case QuicPacket.openProtectedPacket {
               cipher = rc, bytes = pktBytes, shortDcidLen = scidLen, largestPn = !(#largestRecvPn lvl)
             } of
               SOME opkt => SOME opkt
             | NONE => (recordAeadFail c; NONE))
          else
            (* 1-RTT Short packet: check unprotected key phase bit first (RFC 9001 s6.1) *)
            case QuicPacket.peekUnprotectedKeyPhase {cipher = rc, bytes = pktBytes, shortDcidLen = scidLen} of
              NONE => NONE
            | SOME pktKp =>
                if pktKp = !(#appKeyPhase c) then
                  (case QuicPacket.openProtectedPacket {
                     cipher = rc, bytes = pktBytes, shortDcidLen = scidLen, largestPn = !(#largestRecvPn lvl)
                   } of
                     SOME opkt =>
                       (if !(#appKeyUpdatePending c) then
                          (#appKeyUpdatePending c := false;
                           scheduleOldKeyDiscard (c, now))
                        else ();
                        (case !(#appMinPnInPhase c) of
                           NONE => #appMinPnInPhase c := SOME (#packetNumber opkt)
                         | SOME m => if IntInf.< (#packetNumber opkt, m) then #appMinPnInPhase c := SOME (#packetNumber opkt) else ());
                        SOME opkt)
                   | NONE => (recordAeadFail c; NONE))
                else
                  (* Differing key phase: first try retained previous-phase key (reordered or in-flight peer packet) *)
                  let
                    val prevHit =
                      case !(#appPrevRecvCipher c) of
                        SOME prc => QuicPacket.openProtectedPacket {
                          cipher = prc, bytes = pktBytes, shortDcidLen = scidLen, largestPn = !(#largestRecvPn lvl)
                        }
                      | NONE => NONE
                  in
                    case prevHit of
                      SOME opkt => SOME opkt
                    | NONE =>
                        (* Peer-initiated key update: try next key phase *)
                        (case (!(#appReadSecret c), !(#appWriteSecret c), !(#appSuite c), !(#sendCipher lvl)) of
                           (SOME rs, SOME ws, SOME suite, SOME wc) =>
                             let
                               val nextRs = QuicCrypto.nextPacketSecret {version = #version c, suite = suite, secret = rs}
                               val nextRc = QuicCrypto.rotatePacketCipher {version = #version c, suite = suite, secret = nextRs, keepHpFrom = rc}
                             in
                               case QuicPacket.openProtectedPacket {
                                 cipher = nextRc, bytes = pktBytes, shortDcidLen = scidLen, largestPn = !(#largestRecvPn lvl)
                               } of
                                 SOME opkt =>
                                   (* RFC 9001 s6.2: key update before handshake confirmed is KEY_UPDATE_ERROR *)
                                   if not (!(#handshakeConfirmed c)) then
                                     (queueClose (c, false, QuicTypes.keyUpdateError, NONE, "peer initiated key update before handshake confirmation");
                                      NONE)
                                   else
                                     let
                                       val pnOk =
                                         case !(#appMinPnInPhase c) of
                                           NONE => true
                                         | SOME m => IntInf.> (#packetNumber opkt, m)
                                     in
                                       if not pnOk then
                                         (queueClose (c, false, QuicTypes.keyUpdateError, NONE, "key update triggered by old packet number");
                                          NONE)
                                       else
                                         let
                                           val nextWs = QuicCrypto.nextPacketSecret {version = #version c, suite = suite, secret = ws}
                                           val nextWc = QuicCrypto.rotatePacketCipher {version = #version c, suite = suite, secret = nextWs, keepHpFrom = wc}
                                         in
                                           #appPrevRecvCipher c := SOME rc;
                                           scheduleOldKeyDiscard (c, now);
                                           #appReadSecret c := SOME nextRs;
                                           #appWriteSecret c := SOME nextWs;
                                           #recvCipher lvl := SOME nextRc;
                                           #sendCipher lvl := SOME nextWc;
                                           #appKeyPhase c := #keyPhase opkt;
                                           #appKeyUpdatePending c := false;
                                           #appMinPnInPhase c := SOME (#packetNumber opkt);
                                           #appSealedInPhase c := i0;
                                           SOME opkt
                                         end
                                     end
                               | NONE => (recordAeadFail c; NONE)
                             end
                         | _ => (recordAeadFail c; NONE))
                  end
    end

  fun feedDatagram (c : conn, datagram : Word8Vector.vector, now : Time.time) : unit =
    if !(#closed c) then ()
    else
      let
        val dgramLen = Word8Vector.length datagram
        val scidLen = Word8Vector.length (#localCid c)
        val pkts = QuicPacket.splitCoalescedDatagram {datagram = datagram, shortDcidLen = scidLen}
        val anyAuthed = ref false
        val anyValidInitOrOther = ref false
        val () =
          List.app (fn pktBytes =>
            if !(#closed c) then ()
            else
              case QuicPacket.peekHeader {bytes = pktBytes, shortDcidLen = scidLen} of
                NONE => ()
              | SOME hdr =>
                  case #pktType hdr of
                    QuicPacket.Retry =>
                      if #isClient c andalso not (!(#retryReceived c)) andalso not (isSome (!(#largestRecvPn (#initLvl c))))
                         andalso #version hdr = SOME (#version c)
                         andalso #dcid hdr = #localCid c
                      then
                        (case QuicPacket.verifyRetry {bytes = pktBytes, origDcid = #origDcid c} of
                           NONE => ()
                         | SOME {scid, token, ...} =>
                             if scid = #origDcid c then ()
                             else
                               (#retryReceived c := true;
                                #retryScid c := SOME scid;
                                #remoteCid c := scid;
                                #retryToken c := token;
                                installInitialKeys (c, scid);
                                (* Re-send Initial CRYPTO from offset 0 with Retry token! *)
                                #cryptoOutOff (#initLvl c) := 0;
                                #cryptoRetransmitHead (#initLvl c) := NONE;
                                #cryptoRetransmit (#initLvl c) := Queue.empty;
                                anyAuthed := true))
                      else ()
                  | QuicPacket.VersionNegotiation => ()
                  | QuicPacket.ZeroRtt => ()
                  | pt =>
                      let
                        val verOk =
                          case #version hdr of
                            NONE => true
                          | SOME v => v = #version c
                        val dcidOk =
                          if #isClient c then #dcid hdr = #localCid c
                          else
                            case pt of
                              QuicPacket.Initial => #dcid hdr = #origDcid c orelse #dcid hdr = #localCid c
                            | _ => #dcid hdr = #localCid c
                        (* RFC 9000 s14.1: server MUST discard Initial packets in UDP datagrams < 1200 bytes *)
                        val initSizeOk =
                          if not (#isClient c) andalso pt = QuicPacket.Initial then dgramLen >= 1200
                          else true
                        val sp =
                          case pt of
                            QuicPacket.Initial => QuicFrame.InitialSpace
                          | QuicPacket.Handshake => QuicFrame.HandshakeSpace
                          | _ => QuicFrame.AppSpace
                        val lvl = levelOf (c, sp)
                      in
                        if not verOk orelse not dcidOk orelse not initSizeOk orelse !(#discarded lvl) then ()
                        else
                          (anyValidInitOrOther := true;
                           case tryOpenPacket (c, pktBytes, sp, now) of
                             NONE => ()
                           | SOME opkt =>
                               let
                                 val () = anyAuthed := true
                                 (* Server validates peer address on first valid Handshake packet *)
                                 val () =
                                   if not (#isClient c) andalso sp = QuicFrame.HandshakeSpace then
                                     #addrValidated c := true
                                   else ()
                                 (* Client adopts server's SCID on first valid Initial packet *)
                                 val () =
                                   if #isClient c andalso sp = QuicFrame.InitialSpace andalso not (isSome (!(#largestRecvPn lvl))) then
                                     (case #scid opkt of
                                        SOME s => (#remoteCid c := s; #peerInitialScid c := SOME s)
                                      | NONE => ())
                                   else ()
                                 val isNew = recordRecvPn (lvl, #packetNumber opkt, now)
                                 val () = if isNew then #recvAuthCount c := !(#recvAuthCount c) + 1 else ()
                               in
                                 if not isNew then ()
                                 else
                                   (let
                                      val frames = QuicFrame.decodeAllFrames (sp, #payload opkt)
                                      val ackEliciting = List.exists QuicFrame.isAckEliciting frames
                                      val () = if ackEliciting then #ackNeeded lvl := true else ()
                                      val () = List.app (fn f => handleFrame (c, sp, f, now)) frames
                                      (* Client discards Initial keys once it receives a Handshake packet and has Handshake write keys *)
                                      val () =
                                        if #isClient c andalso sp = QuicFrame.HandshakeSpace
                                           andalso isSome (!(#sendCipher (#hsLvl c)))
                                           andalso not (!(#discarded (#initLvl c))) then
                                          (#discarded (#initLvl c) := true;
                                           QuicRecovery.discardSpace (#recovery c, QuicFrame.InitialSpace))
                                        else ()
                                      (* Server discards Initial keys upon receiving valid Handshake packet *)
                                      val () =
                                        if not (#isClient c) andalso sp = QuicFrame.HandshakeSpace
                                           andalso not (!(#discarded (#initLvl c))) then
                                          (#discarded (#initLvl c) := true;
                                           QuicRecovery.discardSpace (#recovery c, QuicFrame.InitialSpace))
                                        else ()
                                    in () end
                                    handle QuicTypes.QuicError {code, frameType, message} =>
                                      queueClose (c, false, code, frameType, message))
                               end)
                      end) pkts
        val () =
          if !anyAuthed then
            #lastActivity c := SOME now
          else if not (!(#closed c)) andalso isStatelessReset (c, datagram) then
            (* RFC 9000 s10.3: silent close on verified Stateless Reset, never sending a packet back *)
            (#closed c := true;
             #closeSent c := true;
             #pendingClose c := NONE;
             pushEvent (c, Closed {isApp = false, errorCode = QuicTypes.noError, reason = "stateless reset"}))
          else ()
        val () =
          if not (!(#addrValidated c)) andalso (!anyAuthed orelse (!anyValidInitOrOther andalso dgramLen >= 1200)) then
            #bytesRecvUnval c := IntInf.+ (!(#bytesRecvUnval c), IntInf.fromInt dgramLen)
          else ()
      in () end

  (* ---- Outgoing Packet Assembly & Coalescing ---- *)

  fun popCryptoFrame (lvl : level_state, maxBytes : int) : QuicFrame.frame option =
    case popHeadQueue (#cryptoRetransmitHead lvl, #cryptoRetransmit lvl) of
      SOME ((off, data), pushBack) =>
        if Word8Vector.length data <= maxBytes then
          SOME (QuicFrame.Crypto {offset = IntInf.fromInt off, data = data})
        else
          let
            val head = Word8VectorSlice.vector (Word8VectorSlice.slice (data, 0, SOME maxBytes))
            val tail = Word8VectorSlice.vector (Word8VectorSlice.slice (data, maxBytes, NONE))
          in
            pushBack (off + maxBytes, tail);
            SOME (QuicFrame.Crypto {offset = IntInf.fromInt off, data = head})
          end
    | NONE =>
        let
          val total = ByteBuf.length (#cryptoOut lvl)
          val sent = !(#cryptoOutOff lvl)
        in
          if sent >= total then NONE
          else
            let
              val take = Int.min (maxBytes, total - sent)
              val v = ByteBuf.toVector (#cryptoOut lvl)
              val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, sent, SOME take))
              val () = #cryptoOutOff lvl := sent + take
            in SOME (QuicFrame.Crypto {offset = IntInf.fromInt sent, data = chunk}) end
        end

  fun popStreamFrame (c : conn, maxBytes : int) : QuicFrame.frame option =
    let
      (* First pass: retransmissions (already accounted in flow control) *)
      fun findRetx [] = NONE
        | findRetx (s :: ss) =
            case popHeadQueue (#sendRetransmitHead s, #sendRetransmit s) of
              NONE => findRetx ss
            | SOME ((off, fin, data), pushBack) =>
                if Word8Vector.length data <= maxBytes then
                  SOME (QuicFrame.Stream {streamId = #id s, offset = off, fin = fin, data = data})
                else
                  let
                    val head = Word8VectorSlice.vector (Word8VectorSlice.slice (data, 0, SOME maxBytes))
                    val tail = Word8VectorSlice.vector (Word8VectorSlice.slice (data, maxBytes, NONE))
                  in
                    pushBack (IntInf.+ (off, IntInf.fromInt maxBytes), fin, tail);
                    SOME (QuicFrame.Stream {streamId = #id s, offset = off, fin = false, data = head})
                  end
      (* Second pass: fresh buffered stream data obeying stream & connection flow control *)
      fun findFresh [] = NONE
        | findFresh (s :: ss) =
            if isSome (!(#sendReset s)) then findFresh ss
            else
              let
                val bufLen = ByteBuf.length (#sendBuf s)
                val startOff = !(#sendStartOff s)
                val nextOff = !(#sendNextOff s)
                val relPos = IntInf.toInt (IntInf.- (nextOff, startOff))
                val avail = bufLen - relPos
                val streamAllow = IntInf.- (!(#sendMaxData s), nextOff)
                val connAllow = IntInf.- (!(#peerMaxData c), !(#connSendData c))
                val allow = IntInf.min (streamAllow, connAllow)
              in
                if avail > 0 andalso IntInf.> (allow, i0) then
                  let
                    val take = Int.min (maxBytes, Int.min (avail, if IntInf.> (allow, IntInf.fromInt maxBytes) then maxBytes else IntInf.toInt allow))
                    val v = ByteBuf.toVector (#sendBuf s)
                    val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, relPos, SOME take))
                    val newNext = IntInf.+ (nextOff, IntInf.fromInt take)
                    val finNow = !(#sendFin s) andalso not (!(#sendFinSent s)) andalso relPos + take = bufLen
                    val () = #sendNextOff s := newNext
                    val () = #connSendData c := IntInf.+ (!(#connSendData c), IntInf.fromInt take)
                    val () = if finNow then #sendFinSent s := true else ()
                    (* Compact sendBuf once fully drained *)
                    val () =
                      if relPos + take = bufLen then
                        (ByteBuf.clear (#sendBuf s); #sendStartOff s := newNext)
                      else ()
                  in SOME (QuicFrame.Stream {streamId = #id s, offset = nextOff, fin = finNow, data = chunk}) end
                else if avail = 0 andalso !(#sendFin s) andalso not (!(#sendFinSent s)) then
                  (#sendFinSent s := true;
                   SOME (QuicFrame.Stream {streamId = #id s, offset = nextOff, fin = true, data = Word8Vector.fromList []}))
                else findFresh ss
              end
    in
      case findRetx (!(#streams c)) of
        SOME f => SOME f
      | NONE => findFresh (!(#streams c))
    end

  fun initiateKeyUpdate (c : conn) : unit =
    if not (!(#handshakeConfirmed c)) then ()
    else
      case (!(#appWriteSecret c), !(#appReadSecret c), !(#appSuite c),
            !(#sendCipher (#appLvl c)), !(#recvCipher (#appLvl c))) of
        (SOME ws, SOME rs, SOME suite, SOME wc, SOME rc) =>
          let
            val nextWs = QuicCrypto.nextPacketSecret {version = #version c, suite = suite, secret = ws}
            val nextRs = QuicCrypto.nextPacketSecret {version = #version c, suite = suite, secret = rs}
            val nextWc = QuicCrypto.rotatePacketCipher {version = #version c, suite = suite, secret = nextWs, keepHpFrom = wc}
            val nextRc = QuicCrypto.rotatePacketCipher {version = #version c, suite = suite, secret = nextRs, keepHpFrom = rc}
          in
            #appPrevRecvCipher c := SOME rc;
            #appPrevDiscardAt c := NONE;
            #appWriteSecret c := SOME nextWs;
            #appReadSecret c := SOME nextRs;
            #sendCipher (#appLvl c) := SOME nextWc;
            #recvCipher (#appLvl c) := SOME nextRc;
            #appKeyPhase c := not (!(#appKeyPhase c));
            #appKeyUpdatePending c := true;
            #appMinPnInPhase c := NONE;
            #appSealedInPhase c := i0
          end
      | _ => ()

  fun buildSpacePacket (c : conn, sp : QuicFrame.pn_space, now : Time.time, maxBudget : int, forceProbe : bool)
      : (Word8Vector.vector * QuicRecovery.sent_packet) option =
    let
      val lvl = levelOf (c, sp)
      (* RFC 9001 s6.6: check AEAD confidentiality limit before sealing 1-RTT packet *)
      val () =
        if sp = QuicFrame.AppSpace then
          let val confLim = aeadConfidentialityLimit (!(#appSuite c))
          in
            if IntInf.>= (!(#appSealedInPhase c), confLim) then
              if !(#handshakeConfirmed c) andalso not (!(#appKeyUpdatePending c)) then
                initiateKeyUpdate c
              else
                queueClose (c, false, QuicTypes.aeadLimitReached, NONE, "AEAD confidentiality limit reached")
            else ()
          end
        else ()
      val hdrOverhead =
        case sp of
          QuicFrame.AppSpace => 1 + Word8Vector.length (!(#remoteCid c)) + 4 + 16 + 4
        | QuicFrame.InitialSpace =>
            1 + 4 + 1 + Word8Vector.length (!(#remoteCid c)) + 1 + Word8Vector.length (#localCid c)
            + QuicTypes.varIntSize (IntInf.fromInt (Word8Vector.length (!(#retryToken c))))
            + Word8Vector.length (!(#retryToken c)) + 2 + 4 + 16 + 4
        | QuicFrame.HandshakeSpace =>
            1 + 4 + 1 + Word8Vector.length (!(#remoteCid c)) + 1 + Word8Vector.length (#localCid c)
            + 2 + 4 + 16 + 4
      val initRem = maxBudget - hdrOverhead
    in
      if !(#discarded lvl) orelse initRem <= 0 then NONE
      else
        case !(#sendCipher lvl) of
          NONE => NONE
        | SOME sc =>
            let
              val framesRev = ref ([] : QuicFrame.frame list)
              val rem = ref initRem
              (* 1. Pending CONNECTION_CLOSE *)
              val () =
                case !(#pendingClose c) of
                  SOME (cc as QuicFrame.ConnectionClose {isApp, ...}) =>
                    if not (!(#closeSent c)) andalso (not isApp orelse sp = QuicFrame.AppSpace) then
                      let val ccLen = Word8Vector.length (QuicFrame.encodeFrame cc)
                      in
                        if ccLen <= !rem orelse !(#addrValidated c) then
                          (framesRev := cc :: !framesRev; rem := Int.max (0, !rem - ccLen); #closeSent c := true)
                        else ()
                      end
                    else ()
                | _ => ()
              (* 2. Pending ACK *)
              val () =
                if !(#ackNeeded lvl) andalso !rem >= 8 then
                  (case buildAckFrame (c, lvl, now) of
                     SOME ackF =>
                       let val ackLen = Word8Vector.length (QuicFrame.encodeFrame ackF)
                       in
                         if ackLen <= !rem then
                           (framesRev := ackF :: !framesRev; rem := !rem - ackLen; #ackNeeded lvl := false)
                         else ()
                       end
                   | NONE => ())
                else ()
              (* 3. Pending CRYPTO *)
              val () =
                if not (!(#closed c)) andalso !rem >= 16 then
                  (case popCryptoFrame (lvl, Int.min (maxChunkPayload, !rem - 12)) of
                     SOME (cf as QuicFrame.Crypto {data, ...}) =>
                       (framesRev := cf :: !framesRev;
                        rem := Int.max (0, !rem - (Word8Vector.length data + 12)))
                   | SOME cf => (framesRev := cf :: !framesRev; rem := Int.max (0, !rem - 12))
                   | NONE => ())
                else ()
              (* 4. Application-space control frames, streams, and datagrams *)
              val () =
                if sp = QuicFrame.AppSpace andalso not (!(#closed c)) then
                  let
                    (* Control frames *)
                    fun drainCtrl () =
                      if !rem <= 32 then ()
                      else
                        case Queue.dequeue (!(#pendingAppCtrl c)) of
                          NONE => ()
                        | SOME (f, rest) =>
                            let val fLen = Word8Vector.length (QuicFrame.encodeFrame f)
                            in
                              if fLen <= !rem then
                                (#pendingAppCtrl c := rest; framesRev := f :: !framesRev; rem := !rem - fLen; drainCtrl ())
                              else ()
                            end
                    val () = drainCtrl ()
                    (* Stream frames *)
                    fun drainStreams () =
                      if !rem < 36 then ()
                      else
                        case popStreamFrame (c, Int.min (maxChunkPayload, !rem - 24)) of
                          NONE => ()
                        | SOME (sf as QuicFrame.Stream {data, ...}) =>
                            (framesRev := sf :: !framesRev;
                             rem := Int.max (0, !rem - (Word8Vector.length data + 24));
                             drainStreams ())
                        | SOME sf => (framesRev := sf :: !framesRev; rem := Int.max (0, !rem - 24))
                    val () = drainStreams ()
                    (* RFC 9221 Datagrams *)
                    val () =
                      case Queue.dequeue (!(#pendingDatagrams c)) of
                        NONE => ()
                      | SOME (d, rest) =>
                          let val dLen = Word8Vector.length d + 4
                          in
                            if dLen <= !rem then
                              (#pendingDatagrams c := rest; framesRev := QuicFrame.Datagram d :: !framesRev; rem := !rem - dLen)
                            else ()
                          end
                  in () end
                else ()
              (* 5. PTO probe fallback: emit PING if nothing else was queued *)
              val () =
                if forceProbe andalso null (!framesRev) andalso !rem >= 1 then
                  framesRev := [QuicFrame.Ping]
                else ()
              val frames = List.rev (!framesRev)
            in
              if null frames then NONE
              else
                let
                  val pn = !(#nextSendPn lvl)
                in
                  if IntInf.>= (pn, QuicTypes.maxVarInt) then
                    (queueClose (c, false, QuicTypes.internalError, NONE, "packet number space exhausted"); NONE)
                  else
                    let
                      val () = #nextSendPn lvl := IntInf.+ (pn, i1)
                      val () =
                        if sp = QuicFrame.AppSpace then
                          #appSealedInPhase c := IntInf.+ (!(#appSealedInPhase c), i1)
                        else ()
                      val payload = QuicFrame.encodeFrames frames
                      val pktType =
                        case sp of
                          QuicFrame.InitialSpace => QuicPacket.Initial
                        | QuicFrame.HandshakeSpace => QuicPacket.Handshake
                        | QuicFrame.AppSpace => QuicPacket.Short
                      val minSize =
                        if #isClient c andalso sp = QuicFrame.InitialSpace then SOME 1200 else NONE
                      val wire = QuicPacket.sealProtectedPacket {
                        cipher = sc,
                        pktType = pktType,
                        version = #version c,
                        dcid = !(#remoteCid c),
                        scid = #localCid c,
                        token = !(#retryToken c),
                        packetNumber = pn,
                        largestAcked = QuicRecovery.largestAcked (#recovery c, sp),
                        keyPhase = !(#appKeyPhase c),
                        spinBit = false,
                        payload = payload,
                        minTotalSize = minSize
                      }
                      val ackEl = List.exists QuicFrame.isAckEliciting frames
                      val () = if ackEl then #lastActivity c := SOME now else ()
                      val inFl = ackEl orelse List.exists (fn QuicFrame.Padding _ => true | _ => false) frames
                      val sentRec : QuicRecovery.sent_packet = {
                        pn = pn, space = sp, timeSent = now,
                        bytes = Word8Vector.length wire,
                        ackEliciting = ackEl, inFlight = inFl, frames = frames
                      }
                    in SOME (wire, sentRec) end
                end
            end
    end

  fun pollDatagrams (c : conn, now : Time.time) : Word8Vector.vector list =
    let
      val outRev = ref ([] : Word8Vector.vector list)
      val maxBurst = 32
      val i3 = IntInf.fromInt 3
      val i1200 = IntInf.fromInt 1200
      fun antiAmpBudget () : int =
        if !(#addrValidated c) then 1200
        else
          let
            val cap = IntInf.- (IntInf.* (i3, !(#bytesRecvUnval c)), !(#bytesSentUnval c))
          in
            if IntInf.<= (cap, i0) then 0
            else if IntInf.>= (cap, i1200) then 1200
            else IntInf.toInt cap
          end

      fun sendLoop count =
        if count >= maxBurst then ()
        else
          let
            val ampLeft = antiAmpBudget ()
          in
            if ampLeft < 80 then ()
            else
              let
                val isProbe = !(#ptoProbesLeft c) > 0
                val cwndOk = isProbe orelse QuicRecovery.canSend (#recovery c, 1200)
              in
                if not cwndOk then ()
                else
                  let
                    val probeSp = if isProbe then !(#ptoProbeSpace c) else NONE
                    (* Try coalescing Initial + Handshake + App packets into one <= 1200 byte datagram *)
                    val partsRev = ref ([] : Word8Vector.vector list)
                    val used = ref 0
                    fun trySpace sp =
                      let
                        val remDgram = Int.min (1200, ampLeft) - !used
                        val force = (probeSp = SOME sp)
                      in
                        if remDgram < 80 then ()
                        else
                          case buildSpacePacket (c, sp, now, remDgram, force) of
                            NONE => ()
                          | SOME (w, srec) =>
                              (partsRev := w :: !partsRev;
                               used := !used + Word8Vector.length w;
                               QuicRecovery.onPacketSent (#recovery c, srec);
                               if force then
                                 (#ptoProbesLeft c := Int.max (0, !(#ptoProbesLeft c) - 1);
                                  if !(#ptoProbesLeft c) = 0 then #ptoProbeSpace c := NONE else ())
                               else ())
                      end
                    val () = trySpace QuicFrame.InitialSpace
                    val () = trySpace QuicFrame.HandshakeSpace
                    val () = if !(#established c) orelse isSome (!(#sendCipher (#appLvl c))) then trySpace QuicFrame.AppSpace else ()
                  in
                    case List.rev (!partsRev) of
                      [] => ()
                    | parts =>
                        let
                          val dgram = Word8Vector.concat parts
                          val () =
                            if not (!(#addrValidated c)) then
                              #bytesSentUnval c := IntInf.+ (!(#bytesSentUnval c), IntInf.fromInt (Word8Vector.length dgram))
                            else ()
                          val () = outRev := dgram :: !outRev
                        in sendLoop (count + 1) end
                  end
              end
          end
      val () = sendLoop 0
    in List.rev (!outRev) end

  (* ---- Timers ---- *)

  fun peerCompletedAddrValidation (c : conn) : bool =
    (not (#isClient c))
    orelse !(#handshakeConfirmed c)
    orelse (!(#discarded (#initLvl c)) andalso !(#discarded (#hsLvl c)))

  fun effectiveIdleTimeoutMs (c : conn) : IntInf.int =
    let
      val l = #maxIdleTimeoutMs (#localParams c)
      val p = case !(#peerParams c) of SOME pp => #maxIdleTimeoutMs pp | NONE => i0
    in
      if l = i0 then p
      else if p = i0 then l
      else IntInf.min (l, p)
    end

  fun nextTimeout (c : conn) : Time.time option =
    if !(#closed c) then NONE
    else
      let
        val lossT = QuicRecovery.lossDetectionTimer (#recovery c, {
          peerCompletedAddrValidation = peerCompletedAddrValidation c
        })
        val idleMs = effectiveIdleTimeoutMs c
        val idleT =
          case (!(#lastActivity c), IntInf.> (idleMs, i0)) of
            (SOME t, true) =>
              let
                val pto3 = Time.fromMicroseconds (IntInf.* (IntInf.fromInt 3, Time.toMicroseconds (QuicRecovery.ptoDuration (#recovery c, true))))
                val dur = let val d = Time.fromMilliseconds idleMs in if Time.> (d, pto3) then d else pto3 end
              in SOME (Time.+ (t, dur)) end
          | _ => NONE
      in
        case (lossT, idleT) of
          (NONE, x) => x
        | (x, NONE) => x
        | (SOME a, SOME b) => SOME (if Time.< (a, b) then a else b)
      end

  fun onTimeout (c : conn, now : Time.time) : unit =
    if !(#closed c) then ()
    else
      let
        val () = expireOldKeys (c, now)
        (* Check idle timeout *)
        val idleMs = effectiveIdleTimeoutMs c
        val idleExpired =
          case (!(#lastActivity c), IntInf.> (idleMs, i0)) of
            (SOME t, true) =>
              let
                val pto3 = Time.fromMicroseconds (IntInf.* (IntInf.fromInt 3, Time.toMicroseconds (QuicRecovery.ptoDuration (#recovery c, true))))
                val dur = let val d = Time.fromMilliseconds idleMs in if Time.> (d, pto3) then d else pto3 end
              in Time.>= (now, Time.+ (t, dur)) end
          | _ => false
      in
        if idleExpired then
          (#closed c := true;
           pushEvent (c, Closed {isApp = false, errorCode = QuicTypes.noError, reason = "idle timeout"}))
        else
          case QuicRecovery.onLossDetectionTimeout (#recovery c, {
            now = now, peerCompletedAddrValidation = peerCompletedAddrValidation c
          }) of
            QuicRecovery.LossDetected lost => List.app (fn lp => requeueLostPacket (c, lp)) lost
          | QuicRecovery.Pto sp =>
              let
                (* Requeue in-flight CRYPTO/STREAM frames from sp as probe data + trigger 1..2 probes *)
                val frames = QuicRecovery.inFlightFrames (#recovery c, sp)
                val lvl = levelOf (c, sp)
                val () = List.app (fn f =>
                  case f of
                    QuicFrame.Crypto {offset, data} =>
                      #cryptoRetransmit lvl := Queue.enqueue (!(#cryptoRetransmit lvl), (IntInf.toInt offset, data))
                  | QuicFrame.Stream {streamId, offset, fin, data} =>
                      (case findStream (c, streamId) of
                         SOME s => #sendRetransmit s := Queue.enqueue (!(#sendRetransmit s), (offset, fin, data))
                       | NONE => ())
                  | _ => ()) frames
              in
                #ptoProbeSpace c := SOME sp;
                #ptoProbesLeft c := 1
              end
          | QuicRecovery.NoAction => ()
      end

  (* ---- Stream, Datagram, Path, Key Update, and Lifecycle APIs ---- *)

  fun openBidiStream (c : conn) : QuicTypes.stream_id =
    let
      val seq = !(#nextBidiSeq c)
      val lim = !(#peerMaxBidiStreams c)
      val () =
        if !(#established c) andalso IntInf.>= (seq, lim) then
          raise QuicTypes.QuicError {code = QuicTypes.streamLimitError, frameType = NONE, message = "peer bidirectional stream limit reached"}
        else ()
      val () = #nextBidiSeq c := IntInf.+ (seq, i1)
      val sid = QuicTypes.makeStreamId {client = #isClient c, bidi = true, seq = seq}
      val _ = getOrCreateStream (c, sid)
    in sid end

  fun openUniStream (c : conn) : QuicTypes.stream_id =
    let
      val seq = !(#nextUniSeq c)
      val lim = !(#peerMaxUniStreams c)
      val () =
        if !(#established c) andalso IntInf.>= (seq, lim) then
          raise QuicTypes.QuicError {code = QuicTypes.streamLimitError, frameType = NONE, message = "peer unidirectional stream limit reached"}
        else ()
      val () = #nextUniSeq c := IntInf.+ (seq, i1)
      val sid = QuicTypes.makeStreamId {client = #isClient c, bidi = false, seq = seq}
      val _ = getOrCreateStream (c, sid)
    in sid end

  fun writeStream (c : conn, sid : QuicTypes.stream_id, data : Word8Vector.vector, fin : bool) : unit =
    let
      val s = getOrCreateStream (c, sid)
    in
      if !(#sendFin s) then ()
      else
        (if Word8Vector.length data > 0 then ByteBuf.pushBytes (#sendBuf s, data) else ();
         if fin then #sendFin s := true else ())
    end

  fun readStream (c : conn, sid : QuicTypes.stream_id, maxBytes : int) : Word8Vector.vector * bool =
    case findStream (c, sid) of
      NONE => (Word8Vector.fromList [], false)
    | SOME s =>
        let
          val total = ByteBuf.length (#recvReady s)
          val pos = !(#recvReadyPos s)
          val avail = total - pos
          val take = Int.min (Int.max (0, maxBytes), avail)
          val out =
            if take = 0 then Word8Vector.fromList []
            else
              let
                val v = ByteBuf.toVector (#recvReady s)
                val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, pos, SOME take))
                val newPos = pos + take
                val () =
                  if newPos = total then (ByteBuf.clear (#recvReady s); #recvReadyPos s := 0)
                  else #recvReadyPos s := newPos
                val () = #connConsumedData c := IntInf.+ (!(#connConsumedData c), IntInf.fromInt take)
              in chunk end
          (* Flow-control auto-window replenishment based on consumed bytes *)
          val consumed = IntInf.- (!(#recvContigOff s), IntInf.fromInt (ByteBuf.length (#recvReady s) - !(#recvReadyPos s)))
          val halfWin = IntInf.div (#recvWindow s, IntInf.fromInt 2)
          val () =
            if IntInf.> (IntInf.+ (consumed, halfWin), !(#recvMaxData s)) then
              let val newMax = IntInf.+ (consumed, #recvWindow s)
              in
                #recvMaxData s := newMax;
                #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), QuicFrame.MaxStreamData {streamId = sid, maxData = newMax})
              end
            else ()
          val connWin = #initialMaxData (#localParams c)
          val () =
            if IntInf.> (IntInf.+ (!(#connConsumedData c), IntInf.div (connWin, IntInf.fromInt 2)), !(#localMaxData c)) then
              let val newMax = IntInf.+ (!(#connConsumedData c), connWin)
              in
                #localMaxData c := newMax;
                #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), QuicFrame.MaxData newMax)
              end
            else ()
          val fin =
            case !(#recvFinalSize s) of
              SOME fs => !(#recvContigOff s) = fs andalso (ByteBuf.length (#recvReady s) - !(#recvReadyPos s)) = 0
            | NONE => isSome (!(#recvReset s))
        in (out, fin) end

  fun resetStream (c : conn, sid : QuicTypes.stream_id, appErrorCode : IntInf.int) : unit =
    let
      val s = getOrCreateStream (c, sid)
      val () = #sendReset s := SOME appErrorCode
      val () = #sendRetransmitHead s := NONE
      val () = #sendRetransmit s := Queue.empty
      val () = #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c),
        QuicFrame.ResetStream {streamId = sid, appErrorCode = appErrorCode, finalSize = !(#sendNextOff s)})
    in () end

  fun stopSending (c : conn, sid : QuicTypes.stream_id, appErrorCode : IntInf.int) : unit =
    #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c),
      QuicFrame.StopSending {streamId = sid, appErrorCode = appErrorCode})

  fun sendDatagram (c : conn, data : Word8Vector.vector) : unit =
    #pendingDatagrams c := Queue.enqueue (!(#pendingDatagrams c), data)

  fun recvDatagram (c : conn) : Word8Vector.vector option =
    case Queue.dequeue (!(#recvDatagrams c)) of
      NONE => NONE
    | SOME (d, rest) =>
        (#recvDatagrams c := rest;
         #recvDatagramCount c := Int.max (0, !(#recvDatagramCount c) - 1);
         SOME d)

  fun sendPathChallenge (c : conn, data8 : Word8Vector.vector) : unit =
    if Word8Vector.length data8 <> 8 then
      raise QuicTypes.QuicError {code = QuicTypes.internalError, frameType = NONE, message = "PATH_CHALLENGE must be 8 bytes"}
    else
      #pendingAppCtrl c := Queue.enqueue (!(#pendingAppCtrl c), QuicFrame.PathChallenge data8)

  fun pollEvents (c : conn) : event list =
    let val evs = List.rev (!(#events c))
    in #events c := []; evs end

  fun close (c : conn, {isApp, errorCode, reason}) : unit =
    queueClose (c, isApp, errorCode, NONE, reason)

  fun isClosed (c : conn) = !(#closed c)
  fun isEstablished (c : conn) = !(#established c)
  fun connectionInfo (c : conn) = TlsQuic.connectionInfo (#tls c)
  fun peerTransportParams (c : conn) = !(#peerParams c)
  fun bytesSentUnvalidated (c : conn) =
    let val v = !(#bytesSentUnval c)
    in if IntInf.> (v, IntInf.fromInt 1073741823) then 1073741823 else IntInf.toInt v end
  fun authenticatedPackets (c : conn) = !(#recvAuthCount c)
  fun popPathResponses (c : conn) =
    let val rs = Queue.toList (!(#recvPathResponses c))
    in #recvPathResponses c := Queue.empty; rs end
end
