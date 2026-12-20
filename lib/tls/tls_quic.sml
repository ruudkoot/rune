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

  (* Separate per-encryption-level CRYPTO buffers enforcing RFC 9001 section 4.1.3 *)
  type quic_engine = {
    hs : TlsHs13.state,
    maxHsBytes : int,
    bufInitial : Word8Vector.vector ref,
    bufHandshake : Word8Vector.vector ref,
    bufApp : Word8Vector.vector ref,
    readLevel : enc_level ref,
    events : quic_event Queue.t ref
  }

  fun mapLevel TlsHs13.Initial = Initial
    | mapLevel TlsHs13.EarlyData = EarlyData
    | mapLevel TlsHs13.Handshake = Handshake
    | mapLevel TlsHs13.Application = Application

  fun bufFor (q : quic_engine, Initial) = #bufInitial q
    | bufFor (q, Handshake) = #bufHandshake q
    | bufFor (q, Application) = #bufApp q
    | bufFor (q, EarlyData) =
        TlsError.raiseError (TlsError.LocalAlert TlsError.UnexpectedMessage, "TLS-QUIC-LVL", "CRYPTO frames are forbidden in 0-RTT EarlyData")

  fun pushActions (q : quic_engine, acts : TlsHs13.action list) =
    let
      fun push ev = #events q := Queue.enqueue (!(#events q), ev)
    in
      List.app (fn a =>
        case a of
          TlsHs13.EmitHandshake (lvl, msg) => push (CryptoData (mapLevel lvl, msg))
        | TlsHs13.EmitDummyCcs => () (* RFC 9001 section 8.4: never send CCS in QUIC *)
        | TlsHs13.SetWriteSecret (lvl, suite, sec) => push (WriteSecret (mapLevel lvl, suite, sec))
        | TlsHs13.SetReadSecret (lvl, suite, sec) =>
            let val ql = mapLevel lvl
            in
              if ql <> EarlyData then #readLevel q := ql else ();
              push (ReadSecret (ql, suite, sec))
            end
        | TlsHs13.SetRecordSizeLimit _ => ()
        | TlsHs13.HandshakeDone info => push (HandshakeComplete info)
        | TlsHs13.EmitAlert al => push (Alert al)) acts
    end

  fun newClient (cfg, {host, transportParams}) : quic_engine =
    let
      val (hs, acts) = TlsHs13.startClient (cfg, host, TlsHs13.QuicMode {localTransportParams = transportParams})
      val lim = #limits (TlsConfig.inspectClient cfg)
      val q : quic_engine = {
        hs = hs, maxHsBytes = #maxHandshakeBytes lim,
        bufInitial = ref (Word8Vector.fromList []),
        bufHandshake = ref (Word8Vector.fromList []),
        bufApp = ref (Word8Vector.fromList []),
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
      bufInitial = ref (Word8Vector.fromList []),
      bufHandshake = ref (Word8Vector.fromList []),
      bufApp = ref (Word8Vector.fromList []),
      readLevel = ref Initial,
      events = ref Queue.empty
    } end

  fun feedCrypto (q : quic_engine, lvl : enc_level, sl : Word8VectorSlice.slice) =
    let
      val bRef = bufFor (q, lvl)
      val incoming = Word8VectorSlice.vector sl
      val () =
        if Word8Vector.length (!bRef) + Word8Vector.length incoming > #maxHsBytes q + 4 then
          TlsError.raiseError (TlsError.LimitExceeded "QUIC CRYPTO buffer overflow", "TLS-QUIC-LIMIT", "QUIC CRYPTO buffer exceeded maxHandshakeBytes")
        else bRef := Word8Vector.concat [!bRef, incoming]

      fun drainActive () =
        let
          val curLvl = !(#readLevel q)
          val curRef = bufFor (q, curLvl)
          val b = !curRef
          val n = Word8Vector.length b
        in
          if n < 4 then ()
          else
            let
              val t = Word8Vector.sub (b, 0)
              val len = Word8.toInt (Word8Vector.sub (b, 1)) * 65536
                        + Word8.toInt (Word8Vector.sub (b, 2)) * 256
                        + Word8.toInt (Word8Vector.sub (b, 3))
            in
              if len > #maxHsBytes q then
                TlsError.raiseError (TlsError.LimitExceeded "QUIC handshake message too large", "TLS-QUIC-LIMIT", "QUIC handshake message exceeded maxHandshakeBytes")
              else if n < 4 + len then ()
              else
                let
                  val body = Word8VectorSlice.vector (Word8VectorSlice.slice (b, 4, SOME len))
                  val rest = Word8VectorSlice.vector (Word8VectorSlice.slice (b, 4 + len, NONE))
                  val () = curRef := rest
                  val prevLvl = !(#readLevel q)
                  val () =
                    case TlsHs13.feedHandshake (#hs q, t, body) of
                      TlsHs13.Actions acts => pushActions (q, acts)
                    | _ => TlsError.raiseError (TlsError.LocalAlert TlsError.ProtocolVersion, "TLS-QUIC-12", "QUIC forbids TLS 1.2")
                  (* RFC 9001 section 4.1.3: no leftover CRYPTO bytes allowed when advancing encryption level! *)
                  val () =
                    if !(#readLevel q) <> prevLvl andalso Word8Vector.length (!curRef) > 0 then
                      TlsError.raiseError (TlsError.LocalAlert TlsError.UnexpectedMessage, "TLS-QUIC-LVL-BOUND", "trailing CRYPTO bytes across QUIC encryption level boundary")
                    else ()
                in drainActive () end
            end
        end
    in drainActive () end

  fun pollEvents (q : quic_engine) =
    let val evs = Queue.toList (!(#events q)) in #events q := Queue.empty; evs end

  fun peerTransportParams (q : quic_engine) = TlsHs13.peerTransportParams (#hs q)
  fun connectionInfo (q : quic_engine) = TlsHs13.connectionInfo (#hs q)
  fun exportKeyingMaterial (q : quic_engine, spec) = TlsHs13.exportKeyingMaterial (#hs q, spec)
end
