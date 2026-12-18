(* RFC 9000, RFC 9001, and RFC 9369 QUIC v1/v2 packet headers, packet number
   encoding/reconstruction, AEAD + header protection sealing/opening, coalesced
   datagram splitting, Version Negotiation, and Retry Integrity Tags.

   Area: Networking and protocols

   See also: `QUIC_TYPES`, `QUIC_FRAME`, `TLS_QUIC` *)
signature QUIC_PACKET =
sig
  (* QUIC packet kind (RFC 9000 section 17 & RFC 9369 section 3.2). *)
  datatype packet_type = Initial | ZeroRtt | Handshake | Retry | VersionNegotiation | Short

  (* Unprotected header metadata peeked from a raw QUIC packet prior to decryption. *)
  type header_peek = {
    pktType : packet_type,
    version : Word32.word option,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector option,
    token : Word8Vector.vector option,
    pnOffset : int,
    payloadEnd : int
  }

  (* Decrypted and header-unprotected QUIC packet. *)
  type opened_packet = {
    pktType : packet_type,
    version : Word32.word option,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector option,
    token : Word8Vector.vector option,
    packetNumber : IntInf.int,
    keyPhase : bool,
    spinBit : bool,
    payload : Word8Vector.vector
  }

  (* `encodePacketNumber {pn, largestAcked}` computes minimal RFC 9000 Appendix A.2 `(truncatedPn, pnLen)` in `1..4` bytes. *)
  val encodePacketNumber : {pn : IntInf.int, largestAcked : IntInf.int option} -> Word32.word * int

  (* `reconstructPacketNumber {largestPn, truncatedPn, pnLen}` implements RFC 9000 Appendix A.3 packet number reconstruction.

     Example: `QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 0xa82f30ea, truncatedPn = 0wx9b32, pnLen = 2} = IntInf.fromInt 0xa82f9b32` *)
  val reconstructPacketNumber : {largestPn : IntInf.int, truncatedPn : Word32.word, pnLen : int} -> IntInf.int

  (* `peekHeader {bytes, shortDcidLen}` inspects the unprotected prefix of a QUIC packet to identify its type, version, DCID/SCID, and packet boundaries. *)
  val peekHeader : {bytes : Word8Vector.vector, shortDcidLen : int} -> header_peek option

  (* `splitCoalescedDatagram {datagram, shortDcidLen}` splits a UDP datagram containing one or more coalesced QUIC packets (RFC 9000 section 12.2). *)
  val splitCoalescedDatagram : {datagram : Word8Vector.vector, shortDcidLen : int} -> Word8Vector.vector list

  (* `sealProtectedPacket spec` constructs, AEAD-seals, and header-protects a QUIC v1 or v2 packet using pre-expanded `QuicCrypto.packet_cipher`. *)
  val sealProtectedPacket : {
    cipher : QuicCrypto.packet_cipher,
    pktType : packet_type,
    version : Word32.word,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector,
    token : Word8Vector.vector,
    packetNumber : IntInf.int,
    largestAcked : IntInf.int option,
    keyPhase : bool,
    spinBit : bool,
    payload : Word8Vector.vector,
    minTotalSize : int option
  } -> Word8Vector.vector

  (* `peekUnprotectedKeyPhase spec` unmasks the Short packet header's key-phase bit using `cipher` without running AEAD decryption. *)
  val peekUnprotectedKeyPhase : {
    cipher : QuicCrypto.packet_cipher,
    bytes : Word8Vector.vector,
    shortDcidLen : int
  } -> bool option

  (* `openProtectedPacket spec` removes RFC 9001 header protection, reconstructs the packet number, checks reserved bits, and AEAD-decrypts the payload. *)
  val openProtectedPacket : {
    cipher : QuicCrypto.packet_cipher,
    bytes : Word8Vector.vector,
    shortDcidLen : int,
    largestPn : IntInf.int option
  } -> opened_packet option

  (* `encodeVersionNegotiation {dcid, scid, versions}` encodes an RFC 9000 section 17.2.1 Version Negotiation packet. *)
  val encodeVersionNegotiation : {
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector,
    versions : Word32.word list
  } -> Word8Vector.vector

  (* `decodeVersionNegotiation bytes` decodes a Version Negotiation packet returning `{dcid, scid, versions}` or `NONE`. *)
  val decodeVersionNegotiation : Word8Vector.vector -> {
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector,
    versions : Word32.word list
  } option

  (* `encodeRetry {version, dcid, scid, origDcid, token}` encodes a QUIC v1 or v2 Retry packet with its RFC 9001 / RFC 9369 Retry Integrity Tag. *)
  val encodeRetry : {
    version : Word32.word,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector,
    origDcid : Word8Vector.vector,
    token : Word8Vector.vector
  } -> Word8Vector.vector

  (* `verifyRetry {bytes, origDcid}` parses a Retry packet and verifies its 16-byte Retry Integrity Tag in constant time. *)
  val verifyRetry : {
    bytes : Word8Vector.vector,
    origDcid : Word8Vector.vector
  } -> {
    version : Word32.word,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector,
    token : Word8Vector.vector
  } option
end
