(* Pure TLS 1.3 (RFC 8446 section 7) and TLS 1.2 (RFC 5246 section 5, RFC 7627
   Extended Master Secret, RFC 5705 Keying Material Exporter) key schedules and
   immutable streaming handshake transcripts.

   Area: Networking and protocols

   See also: `TLS_TYPES`, `TLS_RECORD`, `TLS_ENGINE`, `TLS_QUIC` *)
signature TLS_KEY_SCHEDULE =
sig
  (* Immutable running handshake transcript tracking both SHA-256 and SHA-384 in $O(1)$ space. *)
  type transcript

  (* Empty initial handshake transcript. *)
  val emptyTranscript : transcript

  (* `updateTranscript (tr, msgBytes)` appends a framed handshake message into `tr`. *)
  val updateTranscript : transcript * Word8Vector.vector -> transcript

  (* `transcriptHash (tr, hash)` computes the current transcript digest under `hash` (`CryptoHash.Sha256` or `CryptoHash.Sha384`). *)
  val transcriptHash : transcript * CryptoHash.alg -> Word8Vector.vector

  (* `replaceWithMessageHash (tr, hash)` applies RFC 8446 section 4.4.1 `HelloRetryRequest` `message_hash` compression. *)
  val replaceWithMessageHash : transcript * CryptoHash.alg -> transcript

  (* ---- TLS 1.3 Key Schedule (RFC 8446 sections 7.1-7.5) ---- *)

  (* `emptyHash hash` returns `Hash("")` for `hash`. *)
  val emptyHash : CryptoHash.alg -> Word8Vector.vector

  (* `earlySecret {hash, psk}` computes `HKDF-Extract(0, psk or 0)`. *)
  val earlySecret : {hash : CryptoHash.alg, psk : Word8Vector.vector option} -> Word8Vector.vector

  (* `binderKey {hash, earlySecret, external}` computes `Derive-Secret(earlySecret, "ext binder" | "res binder", "")`. *)
  val binderKey : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, external : bool} -> Word8Vector.vector

  (* `clientEarlyTrafficSecret {hash, earlySecret, chHash}` computes `Derive-Secret(earlySecret, "c e traffic", chHash)`. *)
  val clientEarlyTrafficSecret : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, chHash : Word8Vector.vector} -> Word8Vector.vector

  (* `earlyExporterMasterSecret {hash, earlySecret, chHash}` computes `Derive-Secret(earlySecret, "e exp master", chHash)`. *)
  val earlyExporterMasterSecret : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, chHash : Word8Vector.vector} -> Word8Vector.vector

  (* `handshakeSecret {hash, earlySecret, sharedSecret}` computes `HKDF-Extract(Derive-Secret(earlySecret, "derived", ""), sharedSecret)`. *)
  val handshakeSecret : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, sharedSecret : Word8Vector.vector} -> Word8Vector.vector

  (* `handshakeTrafficSecrets {hash, handshakeSecret, chToShHash}` returns `{client, server}` handshake traffic secrets. *)
  val handshakeTrafficSecrets : {
    hash : CryptoHash.alg,
    handshakeSecret : Word8Vector.vector,
    chToShHash : Word8Vector.vector
  } -> {client : Word8Vector.vector, server : Word8Vector.vector}

  (* `masterSecret {hash, handshakeSecret}` computes `HKDF-Extract(Derive-Secret(handshakeSecret, "derived", ""), 0)`. *)
  val masterSecret : {hash : CryptoHash.alg, handshakeSecret : Word8Vector.vector} -> Word8Vector.vector

  (* `appTrafficSecrets {hash, masterSecret, chToSfHash}` returns `{client, server, exporter}` application secrets. *)
  val appTrafficSecrets : {
    hash : CryptoHash.alg,
    masterSecret : Word8Vector.vector,
    chToSfHash : Word8Vector.vector
  } -> {client : Word8Vector.vector, server : Word8Vector.vector, exporter : Word8Vector.vector}

  (* `resumptionMasterSecret {hash, masterSecret, chToCfHash}` computes `Derive-Secret(masterSecret, "res master", chToCfHash)`. *)
  val resumptionMasterSecret : {hash : CryptoHash.alg, masterSecret : Word8Vector.vector, chToCfHash : Word8Vector.vector} -> Word8Vector.vector

  (* `resumptionPsk {hash, resumptionMaster, ticketNonce}` computes the per-ticket PSK (`"resumption"`). *)
  val resumptionPsk : {hash : CryptoHash.alg, resumptionMaster : Word8Vector.vector, ticketNonce : Word8Vector.vector} -> Word8Vector.vector

  (* `trafficKeyIv {suite, secret}` expands TLS 1.3 AEAD `{key, iv}` (`"key"`, `"iv"`). *)
  val trafficKeyIv : {suite : TlsTypes.cipher_suite, secret : Word8Vector.vector} -> {key : Word8Vector.vector, iv : Word8Vector.vector}

  (* `nextTrafficSecret {hash, secret}` rotates a TLS 1.3 application traffic secret (`"traffic upd"`). *)
  val nextTrafficSecret : {hash : CryptoHash.alg, secret : Word8Vector.vector} -> Word8Vector.vector

  (* `finishedKey {hash, baseKey}` computes `HKDF-Expand-Label(baseKey, "finished", "", Hash.length)`. *)
  val finishedKey : {hash : CryptoHash.alg, baseKey : Word8Vector.vector} -> Word8Vector.vector

  (* `finishedVerifyData {hash, finishedKey, transcriptHash}` computes `HMAC(finishedKey, transcriptHash)`. *)
  val finishedVerifyData : {hash : CryptoHash.alg, finishedKey : Word8Vector.vector, transcriptHash : Word8Vector.vector} -> Word8Vector.vector

  (* `certVerifyInput {isServer, transcriptHash}` constructs the exact RFC 8446 section 4.4.3 `CertificateVerify` signing input. *)
  val certVerifyInput : {isServer : bool, transcriptHash : Word8Vector.vector} -> Word8Vector.vector

  (* `exportKeyingMaterial13 spec` derives `length` bytes per RFC 8446 section 7.5 (`"exporter"`). *)
  val exportKeyingMaterial13 : {
    hash : CryptoHash.alg,
    exporterMaster : Word8Vector.vector,
    label : string,
    context : Word8Vector.vector,
    length : int
  } -> Word8Vector.vector

  (* ---- TLS 1.2 Key Schedule (RFC 5246 / RFC 7627 / RFC 5705) ---- *)

  (* `tls12MasterSecret spec` derives the 48-byte TLS 1.2 master secret (`"master secret"`). *)
  val tls12MasterSecret : {
    hash : CryptoHash.alg,
    preMaster : Word8Vector.vector,
    clientRandom : Word8Vector.vector,
    serverRandom : Word8Vector.vector
  } -> Word8Vector.vector

  (* `tls12ExtendedMasterSecret spec` derives the 48-byte RFC 7627 Extended Master Secret (`"extended master secret"`). *)
  val tls12ExtendedMasterSecret : {
    hash : CryptoHash.alg,
    preMaster : Word8Vector.vector,
    sessionHash : Word8Vector.vector
  } -> Word8Vector.vector

  (* `tls12KeyBlock spec` expands client/server AEAD keys and implicit IVs/salts (`"key expansion"`). *)
  val tls12KeyBlock : {
    suite : TlsTypes.cipher_suite,
    masterSecret : Word8Vector.vector,
    clientRandom : Word8Vector.vector,
    serverRandom : Word8Vector.vector
  } -> {
    clientKey : Word8Vector.vector,
    serverKey : Word8Vector.vector,
    clientIv : Word8Vector.vector,
    serverIv : Word8Vector.vector
  }

  (* `tls12VerifyData spec` derives the 12-byte TLS 1.2 `Finished` `verify_data`. *)
  val tls12VerifyData : {
    hash : CryptoHash.alg,
    masterSecret : Word8Vector.vector,
    isClient : bool,
    transcriptHash : Word8Vector.vector
  } -> Word8Vector.vector

  (* `exportKeyingMaterial12 spec` derives `length` bytes per RFC 5705. *)
  val exportKeyingMaterial12 : {
    hash : CryptoHash.alg,
    masterSecret : Word8Vector.vector,
    clientRandom : Word8Vector.vector,
    serverRandom : Word8Vector.vector,
    label : string,
    context : Word8Vector.vector option,
    length : int
  } -> Word8Vector.vector

  (* ---- Diagnostics ---- *)

  (* `formatKeyLogLine {label, clientRandom, secret}` formats one NSS `SSLKEYLOGFILE` line.

     Example: `String.isPrefix "CLIENT_RANDOM " (TlsKeySchedule.formatKeyLogLine {label = "CLIENT_RANDOM", clientRandom = Word8Vector.fromList [0w1], secret = Word8Vector.fromList [0w2]})` *)
  val formatKeyLogLine : {
    label : string,
    clientRandom : Word8Vector.vector,
    secret : Word8Vector.vector
  } -> string
end
