(* RFC 9001 (QUIC-TLS v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake engine over
   QUIC `CRYPTO` frames, plus Initial secret, packet key/IV, and AES/ChaCha20
   header-protection mask derivation for future HTTP/3 and QUIC stacks.

   Area: Protocols

   See also: `TLS_ENGINE`, `TLS_KEY_SCHEDULE`, `TLS_CONFIG` *)
signature TLS_QUIC =
sig
  (* QUIC packet number space / encryption level (RFC 9001 section 2.1). *)
  datatype enc_level = Initial | EarlyData | Handshake | Application

  (* Events produced by the sans-I/O QUIC-TLS handshake engine. *)
  datatype quic_event =
      CryptoData of enc_level * Word8Vector.vector
    | WriteSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | ReadSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | HandshakeComplete of TlsTypes.connection_info
    | Alert of TlsError.alert_description

  (* Mutable sans-I/O RFC 9001 QUIC-TLS handshake engine. *)
  type quic_engine

  (* QUIC version 1 wire identifier (`0x00000001`, RFC 9000 / RFC 9001). *)
  val quicVersion1 : Word32.word

  (* QUIC version 2 wire identifier (`0x6b3343cf`, RFC 9369). *)
  val quicVersion2 : Word32.word

  (* `newClient (cfg, {host, transportParams})` creates a QUIC-TLS client engine carrying `quic_transport_parameters` (`0x0039`). *)
  val newClient : TlsConfig.client_config * {host : string option, transportParams : Word8Vector.vector} -> quic_engine

  (* `newServer (cfg, {transportParams})` creates a QUIC-TLS server engine carrying `quic_transport_parameters` (`0x0039`). *)
  val newServer : TlsConfig.server_config * {transportParams : Word8Vector.vector} -> quic_engine

  (* `feedCrypto (q, level, slice)` feeds incoming QUIC `CRYPTO` frame bytes at encryption level `level`. *)
  val feedCrypto : quic_engine * enc_level * Word8VectorSlice.slice -> unit

  (* `pollEvents q` drains all queued `quic_event` values produced since the last poll. *)
  val pollEvents : quic_engine -> quic_event list

  (* `peerTransportParams q` returns the peer's raw `quic_transport_parameters` extension bytes once received. *)
  val peerTransportParams : quic_engine -> Word8Vector.vector option

  (* `connectionInfo q` returns `SOME info` once the QUIC-TLS handshake completes. *)
  val connectionInfo : quic_engine -> TlsTypes.connection_info option

  (* `exportKeyingMaterial (q, spec)` derives RFC 8446 section 7.5 exporter keying material once established. *)
  val exportKeyingMaterial : quic_engine * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector

  (* ---- RFC 9001 & RFC 9369 Key and Header-Protection Derivation ---- *)

  (* `deriveInitialSecrets {version, dcid}` derives `{clientInitialSecret, serverInitialSecret}` from destination connection ID `dcid` for QUIC v1 or v2. *)
  val deriveInitialSecrets : {version : Word32.word, dcid : Word8Vector.vector} -> {
    clientInitialSecret : Word8Vector.vector,
    serverInitialSecret : Word8Vector.vector
  }

  (* `derivePacketKeys {version, suite, secret}` derives QUIC packet `{key, iv, hp}` (`"quic key"`/`"quic iv"`/`"quic hp"`, or `"quicv2 ..."` for v2). *)
  val derivePacketKeys : {
    version : Word32.word,
    suite : TlsTypes.cipher_suite,
    secret : Word8Vector.vector
  } -> {
    key : Word8Vector.vector,
    iv : Word8Vector.vector,
    hp : Word8Vector.vector
  }

  (* Pre-expanded QUIC per-encryption-level packet protection context (AEAD + header protection). *)
  type packet_cipher

  (* `headerProtectMask {suite, hpKey, sample16}` computes the 5-byte QUIC header-protection mask over 16-byte `sample16` using `Aes.encryptBlock` or `ChaCha20.block`. *)
  val headerProtectMask : {
    suite : TlsTypes.cipher_suite,
    hpKey : Word8Vector.vector,
    sample16 : Word8Vector.vector
  } -> Word8Vector.vector

  (* `nextPacketSecret {version, suite, secret}` derives the next 1-RTT QUIC key-update secret (`"quic ku"` for v1, `"quicv2 ku"` for v2, RFC 9001 section 6.1). *)
  val nextPacketSecret : {
    version : Word32.word,
    suite : TlsTypes.cipher_suite,
    secret : Word8Vector.vector
  } -> Word8Vector.vector

  (* `retryIntegrityTag {version, origDcid, retryPacketWithoutTag}` computes the 16-byte RFC 9001 section 5.8 / RFC 9369 section 3.3.3 Retry Integrity Tag. *)
  val retryIntegrityTag : {
    version : Word32.word,
    origDcid : Word8Vector.vector,
    retryPacketWithoutTag : Word8Vector.vector
  } -> Word8Vector.vector

  (* `preparePacketCipher {version, suite, secret}` pre-expands packet AEAD (`CryptoAead.ctx`) and header-protection key schedules once per key phase. *)
  val preparePacketCipher : {
    version : Word32.word,
    suite : TlsTypes.cipher_suite,
    secret : Word8Vector.vector
  } -> packet_cipher

  (* `sealPacket (c, {packetNumber, header, plaintext})` encrypts and authenticates a QUIC packet payload returning `ciphertext || tag`. *)
  val sealPacket : packet_cipher * {
    packetNumber : Word64.word,
    header : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> Word8Vector.vector

  (* `openPacket (c, {packetNumber, header, ciphertextAndTag})` verifies the AEAD tag and decrypts a QUIC packet payload, returning `NONE` on failure. *)
  val openPacket : packet_cipher * {
    packetNumber : Word64.word,
    header : Word8Vector.vector,
    ciphertextAndTag : Word8Vector.vector
  } -> Word8Vector.vector option

  (* `packetHpMask (c, sample16)` computes the 5-byte QUIC header-protection mask using pre-expanded key schedules on `c`. *)
  val packetHpMask : packet_cipher * Word8Vector.vector -> Word8Vector.vector
end
