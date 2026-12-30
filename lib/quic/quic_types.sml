(* QuicTypes: RFC 9000 variable-length integers, stream ID helpers, transport
   error codes, and transport parameter wire codecs (docs/plans/lib/http.md, M2).

   Implements: QUIC_TYPES *)
structure QuicTypes :> QUIC_TYPES =
struct
  exception QuicError of {code : IntInf.int, frameType : IntInf.int option, message : string}

  type stream_id = IntInf.int

  val maxCidLen = 20

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val i4 = IntInf.fromInt 4
  val lim1 = IntInf.fromInt 63
  val lim2 = IntInf.fromInt 16383
  val lim4 = IntInf.fromInt 1073741823
  val maxVarInt = IntInf.- (IntInf.<< (i1, 0w62), i1)

  val noError                  = IntInf.fromInt 0x00
  val internalError            = IntInf.fromInt 0x01
  val connectionRefused        = IntInf.fromInt 0x02
  val flowControlError         = IntInf.fromInt 0x03
  val streamLimitError         = IntInf.fromInt 0x04
  val streamStateError         = IntInf.fromInt 0x05
  val finalSizeError           = IntInf.fromInt 0x06
  val frameEncodingError       = IntInf.fromInt 0x07
  val transportParameterError  = IntInf.fromInt 0x08
  val connectionIdLimitError   = IntInf.fromInt 0x09
  val protocolViolation        = IntInf.fromInt 0x0a
  val invalidToken             = IntInf.fromInt 0x0b
  val applicationError         = IntInf.fromInt 0x0c
  val cryptoBufferExceeded     = IntInf.fromInt 0x0d
  val keyUpdateError           = IntInf.fromInt 0x0e
  val aeadLimitReached         = IntInf.fromInt 0x0f
  val noViablePath             = IntInf.fromInt 0x10

  fun cryptoError (b : Word8.word) : IntInf.int =
    IntInf.fromInt (0x0100 + Word8.toInt b)

  fun fail (code, msg) = raise QuicError {code = code, frameType = NONE, message = msg}

  (* ---- RFC 9000 Section 16 Variable-Length Integers ---- *)

  fun varIntSize (n : IntInf.int) : int =
    if IntInf.< (n, i0) orelse IntInf.> (n, maxVarInt) then
      fail (internalError, "QUIC varint out of 62-bit range")
    else if IntInf.<= (n, lim1) then 1
    else if IntInf.<= (n, lim2) then 2
    else if IntInf.<= (n, lim4) then 4
    else 8

  fun pushVarInt (buf : ByteBuf.t, n : IntInf.int) : unit =
    if IntInf.< (n, i0) orelse IntInf.> (n, maxVarInt) then
      fail (internalError, "QUIC varint out of 62-bit range")
    else if IntInf.<= (n, lim1) then
      ByteBuf.pushByte (buf, Word8.fromInt (IntInf.toInt n))
    else if IntInf.<= (n, lim2) then
      let val v = IntInf.toInt n
      in
        ByteBuf.pushByte (buf, Word8.fromInt (0x40 + (v div 256)));
        ByteBuf.pushByte (buf, Word8.fromInt (v mod 256))
      end
    else if IntInf.<= (n, lim4) then
      let val w = Word32.orb (0wx80000000, Word32.fromLargeInt n)
      in ByteBuf.pushU32BE (buf, w) end
    else
      let val w = IntInf.orb (IntInf.<< (IntInf.fromInt 3, 0w62), n)
      in ByteBuf.pushU64BE (buf, w) end

  fun encodeVarInt (n : IntInf.int) : Word8Vector.vector =
    let val buf = ByteBuf.new 8
    in pushVarInt (buf, n); ByteBuf.toVector buf end

  fun decodeVarInt (v : Word8Vector.vector, off : int) : IntInf.int * int =
    let val len = Word8Vector.length v
    in
      if off < 0 orelse off >= len then
        fail (frameEncodingError, "truncated QUIC varint")
      else
        let
          val rem = len - off
          val b0 = Word8.toInt (Word8Vector.sub (v, off))
          val tag = b0 div 64
          val lo = b0 mod 64
        in
          case tag of
            0 => (IntInf.fromInt lo, off + 1)
          | 1 =>
              if rem < 2 then fail (frameEncodingError, "truncated 2-byte QUIC varint")
              else
                let val b1 = Word8.toInt (Word8Vector.sub (v, off + 1))
                in (IntInf.fromInt (lo * 256 + b1), off + 2) end
          | 2 =>
              if rem < 4 then fail (frameEncodingError, "truncated 4-byte QUIC varint")
              else
                let
                  val w = Word32.andb (Binary.getU32BE (v, off), 0wx3FFFFFFF)
                in (Word32.toLargeInt w, off + 4) end
          | _ =>
              if rem < 8 then fail (frameEncodingError, "truncated 8-byte QUIC varint")
              else
                let
                  val w = IntInf.andb (Binary.getU64BE (v, off), maxVarInt)
                in (w, off + 8) end
        end
    end

  (* ---- Stream IDs ---- *)

  fun isClientInitiated (sid : stream_id) : bool = IntInf.mod (sid, i2) = i0
  fun isServerInitiated (sid : stream_id) : bool = IntInf.mod (sid, i2) = i1
  fun isBidi (sid : stream_id) : bool = IntInf.mod (IntInf.div (sid, i2), i2) = i0
  fun isUni (sid : stream_id) : bool = IntInf.mod (IntInf.div (sid, i2), i2) = i1

  val maxStreamSeq = IntInf.<< (i1, 0w60)

  fun makeStreamId {client : bool, bidi : bool, seq : IntInf.int} : stream_id =
    if IntInf.< (seq, i0) orelse IntInf.>= (seq, maxStreamSeq) then
      fail (internalError, "QUIC stream sequence out of 60-bit range")
    else
      let
        val bits = (if client then 0 else 1) + (if bidi then 0 else 2)
      in IntInf.+ (IntInf.* (seq, i4), IntInf.fromInt bits) end

  (* ---- RFC 9000 Section 18 & RFC 9221 Transport Parameters ---- *)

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

  val defaultTransportParams : transport_params = {
    originalDcid = NONE,
    maxIdleTimeoutMs = IntInf.fromInt 30000,
    statelessResetToken = NONE,
    maxUdpPayloadSize = 65527,
    initialMaxData = IntInf.fromInt 1048576,
    initialMaxStreamDataBidiLocal = IntInf.fromInt 262144,
    initialMaxStreamDataBidiRemote = IntInf.fromInt 262144,
    initialMaxStreamDataUni = IntInf.fromInt 262144,
    initialMaxStreamsBidi = IntInf.fromInt 100,
    initialMaxStreamsUni = IntInf.fromInt 100,
    ackDelayExponent = 3,
    maxAckDelayMs = 25,
    disableActiveMigration = false,
    activeConnectionIdLimit = 4,
    initialSourceCid = NONE,
    retrySourceCid = NONE,
    maxDatagramFrameSize = SOME (IntInf.fromInt 65536)
  }

  fun pushParamBytes (buf, id, bytes) =
    (pushVarInt (buf, IntInf.fromInt id);
     pushVarInt (buf, IntInf.fromInt (Word8Vector.length bytes));
     ByteBuf.pushBytes (buf, bytes))

  fun pushParamVarInt (buf, id, v) =
    let val enc = encodeVarInt v
    in pushParamBytes (buf, id, enc) end

  fun encodeTransportParams (tp : transport_params) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
      val () = case #originalDcid tp of SOME c => pushParamBytes (buf, 0x00, c) | NONE => ()
      val () = if IntInf.> (#maxIdleTimeoutMs tp, i0) then pushParamVarInt (buf, 0x01, #maxIdleTimeoutMs tp) else ()
      val () = case #statelessResetToken tp of SOME t => pushParamBytes (buf, 0x02, t) | NONE => ()
      val () = if #maxUdpPayloadSize tp <> 65527 then pushParamVarInt (buf, 0x03, IntInf.fromInt (#maxUdpPayloadSize tp)) else ()
      val () = if IntInf.> (#initialMaxData tp, i0) then pushParamVarInt (buf, 0x04, #initialMaxData tp) else ()
      val () = if IntInf.> (#initialMaxStreamDataBidiLocal tp, i0) then pushParamVarInt (buf, 0x05, #initialMaxStreamDataBidiLocal tp) else ()
      val () = if IntInf.> (#initialMaxStreamDataBidiRemote tp, i0) then pushParamVarInt (buf, 0x06, #initialMaxStreamDataBidiRemote tp) else ()
      val () = if IntInf.> (#initialMaxStreamDataUni tp, i0) then pushParamVarInt (buf, 0x07, #initialMaxStreamDataUni tp) else ()
      val () = if IntInf.> (#initialMaxStreamsBidi tp, i0) then pushParamVarInt (buf, 0x08, #initialMaxStreamsBidi tp) else ()
      val () = if IntInf.> (#initialMaxStreamsUni tp, i0) then pushParamVarInt (buf, 0x09, #initialMaxStreamsUni tp) else ()
      val () = if #ackDelayExponent tp <> 3 then pushParamVarInt (buf, 0x0a, IntInf.fromInt (#ackDelayExponent tp)) else ()
      val () = if #maxAckDelayMs tp <> 25 then pushParamVarInt (buf, 0x0b, IntInf.fromInt (#maxAckDelayMs tp)) else ()
      val () = if #disableActiveMigration tp then pushParamBytes (buf, 0x0c, Word8Vector.fromList []) else ()
      val () = if #activeConnectionIdLimit tp <> 2 then pushParamVarInt (buf, 0x0e, IntInf.fromInt (#activeConnectionIdLimit tp)) else ()
      val () = case #initialSourceCid tp of SOME c => pushParamBytes (buf, 0x0f, c) | NONE => ()
      val () = case #retrySourceCid tp of SOME c => pushParamBytes (buf, 0x10, c) | NONE => ()
      val () = case #maxDatagramFrameSize tp of SOME m => pushParamVarInt (buf, 0x20, m) | NONE => ()
    in ByteBuf.toVector buf end

  fun decodeExactVarInt (v : Word8Vector.vector, off : int, plen : int) : IntInf.int =
    let
      val (x, nxt) = decodeVarInt (v, off)
        handle QuicError _ => fail (transportParameterError, "malformed integer transport parameter")
    in
      if nxt <> off + plen then
        fail (transportParameterError, "trailing bytes in integer transport parameter")
      else x
    end

  fun sliceBytes (v, off, len) =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  val maxTransportParams = 1024

  fun decodeTransportParams {isServerParams : bool, bytes : Word8Vector.vector} : transport_params =
    let
      val total = Word8Vector.length bytes
      val seen = ref StringSet.empty
      val countRef = ref 0
      fun markSeen id =
        let val k = IntInf.toString id
        in
          if !countRef >= maxTransportParams then
            fail (transportParameterError, "too many QUIC transport parameters")
          else if StringSet.member (!seen, k) then
            fail (transportParameterError, "duplicate QUIC transport parameter")
          else
            (countRef := !countRef + 1;
             seen := StringSet.add (!seen, k))
        end

      val originalDcid = ref (NONE : Word8Vector.vector option)
      val maxIdleTimeoutMs = ref i0
      val statelessResetToken = ref (NONE : Word8Vector.vector option)
      val maxUdpPayloadSize = ref 65527
      val initialMaxData = ref i0
      val initialMaxStreamDataBidiLocal = ref i0
      val initialMaxStreamDataBidiRemote = ref i0
      val initialMaxStreamDataUni = ref i0
      val initialMaxStreamsBidi = ref i0
      val initialMaxStreamsUni = ref i0
      val ackDelayExponent = ref 3
      val maxAckDelayMs = ref 25
      val disableActiveMigration = ref false
      val activeConnectionIdLimit = ref 2
      val initialSourceCid = ref (NONE : Word8Vector.vector option)
      val retrySourceCid = ref (NONE : Word8Vector.vector option)
      val maxDatagramFrameSize = ref (NONE : IntInf.int option)

      val maxStreamsCap = IntInf.<< (i1, 0w60)

      fun loop off =
        if off = total then ()
        else
          let
            val (pid, p1) = decodeVarInt (bytes, off)
              handle QuicError _ => fail (transportParameterError, "truncated transport parameter ID")
            val (plenInf, p2) = decodeVarInt (bytes, p1)
              handle QuicError _ => fail (transportParameterError, "truncated transport parameter length")
            val () = if IntInf.> (plenInf, IntInf.fromInt (total - p2)) then
                       fail (transportParameterError, "transport parameter length exceeds buffer")
                     else ()
            val plen = IntInf.toInt plenInf
            val () = markSeen pid
            val () =
              if pid = IntInf.fromInt 0x00 then
                (if not isServerParams then fail (transportParameterError, "client sent original_destination_connection_id")
                 else if plen > maxCidLen then fail (transportParameterError, "original_destination_connection_id too long")
                 else originalDcid := SOME (sliceBytes (bytes, p2, plen)))
              else if pid = IntInf.fromInt 0x01 then
                maxIdleTimeoutMs := decodeExactVarInt (bytes, p2, plen)
              else if pid = IntInf.fromInt 0x02 then
                (if not isServerParams then fail (transportParameterError, "client sent stateless_reset_token")
                 else if plen <> 16 then fail (transportParameterError, "stateless_reset_token must be 16 bytes")
                 else statelessResetToken := SOME (sliceBytes (bytes, p2, plen)))
              else if pid = IntInf.fromInt 0x03 then
                let val x = decodeExactVarInt (bytes, p2, plen)
                in
                  if IntInf.< (x, IntInf.fromInt 1200) then
                    fail (transportParameterError, "max_udp_payload_size < 1200")
                  else maxUdpPayloadSize := (if IntInf.> (x, IntInf.fromInt 65527) then 65527 else IntInf.toInt x)
                end
              else if pid = IntInf.fromInt 0x04 then
                initialMaxData := decodeExactVarInt (bytes, p2, plen)
              else if pid = IntInf.fromInt 0x05 then
                initialMaxStreamDataBidiLocal := decodeExactVarInt (bytes, p2, plen)
              else if pid = IntInf.fromInt 0x06 then
                initialMaxStreamDataBidiRemote := decodeExactVarInt (bytes, p2, plen)
              else if pid = IntInf.fromInt 0x07 then
                initialMaxStreamDataUni := decodeExactVarInt (bytes, p2, plen)
              else if pid = IntInf.fromInt 0x08 then
                let val x = decodeExactVarInt (bytes, p2, plen)
                in if IntInf.> (x, maxStreamsCap) then fail (transportParameterError, "initial_max_streams_bidi > 2^60")
                   else initialMaxStreamsBidi := x end
              else if pid = IntInf.fromInt 0x09 then
                let val x = decodeExactVarInt (bytes, p2, plen)
                in if IntInf.> (x, maxStreamsCap) then fail (transportParameterError, "initial_max_streams_uni > 2^60")
                   else initialMaxStreamsUni := x end
              else if pid = IntInf.fromInt 0x0a then
                let val x = decodeExactVarInt (bytes, p2, plen)
                in if IntInf.> (x, IntInf.fromInt 20) then fail (transportParameterError, "ack_delay_exponent > 20")
                   else ackDelayExponent := IntInf.toInt x end
              else if pid = IntInf.fromInt 0x0b then
                let val x = decodeExactVarInt (bytes, p2, plen)
                in if IntInf.>= (x, IntInf.fromInt 16384) then fail (transportParameterError, "max_ack_delay >= 16384")
                   else maxAckDelayMs := IntInf.toInt x end
              else if pid = IntInf.fromInt 0x0c then
                if plen <> 0 then fail (transportParameterError, "disable_active_migration must be empty")
                else disableActiveMigration := true
              else if pid = IntInf.fromInt 0x0d then
                if not isServerParams then fail (transportParameterError, "client sent preferred_address")
                else if plen < 41 then fail (transportParameterError, "preferred_address too short")
                else
                  let val cidLen = Word8.toInt (Word8Vector.sub (bytes, p2 + 24))
                  in
                    if cidLen > maxCidLen orelse 41 + cidLen <> plen then
                      fail (transportParameterError, "malformed preferred_address length")
                    else ()
                  end
              else if pid = IntInf.fromInt 0x0e then
                let val x = decodeExactVarInt (bytes, p2, plen)
                in if IntInf.< (x, i2) then fail (transportParameterError, "active_connection_id_limit < 2")
                   else activeConnectionIdLimit := (if IntInf.> (x, IntInf.fromInt 64) then 64 else IntInf.toInt x) end
              else if pid = IntInf.fromInt 0x0f then
                if plen > maxCidLen then fail (transportParameterError, "initial_source_connection_id too long")
                else initialSourceCid := SOME (sliceBytes (bytes, p2, plen))
              else if pid = IntInf.fromInt 0x10 then
                (if not isServerParams then fail (transportParameterError, "client sent retry_source_connection_id")
                 else if plen > maxCidLen then fail (transportParameterError, "retry_source_connection_id too long")
                 else retrySourceCid := SOME (sliceBytes (bytes, p2, plen)))
              else if pid = IntInf.fromInt 0x20 then
                maxDatagramFrameSize := SOME (decodeExactVarInt (bytes, p2, plen))
              else
                (* RFC 9000 section 18.1: ignore unknown transport parameters *)
                ()
          in loop (p2 + plen) end
      val () = loop 0
    in
      {
        originalDcid = !originalDcid,
        maxIdleTimeoutMs = !maxIdleTimeoutMs,
        statelessResetToken = !statelessResetToken,
        maxUdpPayloadSize = !maxUdpPayloadSize,
        initialMaxData = !initialMaxData,
        initialMaxStreamDataBidiLocal = !initialMaxStreamDataBidiLocal,
        initialMaxStreamDataBidiRemote = !initialMaxStreamDataBidiRemote,
        initialMaxStreamDataUni = !initialMaxStreamDataUni,
        initialMaxStreamsBidi = !initialMaxStreamsBidi,
        initialMaxStreamsUni = !initialMaxStreamsUni,
        ackDelayExponent = !ackDelayExponent,
        maxAckDelayMs = !maxAckDelayMs,
        disableActiveMigration = !disableActiveMigration,
        activeConnectionIdLimit = !activeConnectionIdLimit,
        initialSourceCid = !initialSourceCid,
        retrySourceCid = !retrySourceCid,
        maxDatagramFrameSize = !maxDatagramFrameSize
      }
    end
end
