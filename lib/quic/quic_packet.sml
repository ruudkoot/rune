(* QuicPacket: QUIC v1 and v2 long/short packet encoding, RFC 9000 Appendix A
   packet number reconstruction, RFC 9001 header protection + AEAD sealing and
   opening, coalesced datagram splitting, Version Negotiation, and Retry
   Integrity Tags (docs/plans/lib/http.md, M2).

   Implements: QUIC_PACKET *)
structure QuicPacket :> QUIC_PACKET =
struct
  datatype packet_type = Initial | ZeroRtt | Handshake | Retry | VersionNegotiation | Short

  type header_peek = {
    pktType : packet_type,
    version : Word32.word option,
    dcid : Word8Vector.vector,
    scid : Word8Vector.vector option,
    token : Word8Vector.vector option,
    pnOffset : int,
    payloadEnd : int
  }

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

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val aeadTagLen = 16

  fun longTypeCode (version : Word32.word, pt : packet_type) : int =
    if version = TlsQuic.quicVersion2 then
      (* RFC 9369 section 3.2 *)
      case pt of
        Retry => 0
      | Initial => 1
      | ZeroRtt => 2
      | Handshake => 3
      | _ => 1
    else
      (* RFC 9000 section 17.2 *)
      case pt of
        Initial => 0
      | ZeroRtt => 1
      | Handshake => 2
      | Retry => 3
      | _ => 0

  fun decodeLongType (version : Word32.word, code : int) : packet_type =
    if version = TlsQuic.quicVersion2 then
      case code of
        0 => Retry
      | 1 => Initial
      | 2 => ZeroRtt
      | _ => Handshake
    else
      case code of
        0 => Initial
      | 1 => ZeroRtt
      | 2 => Handshake
      | _ => Retry

  (* RFC 9000 Appendix A.2 *)
  fun encodePacketNumber {pn : IntInf.int, largestAcked : IntInf.int option} : Word32.word * int =
    let
      val numUnacked =
        case largestAcked of
          NONE => IntInf.+ (pn, i1)
        | SOME la => IntInf.- (pn, la)
      val pnLen =
        if IntInf.< (numUnacked, IntInf.fromInt 128) then 1
        else if IntInf.< (numUnacked, IntInf.fromInt 32768) then 2
        else if IntInf.< (numUnacked, IntInf.fromInt 8388608) then 3
        else 4
      val mask = Word32.- (Word32.<< (0w1, Word.fromInt (pnLen * 8)), 0w1)
      val trunc =
        if pnLen = 4 then Word32.fromLargeInt (IntInf.mod (pn, IntInf.<< (i1, 0w32)))
        else Word32.andb (Word32.fromLargeInt (IntInf.mod (pn, IntInf.<< (i1, 0w32))), mask)
    in (trunc, pnLen) end

  (* RFC 9000 Appendix A.3 *)
  fun reconstructPacketNumber {largestPn : IntInf.int, truncatedPn : Word32.word, pnLen : int} : IntInf.int =
    let
      val expectedPn = IntInf.+ (largestPn, i1)
      val pnNbits = Word.fromInt (pnLen * 8)
      val pnWin = IntInf.<< (i1, pnNbits)
      val pnHwin = IntInf.div (pnWin, i2)
      val pnMask = IntInf.- (pnWin, i1)
      val truncInf = Word32.toLargeInt truncatedPn
      val cand = IntInf.+ (IntInf.- (expectedPn, IntInf.mod (expectedPn, pnWin)), truncInf)
      val maxPn = IntInf.- (IntInf.<< (i1, 0w62), pnWin)
    in
      if IntInf.<= (cand, IntInf.- (expectedPn, pnHwin)) andalso IntInf.< (cand, maxPn) then
        IntInf.+ (cand, pnWin)
      else if IntInf.> (cand, IntInf.+ (expectedPn, pnHwin)) andalso IntInf.>= (cand, pnWin) then
        IntInf.- (cand, pnWin)
      else
        cand
    end

  fun sliceVec (v, off, len) =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  fun peekHeader {bytes : Word8Vector.vector, shortDcidLen : int} : header_peek option =
    let val total = Word8Vector.length bytes
    in
      if total < 1 then NONE
      else
        let val b0 = Word8.toInt (Word8Vector.sub (bytes, 0))
        in
          if b0 >= 128 then
            (* Long Header *)
            if total < 7 then NONE
            else
              let
                val ver = Binary.getU32BE (bytes, 1)
                val dcidLen = Word8.toInt (Word8Vector.sub (bytes, 5))
              in
                if dcidLen > QuicTypes.maxCidLen orelse 6 + dcidLen + 1 > total then NONE
                else
                  let
                    val dcid = sliceVec (bytes, 6, dcidLen)
                    val scidLenOff = 6 + dcidLen
                    val scidLen = Word8.toInt (Word8Vector.sub (bytes, scidLenOff))
                    val afterScid = scidLenOff + 1 + scidLen
                  in
                    if scidLen > QuicTypes.maxCidLen orelse afterScid > total then NONE
                    else
                      let val scid = sliceVec (bytes, scidLenOff + 1, scidLen)
                      in
                        if ver = 0w0 then
                          SOME {
                            pktType = VersionNegotiation, version = SOME 0w0,
                            dcid = dcid, scid = SOME scid, token = NONE,
                            pnOffset = afterScid, payloadEnd = total
                          }
                        else if (b0 div 64) mod 2 = 0 then
                          (* Fixed bit must be 1 for non-VN long headers *)
                          NONE
                        else
                          let val pt = decodeLongType (ver, (b0 div 16) mod 4)
                          in
                            case pt of
                              Retry =>
                                SOME {
                                  pktType = Retry, version = SOME ver,
                                  dcid = dcid, scid = SOME scid, token = NONE,
                                  pnOffset = afterScid, payloadEnd = total
                                }
                            | _ =>
                                (let
                                   val (tokOpt, lenOff) =
                                     case pt of
                                       Initial =>
                                         let
                                           val (tlenInf, p1) = QuicTypes.decodeVarInt (bytes, afterScid)
                                           val tlen = IntInf.toInt tlenInf
                                         in
                                           if p1 + tlen > total then raise Subscript
                                           else (SOME (sliceVec (bytes, p1, tlen)), p1 + tlen)
                                         end
                                     | _ => (NONE, afterScid)
                                   val (remLenInf, pnOff) = QuicTypes.decodeVarInt (bytes, lenOff)
                                   val remLen = IntInf.toInt remLenInf
                                 in
                                   if pnOff + remLen > total then NONE
                                   else
                                     SOME {
                                       pktType = pt, version = SOME ver,
                                       dcid = dcid, scid = SOME scid, token = tokOpt,
                                       pnOffset = pnOff, payloadEnd = pnOff + remLen
                                     }
                                 end handle _ => NONE)
                          end
                      end
                  end
              end
          else
            (* Short Header (1-RTT) *)
            if (b0 div 64) mod 2 = 0 orelse 1 + shortDcidLen >= total then NONE
            else
              SOME {
                pktType = Short, version = NONE,
                dcid = sliceVec (bytes, 1, shortDcidLen), scid = NONE, token = NONE,
                pnOffset = 1 + shortDcidLen, payloadEnd = total
              }
        end
    end

  fun splitCoalescedDatagram {datagram : Word8Vector.vector, shortDcidLen : int} : Word8Vector.vector list =
    let
      val total = Word8Vector.length datagram
      fun lp (off, acc) =
        if off >= total then List.rev acc
        else
          let val sub = Word8VectorSlice.vector (Word8VectorSlice.slice (datagram, off, NONE))
          in
            case peekHeader {bytes = sub, shortDcidLen = shortDcidLen} of
              NONE => List.rev acc
            | SOME hdr =>
                let
                  val pktLen = #payloadEnd hdr
                  val pkt = sliceVec (datagram, off, pktLen)
                in
                  case #pktType hdr of
                    Short => List.rev (pkt :: acc)
                  | Retry => List.rev (pkt :: acc)
                  | VersionNegotiation => List.rev (pkt :: acc)
                  | _ => lp (off + pktLen, pkt :: acc)
                end
          end
    in lp (0, []) end

  fun pushPn (buf : ByteBuf.t, trunc : Word32.word, pnLen : int) =
    let
      fun b shift = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (trunc, shift), 0wxFF)))
    in
      case pnLen of
        1 => ByteBuf.pushByte (buf, b 0w0)
      | 2 => (ByteBuf.pushByte (buf, b 0w8); ByteBuf.pushByte (buf, b 0w0))
      | 3 => (ByteBuf.pushByte (buf, b 0w16); ByteBuf.pushByte (buf, b 0w8); ByteBuf.pushByte (buf, b 0w0))
      | _ => ByteBuf.pushU32BE (buf, trunc)
    end

  fun sealProtectedPacket {
    cipher, pktType, version, dcid, scid, token, packetNumber, largestAcked,
    keyPhase, spinBit, payload, minTotalSize
  } : Word8Vector.vector =
    let
      val (truncPn, pnLen) = encodePacketNumber {pn = packetNumber, largestAcked = largestAcked}
      val isLong = (case pktType of Short => false | _ => true)
      (* Compute unprotected header prefix (without PN) to check minTotalSize padding *)
      val prefixBuf = ByteBuf.new 64
      val firstByte =
        if isLong then
          0xC0 + longTypeCode (version, pktType) * 16 + (pnLen - 1)
        else
          0x40 + (if spinBit then 0x20 else 0) + (if keyPhase then 0x04 else 0) + (pnLen - 1)
      val () = ByteBuf.pushByte (prefixBuf, Word8.fromInt firstByte)
      val () =
        if isLong then
          (ByteBuf.pushU32BE (prefixBuf, version);
           ByteBuf.pushByte (prefixBuf, Word8.fromInt (Word8Vector.length dcid));
           ByteBuf.pushBytes (prefixBuf, dcid);
           ByteBuf.pushByte (prefixBuf, Word8.fromInt (Word8Vector.length scid));
           ByteBuf.pushBytes (prefixBuf, scid);
           case pktType of
             Initial =>
               (QuicTypes.pushVarInt (prefixBuf, IntInf.fromInt (Word8Vector.length token));
                ByteBuf.pushBytes (prefixBuf, token))
           | _ => ())
        else
          ByteBuf.pushBytes (prefixBuf, dcid)

      (* Ensure payload is padded so:
         (1) pnLen + payloadLen + 16 >= 20 (for RFC 9001 HP 16-byte sample at pnOff + 4)
         (2) optional minTotalSize (e.g. 1200 bytes for client Initial!) is met. *)
      val baseLen = Word8Vector.length payload
      val minPayForSample = Int.max (0, 4 - pnLen)
      val hdrPrefixLen = ByteBuf.length prefixBuf
      val needPadForMin =
        case minTotalSize of
          NONE => 0
        | SOME target =>
            let
              (* Estimate length varint size (2 bytes for ~1200) *)
              val estLenField = if isLong then 2 else 0
              val curTot = hdrPrefixLen + estLenField + pnLen + baseLen + aeadTagLen
            in Int.max (0, target - curTot) end
      val padLen = Int.max (Int.max (0, minPayForSample - baseLen), needPadForMin)
      val finalPayload =
        if padLen = 0 then payload
        else Word8Vector.concat [payload, Word8Vector.tabulate (padLen, fn _ => 0w0)]

      val () =
        if isLong then
          QuicTypes.pushVarInt (prefixBuf, IntInf.fromInt (pnLen + Word8Vector.length finalPayload + aeadTagLen))
        else ()
      val pnOffset = ByteBuf.length prefixBuf
      val () = pushPn (prefixBuf, truncPn, pnLen)
      val header = ByteBuf.toVector prefixBuf

      val pnW64 = Word64.fromLargeInt packetNumber
      val ctAndTag = QuicCrypto.sealPacket (cipher, {
        packetNumber = pnW64,
        header = header,
        plaintext = finalPayload
      })

      (* Assemble packet array and apply RFC 9001 section 5.4 Header Protection *)
      val hdrLen = Word8Vector.length header
      val ctLen = Word8Vector.length ctAndTag
      val pktArr = Word8Array.array (hdrLen + ctLen, 0w0)
      val () = Word8Array.copyVec {src = header, dst = pktArr, di = 0}
      val () = Word8Array.copyVec {src = ctAndTag, dst = pktArr, di = hdrLen}
      val sampleOff = pnOffset + 4
      val sample16 = Word8ArraySlice.vector (Word8ArraySlice.slice (pktArr, sampleOff, SOME 16))
      val mask = QuicCrypto.packetHpMask (cipher, sample16)
      val m0 = Word8.andb (Word8Vector.sub (mask, 0), if isLong then 0wx0F else 0wx1F)
      val () = Word8Array.update (pktArr, 0, Word8.xorb (Word8Array.sub (pktArr, 0), m0))
      fun maskPn i =
        if i = pnLen then ()
        else
          (Word8Array.update (pktArr, pnOffset + i,
             Word8.xorb (Word8Array.sub (pktArr, pnOffset + i), Word8Vector.sub (mask, 1 + i)));
           maskPn (i + 1))
      val () = maskPn 0
    in Word8Array.vector pktArr end

  fun peekUnprotectedKeyPhase {
    cipher : QuicCrypto.packet_cipher,
    bytes : Word8Vector.vector,
    shortDcidLen : int
  } : bool option =
    case peekHeader {bytes = bytes, shortDcidLen = shortDcidLen} of
      SOME {pktType = Short, pnOffset, payloadEnd, ...} =>
        let val sampleOff = pnOffset + 4
        in
          if sampleOff + 16 > payloadEnd then NONE
          else
            let
              val sample16 = sliceVec (bytes, sampleOff, 16)
              val mask = QuicCrypto.packetHpMask (cipher, sample16)
              val m0 = Word8.andb (Word8Vector.sub (mask, 0), 0wx1F)
              val b0i = Word8.toInt (Word8.xorb (Word8Vector.sub (bytes, 0), m0))
              val reservedOk = (b0i div 8) mod 4 = 0
            in
              if reservedOk then SOME ((b0i div 4) mod 2 = 1)
              else NONE
            end
        end
    | _ => NONE

  fun openProtectedPacket {
    cipher : QuicCrypto.packet_cipher,
    bytes : Word8Vector.vector,
    shortDcidLen : int,
    largestPn : IntInf.int option
  } : opened_packet option =
    case peekHeader {bytes = bytes, shortDcidLen = shortDcidLen} of
      NONE => NONE
    | SOME hdr =>
        let
          val isLong = (case #pktType hdr of Short => false | _ => true)
          val pnOff = #pnOffset hdr
          val endOff = #payloadEnd hdr
          val sampleOff = pnOff + 4
        in
          case #pktType hdr of
            Retry => NONE
          | VersionNegotiation => NONE
          | _ =>
              if sampleOff + 16 > endOff then NONE
              else
                let
                  val sample16 = sliceVec (bytes, sampleOff, 16)
                  val mask = QuicCrypto.packetHpMask (cipher, sample16)
                  val m0 = Word8.andb (Word8Vector.sub (mask, 0), if isLong then 0wx0F else 0wx1F)
                  val b0 = Word8.xorb (Word8Vector.sub (bytes, 0), m0)
                  val b0i = Word8.toInt b0
                  (* Check reserved bits == 0 (RFC 9000 section 17.2 / 17.3.1) *)
                  val reservedOk =
                    if isLong then (b0i div 4) mod 4 = 0
                    else (b0i div 8) mod 4 = 0
                in
                  if not reservedOk then NONE
                  else
                    let
                      val pnLen = (b0i mod 4) + 1
                    in
                      if pnOff + pnLen + aeadTagLen > endOff then NONE
                      else
                        let
                          val hdrArr = Word8Array.array (pnOff + pnLen, 0w0)
                          val () = Word8Array.copyVec {src = sliceVec (bytes, 0, pnOff + pnLen), dst = hdrArr, di = 0}
                          val () = Word8Array.update (hdrArr, 0, b0)
                          fun unmaskPn (i, acc) =
                            if i = pnLen then acc
                            else
                              let val ub = Word8.xorb (Word8Vector.sub (bytes, pnOff + i), Word8Vector.sub (mask, 1 + i))
                              in
                                Word8Array.update (hdrArr, pnOff + i, ub);
                                unmaskPn (i + 1, Word32.orb (Word32.<< (acc, 0w8), Word32.fromInt (Word8.toInt ub)))
                              end
                          val truncPn = unmaskPn (0, 0w0)
                          val fullPn =
                            case largestPn of
                              NONE => Word32.toLargeInt truncPn
                            | SOME lp => reconstructPacketNumber {largestPn = lp, truncatedPn = truncPn, pnLen = pnLen}
                          val unprotHdr = Word8Array.vector hdrArr
                          val ctAndTag = sliceVec (bytes, pnOff + pnLen, endOff - (pnOff + pnLen))
                          val keyPhase = (not isLong) andalso ((b0i div 4) mod 2 = 1)
                          val spinBit = (not isLong) andalso ((b0i div 32) mod 2 = 1)
                        in
                          case QuicCrypto.openPacket (cipher, {
                            packetNumber = Word64.fromLargeInt fullPn,
                            header = unprotHdr,
                            ciphertextAndTag = ctAndTag
                          }) of
                            NONE => NONE
                          | SOME pt =>
                              SOME {
                                pktType = #pktType hdr,
                                version = #version hdr,
                                dcid = #dcid hdr,
                                scid = #scid hdr,
                                token = #token hdr,
                                packetNumber = fullPn,
                                keyPhase = keyPhase,
                                spinBit = spinBit,
                                payload = pt
                              }
                        end
                    end
                end
        end

  (* ---- Version Negotiation (RFC 9000 section 17.2.1) ---- *)

  fun encodeVersionNegotiation {dcid, scid, versions} =
    let
      val buf = ByteBuf.new (32 + length versions * 4)
      val () = ByteBuf.pushByte (buf, 0wx80)
      val () = ByteBuf.pushU32BE (buf, 0w0)
      val () = ByteBuf.pushByte (buf, Word8.fromInt (Word8Vector.length dcid))
      val () = ByteBuf.pushBytes (buf, dcid)
      val () = ByteBuf.pushByte (buf, Word8.fromInt (Word8Vector.length scid))
      val () = ByteBuf.pushBytes (buf, scid)
      val () = List.app (fn v => ByteBuf.pushU32BE (buf, v)) versions
    in ByteBuf.toVector buf end

  fun decodeVersionNegotiation bytes =
    case peekHeader {bytes = bytes, shortDcidLen = 0} of
      SOME {pktType = VersionNegotiation, dcid, scid = SOME scid, pnOffset, payloadEnd, ...} =>
        let
          val rem = payloadEnd - pnOffset
        in
          if rem < 4 orelse rem mod 4 <> 0 then NONE
          else
            let
              fun lp (off, acc) =
                if off >= payloadEnd then SOME {dcid = dcid, scid = scid, versions = List.rev acc}
                else lp (off + 4, Binary.getU32BE (bytes, off) :: acc)
            in lp (pnOffset, []) end
        end
    | _ => NONE

  (* ---- Retry + Integrity Tag (RFC 9001 section 5.8 / RFC 9369 section 3.3.3) ---- *)

  fun encodeRetry {version, dcid, scid, origDcid, token} =
    let
      val buf = ByteBuf.new (32 + Word8Vector.length token + 16)
      val b0 = 0xC0 + longTypeCode (version, Retry) * 16
      val () = ByteBuf.pushByte (buf, Word8.fromInt b0)
      val () = ByteBuf.pushU32BE (buf, version)
      val () = ByteBuf.pushByte (buf, Word8.fromInt (Word8Vector.length dcid))
      val () = ByteBuf.pushBytes (buf, dcid)
      val () = ByteBuf.pushByte (buf, Word8.fromInt (Word8Vector.length scid))
      val () = ByteBuf.pushBytes (buf, scid)
      val () = ByteBuf.pushBytes (buf, token)
      val withoutTag = ByteBuf.toVector buf
      val tag = QuicCrypto.retryIntegrityTag {
        version = version,
        origDcid = origDcid,
        retryPacketWithoutTag = withoutTag
      }
      val () = ByteBuf.pushBytes (buf, tag)
    in ByteBuf.toVector buf end

  fun verifyRetry {bytes, origDcid} =
    case peekHeader {bytes = bytes, shortDcidLen = 0} of
      SOME {pktType = Retry, version = SOME ver, dcid, scid = SOME scid, pnOffset, payloadEnd, ...} =>
        if payloadEnd - pnOffset < 16 then NONE
        else
          let
            val withoutTag = sliceVec (bytes, 0, payloadEnd - 16)
            val gotTag = sliceVec (bytes, payloadEnd - 16, 16)
            val expTag = QuicCrypto.retryIntegrityTag {
              version = ver,
              origDcid = origDcid,
              retryPacketWithoutTag = withoutTag
            }
          in
            if ConstantTime.equalBytes (gotTag, expTag) then
              SOME {
                version = ver,
                dcid = dcid,
                scid = scid,
                token = sliceVec (bytes, pnOffset, payloadEnd - 16 - pnOffset)
              }
            else NONE
          end
    | _ => NONE
end
