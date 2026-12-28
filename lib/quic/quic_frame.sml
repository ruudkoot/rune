(* QuicFrame: RFC 9000 section 19 and RFC 9221 wire codecs and packet-number-space
   legality checks (docs/plans/lib/http.md, M2).

   Implements: QUIC_FRAME *)
structure QuicFrame :> QUIC_FRAME =
struct
  datatype pn_space = InitialSpace | HandshakeSpace | AppSpace
  datatype ack_range = AckRange of {gap : IntInf.int, length : IntInf.int}
  datatype ecn_counts = EcnCounts of {ect0 : IntInf.int, ect1 : IntInf.int, ce : IntInf.int}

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

  val i0 = IntInf.fromInt 0
  val maxAckRanges = 2048

  fun fail (code, ft, msg) =
    raise QuicTypes.QuicError {code = code, frameType = ft, message = msg}

  fun frameTypeId f =
    case f of
      Padding _ => IntInf.fromInt 0x00
    | Ping => IntInf.fromInt 0x01
    | Ack {ecn = NONE, ...} => IntInf.fromInt 0x02
    | Ack {ecn = SOME _, ...} => IntInf.fromInt 0x03
    | ResetStream _ => IntInf.fromInt 0x04
    | StopSending _ => IntInf.fromInt 0x05
    | Crypto _ => IntInf.fromInt 0x06
    | NewToken _ => IntInf.fromInt 0x07
    | Stream {offset, fin, ...} =>
        IntInf.fromInt (0x08 + 0x02 + (if IntInf.> (offset, i0) then 0x04 else 0) + (if fin then 0x01 else 0))
    | MaxData _ => IntInf.fromInt 0x10
    | MaxStreamData _ => IntInf.fromInt 0x11
    | MaxStreams {bidi = true, ...} => IntInf.fromInt 0x12
    | MaxStreams {bidi = false, ...} => IntInf.fromInt 0x13
    | DataBlocked _ => IntInf.fromInt 0x14
    | StreamDataBlocked _ => IntInf.fromInt 0x15
    | StreamsBlocked {bidi = true, ...} => IntInf.fromInt 0x16
    | StreamsBlocked {bidi = false, ...} => IntInf.fromInt 0x17
    | NewConnectionId _ => IntInf.fromInt 0x18
    | RetireConnectionId _ => IntInf.fromInt 0x19
    | PathChallenge _ => IntInf.fromInt 0x1a
    | PathResponse _ => IntInf.fromInt 0x1b
    | ConnectionClose {isApp = false, ...} => IntInf.fromInt 0x1c
    | ConnectionClose {isApp = true, ...} => IntInf.fromInt 0x1d
    | HandshakeDone => IntInf.fromInt 0x1e
    | Datagram _ => IntInf.fromInt 0x31

  fun allowedInSpace (space, f) =
    case space of
      AppSpace => true
    | _ =>
        (case f of
           Padding _ => true
         | Ping => true
         | Ack _ => true
         | Crypto _ => true
         | ConnectionClose {isApp = false, ...} => true
         | _ => false)

  fun isAckEliciting f =
    case f of
      Padding _ => false
    | Ack _ => false
    | ConnectionClose _ => false
    | _ => true

  fun pushFrame (buf : ByteBuf.t, f : frame) : unit =
    case f of
      Padding n =>
        let fun lp k = if k <= 0 then () else (ByteBuf.pushByte (buf, 0w0); lp (k - 1))
        in lp n end
    | Ping => ByteBuf.pushByte (buf, 0wx01)
    | Ack {largest, delay, firstRange, ranges, ecn} =>
        (ByteBuf.pushByte (buf, case ecn of NONE => 0wx02 | SOME _ => 0wx03);
         QuicTypes.pushVarInt (buf, largest);
         QuicTypes.pushVarInt (buf, delay);
         QuicTypes.pushVarInt (buf, IntInf.fromInt (length ranges));
         QuicTypes.pushVarInt (buf, firstRange);
         List.app (fn AckRange {gap, length = l} =>
           (QuicTypes.pushVarInt (buf, gap); QuicTypes.pushVarInt (buf, l))) ranges;
         case ecn of
           NONE => ()
         | SOME (EcnCounts {ect0, ect1, ce}) =>
             (QuicTypes.pushVarInt (buf, ect0);
              QuicTypes.pushVarInt (buf, ect1);
              QuicTypes.pushVarInt (buf, ce)))
    | ResetStream {streamId, appErrorCode, finalSize} =>
        (ByteBuf.pushByte (buf, 0wx04);
         QuicTypes.pushVarInt (buf, streamId);
         QuicTypes.pushVarInt (buf, appErrorCode);
         QuicTypes.pushVarInt (buf, finalSize))
    | StopSending {streamId, appErrorCode} =>
        (ByteBuf.pushByte (buf, 0wx05);
         QuicTypes.pushVarInt (buf, streamId);
         QuicTypes.pushVarInt (buf, appErrorCode))
    | Crypto {offset, data} =>
        (ByteBuf.pushByte (buf, 0wx06);
         QuicTypes.pushVarInt (buf, offset);
         QuicTypes.pushVarInt (buf, IntInf.fromInt (Word8Vector.length data));
         ByteBuf.pushBytes (buf, data))
    | NewToken tok =>
        (ByteBuf.pushByte (buf, 0wx07);
         QuicTypes.pushVarInt (buf, IntInf.fromInt (Word8Vector.length tok));
         ByteBuf.pushBytes (buf, tok))
    | Stream {streamId, offset, fin, data} =>
        let
          val hasOff = IntInf.> (offset, i0)
          val ft = 0x08 + 0x02 + (if hasOff then 0x04 else 0) + (if fin then 0x01 else 0)
        in
          ByteBuf.pushByte (buf, Word8.fromInt ft);
          QuicTypes.pushVarInt (buf, streamId);
          if hasOff then QuicTypes.pushVarInt (buf, offset) else ();
          QuicTypes.pushVarInt (buf, IntInf.fromInt (Word8Vector.length data));
          ByteBuf.pushBytes (buf, data)
        end
    | MaxData v => (ByteBuf.pushByte (buf, 0wx10); QuicTypes.pushVarInt (buf, v))
    | MaxStreamData {streamId, maxData} =>
        (ByteBuf.pushByte (buf, 0wx11); QuicTypes.pushVarInt (buf, streamId); QuicTypes.pushVarInt (buf, maxData))
    | MaxStreams {bidi, maxStreams} =>
        (ByteBuf.pushByte (buf, if bidi then 0wx12 else 0wx13); QuicTypes.pushVarInt (buf, maxStreams))
    | DataBlocked v => (ByteBuf.pushByte (buf, 0wx14); QuicTypes.pushVarInt (buf, v))
    | StreamDataBlocked {streamId, limit} =>
        (ByteBuf.pushByte (buf, 0wx15); QuicTypes.pushVarInt (buf, streamId); QuicTypes.pushVarInt (buf, limit))
    | StreamsBlocked {bidi, limit} =>
        (ByteBuf.pushByte (buf, if bidi then 0wx16 else 0wx17); QuicTypes.pushVarInt (buf, limit))
    | NewConnectionId {seqNum, retirePriorTo, cid, resetToken} =>
        (ByteBuf.pushByte (buf, 0wx18);
         QuicTypes.pushVarInt (buf, seqNum);
         QuicTypes.pushVarInt (buf, retirePriorTo);
         ByteBuf.pushByte (buf, Word8.fromInt (Word8Vector.length cid));
         ByteBuf.pushBytes (buf, cid);
         ByteBuf.pushBytes (buf, resetToken))
    | RetireConnectionId s => (ByteBuf.pushByte (buf, 0wx19); QuicTypes.pushVarInt (buf, s))
    | PathChallenge d => (ByteBuf.pushByte (buf, 0wx1a); ByteBuf.pushBytes (buf, d))
    | PathResponse d => (ByteBuf.pushByte (buf, 0wx1b); ByteBuf.pushBytes (buf, d))
    | ConnectionClose {isApp, errorCode, frameType, reason} =>
        let val rb = Byte.stringToBytes reason
        in
          ByteBuf.pushByte (buf, if isApp then 0wx1d else 0wx1c);
          QuicTypes.pushVarInt (buf, errorCode);
          if isApp then () else QuicTypes.pushVarInt (buf, Option.getOpt (frameType, i0));
          QuicTypes.pushVarInt (buf, IntInf.fromInt (Word8Vector.length rb));
          ByteBuf.pushBytes (buf, rb)
        end
    | HandshakeDone => ByteBuf.pushByte (buf, 0wx1e)
    | Datagram d =>
        (ByteBuf.pushByte (buf, 0wx31);
         QuicTypes.pushVarInt (buf, IntInf.fromInt (Word8Vector.length d));
         ByteBuf.pushBytes (buf, d))

  fun encodeFrame f =
    let val buf = ByteBuf.new 64
    in pushFrame (buf, f); ByteBuf.toVector buf end

  fun encodeFrames fs =
    let val buf = ByteBuf.new 128
    in List.app (fn f => pushFrame (buf, f)) fs; ByteBuf.toVector buf end

  fun takeBytes (v, off, n, ft) =
    if n < 0 orelse off < 0 orelse n > Word8Vector.length v - off then
      fail (QuicTypes.frameEncodingError, SOME ft, "truncated QUIC frame payload")
    else
      (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME n)), off + n)

  fun takeVarBytes (v, off, ft) =
    let
      val (lenInf, p1) = QuicTypes.decodeVarInt (v, off)
      val rem = Word8Vector.length v - p1
    in
      if IntInf.> (lenInf, IntInf.fromInt rem) then
        fail (QuicTypes.frameEncodingError, SOME ft, "frame byte length exceeds packet")
      else
        let val n = IntInf.toInt lenInf
        in (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1, SOME n)), p1 + n) end
    end

  fun decodeFrame (v : Word8Vector.vector, off : int) : frame * int =
    let
      val total = Word8Vector.length v
      val (ft, p0) = QuicTypes.decodeVarInt (v, off)
    in
      if ft = IntInf.fromInt 0x00 then
        let
          fun countPad i =
            if i < total andalso Word8Vector.sub (v, i) = 0w0 then countPad (i + 1) else i
          val endP = countPad p0
        in (Padding (endP - off), endP) end
      else if ft = IntInf.fromInt 0x01 then
        (Ping, p0)
      else if ft = IntInf.fromInt 0x02 orelse ft = IntInf.fromInt 0x03 then
        let
          val (largest, p1) = QuicTypes.decodeVarInt (v, p0)
          val (delay, p2) = QuicTypes.decodeVarInt (v, p1)
          val (rcInf, p3) = QuicTypes.decodeVarInt (v, p2)
          val () = if IntInf.> (rcInf, IntInf.fromInt maxAckRanges) then
                     fail (QuicTypes.frameEncodingError, SOME ft, "ACK range count exceeds safety bound")
                   else ()
          val rc = IntInf.toInt rcInf
          val (firstRange, p4) = QuicTypes.decodeVarInt (v, p3)
          val () = if IntInf.> (firstRange, largest) then
                     fail (QuicTypes.frameEncodingError, SOME ft, "ACK first range exceeds largest acknowledged")
                   else ()
          val smallest0 = IntInf.- (largest, firstRange)
          val i2 = IntInf.fromInt 2
          fun readRanges (0, p, _, acc) = (List.rev acc, p)
            | readRanges (k, p, prevSmallest, acc) =
                let
                  val (g, pa) = QuicTypes.decodeVarInt (v, p)
                  val (l, pb) = QuicTypes.decodeVarInt (v, pa)
                  val hi = IntInf.- (IntInf.- (prevSmallest, g), i2)
                  val () =
                    if IntInf.< (hi, i0) then
                      fail (QuicTypes.frameEncodingError, SOME ft, "ACK range gap underflows packet number 0")
                    else ()
                  val lo = IntInf.- (hi, l)
                  val () =
                    if IntInf.< (lo, i0) then
                      fail (QuicTypes.frameEncodingError, SOME ft, "ACK range length underflows packet number 0")
                    else ()
                in readRanges (k - 1, pb, lo, AckRange {gap = g, length = l} :: acc) end
          val (ranges, p5) = readRanges (rc, p4, smallest0, [])
          val (ecn, p6) =
            if ft = IntInf.fromInt 0x03 then
              let
                val (e0, pa) = QuicTypes.decodeVarInt (v, p5)
                val (e1, pb) = QuicTypes.decodeVarInt (v, pa)
                val (ce, pc) = QuicTypes.decodeVarInt (v, pb)
              in (SOME (EcnCounts {ect0 = e0, ect1 = e1, ce = ce}), pc) end
            else (NONE, p5)
        in (Ack {largest = largest, delay = delay, firstRange = firstRange, ranges = ranges, ecn = ecn}, p6) end
      else if ft = IntInf.fromInt 0x04 then
        let
          val (sid, p1) = QuicTypes.decodeVarInt (v, p0)
          val (ec, p2) = QuicTypes.decodeVarInt (v, p1)
          val (fs, p3) = QuicTypes.decodeVarInt (v, p2)
        in (ResetStream {streamId = sid, appErrorCode = ec, finalSize = fs}, p3) end
      else if ft = IntInf.fromInt 0x05 then
        let
          val (sid, p1) = QuicTypes.decodeVarInt (v, p0)
          val (ec, p2) = QuicTypes.decodeVarInt (v, p1)
        in (StopSending {streamId = sid, appErrorCode = ec}, p2) end
      else if ft = IntInf.fromInt 0x06 then
        let
          val (co, p1) = QuicTypes.decodeVarInt (v, p0)
          val (dat, p2) = takeVarBytes (v, p1, ft)
          val () =
            if IntInf.> (IntInf.+ (co, IntInf.fromInt (Word8Vector.length dat)), QuicTypes.maxVarInt) then
              fail (QuicTypes.frameEncodingError, SOME ft, "CRYPTO offset + length exceeds 2^62 - 1")
            else ()
        in (Crypto {offset = co, data = dat}, p2) end
      else if ft = IntInf.fromInt 0x07 then
        let
          val (tok, p1) = takeVarBytes (v, p0, ft)
          val () = if Word8Vector.length tok = 0 then
                     fail (QuicTypes.frameEncodingError, SOME ft, "NEW_TOKEN frame must be non-empty")
                   else ()
        in (NewToken tok, p1) end
      else if IntInf.>= (ft, IntInf.fromInt 0x08) andalso IntInf.<= (ft, IntInf.fromInt 0x0f) then
        let
          val flags = IntInf.toInt ft
          val hasOff = (flags div 4) mod 2 = 1
          val hasLen = (flags div 2) mod 2 = 1
          val fin = flags mod 2 = 1
          val (sid, p1) = QuicTypes.decodeVarInt (v, p0)
          val (so, p2) = if hasOff then QuicTypes.decodeVarInt (v, p1) else (i0, p1)
          val (dat, p3) =
            if hasLen then takeVarBytes (v, p2, ft)
            else (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p2, NONE)), total)
          val () =
            if IntInf.> (IntInf.+ (so, IntInf.fromInt (Word8Vector.length dat)), QuicTypes.maxVarInt) then
              fail (QuicTypes.frameEncodingError, SOME ft, "STREAM offset + length exceeds 2^62 - 1")
            else ()
        in (Stream {streamId = sid, offset = so, fin = fin, data = dat}, p3) end
      else if ft = IntInf.fromInt 0x10 then
        let val (md, p1) = QuicTypes.decodeVarInt (v, p0) in (MaxData md, p1) end
      else if ft = IntInf.fromInt 0x11 then
        let
          val (sid, p1) = QuicTypes.decodeVarInt (v, p0)
          val (md, p2) = QuicTypes.decodeVarInt (v, p1)
        in (MaxStreamData {streamId = sid, maxData = md}, p2) end
      else if ft = IntInf.fromInt 0x12 orelse ft = IntInf.fromInt 0x13 then
        let
          val (ms, p1) = QuicTypes.decodeVarInt (v, p0)
          val maxLim = IntInf.<< (IntInf.fromInt 1, 0w60)
          val () = if IntInf.> (ms, maxLim) then fail (QuicTypes.frameEncodingError, SOME ft, "MAX_STREAMS > 2^60") else ()
        in (MaxStreams {bidi = ft = IntInf.fromInt 0x12, maxStreams = ms}, p1) end
      else if ft = IntInf.fromInt 0x14 then
        let val (lim, p1) = QuicTypes.decodeVarInt (v, p0) in (DataBlocked lim, p1) end
      else if ft = IntInf.fromInt 0x15 then
        let
          val (sid, p1) = QuicTypes.decodeVarInt (v, p0)
          val (lim, p2) = QuicTypes.decodeVarInt (v, p1)
        in (StreamDataBlocked {streamId = sid, limit = lim}, p2) end
      else if ft = IntInf.fromInt 0x16 orelse ft = IntInf.fromInt 0x17 then
        let
          val (lim, p1) = QuicTypes.decodeVarInt (v, p0)
          val maxLim = IntInf.<< (IntInf.fromInt 1, 0w60)
          val () = if IntInf.> (lim, maxLim) then fail (QuicTypes.frameEncodingError, SOME ft, "STREAMS_BLOCKED > 2^60") else ()
        in (StreamsBlocked {bidi = ft = IntInf.fromInt 0x16, limit = lim}, p1) end
      else if ft = IntInf.fromInt 0x18 then
        let
          val (seq, p1) = QuicTypes.decodeVarInt (v, p0)
          val (ret, p2) = QuicTypes.decodeVarInt (v, p1)
          val () = if IntInf.> (ret, seq) then
                     fail (QuicTypes.frameEncodingError, SOME ft, "retire_prior_to > sequence_number")
                   else ()
          val () = if p2 >= total then fail (QuicTypes.frameEncodingError, SOME ft, "truncated NEW_CONNECTION_ID") else ()
          val clen = Word8.toInt (Word8Vector.sub (v, p2))
          val () = if clen < 1 orelse clen > QuicTypes.maxCidLen then
                     fail (QuicTypes.frameEncodingError, SOME ft, "invalid NEW_CONNECTION_ID length")
                   else ()
          val (cid, p3) = takeBytes (v, p2 + 1, clen, ft)
          val (tok, p4) = takeBytes (v, p3, 16, ft)
        in (NewConnectionId {seqNum = seq, retirePriorTo = ret, cid = cid, resetToken = tok}, p4) end
      else if ft = IntInf.fromInt 0x19 then
        let val (seq, p1) = QuicTypes.decodeVarInt (v, p0) in (RetireConnectionId seq, p1) end
      else if ft = IntInf.fromInt 0x1a then
        let val (d, p1) = takeBytes (v, p0, 8, ft) in (PathChallenge d, p1) end
      else if ft = IntInf.fromInt 0x1b then
        let val (d, p1) = takeBytes (v, p0, 8, ft) in (PathResponse d, p1) end
      else if ft = IntInf.fromInt 0x1c orelse ft = IntInf.fromInt 0x1d then
        let
          val isApp = (ft = IntInf.fromInt 0x1d)
          val (ec, p1) = QuicTypes.decodeVarInt (v, p0)
          val (ftOpt, p2) =
            if isApp then (NONE, p1)
            else let val (f, px) = QuicTypes.decodeVarInt (v, p1) in (SOME f, px) end
          val (rb, p3) = takeVarBytes (v, p2, ft)
        in (ConnectionClose {isApp = isApp, errorCode = ec, frameType = ftOpt, reason = Byte.bytesToString rb}, p3) end
      else if ft = IntInf.fromInt 0x1e then
        (HandshakeDone, p0)
      else if ft = IntInf.fromInt 0x30 then
        (Datagram (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p0, NONE))), total)
      else if ft = IntInf.fromInt 0x31 then
        let val (d, p1) = takeVarBytes (v, p0, ft) in (Datagram d, p1) end
      else
        fail (QuicTypes.frameEncodingError, SOME ft, "unknown QUIC frame type")
    end

  fun decodeAllFrames (space : pn_space, payload : Word8Vector.vector) : frame list =
    let
      val total = Word8Vector.length payload
      val () = if total = 0 then
                 fail (QuicTypes.protocolViolation, NONE, "empty QUIC packet payload")
               else ()
      fun lp (off, acc) =
        if off >= total then List.rev acc
        else
          let
            val (f, nxt) = decodeFrame (payload, off)
            val () = if not (allowedInSpace (space, f)) then
                       fail (QuicTypes.protocolViolation, SOME (frameTypeId f),
                             "QUIC frame not permitted in this packet number space")
                     else ()
          in lp (nxt, f :: acc) end
    in lp (0, []) end
end
