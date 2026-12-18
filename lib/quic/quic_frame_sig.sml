(* RFC 9000 section 19 and RFC 9221 QUIC frame codecs and packet-number-space
   legality checks.

   Area: Networking and protocols

   See also: `QUIC_TYPES`, `QUIC_PACKET`, `QUIC_CONN` *)
signature QUIC_FRAME =
sig
  (* QUIC packet number space (RFC 9000 section 12.3). *)
  datatype pn_space = InitialSpace | HandshakeSpace | AppSpace

  (* Additional ACK gap/range entry in an RFC 9000 `ACK` frame. *)
  datatype ack_range = AckRange of {gap : IntInf.int, length : IntInf.int}

  (* ECN counters carried by `ACK_ECN` (`0x03`) frames. *)
  datatype ecn_counts = EcnCounts of {ect0 : IntInf.int, ect1 : IntInf.int, ce : IntInf.int}

  (* All 21 RFC 9000 and RFC 9221 QUIC frames. *)
  datatype frame =
      Padding of int
    | Ping
    | Ack of {
        largest : IntInf.int,
        delay : IntInf.int,
        firstRange : IntInf.int,
        ranges : ack_range list,
        ecn : ecn_counts option
      }
    | ResetStream of {streamId : IntInf.int, appErrorCode : IntInf.int, finalSize : IntInf.int}
    | StopSending of {streamId : IntInf.int, appErrorCode : IntInf.int}
    | Crypto of {offset : IntInf.int, data : Word8Vector.vector}
    | NewToken of Word8Vector.vector
    | Stream of {streamId : IntInf.int, offset : IntInf.int, fin : bool, data : Word8Vector.vector}
    | MaxData of IntInf.int
    | MaxStreamData of {streamId : IntInf.int, maxData : IntInf.int}
    | MaxStreams of {bidi : bool, maxStreams : IntInf.int}
    | DataBlocked of IntInf.int
    | StreamDataBlocked of {streamId : IntInf.int, limit : IntInf.int}
    | StreamsBlocked of {bidi : bool, limit : IntInf.int}
    | NewConnectionId of {
        seqNum : IntInf.int,
        retirePriorTo : IntInf.int,
        cid : Word8Vector.vector,
        resetToken : Word8Vector.vector
      }
    | RetireConnectionId of IntInf.int
    | PathChallenge of Word8Vector.vector
    | PathResponse of Word8Vector.vector
    | ConnectionClose of {
        isApp : bool,
        errorCode : IntInf.int,
        frameType : IntInf.int option,
        reason : string
      }
    | HandshakeDone
    | Datagram of Word8Vector.vector

  (* `frameTypeId f` returns the RFC 9000 wire frame type identifier of `f`. *)
  val frameTypeId : frame -> IntInf.int

  (* `allowedInSpace (space, f)` returns `true` iff `f` is permitted in packet number space `space` per RFC 9000 Table 3. *)
  val allowedInSpace : pn_space * frame -> bool

  (* `isAckEliciting f` returns `true` iff `f` elicits an `ACK` (all frames except `Padding`, `Ack`, and `ConnectionClose`, RFC 9002 section 2). *)
  val isAckEliciting : frame -> bool

  (* `pushFrame (buf, f)` appends the wire encoding of `f` to `buf`. *)
  val pushFrame : ByteBuf.t * frame -> unit

  (* `encodeFrame f` encodes a single frame `f` to bytes. *)
  val encodeFrame : frame -> Word8Vector.vector

  (* `encodeFrames fs` encodes a list of frames `fs` contiguously. *)
  val encodeFrames : frame list -> Word8Vector.vector

  (* `decodeFrame (v, off)` decodes one frame starting at byte offset `off`, returning `(frame, nextOffset)`.

     Raises: `QuicTypes.QuicError` (`FRAME_ENCODING_ERROR`) on malformed or unknown frame types. *)
  val decodeFrame : Word8Vector.vector * int -> frame * int

  (* `decodeAllFrames (space, payload)` decodes all frames in a packet payload and enforces RFC 9000 Table 3 legality for `space`.

     Raises: `QuicTypes.QuicError` (`PROTOCOL_VIOLATION` or `FRAME_ENCODING_ERROR`) on illegal, empty, or malformed payloads. *)
  val decodeAllFrames : pn_space * Word8Vector.vector -> frame list
end
