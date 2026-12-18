(* RFC 9000 core QUIC primitives: 62-bit variable-length integers, stream ID
   classification, transport error codes, and transport parameters (`0x0039`).

   Area: Networking and protocols

   See also: `QUIC_FRAME`, `QUIC_PACKET`, `QUIC_CONN` *)
signature QUIC_TYPES =
sig
  (* QUIC transport or protocol failure carrying the RFC 9000 wire error code, optional offending frame type, and human-readable diagnostic message. *)
  exception QuicError of {code : IntInf.int, frameType : IntInf.int option, message : string}

  (* QUIC 62-bit stream identifier (RFC 9000 section 2.1). *)
  type stream_id = IntInf.int

  (* Maximum representable QUIC variable-length integer (`2^62 - 1`). *)
  val maxVarInt : IntInf.int

  (* Maximum QUIC connection ID length in bytes (`20`, RFC 9000 section 17.2). *)
  val maxCidLen : int

  (* ---- RFC 9000 Section 20.1 Transport Error Codes ---- *)

  (* `NO_ERROR` (`0x00`): clean connection closure. *)
  val noError : IntInf.int

  (* `INTERNAL_ERROR` (`0x01`): implementation error. *)
  val internalError : IntInf.int

  (* `CONNECTION_REFUSED` (`0x02`): server refused connection. *)
  val connectionRefused : IntInf.int

  (* `FLOW_CONTROL_ERROR` (`0x03`): peer exceeded connection or stream flow-control limit. *)
  val flowControlError : IntInf.int

  (* `STREAM_LIMIT_ERROR` (`0x04`): peer exceeded advertised stream count limit. *)
  val streamLimitError : IntInf.int

  (* `STREAM_STATE_ERROR` (`0x05`): frame illegal for the stream's current state or direction. *)
  val streamStateError : IntInf.int

  (* `FINAL_SIZE_ERROR` (`0x06`): conflicting or exceeded stream final size. *)
  val finalSizeError : IntInf.int

  (* `FRAME_ENCODING_ERROR` (`0x07`): malformed QUIC frame encoding. *)
  val frameEncodingError : IntInf.int

  (* `TRANSPORT_PARAMETER_ERROR` (`0x08`): invalid or malformed QUIC transport parameter. *)
  val transportParameterError : IntInf.int

  (* `CONNECTION_ID_LIMIT_ERROR` (`0x09`): peer exceeded `active_connection_id_limit`. *)
  val connectionIdLimitError : IntInf.int

  (* `PROTOCOL_VIOLATION` (`0x0a`): generic QUIC protocol violation. *)
  val protocolViolation : IntInf.int

  (* `INVALID_TOKEN` (`0x0b`): invalid Retry or `NEW_TOKEN` token. *)
  val invalidToken : IntInf.int

  (* `APPLICATION_ERROR` (`0x0c`): application-layer error signaled via transport close. *)
  val applicationError : IntInf.int

  (* `CRYPTO_BUFFER_EXCEEDED` (`0x0d`): incoming `CRYPTO` reassembly buffer cap exceeded. *)
  val cryptoBufferExceeded : IntInf.int

  (* `KEY_UPDATE_ERROR` (`0x0e`): invalid key phase update. *)
  val keyUpdateError : IntInf.int

  (* `AEAD_LIMIT_REACHED` (`0x0f`): packet AEAD confidentiality or integrity limit reached. *)
  val aeadLimitReached : IntInf.int

  (* `NO_VIABLE_PATH` (`0x10`): no viable network path remains. *)
  val noViablePath : IntInf.int

  (* `cryptoError alertByte` constructs the RFC 9001 `CRYPTO_ERROR` transport error code (`0x0100 + alertByte`). *)
  val cryptoError : Word8.word -> IntInf.int

  (* ---- RFC 9000 Section 16 Variable-Length Integers ---- *)

  (* `varIntSize n` returns the encoded byte length (`1`, `2`, `4`, or `8`) for `n` in `[0, maxVarInt]`.

     Raises: `QuicError` (`INTERNAL_ERROR`) if `n < 0` or `n > maxVarInt`. *)
  val varIntSize : IntInf.int -> int

  (* `pushVarInt (buf, n)` appends the RFC 9000 variable-length encoding of `n` to `buf`. *)
  val pushVarInt : ByteBuf.t * IntInf.int -> unit

  (* `encodeVarInt n` encodes `n` as a 1-, 2-, 4-, or 8-byte RFC 9000 variable-length integer.

     Example: `QuicTypes.encodeVarInt (IntInf.fromInt 15293) = Word8Vector.fromList [0wx7b, 0wxbd]` *)
  val encodeVarInt : IntInf.int -> Word8Vector.vector

  (* `decodeVarInt (v, off)` decodes an RFC 9000 variable-length integer starting at byte offset `off`, returning `(value, nextOffset)`.

     Raises: `QuicError` (`FRAME_ENCODING_ERROR`) if truncated. *)
  val decodeVarInt : Word8Vector.vector * int -> IntInf.int * int

  (* ---- RFC 9000 Section 2.1 Stream IDs ---- *)

  (* `isClientInitiated sid` is `true` iff bit 0 of `sid` is 0 (client-initiated stream).

     Example: `QuicTypes.isClientInitiated (IntInf.fromInt 0) = true` *)
  val isClientInitiated : stream_id -> bool

  (* `isServerInitiated sid` is `true` iff bit 0 of `sid` is 1 (server-initiated stream).

     Example: `QuicTypes.isServerInitiated (IntInf.fromInt 1) = true` *)
  val isServerInitiated : stream_id -> bool

  (* `isBidi sid` is `true` iff bit 1 of `sid` is 0 (bidirectional stream).

     Example: `QuicTypes.isBidi (IntInf.fromInt 4) = true` *)
  val isBidi : stream_id -> bool

  (* `isUni sid` is `true` iff bit 1 of `sid` is 1 (unidirectional stream).

     Example: `QuicTypes.isUni (IntInf.fromInt 2) = true` *)
  val isUni : stream_id -> bool

  (* `makeStreamId {client, bidi, seq}` builds the RFC 9000 stream ID for 0-based sequence number `seq`.

     Example: `QuicTypes.makeStreamId {client = true, bidi = false, seq = IntInf.fromInt 1} = IntInf.fromInt 6` *)
  val makeStreamId : {client : bool, bidi : bool, seq : IntInf.int} -> stream_id

  (* ---- RFC 9000 Section 18 & RFC 9221 Transport Parameters ---- *)

  (* Decoded or configured QUIC transport parameters carried in TLS extension `0x0039`. *)
  type transport_params = {
    originalDcid : Word8Vector.vector option,
    maxIdleTimeoutMs : IntInf.int,
    statelessResetToken : Word8Vector.vector option,
    maxUdpPayloadSize : int,
    initialMaxData : IntInf.int,
    initialMaxStreamDataBidiLocal : IntInf.int,
    initialMaxStreamDataBidiRemote : IntInf.int,
    initialMaxStreamDataUni : IntInf.int,
    initialMaxStreamsBidi : IntInf.int,
    initialMaxStreamsUni : IntInf.int,
    ackDelayExponent : int,
    maxAckDelayMs : int,
    disableActiveMigration : bool,
    activeConnectionIdLimit : int,
    initialSourceCid : Word8Vector.vector option,
    retrySourceCid : Word8Vector.vector option,
    maxDatagramFrameSize : IntInf.int option
  }

  (* Safe default QUIC transport parameters (30 s idle timeout, 1 MiB connection window, 256 KiB stream window, 100 streams, datagrams enabled). *)
  val defaultTransportParams : transport_params

  (* `encodeTransportParams tp` encodes `tp` into raw RFC 9000 section 18 wire bytes for TLS extension `0x0039`. *)
  val encodeTransportParams : transport_params -> Word8Vector.vector

  (* `decodeTransportParams {isServerParams, bytes}` decodes and validates RFC 9000 transport parameters.

     Rejects duplicate IDs, client-forbidden server-only parameters, and out-of-range values.

     Raises: `QuicError` (`TRANSPORT_PARAMETER_ERROR`) on malformed or illegal parameters. *)
  val decodeTransportParams : {isServerParams : bool, bytes : Word8Vector.vector} -> transport_params
end
