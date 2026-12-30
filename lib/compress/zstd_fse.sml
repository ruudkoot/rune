(* Internal RFC 8878 FSE (Finite State Entropy / tANS), Zstandard canonical
   Huffman tables, and predefined sequence distributions for lib/compress/zstd.sml.
   Not exported in library.build. *)
structure ZstdFse =
struct
  fun fail (code, msg, off) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = off}

  fun pow2 n = Word.toInt (Word.<< (0w1, Word.fromInt n))

  fun floorLog2 x =
    let
      fun go (v, acc) = if v <= 1 then acc else go (v div 2, acc + 1)
    in
      go (x, 0)
    end

  (* ---- RFC 8878 Appendix A Sequence Code Tables ---- *)

  val llBase : int vector = Vector.fromList [
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
    16, 18, 20, 22, 24, 28, 32, 40, 48, 64, 128, 256, 512, 1024,
    2048, 4096, 8192, 16384, 32768, 65536
  ]

  val llBits : int vector = Vector.fromList [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    1, 1, 1, 1, 2, 2, 3, 3, 4, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16
  ]

  val mlBase : int vector = Vector.fromList [
    3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,
    19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34,
    35, 37, 39, 41, 43, 47, 51, 59, 67, 83, 99, 131, 259, 515,
    1027, 2051, 4099, 8195, 16387, 32771, 65539
  ]

  val mlBits : int vector = Vector.fromList [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    1, 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 7, 8, 9,
    10, 11, 12, 13, 14, 15, 16
  ]

  fun llToCode (ll : int) : int =
    if ll < 16 then ll
    else
      let
        fun scan c =
          if c >= 35 then 35
          else if ll < Vector.sub (llBase, c + 1) then c
          else scan (c + 1)
      in scan 16 end

  fun mlToCode (ml : int) : int =
    if ml <= 34 then ml - 3
    else
      let
        fun scan c =
          if c >= 52 then 52
          else if ml < Vector.sub (mlBase, c + 1) then c
          else scan (c + 1)
      in scan 32 end

  fun ofToCode (ofVal : int) : int = floorLog2 ofVal

  (* ---- Predefined FSE Normalized Distributions (RFC 8878 Appendix A) ---- *)

  val defaultLlNorm : int vector = Vector.fromList [
    4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2, 1, 1, 1, 1, 1,
    ~1, ~1, ~1, ~1
  ]

  val defaultMlNorm : int vector = Vector.fromList [
    1, 4, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    ~1, ~1, ~1, ~1, ~1, ~1, ~1
  ]

  val defaultOfNorm : int vector = Vector.fromList [
    1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, ~1, ~1, ~1, ~1, ~1
  ]

  (* ---- FSE Decode Table ---- *)

  type fse_dtable = {
    accLog : int,
    symbol : int vector,
    nbBits : int vector,
    baseline : int vector
  }

  fun buildRleDTable (sym : int) : fse_dtable =
    {accLog = 0,
     symbol = Vector.fromList [sym],
     nbBits = Vector.fromList [0],
     baseline = Vector.fromList [0]}

  fun buildFseDTable (norm : int vector, accLog : int, errOff : int) : fse_dtable =
    let
      val tableSize = pow2 accLog
      val mask = tableSize - 1
      val step = (tableSize div 2) + (tableSize div 8) + 3
      val numSyms = Vector.length norm
      val symArr = Array.array (tableSize, 0)
      val symNext = Array.array (numSyms, 0)
      val high = ref tableSize

      (* Place -1 ("less than 1") probabilities at high end *)
      fun placeNeg s =
        if s >= numSyms then ()
        else
          let val p = Vector.sub (norm, s)
          in
            if p = ~1 then
              (high := !high - 1;
               Array.update (symArr, !high, s);
               Array.update (symNext, s, 1))
            else if p > 0 then
              Array.update (symNext, s, p)
            else ();
            placeNeg (s + 1)
          end
      val () = placeNeg 0

      val highThresh = !high
      val pos = ref 0
      fun placePos s =
        if s >= numSyms then ()
        else
          let val p = Vector.sub (norm, s)
          in
            if p > 0 then
              let
                fun advance p0 =
                  let val p1 = Word.toInt (Word.andb (Word.fromInt (p0 + step), Word.fromInt mask))
                  in if p1 >= highThresh then advance p1 else p1 end
                fun spread 0 = ()
                  | spread k =
                      let
                        val cur = !pos
                        val () = Array.update (symArr, cur, s)
                        val () = pos := advance cur
                      in
                        spread (k - 1)
                      end
              in
                spread p
              end
            else ();
            placePos (s + 1)
          end
      val () = placePos 0
      val () =
        if !pos <> 0 then
          fail ("ZSTD-FSE", "corrupt FSE table distribution (spread did not wrap to 0)", errOff)
        else ()

      val nbArr = Array.array (tableSize, 0)
      val baseArr = Array.array (tableSize, 0)
      fun fillTrans i =
        if i >= tableSize then ()
        else
          let
            val s = Array.sub (symArr, i)
            val ns = Array.sub (symNext, s)
            val () = Array.update (symNext, s, ns + 1)
            val nb = accLog - floorLog2 ns
            val bl = (ns * pow2 nb) - tableSize
          in
            Array.update (nbArr, i, nb);
            Array.update (baseArr, i, bl);
            fillTrans (i + 1)
          end
      val () = fillTrans 0
    in
      {accLog = accLog,
       symbol = Array.vector symArr,
       nbBits = Array.vector nbArr,
       baseline = Array.vector baseArr}
    end

  val defaultLlDTable : fse_dtable = buildFseDTable (defaultLlNorm, 6, 0)
  val defaultMlDTable : fse_dtable = buildFseDTable (defaultMlNorm, 6, 0)
  val defaultOfDTable : fse_dtable = buildFseDTable (defaultOfNorm, 5, 0)

  (* Parse FSE normalized probability header from srcVec[baseOff..stopOff) *)
  fun readFseTable (srcVec : Word8Vector.vector, baseOff : int, stopOff : int,
                    maxSym : int, maxAccLog : int) : fse_dtable * int =
    let
      val pos = ref baseOff
      val bitBuf = ref (0w0 : Word64.word)
      val bitCount = ref 0

      fun ensureBits n =
        if !bitCount >= n orelse !pos >= stopOff then ()
        else
          let val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (srcVec, !pos)))
          in
            bitBuf := Word64.orb (!bitBuf, Word64.<< (b, Word.fromInt (!bitCount)));
            bitCount := !bitCount + 8;
            pos := !pos + 1;
            ensureBits n
          end

      fun peekBits n =
        (ensureBits n;
         let val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
         in Word64.toInt (Word64.andb (!bitBuf, mask)) end)

      fun dropBits n =
        if !bitCount < n then
          fail ("TRUNCATED", "truncated Zstd FSE table header", !pos)
        else
          (bitBuf := Word64.>> (!bitBuf, Word.fromInt n);
           bitCount := !bitCount - n)

      fun readBits n =
        let
          val () = ensureBits n
          val () =
            if !bitCount < n then fail ("TRUNCATED", "truncated Zstd FSE table header", !pos)
            else ()
          val v = peekBits n
        in
          dropBits n; v
        end

      val accLog = readBits 4 + 5
      val () =
        if accLog > maxAccLog then
          fail ("ZSTD-FSE", "FSE accuracyLog exceeds maximum", baseOff)
        else ()

      val norm = Array.array (maxSym + 1, 0)
      val remaining = ref (pow2 accLog + 1)
      val threshold = ref (pow2 accLog)
      val nbBits = ref (accLog + 1)
      val sym = ref 0
      val prevWasZero = ref false

      fun adjustThreshold () =
        if !remaining < !threshold andalso !nbBits > 1 then
          (nbBits := !nbBits - 1;
           threshold := !threshold div 2;
           adjustThreshold ())
        else ()

      fun loop () =
        if !remaining <= 1 orelse !sym > maxSym then ()
        else if !prevWasZero then
          let
            val r = readBits 2
          in
            sym := !sym + r;
            if r < 3 then prevWasZero := false else ();
            loop ()
          end
        else
          let
            val maxVal = 2 * (!threshold) - 1 - (!remaining)
            val lowBits = !nbBits - 1
            val () = ensureBits (!nbBits)
            val () =
              if !bitCount < lowBits then
                fail ("TRUNCATED", "truncated Zstd FSE probability", !pos)
              else ()
            val low = peekBits lowBits
            val count =
              if low < maxVal then
                (dropBits lowBits; low)
              else
                let
                  val () =
                    if !bitCount < !nbBits then
                      fail ("TRUNCATED", "truncated Zstd FSE probability", !pos)
                    else ()
                  val full = peekBits (!nbBits)
                in
                  dropBits (!nbBits);
                  if full >= !threshold then full - maxVal else full
                end
            val prob = count - 1
            val () = Array.update (norm, !sym, prob)
            val () = sym := !sym + 1
            val () =
              if prob = ~1 then remaining := !remaining - 1
              else remaining := !remaining - prob
            val () =
              if !remaining < 1 then
                fail ("ZSTD-FSE", "FSE normalized probabilities exceed table size", !pos)
              else ()
            val () = prevWasZero := (prob = 0)
            val () = adjustThreshold ()
          in
            loop ()
          end

      val () = loop ()
      val () =
        if !remaining <> 1 then
          fail ("ZSTD-FSE", "FSE normalized probabilities do not sum to table size", !pos)
        else ()
      val usedSyms = Int.min (!sym, maxSym + 1)
      val normVec = Vector.tabulate (usedSyms, fn i => Array.sub (norm, i))
      (* Byte-align: return whole unread bytes from bitBuf *)
      val wholeUnread = !bitCount div 8
      val endPos = !pos - wholeUnread
    in
      (buildFseDTable (normVec, accLog, baseOff), endPos - baseOff)
    end

  (* ---- FSE Encode Table (for Predefined LL/ML/OF) ---- *)

  type fse_ctable = {
    accLog : int,
    stateTable : int vector,
    deltaNbBits : int vector,
    deltaFindState : int vector
  }

  fun buildFseCTable (norm : int vector, accLog : int) : fse_ctable =
    let
      val tableSize = pow2 accLog
      val mask = tableSize - 1
      val step = (tableSize div 2) + (tableSize div 8) + 3
      val numSyms = Vector.length norm
      val cumul = Array.array (numSyms + 1, 0)
      val symArr = Array.array (tableSize, 0)
      val high = ref tableSize

      fun pass1 (s, sum) =
        if s >= numSyms then Array.update (cumul, numSyms, sum)
        else
          let val p = Vector.sub (norm, s)
          in
            Array.update (cumul, s, sum);
            if p = ~1 then
              (high := !high - 1;
               Array.update (symArr, !high, s);
               pass1 (s + 1, sum + 1))
            else if p > 0 then
              pass1 (s + 1, sum + p)
            else
              pass1 (s + 1, sum)
          end
      val () = pass1 (0, 0)

      val highThresh = !high
      val pos = ref 0
      fun placePos s =
        if s >= numSyms then ()
        else
          let val p = Vector.sub (norm, s)
          in
            if p > 0 then
              let
                fun advance p0 =
                  let val p1 = Word.toInt (Word.andb (Word.fromInt (p0 + step), Word.fromInt mask))
                  in if p1 >= highThresh then advance p1 else p1 end
                fun spread 0 = ()
                  | spread k =
                      let val cur = !pos
                      in Array.update (symArr, cur, s); pos := advance cur; spread (k - 1) end
              in spread p end
            else ();
            placePos (s + 1)
          end
      val () = placePos 0

      val cumulCopy = Array.tabulate (numSyms, fn i => Array.sub (cumul, i))
      val stateTable = Array.array (tableSize, 0)
      fun fillStateTable u =
        if u >= tableSize then ()
        else
          let
            val s = Array.sub (symArr, u)
            val idx = Array.sub (cumulCopy, s)
          in
            Array.update (cumulCopy, s, idx + 1);
            Array.update (stateTable, idx, tableSize + u);
            fillStateTable (u + 1)
          end
      val () = fillStateTable 0

      val deltaNbBits = Array.array (numSyms, 0)
      val deltaFindState = Array.array (numSyms, 0)
      fun fillSymbolTrans (s, total) =
        if s >= numSyms then ()
        else
          let val p = Vector.sub (norm, s)
          in
            if p = 0 then
              (Array.update (deltaNbBits, s, (accLog + 1) * 65536 - 65536);
               fillSymbolTrans (s + 1, total))
            else if p = ~1 orelse p = 1 then
              (Array.update (deltaNbBits, s, accLog * 65536 - tableSize);
               Array.update (deltaFindState, s, total - 1);
               fillSymbolTrans (s + 1, total + 1))
            else
              let
                val maxBitsOut = accLog - floorLog2 (p - 1)
                val minStatePlus = p * pow2 maxBitsOut
              in
                Array.update (deltaNbBits, s, maxBitsOut * 65536 - minStatePlus);
                Array.update (deltaFindState, s, total - p);
                fillSymbolTrans (s + 1, total + p)
              end
          end
      val () = fillSymbolTrans (0, 0)
    in
      {accLog = accLog,
       stateTable = Array.vector stateTable,
       deltaNbBits = Array.vector deltaNbBits,
       deltaFindState = Array.vector deltaFindState}
    end

  val defaultLlCTable : fse_ctable = buildFseCTable (defaultLlNorm, 6)
  val defaultMlCTable : fse_ctable = buildFseCTable (defaultMlNorm, 6)
  val defaultOfCTable : fse_ctable = buildFseCTable (defaultOfNorm, 5)

  fun initCState (ct : fse_ctable, sym : int) : int =
    let
      val dnb = Vector.sub (#deltaNbBits ct, sym)
      val nbBitsOut = (dnb + 32768) div 65536
      val valState = nbBitsOut * 65536 - dnb
    in
      Vector.sub (#stateTable ct, valState div pow2 nbBitsOut + Vector.sub (#deltaFindState ct, sym))
    end

  (* Returns (bitsValue, nbBitsToWrite, nextState) *)
  fun encodeFseSym (ct : fse_ctable, state : int, sym : int) : int * int * int =
    let
      val dnb = Vector.sub (#deltaNbBits ct, sym)
      val nbBitsOut = (state + dnb) div 65536
      val bitsVal = Word.toInt (Word.andb (Word.fromInt state, Word.fromInt (pow2 nbBitsOut - 1)))
      val nextState =
        Vector.sub (#stateTable ct,
          (state div pow2 nbBitsOut) + Vector.sub (#deltaFindState ct, sym))
    in
      (bitsVal, nbBitsOut, nextState)
    end

  (* ---- Reverse Bitstream Reader (RFC 8878 sections 3.1.1.3.2 & 4.2.2) ---- *)

  type rev_bits = {
    vec : Word8Vector.vector,
    baseOff : int,
    bytePos : int ref,
    bitBuf : Word64.word ref,
    bitCount : int ref
  }

  fun openRevBits (vec : Word8Vector.vector, baseOff : int, len : int) : rev_bits =
    if len <= 0 then
      fail ("ZSTD-STREAM", "empty Zstd reverse bitstream", baseOff)
    else
      let
        val lastByte = Word8.toInt (Word8Vector.sub (vec, baseOff + len - 1))
        val () =
          if lastByte = 0 then
            fail ("ZSTD-STREAM", "Zstd reverse bitstream last byte is zero (missing sentinel)", baseOff + len - 1)
          else ()
        val highBit = floorLog2 lastByte
        val remBits = highBit (* bits 0..highBit-1 remain after stripping sentinel 1-bit *)
        val mask = Word64.- (Word64.<< (0w1, Word.fromInt remBits), 0w1)
        val initBuf = Word64.andb (Word64.fromInt lastByte, mask)
      in
        {vec = vec,
         baseOff = baseOff,
         bytePos = ref (baseOff + len - 2),
         bitBuf = ref initBuf,
         bitCount = ref remBits}
      end

  fun revBitsRemaining (rb : rev_bits) : int =
    (!(#bytePos rb) - #baseOff rb + 1) * 8 + !(#bitCount rb)

  fun revRefill (rb : rev_bits, need : int) : unit =
    let
      val bc = #bitCount rb
      val bp = #bytePos rb
      val bb = #bitBuf rb
      val base = #baseOff rb
      val vec = #vec rb
      fun go () =
        if !bc >= need orelse !bp < base then ()
        else
          let val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (vec, !bp)))
          in
            bb := Word64.orb (Word64.<< (!bb, 0w8), b);
            bc := !bc + 8;
            bp := !bp - 1;
            go ()
          end
    in
      go ()
    end

  fun revReadBitsW64 (rb : rev_bits, n : int) : Word64.word =
    if n = 0 then 0w0
    else
      let
        val () = revRefill (rb, n)
        val bc = !(#bitCount rb)
      in
        if bc < n then
          fail ("ZSTD-STREAM", "Zstd reverse bitstream underrun", #baseOff rb)
        else
          let
            val shift = Word.fromInt (bc - n)
            val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
            val v = Word64.andb (Word64.>> (!(#bitBuf rb), shift), mask)
            val rem = bc - n
          in
            #bitCount rb := rem;
            if rem = 0 then #bitBuf rb := 0w0
            else
              let val keep = Word64.- (Word64.<< (0w1, Word.fromInt rem), 0w1)
              in #bitBuf rb := Word64.andb (!(#bitBuf rb), keep) end;
            v
          end
      end

  fun revReadBits (rb : rev_bits, n : int) : int =
    Word64.toInt (revReadBitsW64 (rb, n))

  fun revPeekPadded (rb : rev_bits, n : int) : int =
    let
      val () = revRefill (rb, n)
      val bc = !(#bitCount rb)
      val bb = !(#bitBuf rb)
    in
      if bc >= n then
        let
          val shift = Word.fromInt (bc - n)
          val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
        in
          Word64.toInt (Word64.andb (Word64.>> (bb, shift), mask))
        end
      else
        let
          val pad = Word.fromInt (n - bc)
          val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
        in
          Word64.toInt (Word64.andb (Word64.<< (bb, pad), mask))
        end
    end

  (* ---- Zstandard Canonical Huffman Decoder (RFC 8878 section 4.2) ---- *)

  type huff_dtable = {
    maxBits : int,
    sym : Word8Vector.vector,
    nbBits : Word8Vector.vector
  }

  fun buildHuffFromWeights (weights : int array, numWeights : int, errOff : int) : huff_dtable =
    let
      val () =
        if numWeights < 1 orelse numWeights > 255 then
          fail ("ZSTD-HUFFMAN", "invalid Zstd Huffman weight count", errOff)
        else ()
      val weightTotal = ref 0
      fun sumW i =
        if i >= numWeights then ()
        else
          let val w = Array.sub (weights, i)
          in
            if w > 11 then fail ("ZSTD-HUFFMAN", "Zstd Huffman weight > 11", errOff)
            else if w > 0 then weightTotal := !weightTotal + pow2 (w - 1)
            else ();
            sumW (i + 1)
          end
      val () = sumW 0
      val wt = !weightTotal
      val () =
        if wt = 0 then fail ("ZSTD-HUFFMAN", "empty Zstd Huffman weights", errOff)
        else ()
      val maxBits = floorLog2 wt + 1
      val () =
        if maxBits > 11 then fail ("ZSTD-HUFFMAN", "Zstd Huffman maxBits > 11", errOff)
        else ()
      val tableSize = pow2 maxBits
      val leftOver = tableSize - wt
      (* leftOver must be an exact power of 2 *)
      val () =
        if leftOver <= 0 orelse Word.andb (Word.fromInt leftOver, Word.fromInt (leftOver - 1)) <> 0w0 then
          fail ("ZSTD-HUFFMAN", "Zstd Huffman weights do not leave a power-of-2 last weight", errOff)
        else ()
      val lastWeight = floorLog2 leftOver + 1
      val totalSyms = numWeights + 1
      val allWeights = Array.tabulate (totalSyms, fn i =>
        if i < numWeights then Array.sub (weights, i) else lastWeight)

      val rankCount = Array.array (13, 0)
      fun countRanks s =
        if s >= totalSyms then ()
        else
          let val w = Array.sub (allWeights, s)
          in Array.update (rankCount, w, Array.sub (rankCount, w) + 1); countRanks (s + 1) end
      val () = countRanks 0

      val rankStart = Array.array (13, 0)
      fun prefixRanks (w, acc) =
        if w > maxBits then ()
        else
          (Array.update (rankStart, w, acc);
           prefixRanks (w + 1, acc + Array.sub (rankCount, w) * pow2 (w - 1)))
      val () = prefixRanks (1, 0)

      val symArr = Word8Array.array (tableSize, 0w0)
      val nbArr = Word8Array.array (tableSize, 0w0)
      fun fillSyms s =
        if s >= totalSyms then ()
        else
          let val w = Array.sub (allWeights, s)
          in
            if w > 0 then
              let
                val st = Array.sub (rankStart, w)
                val span = pow2 (w - 1)
                val bits = Word8.fromInt (maxBits + 1 - w)
                val ws = Word8.fromInt s
                fun fill k =
                  if k >= span then ()
                  else
                    (Word8Array.update (symArr, st + k, ws);
                     Word8Array.update (nbArr, st + k, bits);
                     fill (k + 1))
              in
                fill 0;
                Array.update (rankStart, w, st + span)
              end
            else ();
            fillSyms (s + 1)
          end
      val () = fillSyms 0
    in
      {maxBits = maxBits, sym = Word8Array.vector symArr, nbBits = Word8Array.vector nbArr}
    end

  fun readHuffTable (srcVec : Word8Vector.vector, baseOff : int, stopOff : int) : huff_dtable * int =
    if baseOff >= stopOff then
      fail ("TRUNCATED", "truncated Zstd Huffman header", baseOff)
    else
      let val hdr = Word8.toInt (Word8Vector.sub (srcVec, baseOff))
      in
        if hdr >= 128 then
          let
            val numWeights = hdr - 127
            val byteLen = (numWeights + 1) div 2
            val () =
              if baseOff + 1 + byteLen > stopOff then
                fail ("TRUNCATED", "truncated Zstd direct Huffman weights", baseOff)
              else ()
            val weights = Array.array (numWeights, 0)
            fun fill i =
              if i >= numWeights then ()
              else
                let
                  val b = Word8.toInt (Word8Vector.sub (srcVec, baseOff + 1 + (i div 2)))
                  val w = if i mod 2 = 0 then b div 16 else b mod 16
                in
                  Array.update (weights, i, w);
                  fill (i + 1)
                end
            val () = fill 0
          in
            (buildHuffFromWeights (weights, numWeights, baseOff), 1 + byteLen)
          end
        else
          let
            val compSize = hdr
            val () =
              if baseOff + 1 + compSize > stopOff then
                fail ("TRUNCATED", "truncated Zstd FSE-compressed Huffman weights", baseOff)
              else ()
            val (fseTab, hdrUsed) = readFseTable (srcVec, baseOff + 1, baseOff + 1 + compSize, 12, 6)
            val streamStart = baseOff + 1 + hdrUsed
            val streamLen = compSize - hdrUsed
            val rb = openRevBits (srcVec, streamStart, streamLen)
            val accLog = #accLog fseTab
            val symV = #symbol fseTab
            val nbV = #nbBits fseTab
            val baseV = #baseline fseTab
            val st1 = ref (revReadBits (rb, accLog))
            val st2 = ref (revReadBits (rb, accLog))
            val weights = Array.array (256, 0)
            val nW = ref 0

            fun pushW w =
              if !nW >= 255 then
                fail ("ZSTD-HUFFMAN", "too many FSE-decoded Huffman weights (> 255)", baseOff)
              else
                (Array.update (weights, !nW, w); nW := !nW + 1)

            fun decodeLoop () =
              let
                val s1 = !st1
                val () = pushW (Vector.sub (symV, s1))
                val nb1 = Vector.sub (nbV, s1)
              in
                if revBitsRemaining rb < nb1 then
                  pushW (Vector.sub (symV, !st2))
                else
                  let
                    val () = st1 := Vector.sub (baseV, s1) + revReadBits (rb, nb1)
                    val s2 = !st2
                    val () = pushW (Vector.sub (symV, s2))
                    val nb2 = Vector.sub (nbV, s2)
                  in
                    if revBitsRemaining rb < nb2 then
                      pushW (Vector.sub (symV, !st1))
                    else
                      (st2 := Vector.sub (baseV, s2) + revReadBits (rb, nb2);
                       decodeLoop ())
                  end
              end
            val () = decodeLoop ()
          in
            (buildHuffFromWeights (weights, !nW, baseOff), 1 + compSize)
          end
      end

  fun decodeHuffStream (tab : huff_dtable, srcVec : Word8Vector.vector,
                        baseOff : int, compLen : int,
                        dst : Word8Array.array, dstOff : int, regenLen : int) : unit =
    let
      val rb = openRevBits (srcVec, baseOff, compLen)
      val maxBits = #maxBits tab
      val symV = #sym tab
      val nbV = #nbBits tab
      fun loop i =
        if i >= regenLen then
          if revBitsRemaining rb <> 0 then
            fail ("ZSTD-HUFFMAN", "trailing unread bits in Zstd Huffman stream", baseOff)
          else ()
        else
          let
            val idx = revPeekPadded (rb, maxBits)
            val s = Word8Vector.sub (symV, idx)
            val nb = Word8.toInt (Word8Vector.sub (nbV, idx))
            val _ = revReadBits (rb, nb)
          in
            Word8Array.update (dst, dstOff + i, s);
            loop (i + 1)
          end
    in
      loop 0
    end

  (* ---- Zstandard Huffman Encoder (direct 4-bit weights + 1/4 streams) ---- *)

  type huff_ctable = {
    maxBits : int,
    numSyms : int,
    weights : int array,
    codes : int array,
    nbBits : int array
  }

  (* Build Zstd canonical Huffman encode table using Package-Merge (maxBits <= 11) *)
  fun buildHuffCTable (freqs : int array) : huff_ctable option =
    let
      val lens = DeflateHuff.buildCodeLengths (freqs, 11)
      fun scan (i, maxL, lastSym, active) =
        if i >= 256 then (maxL, lastSym, active)
        else
          let val l = Array.sub (lens, i)
          in
            if l > 0 then
              scan (i + 1, Int.max (maxL, l), i, active + 1)
            else scan (i + 1, maxL, lastSym, active)
          end
      val (maxBits, lastSym, active) = scan (0, 0, 0, 0)
    in
      if active < 2 orelse maxBits = 0 orelse lastSym > 127 then
        (* Keep direct weight header compact (numWeights <= 128); also handle >127 cleanly *)
        if active < 2 orelse maxBits = 0 then NONE
        else NONE
      else
        let
          val numSyms = lastSym + 1
          val weights = Array.tabulate (numSyms, fn i =>
            let val l = Array.sub (lens, i)
            in if l > 0 then maxBits + 1 - l else 0 end)
          val rankCount = Array.array (13, 0)
          fun cnt s =
            if s >= numSyms then ()
            else
              let val w = Array.sub (weights, s)
              in Array.update (rankCount, w, Array.sub (rankCount, w) + 1); cnt (s + 1) end
          val () = cnt 0
          val rankStart = Array.array (13, 0)
          fun pref (w, acc) =
            if w > maxBits then ()
            else (Array.update (rankStart, w, acc);
                  pref (w + 1, acc + Array.sub (rankCount, w) * pow2 (w - 1)))
          val () = pref (1, 0)
          val codes = Array.array (256, 0)
          val nbBits = Array.array (256, 0)
          fun assign s =
            if s >= numSyms then ()
            else
              let val w = Array.sub (weights, s)
              in
                if w > 0 then
                  let
                    val st = Array.sub (rankStart, w)
                    val span = pow2 (w - 1)
                    val bits = maxBits + 1 - w
                  in
                    Array.update (codes, s, st div span);
                    Array.update (nbBits, s, bits);
                    Array.update (rankStart, w, st + span)
                  end
                else ();
                assign (s + 1)
              end
          val () = assign 0
        in
          SOME {maxBits = maxBits, numSyms = numSyms, weights = weights, codes = codes, nbBits = nbBits}
        end
    end

  fun encodeHuffStream (ct : huff_ctable, src : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    let
      val out = ByteBuf.new (Int.max (16, len))
      val bitBuf = ref (0w0 : Word64.word)
      val bitCount = ref 0
      val codes = #codes ct
      val nbBits = #nbBits ct

      fun flushBytes () =
        if !bitCount >= 8 then
          (ByteBuf.pushByte (out, Word8.fromInt (Word64.toInt (Word64.andb (!bitBuf, 0wxFF))));
           bitBuf := Word64.>> (!bitBuf, 0w8);
           bitCount := !bitCount - 8;
           flushBytes ())
        else ()

      fun writeLsb (v : int, n : int) =
        (bitBuf := Word64.orb (!bitBuf, Word64.<< (Word64.fromInt v, Word.fromInt (!bitCount)));
         bitCount := !bitCount + n;
         flushBytes ())

      (* Emit symbols in REVERSE order so reverse bitreader reads forward! *)
      fun go i =
        if i < off then ()
        else
          let
            val s = Word8.toInt (Word8Vector.sub (src, i))
            val c = Array.sub (codes, s)
            val nb = Array.sub (nbBits, s)
          in
            writeLsb (c, nb);
            go (i - 1)
          end
      val () = go (off + len - 1)
      (* Sentinel 1-bit *)
      val () = writeLsb (1, 1)
      val () =
        if !bitCount > 0 then
          ByteBuf.pushByte (out, Word8.fromInt (Word64.toInt (Word64.andb (!bitBuf, 0wxFF))))
        else ()
    in
      ByteBuf.toVector out
    end
end
