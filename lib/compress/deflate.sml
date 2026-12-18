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
            val v = Binary.getU16LE (srcVec, !pos)
          in
            pos := !pos + 2;
            v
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
      val out =
        case maxOut of
          SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
        | NONE => ByteBuf.new initCap

      fun emitByte b =
        ByteBuf.pushByte (out, b)
        handle ByteBuf.CapacityExceeded =>
          fail ("OUTPUT-LIMIT", "decompressed output exceeds maxOutput limit", relOffset ())

      fun emitStored n =
        if !pos + n > stopOff then
          fail ("TRUNCATED", "stored block truncated", !pos - baseOff)
        else
          (ByteBuf.pushSlice (out, Word8VectorSlice.slice (srcVec, !pos, SOME n))
           handle ByteBuf.CapacityExceeded =>
             fail ("OUTPUT-LIMIT", "decompressed output exceeds maxOutput limit", relOffset ());
           pos := !pos + n)

      fun emitCopy (matchLen, dist) =
        if dist <= 0 orelse dist > ByteBuf.length out then
          fail ("INVALID-DIST", "back-reference distance exceeds output", relOffset ())
        else
          ByteBuf.copySelf (out, dist, matchLen)
          handle ByteBuf.CapacityExceeded =>
            fail ("OUTPUT-LIMIT", "decompressed output exceeds maxOutput limit", relOffset ())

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
      val data = ByteBuf.toVector out
    in
      {data = data, consumed = consumed}
    end

  fun decompressWithLimit maxOut v =
    #data (decompressSlice maxOut (Word8VectorSlice.full v))

  fun decompress v =
    decompressWithLimit (SOME defaultMaxOutput) v

  (* ---- Compression (RFC 1951 deflate) ---- *)

  fun compressStore input =
    let
      val total = Word8Vector.length input
      val out = ByteBuf.new (Int.max (64, total + (total div 65535 + 1) * 5 + 8))
      val bw : DeflateHuff.bit_writer = {out = out, bitBuf = ref 0w0, bitCount = ref 0}
      fun emitChunk off =
        let
          val rem = total - off
          val chunkLen = Int.min (65535, rem)
          val isFinal = (off + chunkLen >= total)
          val nlen = 65535 - chunkLen
        in
          DeflateHuff.writeBits (bw, if isFinal then 1 else 0, 1);
          DeflateHuff.writeBits (bw, 0, 2);
          DeflateHuff.alignByte bw;
          ByteBuf.pushU16LE (out, chunkLen);
          ByteBuf.pushU16LE (out, nlen);
          if chunkLen > 0 then
            ByteBuf.pushSlice (out, Word8VectorSlice.slice (input, off, SOME chunkLen))
          else ();
          if isFinal then () else emitChunk (off + chunkLen)
        end
      val () = emitChunk 0
    in
      DeflateHuff.alignByte bw;
      ByteBuf.toVector out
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

      val out = ByteBuf.new (Int.max (64, inputLen div 2 + 64))
      val bw : DeflateHuff.bit_writer = {out = out, bitBuf = ref 0w0, bitCount = ref 0}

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

      fun flushBlock (rawEnd, isFinal) =
        let
          val rawStart = !blockRawStart
          val rawLen = rawEnd - rawStart
          val finalBit = if isFinal then 1 else 0
          fun emitStored () =
            (DeflateHuff.writeBits (bw, finalBit, 1);
             DeflateHuff.writeBits (bw, 0, 2);
             DeflateHuff.alignByte bw;
             ByteBuf.pushU16LE (out, rawLen);
             ByteBuf.pushU16LE (out, 65535 - rawLen);
             if rawLen > 0 then
               ByteBuf.pushSlice (out, Word8VectorSlice.slice (input, rawStart, SOME rawLen))
             else ())
        in
          DeflateHuff.emitDeflateBlock {
            bw = bw,
            isFinal = isFinal,
            rawLen = rawLen,
            emitStored = emitStored,
            tokLen = tokLen,
            tokVal = tokVal,
            tokCount = !tokCount,
            litFreq = litFreq,
            distFreq = distFreq
          };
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
      DeflateHuff.alignByte bw;
      ByteBuf.toVector out
    end

  fun compress Store input = compressStore input
    | compress level input = compressLz77 (level, input)
end
