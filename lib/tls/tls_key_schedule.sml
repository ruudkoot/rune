(* TlsKeySchedule: Pure TLS 1.3 (RFC 8446) and TLS 1.2 (RFC 5246/7627/5705)
   key schedules and O(1)-memory immutable dual-hash transcripts
   (docs/plans/lib/tls.md, M4).

   Implements: TLS_KEY_SCHEDULE *)
structure TlsKeySchedule :> TLS_KEY_SCHEDULE =
struct
  type transcript = {
    s256 : Sha256.context,
    s384 : Sha384.context
  }

  val emptyBytes = Word8Vector.fromList []
  val emptySha256 = Sha256.digestBytes emptyBytes
  val emptySha384 = Sha384.digestBytes emptyBytes
  val zeros32 = Word8Vector.tabulate (32, fn _ => 0w0)
  val zeros48 = Word8Vector.tabulate (48, fn _ => 0w0)

  val emptyTranscript : transcript = {
    s256 = Sha256.empty,
    s384 = Sha384.empty
  }

  fun updateTranscript ({s256, s384} : transcript, msg : Word8Vector.vector) : transcript = {
    s256 = Sha256.updateBytes (s256, msg),
    s384 = Sha384.updateBytes (s384, msg)
  }

  fun hashLen Kdf.KdfSha384 = 48
    | hashLen _ = 32

  fun hashBytes (Kdf.KdfSha384, v) = Sha384.digestBytes v
    | hashBytes (_, v) = Sha256.digestBytes v

  fun emptyHash Kdf.KdfSha384 = emptySha384
    | emptyHash _ = emptySha256

  fun zeroHash Kdf.KdfSha384 = zeros48
    | zeroHash _ = zeros32

  fun transcriptHash ({s256, s384} : transcript, h : Kdf.kdf_hash) : Word8Vector.vector =
    case h of
      Kdf.KdfSha384 => Sha384.finishBytes s384
    | _ => Sha256.finishBytes s256

  (* RFC 8446 section 4.4.1: synthetic handshake message_hash(254) || 00 00 len || Hash(CH1) *)
  fun replaceWithMessageHash (tr : transcript, h : Kdf.kdf_hash) : transcript =
    let
      val d = transcriptHash (tr, h)
      val hdr = Word8Vector.fromList [0w254, 0w0, 0w0, Word8.fromInt (Word8Vector.length d)]
      val synth = Word8Vector.concat [hdr, d]
    in updateTranscript (emptyTranscript, synth) end

  (* ---- TLS 1.3 Key Schedule ---- *)

  fun earlySecret {hash, psk} =
    let
      val ikm = case psk of SOME p => p | NONE => zeroHash hash
    in Kdf.tls13Extract {hash = hash, salt = zeroHash hash, ikm = ikm} end

  fun binderKey {hash, earlySecret, external} =
    Kdf.tls13DeriveSecret {
      hash = hash,
      secret = earlySecret,
      label = if external then "ext binder" else "res binder",
      transcriptHash = emptyHash hash
    }

  fun clientEarlyTrafficSecret {hash, earlySecret, chHash} =
    Kdf.tls13DeriveSecret {hash = hash, secret = earlySecret, label = "c e traffic", transcriptHash = chHash}

  fun earlyExporterMasterSecret {hash, earlySecret, chHash} =
    Kdf.tls13DeriveSecret {hash = hash, secret = earlySecret, label = "e exp master", transcriptHash = chHash}

  fun handshakeSecret {hash, earlySecret, sharedSecret} =
    let
      val derived = Kdf.tls13DeriveSecret {hash = hash, secret = earlySecret, label = "derived", transcriptHash = emptyHash hash}
    in Kdf.tls13Extract {hash = hash, salt = derived, ikm = sharedSecret} end

  fun handshakeTrafficSecrets {hash, handshakeSecret, chToShHash} = {
    client = Kdf.tls13DeriveSecret {hash = hash, secret = handshakeSecret, label = "c hs traffic", transcriptHash = chToShHash},
    server = Kdf.tls13DeriveSecret {hash = hash, secret = handshakeSecret, label = "s hs traffic", transcriptHash = chToShHash}
  }

  fun masterSecret {hash, handshakeSecret} =
    let
      val derived = Kdf.tls13DeriveSecret {hash = hash, secret = handshakeSecret, label = "derived", transcriptHash = emptyHash hash}
    in Kdf.tls13Extract {hash = hash, salt = derived, ikm = zeroHash hash} end

  fun appTrafficSecrets {hash, masterSecret, chToSfHash} = {
    client = Kdf.tls13DeriveSecret {hash = hash, secret = masterSecret, label = "c ap traffic", transcriptHash = chToSfHash},
    server = Kdf.tls13DeriveSecret {hash = hash, secret = masterSecret, label = "s ap traffic", transcriptHash = chToSfHash},
    exporter = Kdf.tls13DeriveSecret {hash = hash, secret = masterSecret, label = "exp master", transcriptHash = chToSfHash}
  }

  fun resumptionMasterSecret {hash, masterSecret, chToCfHash} =
    Kdf.tls13DeriveSecret {hash = hash, secret = masterSecret, label = "res master", transcriptHash = chToCfHash}

  fun resumptionPsk {hash, resumptionMaster, ticketNonce} =
    Kdf.tls13ExpandLabel {
      hash = hash, secret = resumptionMaster, label = "resumption",
      context = ticketNonce, length = hashLen hash
    }

  fun trafficKeyIv {suite, secret} =
    let
      val h = TlsTypes.suiteHash suite
      val kLen = CryptoAead.keyLen (TlsTypes.suiteAead suite)
    in {
      key = Kdf.tls13ExpandLabel {hash = h, secret = secret, label = "key", context = emptyBytes, length = kLen},
      iv = Kdf.tls13ExpandLabel {hash = h, secret = secret, label = "iv", context = emptyBytes, length = 12}
    } end

  fun nextTrafficSecret {hash, secret} =
    Kdf.tls13ExpandLabel {hash = hash, secret = secret, label = "traffic upd", context = emptyBytes, length = hashLen hash}

  fun finishedKey {hash, baseKey} =
    Kdf.tls13ExpandLabel {hash = hash, secret = baseKey, label = "finished", context = emptyBytes, length = hashLen hash}

  fun finishedVerifyData {hash, finishedKey, transcriptHash} =
    let
      val k = Byte.bytesToString finishedKey
      val m = Byte.bytesToString transcriptHash
    in
      Byte.stringToBytes (case hash of
        Kdf.KdfSha384 => HmacSha384.mac {key = k, message = m}
      | _ => HmacSha256.mac {key = k, message = m})
    end

  val spaces64 = Word8Vector.tabulate (64, fn _ => 0wx20)
  val serverCvCtx = Byte.stringToBytes "TLS 1.3, server CertificateVerify\000"
  val clientCvCtx = Byte.stringToBytes "TLS 1.3, client CertificateVerify\000"

  fun certVerifyInput {isServer, transcriptHash} =
    Word8Vector.concat [spaces64, if isServer then serverCvCtx else clientCvCtx, transcriptHash]

  fun exportKeyingMaterial13 {hash, exporterMaster, label, context, length} =
    let
      val derived = Kdf.tls13DeriveSecret {
        hash = hash, secret = exporterMaster, label = label, transcriptHash = emptyHash hash
      }
      val ctxHash = hashBytes (hash, context)
    in
      Kdf.tls13ExpandLabel {hash = hash, secret = derived, label = "exporter", context = ctxHash, length = length}
    end

  (* ---- TLS 1.2 Key Schedule ---- *)

  fun tls12MasterSecret {hash, preMaster, clientRandom, serverRandom} =
    Kdf.tls12Prf {
      hash = hash, secret = preMaster, label = "master secret",
      seed = Word8Vector.concat [clientRandom, serverRandom], length = 48
    }

  fun tls12ExtendedMasterSecret {hash, preMaster, sessionHash} =
    Kdf.tls12Prf {
      hash = hash, secret = preMaster, label = "extended master secret",
      seed = sessionHash, length = 48
    }

  fun tls12KeyBlock {suite, masterSecret, clientRandom, serverRandom} =
    let
      val h = TlsTypes.suiteHash suite
      val aead = TlsTypes.suiteAead suite
      val kLen = CryptoAead.keyLen aead
      val ivLen = case aead of CryptoAead.ChaCha20Poly1305 => 12 | _ => 4
      val raw = Kdf.tls12Prf {
        hash = h, secret = masterSecret, label = "key expansion",
        seed = Word8Vector.concat [serverRandom, clientRandom],
        length = 2 * (kLen + ivLen)
      }
      fun sl (off, len) = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, off, SOME len))
    in {
      clientKey = sl (0, kLen),
      serverKey = sl (kLen, kLen),
      clientIv = sl (2 * kLen, ivLen),
      serverIv = sl (2 * kLen + ivLen, ivLen)
    } end

  fun tls12VerifyData {hash, masterSecret, isClient, transcriptHash} =
    Kdf.tls12Prf {
      hash = hash, secret = masterSecret,
      label = if isClient then "client finished" else "server finished",
      seed = transcriptHash, length = 12
    }

  fun exportKeyingMaterial12 {hash, masterSecret, clientRandom, serverRandom, label, context, length} =
    let
      val seed =
        case context of
          NONE => Word8Vector.concat [clientRandom, serverRandom]
        | SOME ctx =>
            let val n = Word8Vector.length ctx
            in Word8Vector.concat [clientRandom, serverRandom, Word8Vector.fromList [Word8.fromInt (n div 256), Word8.fromInt (n mod 256)], ctx] end
    in
      Kdf.tls12Prf {hash = hash, secret = masterSecret, label = label, seed = seed, length = length}
    end

  fun formatKeyLogLine {label, clientRandom, secret} =
    label ^ " " ^ Hex.fromBytes (Byte.bytesToString clientRandom) ^ " " ^ Hex.fromBytes (Byte.bytesToString secret)
end
