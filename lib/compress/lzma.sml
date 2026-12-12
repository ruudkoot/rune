(* LZMA1 compression and bounded decompression for raw streams, standalone
   `.lzma` (`LZMA_Alone`), and PKWARE APPNOTE section 5.8 ZIP Method 14.

   Implements: LZMA *)
structure Lzma :> LZMA =
struct
  type props = {
    lc : int,
    lp : int,
    pb : int,
    dictSize : int
  }

  val defaultProps : props = {
    lc = 3,
    lp = 0,
    pb = 2,
    dictSize = 1048576
  }

  val defaultMaxDictSize = 67108864

  type encode_options = {
    props : props,
    level : Deflate.level,
    writeEndMarker : bool
  }

  val defaultEncodeOptions : encode_options = {
    props = defaultProps,
    level = Deflate.Default,
    writeEndMarker = true
  }

  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    uncompressedSize : IntInf.int option
  }

  val defaultDecodeOptions : decode_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxDictSize = SOME defaultMaxDictSize,
    uncompressedSize = NONE
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun encodePropsByte {lc, lp, pb} : Word8.word =
    if lc < 0 orelse lc > 8 orelse lp < 0 orelse lp > 4 orelse pb < 0 orelse pb > 4 then
      fail ("LZMA-PARAM", "LZMA lc/lp/pb out of range", 0)
    else
      Word8.fromInt ((pb * 5 + lp) * 9 + lc)

  fun decodePropsByte (b : Word8.word) : {lc : int, lp : int, pb : int} =
    let val d = Word8.toInt b
    in
      if d >= 225 then
        fail ("LZMA-HEADER", "invalid LZMA properties byte (>= 225)", 0)
      else
        let
          val lc = d mod 9
          val rem = d div 9
          val lp = rem mod 5
          val pb = rem div 5
        in
          {lc = lc, lp = lp, pb = pb}
        end
    end

  fun pow2 n = Word.toInt (Word.<< (0w1, Word.fromInt n))

  val kTopValue : Word32.word = 0wx01000000
  val kProbInit = 1024

  fun stateAfterLit s =
    if s < 4 then 0
    else if s < 10 then s - 3
    else s - 6

  fun stateAfterMatch s = if s < 7 then 7 else 10
  fun stateAfterRep s = if s < 7 then 8 else 11
  fun stateAfterShortRep s = if s < 7 then 9 else 11

  fun lenToPosState len = Int.min (len - 2, 3)

  fun validateDecodeOpts ({maxOutput, maxDictSize, uncompressedSize} : decode_options) =
    (case maxOutput of
       SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
     | NONE => ();
     case maxDictSize of
       SOME m => if m < 0 then fail ("INVALID-LIMIT", "negative maxDictSize limit", 0) else ()
     | NONE => ();
     case uncompressedSize of
       SOME u => if IntInf.< (u, 0) then fail ("INVALID-LIMIT", "negative uncompressedSize", 0) else ()
     | NONE => ())

  fun checkDictCap (rawDictW : Word32.word, maxDictOpt : int option, errOff : int) : int =
    let
      val maxDictInf =
        case maxDictOpt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.fromInt 268435456
      val rawInf = Word32.toLargeInt rawDictW
    in
      if IntInf.> (rawInf, maxDictInf) then
        fail ("LZMA-DICT-LIMIT", "LZMA dictionary size exceeds maxDictSize limit", errOff)
      else
        let val d = IntInf.toInt rawInf
        in if d < 4096 then 4096 else d end
    end

  fun validateEncodeProps ({lc, lp, pb, dictSize} : props) : int =
    let
      val _ = encodePropsByte {lc = lc, lp = lp, pb = pb}
    in
      if dictSize < 4096 orelse dictSize > 67108864 then
        fail ("LZMA-PARAM", "LZMA dictSize must be between 4096 and 67108864", 0)
      else dictSize
    end

  (* ---- LZMA1 Raw Decoder ---- *)

  fun decodeRawCore (lc : int, lp : int, pb : int, dictSize : int,
                     opts : decode_options,
                     srcVec : Word8Vector.vector, baseOff : int, sliceLen : int)
      : {data : Word8Vector.vector, consumed : int} =
    let
      val () = validateDecodeOpts opts
      val () =
        if lc < 0 orelse lc > 8 orelse lp < 0 orelse lp > 4 orelse pb < 0 orelse pb > 4 then
          fail ("LZMA-PARAM", "LZMA lc/lp/pb out of range", baseOff)
        else ()
      val () =
        if sliceLen < 5 then
          fail ("TRUNCATED", "truncated LZMA range coder header", baseOff)
        else ()
      val () =
        if Word8Vector.sub (srcVec, baseOff) <> 0w0 then
          fail ("LZMA-STREAM", "non-zero LZMA range coder lead byte", baseOff)
        else ()

      val stopOff = baseOff + sliceLen
      val pos = ref (baseOff + 5)
      val range = ref (0wxFFFFFFFF : Word32.word)
      val code = ref (Binary.getU32BE (srcVec, baseOff + 1))

      fun nextByte () : Word32.word =
        if !pos >= stopOff then
          fail ("TRUNCATED", "unexpected end of LZMA stream", !pos - baseOff)
        else
          let val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (srcVec, !pos)))
          in pos := !pos + 1; b end

      fun normalize () =
        if Word32.< (!range, kTopValue) then
          (range := Word32.<< (!range, 0w8);
           code := Word32.orb (Word32.<< (!code, 0w8), nextByte ()))
        else ()

      fun decodeBit (probs : int array, idx : int) : int =
        let
          val p = Array.sub (probs, idx)
          val bound = Word32.* (Word32.>> (!range, 0w11), Word32.fromInt p)
        in
          if Word32.< (!code, bound) then
            (range := bound;
             Array.update (probs, idx, p + ((2048 - p) div 32));
             normalize ();
             0)
          else
            (range := Word32.- (!range, bound);
             code := Word32.- (!code, bound);
             Array.update (probs, idx, p - (p div 32));
             normalize ();
             1)
        end

      fun decodeBitTree (probs : int array, base : int, numBits : int) : int =
        let
          fun go (0, m) = m - pow2 numBits
            | go (k, m) = go (k - 1, m * 2 + decodeBit (probs, base + m))
        in
          go (numBits, 1)
        end

      fun decodeReverseBitTree (probs : int array, base : int, numBits : int) : int =
        let
          fun go (i, m, sym) =
            if i >= numBits then sym
            else
              let
                val b = decodeBit (probs, base + m)
                val sym' = if b = 1 then sym + pow2 i else sym
              in
                go (i + 1, m * 2 + b, sym')
              end
        in
          go (0, 1, 0)
        end

      fun decodeDirectBits n : Word32.word =
        let
          fun go (0, acc) = acc
            | go (k, acc) =
                let
                  val r = Word32.>> (!range, 0w1)
                  val () = range := r
                  val bit =
                    if Word32.>= (!code, r) then
                      (code := Word32.- (!code, r); 0w1 : Word32.word)
                    else 0w0
                  val () = normalize ()
                in
                  go (k - 1, Word32.orb (Word32.<< (acc, 0w1), bit))
                end
        in
          go (n, 0w0)
        end

      val isMatch = Array.array (192, kProbInit)
      val isRep = Array.array (12, kProbInit)
      val isRepG0 = Array.array (12, kProbInit)
      val isRepG1 = Array.array (12, kProbInit)
      val isRepG2 = Array.array (12, kProbInit)
      val isRep0Long = Array.array (192, kProbInit)
      val posSlot = Array.array (256, kProbInit)
      val specPos = Array.array (115, kProbInit)
      val alignProbs = Array.array (16, kProbInit)

      fun mkLenProbs () =
        {choice = Array.array (2, kProbInit),
         low = Array.array (128, kProbInit),
         mid = Array.array (128, kProbInit),
         high = Array.array (256, kProbInit)}
      val lenProbs = mkLenProbs ()
      val repLenProbs = mkLenProbs ()

      fun decodeLen (lp : {choice : int array, low : int array, mid : int array, high : int array},
                     posState : int) : int =
        if decodeBit (#choice lp, 0) = 0 then
          2 + decodeBitTree (#low lp, posState * 8, 3)
        else if decodeBit (#choice lp, 1) = 0 then
          10 + decodeBitTree (#mid lp, posState * 8, 3)
        else
          18 + decodeBitTree (#high lp, 0, 8)

      val numLitStates = pow2 (lc + lp)
      val litProbs = Array.array (0x300 * numLitStates, kProbInit)
      val lpMod = pow2 lp
      val pbMod = pow2 pb

      val dict = Word8Array.array (dictSize, 0w0)
      val dictPos = ref 0
      val totalOut = ref (0 : IntInf.int)
      val maxOut = #maxOutput opts
      val uncompOpt = #uncompressedSize opts

      val initCap =
        case uncompOpt of
          SOME u =>
            let val capped = IntInf.min (u, IntInf.fromInt 1048576)
            in Int.max (64, IntInf.toInt capped) end
        | NONE => Int.max (64, Int.min (65536, sliceLen * 4))
      val out =
        case maxOut of
          SOME m =>
            let
              val mInt =
                case Int.maxInt of
                  SOME mx => if IntInf.> (m, IntInf.fromInt mx) then mx else IntInf.toInt m
                | NONE => IntInf.toInt m
            in ByteBuf.newBounded {initial = Int.min (initCap, mInt), maxBytes = mInt} end
        | NONE => ByteBuf.new initCap

      fun checkOutLimit addN =
        let
          val nextTotal = IntInf.+ (!totalOut, IntInf.fromInt addN)
          val () =
            case maxOut of
              NONE => ()
            | SOME lim =>
                if IntInf.> (nextTotal, lim) then
                  fail ("OUTPUT-LIMIT", "LZMA decompressed output exceeds maxOutput limit", !pos - baseOff)
                else ()
          val () =
            case uncompOpt of
              NONE => ()
            | SOME u =>
                if IntInf.> (nextTotal, u) then
                  fail ("LZMA-SIZE", "LZMA match exceeds declared uncompressedSize", !pos - baseOff)
                else ()
        in
          ()
        end

      fun getDictByte (dist : int) : Word8.word =
        let
          val idx = !dictPos - dist - 1
          val idx' = if idx < 0 then idx + dictSize else idx
        in
          Word8Array.sub (dict, idx')
        end

      fun putByte (b : Word8.word) =
        let
          val () = checkOutLimit 1
          val dp = !dictPos
        in
          Word8Array.update (dict, dp, b);
          dictPos := (if dp + 1 >= dictSize then 0 else dp + 1);
          (ByteBuf.pushByte (out, b)
           handle ByteBuf.CapacityExceeded =>
             fail ("OUTPUT-LIMIT", "LZMA decompressed output exceeds maxOutput limit", !pos - baseOff));
          totalOut := IntInf.+ (!totalOut, 1)
        end

      fun copyMatch (dist : int, len : int) =
        let
          val () = checkOutLimit len
          fun go 0 = ()
            | go k =
                let
                  val b = getDictByte dist
                  val dp = !dictPos
                in
                  Word8Array.update (dict, dp, b);
                  dictPos := (if dp + 1 >= dictSize then 0 else dp + 1);
                  (ByteBuf.pushByte (out, b)
                   handle ByteBuf.CapacityExceeded =>
                     fail ("OUTPUT-LIMIT", "LZMA decompressed output exceeds maxOutput limit", !pos - baseOff));
                  totalOut := IntInf.+ (!totalOut, 1);
                  go (k - 1)
                end
        in
          go len
        end

      fun decodeLiteral (st : int, rep0 : int) : Word8.word =
        let
          val outLo = IntInf.toInt (IntInf.rem (!totalOut, IntInf.fromInt lpMod))
          val prevB =
            if !totalOut = 0 then 0
            else Word8.toInt (getDictByte 0)
          val litState =
            Word.toInt (Word.orb (Word.<< (Word.fromInt outLo, Word.fromInt lc),
                                  Word.>> (Word.fromInt prevB, Word.fromInt (8 - lc))))
          val base = litState * 0x300
          fun normalLoop sym =
            if sym >= 0x100 then Word8.fromInt (sym - 0x100)
            else normalLoop (sym * 2 + decodeBit (litProbs, base + sym))
          fun matchLoop (sym, mb) =
            if sym >= 0x100 then Word8.fromInt (sym - 0x100)
            else
              let
                val matchBit = (mb div 128) mod 2
                val mb' = (mb * 2) mod 256
                val bit = decodeBit (litProbs, base + (1 + matchBit) * 256 + sym)
                val sym' = sym * 2 + bit
              in
                if bit <> matchBit then normalLoop sym'
                else matchLoop (sym', mb')
              end
        in
          if st < 7 then normalLoop 1
          else matchLoop (1, Word8.toInt (getDictByte rep0))
        end

      fun checkDistValid (distW : Word32.word) : int =
        let val dInf = Word32.toLargeInt distW
        in
          if IntInf.>= (dInf, !totalOut) orelse IntInf.>= (dInf, IntInf.fromInt dictSize) then
            fail ("LZMA-DIST", "LZMA match distance exceeds output/dictionary", !pos - baseOff)
          else IntInf.toInt dInf
        end

      fun loop (st : int, rep0 : int, rep1 : int, rep2 : int, rep3 : int) =
        let
          val doneBySize =
            case uncompOpt of
              NONE => false
            | SOME u => IntInf.>= (!totalOut, u)
        in
          if doneBySize then
            ()
          else
            let
              val posState = IntInf.toInt (IntInf.rem (!totalOut, IntInf.fromInt pbMod))
              val stPos = st * 16 + posState
            in
              if decodeBit (isMatch, stPos) = 0 then
                let val b = decodeLiteral (st, rep0)
                in
                  putByte b;
                  loop (stateAfterLit st, rep0, rep1, rep2, rep3)
                end
              else if decodeBit (isRep, st) = 1 then
                if decodeBit (isRepG0, st) = 0 then
                  if decodeBit (isRep0Long, stPos) = 0 then
                    let val _ = checkDistValid (Word32.fromInt rep0)
                    in
                      putByte (getDictByte rep0);
                      loop (stateAfterShortRep st, rep0, rep1, rep2, rep3)
                    end
                  else
                    let
                      val len = decodeLen (repLenProbs, posState)
                      val _ = checkDistValid (Word32.fromInt rep0)
                    in
                      copyMatch (rep0, len);
                      loop (stateAfterRep st, rep0, rep1, rep2, rep3)
                    end
                else
                  let
                    val (r0, r1, r2, r3) =
                      if decodeBit (isRepG1, st) = 0 then (rep1, rep0, rep2, rep3)
                      else if decodeBit (isRepG2, st) = 0 then (rep2, rep0, rep1, rep3)
                      else (rep3, rep0, rep1, rep2)
                    val len = decodeLen (repLenProbs, posState)
                    val _ = checkDistValid (Word32.fromInt r0)
                  in
                    copyMatch (r0, len);
                    loop (stateAfterRep st, r0, r1, r2, r3)
                  end
              else
                let
                  val len = decodeLen (lenProbs, posState)
                  val ps = decodeBitTree (posSlot, lenToPosState len * 64, 6)
                  val distW : Word32.word =
                    if ps < 4 then Word32.fromInt ps
                    else
                      let
                        val numBits = (ps div 2) - 1
                        val baseDist = Word32.<< (Word32.fromInt (2 + (ps mod 2)), Word.fromInt numBits)
                      in
                        if ps < 14 then
                          Word32.+ (baseDist,
                            Word32.fromInt (decodeReverseBitTree (specPos, Word32.toInt baseDist - ps, numBits)))
                        else
                          let
                            val direct = decodeDirectBits (numBits - 4)
                            val align = Word32.fromInt (decodeReverseBitTree (alignProbs, 0, 4))
                          in
                            Word32.+ (baseDist, Word32.+ (Word32.<< (direct, 0w4), align))
                          end
                      end
                in
                  if distW = 0wxFFFFFFFF then
                    () (* End-Of-Payload Marker *)
                  else
                    let val dist = checkDistValid distW
                    in
                      copyMatch (dist, len);
                      loop (stateAfterMatch st, dist, rep0, rep1, rep2)
                    end
                end
            end
        end

      val () = loop (0, 0, 0, 0, 0)
      val () =
        case uncompOpt of
          SOME u =>
            if !totalOut <> u then
              fail ("LZMA-SIZE", "LZMA decoded size disagrees with header", !pos - baseOff)
            else ()
        | NONE =>
            if !code <> 0w0 then
              fail ("LZMA-STREAM", "non-zero LZMA range coder state after EOPM", !pos - baseOff)
            else ()
    in
      {data = ByteBuf.toVector out, consumed = !pos - baseOff}
    end

  (* ---- LZMA1 Raw Encoder ---- *)

  fun getPosSlot (dist : int) : int =
    if dist < 4 then dist
    else
      let
        fun bitLen (0, acc) = acc
          | bitLen (x, acc) = bitLen (x div 2, acc + 1)
        val b = bitLen (dist, 0) - 1
        val top2 = Word.toInt (Word.andb (Word.>> (Word.fromInt dist, Word.fromInt (b - 1)), 0w1))
      in
        b * 2 + top2
      end

  fun encodeRawFinal (opts : encode_options, input : Word8Vector.vector) : Word8Vector.vector =
    let
      val {lc, lp, pb, dictSize} = #props opts
      val dictSize = validateEncodeProps (#props opts)
      val inputLen = Word8Vector.length input
      val out = ByteBuf.new (Int.max (64, inputLen div 2 + 64))

      val low = ref (0w0 : Word64.word)
      val range = ref (0wxFFFFFFFF : Word32.word)
      val cache = ref (0w0 : Word8.word)
      val cacheSize = ref 1

      fun shiftLow () =
        let
          val lo32 = Word64.andb (!low, 0wxFFFFFFFF)
          val hi = Word64.toInt (Word64.>> (!low, 0w32))
        in
          if Word64.< (lo32, 0wxFF000000) orelse hi <> 0 then
            let
              val firstByte = Word8.fromInt ((Word8.toInt (!cache) + hi) mod 256)
              val fillByte = if hi <> 0 then 0wx00 else 0wxFF
              fun emitFill 0 = ()
                | emitFill k = (ByteBuf.pushByte (out, fillByte); emitFill (k - 1))
            in
              ByteBuf.pushByte (out, firstByte);
              emitFill (!cacheSize - 1);
              cache := Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (lo32, 0w24), 0wxFF)));
              cacheSize := 1
            end
          else
            cacheSize := !cacheSize + 1;
          low := Word64.<< (Word64.andb (!low, 0wx00FFFFFF), 0w8)
        end

      fun encodeBit (probs : int array, idx : int, bit : int) =
        let
          val p = Array.sub (probs, idx)
          val bound = Word32.* (Word32.>> (!range, 0w11), Word32.fromInt p)
        in
          if bit = 0 then
            (range := bound;
             Array.update (probs, idx, p + ((2048 - p) div 32)))
          else
            (low := Word64.+ (!low, Word64.fromLarge (Word32.toLarge bound));
             range := Word32.- (!range, bound);
             Array.update (probs, idx, p - (p div 32)));
          if Word32.< (!range, kTopValue) then
            (range := Word32.<< (!range, 0w8);
             shiftLow ())
          else ()
        end

      fun encodeBitTree (probs : int array, base : int, numBits : int, sym : int) =
        let
          fun go (0, _) = ()
            | go (k, m) =
                let
                  val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt sym, Word.fromInt (k - 1)), 0w1))
                in
                  encodeBit (probs, base + m, bit);
                  go (k - 1, m * 2 + bit)
                end
        in
          go (numBits, 1)
        end

      fun encodeReverseBitTree (probs : int array, base : int, numBits : int, sym : int) =
        let
          fun go (0, _, _) = ()
            | go (k, m, s) =
                let val bit = s mod 2
                in
                  encodeBit (probs, base + m, bit);
                  go (k - 1, m * 2 + bit, s div 2)
                end
        in
          go (numBits, 1, sym)
        end

      fun encodeDirectBits (v : Word32.word, numBits : int) =
        let
          fun go i =
            if i < 0 then ()
            else
              let
                val r = Word32.>> (!range, 0w1)
                val () = range := r
                val bit = Word32.andb (Word32.>> (v, Word.fromInt i), 0w1)
              in
                if bit <> 0w0 then
                  low := Word64.+ (!low, Word64.fromLarge (Word32.toLarge r))
                else ();
                if Word32.< (!range, kTopValue) then
                  (range := Word32.<< (!range, 0w8);
                   shiftLow ())
                else ();
                go (i - 1)
              end
        in
          go (numBits - 1)
        end

      val isMatch = Array.array (192, kProbInit)
      val isRep = Array.array (12, kProbInit)
      val isRepG0 = Array.array (12, kProbInit)
      val isRepG1 = Array.array (12, kProbInit)
      val isRepG2 = Array.array (12, kProbInit)
      val isRep0Long = Array.array (192, kProbInit)
      val posSlot = Array.array (256, kProbInit)
      val specPos = Array.array (115, kProbInit)
      val alignProbs = Array.array (16, kProbInit)

      fun mkLenProbs () =
        {choice = Array.array (2, kProbInit),
         low = Array.array (128, kProbInit),
         mid = Array.array (128, kProbInit),
         high = Array.array (256, kProbInit)}
      val lenProbs = mkLenProbs ()
      val repLenProbs = mkLenProbs ()

      fun encodeLen (lp : {choice : int array, low : int array, mid : int array, high : int array},
                     posState : int, len : int) =
        let val v = len - 2
        in
          if v < 8 then
            (encodeBit (#choice lp, 0, 0);
             encodeBitTree (#low lp, posState * 8, 3, v))
          else if v < 16 then
            (encodeBit (#choice lp, 0, 1);
             encodeBit (#choice lp, 1, 0);
             encodeBitTree (#mid lp, posState * 8, 3, v - 8))
          else
            (encodeBit (#choice lp, 0, 1);
             encodeBit (#choice lp, 1, 1);
             encodeBitTree (#high lp, 0, 8, v - 16))
        end

      val numLitStates = pow2 (lc + lp)
      val litProbs = Array.array (0x300 * numLitStates, kProbInit)
      val lpMod = pow2 lp
      val pbMod = pow2 pb

      fun encodeLiteral (pos : int, st : int, rep0 : int) =
        let
          val b = Word8.toInt (Word8Vector.sub (input, pos))
          val prevB = if pos = 0 then 0 else Word8.toInt (Word8Vector.sub (input, pos - 1))
          val outLo = pos mod lpMod
          val litState =
            Word.toInt (Word.orb (Word.<< (Word.fromInt outLo, Word.fromInt lc),
                                  Word.>> (Word.fromInt prevB, Word.fromInt (8 - lc))))
          val base = litState * 0x300
          fun normalLoop (i, sym) =
            if i < 0 then ()
            else
              let val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt i), 0w1))
              in
                encodeBit (litProbs, base + sym, bit);
                normalLoop (i - 1, sym * 2 + bit)
              end
          fun matchLoop (i, sym, mb) =
            if i < 0 then ()
            else
              let
                val matchBit = (mb div 128) mod 2
                val mb' = (mb * 2) mod 256
                val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt i), 0w1))
              in
                encodeBit (litProbs, base + (1 + matchBit) * 256 + sym, bit);
                if bit <> matchBit then normalLoop (i - 1, sym * 2 + bit)
                else matchLoop (i - 1, sym * 2 + bit, mb')
              end
        in
          if st < 7 then normalLoop (7, 1)
          else
            let val matchByte = Word8.toInt (Word8Vector.sub (input, pos - rep0 - 1))
            in matchLoop (7, 1, matchByte) end
        end

      val (maxChain, goodLen) =
        case #level opts of
          Deflate.Store => (0, 0)
        | Deflate.Fast => (8, 32)
        | Deflate.Default => (32, 128)
        | Deflate.Best => (128, 273)

      val hashSize = 65536
      val prevMask =
        let fun p2 k = if k >= dictSize orelse k >= 1048576 then k else p2 (k * 2)
        in p2 4096 end
      val head = Array.array (hashSize, ~1)
      val prev = Array.array (prevMask, ~1)

      fun hash3 p =
        let
          val w0 = Word.fromInt (Word8.toInt (Word8Vector.sub (input, p)))
          val w1 = Word.fromInt (Word8.toInt (Word8Vector.sub (input, p + 1)))
          val w2 = Word.fromInt (Word8.toInt (Word8Vector.sub (input, p + 2)))
          val h = Word.xorb (Word.xorb (Word.<< (w0, 0w8), Word.<< (w1, 0w4)), w2)
        in
          Word.toInt (Word.andb (h, 0w65535))
        end

      fun insertPos p =
        if maxChain = 0 orelse p + 2 >= inputLen then ()
        else
          let
            val h = hash3 p
            val slot = p mod prevMask
            val old = Array.sub (head, h)
          in
            Array.update (prev, slot, old);
            Array.update (head, h, p)
          end

      fun measure (a, b, maxL) =
        let
          fun go k =
            if k >= maxL then maxL
            else if Word8Vector.sub (input, a + k) = Word8Vector.sub (input, b + k) then
              go (k + 1)
            else k
        in go 0 end

      fun findBestMatch p =
        if maxChain = 0 orelse p + 2 >= inputLen then (0, 0)
        else
          let
            val h = hash3 p
            val maxL = Int.min (273, inputLen - p)
            val b0 = Word8Vector.sub (input, p)
            val b1 = Word8Vector.sub (input, p + 1)
            val b2 = Word8Vector.sub (input, p + 2)
            fun walk (cand, steps, bl, bd) =
              if cand < 0 orelse steps >= maxChain orelse p - cand > dictSize then
                (bl, bd)
              else
                let
                  val nextCand = Array.sub (prev, cand mod prevMask)
                  val (bl', bd') =
                    if bl >= 3 andalso Word8Vector.sub (input, cand + bl) <> Word8Vector.sub (input, p + bl) then
                      (bl, bd)
                    else if Word8Vector.sub (input, cand) = b0 andalso
                            Word8Vector.sub (input, cand + 1) = b1 andalso
                            Word8Vector.sub (input, cand + 2) = b2 then
                      let val ml = 3 + measure (cand + 3, p + 3, maxL - 3)
                      in if ml > bl then (ml, p - cand - 1) else (bl, bd) end
                    else (bl, bd)
                in
                  if bl' >= maxL orelse bl' >= goodLen orelse nextCand >= cand then
                    (bl', bd')
                  else
                    walk (nextCand, steps + 1, bl', bd')
                end
          in
            walk (Array.sub (head, h), 0, 0, 0)
          end

      fun insertSpan (p, n) =
        let fun go k = if k >= n then () else (insertPos (p + k); go (k + 1))
        in go 0 end

      fun encodeDist (dist : int, len : int) =
        let
          val ps = getPosSlot dist
          val () = encodeBitTree (posSlot, lenToPosState len * 64, 6, ps)
        in
          if ps >= 4 then
            let
              val numBits = (ps div 2) - 1
              val baseDist = Word.toInt (Word.<< (Word.fromInt (2 + (ps mod 2)), Word.fromInt numBits))
              val rem = dist - baseDist
            in
              if ps < 14 then
                encodeReverseBitTree (specPos, baseDist - ps, numBits, rem)
              else
                (encodeDirectBits (Word32.>> (Word32.fromInt rem, 0w4), numBits - 4);
                 encodeReverseBitTree (alignProbs, 0, 4, rem mod 16))
            end
          else ()
        end

      fun loop (p : int, st : int, rep0 : int, rep1 : int, rep2 : int, rep3 : int) : int =
        if p >= inputLen then st
        else
          let
            val posState = p mod pbMod
            val stPos = st * 16 + posState
            val maxL = Int.min (273, inputLen - p)

            fun repMatchLen r =
              if p <= r orelse r >= dictSize then 0
              else measure (p - r - 1, p, maxL)

            val rl0 = if maxChain = 0 then 0 else repMatchLen rep0
            val rl1 = if maxChain = 0 then 0 else repMatchLen rep1
            val rl2 = if maxChain = 0 then 0 else repMatchLen rep2
            val rl3 = if maxChain = 0 then 0 else repMatchLen rep3

            val (bestRepIdx, bestRepLen) =
              let
                val (i1, l1) = if rl1 > rl0 then (1, rl1) else (0, rl0)
                val (i2, l2) = if rl2 > l1 then (2, rl2) else (i1, l1)
              in
                if rl3 > l2 then (3, rl3) else (i2, l2)
              end

            val (ml, mdist) = findBestMatch p
            val () = insertPos p
          in
            if bestRepLen >= 2 andalso bestRepLen >= ml then
              (encodeBit (isMatch, stPos, 1);
               encodeBit (isRep, st, 1);
               if bestRepIdx = 0 then
                 (encodeBit (isRepG0, st, 0);
                  encodeBit (isRep0Long, stPos, 1);
                  encodeLen (repLenProbs, posState, bestRepLen);
                  insertSpan (p + 1, bestRepLen - 1);
                  loop (p + bestRepLen, stateAfterRep st, rep0, rep1, rep2, rep3))
               else
                 let
                   val () = encodeBit (isRepG0, st, 1)
                   val (r0, r1, r2, r3) =
                     if bestRepIdx = 1 then
                       (encodeBit (isRepG1, st, 0); (rep1, rep0, rep2, rep3))
                     else if bestRepIdx = 2 then
                       (encodeBit (isRepG1, st, 1); encodeBit (isRepG2, st, 0); (rep2, rep0, rep1, rep3))
                     else
                       (encodeBit (isRepG1, st, 1); encodeBit (isRepG2, st, 1); (rep3, rep0, rep1, rep2))
                 in
                   encodeLen (repLenProbs, posState, bestRepLen);
                   insertSpan (p + 1, bestRepLen - 1);
                   loop (p + bestRepLen, stateAfterRep st, r0, r1, r2, r3)
                 end)
            else if ml >= 3 then
              (encodeBit (isMatch, stPos, 1);
               encodeBit (isRep, st, 0);
               encodeLen (lenProbs, posState, ml);
               encodeDist (mdist, ml);
               insertSpan (p + 1, ml - 1);
               loop (p + ml, stateAfterMatch st, mdist, rep0, rep1, rep2))
            else if rl0 >= 1 andalso p > rep0 andalso rep0 < dictSize then
              (encodeBit (isMatch, stPos, 1);
               encodeBit (isRep, st, 1);
               encodeBit (isRepG0, st, 0);
               encodeBit (isRep0Long, stPos, 0);
               loop (p + 1, stateAfterShortRep st, rep0, rep1, rep2, rep3))
            else
              (encodeBit (isMatch, stPos, 0);
               encodeLiteral (p, st, rep0);
               loop (p + 1, stateAfterLit st, rep0, rep1, rep2, rep3))
          end

      val finalSt = loop (0, 0, 0, 0, 0, 0)

      val () =
        if #writeEndMarker opts then
          let
            val posState = inputLen mod pbMod
            val stPos = finalSt * 16 + posState
          in
            encodeBit (isMatch, stPos, 1);
            encodeBit (isRep, finalSt, 0);
            encodeLen (lenProbs, posState, 2);
            (* posSlot 63 -> numBits = 30, baseDist = 3 << 30 = 0xC0000000,
               direct 26 ones + align 4 ones -> 0xFFFFFFFF *)
            encodeBitTree (posSlot, 0, 6, 63);
            encodeDirectBits (0wx03FFFFFF, 26);
            encodeReverseBitTree (alignProbs, 0, 4, 15)
          end
        else ()

      val () = (shiftLow (); shiftLow (); shiftLow (); shiftLow (); shiftLow ())
    in
      ByteBuf.toVector out
    end

  (* ---- Public Whole-Buffer & Slice APIs ---- *)

  fun compressRaw (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    encodeRawFinal (opts, data)

  fun decompressRawSlice (p : props, opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val dictSize = checkDictCap (Word32.fromInt (#dictSize p), #maxDictSize opts, 0)
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
    in
      decodeRawCore (#lc p, #lp p, #pb p, dictSize, opts, srcVec, baseOff, len)
    end

  fun compressAlone (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val {lc, lp, pb, dictSize} = #props opts
      val dictSize = validateEncodeProps (#props opts)
      val propByte = encodePropsByte {lc = lc, lp = lp, pb = pb}
      val body = encodeRawFinal (opts, data)
      val out = ByteBuf.new (13 + Word8Vector.length body)
      val u64 =
        if #writeEndMarker opts then IntInf.fromInt (Word8Vector.length data)
        else IntInf.fromInt (Word8Vector.length data)
    in
      ByteBuf.pushByte (out, propByte);
      ByteBuf.pushU32LE (out, Word32.fromInt dictSize);
      ByteBuf.pushU64LE (out, u64);
      ByteBuf.pushBytes (out, body);
      ByteBuf.toVector out
    end

  val unknownSize64 : IntInf.int =
    IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)

  fun decompressAloneSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val () = validateDecodeOpts opts
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
      val () =
        if len < 13 then fail ("TRUNCATED", "truncated .lzma header", baseOff)
        else ()
      val {lc, lp, pb} = decodePropsByte (Word8Vector.sub (srcVec, baseOff))
      val rawDictW = Binary.getU32LE (srcVec, baseOff + 1)
      val dictSize = checkDictCap (rawDictW, #maxDictSize opts, baseOff + 1)
      val hdrSize = Binary.getU64LE (srcVec, baseOff + 5)
      val uncompOpt =
        if hdrSize = unknownSize64 then #uncompressedSize opts
        else SOME hdrSize
      val () =
        case (uncompOpt, #maxOutput opts) of
          (SOME u, SOME m) =>
            if IntInf.> (u, m) then
              fail ("OUTPUT-LIMIT", "LZMA declared uncompressed size exceeds maxOutput limit", baseOff + 5)
            else ()
        | _ => ()
      val effOpts : decode_options = {
        maxOutput = #maxOutput opts,
        maxDictSize = #maxDictSize opts,
        uncompressedSize = uncompOpt
      }
      val {data, consumed} =
        decodeRawCore (lc, lp, pb, dictSize, effOpts, srcVec, baseOff + 13, len - 13)
    in
      {data = data, consumed = 13 + consumed}
    end

  fun decompressAloneWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    #data (decompressAloneSlice opts (Word8VectorSlice.full data))

  fun decompressAlone (data : Word8Vector.vector) : Word8Vector.vector =
    decompressAloneWith defaultDecodeOptions data

  fun compressZip (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val {lc, lp, pb, dictSize} = #props opts
      val dictSize = validateEncodeProps (#props opts)
      val propByte = encodePropsByte {lc = lc, lp = lp, pb = pb}
      val body = encodeRawFinal (opts, data)
      val out = ByteBuf.new (9 + Word8Vector.length body)
    in
      (* PKWARE APPNOTE section 5.8.8: major=19, minor=0, propSize=5 *)
      ByteBuf.pushByte (out, 0w19);
      ByteBuf.pushByte (out, 0w0);
      ByteBuf.pushU16LE (out, 5);
      ByteBuf.pushByte (out, propByte);
      ByteBuf.pushU32LE (out, Word32.fromInt dictSize);
      ByteBuf.pushBytes (out, body);
      ByteBuf.toVector out
    end

  fun decompressZipSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val () = validateDecodeOpts opts
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
      val () =
        if len < 9 then fail ("TRUNCATED", "truncated ZIP LZMA header", baseOff)
        else ()
      val propSize = Binary.getU16LE (srcVec, baseOff + 2)
      val () =
        if propSize <> 5 then
          fail ("LZMA-HEADER", "unsupported ZIP LZMA properties size (expected 5)", baseOff + 2)
        else ()
      val {lc, lp, pb} = decodePropsByte (Word8Vector.sub (srcVec, baseOff + 4))
      val rawDictW = Binary.getU32LE (srcVec, baseOff + 5)
      val dictSize = checkDictCap (rawDictW, #maxDictSize opts, baseOff + 5)
      val {data, consumed} =
        decodeRawCore (lc, lp, pb, dictSize, opts, srcVec, baseOff + 9, len - 9)
    in
      {data = data, consumed = 9 + consumed}
    end

  (* ---- Streaming Inflater & Deflater ---- *)

  datatype inf_kind = InfZip | InfAlone | InfRaw of props

  type inflater = {
    kind : inf_kind,
    opts : decode_options,
    inBuf : ByteBuf.t,
    finished : bool ref
  }

  fun newZipInflater opts : inflater =
    (validateDecodeOpts opts;
     {kind = InfZip, opts = opts, inBuf = ByteBuf.new 4096, finished = ref false})

  fun newAloneInflater opts : inflater =
    (validateDecodeOpts opts;
     {kind = InfAlone, opts = opts, inBuf = ByteBuf.new 4096, finished = ref false})

  fun newRawInflater (p, opts) : inflater =
    (validateDecodeOpts opts;
     {kind = InfRaw p, opts = opts, inBuf = ByteBuf.new 4096, finished = ref false})

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    if !(#finished inf) then
      {out = Word8Vector.fromList [], consumed = 0, finished = true}
    else
      let
        val sliceLen = Word8VectorSlice.length sl
        val () = ByteBuf.pushSlice (#inBuf inf, sl)
        val full = ByteBuf.toVector (#inBuf inf)
        val total = Word8Vector.length full
        val fullSl = Word8VectorSlice.full full
        val res =
          (case #kind inf of
             InfZip => SOME (decompressZipSlice (#opts inf) fullSl)
           | InfAlone => SOME (decompressAloneSlice (#opts inf) fullSl)
           | InfRaw p => SOME (decompressRawSlice (p, #opts inf) fullSl))
          handle Deflate.CompressError {code = "TRUNCATED", ...} => NONE
      in
        case res of
          NONE => {out = Word8Vector.fromList [], consumed = sliceLen, finished = false}
        | SOME {data, consumed = totalConsumed} =>
            let
              val unused = total - totalConsumed
              val consumed = Int.max (0, sliceLen - unused)
            in
              #finished inf := true;
              {out = data, consumed = consumed, finished = true}
            end
      end

  fun finishInflate (inf : inflater) : unit =
    if !(#finished inf) then ()
    else fail ("TRUNCATED", "truncated LZMA stream", ByteBuf.length (#inBuf inf))

  datatype def_kind = DefZip | DefAlone

  type deflater = {
    kind : def_kind,
    opts : encode_options,
    inBuf : ByteBuf.t,
    finished : bool ref
  }

  fun newZipDeflater (opts : encode_options) : deflater =
    (ignore (validateEncodeProps (#props opts));
     {kind = DefZip, opts = opts, inBuf = ByteBuf.new 4096, finished = ref false})

  fun newAloneDeflater (opts : encode_options) : deflater =
    (ignore (validateEncodeProps (#props opts));
     {kind = DefAlone, opts = opts, inBuf = ByteBuf.new 4096, finished = ref false})

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("LZMA-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      (ByteBuf.pushSlice (#inBuf d, sl);
       Word8Vector.fromList [])

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("LZMA-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val data = ByteBuf.toVector (#inBuf d)
        val () = #finished d := true
        val effOpts : encode_options = {
          props = #props (#opts d),
          level = #level (#opts d),
          writeEndMarker = true
        }
      in
        case #kind d of
          DefZip => compressZip effOpts data
        | DefAlone =>
            let
              val {lc, lp, pb, dictSize} = #props effOpts
              val propByte = encodePropsByte {lc = lc, lp = lp, pb = pb}
              val body = encodeRawFinal (effOpts, data)
              val out = ByteBuf.new (13 + Word8Vector.length body)
            in
              ByteBuf.pushByte (out, propByte);
              ByteBuf.pushU32LE (out, Word32.fromInt dictSize);
              ByteBuf.pushU64LE (out, unknownSize64);
              ByteBuf.pushBytes (out, body);
              ByteBuf.toVector out
            end
      end
end
