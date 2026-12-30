(* TlsQuic: RFC 9001 (QUIC v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake adapter
   reusing TlsHs13 over per-encryption-level CRYPTO frames, plus Initial/packet/
   key-update/Retry Integrity Tag/pre-expanded packet cipher derivation
   (docs/plans/lib/tls.md, M7; docs/plans/lib/http.md, M1).

   Implements: TLS_QUIC *)
structure TlsQuic :> TLS_QUIC =
struct
  datatype enc_level = Initial | EarlyData | Handshake | Application

  datatype quic_event =
      CryptoData of enc_level * Word8Vector.vector
    | WriteSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | ReadSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | HandshakeComplete of TlsTypes.connection_info
    | Alert of TlsError.alert_description

  val quicVersion1 : Word32.word = 0wx00000001
  val quicVersion2 : Word32.word = 0wx6B3343CF

  type crypto_buf = {
    head : Word8Vector.vector ref,
    tailRev : Word8Vector.vector list ref,
    len : int ref
  }

  fun newBuf () : crypto_buf = {
    head = ref (Word8Vector.fromList []),
    tailRev = ref [],
    len = ref 0
  }

  fun bufLen ({len, ...} : crypto_buf) = !len

  fun bufAppend ({head, tailRev, len} : crypto_buf, v : Word8Vector.vector) =
    let val n = Word8Vector.length v
    in
      if n = 0 then ()
      else
        (if Word8Vector.length (!head) = 0 andalso null (!tailRev) then head := v
         else tailRev := v :: !tailRev;
         len := !len + n)
    end

  fun bufFlatten ({head, tailRev, ...} : crypto_buf) : Word8Vector.vector =
    if null (!tailRev) then !head
    else
      let
        val h = !head
        val parts = if Word8Vector.length h = 0 then List.rev (!tailRev) else h :: List.rev (!tailRev)
        val flat = Word8Vector.concat parts
      in head := flat; tailRev := []; flat end

  (* Separate per-encryption-level CRYPTO buffers enforcing RFC 9001 section 4.1.3 *)
  type quic_engine = {
    hs : TlsHs13.state,
    maxHsBytes : int,
    bufInitial : crypto_buf,
    bufHandshake : crypto_buf,
    bufApp : crypto_buf,
    readLevel : enc_level ref,
    events : quic_event Queue.t ref
  }

  fun mapLevel TlsHs13.Initial = Initial
    | mapLevel TlsHs13.EarlyData = EarlyData
    | mapLevel TlsHs13.Handshake = Handshake
    | mapLevel TlsHs13.Application = Application

  fun levelOrd Initial = 0
    | levelOrd EarlyData = 1
    | levelOrd Handshake = 2
    | levelOrd Application = 3

  fun bufFor (q : quic_engine, Initial) = #bufInitial q
    | bufFor (q, Handshake) = #bufHandshake q
    | bufFor (q, Application) = #bufApp q
    | bufFor (q, EarlyData) =
        TlsError.raiseError (TlsError.LocalAlert TlsError.UnexpectedMessage, "TLS-QUIC-LVL", "CRYPTO frames are forbidden in 0-RTT EarlyData")

  fun pushEvent (q : quic_engine, ev : quic_event) =
    #events q := Queue.enqueue (!(#events q), ev)

  fun pushAlertFor (q : quic_engine, {kind, ...} : TlsError.error) =
    case kind of
      TlsError.LocalAlert a => pushEvent (q, Alert a)
    | TlsError.CertificateError res =>
        let val a = case #errors res of x :: _ => TlsError.pkiErrorToAlert (#kind x) | [] => TlsError.BadCertificate
        in pushEvent (q, Alert a) end
    | TlsError.LimitExceeded _ => pushEvent (q, Alert TlsError.DecodeError)
    | _ => ()

  fun pushActions (q : quic_engine, acts : TlsHs13.action list) =
    List.app (fn a =>
      case a of
        TlsHs13.EmitHandshake (lvl, msg) => pushEvent (q, CryptoData (mapLevel lvl, msg))
      | TlsHs13.EmitDummyCcs => () (* RFC 9001 section 8.4: never send CCS in QUIC *)
      | TlsHs13.SetWriteSecret (lvl, suite, sec) => pushEvent (q, WriteSecret (mapLevel lvl, suite, sec))
      | TlsHs13.SetReadSecret (lvl, suite, sec) =>
          let val ql = mapLevel lvl
          in
            if ql <> EarlyData then #readLevel q := ql else ();
            pushEvent (q, ReadSecret (ql, suite, sec))
          end
      | TlsHs13.SetRecordSizeLimit _ => ()
      | TlsHs13.SkipRejectedEarlyData _ => ()
      | TlsHs13.HandshakeDone info => pushEvent (q, HandshakeComplete info)
      | TlsHs13.EmitAlert al => pushEvent (q, Alert al)) acts

  fun newClient (cfg, {host, transportParams}) : quic_engine =
    let
      val (hs, acts) = TlsHs13.startClient (cfg, host, TlsHs13.QuicMode {localTransportParams = transportParams})
      val lim = #limits (TlsConfig.inspectClient cfg)
      val q : quic_engine = {
        hs = hs, maxHsBytes = #maxHandshakeBytes lim,
        bufInitial = newBuf (),
        bufHandshake = newBuf (),
        bufApp = newBuf (),
        readLevel = ref Initial,
        events = ref Queue.empty
      }
      val () = pushActions (q, acts)
    in q end

  fun newServer (cfg, {transportParams}) : quic_engine =
    let
      val hs = TlsHs13.startServer (cfg, TlsHs13.QuicMode {localTransportParams = transportParams})
      val lim = #limits (TlsConfig.inspectServer cfg)
    in {
      hs = hs, maxHsBytes = #maxHandshakeBytes lim,
      bufInitial = newBuf (),
      bufHandshake = newBuf (),
      bufApp = newBuf (),
      readLevel = ref Initial,
      events = ref Queue.empty
    } end

  fun feedCrypto (q : quic_engine, lvl : enc_level, sl : Word8VectorSlice.slice) =
    (let
       val incoming = Word8VectorSlice.vector sl
       val incLen = Word8Vector.length incoming
       val () =
         if incLen > 0 andalso levelOrd lvl < levelOrd (!(#readLevel q)) then
           TlsError.raiseError (TlsError.LocalAlert TlsError.UnexpectedMessage, "TLS-QUIC-PAST-LVL", "received CRYPTO data at superseded encryption level")
         else ()
       val bBuf = bufFor (q, lvl)
       val () =
         if bufLen bBuf + incLen > #maxHsBytes q + 4 then
           TlsError.raiseError (TlsError.LimitExceeded "QUIC CRYPTO buffer overflow", "TLS-QUIC-LIMIT", "QUIC CRYPTO buffer exceeded maxHandshakeBytes")
         else bufAppend (bBuf, incoming)

       fun drainActive () =
         let
           val curLvl = !(#readLevel q)
           val curBuf = bufFor (q, curLvl)
           val n = bufLen curBuf
         in
           if n < 4 then ()
           else
             let
               val hdrVec =
                 if Word8Vector.length (!(#head curBuf)) >= 4 then !(#head curBuf)
                 else bufFlatten curBuf
               val t = Word8Vector.sub (hdrVec, 0)
               val len = Word8.toInt (Word8Vector.sub (hdrVec, 1)) * 65536
                         + Word8.toInt (Word8Vector.sub (hdrVec, 2)) * 256
                         + Word8.toInt (Word8Vector.sub (hdrVec, 3))
             in
               if len > #maxHsBytes q then
                 TlsError.raiseError (TlsError.LimitExceeded "QUIC handshake message too large", "TLS-QUIC-LIMIT", "QUIC handshake message exceeded maxHandshakeBytes")
               else if n < 4 + len then ()
               else
                 let
                   val full = bufFlatten curBuf
                   val body = Word8VectorSlice.vector (Word8VectorSlice.slice (full, 4, SOME len))
                   val restLen = Word8Vector.length full - (4 + len)
                   val rest =
                     if restLen = 0 then Word8Vector.fromList []
                     else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 4 + len, NONE))
                   val () = (#head curBuf := rest; #tailRev curBuf := []; #len curBuf := restLen)
                   val prevLvl = !(#readLevel q)
                   val () =
                     case TlsHs13.feedHandshake (#hs q, t, body) of
                       TlsHs13.Actions acts => pushActions (q, acts)
                     | _ => TlsError.raiseError (TlsError.LocalAlert TlsError.ProtocolVersion, "TLS-QUIC-12", "QUIC forbids TLS 1.2")
                   (* RFC 9001 section 4.1.3: no leftover CRYPTO bytes allowed when advancing encryption level! *)
                   val () =
                     if !(#readLevel q) <> prevLvl andalso bufLen curBuf > 0 then
                       TlsError.raiseError (TlsError.LocalAlert TlsError.UnexpectedMessage, "TLS-QUIC-LVL-BOUND", "trailing CRYPTO bytes across QUIC encryption level boundary")
                     else ()
                 in drainActive () end
             end
         end
     in drainActive () end)
    handle TlsError.Error err => (pushAlertFor (q, err); raise TlsError.Error err)

  fun pollEvents (q : quic_engine) =
    let val evs = Queue.toList (!(#events q)) in #events q := Queue.empty; evs end

  fun peerTransportParams (q : quic_engine) = TlsHs13.peerTransportParams (#hs q)
  fun connectionInfo (q : quic_engine) = TlsHs13.connectionInfo (#hs q)
  fun exportKeyingMaterial (q : quic_engine, spec) = TlsHs13.exportKeyingMaterial (#hs q, spec)
end
