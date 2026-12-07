(* RFC 1951 DEFLATE decompression (9-bit table-driven canonical Huffman,
   overlapping LZ77 copies, bounded output) and compression (32 KiB
   hash-chain LZ77 + Package-Merge length-limited canonical Huffman).

   Implements: DEFLATE *)
structure Deflate : DEFLATE =
struct
  datatype level = Store | Fast | Default | Best

  exception CompressError of {code : string, message : string, byteOffset : int}

  val defaultMaxOutput = 268435456

  fun fail (code, message, byteOffset) =
    raise CompressError {code = code, message = message, byteOffset = byteOffset}

  fun tableErrToMsg DeflateHuff.Oversubscribed = "oversubscribed Huffman tree"
    | tableErrToMsg DeflateHuff.Incomplete = "incomplete Huffman tree"
    | tableErrToMsg DeflateHuff.EmptyTree = "empty Huffman tree"
    | tableErrToMsg DeflateHuff.InvalidLength = "invalid Huffman code length"

  (* ---- Decompression (RFC 1951 inflate) ---- *)

  fun decompressSlice maxOut sl =
    let
      val () =
        case maxOut of
          SOME m =>
            if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()

      val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
      val stopOff = baseOff + sliceLen
      val pos = ref baseOff
      val bitBuf = ref (0w0 : Word32.word)
      val bitCount = ref 0

      fun relOffset () =
        let val off = (!pos - baseOff) - (!bitCount div 8)
        in if off < 0 then 0 else off end

      fun ensureBits n =
        if !bitCount >= n orelse !pos >= stopOff then ()
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (srcVec, !pos)))
          in
            bitBuf := Word32.orb (!bitBuf, Word32.<< (b, Word.fromInt (!bitCount)));
            bitCount := !bitCount + 8;
            pos := !pos + 1;
            ensureBits n
          end

      fun readBits 0 = 0
        | readBits n =
            let
              val () = ensureBits n
            in
              if !bitCount < n then
                fail ("TRUNCATED", "unexpected end of deflate bitstream", relOffset ())
              else
                let
                  val mask = Word32.- (Word32.<< (0w1, Word.fromInt n), 0w1)
                  val v = Word32.toInt (Word32.andb (!bitBuf, mask))
                in
                  bitBuf := Word32.>> (!bitBuf, Word.fromInt n);
                  bitCount := !bitCount - n;
                  v
                end
            end

      fun alignToByte () =
        let
          val drop = !bitCount mod 8
          val () = bitBuf := Word32.>> (!bitBuf, Word.fromInt drop)
          val () = bitCount := !bitCount - drop
          val whole = !bitCount div 8
        in
          pos := !pos - whole;
          bitBuf := 0w0;
          bitCount := 0
        end

      fun readU16LEAligned () =
        if !pos + 2 > stopOff then
          fail ("TRUNCATED", "unexpected end of stored block header", !pos - baseOff)
        else
          let
            val lo = Word8.toInt (Word8Vector.sub (srcVec, !pos))
            val hi = Word8.toInt (Word8Vector.sub (srcVec, !pos + 1))
          in
            pos := !pos + 2;
            lo + hi * 256
          end

      fun decodeSym ({primary, sub, empty} : DeflateHuff.decode_table) =
        if empty then
          fail ("INVALID-HUFFMAN", "symbol decoded from empty Huffman tree", relOffset ())
        else
          let
            val () = ensureBits 9
          in
            if !bitCount = 0 then
              fail ("TRUNCATED", "unexpected end of Huffman stream", relOffset ())
            else
              let
                val idx = Word32.toInt (Word32.andb (!bitBuf, 0w511))
                val entry = Vector.sub (primary, idx)
              in
                if entry > 0 then
                  let val len = entry mod 16
                  in
                    if len > !bitCount then
                      fail ("TRUNCATED", "truncated Huffman code", relOffset ())
                    else
                      (bitBuf := Word32.>> (!bitBuf, Word.fromInt len);
                       bitCount := !bitCount - len;
                       entry div 16)
                  end
                else if entry = 0 then
                  fail ("INVALID-HUFFMAN", "invalid Huffman code", relOffset ())
                else
                  let
                    val raw = ~(entry + 1)
                    val subBits = raw mod 16
                    val subOff = raw div 16
                    val () = ensureBits (9 + subBits)
                    val subMask = Word32.- (Word32.<< (0w1, Word.fromInt subBits), 0w1)
                    val subIdx = Word32.toInt (Word32.andb (Word32.>> (!bitBuf, 0w9), subMask))
                    val subEntry = Vector.sub (sub, subOff + subIdx)
                  in
                    if subEntry = 0 then
                      if !bitCount < 10 then
                        fail ("TRUNCATED", "truncated Huffman code", relOffset ())
                      else
                        fail ("INVALID-HUFFMAN", "invalid long Huffman code", relOffset ())
                    else
                      let val len = subEntry mod 16
                      in
                        if len > !bitCount then
                          fail ("TRUNCATED", "truncated long Huffman code", relOffset ())
                        else
                          (bitBuf := Word32.>> (!bitBuf, Word.fromInt len);
                           bitCount := !bitCount - len;
                           subEntry div 16)
                      end
                  end
              end
          end

      val initCap =
        let
          val guess = Int.max (64, Int.min (65536, sliceLen * 2))
        in
          case maxOut of
            SOME m => Int.min (guess, m)
          | NONE => guess
        end
      val outBuf = ref (Word8Array.array (initCap, 0w0))
      val outLen = ref 0

      fun reserve need =
        let
          val cur = !outLen
          val () =
            case maxOut of
              SOME m =>
                if need > m - cur then
                  fail ("OUTPUT-LIMIT", "decompressed output exceeds maxOutput limit", relOffset ())
                else ()
            | NONE => ()
          val cap = Word8Array.length (!outBuf)
        in
          if cur + need > cap then
            let
              val grown = Int.max (cur + need, Int.max (64, cap * 2))
              val newCap =
                case maxOut of
                  SOME m => Int.min (grown, m)
                | NONE => grown
              val newArr = Word8Array.array (newCap, 0w0)
            in
              Word8Array.copy {src = !outBuf, dst = newArr, di = 0};
              outBuf := newArr
            end
          else ()
        end

      fun emitByte b =
        (reserve 1;
         Word8Array.update (!outBuf, !outLen, b);
         outLen := !outLen + 1)

      fun emitStored n =
        if !pos + n > stopOff then
          fail ("TRUNCATED", "stored block truncated", !pos - baseOff)
        else
          (reserve n;
           if n > 0 then
             Word8ArraySlice.copyVec {
               src = Word8VectorSlice.slice (srcVec, !pos, SOME n),
               dst = !outBuf,
               di = !outLen
             }
           else ();
           pos := !pos + n;
           outLen := !outLen + n)

      fun emitCopy (matchLen, dist) =
        if dist <= 0 orelse dist > !outLen then
          fail ("INVALID-DIST", "back-reference distance exceeds output", relOffset ())
        else
          let
            val () = reserve matchLen
            val arr = !outBuf
            val dstStart = !outLen
            val srcStart = dstStart - dist
            fun copyLoop k =
              if k >= matchLen then ()
              else
                (Word8Array.update (arr, dstStart + k, Word8Array.sub (arr, srcStart + k));
                 copyLoop (k + 1))
          in
            copyLoop 0;
            outLen := dstStart + matchLen
          end

      fun decodeHuffmanBlock (litTab, distTab) =
        let
          fun loop () =
            let val sym = decodeSym litTab
            in
              if sym < 256 then
                (emitByte (Word8.fromInt sym); loop ())
              else if sym = 256 then
                ()
              else if sym <= 285 then
                let
                  val li = sym - 257
                  val extraL = Vector.sub (DeflateHuff.lenExtra, li)
                  val matchLen = Vector.sub (DeflateHuff.lenBase, li) + readBits extraL
                  val dsym = decodeSym distTab
                in
                  if dsym > 29 then
                    fail ("INVALID-DIST", "invalid distance symbol", relOffset ())
                  else
                    let
                      val extraD = Vector.sub (DeflateHuff.distExtra, dsym)
                      val dist = Vector.sub (DeflateHuff.distBase, dsym) + readBits extraD
                    in
                      emitCopy (matchLen, dist);
                      loop ()
                    end
                end
              else
                fail ("INVALID-LEN", "invalid length symbol", relOffset ())
            end
        in
          loop ()
        end

      fun decodeDynamicBlock () =
        let
          val numLit = readBits 5 + 257
          val numDist = readBits 5 + 1
          val numCl = readBits 4 + 4
          val () =
            if numLit > 286 then
              fail ("INVALID-HUFFMAN", "HLIT exceeds 286", relOffset ())
            else ()
          val clLens = Array.array (19, 0)
          fun readCl i =
            if i >= numCl then ()
            else
              (Array.update (clLens, Vector.sub (DeflateHuff.codeLenOrder, i), readBits 3);
               readCl (i + 1))
          val () = readCl 0
          val clTab =
            case DeflateHuff.buildDecodeTable {
                   lens = clLens, start = 0, count = 19, maxBits = 7,
                   allowEmpty = false, allowIncompleteSingle = false
                 } of
              DeflateHuff.Ok t => t
            | DeflateHuff.Err e => fail ("INVALID-HUFFMAN", "code-length tree: " ^ tableErrToMsg e, relOffset ())

          val total = numLit + numDist
          val allLens = Array.array (total, 0)
          fun readAll idx =
            if idx >= total then ()
            else
              let val sym = decodeSym clTab
              in
                if sym <= 15 then
                  (Array.update (allLens, idx, sym);
                   readAll (idx + 1))
                else if sym = 16 then
                  if idx = 0 then
                    fail ("INVALID-HUFFMAN", "repeat code 16 with no previous length", relOffset ())
                  else
                    let
                      val rep = readBits 2 + 3
                      val prev = Array.sub (allLens, idx - 1)
                    in
                      if idx + rep > total then
                        fail ("INVALID-HUFFMAN", "code-length repeat exceeds alphabet", relOffset ())
                      else
                        let
                          fun fill k =
                            if k >= rep then ()
                            else (Array.update (allLens, idx + k, prev); fill (k + 1))
                        in
                          fill 0;
                          readAll (idx + rep)
                        end
                    end
                else if sym = 17 then
                  let val rep = readBits 3 + 3
                  in
                    if idx + rep > total then
                      fail ("INVALID-HUFFMAN", "zero repeat 17 exceeds alphabet", relOffset ())
                    else
                      readAll (idx + rep)
                  end
                else if sym = 18 then
                  let val rep = readBits 7 + 11
                  in
                    if idx + rep > total then
                      fail ("INVALID-HUFFMAN", "zero repeat 18 exceeds alphabet", relOffset ())
                    else
                      readAll (idx + rep)
                  end
                else
                  fail ("INVALID-HUFFMAN", "invalid code-length symbol", relOffset ())
              end
          val () = readAll 0
          val () =
            if Array.sub (allLens, 256) = 0 then
              fail ("INVALID-HUFFMAN", "missing end-of-block symbol 256", relOffset ())
            else ()
          val litTab =
            case DeflateHuff.buildDecodeTable {
                   lens = allLens, start = 0, count = numLit, maxBits = 15,
                   allowEmpty = false, allowIncompleteSingle = true
                 } of
              DeflateHuff.Ok t => t
            | DeflateHuff.Err e => fail ("INVALID-HUFFMAN", "literal/length tree: " ^ tableErrToMsg e, relOffset ())
          val distTab =
            case DeflateHuff.buildDecodeTable {
                   lens = allLens, start = numLit, count = numDist, maxBits = 15,
                   allowEmpty = true, allowIncompleteSingle = true
                 } of
              DeflateHuff.Ok t => t
            | DeflateHuff.Err e => fail ("INVALID-HUFFMAN", "distance tree: " ^ tableErrToMsg e, relOffset ())
        in
          decodeHuffmanBlock (litTab, distTab)
        end

      fun decodeBlocks () =
        let
          val bfinal = readBits 1
          val btype = readBits 2
          val () =
            case btype of
              0 =>
                let
                  val () = alignToByte ()
                  val len = readU16LEAligned ()
                  val nlen = readU16LEAligned ()
                in
                  if len + nlen <> 65535 then
                    fail ("BAD-NLEN", "stored block LEN/NLEN mismatch", !pos - baseOff - 2)
                  else
                    emitStored len
                end
            | 1 => decodeHuffmanBlock (DeflateHuff.fixedLitTable, DeflateHuff.fixedDistTable)
            | 2 => decodeDynamicBlock ()
            | _ => fail ("INVALID-BTYPE", "reserved deflate block type 11", relOffset ())
        in
          if bfinal = 1 then () else decodeBlocks ()
        end

      val () = decodeBlocks ()
      val () = alignToByte ()
      val consumed = !pos - baseOff
      val data = Word8ArraySlice.vector (Word8ArraySlice.slice (!outBuf, 0, SOME (!outLen)))
    in
      {data = data, consumed = consumed}
    end

  fun decompressWithLimit maxOut v =
    #data (decompressSlice maxOut (Word8VectorSlice.full v))

  fun decompress v =
    decompressWithLimit (SOME defaultMaxOutput) v

  (* ---- Compression (RFC 1951 deflate) ---- *)

  fun makeBitWriter initCap =
    let
      val buf = ref (Word8Array.array (Int.max (64, initCap), 0w0))
      val pos = ref 0
      val bitBuf = ref (0w0 : Word32.word)
      val bitCount = ref 0

      fun ensure need =
        let val cap = Word8Array.length (!buf)
        in
          if !pos + need > cap then
            let
              val newCap = Int.max (!pos + need, cap * 2)
              val newArr = Word8Array.array (newCap, 0w0)
            in
              Word8Array.copy {src = !buf, dst = newArr, di = 0};
              buf := newArr
            end
          else ()
        end

      fun putByte b =
        (ensure 1;
         Word8Array.update (!buf, !pos, b);
         pos := !pos + 1)

      fun flushBytes () =
        if !bitCount >= 8 then
          (putByte (Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
           bitBuf := Word32.>> (!bitBuf, 0w8);
           bitCount := !bitCount - 8;
           flushBytes ())
        else ()

      fun writeBits (v, n) =
        if n <= 0 then ()
        else
          (bitBuf := Word32.orb (!bitBuf, Word32.<< (Word32.fromInt v, Word.fromInt (!bitCount)));
           bitCount := !bitCount + n;
           flushBytes ())

      fun alignByte () =
        if !bitCount > 0 then
          (putByte (Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
           bitBuf := 0w0;
           bitCount := 0)
        else ()

      fun writeU16LE x =
        (ensure 2;
         Word8Array.update (!buf, !pos, Word8.fromInt (x mod 256));
         Word8Array.update (!buf, !pos + 1, Word8.fromInt ((x div 256) mod 256));
         pos := !pos + 2)

      fun writeRawSlice (src, off, len) =
        if len <= 0 then ()
        else
          (ensure len;
           Word8ArraySlice.copyVec {
             src = Word8VectorSlice.slice (src, off, SOME len),
             dst = !buf,
             di = !pos
           };
           pos := !pos + len)

      fun pendingBits () = !bitCount

      fun finish () =
        (alignByte ();
         Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, 0, SOME (!pos))))
    in
      {writeBits = writeBits,
       alignByte = alignByte,
       writeU16LE = writeU16LE,
       writeRawSlice = writeRawSlice,
       pendingBits = pendingBits,
       finish = finish}
    end

  fun compressStore input =
    let
      val total = Word8Vector.length input
      val w = makeBitWriter (total + (total div 65535 + 1) * 5 + 8)
      fun emitChunk off =
        let
          val rem = total - off
          val chunkLen = Int.min (65535, rem)
          val isFinal = (off + chunkLen >= total)
          val nlen = 65535 - chunkLen
        in
          #writeBits w (if isFinal then 1 else 0, 1);
          #writeBits w (0, 2);
          #alignByte w ();
          #writeU16LE w chunkLen;
          #writeU16LE w nlen;
          #writeRawSlice w (input, off, chunkLen);
          if isFinal then () else emitChunk (off + chunkLen)
        end
      val () = emitChunk 0
    in
      #finish w ()
    end

  fun compressLz77 (level, input) =
    let
      val inputLen = Word8Vector.length input
      val (maxChain, goodLen, useLazy) =
        case level of
          Fast => (8, 32, false)
        | Default => (64, 128, false)
        | Best => (256, 258, true)
        | Store => (0, 0, false)

      val w = makeBitWriter (Int.max (64, inputLen div 2 + 64))

      val winSize = 32768
      val hashSize = 32768
      val blockCap = 32768

      val head = Array.array (hashSize, ~1)
      val prev = Array.array (winSize, ~1)

      val tokLen = Array.array (blockCap, 0)
      val tokVal = Array.array (blockCap, 0)
      val tokCount = ref 0
      val blockRawStart = ref 0

      val litFreq = Array.array (286, 0)
      val distFreq = Array.array (30, 0)

      fun zeroArray arr =
        let
          val n = Array.length arr
          fun go i = if i >= n then () else (Array.update (arr, i, 0); go (i + 1))
        in
          go 0
        end

      fun byteAt i = Word8.toInt (Word8Vector.sub (input, i))

      fun hash3 i =
        let
          val w0 = Word.fromInt (byteAt i)
          val w1 = Word.fromInt (byteAt (i + 1))
          val w2 = Word.fromInt (byteAt (i + 2))
          val h = Word.xorb (Word.xorb (Word.<< (w0, 0w10), Word.<< (w1, 0w5)), w2)
        in
          Word.toInt (Word.andb (h, 0w32767))
        end

      fun insertPos p =
        if p + 2 >= inputLen then ()
        else
          let
            val h = hash3 p
            val slot = p mod winSize
            val old = Array.sub (head, h)
          in
            Array.update (prev, slot, old);
            Array.update (head, h, p)
          end

      fun findMatch p =
        if p + 2 >= inputLen then (0, 0)
        else
          let
            val h = hash3 p
            val maxLen = Int.min (258, inputLen - p)
            val b0 = Word8Vector.sub (input, p)
            val b1 = Word8Vector.sub (input, p + 1)
            val b2 = Word8Vector.sub (input, p + 2)

            fun measure (c, k) =
              if k >= maxLen then maxLen
              else if Word8Vector.sub (input, c + k) = Word8Vector.sub (input, p + k) then
                measure (c, k + 1)
              else k

            fun walk (cand, steps, bestLen, bestDist) =
              if cand < 0 orelse steps >= maxChain orelse p - cand > winSize then
                (bestLen, bestDist)
              else
                let
                  val nextCand = Array.sub (prev, cand mod winSize)
                  val (bestLen', bestDist') =
                    if bestLen >= 3 andalso
                       Word8Vector.sub (input, cand + bestLen) <> Word8Vector.sub (input, p + bestLen) then
                      (bestLen, bestDist)
                    else if Word8Vector.sub (input, cand) = b0 andalso
                            Word8Vector.sub (input, cand + 1) = b1 andalso
                            Word8Vector.sub (input, cand + 2) = b2 then
                      let val ml = measure (cand, 3)
                      in
                        if ml > bestLen then (ml, p - cand)
                        else (bestLen, bestDist)
                      end
                    else
                      (bestLen, bestDist)
                in
                  if bestLen' >= maxLen orelse bestLen' >= goodLen then
                    (bestLen', bestDist')
                  else if nextCand >= cand then
                    (bestLen', bestDist')
                  else
                    walk (nextCand, steps + 1, bestLen', bestDist')
                end
          in
            walk (Array.sub (head, h), 0, 0, 0)
          end

      fun emitTokens (litLensFn, litCodesFn, distLensFn, distCodesFn) =
        let
          val count = !tokCount
          fun go i =
            if i >= count then ()
            else
              let
                val tl = Array.sub (tokLen, i)
                val tv = Array.sub (tokVal, i)
              in
                if tl = 0 then
                  #writeBits w (litCodesFn tv, litLensFn tv)
                else
                  let
                    val lsym = Vector.sub (DeflateHuff.lenToSym, tl)
                    val li = lsym - 257
                    val lextra = Vector.sub (DeflateHuff.lenExtra, li)
                    val lbase = Vector.sub (DeflateHuff.lenBase, li)
                    val dsym = DeflateHuff.distToSym tv
                    val dextra = Vector.sub (DeflateHuff.distExtra, dsym)
                    val dbase = Vector.sub (DeflateHuff.distBase, dsym)
                  in
                    #writeBits w (litCodesFn lsym, litLensFn lsym);
                    if lextra > 0 then #writeBits w (tl - lbase, lextra) else ();
                    #writeBits w (distCodesFn dsym, distLensFn dsym);
                    if dextra > 0 then #writeBits w (tv - dbase, dextra) else ()
                  end;
                go (i + 1)
              end
          val () = go 0
        in
          #writeBits w (litCodesFn 256, litLensFn 256)
        end

      fun flushBlock (rawEnd, isFinal) =
        let
          val rawStart = !blockRawStart
          val rawLen = rawEnd - rawStart
          val finalBit = if isFinal then 1 else 0
          val () = Array.update (litFreq, 256, 1)

          val curBit = #pendingBits w ()
          val padBits = (8 - ((curBit + 3) mod 8)) mod 8
          val storedBits =
            if rawLen <= 65535 then 3 + padBits + 32 + 8 * rawLen
            else 1000000000

          fun sumExtraBits () =
            let
              fun sumL (i, acc) =
                if i >= 29 then acc
                else
                  sumL (i + 1, acc + Array.sub (litFreq, 257 + i) * Vector.sub (DeflateHuff.lenExtra, i))
              fun sumD (i, acc) =
                if i >= 30 then acc
                else
                  sumD (i + 1, acc + Array.sub (distFreq, i) * Vector.sub (DeflateHuff.distExtra, i))
            in
              sumL (0, 0) + sumD (0, 0)
            end
          val extraTotal = sumExtraBits ()

          fun treePayloadBits (llFn, dlFn) =
            let
              fun sumL (i, acc) =
                if i >= 286 then acc
                else
                  let val f = Array.sub (litFreq, i)
                  in sumL (i + 1, if f > 0 then acc + f * llFn i else acc) end
              fun sumD (i, acc) =
                if i >= 30 then acc
                else
                  let val f = Array.sub (distFreq, i)
                  in sumD (i + 1, if f > 0 then acc + f * dlFn i else acc) end
            in
              sumL (0, 0) + sumD (0, 0) + extraTotal
            end

          val fixedBits =
            3 + treePayloadBits (fn i => Vector.sub (DeflateHuff.fixedLitLens, i), fn _ => 5)

          val litLens = DeflateHuff.buildCodeLengths (litFreq, 15)
          val distLens = DeflateHuff.buildCodeLengths (distFreq, 15)

          fun trimLen (arr, minKeep, i) =
            if i < minKeep then minKeep
            else if Array.sub (arr, i) > 0 then i + 1
            else trimLen (arr, minKeep, i - 1)

          val numLit = trimLen (litLens, 257, 285)
          val numDist = trimLen (distLens, 1, 29)
          val totalCodes = numLit + numDist

          val combined = Array.tabulate (totalCodes, fn i =>
            if i < numLit then Array.sub (litLens, i)
            else Array.sub (distLens, i - numLit))

          (* RLE encode combined code lengths using symbols 0..18 *)
          val rleSym = Array.array (totalCodes, 0)
          val rleExt = Array.array (totalCodes, 0)
          val rleExtBits = Array.array (totalCodes, 0)
          val rleCount = ref 0
          val clFreq = Array.array (19, 0)
          val rleExtraSum = ref 0

          fun addRle (sym, ext, ebits) =
            let val idx = !rleCount
            in
              Array.update (rleSym, idx, sym);
              Array.update (rleExt, idx, ext);
              Array.update (rleExtBits, idx, ebits);
              rleCount := idx + 1;
              Array.update (clFreq, sym, Array.sub (clFreq, sym) + 1);
              rleExtraSum := !rleExtraSum + ebits
            end

          fun encodeRle i =
            if i >= totalCodes then ()
            else
              let
                val v = Array.sub (combined, i)
                fun runLen j =
                  if j < totalCodes andalso Array.sub (combined, j) = v then runLen (j + 1)
                  else j - i
                val r = runLen (i + 1)
              in
                if v = 0 then
                  let
                    fun emitZeros rem =
                      if rem >= 11 then
                        let val take = Int.min (138, rem)
                        in addRle (18, take - 11, 7); emitZeros (rem - take) end
                      else if rem >= 3 then
                        addRle (17, rem - 3, 3)
                      else if rem > 0 then
                        (addRle (0, 0, 0); emitZeros (rem - 1))
                      else ()
                  in
                    emitZeros r
                  end
                else
                  let
                    val () = addRle (v, 0, 0)
                    fun emitNonZeros rem =
                      if rem >= 3 then
                        let val take = Int.min (6, rem)
                        in addRle (16, take - 3, 2); emitNonZeros (rem - take) end
                      else if rem > 0 then
                        (addRle (v, 0, 0); emitNonZeros (rem - 1))
                      else ()
                  in
                    emitNonZeros (r - 1)
                  end;
                encodeRle (i + r)
              end
          val () = encodeRle 0

          (* Ensure code-length tree has >= 2 active symbols so it is always complete *)
          val () =
            let
              fun countActive (i, n, first) =
                if i >= 19 then (n, first)
                else if Array.sub (clFreq, i) > 0 then
                  countActive (i + 1, n + 1, if first < 0 then i else first)
                else countActive (i + 1, n, first)
              val (cnt, first) = countActive (0, 0, ~1)
            in
              if cnt = 1 then
                let val other = if first = 0 then 1 else 0
                in Array.update (clFreq, other, 1) end
              else ()
            end

          val clLens = DeflateHuff.buildCodeLengths (clFreq, 7)

          fun trimCl k =
            if k < 4 then 4
            else if Array.sub (clLens, Vector.sub (DeflateHuff.codeLenOrder, k)) > 0 then k + 1
            else trimCl (k - 1)
          val numCl = trimCl 18

          val clPayloadBits =
            let
              fun go (i, acc) =
                if i >= 19 then acc
                else
                  let val f = Array.sub (clFreq, i)
                  in go (i + 1, if f > 0 then acc + f * Array.sub (clLens, i) else acc) end
            in
              go (0, 0) + !rleExtraSum
            end

          val dynBits =
            3 + 5 + 5 + 4 + 3 * numCl + clPayloadBits +
            treePayloadBits (fn i => Array.sub (litLens, i), fn i => Array.sub (distLens, i))
        in
          if storedBits <= fixedBits andalso storedBits <= dynBits then
            (#writeBits w (finalBit, 1);
             #writeBits w (0, 2);
             #alignByte w ();
             #writeU16LE w rawLen;
             #writeU16LE w (65535 - rawLen);
             #writeRawSlice w (input, rawStart, rawLen))
          else if fixedBits <= dynBits then
            (#writeBits w (finalBit, 1);
             #writeBits w (1, 2);
             emitTokens (
               fn i => Vector.sub (DeflateHuff.fixedLitLens, i),
               fn i => Vector.sub (DeflateHuff.fixedLitCodes, i),
               fn i => Vector.sub (DeflateHuff.fixedDistLens, i),
               fn i => Vector.sub (DeflateHuff.fixedDistCodes, i)))
          else
            let
              val clCodes = DeflateHuff.buildEncodeCodes (clLens, 7)
              val litCodes = DeflateHuff.buildEncodeCodes (litLens, 15)
              val distCodes = DeflateHuff.buildEncodeCodes (distLens, 15)
              fun writeClLens k =
                if k >= numCl then ()
                else
                  (#writeBits w (Array.sub (clLens, Vector.sub (DeflateHuff.codeLenOrder, k)), 3);
                   writeClLens (k + 1))
              val rc = !rleCount
              fun writeRle k =
                if k >= rc then ()
                else
                  let
                    val s = Array.sub (rleSym, k)
                    val eb = Array.sub (rleExtBits, k)
                  in
                    #writeBits w (Array.sub (clCodes, s), Array.sub (clLens, s));
                    if eb > 0 then #writeBits w (Array.sub (rleExt, k), eb) else ();
                    writeRle (k + 1)
                  end
            in
              #writeBits w (finalBit, 1);
              #writeBits w (2, 2);
              #writeBits w (numLit - 257, 5);
              #writeBits w (numDist - 1, 5);
              #writeBits w (numCl - 4, 4);
              writeClLens 0;
              writeRle 0;
              emitTokens (
                fn i => Array.sub (litLens, i),
                fn i => Array.sub (litCodes, i),
                fn i => Array.sub (distLens, i),
                fn i => Array.sub (distCodes, i))
            end;
          tokCount := 0;
          zeroArray litFreq;
          zeroArray distFreq;
          blockRawStart := rawEnd
        end

      fun recordLiteral b =
        let val idx = !tokCount
        in
          Array.update (tokLen, idx, 0);
          Array.update (tokVal, idx, b);
          tokCount := idx + 1;
          Array.update (litFreq, b, Array.sub (litFreq, b) + 1)
        end

      fun recordMatch (ml, dist) =
        let
          val idx = !tokCount
          val lsym = Vector.sub (DeflateHuff.lenToSym, ml)
          val dsym = DeflateHuff.distToSym dist
        in
          Array.update (tokLen, idx, ml);
          Array.update (tokVal, idx, dist);
          tokCount := idx + 1;
          Array.update (litFreq, lsym, Array.sub (litFreq, lsym) + 1);
          Array.update (distFreq, dsym, Array.sub (distFreq, dsym) + 1)
        end

      fun maybeFlush p =
        if p < inputLen andalso (!tokCount >= blockCap orelse p - !blockRawStart >= blockCap) then
          flushBlock (p, false)
        else ()

      fun insertRange (fromPos, toPos) =
        if fromPos >= toPos then ()
        else (insertPos fromPos; insertRange (fromPos + 1, toPos))

      fun scan p =
        if p >= inputLen then
          flushBlock (inputLen, true)
        else
          let
            val (ml, dist) = findMatch p
          in
            if ml >= 3 then
              if useLazy andalso ml < 258 andalso p + 3 < inputLen then
                let
                  val () = insertPos p
                  val (ml2, dist2) = findMatch (p + 1)
                in
                  if ml2 > ml then
                    (recordLiteral (byteAt p);
                     maybeFlush (p + 1);
                     scanWithPending (p + 1, ml2, dist2))
                  else
                    (recordMatch (ml, dist);
                     insertRange (p + 1, p + ml);
                     maybeFlush (p + ml);
                     scan (p + ml))
                end
              else
                (recordMatch (ml, dist);
                 if level = Fast andalso ml > 32 then
                   insertPos p
                 else
                   insertRange (p, p + ml);
                 maybeFlush (p + ml);
                 scan (p + ml))
            else
              (insertPos p;
               recordLiteral (byteAt p);
               maybeFlush (p + 1);
               scan (p + 1))
          end

      and scanWithPending (p, ml, dist) =
        if ml < 258 andalso p + 3 < inputLen then
          let
            val () = insertPos p
            val (ml2, dist2) = findMatch (p + 1)
          in
            if ml2 > ml then
              (recordLiteral (byteAt p);
               maybeFlush (p + 1);
               scanWithPending (p + 1, ml2, dist2))
            else
              (recordMatch (ml, dist);
               insertRange (p + 1, p + ml);
               maybeFlush (p + ml);
               scan (p + ml))
          end
        else
          (recordMatch (ml, dist);
           insertRange (p, p + ml);
           maybeFlush (p + ml);
           scan (p + ml))

      val () = scan 0
    in
      #finish w ()
    end

  fun compress Store input = compressStore input
    | compress level input = compressLz77 (level, input)
end
