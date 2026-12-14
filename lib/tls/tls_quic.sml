(* TlsQuic: RFC 9001 (QUIC v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake adapter
   reusing TlsHs13 over CRYPTO frames plus Initial/packet/HP key derivation
   (docs/plans/lib/tls.md, M7).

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

  val quicV1Salt = Byte.stringToBytes (Option.valOf (Hex.toBytes "38762cf7f55934b34d179ae6a4c80cadccbb7f0a"))
  val quicV2Salt = Byte.stringToBytes (Option.valOf (Hex.toBytes "0dede3def700a6db819381be6e269dcbf9bd2ed9"))

  type quic_engine = {
    hs : TlsHs13.state,
    maxHsBytes : int,
    buf : Word8Vector.vector ref,
    events : quic_event list ref
  }

  fun mapLevel TlsHs13.Initial = Initial
    | mapLevel TlsHs13.EarlyData = EarlyData
    | mapLevel TlsHs13.Handshake = Handshake
    | mapLevel TlsHs13.Application = Application

  fun pushActions (q : quic_engine, acts : TlsHs13.action list) =
    let
      fun push ev = #events q := !(#events q) @ [ev]
    in
      List.app (fn a =>
        case a of
          TlsHs13.EmitHandshake (lvl, msg) => push (CryptoData (mapLevel lvl, msg))
        | TlsHs13.EmitDummyCcs => () (* RFC 9001 section 8.4: never send CCS in QUIC *)
        | TlsHs13.SetWriteSecret (lvl, suite, sec) => push (WriteSecret (mapLevel lvl, suite, sec))
        | TlsHs13.SetReadSecret (lvl, suite, sec) => push (ReadSecret (mapLevel lvl, suite, sec))
        | TlsHs13.SetRecordSizeLimit _ => ()
        | TlsHs13.HandshakeDone info => push (HandshakeComplete info)
        | TlsHs13.EmitAlert al => push (Alert al)) acts
    end

  fun newClient (cfg, {host, transportParams}) : quic_engine =
    let
      val (hs, acts) = TlsHs13.startClient (cfg, host, TlsHs13.QuicMode {localTransportParams = transportParams})
      val lim = #limits (TlsConfig.inspectClient cfg)
      val q : quic_engine = {hs = hs, maxHsBytes = #maxHandshakeBytes lim, buf = ref (Word8Vector.fromList []), events = ref []}
      val () = pushActions (q, acts)
    in q end

  fun newServer (cfg, {transportParams}) : quic_engine =
    let
      val hs = TlsHs13.startServer (cfg, TlsHs13.QuicMode {localTransportParams = transportParams})
      val lim = #limits (TlsConfig.inspectServer cfg)
    in {hs = hs, maxHsBytes = #maxHandshakeBytes lim, buf = ref (Word8Vector.fromList []), events = ref []} end

  fun feedCrypto (q : quic_engine, _ : enc_level, sl : Word8VectorSlice.slice) =
    let
      val incoming = Word8VectorSlice.vector sl
      val () =
        if Word8Vector.length (!(#buf q)) + Word8Vector.length incoming > #maxHsBytes q + 4 then
          TlsError.raiseError (TlsError.LimitExceeded "QUIC CRYPTO buffer overflow", "TLS-QUIC-LIMIT", "QUIC CRYPTO buffer exceeded maxHandshakeBytes")
        else #buf q := Word8Vector.concat [!(#buf q), incoming]
      fun drain () =
        let
          val b = !(#buf q)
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
                  val () = #buf q := rest
                  val () =
                    case TlsHs13.feedHandshake (#hs q, t, body) of
                      TlsHs13.Actions acts => pushActions (q, acts)
                    | _ => TlsError.raiseError (TlsError.LocalAlert TlsError.ProtocolVersion, "TLS-QUIC-12", "QUIC forbids TLS 1.2")
                in drain () end
            end
        end
    in drain () end

  fun pollEvents (q : quic_engine) =
    let val evs = !(#events q) in #events q := []; evs end

  fun peerTransportParams (q : quic_engine) = TlsHs13.peerTransportParams (#hs q)
  fun connectionInfo (q : quic_engine) = TlsHs13.connectionInfo (#hs q)
  fun exportKeyingMaterial (q : quic_engine, spec) = TlsHs13.exportKeyingMaterial (#hs q, spec)

  (* ---- RFC 9001 & RFC 9369 Key Derivation ---- *)

  fun deriveInitialSecrets {version, dcid} =
    let
      val salt = if version = quicVersion2 then quicV2Salt else quicV1Salt
      val initSecret = Kdf.tls13Extract {hash = Kdf.KdfSha256, salt = salt, ikm = dcid}
      val empty = Word8Vector.fromList []
    in {
      clientInitialSecret = Kdf.tls13ExpandLabel {hash = Kdf.KdfSha256, secret = initSecret, label = "client in", context = empty, length = 32},
      serverInitialSecret = Kdf.tls13ExpandLabel {hash = Kdf.KdfSha256, secret = initSecret, label = "server in", context = empty, length = 32}
    } end

  fun derivePacketKeys {version, suite, secret} =
    let
      val h = TlsTypes.suiteHash suite
      val kLen = CryptoAead.keyLen (TlsTypes.suiteAead suite)
      val prefix = if version = quicVersion2 then "quicv2 " else "quic "
      val empty = Word8Vector.fromList []
    in {
      key = Kdf.tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "key", context = empty, length = kLen},
      iv = Kdf.tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "iv", context = empty, length = 12},
      hp = Kdf.tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "hp", context = empty, length = kLen}
    } end

  fun headerProtectMask {suite, hpKey, sample16} =
    if Word8Vector.length sample16 <> 16 then
      TlsError.raiseError (TlsError.InvalidConfig "QUIC header protection sample must be 16 bytes", "TLS-QUIC-HP", "sample must be 16 bytes")
    else
      case TlsTypes.suiteAead suite of
        CryptoAead.ChaCha20Poly1305 =>
          let
            fun b i = Word32.fromInt (Word8.toInt (Word8Vector.sub (sample16, i)))
            (* RFC 9001 section 5.4.4: little-endian 32-bit counter from sample[0..3], 12-byte nonce from sample[4..15] *)
            val ctr = Word32.orb (b 0, Word32.orb (Word32.<< (b 1, 0w8), Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24))))
            val nonce12 = Word8VectorSlice.vector (Word8VectorSlice.slice (sample16, 4, SOME 12))
            val blk = ChaCha20.block {key = hpKey, counter = ctr, nonce12 = nonce12}
          in Word8VectorSlice.vector (Word8VectorSlice.slice (blk, 0, SOME 5)) end
      | _ =>
          let
            val enc = Aes.encryptBlock (Aes.expandKey hpKey, sample16)
          in Word8VectorSlice.vector (Word8VectorSlice.slice (enc, 0, SOME 5)) end
end
