(* Internal RFC 9639 section 9 complete frame & subframe decoder and
   compression-level 0..8 Levinson-Durbin LPC / stereo / Rice / Rice2 encoder
   for lib/flac (docs/plans/lib/flac.md, M3-M4). *)
structure FlacFrame =
struct
  structure B =
  struct
    exception BitEof = BitReader.BitEof
    exception BitFormat of string

    type reader = {br : BitReader.t, start : int}
    type writer = BitWriter.t

    fun newReader (v : Word8Vector.vector, start : int, len : int) : reader =
      let
        val n = Word8Vector.length v
        val s = Int.min (n, Int.max (0, start))
        val l = Int.min (n - s, Int.max (0, len))
      in
        {br = BitReader.fromSlice (BitReader.MsbFirst, Word8VectorSlice.slice (v, s, SOME l)), start = s}
      end

    fun byteOffset ({br, start} : reader) : int =
      start + (BitReader.bitPosition br div 8)

    fun bitOffset ({br, ...} : reader) : int =
      BitReader.bitPosition br

    fun alignToByte ({br, ...} : reader) : unit = BitReader.alignToByte br

    fun readByteAligned ({br, ...} : reader) : Word8.word =
      Word8.fromInt (Word32.toInt (BitReader.readBits (br, 8)))

    fun readBitsU ({br, ...} : reader, n : int) : int =
      if n <= 0 then 0 else Word32.toInt (BitReader.readBits (br, n))

    fun readBitsUInf ({br, ...} : reader, n : int) : IntInf.int =
      if n <= 0 then IntInf.fromInt 0 else Word64.toLargeInt (BitReader.readBits64 (br, n))

    fun readBitsS ({br, ...} : reader, n : int) : int =
      IntInf.toInt (BitReader.readSigned (br, n))

    fun readBitsSInf ({br, ...} : reader, n : int) : IntInf.int =
      BitReader.readSigned (br, n)

    fun readUnary ({br, ...} : reader) : int =
      let
        val maxZeros = 1048576
        fun lp acc =
          if acc > maxZeros then raise BitFormat "unary Rice quotient exceeded bound"
          else if BitReader.readBit br <> 0 then acc
          else lp (acc + 1)
      in lp 0 end

    fun readUtf8U64 (r : reader) : IntInf.int =
      let
        val b0 = Word8.toInt (readByteAligned r)
        fun readCont (rem, acc : IntInf.int) =
          if rem <= 0 then acc
          else
            let val b = Word8.toInt (readByteAligned r)
            in
              if b < 0x80 orelse b >= 0xC0 then raise BitFormat "invalid UTF-8 continuation byte in frame header"
              else readCont (rem - 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 64), IntInf.fromInt (b - 0x80)))
            end
      in
        if b0 < 0x80 then IntInf.fromInt b0
        else if b0 >= 0xC0 andalso b0 < 0xE0 then readCont (1, IntInf.fromInt (b0 - 0xC0))
        else if b0 >= 0xE0 andalso b0 < 0xF0 then readCont (2, IntInf.fromInt (b0 - 0xE0))
        else if b0 >= 0xF0 andalso b0 < 0xF8 then readCont (3, IntInf.fromInt (b0 - 0xF0))
        else if b0 >= 0xF8 andalso b0 < 0xFC then readCont (4, IntInf.fromInt (b0 - 0xF8))
        else if b0 >= 0xFC andalso b0 < 0xFE then readCont (5, IntInf.fromInt (b0 - 0xFC))
        else if b0 = 0xFE then readCont (6, IntInf.fromInt 0)
        else raise BitFormat "invalid UTF-8 leading byte in frame header"
      end

    fun zigzagDecode (u : int) : int =
      if u mod 2 = 0 then u div 2 else ~(u div 2) - 1

    fun zigzagDecodeInf (u : IntInf.int) : IntInf.int =
      let val (q, r) = IntInf.quotRem (u, IntInf.fromInt 2)
      in if r = IntInf.fromInt 0 then q else IntInf.- (IntInf.~ q, IntInf.fromInt 1) end

    fun zigzagEncodeInf (s : IntInf.int) : IntInf.int =
      if IntInf.>= (s, IntInf.fromInt 0) then IntInf.* (s, IntInf.fromInt 2)
      else IntInf.- (IntInf.* (IntInf.~ s, IntInf.fromInt 2), IntInf.fromInt 1)

    fun newWriter (cap : int) : writer = BitWriter.new (BitReader.MsbFirst, cap)

    fun writeBitsU (w : writer, n : int, v : int) : unit =
      if n <= 0 then () else BitWriter.writeBits (w, n, Word32.fromInt v)

    fun writeBitsUInf (w : writer, n : int, v : IntInf.int) : unit =
      if n <= 0 then () else BitWriter.writeBits64 (w, n, Word64.fromLargeInt v)

    fun writeBitsS (w : writer, n : int, v : int) : unit =
      if n <= 0 then () else BitWriter.writeBits (w, n, Word32.fromInt v)

    fun writeBitsSInf (w : writer, n : int, v : IntInf.int) : unit =
      if n <= 0 then () else BitWriter.writeBits64 (w, n, Word64.fromLargeInt v)

    fun writeUnary (w : writer, zeros : int) : unit =
      let
        fun emitZ k =
          if k <= 0 then BitWriter.writeBit (w, 1)
          else if k >= 32 then (BitWriter.writeBits (w, 32, 0w0); emitZ (k - 32))
          else (BitWriter.writeBits (w, k, 0w0); BitWriter.writeBit (w, 1))
      in emitZ zeros end

    fun padToByte (w : writer) : unit = BitWriter.alignToByte w

    val mask6Inf : IntInf.int = IntInf.fromInt 63

    fun writeUtf8U64 (w : writer, n0 : IntInf.int) : unit =
      let
        val n = IntInf.max (IntInf.fromInt 0, n0)
        fun pushB b = writeBitsU (w, 8, b)
        fun emitRest (k, v) =
          if k <= 0 then ()
          else
            let
              val sh = Word.fromInt ((k - 1) * 6)
              val d = IntInf.toInt (IntInf.andb (IntInf.~>> (v, sh), mask6Inf))
            in pushB (0x80 + d); emitRest (k - 1, v) end
      in
        if IntInf.< (n, IntInf.fromInt 0x80) then pushB (IntInf.toInt n)
        else if IntInf.< (n, IntInf.fromInt 0x800) then
          (pushB (0xC0 + IntInf.toInt (IntInf.~>> (n, 0w6))); emitRest (1, n))
        else if IntInf.< (n, IntInf.fromInt 0x10000) then
          (pushB (0xE0 + IntInf.toInt (IntInf.~>> (n, 0w12))); emitRest (2, n))
        else if IntInf.< (n, IntInf.fromInt 0x200000) then
          (pushB (0xF0 + IntInf.toInt (IntInf.~>> (n, 0w18))); emitRest (3, n))
        else if IntInf.< (n, IntInf.fromInt 0x4000000) then
          (pushB (0xF8 + IntInf.toInt (IntInf.~>> (n, 0w24))); emitRest (4, n))
        else if IntInf.< (n, IntInf.<< (IntInf.fromInt 1, 0w31)) then
          (pushB (0xFC + IntInf.toInt (IntInf.~>> (n, 0w30))); emitRest (5, n))
        else
          (pushB 0xFE; emitRest (6, n))
      end

    fun toVector (w : writer) : Word8Vector.vector = BitWriter.finish w
  end

  exception FrameError of string
  exception FrameLimit of string

  type decode_limits = {
    maxBlockSize : int,
    maxChannels : int,
    maxSampleRate : int,
    expectedChannels : int,
    expectedBps : int,
    strict : bool
  }

  datatype stereo_mode =
      Indep of int
    | LeftSide
    | RightSide
    | MidSide

  type frame_header = {
    variableBlockSize : bool,
    blockSize : int,
    sampleRate : int,
    channelMode : stereo_mode,
    channels : int,
    bitsPerSample : int,
    codedNumber : IntInf.int,
    headerBytes : int
  }

  type decoded_frame = {
    header : frame_header,
    (* Unshifted signed samples in [-2^(bps-1), 2^(bps-1)-1], channels x blockSize *)
    samples : IntInf.int array vector,
    nextOffset : int
  }

  (* ---- Frame Header Decoding (RFC 9639 section 9.1) ---- *)

  fun decodeSampleRateCode (code : int, siRate : int) : int =
    case code of
      0 => siRate
    | 1 => 88200
    | 2 => 176400
    | 3 => 192000
    | 4 => 8000
    | 5 => 16000
    | 6 => 22050
    | 7 => 24000
    | 8 => 32000
    | 9 => 44100
    | 10 => 48000
    | 11 => 96000
    | _ => 0

  fun decodeBpsCode (code : int, siBps : int) : int =
    case code of
      0 => siBps
    | 1 => 8
    | 2 => 12
    | 4 => 16
    | 5 => 20
    | 6 => 24
    | 7 => 32
    | _ => raise FrameError "reserved sample size code 3 in frame header"

  fun parseFrameHeader (v : Word8Vector.vector, start : int, si : FlacMeta.stream_info, strict : bool) : frame_header * B.reader =
    let
      val n = Word8Vector.length v
      val () = if start + 6 > n then raise FrameError "truncated FLAC frame header" else ()
      val r = B.newReader (v, start, n - start)
      val sync = B.readBitsU (r, 14)
      val () = if sync <> 0x3FFE then raise FrameError "missing FLAC frame sync code 0x3FFE" else ()
      val res0 = B.readBitsU (r, 1)
      val () = if res0 <> 0 then raise FrameError "non-zero reserved bit in FLAC frame header" else ()
      val varBs = (B.readBitsU (r, 1) = 1)
      val bsCode = B.readBitsU (r, 4)
      val srCode = B.readBitsU (r, 4)
      val chCode = B.readBitsU (r, 4)
      val bpsCode = B.readBitsU (r, 3)
      val res1 = B.readBitsU (r, 1)
      val () = if res1 <> 0 then raise FrameError "non-zero reserved bit at bit 31 of frame header" else ()

      val () = if bsCode = 0 then raise FrameError "reserved blocksize code 0" else ()
      val () = if srCode = 15 then raise FrameError "forbidden sample rate code 15" else ()
      val (chMode, channels) =
        if chCode <= 7 then (Indep (chCode + 1), chCode + 1)
        else if chCode = 8 then (LeftSide, 2)
        else if chCode = 9 then (RightSide, 2)
        else if chCode = 10 then (MidSide, 2)
        else raise FrameError "reserved channel assignment code"
      val bps = decodeBpsCode (bpsCode, #bitsPerSample si)
      val () = if bps < 4 orelse bps > 32 then raise FrameError "bitsPerSample outside 4..32" else ()

      val codedNum = B.readUtf8U64 r
      val () =
        if strict andalso not varBs andalso IntInf.>= (codedNum, IntInf.<< (IntInf.fromInt 1, 0w31)) then
          raise FrameError "fixed-blocksize frame number exceeds 31 bits"
        else ()

      val blockSize =
        if bsCode = 1 then 192
        else if bsCode >= 2 andalso bsCode <= 5 then 576 * Word.toInt (Word.<< (0w1, Word.fromInt (bsCode - 2)))
        else if bsCode = 6 then B.readBitsU (r, 8) + 1
        else if bsCode = 7 then B.readBitsU (r, 16) + 1
        else 256 * Word.toInt (Word.<< (0w1, Word.fromInt (bsCode - 8)))
      val () = if blockSize > 65535 then raise FrameError "forbidden FLAC blocksize 65536" else ()

      val sampleRate =
        if srCode <= 11 then decodeSampleRateCode (srCode, #sampleRate si)
        else if srCode = 12 then B.readBitsU (r, 8) * 1000
        else if srCode = 13 then B.readBitsU (r, 16)
        else B.readBitsU (r, 16) * 10

      val () = if sampleRate < 1 then raise FrameError "zero sampleRate in frame header" else ()
      val hdrEndNoCrc = B.byteOffset r
      val storedCrc8 = B.readByteAligned r
      val calcCrc8 = Crc8.computeSlice (Word8VectorSlice.slice (v, start, SOME (hdrEndNoCrc - start)))
      val () =
        if strict andalso calcCrc8 <> storedCrc8 then
          raise FrameError "FLAC frame header CRC-8 mismatch"
        else ()
    in
      ({
        variableBlockSize = varBs,
        blockSize = blockSize,
        sampleRate = sampleRate,
        channelMode = chMode,
        channels = channels,
        bitsPerSample = bps,
        codedNumber = codedNum,
        headerBytes = B.byteOffset r - start
      }, r)
    end

  (* ---- Subframe Residual & Predictor Decoding (RFC 9639 section 9.2) ---- *)

  val maxUInf : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w53)

  fun decodeResidualInf (r : B.reader, blockSize : int, order : int, out : IntInf.int array) : unit =
    let
      val method = B.readBitsU (r, 2)
      val (paramBits, escape) =
        case method of
          0 => (4, 15)
        | 1 => (5, 31)
        | _ => raise FrameError "reserved residual coding method"
      val partOrder = B.readBitsU (r, 4)
      val numParts = Word.toInt (Word.<< (0w1, Word.fromInt partOrder))
      val () =
        if numParts <= 0 orelse blockSize mod numParts <> 0 then
          raise FrameError "blockSize not divisible by Rice partition count"
        else ()
      val partSize = blockSize div numParts
      val () = if partSize < order then raise FrameError "Rice partition smaller than predictor order" else ()

      fun lpPart (p, idx) =
        if p >= numParts then ()
        else
          let
            val nSamp = if p = 0 then partSize - order else partSize
            val k = B.readBitsU (r, paramBits)
          in
            if k = escape then
              let
                val rawBits = B.readBitsU (r, 5)
                fun lpRaw i =
                  if i >= nSamp then ()
                  else
                    let val sv = if rawBits = 0 then IntInf.fromInt 0 else B.readBitsSInf (r, rawBits)
                    in Array.update (out, idx + i, sv); lpRaw (i + 1) end
              in lpRaw 0; lpPart (p + 1, idx + nSamp) end
            else
              let
                val kw = Word.fromInt k
                val maxQInf = IntInf.~>> (maxUInf, kw)
                fun lpRice i =
                  if i >= nSamp then ()
                  else
                    let
                      val q = IntInf.fromInt (B.readUnary r)
                      val () = if IntInf.> (q, maxQInf) then raise FrameError "Rice residual out of range" else ()
                      val rem = B.readBitsUInf (r, k)
                      val u = IntInf.+ (IntInf.<< (q, kw), rem)
                    in Array.update (out, idx + i, B.zigzagDecodeInf u); lpRice (i + 1) end
              in lpRice 0; lpPart (p + 1, idx + nSamp) end
          end
    in lpPart (0, order) end

  (* Fast Int path for <= 25-bit subframes where 63-bit tagged Int cannot overflow *)
  val hasFast63 = Option.getOpt (Int.precision, 31) >= 60
  val maxUFast : int = if hasFast63 then IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w45)) else 0

  fun decodeResidualFast (r : B.reader, blockSize : int, order : int, out : int array) : unit =
    let
      val method = B.readBitsU (r, 2)
      val (paramBits, escape) =
        case method of
          0 => (4, 15)
        | 1 => (5, 31)
        | _ => raise FrameError "reserved residual coding method"
      val partOrder = B.readBitsU (r, 4)
      val numParts = Word.toInt (Word.<< (0w1, Word.fromInt partOrder))
      val () =
        if numParts <= 0 orelse blockSize mod numParts <> 0 then
          raise FrameError "blockSize not divisible by Rice partition count"
        else ()
      val partSize = blockSize div numParts
      val () = if partSize < order then raise FrameError "Rice partition smaller than predictor order" else ()

      fun lpPart (p, idx) =
        if p >= numParts then ()
        else
          let
            val nSamp = if p = 0 then partSize - order else partSize
            val k = B.readBitsU (r, paramBits)
          in
            if k = escape then
              let
                val rawBits = B.readBitsU (r, 5)
                fun lpRaw i =
                  if i >= nSamp then ()
                  else
                    let val sv = if rawBits = 0 then 0 else IntInf.toInt (B.readBitsSInf (r, rawBits))
                    in Array.update (out, idx + i, sv); lpRaw (i + 1) end
              in lpRaw 0; lpPart (p + 1, idx + nSamp) end
            else
              let
                val powK = Word.toInt (Word.<< (0w1, Word.fromInt k))
                val maxQ = maxUFast div powK
                fun lpRice i =
                  if i >= nSamp then ()
                  else
                    let
                      val q = B.readUnary r
                      val () = if q > maxQ then raise FrameError "Rice residual out of range" else ()
                      val rem = if k <= 24 then B.readBitsU (r, k) else IntInf.toInt (B.readBitsUInf (r, k))
                      val u = q * powK + rem
                    in Array.update (out, idx + i, B.zigzagDecode u); lpRice (i + 1) end
              in lpRice 0; lpPart (p + 1, idx + nSamp) end
          end
    in lpPart (0, order) end

  fun decodeSubframe (r : B.reader, blockSize : int, subBps : int, strict : bool) : IntInf.int array =
    let
      val _ = strict
      val pad = B.readBitsU (r, 1)
      val () = if pad <> 0 then raise FrameError "non-zero subframe header padding bit" else ()
      val sfType = B.readBitsU (r, 6)
      val hasWasted = (B.readBitsU (r, 1) = 1)
      val wasted = if hasWasted then B.readUnary r + 1 else 0
      val effBps = subBps - wasted
      val () = if effBps < 1 then raise FrameError "wasted bits exceed subframe bit depth" else ()

      val useFast = hasFast63 andalso effBps <= 25
      val halfInf = IntInf.<< (IntInf.fromInt 1, Word.fromInt (effBps - 1))
      val minSInf = IntInf.~ halfInf
      val maxSInf = IntInf.- (halfInf, IntInf.fromInt 1)
      val minSFast = if useFast then ~(Word.toInt (Word.<< (0w1, Word.fromInt (effBps - 1)))) else 0
      val maxSFast = if useFast then (~minSFast) - 1 else 0

      val outInf : IntInf.int array =
        if sfType = 0 then
          (* CONSTANT *)
          let val c = B.readBitsSInf (r, effBps)
          in Array.array (blockSize, c) end
        else if sfType = 1 then
          (* VERBATIM *)
          Array.tabulate (blockSize, fn _ => B.readBitsSInf (r, effBps))
        else if sfType >= 8 andalso sfType <= 12 then
          (* FIXED order 0..4 *)
          let
            val order = sfType - 8
            val () = if order > blockSize then raise FrameError "FIXED order exceeds blockSize" else ()
          in
            if useFast then
              let
                val a = Array.array (blockSize, 0)
                fun warm i = if i >= order then () else (Array.update (a, i, IntInf.toInt (B.readBitsSInf (r, effBps))); warm (i + 1))
                val () = warm 0
                val () = decodeResidualFast (r, blockSize, order, a)
                fun recon i =
                  if i >= blockSize then ()
                  else
                    let
                      val res = Array.sub (a, i)
                      val pred =
                        case order of
                          0 => 0
                        | 1 => Array.sub (a, i - 1)
                        | 2 => 2 * Array.sub (a, i - 1) - Array.sub (a, i - 2)
                        | 3 => 3 * Array.sub (a, i - 1) - 3 * Array.sub (a, i - 2) + Array.sub (a, i - 3)
                        | _ => 4 * Array.sub (a, i - 1) - 6 * Array.sub (a, i - 2) + 4 * Array.sub (a, i - 3) - Array.sub (a, i - 4)
                      val s = pred + res
                      val () = if s < minSFast orelse s > maxSFast then raise FrameError "reconstructed FLAC sample out of bit-depth range" else ()
                    in Array.update (a, i, s); recon (i + 1) end
                val () = recon order
              in Array.tabulate (blockSize, fn i => IntInf.fromInt (Array.sub (a, i))) end
            else
              let
                val a = Array.array (blockSize, IntInf.fromInt 0)
                fun warm i = if i >= order then () else (Array.update (a, i, B.readBitsSInf (r, effBps)); warm (i + 1))
                val () = warm 0
                val () = decodeResidualInf (r, blockSize, order, a)
                val i2 = IntInf.fromInt 2 val i3 = IntInf.fromInt 3 val i4 = IntInf.fromInt 4 val i6 = IntInf.fromInt 6
                fun recon i =
                  if i >= blockSize then ()
                  else
                    let
                      val res = Array.sub (a, i)
                      val pred =
                        case order of
                          0 => IntInf.fromInt 0
                        | 1 => Array.sub (a, i - 1)
                        | 2 => IntInf.- (IntInf.* (i2, Array.sub (a, i - 1)), Array.sub (a, i - 2))
                        | 3 => IntInf.+ (IntInf.- (IntInf.* (i3, Array.sub (a, i - 1)), IntInf.* (i3, Array.sub (a, i - 2))), Array.sub (a, i - 3))
                        | _ => IntInf.- (IntInf.+ (IntInf.- (IntInf.* (i4, Array.sub (a, i - 1)), IntInf.* (i6, Array.sub (a, i - 2))), IntInf.* (i4, Array.sub (a, i - 3))), Array.sub (a, i - 4))
                      val s = IntInf.+ (pred, res)
                      val () = if IntInf.< (s, minSInf) orelse IntInf.> (s, maxSInf) then raise FrameError "reconstructed FLAC sample out of bit-depth range" else ()
                    in Array.update (a, i, s); recon (i + 1) end
                val () = recon order
              in a end
          end
        else if sfType >= 32 andalso sfType <= 63 then
          (* LPC order 1..32 *)
          let
            val order = sfType - 31
            val () = if order > blockSize then raise FrameError "LPC order exceeds blockSize" else ()
          in
            if useFast then
              let
                val a = Array.array (blockSize, 0)
                fun warm i = if i >= order then () else (Array.update (a, i, IntInf.toInt (B.readBitsSInf (r, effBps))); warm (i + 1))
                val () = warm 0
                val precRaw = B.readBitsU (r, 4)
                val () = if precRaw = 15 then raise FrameError "forbidden LPC coefficient precision 15" else ()
                val coeffPrec = precRaw + 1
                val qShift = B.readBitsS (r, 5)
                val () = if qShift < 0 then raise FrameError "negative LPC quantization shift" else ()
                val coeffs = Vector.tabulate (order, fn _ => B.readBitsS (r, coeffPrec))
                val () = decodeResidualFast (r, blockSize, order, a)
                val shiftDiv = Word.toInt (Word.<< (0w1, Word.fromInt qShift))
                fun recon i =
                  if i >= blockSize then ()
                  else
                    let
                      fun dot (j, acc) =
                        if j >= order then acc
                        else dot (j + 1, acc + Vector.sub (coeffs, j) * Array.sub (a, i - 1 - j))
                      val pred = dot (0, 0) div shiftDiv
                      val s = pred + Array.sub (a, i)
                      val () = if s < minSFast orelse s > maxSFast then raise FrameError "reconstructed FLAC sample out of bit-depth range" else ()
                    in Array.update (a, i, s); recon (i + 1) end
                val () = recon order
              in Array.tabulate (blockSize, fn i => IntInf.fromInt (Array.sub (a, i))) end
            else
              let
                val a = Array.array (blockSize, IntInf.fromInt 0)
                fun warm i = if i >= order then () else (Array.update (a, i, B.readBitsSInf (r, effBps)); warm (i + 1))
                val () = warm 0
                val precRaw = B.readBitsU (r, 4)
                val () = if precRaw = 15 then raise FrameError "forbidden LPC coefficient precision 15" else ()
                val coeffPrec = precRaw + 1
                val qShift = B.readBitsS (r, 5)
                val () = if qShift < 0 then raise FrameError "negative LPC quantization shift" else ()
                val coeffs = Vector.tabulate (order, fn _ => IntInf.fromInt (B.readBitsS (r, coeffPrec)))
                val () = decodeResidualInf (r, blockSize, order, a)
                val shiftW = Word.fromInt qShift
                fun recon i =
                  if i >= blockSize then ()
                  else
                    let
                      fun dot (j, acc) =
                        if j >= order then acc
                        else dot (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (coeffs, j), Array.sub (a, i - 1 - j))))
                      val pred = IntInf.~>> (dot (0, IntInf.fromInt 0), shiftW)
                      val s = IntInf.+ (pred, Array.sub (a, i))
                      val () = if IntInf.< (s, minSInf) orelse IntInf.> (s, maxSInf) then raise FrameError "reconstructed FLAC sample out of bit-depth range" else ()
                    in Array.update (a, i, s); recon (i + 1) end
                val () = recon order
              in a end
          end
        else raise FrameError "reserved subframe type"

      (* Restore wasted bits if any *)
      val () =
        if wasted > 0 then
          let
            val ww = Word.fromInt wasted
            fun lp i = if i >= blockSize then () else (Array.update (outInf, i, IntInf.<< (Array.sub (outInf, i), ww)); lp (i + 1))
          in lp 0 end
        else ()
    in outInf end

  fun decodeFrameWithLimits (dlim : decode_limits, v : Word8Vector.vector, start : int, si : FlacMeta.stream_info) : decoded_frame =
    let
      val strict = #strict dlim
      val (hdr, r) = parseFrameHeader (v, start, si, strict)
      val bs = #blockSize hdr
      val bps = #bitsPerSample hdr
      val ch = #channels hdr
      val () =
        if bs > #maxBlockSize dlim then
          raise FrameLimit "FLAC frame blockSize exceeds maxBlockSize"
        else if ch > #maxChannels dlim then
          raise FrameLimit "FLAC frame channels exceed maxChannels"
        else if #sampleRate hdr > #maxSampleRate dlim then
          raise FrameLimit "FLAC frame sampleRate exceeds maxSampleRate"
        else if #expectedChannels dlim > 0 andalso ch <> #expectedChannels dlim then
          raise FrameError "FLAC frame channel count disagrees with STREAMINFO"
        else if #expectedBps dlim > 0 andalso bps <> #expectedBps dlim then
          raise FrameError "FLAC frame bitsPerSample disagrees with STREAMINFO"
        else if strict andalso #sampleRate hdr <> #sampleRate si then
          raise FrameError "FLAC frame sampleRate disagrees with STREAMINFO"
        else ()
      val rawChs =
        Vector.tabulate (ch, fn c =>
          let
            val subBps =
              case (#channelMode hdr, c) of
                (LeftSide, 1) => bps + 1
              | (RightSide, 0) => bps + 1
              | (MidSide, 1) => bps + 1
              | _ => bps
          in decodeSubframe (r, bs, subBps, strict) end)

      val remBits = (8 - (B.bitOffset r mod 8)) mod 8
      val padBits = if remBits > 0 then B.readBitsU (r, remBits) else 0
      val () = if strict andalso padBits <> 0 then raise FrameError "non-zero frame alignment padding bits" else ()
      val footerOff = B.byteOffset r
      val hiCrc = Word8.toInt (B.readByteAligned r)
      val loCrc = Word8.toInt (B.readByteAligned r)
      val storedCrc16 = Word32.fromInt (hiCrc * 256 + loCrc)
      val calcCrc16 = Crc16Buypass.computeSlice (Word8VectorSlice.slice (v, start, SOME (footerOff - start)))
      val () =
        if strict andalso calcCrc16 <> storedCrc16 then
          raise FrameError "FLAC frame footer CRC-16 mismatch"
        else ()

      (* Undo stereo channel decorrelation *)
      val () =
        case #channelMode hdr of
          Indep _ => ()
        | LeftSide =>
            let val lArr = Vector.sub (rawChs, 0) val sArr = Vector.sub (rawChs, 1)
                fun lp i = if i >= bs then () else (Array.update (sArr, i, IntInf.- (Array.sub (lArr, i), Array.sub (sArr, i))); lp (i + 1))
            in lp 0 end
        | RightSide =>
            let val sArr = Vector.sub (rawChs, 0) val rArr = Vector.sub (rawChs, 1)
                fun lp i = if i >= bs then () else (Array.update (sArr, i, IntInf.+ (Array.sub (sArr, i), Array.sub (rArr, i))); lp (i + 1))
            in lp 0 end
        | MidSide =>
            let
              val mArr = Vector.sub (rawChs, 0) val sArr = Vector.sub (rawChs, 1)
              val i2 = IntInf.fromInt 2
              fun lp i =
                if i >= bs then ()
                else
                  let
                    val mid = Array.sub (mArr, i)
                    val side = Array.sub (sArr, i)
                    val mid2 = IntInf.+ (IntInf.* (mid, i2), IntInf.mod (side, i2))
                    val l = IntInf.div (IntInf.+ (mid2, side), i2)
                    val rr = IntInf.div (IntInf.- (mid2, side), i2)
                  in Array.update (mArr, i, l); Array.update (sArr, i, rr); lp (i + 1) end
            in lp 0 end
    in
      {header = hdr, samples = rawChs, nextOffset = B.byteOffset r}
    end
    handle B.BitEof => raise FrameError "unexpected end of FLAC frame"
         | B.BitFormat m => raise FrameError m

  fun decodeFrame (v : Word8Vector.vector, start : int, si : FlacMeta.stream_info, strict : bool) : decoded_frame =
    decodeFrameWithLimits ({
      maxBlockSize = 65535,
      maxChannels = 8,
      maxSampleRate = 655350,
      expectedChannels = #channels si,
      expectedBps = #bitsPerSample si,
      strict = strict
    }, v, start, si)

  (* ======================================================================== *)
  (* ---- RFC 9639 Lossless Frame & Subframe Encoder (Levels 0..8) ---- *)
  (* ======================================================================== *)

  type encode_level_cfg = {
    blockSize : int,
    maxLpcOrder : int,
    maxPartitionOrder : int,
    tryMidSide : bool,
    apodize : bool
  }

  fun levelConfig (lvl : int) : encode_level_cfg =
    case Int.max (0, Int.min (8, lvl)) of
      0 => {blockSize = 1152, maxLpcOrder = 0,  maxPartitionOrder = 3, tryMidSide = false, apodize = false}
    | 1 => {blockSize = 1152, maxLpcOrder = 0,  maxPartitionOrder = 3, tryMidSide = true,  apodize = false}
    | 2 => {blockSize = 1152, maxLpcOrder = 0,  maxPartitionOrder = 3, tryMidSide = true,  apodize = false}
    | 3 => {blockSize = 4096, maxLpcOrder = 6,  maxPartitionOrder = 4, tryMidSide = false, apodize = true}
    | 4 => {blockSize = 4096, maxLpcOrder = 8,  maxPartitionOrder = 4, tryMidSide = true,  apodize = true}
    | 5 => {blockSize = 4096, maxLpcOrder = 8,  maxPartitionOrder = 5, tryMidSide = true,  apodize = true}
    | 6 => {blockSize = 4096, maxLpcOrder = 8,  maxPartitionOrder = 6, tryMidSide = true,  apodize = true}
    | 7 => {blockSize = 4096, maxLpcOrder = 12, maxPartitionOrder = 6, tryMidSide = true,  apodize = true}
    | _ => {blockSize = 4096, maxLpcOrder = 12, maxPartitionOrder = 6, tryMidSide = true,  apodize = true}

  fun countTrailingZerosInf (x : IntInf.int, maxK : int) : int =
    if x = IntInf.fromInt 0 then maxK
    else
      let
        val i2 = IntInf.fromInt 2
        fun lp (v, k) =
          if k >= maxK orelse IntInf.mod (v, i2) <> IntInf.fromInt 0 then k
          else lp (IntInf.div (v, i2), k + 1)
      in lp (x, 0) end

  fun findWastedBits (arr : IntInf.int array, subBps : int) : int =
    let
      val n = Array.length arr
    in
      if n = 0 then 0
      else
        let
          val maxW = subBps - 1
          fun lp (i, best) =
            if i >= n orelse best = 0 then best
            else lp (i + 1, countTrailingZerosInf (Array.sub (arr, i), best))
          val w = lp (0, maxW)
        in if w = maxW andalso Array.sub (arr, 0) = IntInf.fromInt 0 then 0 else w end
    end

  fun signedBitsNeeded (v : IntInf.int) : int =
    let
      val zero = IntInf.fromInt 0
      val mag = if IntInf.< (v, zero) then IntInf.- (IntInf.~ v, IntInf.fromInt 1) else v
    in if mag = zero then 1 else IntInf.log2 mag + 2 end

  fun pickRiceParam (res : IntInf.int array, start : int, n : int, maxParam : int) : int * int * bool * int =
    (* Returns (paramOrRawBits, bitCost, useRawEscape, maxQuot) *)
    if n <= 0 then (0, 0, false, 0)
    else
      let
        val zero = IntInf.fromInt 0
        val uArr = Array.array (n, zero)
        val sumU = ref zero
        val maxU = ref zero
        val maxRawBits = ref 0
        fun scan i =
          if i >= n then ()
          else
            let
              val s = Array.sub (res, start + i)
              val u = B.zigzagEncodeInf s
              val rb = if s = zero then 0 else signedBitsNeeded s
            in
              Array.update (uArr, i, u);
              sumU := IntInf.+ (!sumU, u);
              if IntInf.> (u, !maxU) then maxU := u else ();
              if rb > !maxRawBits then maxRawBits := rb else ();
              scan (i + 1)
            end
        val () = scan 0
        val rawBits = !maxRawBits
        val rawCost = 5 + n * rawBits
        val estK =
          if !sumU = zero then 0
          else
            let
              val m = Real.fromLargeInt (IntInf.toLarge (!sumU)) / Real.fromInt n
              val lk = if not (Real.isFinite m) orelse m <= 1.0 then 0 else Real.floor (Math.ln m / Math.ln 2.0)
            in Int.max (0, Int.min (maxParam, lk)) end
        val outlierK =
          if !maxU = zero then 0
          else Int.max (0, Int.min (maxParam, IntInf.log2 (!maxU) - 8))
        (* Evaluate k near estK plus outlierK and maxParam so outliers never force giant unary runs *)
        fun evalK k =
          let
            val kw = Word.fromInt k
            val maxSafeQ = IntInf.fromInt 65535
            fun sumBits (i, acc, mq) =
              if i >= n then (acc, mq)
              else
                let val qInf = IntInf.~>> (Array.sub (uArr, i), kw)
                in
                  if IntInf.> (qInf, maxSafeQ) then (1000000000, 1000000)
                  else
                    let val q = IntInf.toInt qInf
                        val acc' = acc + q + 1 + k
                    in
                      if acc' >= 1000000000 then (1000000000, Int.max (mq, q))
                      else sumBits (i + 1, acc', Int.max (mq, q))
                    end
                end
          in sumBits (0, 0, 0) end
        fun dedup ([], acc) = List.rev acc
          | dedup (x :: xs, acc) =
              if x < 0 orelse x > maxParam orelse List.exists (fn y => y = x) acc then dedup (xs, acc)
              else dedup (xs, x :: acc)
        val candKs = dedup ([estK - 1, estK, estK + 1, outlierK, maxParam], [])
        fun pickBest ([], best) = best
          | pickBest (k :: ks, (bk, bc, bq)) =
              let val (c, q) = evalK k
              in if c < bc then pickBest (ks, (k, c, q)) else pickBest (ks, (bk, bc, bq)) end
        val (bestK, bestCost, bestQ) = pickBest (candKs, (maxParam, 1000000000, 1000000))
      in
        if rawBits <= 31 andalso (bestQ > 4096 orelse rawCost < bestCost) then
          (rawBits, rawCost, true, 0)
        else (bestK, bestCost, false, bestQ)
      end

  datatype rice_plan = RicePlan of {
    useRice2 : bool,
    partOrder : int,
    partitions : (int * int * bool) list, (* (nSamp, paramOrRaw, isRaw) *)
    totalBits : int
  }

  fun planResidual (res : IntInf.int array, blockSize : int, order : int, maxPartOrder : int, useRice2 : bool) : rice_plan =
    let
      val maxParam = if useRice2 then 30 else 14
      val paramBits = if useRice2 then 5 else 4
      fun maxValidPO po =
        if po <= 0 then 0
        else
          let val np = Word.toInt (Word.<< (0w1, Word.fromInt po))
          in if blockSize mod np = 0 andalso (blockSize div np) > order then po else maxValidPO (po - 1) end
      val limPO = maxValidPO (Int.min (6, maxPartOrder))

      fun evalPO po =
        let
          val np = Word.toInt (Word.<< (0w1, Word.fromInt po))
          val ps = blockSize div np
          fun lp (p, idx, bits, pAcc) =
            if p >= np then RicePlan {useRice2 = useRice2, partOrder = po, partitions = List.rev pAcc, totalBits = 6 + bits}
            else
              let
                val ns = if p = 0 then ps - order else ps
                val (prm, cost, isRaw, _) = pickRiceParam (res, idx, ns, maxParam)
                val bits' = if cost >= 1000000000 orelse bits >= 1000000000 then 1000000000 else bits + paramBits + cost
              in lp (p + 1, idx + ns, bits', (ns, prm, isRaw) :: pAcc) end
        in lp (0, order, 0, []) end

      fun bestLoop (po, best as RicePlan {totalBits = bestB, ...}) =
        if po > limPO then best
        else
          let val cand as RicePlan {totalBits = cb, ...} = evalPO po
          in bestLoop (po + 1, if cb < bestB then cand else best) end
    in bestLoop (1, evalPO 0) end

  fun writeResidual (w : B.writer, res : IntInf.int array, order : int, RicePlan {useRice2, partOrder, partitions, ...}) : unit =
    let
      val (method, paramBits, escape) = if useRice2 then (1, 5, 31) else (0, 4, 15)
      val () = (B.writeBitsU (w, 2, method); B.writeBitsU (w, 4, partOrder))
      fun lp ([], _) = ()
        | lp ((ns, prm, isRaw) :: rest, idx) =
            if isRaw then
              let
                val () = (B.writeBitsU (w, paramBits, escape); B.writeBitsU (w, 5, prm))
                fun wr i = if i >= ns then () else (if prm > 0 then B.writeBitsSInf (w, prm, Array.sub (res, idx + i)) else (); wr (i + 1))
              in wr 0; lp (rest, idx + ns) end
            else
              let
                val () = B.writeBitsU (w, paramBits, prm)
                val kw = Word.fromInt prm
                val maskInf = IntInf.- (IntInf.<< (IntInf.fromInt 1, kw), IntInf.fromInt 1)
                fun wr i =
                  if i >= ns then ()
                  else
                    let
                      val u = B.zigzagEncodeInf (Array.sub (res, idx + i))
                      val qInf = IntInf.~>> (u, kw)
                      val remInf = IntInf.andb (u, maskInf)
                    in B.writeUnary (w, IntInf.toInt qInf); B.writeBitsUInf (w, prm, remInf); wr (i + 1) end
              in wr 0; lp (rest, idx + ns) end
    in lp (partitions, order) end

  (* ---- Levinson-Durbin LPC Coefficient Estimation ---- *)

  fun computeLpcCoeffs (samples : IntInf.int array, order : int, prec : int, apodize : bool) : (int vector * int) option =
    let
      val n = Array.length samples
    in
      if n <= order + 1 orelse order <= 0 then NONE
      else
        let
          val x = Array.tabulate (n, fn i =>
            let
              val s = Real.fromLargeInt (Array.sub (samples, i))
              val w =
                if apodize andalso n > 1 then
                  0.5 * (1.0 - Math.cos (2.0 * Math.pi * Real.fromInt i / Real.fromInt (n - 1)))
                else 1.0
            in s * w end)
          val r = Array.tabulate (order + 1, fn lag =>
            let
              fun sum (i, acc) = if i >= n then acc else sum (i + 1, acc + Array.sub (x, i) * Array.sub (x, i - lag))
            in sum (lag, 0.0) end)
          val r0 = Array.sub (r, 0)
        in
          if r0 <= 1.0e~12 then NONE
          else
            let
              val a = Array.array (order + 1, 0.0)
              val prev = Array.array (order + 1, 0.0)
              fun levinson (m, err) =
                if m > order orelse err <= 1.0e~12 then ()
                else
                  let
                    fun sumTerm (j, acc) =
                      if j >= m then acc
                      else sumTerm (j + 1, acc + Array.sub (a, j) * Array.sub (r, m - j))
                    val num = Array.sub (r, m) - sumTerm (1, 0.0)
                    val k = num / err
                    val () =
                      if not (Real.isFinite k) orelse Real.abs k >= 0.9999 then ()
                      else (
                        let fun cp j = if j >= m then () else (Array.update (prev, j, Array.sub (a, j)); cp (j + 1)) in cp 1 end;
                        Array.update (a, m, k);
                        let fun upd j = if j >= m then () else (Array.update (a, j, Array.sub (prev, j) - k * Array.sub (prev, m - j)); upd (j + 1)) in upd 1 end;
                        levinson (m + 1, err * (1.0 - k * k))
                      )
                  in () end
              val () = levinson (1, r0)
              val maxAbs =
                let fun mx (j, b) = if j > order then b else mx (j + 1, Real.max (b, Real.abs (Array.sub (a, j))))
                in mx (1, 0.0) end
            in
              if maxAbs <= 1.0e~12 orelse not (Real.isFinite maxAbs) then NONE
              else
                let
                  val lg = Real.ceil (Math.ln maxAbs / Math.ln 2.0)
                  val shift = Int.max (0, Int.min (15, (prec - 1) - lg))
                  val scale = Math.pow (2.0, Real.fromInt shift)
                  val maxQ = Word.toInt (Word.<< (0w1, Word.fromInt (prec - 1))) - 1
                  val minQ = ~maxQ - 1
                  val qVec = Vector.tabulate (order, fn j =>
                    let
                      val aj = Array.sub (a, j + 1)
                      val q =
                        if not (Real.isFinite aj) then 0
                        else (Real.round (aj * scale) handle Overflow => 0 | Domain => 0)
                    in Int.max (minQ, Int.min (maxQ, q)) end)
                in SOME (qVec, shift) end
            end
        end
    end

  fun computeFixedResiduals (arr : IntInf.int array, order : int) : IntInf.int array =
    let
      val n = Array.length arr
      val res = Array.array (n, IntInf.fromInt 0)
      val i2 = IntInf.fromInt 2 val i3 = IntInf.fromInt 3 val i4 = IntInf.fromInt 4 val i6 = IntInf.fromInt 6
      fun lp i =
        if i >= n then ()
        else
          let
            val pred =
              case order of
                0 => IntInf.fromInt 0
              | 1 => Array.sub (arr, i - 1)
              | 2 => IntInf.- (IntInf.* (i2, Array.sub (arr, i - 1)), Array.sub (arr, i - 2))
              | 3 => IntInf.+ (IntInf.- (IntInf.* (i3, Array.sub (arr, i - 1)), IntInf.* (i3, Array.sub (arr, i - 2))), Array.sub (arr, i - 3))
              | _ => IntInf.- (IntInf.+ (IntInf.- (IntInf.* (i4, Array.sub (arr, i - 1)), IntInf.* (i6, Array.sub (arr, i - 2))), IntInf.* (i4, Array.sub (arr, i - 3))), Array.sub (arr, i - 4))
          in Array.update (res, i, IntInf.- (Array.sub (arr, i), pred)); lp (i + 1) end
      val () = lp order
    in res end

  fun computeLpcResiduals (arr : IntInf.int array, coeffs : int vector, shift : int) : IntInf.int array =
    let
      val n = Array.length arr
      val order = Vector.length coeffs
      val res = Array.array (n, IntInf.fromInt 0)
      val cInf = Vector.map IntInf.fromInt coeffs
      val shiftW = Word.fromInt shift
      fun lp i =
        if i >= n then ()
        else
          let
            fun dot (j, acc) =
              if j >= order then acc
              else dot (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (cInf, j), Array.sub (arr, i - 1 - j))))
            val pred = IntInf.~>> (dot (0, IntInf.fromInt 0), shiftW)
          in Array.update (res, i, IntInf.- (Array.sub (arr, i), pred)); lp (i + 1) end
      val () = lp order
    in res end

  datatype subframe_choice =
      SfConstant of IntInf.int
    | SfVerbatim
    | SfFixed of {order : int, res : IntInf.int array, plan : rice_plan}
    | SfLpc of {coeffs : int vector, prec : int, shift : int, res : IntInf.int array, plan : rice_plan}

  fun chooseSubframe (arr0 : IntInf.int array, subBps : int, cfg : encode_level_cfg) : int * IntInf.int array * subframe_choice * int =
    let
      val n = Array.length arr0
      val wasted = findWastedBits (arr0, subBps)
      val effBps = subBps - wasted
      val arr =
        if wasted = 0 then arr0
        else
          let val ww = Word.fromInt wasted
          in Array.tabulate (n, fn i => IntInf.~>> (Array.sub (arr0, i), ww)) end
      val useRice2 = effBps > 16
      val wastedBitsCost = if wasted = 0 then 0 else wasted

      (* Check CONSTANT *)
      val first = Array.sub (arr, 0)
      val allConst =
        let fun lp i = if i >= n then true else if Array.sub (arr, i) = first then lp (i + 1) else false
        in lp 1 end
    in
      if allConst then (wasted, arr, SfConstant first, 8 + wastedBitsCost + effBps)
      else
        let
          val verbCost = 8 + wastedBitsCost + n * effBps
          val bestChoice = ref SfVerbatim
          val bestCost = ref verbCost

          (* Try FIXED orders 0..4 *)
          val maxFix = Int.min (4, n - 1)
          fun tryFix o1 =
            if o1 > maxFix then ()
            else
              let
                val res = computeFixedResiduals (arr, o1)
                val pl as RicePlan {totalBits, ...} = planResidual (res, n, o1, #maxPartitionOrder cfg, useRice2)
                val cost = 8 + wastedBitsCost + o1 * effBps + totalBits
              in
                if cost < !bestCost then (bestCost := cost; bestChoice := SfFixed {order = o1, res = res, plan = pl}) else ();
                tryFix (o1 + 1)
              end
          val () = tryFix 0

          (* Try LPC orders when maxLpcOrder > 0 *)
          val lpcPrec = if effBps > 20 then 14 else 12
          val lpcOrders =
            if #maxLpcOrder cfg <= 0 then []
            else if #maxLpcOrder cfg <= 6 then [4, 6]
            else if #maxLpcOrder cfg <= 8 then [4, 8]
            else [4, 8, 12]
          val () = List.app (fn ord =>
            if ord < n then
              case computeLpcCoeffs (arr, ord, lpcPrec, #apodize cfg) of
                NONE => ()
              | SOME (coeffs, shift) =>
                  let
                    val res = computeLpcResiduals (arr, coeffs, shift)
                    val pl as RicePlan {totalBits, ...} = planResidual (res, n, ord, #maxPartitionOrder cfg, useRice2)
                    val cost = 8 + wastedBitsCost + ord * effBps + 9 + ord * lpcPrec + totalBits
                  in
                    if cost < !bestCost then
                      (bestCost := cost; bestChoice := SfLpc {coeffs = coeffs, prec = lpcPrec, shift = shift, res = res, plan = pl})
                    else ()
                  end
            else ()) lpcOrders
        in (wasted, arr, !bestChoice, !bestCost) end
    end

  fun writeSubframe (w : B.writer, subBps : int, wasted : int, arr : IntInf.int array, choice : subframe_choice) : unit =
    let
      val n = Array.length arr
      val effBps = subBps - wasted
      val sfCode =
        case choice of
          SfConstant _ => 0
        | SfVerbatim => 1
        | SfFixed {order, ...} => 8 + order
        | SfLpc {coeffs, ...} => 31 + Vector.length coeffs
      val () = (
        B.writeBitsU (w, 1, 0);
        B.writeBitsU (w, 6, sfCode);
        if wasted = 0 then B.writeBitsU (w, 1, 0)
        else (B.writeBitsU (w, 1, 1); B.writeUnary (w, wasted - 1))
      )
    in
      case choice of
        SfConstant c => B.writeBitsSInf (w, effBps, c)
      | SfVerbatim =>
          let fun lp i = if i >= n then () else (B.writeBitsSInf (w, effBps, Array.sub (arr, i)); lp (i + 1))
          in lp 0 end
      | SfFixed {order, res, plan} =>
          let fun warm i = if i >= order then () else (B.writeBitsSInf (w, effBps, Array.sub (arr, i)); warm (i + 1))
          in warm 0; writeResidual (w, res, order, plan) end
      | SfLpc {coeffs, prec, shift, res, plan} =>
          let
            val order = Vector.length coeffs
            fun warm i = if i >= order then () else (B.writeBitsSInf (w, effBps, Array.sub (arr, i)); warm (i + 1))
          in
            warm 0;
            B.writeBitsU (w, 4, prec - 1);
            B.writeBitsS (w, 5, shift);
            Vector.app (fn q => B.writeBitsS (w, prec, q)) coeffs;
            writeResidual (w, res, order, plan)
          end
    end

  fun blockSizeCode (bs : int) : int * int * int =
    (* Returns (4-bit code, extraBits, extraVal) *)
    case bs of
      192 => (1, 0, 0) | 576 => (2, 0, 0) | 1152 => (3, 0, 0) | 2304 => (4, 0, 0) | 4608 => (5, 0, 0)
    | 256 => (8, 0, 0) | 512 => (9, 0, 0) | 1024 => (10, 0, 0) | 2048 => (11, 0, 0)
    | 4096 => (12, 0, 0) | 8192 => (13, 0, 0) | 16384 => (14, 0, 0) | 32768 => (15, 0, 0)
    | _ => if bs <= 256 then (6, 8, bs - 1) else (7, 16, bs - 1)

  fun sampleRateCode (sr : int) : int =
    case sr of
      88200 => 1 | 176400 => 2 | 192000 => 3 | 8000 => 4 | 16000 => 5 | 22050 => 6
    | 24000 => 7 | 32000 => 8 | 44100 => 9 | 48000 => 10 | 96000 => 11 | _ => 0

  fun bpsCode (bps : int) : int =
    case bps of
      8 => 1 | 12 => 2 | 16 => 4 | 20 => 5 | 24 => 6 | 32 => 7 | _ => 0

  fun encodeFrame {frameIndex : IntInf.int, sampleRate : int, bitsPerSample : int, channels : int, samples : IntInf.int array vector, level : int} : Word8Vector.vector =
    let
      val cfg = levelConfig level
      val bs = Array.length (Vector.sub (samples, 0))
      val (chCode, chosenSubframes) =
        if channels = 2 andalso #tryMidSide cfg then
          let
            val lArr = Vector.sub (samples, 0)
            val rArr = Vector.sub (samples, 1)
            val sideArr = Array.tabulate (bs, fn i => IntInf.- (Array.sub (lArr, i), Array.sub (rArr, i)))
            val i2 = IntInf.fromInt 2
            val midArr = Array.tabulate (bs, fn i => IntInf.div (IntInf.+ (Array.sub (lArr, i), Array.sub (rArr, i)), i2))
            val cL = chooseSubframe (lArr, bitsPerSample, cfg)
            val cR = chooseSubframe (rArr, bitsPerSample, cfg)
            val cM = chooseSubframe (midArr, bitsPerSample, cfg)
            val cS = chooseSubframe (sideArr, bitsPerSample + 1, cfg)
            val costIndep = #4 cL + #4 cR
            val costLS = #4 cL + #4 cS
            val costRS = #4 cS + #4 cR
            val costMS = #4 cM + #4 cS
            val mCost = Int.min (Int.min (costIndep, costLS), Int.min (costRS, costMS))
          in
            if mCost = costMS then (10, [(bitsPerSample, cM), (bitsPerSample + 1, cS)])
            else if mCost = costLS then (8, [(bitsPerSample, cL), (bitsPerSample + 1, cS)])
            else if mCost = costRS then (9, [(bitsPerSample + 1, cS), (bitsPerSample, cR)])
            else (1, [(bitsPerSample, cL), (bitsPerSample, cR)])
          end
        else
          (channels - 1, List.tabulate (channels, fn c => (bitsPerSample, chooseSubframe (Vector.sub (samples, c), bitsPerSample, cfg))))

      val hdrW = B.newWriter 16
      val (bsC, extraBsBits, extraBsVal) = blockSizeCode bs
      val srC = sampleRateCode sampleRate
      val bpsC = bpsCode bitsPerSample

      val () = (
        B.writeBitsU (hdrW, 14, 0x3FFE);
        B.writeBitsU (hdrW, 1, 0); (* reserved *)
        B.writeBitsU (hdrW, 1, 0); (* fixed blocksize strategy *)
        B.writeBitsU (hdrW, 4, bsC);
        B.writeBitsU (hdrW, 4, srC);
        B.writeBitsU (hdrW, 4, chCode);
        B.writeBitsU (hdrW, 3, bpsC);
        B.writeBitsU (hdrW, 1, 0); (* reserved *)
        B.writeUtf8U64 (hdrW, frameIndex);
        if extraBsBits > 0 then B.writeBitsU (hdrW, extraBsBits, extraBsVal) else ()
      )
      val hdrVec = B.toVector hdrW
      val crc8 = Crc8.compute hdrVec

      val subW = B.newWriter (Int.max (64, bs * channels * ((bitsPerSample + 7) div 8)))
      val () = List.app (fn (sBps, (wasted, arr, choice, _)) =>
        writeSubframe (subW, sBps, wasted, arr, choice)) chosenSubframes
      val subBody = B.toVector subW

      val bFinal = ByteBuf.new (Word8Vector.length hdrVec + 1 + Word8Vector.length subBody + 2)
      val () = (
        ByteBuf.pushBytes (bFinal, hdrVec);
        ByteBuf.pushByte (bFinal, crc8);
        ByteBuf.pushBytes (bFinal, subBody)
      )
      val body = ByteBuf.toVector bFinal
      val crc16 = Crc16Buypass.compute body
      val () = ByteBuf.pushU16BE (bFinal, Word32.toInt crc16)
    in ByteBuf.toVector bFinal end
end
