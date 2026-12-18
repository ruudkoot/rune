(* QuicCrypto: RFC 9001 (QUIC v1) and RFC 9369 (QUIC v2) Initial secret,
   packet key/IV/HP derivation, 1-RTT key rotation (preserving HP per
   RFC 9001 section 6.1), AEAD sealing/opening, and Retry Integrity Tag.

   Implements: QUIC_CRYPTO *)
structure QuicCrypto :> QUIC_CRYPTO =
struct
  val quicVersion1 : Word32.word = 0wx00000001
  val quicVersion2 : Word32.word = 0wx6B3343CF

  val emptyBytes = Word8Vector.fromList []
  val quicV1Salt = Option.valOf (Hex.decode "38762cf7f55934b34d179ae6a4c80cadccbb7f0a")
  val quicV2Salt = Option.valOf (Hex.decode "0dede3def700a6db819381be6e269dcbf9bd2ed9")

  (* RFC 9001 section 5.8 & RFC 9369 section 3.3.3 Retry Integrity Tag AEAD keys/nonces *)
  val retryV1Key = Option.valOf (Hex.decode "be0c690b9f66575a1d766b54e368c84e")
  val retryV1Nonce = Option.valOf (Hex.decode "461599d35d632bf2239825bb")
  val retryV2Key = Option.valOf (Hex.decode "8fb4b01b56ac48e260fbcbcead7ccc92")
  val retryV2Nonce = Option.valOf (Hex.decode "d86969bc2d7c6d9990efb04a")

  fun hmacFor (CryptoHash.Sha384, k, m) = HmacSha384.mac {key = k, message = m}
    | hmacFor (_, k, m) = HmacSha256.mac {key = k, message = m}

  fun hkdfExtract {hash : CryptoHash.alg, salt : Word8Vector.vector, ikm : Word8Vector.vector} : Word8Vector.vector =
    hmacFor (hash, if Word8Vector.length salt = 0 then Word8Vector.tabulate (CryptoHash.digestSize hash, fn _ => 0w0) else salt, ikm)

  fun hkdfExpand {hash : CryptoHash.alg, prk : Word8Vector.vector, info : Word8Vector.vector, length : int} : Word8Vector.vector =
    if length < 0 then raise Size
    else if length = 0 then emptyBytes
    else
      let
        val hLen = CryptoHash.digestSize hash
        val () = if length > 255 * hLen then raise Size else ()
        fun loop (counter : int, prev : Word8Vector.vector, acc : Word8Vector.vector list, rem : int) =
          if rem <= 0 then
            let val all = Word8Vector.concat (List.rev acc)
            in Word8VectorSlice.vector (Word8VectorSlice.slice (all, 0, SOME length)) end
          else
            let
              val msg = Word8Vector.concat [prev, info, Word8Vector.fromList [Word8.fromInt counter]]
              val t = hmacFor (hash, prk, msg)
            in loop (counter + 1, t, t :: acc, rem - hLen) end
      in loop (1, emptyBytes, [], length) end

  fun tls13ExpandLabel {hash : CryptoHash.alg, secret : Word8Vector.vector, label : string, context : Word8Vector.vector, length : int} =
    let
      val fullLabel = Byte.stringToBytes ("tls13 " ^ label)
      val info = Word8Vector.concat [
        Word8Vector.fromList [
          Word8.fromInt ((length div 256) mod 256), Word8.fromInt (length mod 256),
          Word8.fromInt (Word8Vector.length fullLabel)
        ],
        fullLabel,
        Word8Vector.fromList [Word8.fromInt (Word8Vector.length context)],
        context
      ]
    in hkdfExpand {hash = hash, prk = secret, info = info, length = length} end

  fun deriveInitialSecrets {version, dcid} =
    let
      val salt = if version = quicVersion2 then quicV2Salt else quicV1Salt
      val initSecret = hkdfExtract {hash = CryptoHash.Sha256, salt = salt, ikm = dcid}
    in {
      clientInitialSecret = tls13ExpandLabel {hash = CryptoHash.Sha256, secret = initSecret, label = "client in", context = emptyBytes, length = 32},
      serverInitialSecret = tls13ExpandLabel {hash = CryptoHash.Sha256, secret = initSecret, label = "server in", context = emptyBytes, length = 32}
    } end

  fun derivePacketKeys {version, suite, secret} =
    let
      val h = TlsTypes.suiteHash suite
      val kLen = CryptoAead.keyLen (TlsTypes.suiteAead suite)
      val prefix = if version = quicVersion2 then "quicv2 " else "quic "
    in {
      key = tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "key", context = emptyBytes, length = kLen},
      iv = tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "iv", context = emptyBytes, length = 12},
      hp = tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "hp", context = emptyBytes, length = kLen}
    } end

  fun nextPacketSecret {version, suite, secret} =
    let
      val h = TlsTypes.suiteHash suite
      val hLen = TlsTypes.suiteHashLen suite
      val lbl = if version = quicVersion2 then "quicv2 ku" else "quic ku"
    in tls13ExpandLabel {hash = h, secret = secret, label = lbl, context = emptyBytes, length = hLen} end

  fun retryIntegrityTag {version, origDcid, retryPacketWithoutTag} =
    let
      val pseudo = Word8Vector.concat [
        Word8Vector.fromList [Word8.fromInt (Word8Vector.length origDcid)],
        origDcid,
        retryPacketWithoutTag
      ]
      val (k, n) = if version = quicVersion2 then (retryV2Key, retryV2Nonce) else (retryV1Key, retryV1Nonce)
      val {tag, ...} = CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = k, nonce = n, aad = pseudo, plaintext = emptyBytes}
    in tag end

  fun headerProtectMask {suite, hpKey, sample16} =
    if Word8Vector.length sample16 <> 16 then
      TlsError.raiseError (TlsError.InvalidConfig "QUIC header protection sample must be 16 bytes", "QUIC-HP", "sample must be 16 bytes")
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

  fun rotatePacketCipher {version, suite, secret, keepHpFrom} : packet_cipher =
    let
      val h = TlsTypes.suiteHash suite
      val alg = TlsTypes.suiteAead suite
      val kLen = CryptoAead.keyLen alg
      val prefix = if version = quicVersion2 then "quicv2 " else "quic "
      val key = tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "key", context = emptyBytes, length = kLen}
      val iv = tls13ExpandLabel {hash = h, secret = secret, label = prefix ^ "iv", context = emptyBytes, length = 12}
    in {
      aead = CryptoAead.prepare (alg, key),
      iv12 = iv,
      tagLen = CryptoAead.tagLen alg,
      hp = #hp keepHpFrom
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
      TlsError.raiseError (TlsError.InvalidConfig "QUIC HP sample must be 16 bytes", "QUIC-HP", "sample must be 16 bytes")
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
