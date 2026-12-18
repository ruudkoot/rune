(* RFC 9001 (QUIC-TLS v1) and RFC 9369 (QUIC v2) Initial secrets, packet
   AEAD ciphers, header-protection masks, 1-RTT key updates, and Retry
   Integrity Tag computation.

   Area: Networking and protocols

   See also: `QUIC_PACKET`, `QUIC_CONN`, `TLS_QUIC` *)
signature QUIC_CRYPTO =
sig
  (* Pre-expanded QUIC per-encryption-level packet protection context (AEAD + header protection). *)
  type packet_cipher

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

  (* `headerProtectMask {suite, hpKey, sample16}` computes the 5-byte QUIC header-protection mask over 16-byte `sample16` using `Aes.encryptBlock` or `ChaCha20.block`.

     Example: `Word8Vector.length (QuicCrypto.headerProtectMask {suite = TlsTypes.Tls13Aes128GcmSha256, hpKey = Word8Vector.tabulate (16, fn _ => 0w0), sample16 = Word8Vector.tabulate (16, fn _ => 0w0)}) = 5` *)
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

  (* `rotatePacketCipher {version, suite, secret, keepHpFrom}` builds the next 1-RTT AEAD cipher while keeping header-protection `hp` constant per RFC 9001 section 6.1. *)
  val rotatePacketCipher : {
    version : Word32.word,
    suite : TlsTypes.cipher_suite,
    secret : Word8Vector.vector,
    keepHpFrom : packet_cipher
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
