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

  val quicV1Salt = Byte.stringToBytes (Option.valOf (Hex.toBytes "38762cf7f55934b34d179ae6a4c80cadccbb7f0a"))
  val quicV2Salt = Byte.stringToBytes (Option.valOf (Hex.toBytes "0dede3def700a6db819381be6e269dcbf9bd2ed9"))

  (* RFC 9001 section 5.8 & RFC 9369 section 3.3.3 Retry Integrity Tag AEAD keys/nonces *)
  val retryV1Key = Byte.stringToBytes (Option.valOf (Hex.toBytes "be0c690b9f66575a1d766b54e368c84e"))
  val retryV1Nonce = Byte.stringToBytes (Option.valOf (Hex.toBytes "461599d35d632bf2239825bb"))
  val retryV2Key = Byte.stringToBytes (Option.valOf (Hex.toBytes "8fb4b01b56ac48e260fbcbcead7ccc92"))
  val retryV2Nonce = Byte.stringToBytes (Option.valOf (Hex.toBytes "d86969bc2d7c6d9990efb04a"))

  (* Separate per-encryption-level CRYPTO buffers enforcing RFC 9001 section 4.1.3 *)
  type quic_engine = {
    hs : TlsHs13.state,
    maxHsBytes : int,
    bufInitial : Word8Vector.vector ref,
    bufHandshake : Word8Vector.vector ref,
    bufApp : Word8Vector.vector ref,
    readLevel : enc_level ref,
    events : quic_event list ref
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
      fun push ev = #events q := !(#events q) @ [ev]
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
        events = ref []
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
      events = ref []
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
    let val evs = !(#events q) in #events q := []; evs end

  fun peerTransportParams (q : quic_engine) = TlsHs13.peerTransportParams (#hs q)
  fun connectionInfo (q : quic_engine) = TlsHs13.connectionInfo (#hs q)
  fun exportKeyingMaterial (q : quic_engine, spec) = TlsHs13.exportKeyingMaterial (#hs q, spec)

  (* ---- RFC 9001 & RFC 9369 Key Derivation & Packet Protection ---- *)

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

  fun nextPacketSecret {version, suite, secret} =
    let
      val h = TlsTypes.suiteHash suite
      val hLen = TlsTypes.suiteHashLen suite
      val lbl = if version = quicVersion2 then "quicv2 ku" else "quic ku"
    in Kdf.tls13ExpandLabel {hash = h, secret = secret, label = lbl, context = Word8Vector.fromList [], length = hLen} end

  fun retryIntegrityTag {version, origDcid, retryPacketWithoutTag} =
    let
      val pseudo = Word8Vector.concat [
        Word8Vector.fromList [Word8.fromInt (Word8Vector.length origDcid)],
        origDcid,
        retryPacketWithoutTag
      ]
      val (k, n) = if version = quicVersion2 then (retryV2Key, retryV2Nonce) else (retryV1Key, retryV1Nonce)
      val {tag, ...} = CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = k, nonce = n, aad = pseudo, plaintext = Word8Vector.fromList []}
    in tag end

  fun headerProtectMask {suite, hpKey, sample16} =
    if Word8Vector.length sample16 <> 16 then
      TlsError.raiseError (TlsError.InvalidConfig "QUIC header protection sample must be 16 bytes", "TLS-QUIC-HP", "sample must be 16 bytes")
    else
      case TlsTypes.suiteAead suite of
        CryptoAead.ChaCha20Poly1305 =>
          let
            fun b i = Word32.fromInt (Word8.toInt (Word8Vector.sub (sample16, i)))
            val ctr = Word32.orb (b 0, Word32.orb (Word32.<< (b 1, 0w8), Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24))))
            val nonce12 = Word8VectorSlice.vector (Word8VectorSlice.slice (sample16, 4, SOME 12))
            val blk = ChaCha20.block {key = hpKey, counter = ctr, nonce12 = nonce12}
          in Word8VectorSlice.vector (Word8VectorSlice.slice (blk, 0, SOME 5)) end
      | _ =>
          let val enc = Aes.encryptBlock (Aes.expandKey hpKey, sample16)
          in Word8VectorSlice.vector (Word8VectorSlice.slice (enc, 0, SOME 5)) end

  datatype hp_ctx =
      HpAes of Aes.key
    | HpChaCha of Word8Vector.vector

  type packet_cipher = {
    aead : CryptoAead.ctx,
    iv12 : Word8Vector.vector,
    tagLen : int,
    hp : hp_ctx
  }

  fun preparePacketCipher {version, suite, secret} : packet_cipher =
    let
      val {key, iv, hp} = derivePacketKeys {version = version, suite = suite, secret = secret}
      val alg = TlsTypes.suiteAead suite
      val hpCtx =
        case alg of
          CryptoAead.ChaCha20Poly1305 => HpChaCha hp
        | _ => HpAes (Aes.expandKey hp)
    in {
      aead = CryptoAead.prepare (alg, key),
      iv12 = iv,
      tagLen = CryptoAead.tagLen alg,
      hp = hpCtx
    } end

  fun xorPnNonce (iv12 : Word8Vector.vector, pn : Word64.word) : Word8Vector.vector =
    Word8Vector.tabulate (12, fn i =>
      if i < 4 then Word8Vector.sub (iv12, i)
      else
        let
          val sh = Word.fromInt ((11 - i) * 8)
          val pb = Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (pn, sh), 0wxFF)))
        in Word8.xorb (Word8Vector.sub (iv12, i), pb) end)

  fun sealPacket (c : packet_cipher, {packetNumber, header, plaintext}) =
    let
      val nonce = xorPnNonce (#iv12 c, packetNumber)
      val {ciphertext, tag} = CryptoAead.sealCtx (#aead c, {nonce = nonce, aad = header, plaintext = plaintext})
    in Word8Vector.concat [ciphertext, tag] end

  fun openPacket (c : packet_cipher, {packetNumber, header, ciphertextAndTag}) =
    let
      val n = Word8Vector.length ciphertextAndTag
      val tl = #tagLen c
    in
      if n < tl then NONE
      else
        let
          val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertextAndTag, 0, SOME (n - tl)))
          val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertextAndTag, n - tl, SOME tl))
          val nonce = xorPnNonce (#iv12 c, packetNumber)
        in CryptoAead.openCtx (#aead c, {nonce = nonce, aad = header, ciphertext = ct, tag = tag}) end
    end

  fun packetHpMask (c : packet_cipher, sample16 : Word8Vector.vector) =
    if Word8Vector.length sample16 <> 16 then
      TlsError.raiseError (TlsError.InvalidConfig "QUIC HP sample must be 16 bytes", "TLS-QUIC-HP", "sample must be 16 bytes")
    else
      case #hp c of
        HpAes k => Word8VectorSlice.vector (Word8VectorSlice.slice (Aes.encryptBlock (k, sample16), 0, SOME 5))
      | HpChaCha k =>
          let
            fun b i = Word32.fromInt (Word8.toInt (Word8Vector.sub (sample16, i)))
            val ctr = Word32.orb (b 0, Word32.orb (Word32.<< (b 1, 0w8), Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24))))
            val nonce12 = Word8VectorSlice.vector (Word8VectorSlice.slice (sample16, 4, SOME 12))
          in Word8VectorSlice.vector (Word8VectorSlice.slice (ChaCha20.block {key = k, counter = ctr, nonce12 = nonce12}, 0, SOME 5)) end
end
