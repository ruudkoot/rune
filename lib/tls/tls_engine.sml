(* TlsEngine: Unified pure sans-I/O TLS 1.3 + TLS 1.2 protocol engine over
   TlsRecord, TlsHs13, and TlsHs12 (docs/plans/lib/tls.md, M5-M6).

   Implements: TLS_ENGINE *)
structure TlsEngine :> TLS_ENGINE =
struct
  datatype role =
      RoleClient of TlsConfig.client_view * string option
    | RoleServer of TlsConfig.server_view

  datatype proto =
      Proto13 of TlsHs13.state
    | Proto12 of TlsHs12.state

  type engine = {
    role : role,
    limits : TlsConfig.limits,
    proto : proto ref,
    deframer : TlsRecord.deframer,
    readCipher : TlsRecord.cipher_state ref,
    writeCipher : TlsRecord.cipher_state ref,
    isTls13Wire : bool ref,
    maxSendFrag : int ref,
    maxRecvFrag : int ref,
    hsHead : Word8Vector.vector ref,
    hsTailRev : Word8Vector.vector list ref,
    hsLen : int ref,
    handshakeStarted : bool ref,
    skipRejectedEarlyBytes : int ref,
    wireOut : Word8Vector.vector Queue.t ref,
    appHead : Word8Vector.vector option ref,
    appIn : Word8Vector.vector Queue.t ref,
    appInLen : int ref,
    earlyHead : Word8Vector.vector option ref,
    earlyIn : Word8Vector.vector Queue.t ref,
    earlyInLen : int ref,
    earlyReadActive : bool ref,
    earlyWriteActive : bool ref,
    emptyRecordStreak : int ref,
    ccsSeen : int ref,
    sentCloseNotify : bool ref,
    gotCloseNotify : bool ref,
    fatalErr : TlsError.error option ref
  }

  val dummyCcsRecord = Word8Vector.fromList [0w20, 0w3, 0w3, 0w0, 0w1, 0w1]

  fun hsBufferedLen (e : engine) : int = !(#hsLen e)

  fun hsAppend (e : engine, frag : Word8Vector.vector) =
    let val flen = Word8Vector.length frag
    in
      if flen = 0 then ()
      else
        (if Word8Vector.length (!(#hsHead e)) = 0 andalso null (!(#hsTailRev e)) then
           #hsHead e := frag
         else
           #hsTailRev e := frag :: !(#hsTailRev e);
         #hsLen e := !(#hsLen e) + flen)
    end

  fun hsFlatten (e : engine) : Word8Vector.vector =
    if null (!(#hsTailRev e)) then !(#hsHead e)
    else
      let
        val h = !(#hsHead e)
        val parts = if Word8Vector.length h = 0 then List.rev (!(#hsTailRev e)) else h :: List.rev (!(#hsTailRev e))
        val flat = Word8Vector.concat parts
      in
        #hsHead e := flat;
        #hsTailRev e := [];
        flat
      end

  fun queueWire (e : engine, v : Word8Vector.vector) =
    if Word8Vector.length v = 0 then ()
    else #wireOut e := Queue.enqueue (!(#wireOut e), v)

  fun isEstablished (e : engine) =
    case !(#proto e) of
      Proto13 s => TlsHs13.isEstablished s
    | Proto12 s => TlsHs12.isEstablished s

  fun sendRecordRaw (e : engine, ct : TlsWire.content_type, payload : Word8Vector.vector) =
    let
      val maxF = !(#maxSendFrag e)
      val n = Word8Vector.length payload
      val legVer = 0wx0303
      fun sendSlice off =
        let
          val take = Int.min (maxF, n - off)
          val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, off, SOME take))
          val recBytes = TlsRecord.sealRecord {
            state = !(#writeCipher e), contentType = ct, legacyVersion = legVer,
            plaintext = chunk, padLen = 0
          }
          val () = queueWire (e, recBytes)
        in if off + take < n then sendSlice (off + take) else () end
    in
      if n = 0 then
        queueWire (e, TlsRecord.sealRecord {state = !(#writeCipher e), contentType = ct, legacyVersion = legVer, plaintext = payload, padLen = 0})
      else sendSlice 0
    end

  fun queueFatalAlert (e : engine, alert : TlsError.alert_description) =
    (sendRecordRaw (e, TlsWire.CtAlert, TlsWire.encodeAlert (TlsError.Fatal, alert)) handle _ => ())

  fun failWith (e : engine, err as {kind, ...} : TlsError.error) =
    let
      val () =
        case !(#fatalErr e) of
          SOME _ => ()
        | NONE =>
            (#fatalErr e := SOME err;
             case kind of
               TlsError.LocalAlert a => queueFatalAlert (e, a)
             | TlsError.CertificateError res =>
                 let val a = case #errors res of x :: _ => TlsError.pkiErrorToAlert (#kind x) | [] => TlsError.BadCertificate
                 in queueFatalAlert (e, a) end
             | TlsError.LimitExceeded _ => queueFatalAlert (e, TlsError.DecodeError)
             | _ => ())
    in raise TlsError.Error err end

  fun applyHs13Actions (e : engine, acts : TlsHs13.action list) =
    List.app (fn a =>
      case a of
        TlsHs13.EmitHandshake (_, msg) => sendRecordRaw (e, TlsWire.CtHandshake, msg)
      | TlsHs13.EmitDummyCcs => queueWire (e, dummyCcsRecord)
      | TlsHs13.SetWriteSecret (lvl, suite, secret) =>
          let
            val {key, iv} = TlsKeySchedule.trafficKeyIv {suite = suite, secret = secret}
          in
            #writeCipher e := TlsRecord.tls13State {aead = TlsTypes.suiteAead suite, key = key, iv = iv};
            #isTls13Wire e := true;
            #earlyWriteActive e := (lvl = TlsHs13.EarlyData)
          end
      | TlsHs13.SetReadSecret (lvl, suite, secret) =>
          (* RFC 8446 section 5.1: handshake messages MUST NOT span a key change! *)
          if hsBufferedLen e > 0 then
            failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-KEYBOUND", message = "buffered handshake bytes span encryption key change"})
          else
            let
              val {key, iv} = TlsKeySchedule.trafficKeyIv {suite = suite, secret = secret}
            in
              #readCipher e := TlsRecord.tls13State {aead = TlsTypes.suiteAead suite, key = key, iv = iv};
              #isTls13Wire e := true;
              TlsRecord.setMaxCiphertextLen (#deframer e, TlsRecord.maxTls13CiphertextLen);
              #earlyReadActive e := (lvl = TlsHs13.EarlyData)
            end
      | TlsHs13.SetRecordSizeLimit lim =>
          (* RFC 8449 section 4: in TLS 1.3, record_size_limit includes the 1-byte inner ContentType *)
          #maxSendFrag e := Int.max (63, Int.min (lim - 1, #maxFragmentLen (#limits e)))
      | TlsHs13.SkipRejectedEarlyData maxSkip =>
          #skipRejectedEarlyBytes e := Int.max (0, maxSkip)
      | TlsHs13.HandshakeDone _ =>
          (#earlyReadActive e := false; #earlyWriteActive e := false; #skipRejectedEarlyBytes e := 0)
      | TlsHs13.EmitAlert al => queueFatalAlert (e, al)) acts

  fun maybeAutoKeyUpdate (e : engine) =
    if TlsRecord.needsKeyUpdate (!(#writeCipher e)) then
      case !(#proto e) of
        Proto13 s13 =>
          if TlsHs13.isEstablished s13 then
            applyHs13Actions (e, TlsHs13.requestKeyUpdate (s13, false))
          else ()
      | Proto12 _ => ()
    else ()

  fun sendAppRecords (e : engine, payload : Word8Vector.vector) =
    let
      val n = Word8Vector.length payload
      fun sendSlice off =
        let
          val () = maybeAutoKeyUpdate e
          val maxF = !(#maxSendFrag e)
          val take = Int.min (maxF, n - off)
          val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, off, SOME take))
          val recBytes = TlsRecord.sealRecord {
            state = !(#writeCipher e), contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303,
            plaintext = chunk, padLen = 0
          }
          val () = queueWire (e, recBytes)
        in if off + take < n then sendSlice (off + take) else () end
    in
      if n > 0 then sendSlice 0 else ()
    end

  fun applyHs12Actions (e : engine, acts : TlsHs12.action list) =
    List.app (fn a =>
      case a of
        TlsHs12.EmitHandshake msg => sendRecordRaw (e, TlsWire.CtHandshake, msg)
      | TlsHs12.EmitCcs => sendRecordRaw (e, TlsWire.CtChangeCipherSpec, Word8Vector.fromList [0w1])
      | TlsHs12.SetWriteCipher c => #writeCipher e := c
      | TlsHs12.SetReadCipher c =>
          if hsBufferedLen e > 0 then
            failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-12-KEYBOUND", message = "buffered handshake bytes span ChangeCipherSpec"})
          else #readCipher e := c
      | TlsHs12.SetRecordSizeLimit lim =>
          #maxSendFrag e := Int.max (64, Int.min (lim, #maxFragmentLen (#limits e)))
      | TlsHs12.HandshakeDone _ => ()) acts

  fun mkEngine (role : role, lim : TlsConfig.limits, p : proto, initRecLim : int option, started : bool) : engine =
    let
      val maxSend = Int.min (#maxFragmentLen lim, TlsRecord.maxPlaintextLen)
      val maxRecv = Int.min (#maxFragmentLen lim, Option.getOpt (initRecLim, TlsRecord.maxPlaintextLen))
    in {
      role = role,
      limits = lim,
      proto = ref p,
      deframer = TlsRecord.newDeframer {maxCiphertextLen = 16384 + 1024},
      readCipher = ref (TlsRecord.plaintextState ()),
      writeCipher = ref (TlsRecord.plaintextState ()),
      isTls13Wire = ref false,
      maxSendFrag = ref maxSend,
      maxRecvFrag = ref maxRecv,
      hsHead = ref (Word8Vector.fromList []),
      hsTailRev = ref [],
      hsLen = ref 0,
      handshakeStarted = ref started,
      skipRejectedEarlyBytes = ref 0,
      wireOut = ref Queue.empty,
      appHead = ref NONE,
      appIn = ref Queue.empty,
      appInLen = ref 0,
      earlyHead = ref NONE,
      earlyIn = ref Queue.empty,
      earlyInLen = ref 0,
      earlyReadActive = ref false,
      earlyWriteActive = ref false,
      emptyRecordStreak = ref 0,
      ccsSeen = ref 0,
      sentCloseNotify = ref false,
      gotCloseNotify = ref false,
      fatalErr = ref NONE
    } end

  fun newClient (cfg0 : TlsConfig.client_config, {host}) : engine =
    let
      val (hs, acts) = TlsHs13.startClient (cfg0, host, TlsHs13.TlsMode)
      val cfg = TlsConfig.inspectClient cfg0
      val e = mkEngine (RoleClient (cfg, host), #limits cfg, Proto13 hs, #recordSizeLimit cfg, true)
      val () = applyHs13Actions (e, acts)
    in e end

  fun newServer (cfg0 : TlsConfig.server_config) : engine =
    let
      val hs = TlsHs13.startServer (cfg0, TlsHs13.TlsMode)
      val cfg = TlsConfig.inspectServer cfg0
    in mkEngine (RoleServer cfg, #limits cfg, Proto13 hs, #recordSizeLimit cfg, false) end

  fun dispatchHandshakeMsg (e : engine, msgType : Word8.word, body : Word8Vector.vector) =
    case !(#proto e) of
      Proto13 s13 =>
        (case TlsHs13.feedHandshake (s13, msgType, body) of
           TlsHs13.Actions acts => applyHs13Actions (e, acts)
         | TlsHs13.HandoverClientTls12 ho =>
             (case #role e of
                RoleClient (cfg, hostOpt) =>
                  let val (s12, acts) = TlsHs12.fromClientHandover (cfg, hostOpt, ho)
                  in #proto e := Proto12 s12; applyHs12Actions (e, acts) end
              | _ => ())
         | TlsHs13.HandoverServerTls12 ho =>
             (case #role e of
                RoleServer cfg =>
                  let val (s12, acts) = TlsHs12.fromServerHandover (cfg, ho)
                  in #proto e := Proto12 s12; applyHs12Actions (e, acts) end
              | _ => ()))
    | Proto12 s12 =>
        let val acts = TlsHs12.feedHandshake (s12, msgType, body)
        in applyHs12Actions (e, acts) end

  fun drainHandshakeBuffer (e : engine) =
    let
      val n = hsBufferedLen e
    in
      if n < 4 then ()
      else
        let
          (* Ensure the 4-byte header is contiguous in hsHead without flattening the body per fragment *)
          val hdrVec =
            if Word8Vector.length (!(#hsHead e)) >= 4 then !(#hsHead e)
            else hsFlatten e
          val msgType = Word8Vector.sub (hdrVec, 0)
          val bodyLen =
            Word8.toInt (Word8Vector.sub (hdrVec, 1)) * 65536
            + Word8.toInt (Word8Vector.sub (hdrVec, 2)) * 256
            + Word8.toInt (Word8Vector.sub (hdrVec, 3))
          val () =
            if bodyLen > #maxHandshakeBytes (#limits e) then
              failWith (e, {kind = TlsError.LimitExceeded "handshake message exceeds maxHandshakeBytes", code = "TLS-HS-LIMIT", message = "handshake message size " ^ Int.toString bodyLen ^ " exceeds limit"})
            else ()
        in
          if n < 4 + bodyLen then ()
          else
            let
              val full = hsFlatten e
              val body = Word8VectorSlice.vector (Word8VectorSlice.slice (full, 4, SOME bodyLen))
              val restLen = Word8Vector.length full - (4 + bodyLen)
              val rest =
                if restLen = 0 then Word8Vector.fromList []
                else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 4 + bodyLen, NONE))
              val () = (#hsHead e := rest; #hsTailRev e := []; #hsLen e := restLen)
              val () = dispatchHandshakeMsg (e, msgType, body)
            in drainHandshakeBuffer e end
        end
    end

  fun maxEarlyDataCap (e : engine) : int =
    case #role e of
      RoleServer cfg => Int.min (#maxEarlyDataBytes cfg, #maxEarlyDataBytes (#limits e))
    | RoleClient _ => #maxEarlyDataBytes (#limits e)

  fun handleOpenedRecord (e : engine, opened : TlsRecord.record) =
    let
      val frag = #fragment opened
      val flen = Word8Vector.length frag
    in
      case #contentType opened of
        TlsWire.CtHandshake =>
          if flen = 0 then
            failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-HS-ZERO", message = "zero-length handshake fragment"})
          else if hsBufferedLen e + flen > #maxHandshakeBytes (#limits e) + 4 then
            failWith (e, {kind = TlsError.LimitExceeded "handshake buffer overflow", code = "TLS-HS-LIMIT", message = "handshake fragment buffer exceeded maxHandshakeBytes"})
          else
            (#handshakeStarted e := true;
             #skipRejectedEarlyBytes e := 0;
             #emptyRecordStreak e := 0;
             hsAppend (e, frag);
             drainHandshakeBuffer e)
      | TlsWire.CtChangeCipherSpec =>
          (case !(#proto e) of
             Proto12 s12 =>
               if frag <> Word8Vector.fromList [0w1] then
                 failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-12-CCS", message = "malformed TLS 1.2 ChangeCipherSpec"})
               else if hsBufferedLen e > 0 then
                 failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-12-CCS-HS", message = "incomplete handshake message before ChangeCipherSpec"})
               else applyHs12Actions (e, TlsHs12.feedChangeCipherSpec s12)
           | Proto13 _ =>
               failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-ENC-CCS", message = "encrypted ChangeCipherSpec forbidden in TLS 1.3"}))
      | TlsWire.CtAlert =>
          if hsBufferedLen e > 0 then
            failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-ALERT-INTERLEAVE", message = "alert interleaved inside fragmented handshake message"})
          else
            (case TlsWire.decodeAlert frag of
               NONE => failWith (e, {kind = TlsError.LocalAlert TlsError.DecodeError, code = "TLS-ALERT-LEN", message = "malformed 2-byte Alert record"})
             | SOME (TlsError.Warning, TlsError.CloseNotify) => #gotCloseNotify e := true
             | SOME (TlsError.Fatal, TlsError.CloseNotify) => #gotCloseNotify e := true
             | SOME (TlsError.Warning, TlsError.UserCanceled) => ()
             | SOME (_, desc) =>
                 let val err : TlsError.error = {kind = TlsError.RemoteAlert desc, code = "TLS-REMOTE-ALERT", message = "peer sent fatal alert " ^ TlsError.alertToString desc}
                 in #fatalErr e := SOME err; raise TlsError.Error err end)
      | TlsWire.CtApplicationData =>
          if !(#earlyReadActive e) then
            if flen = 0 then
              (#emptyRecordStreak e := !(#emptyRecordStreak e) + 1;
               if !(#emptyRecordStreak e) > #maxEmptyRecords (#limits e) then
                 failWith (e, {kind = TlsError.LimitExceeded "empty early-data record flood", code = "TLS-EMPTY-FLOOD", message = "exceeded maxEmptyRecords"})
               else ())
            else if !(#earlyInLen e) + flen > maxEarlyDataCap e then
              failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-0RTT-LIMIT", message = "peer 0-RTT early data exceeded maxEarlyDataBytes"})
            else
              (#emptyRecordStreak e := 0;
               #earlyIn e := Queue.enqueue (!(#earlyIn e), frag);
               #earlyInLen e := !(#earlyInLen e) + flen)
          else if not (isEstablished e) then
            failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-APP-EARLY", message = "received application_data before handshake completed"})
          else if flen = 0 then
            (#emptyRecordStreak e := !(#emptyRecordStreak e) + 1;
             if !(#emptyRecordStreak e) > #maxEmptyRecords (#limits e) then
               failWith (e, {kind = TlsError.LimitExceeded "empty application record flood", code = "TLS-EMPTY-FLOOD", message = "exceeded maxEmptyRecords"})
             else ())
          else
            (#emptyRecordStreak e := 0;
             #appIn e := Queue.enqueue (!(#appIn e), frag);
             #appInLen e := !(#appInLen e) + flen)
    end

  fun processRecord (e : engine, rawRec : TlsRecord.record) =
    let
      (* RFC 8446 Appendix D.4: plaintext ChangeCipherSpec during TLS 1.3 handshake *)
      val isTls13DummyCcs =
        (#contentType rawRec = TlsWire.CtChangeCipherSpec)
        andalso (case !(#proto e) of Proto13 _ => true | Proto12 _ => false)
    in
      if isTls13DummyCcs then
        if not (!(#handshakeStarted e)) then
          failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-CCS-EARLY", message = "ChangeCipherSpec received before ClientHello"})
        else if hsBufferedLen e > 0 then
          failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-CCS-INTERLEAVE", message = "ChangeCipherSpec interleaved inside fragmented handshake message"})
        else if #fragment rawRec <> Word8Vector.fromList [0w1] then
          failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-CCS", message = "malformed TLS 1.3 ChangeCipherSpec"})
        else if isEstablished e then
          failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-CCS-POST", message = "unexpected ChangeCipherSpec after TLS 1.3 handshake"})
        else if !(#ccsSeen e) >= 1 then
          failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-13-CCS-FLOOD", message = "multiple ChangeCipherSpec records in TLS 1.3 handshake"})
        else (#ccsSeen e := !(#ccsSeen e) + 1)
      else if !(#skipRejectedEarlyBytes e) > 0 andalso #contentType rawRec = TlsWire.CtApplicationData then
        let val cost = Int.max (1, Word8Vector.length (#fragment rawRec))
        in
          if not (TlsRecord.isEncrypted (!(#readCipher e))) then
            (* Skipping rejected 0-RTT records arriving between ClientHello1 and ClientHello2 (after HRR) *)
            if cost > !(#skipRejectedEarlyBytes e) then
              failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-0RTT-SKIP", message = "rejected 0-RTT early data exceeded skip limit"})
            else #skipRejectedEarlyBytes e := !(#skipRejectedEarlyBytes e) - cost
          else
            (* RFC 8446 section 4.2.10: trial-decrypt under Handshake key; skip BadRecordMac up to skip limit *)
            let
              val trialOpt =
                SOME (TlsRecord.openRecord {state = !(#readCipher e), maxFragmentLen = !(#maxRecvFrag e), rawRecord = rawRec})
                handle TlsError.Error {kind = TlsError.LocalAlert TlsError.BadRecordMac, ...} => NONE
            in
              case trialOpt of
                SOME opened => (#skipRejectedEarlyBytes e := 0; handleOpenedRecord (e, opened))
              | NONE =>
                  if cost > !(#skipRejectedEarlyBytes e) then
                    failWith (e, {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, code = "TLS-0RTT-SKIP", message = "rejected 0-RTT early data exceeded skip limit"})
                  else #skipRejectedEarlyBytes e := !(#skipRejectedEarlyBytes e) - cost
            end
        end
      else
        let
          val opened = TlsRecord.openRecord {
            state = !(#readCipher e),
            maxFragmentLen = !(#maxRecvFrag e),
            rawRecord = rawRec
          }
        in handleOpenedRecord (e, opened) end
    end

  fun feedWire (e : engine, sl : Word8VectorSlice.slice) =
    case !(#fatalErr e) of
      SOME err => raise TlsError.Error err
    | NONE =>
        (TlsRecord.feedDeframer (#deframer e, sl);
         let
           fun loop () =
             if !(#gotCloseNotify e) then ()
             else
               case TlsRecord.nextRecord (#deframer e) of
                 NONE => ()
               | SOME r => (processRecord (e, r); loop ())
         in loop () end)
        handle TlsError.Error err => failWith (e, err)

  fun takeWire (e : engine) =
    if Queue.isEmpty (!(#wireOut e)) then Word8Vector.fromList []
    else
      let val v = Word8Vector.concat (Queue.toList (!(#wireOut e)))
      in #wireOut e := Queue.empty; v end

  fun hasWireOut (e : engine) = not (Queue.isEmpty (!(#wireOut e)))

  fun wantWireRead (e : engine) =
    case !(#fatalErr e) of
      SOME _ => false
    | NONE => (not (!(#gotCloseNotify e))) andalso (not (isEstablished e) orelse !(#appInLen e) = 0)

  fun writeApp (e : engine, sl : Word8VectorSlice.slice) =
    case !(#fatalErr e) of
      SOME err => raise TlsError.Error err
    | NONE =>
        if !(#sentCloseNotify e) then
          TlsError.raiseError (TlsError.Closed, "TLS-WRITE-CLOSED", "cannot write after close_notify")
        else if not (isEstablished e) then
          TlsError.raiseError (TlsError.ProtocolError "cannot write application data before handshake completes", "TLS-WRITE-STATE", "handshake not complete")
        else
          let
            val n = Word8VectorSlice.length sl
          in
            if n = 0 then 0
            else (sendAppRecords (e, Word8VectorSlice.vector sl); n)
          end

  fun writeEarlyData (e : engine, sl : Word8VectorSlice.slice) =
    case !(#fatalErr e) of
      SOME err => raise TlsError.Error err
    | NONE =>
        if not (!(#earlyWriteActive e)) then
          TlsError.raiseError (TlsError.ProtocolError "0-RTT early data not active on this connection", "TLS-0RTT-STATE", "0-RTT early data not active")
        else
          let val n = Word8VectorSlice.length sl
          in if n = 0 then 0 else (sendRecordRaw (e, TlsWire.CtApplicationData, Word8VectorSlice.vector sl); n) end

  fun drainQueue (headRef : Word8Vector.vector option ref, qRef : Word8Vector.vector Queue.t ref, lenRef : int ref, maxBytes : int) : Word8Vector.vector =
    if maxBytes <= 0 orelse !lenRef = 0 then Word8Vector.fromList []
    else
      let
        val want = Int.min (maxBytes, !lenRef)
        val out = Word8Array.array (want, 0w0)
        fun popChunk q =
          case !headRef of
            SOME c => (headRef := NONE; SOME (c, q))
          | NONE => Queue.dequeue q
        fun lp (q, done) =
          if done >= want then (q, done)
          else
            case popChunk q of
              NONE => (q, done)
            | SOME (c, rest) =>
                let
                  val cl = Word8Vector.length c
                  val take = Int.min (cl, want - done)
                  val () = Word8ArraySlice.copyVec {src = Word8VectorSlice.slice (c, 0, SOME take), dst = out, di = done}
                in
                  if take < cl then
                    (headRef := SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (c, take, NONE)));
                     (rest, done + take))
                  else lp (rest, done + take)
                end
        val (rest', got) = lp (!qRef, 0)
        val () = (qRef := rest'; lenRef := !lenRef - got)
      in Word8Array.vector out end

  fun takeApp (e : engine, maxBytes) = drainQueue (#appHead e, #appIn e, #appInLen e, maxBytes)
  fun takeEarlyData (e : engine, maxBytes) = drainQueue (#earlyHead e, #earlyIn e, #earlyInLen e, maxBytes)
  fun availableApp (e : engine) = !(#appInLen e)

  fun isHandshaking (e : engine) =
    not (isSome (!(#fatalErr e))) andalso not (isEstablished e) andalso not (!(#gotCloseNotify e))

  fun isClosed (e : engine) =
    isSome (!(#fatalErr e)) orelse (!(#sentCloseNotify e) andalso !(#gotCloseNotify e))

  fun peerSentCloseNotify (e : engine) = !(#gotCloseNotify e)

  fun hasPartialData (e : engine) =
    TlsRecord.bufferedBytes (#deframer e) > 0 orelse hsBufferedLen e > 0

  fun connectionInfo (e : engine) =
    case !(#proto e) of
      Proto13 s => TlsHs13.connectionInfo s
    | Proto12 s => TlsHs12.connectionInfo s

  fun sendCloseNotify (e : engine) =
    if !(#sentCloseNotify e) orelse isSome (!(#fatalErr e)) then ()
    else
      (#sentCloseNotify e := true;
       sendRecordRaw (e, TlsWire.CtAlert, TlsWire.encodeAlert (TlsError.Warning, TlsError.CloseNotify)))

  fun requestKeyUpdate (e : engine, {requestPeerUpdate}) =
    case !(#proto e) of
      Proto13 s13 => applyHs13Actions (e, TlsHs13.requestKeyUpdate (s13, requestPeerUpdate))
    | Proto12 _ => TlsError.raiseError (TlsError.Unsupported "KeyUpdate is TLS 1.3 only", "TLS-KU-12", "KeyUpdate is not supported in TLS 1.2")

  fun requestPostHandshakeAuth (e : engine) =
    case !(#proto e) of
      Proto13 s13 => applyHs13Actions (e, TlsHs13.requestPostHandshakeAuth s13)
    | Proto12 _ => TlsError.raiseError (TlsError.Unsupported "post-handshake auth is TLS 1.3 only", "TLS-PHA-12", "post-handshake auth is not supported in TLS 1.2")

  fun exportKeyingMaterial (e : engine, spec) =
    case !(#proto e) of
      Proto13 s13 => TlsHs13.exportKeyingMaterial (s13, spec)
    | Proto12 s12 => TlsHs12.exportKeyingMaterial (s12, spec)
end
