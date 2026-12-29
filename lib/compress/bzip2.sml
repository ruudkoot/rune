(* BZip2 (`.bz2` and ZIP Method 12) compression and bounded decompression.
   Implements worst-case O(N) SA-IS BWT, MTF + bijective RUNA/RUNB,
   multi-table canonical Huffman, MSB-first block/stream CRC-32, legacy
   randomized-block decode, multi-stream support, and RLE1 bomb caps.

   Implements: BZIP2 *)
structure Bzip2 :> BZIP2 =
struct
  val defaultBlockSize = 9

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun combineCrc (combined : Word32.word, blockCrc : Word32.word) : Word32.word =
    let
      val rot = Word32.orb (Word32.<< (combined, 0w1), Word32.>> (combined, 0w31))
    in
      Word32.xorb (rot, blockCrc)
    end

  (* Legacy libbz2 randomization table for deprecated randomized=1 blocks *)
  val rNums : int vector = Vector.fromList [
    619, 720, 127, 481, 931, 816, 813, 233, 566, 247, 985, 724, 205, 454, 863, 491,
    741, 242, 949, 214, 733, 859, 335, 708, 621, 574, 73, 654, 730, 472, 419, 436,
    278, 496, 867, 210, 399, 680, 480, 51, 878, 465, 811, 169, 869, 675, 611, 697,
    867, 561, 862, 687, 507, 283, 482, 129, 807, 591, 733, 623, 150, 238, 59, 379,
    684, 877, 625, 169, 643, 105, 170, 607, 520, 932, 727, 476, 693, 425, 174, 647,
    73, 122, 335, 530, 442, 853, 695, 249, 445, 515, 909, 545, 703, 919, 874, 474,
    882, 500, 594, 612, 641, 801, 220, 162, 819, 984, 589, 513, 495, 799, 161, 604,
    958, 533, 221, 400, 386, 867, 600, 782, 382, 596, 414, 171, 516, 375, 682, 485,
    911, 276, 98, 553, 163, 354, 666, 933, 424, 341, 533, 870, 227, 730, 475, 186,
    263, 647, 537, 686, 600, 224, 469, 68, 770, 919, 190, 373, 294, 822, 808, 206,
    184, 943, 795, 384, 383, 461, 404, 758, 839, 887, 715, 67, 618, 276, 204, 918,
    873, 777, 604, 560, 951, 160, 578, 722, 79, 804, 96, 409, 713, 940, 652, 934,
    970, 447, 318, 353, 859, 672, 112, 785, 645, 863, 803, 350, 139, 93, 354, 99,
    820, 908, 609, 772, 154, 274, 580, 184, 79, 626, 630, 742, 653, 282, 762, 623,
    680, 81, 927, 626, 789, 125, 411, 521, 938, 300, 821, 78, 343, 175, 128, 250,
    170, 774, 972, 275, 999, 639, 495, 78, 352, 126, 857, 956, 358, 619, 580, 124,
    737, 594, 701, 612, 669, 112, 134, 694, 363, 992, 809, 743, 168, 974, 944, 375,
    748, 52, 600, 747, 642, 182, 862, 81, 344, 805, 988, 739, 511, 655, 814, 334,
    249, 515, 897, 955, 664, 981, 649, 113, 974, 459, 893, 228, 433, 837, 553, 268,
    926, 240, 102, 654, 459, 51, 686, 754, 806, 760, 493, 403, 415, 394, 687, 700,
    946, 670, 656, 610, 738, 392, 760, 799, 887, 653, 978, 321, 576, 617, 626, 502,
    894, 679, 243, 440, 680, 879, 194, 572, 640, 724, 926, 56, 204, 700, 707, 151,
    457, 449, 797, 195, 791, 558, 945, 679, 297, 59, 87, 824, 713, 663, 412, 693,
    342, 606, 134, 108, 571, 364, 631, 212, 174, 643, 304, 329, 343, 97, 430, 751,
    497, 314, 983, 374, 822, 928, 140, 206, 73, 263, 980, 736, 876, 478, 430, 305,
    170, 514, 364, 692, 829, 82, 855, 953, 676, 246, 369, 970, 294, 750, 807, 827,
    150, 790, 288, 923, 804, 378, 215, 828, 592, 281, 565, 555, 710, 82, 896, 831,
    547, 261, 524, 462, 293, 465, 502, 56, 661, 821, 976, 991, 658, 869, 905, 758,
    745, 193, 768, 550, 608, 933, 378, 286, 215, 979, 792, 961, 61, 688, 793, 644,
    986, 403, 106, 366, 905, 644, 372, 567, 466, 434, 645, 210, 389, 550, 919, 135,
    780, 773, 635, 389, 707, 100, 626, 958, 165, 504, 920, 176, 193, 713, 857, 265,
    203, 50, 668, 108, 645, 990, 626, 197, 510, 357, 358, 850, 858, 364, 936, 638
  ]

  fun isBzip2 (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 4 andalso
    Word8Vector.sub (v, 0) = 0wx42 andalso
    Word8Vector.sub (v, 1) = 0wx5A andalso
    Word8Vector.sub (v, 2) = 0wx68 andalso
    let val b3 = Word8.toInt (Word8Vector.sub (v, 3))
    in b3 >= 0x31 andalso b3 <= 0x39 end

  (* ---- O(N) SA-IS Suffix Array for Worst-Case Linear BWT ---- *)

  fun sais (s : int array, n : int, k : int) : int array =
    let
      (* s has length n, s[n - 1] = 0 is the unique smallest sentinel,
         and 0 <= s[i] < k for all i. Returns suffix array sa[0..n-1]. *)
      val isS = Array.array (n, false)
      val () = Array.update (isS, n - 1, true)
      fun classify i =
        if i < 0 then ()
        else
          let
            val si = Array.sub (s, i)
            val sn = Array.sub (s, i + 1)
            val v = if si < sn then true else if si > sn then false else Array.sub (isS, i + 1)
          in
            Array.update (isS, i, v);
            classify (i - 1)
          end
      val () = classify (n - 2)

      fun isLms i = i > 0 andalso Array.sub (isS, i) andalso not (Array.sub (isS, i - 1))

      val bucketSizes = Array.array (k, 0)
      fun countB i =
        if i >= n then ()
        else
          let val c = Array.sub (s, i)
          in Array.update (bucketSizes, c, Array.sub (bucketSizes, c) + 1); countB (i + 1) end
      val () = countB 0

      val bucketHeads = Array.array (k, 0)
      val bucketTails = Array.array (k, 0)
      fun computeBounds () =
        let
          fun go (c, sum) =
            if c >= k then ()
            else
              let val cnt = Array.sub (bucketSizes, c)
              in
                Array.update (bucketHeads, c, sum);
                Array.update (bucketTails, c, sum + cnt - 1);
                go (c + 1, sum + cnt)
              end
        in
          go (0, 0)
        end

      fun induceSort (sa : int array) : unit =
        let
          (* Induce L-type suffixes left-to-right *)
          val () = computeBounds ()
          fun scanL i =
            if i >= n then ()
            else
              let val j = Array.sub (sa, i) - 1
              in
                if j >= 0 andalso not (Array.sub (isS, j)) then
                  let
                    val c = Array.sub (s, j)
                    val pos = Array.sub (bucketHeads, c)
                  in
                    Array.update (sa, pos, j);
                    Array.update (bucketHeads, c, pos + 1)
                  end
                else ();
                scanL (i + 1)
              end
          val () = scanL 0

          (* Induce S-type suffixes right-to-left *)
          val () = computeBounds ()
          fun scanS i =
            if i < 0 then ()
            else
              let val j = Array.sub (sa, i) - 1
              in
                if j >= 0 andalso Array.sub (isS, j) then
                  let
                    val c = Array.sub (s, j)
                    val pos = Array.sub (bucketTails, c)
                  in
                    Array.update (sa, pos, j);
                    Array.update (bucketTails, c, pos - 1)
                  end
                else ();
                scanS (i - 1)
              end
        in
          scanS (n - 1)
        end

      val sa = Array.array (n, ~1)
      val () = computeBounds ()
      fun placeLms i =
        if i >= n then ()
        else
          (if isLms i then
             let
               val c = Array.sub (s, i)
               val pos = Array.sub (bucketTails, c)
             in
               Array.update (sa, pos, i);
               Array.update (bucketTails, c, pos - 1)
             end
           else ();
           placeLms (i + 1))
      val () = placeLms 1
      val () = induceSort sa

      (* Name LMS substrings *)
      val lmsNames = Array.array (n, ~1)
      fun lmsEqual (a, b) =
        let
          fun go (off, started) =
            if a + off >= n orelse b + off >= n then false
            else
              let
                val ca = Array.sub (s, a + off)
                val cb = Array.sub (s, b + off)
                val ta = Array.sub (isS, a + off)
                val tb = Array.sub (isS, b + off)
              in
                if ca <> cb orelse ta <> tb then false
                else if started andalso (isLms (a + off) orelse isLms (b + off)) then
                  isLms (a + off) andalso isLms (b + off)
                else
                  go (off + 1, true)
              end
        in
          go (0, false)
        end

      val curName = ref 0
      val prevLms = ref ~1
      fun namePass i =
        if i >= n then ()
        else
          let val p = Array.sub (sa, i)
          in
            if isLms p then
              (if !prevLms = ~1 then
                 (Array.update (lmsNames, p, 0); prevLms := p)
               else if lmsEqual (!prevLms, p) then
                 Array.update (lmsNames, p, !curName)
               else
                 (curName := !curName + 1;
                  Array.update (lmsNames, p, !curName);
                  prevLms := p))
            else ();
            namePass (i + 1)
          end
      val () = namePass 0

      (* Collect reduced string s1 and lmsPositions *)
      fun countLms (i, acc) =
        if i >= n then acc
        else countLms (i + 1, if Array.sub (lmsNames, i) >= 0 then acc + 1 else acc)
      val m = countLms (0, 0)
      val s1 = Array.array (m, 0)
      val lmsPos = Array.array (m, 0)
      fun fillS1 (i, j) =
        if i >= n then ()
        else
          let val nm = Array.sub (lmsNames, i)
          in
            if nm >= 0 then
              (Array.update (s1, j, nm);
               Array.update (lmsPos, j, i);
               fillS1 (i + 1, j + 1))
            else
              fillS1 (i + 1, j)
          end
      val () = fillS1 (0, 0)

      val numNames = !curName + 1
      val sa1 =
        if numNames < m then
          sais (s1, m, numNames)
        else
          let
            val direct = Array.array (m, 0)
            fun go i =
              if i >= m then ()
              else (Array.update (direct, Array.sub (s1, i), i); go (i + 1))
          in
            go 0; direct
          end

      (* Final induced sort using exact LMS order *)
      fun resetSa i = if i >= n then () else (Array.update (sa, i, ~1); resetSa (i + 1))
      val () = resetSa 0
      val () = computeBounds ()
      fun placeExact i =
        if i < 0 then ()
        else
          let
            val p = Array.sub (lmsPos, Array.sub (sa1, i))
            val c = Array.sub (s, p)
            val pos = Array.sub (bucketTails, c)
          in
            Array.update (sa, pos, p);
            Array.update (bucketTails, c, pos - 1);
            placeExact (i - 1)
          end
      val () = placeExact (m - 1)
      val () = induceSort sa
    in
      sa
    end

  fun bwtTransform (block : Word8Array.array, n : int) : Word8Array.array * int =
    if n <= 1 then
      let val out = Word8Array.tabulate (n, fn i => Word8Array.sub (block, i))
      in (out, 0) end
    else
      let
        val s = Array.array (2 * n + 1, 0)
        fun fill i =
          if i >= n then ()
          else
            let val v = Word8.toInt (Word8Array.sub (block, i)) + 1
            in
              Array.update (s, i, v);
              Array.update (s, n + i, v);
              fill (i + 1)
            end
        val () = fill 0
        val sa = sais (s, 2 * n + 1, 257)
        val out = Word8Array.array (n, 0w0)
        val origPtr = ref 0
        fun collect (i, outIdx) =
          if i >= 2 * n + 1 then ()
          else
            let val p = Array.sub (sa, i)
            in
              if p < n then
                let
                  val () = if p = 0 then origPtr := outIdx else ()
                  val prevIdx = if p = 0 then n - 1 else p - 1
                in
                  Word8Array.update (out, outIdx, Word8Array.sub (block, prevIdx));
                  collect (i + 1, outIdx + 1)
                end
              else
                collect (i + 1, outIdx)
            end
        val () = collect (0, 0)
      in
        (out, !origPtr)
      end

  (* Build canonical MSB-first Huffman encode codes from code lengths *)
  fun buildMsbEncodeCodes (lens : int array, alphaSize : int) : int array =
    let
      val maxLen = 20
      val blCount = Array.array (maxLen + 1, 0)
      fun cnt i =
        if i >= alphaSize then ()
        else
          let val l = Array.sub (lens, i)
          in Array.update (blCount, l, Array.sub (blCount, l) + 1); cnt (i + 1) end
      val () = cnt 0

      val nextCode = Array.array (maxLen + 1, 0)
      fun fillNext (b, code) =
        if b > maxLen then ()
        else
          let val code' = (code + Array.sub (blCount, b - 1)) * 2
          in Array.update (nextCode, b, code'); fillNext (b + 1, code') end
      val () = fillNext (1, 0)

      val codes = Array.array (alphaSize, 0)
      fun assign i =
        if i >= alphaSize then ()
        else
          let
            val l = Array.sub (lens, i)
            val c = Array.sub (nextCode, l)
          in
            Array.update (nextCode, l, c + 1);
            Array.update (codes, i, c);
            assign (i + 1)
          end
      val () = assign 0
    in
      codes
    end

  (* Encode one post-RLE1 block into MSB-first bit writer *)
  fun emitBzip2Block (bw, block : Word8Array.array, blockLen : int, blockCrc : Word32.word) : unit =
    let
      val writeBits = #writeBits bw
      val writeBitsW = #writeBitsW bw

      (* Block magic 0x314159265359 *)
      val () = writeBits (0x314159, 24)
      val () = writeBits (0x265359, 24)
      val () = writeBitsW (blockCrc, 32)
      val () = writeBits (0, 1) (* randomized = 0 *)

      val (bwt, origPtr) = bwtTransform (block, blockLen)
      val () = writeBits (origPtr, 24)

      (* Build symbol map *)
      val inUse = Array.array (256, false)
      fun markUsed i =
        if i >= blockLen then ()
        else (Array.update (inUse, Word8.toInt (Word8Array.sub (bwt, i)), true); markUsed (i + 1))
      val () = markUsed 0

      val unseqToSeq = Array.array (256, 0)
      val nInUseRef = ref 0
      fun buildMap b =
        if b >= 256 then ()
        else
          (if Array.sub (inUse, b) then
             (Array.update (unseqToSeq, b, !nInUseRef);
              nInUseRef := !nInUseRef + 1)
           else ();
           buildMap (b + 1))
      val () = buildMap 0
      val nInUse = !nInUseRef
      val alphaSize = nInUse + 2
      val eobSym = nInUse + 1

      (* Emit 2-level presence bitmap *)
      val inUse16 = Array.array (16, false)
      fun checkGroup g =
        if g >= 16 then ()
        else
          let
            fun any j =
              if j >= 16 then false
              else if Array.sub (inUse, g * 16 + j) then true
              else any (j + 1)
          in
            Array.update (inUse16, g, any 0);
            checkGroup (g + 1)
          end
      val () = checkGroup 0
      fun emitG16 g =
        if g >= 16 then ()
        else (writeBits (if Array.sub (inUse16, g) then 1 else 0, 1); emitG16 (g + 1))
      val () = emitG16 0
      fun emitGroups g =
        if g >= 16 then ()
        else
          (if Array.sub (inUse16, g) then
             let
               fun emitJ j =
                 if j >= 16 then ()
                 else (writeBits (if Array.sub (inUse, g * 16 + j) then 1 else 0, 1); emitJ (j + 1))
             in emitJ 0 end
           else ();
           emitGroups (g + 1))
      val () = emitGroups 0

      (* MTF + bijective RUNA/RUNB encoding *)
      val mtf = Array.tabulate (nInUse, fn i => i)
      val mtfSyms = DynArray.new (Int.max (64, blockLen div 2), 0)
      val symFreq = Array.array (alphaSize, 0)

      fun pushSym s =
        (DynArray.push (mtfSyms, s);
         Array.update (symFreq, s, Array.sub (symFreq, s) + 1))

      fun flushZeroRun z =
        if z <= 0 then ()
        else
          let
            fun go n =
              if n <= 0 then ()
              else
                let val bit = (n - 1) mod 2
                in
                  pushSym bit; (* 0 = RUNA, 1 = RUNB *)
                  go ((n - 1) div 2)
                end
          in
            go z
          end

      fun runMtf (i, zPend) =
        if i >= blockLen then
          (flushZeroRun zPend;
           pushSym eobSym)
        else
          let
            val sym = Array.sub (unseqToSeq, Word8.toInt (Word8Array.sub (bwt, i)))
            val head = Array.sub (mtf, 0)
          in
            if sym = head then
              runMtf (i + 1, zPend + 1)
            else
              let
                val () = flushZeroRun zPend
                fun findAndShift (j, prevVal) =
                  let val cur = Array.sub (mtf, j)
                  in
                    Array.update (mtf, j, prevVal);
                    if cur = sym then j
                    else findAndShift (j + 1, cur)
                  end
                val idx = findAndShift (1, head)
                val () = Array.update (mtf, 0, sym)
                val () = pushSym (idx + 1)
              in
                runMtf (i + 1, 0)
              end
          end
      val () = runMtf (0, 0)

      val nMtf = DynArray.length mtfSyms
      val nGroups =
        if nMtf < 200 then 2
        else if nMtf < 600 then 3
        else if nMtf < 1200 then 4
        else if nMtf < 2400 then 5
        else 6
      val nSelectors = (nMtf + 49) div 50

      (* Initialize per-group code lengths by splitting cumulative symbol frequencies *)
      val groupLens = Array.tabulate (nGroups, fn _ => Array.array (alphaSize, 15))
      val () =
        let
          fun initBands (g, remF, gs) =
            if g >= nGroups then ()
            else
              let
                val tFreq = remF div (nGroups - g)
                fun advance (ge, aFreq) =
                  if ge >= alphaSize - 1 then (ge, aFreq)
                  else if aFreq >= tFreq then (ge, aFreq)
                  else advance (ge + 1, aFreq + Array.sub (symFreq, ge + 1))
                val (ge, aFreq) =
                  if gs >= alphaSize then (alphaSize - 1, 0)
                  else advance (gs, Array.sub (symFreq, gs))
                val arr = Array.sub (groupLens, g)
                fun setL s =
                  if s >= alphaSize then ()
                  else
                    (Array.update (arr, s, if s >= gs andalso s <= ge then 0 else 15);
                     setL (s + 1))
                val () = setL 0
              in
                initBands (g + 1, remF - aFreq, ge + 1)
              end
        in
          initBands (0, nMtf, 0)
        end

      val selectors = Array.array (nSelectors, 0)
      val rfreq = Array.tabulate (nGroups, fn _ => Array.array (alphaSize, 0))

      fun refine iter =
        if iter >= 4 then ()
        else
          let
            fun zeroRfreq g =
              if g >= nGroups then ()
              else
                let
                  val arr = Array.sub (rfreq, g)
                  fun z s = if s >= alphaSize then () else (Array.update (arr, s, 0); z (s + 1))
                in z 0; zeroRfreq (g + 1) end
            val () = zeroRfreq 0

            fun assignChunks (chunkIdx, gs) =
              if gs >= nMtf then ()
              else
                let
                  val ge = Int.min (nMtf - 1, gs + 49)
                  fun costFor g =
                    let
                      val gl = Array.sub (groupLens, g)
                      fun sum (i, acc) =
                        if i > ge then acc
                        else sum (i + 1, acc + Array.sub (gl, DynArray.sub (mtfSyms, i)))
                    in
                      sum (gs, 0)
                    end
                  fun bestG (g, bg, bc) =
                    if g >= nGroups then bg
                    else
                      let val c = costFor g
                      in if c < bc then bestG (g + 1, g, c) else bestG (g + 1, bg, bc) end
                  val chosen = bestG (1, 0, costFor 0)
                  val () = Array.update (selectors, chunkIdx, chosen)
                  val rf = Array.sub (rfreq, chosen)
                  fun bump i =
                    if i > ge then ()
                    else
                      let val s = DynArray.sub (mtfSyms, i)
                      in Array.update (rf, s, Array.sub (rf, s) + 1); bump (i + 1) end
                  val () = bump gs
                in
                  assignChunks (chunkIdx + 1, ge + 1)
                end
            val () = assignChunks (0, 0)

            fun rebuildTables g =
              if g >= nGroups then ()
              else
                let
                  val rf = Array.sub (rfreq, g)
                  val scaled = Array.tabulate (alphaSize, fn s =>
                    let val f = Array.sub (rf, s)
                    in if f > 0 then f * 16 else 1 end)
                  val lens = DeflateHuff.buildCodeLengths (scaled, 17)
                in
                  Array.update (groupLens, g, lens);
                  rebuildTables (g + 1)
                end
            val () = rebuildTables 0
          in
            refine (iter + 1)
          end
      val () = refine 0

      (* Emit nGroups and nSelectors *)
      val () = writeBits (nGroups, 3)
      val () = writeBits (nSelectors, 15)

      (* MTF-encode and emit selectors *)
      val selMtf = Array.tabulate (nGroups, fn i => i)
      fun emitSelectors i =
        if i >= nSelectors then ()
        else
          let
            val target = Array.sub (selectors, i)
            fun find (j, prevVal) =
              let val cur = Array.sub (selMtf, j)
              in
                if j = 0 then
                  if cur = target then 0 else find (1, cur)
                else
                  (Array.update (selMtf, j, prevVal);
                   if cur = target then (Array.update (selMtf, 0, target); j)
                   else find (j + 1, cur))
              end
            val idx = find (0, 0)
            fun emitUnary 0 = writeBits (0, 1)
              | emitUnary k = (writeBits (1, 1); emitUnary (k - 1))
          in
            emitUnary idx;
            emitSelectors (i + 1)
          end
      val () = emitSelectors 0

      (* Emit delta-encoded Huffman length tables *)
      fun emitTables g =
        if g >= nGroups then ()
        else
          let
            val lens = Array.sub (groupLens, g)
            val startLen = Array.sub (lens, 0)
            val () = writeBits (startLen, 5)
            fun emitSyms (s, curr) =
              if s >= alphaSize then ()
              else
                let
                  val target = Array.sub (lens, s)
                  fun adjust c =
                    if c < target then (writeBits (2, 2); adjust (c + 1)) (* 1, 0 = +1 *)
                    else if c > target then (writeBits (3, 2); adjust (c - 1)) (* 1, 1 = -1 *)
                    else writeBits (0, 1)
                in
                  adjust curr;
                  emitSyms (s + 1, target)
                end
          in
            emitSyms (0, startLen);
            emitTables (g + 1)
          end
      val () = emitTables 0

      (* Build canonical MSB codes and emit compressed symbols *)
      val groupCodes = Array.tabulate (nGroups, fn g =>
        buildMsbEncodeCodes (Array.sub (groupLens, g), alphaSize))

      fun emitData (chunkIdx, gs) =
        if gs >= nMtf then ()
        else
          let
            val ge = Int.min (nMtf - 1, gs + 49)
            val g = Array.sub (selectors, chunkIdx)
            val lens = Array.sub (groupLens, g)
            val codes = Array.sub (groupCodes, g)
            fun go i =
              if i > ge then ()
              else
                let val sym = DynArray.sub (mtfSyms, i)
                in
                  writeBits (Array.sub (codes, sym), Array.sub (lens, sym));
                  go (i + 1)
                end
          in
            go gs;
            emitData (chunkIdx + 1, ge + 1)
          end
    in
      emitData (0, 0)
    end

  (* ---- Streaming BZip2 Encoder ---- *)

  type deflater = {
    blockSize100k : int,
    maxBlockLen : int,
    blockBuf : Word8Array.array,
    blockLen : int ref,
    blockCrc : Word32.word ref,
    combinedCrc : Word32.word ref,
    runChar : int ref,
    runLen : int ref,
    headerWritten : bool ref,
    bitBuf : Word64.word ref,
    bitCount : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  fun newDeflater (blockSize100k : int) : deflater =
    if blockSize100k < 1 orelse blockSize100k > 9 then
      fail ("BZIP2-PARAM", "bzip2 blockSize100k must be 1..9", 0)
    else
      let val cap = blockSize100k * 100000
      in
        {blockSize100k = blockSize100k,
         maxBlockLen = cap - 20,
         blockBuf = Word8Array.array (cap, 0w0),
         blockLen = ref 0,
         blockCrc = ref Crc32Bzip2.init,
         combinedCrc = ref 0w0,
         runChar = ref ~1,
         runLen = ref 0,
         headerWritten = ref false,
         bitBuf = ref 0w0,
         bitCount = ref 0,
         totalIn = ref 0,
         totalOut = ref 0,
         finished = ref false}
      end

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#finished d)}

  fun makePersistentBw (d : deflater, out : ByteBuf.t) =
    let
      val bitBuf = #bitBuf d
      val bitCount = #bitCount d

      fun flushBytes () =
        if !bitCount >= 8 then
          let
            val shift = Word.fromInt (!bitCount - 8)
            val b = Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (!bitBuf, shift), 0wxFF)))
          in
            ByteBuf.pushByte (out, b);
            bitCount := !bitCount - 8;
            if !bitCount = 0 then bitBuf := 0w0
            else
              let val mask = Word64.- (Word64.<< (0w1, Word.fromInt (!bitCount)), 0w1)
              in bitBuf := Word64.andb (!bitBuf, mask) end;
            flushBytes ()
          end
        else ()

      fun writeBitsW (v : Word32.word, n : int) =
        if n <= 0 then ()
        else
          let
            val mask = if n = 32 then 0wxFFFFFFFF else Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
            val vw = Word64.andb (Word64.fromLarge (Word32.toLarge v), mask)
          in
            bitBuf := Word64.orb (Word64.<< (!bitBuf, Word.fromInt n), vw);
            bitCount := !bitCount + n;
            flushBytes ()
          end

      fun writeBits (v : int, n : int) = writeBitsW (Word32.fromInt v, n)

      fun alignZero () =
        if !bitCount > 0 then
          let
            val pad = 8 - !bitCount
            val b = Word8.fromInt (Word64.toInt (Word64.andb (Word64.<< (!bitBuf, Word.fromInt pad), 0wxFF)))
          in
            ByteBuf.pushByte (out, b);
            bitBuf := 0w0;
            bitCount := 0
          end
        else ()
    in
      {writeBits = writeBits, writeBitsW = writeBitsW, alignZero = alignZero}
    end

  fun ensureStreamHeader (d : deflater, out : ByteBuf.t) =
    if !(#headerWritten d) then ()
    else
      (ByteBuf.pushByte (out, 0wx42);
       ByteBuf.pushByte (out, 0wx5A);
       ByteBuf.pushByte (out, 0wx68);
       ByteBuf.pushIntByte (out, 0x30 + #blockSize100k d);
       #headerWritten d := true)

  fun flushRleRun (d : deflater) =
    let
      val rl = !(#runLen d)
      val rc = !(#runChar d)
      val buf = #blockBuf d
      val bl = #blockLen d
      val crc = #blockCrc d
    in
      if rl <= 0 then ()
      else
        let
          fun addCrc 0 = ()
            | addCrc k = (crc := Crc32Bzip2.updateByte (!crc, Word8.fromInt rc); addCrc (k - 1))
          val () = addCrc rl
          val b = Word8.fromInt rc
          fun put x = (Word8Array.update (buf, !bl, x); bl := !bl + 1)
        in
          if rl = 1 then put b
          else if rl = 2 then (put b; put b)
          else if rl = 3 then (put b; put b; put b)
          else (put b; put b; put b; put b; put (Word8.fromInt (rl - 4)));
          #runChar d := ~1;
          #runLen d := 0
        end
    end

  fun flushCurrentBlock (d : deflater, out : ByteBuf.t) =
    let
      val () = flushRleRun d
      val bl = !(#blockLen d)
    in
      if bl = 0 then ()
      else
        let
          val () = ensureStreamHeader (d, out)
          val bw = makePersistentBw (d, out)
          val bcrc = Crc32Bzip2.finish (!(#blockCrc d))
        in
          emitBzip2Block (bw, #blockBuf d, bl, bcrc);
          #combinedCrc d := combineCrc (!(#combinedCrc d), bcrc);
          #blockLen d := 0;
          #blockCrc d := Crc32Bzip2.init
        end
    end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("BZIP2-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      let
        val (srcVec, baseOff, len) = Word8VectorSlice.base sl
        val stopOff = baseOff + len
        val out = ByteBuf.new (Int.max (64, len div 2 + 32))
        val () = ensureStreamHeader (d, out)
        val maxBl = #maxBlockLen d

        fun loop i =
          if i >= stopOff then ()
          else
            let
              val b = Word8.toInt (Word8Vector.sub (srcVec, i))
              val rc = !(#runChar d)
              val rl = !(#runLen d)
            in
              if b = rc andalso rl < 255 then
                #runLen d := rl + 1
              else
                (flushRleRun d;
                 if !(#blockLen d) >= maxBl then flushCurrentBlock (d, out) else ();
                 #runChar d := b;
                 #runLen d := 1);
              loop (i + 1)
            end
        val () = loop baseOff
        val () = #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt len)
        val vec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("BZIP2-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val out = ByteBuf.new 256
        val () = ensureStreamHeader (d, out)
        val () = flushCurrentBlock (d, out)
        val bw = makePersistentBw (d, out)
      in
        (* End-of-stream magic 0x177245385090 + combinedCrc + pad to byte *)
        #writeBits bw (0x177245, 24);
        #writeBits bw (0x385090, 24);
        #writeBitsW bw (!(#combinedCrc d), 32);
        #alignZero bw ();
        #finished d := true;
        let
          val vec = ByteBuf.toVector out
          val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
        in
          vec
        end
      end

  fun compress (blockSize100k : int) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val d = newDeflater blockSize100k
      val a = deflateChunk (d, Word8VectorSlice.full data)
      val b = finishDeflate d
    in
      if Word8Vector.length a = 0 then b
      else if Word8Vector.length b = 0 then a
      else Word8Vector.concat [a, b]
    end

  (* ---- BZip2 Incremental Decoder (Whole-Slice & Streaming) ---- *)

  val bzFastBits = 9
  val bzFastSize = 512

  type bz_huff_table = {
    minLen : int,
    maxLen : int,
    limit : int array,
    base : int array,
    perm : int array,
    fastSym : int vector,
    fastLen : int vector
  }

  fun buildBzDecodeTable (lens : int array, alphaSize : int) : bz_huff_table =
    let
      val minL = ref 20
      val maxL = ref 0
      fun scanMinMax i =
        if i >= alphaSize then ()
        else
          let val l = Array.sub (lens, i)
          in
            if l < !minL then minL := l else ();
            if l > !maxL then maxL := l else ();
            scanMinMax (i + 1)
          end
      val () = scanMinMax 0
      val minLen = !minL
      val maxLen = !maxL

      val perm = Array.array (alphaSize, 0)
      val pp = ref 0
      fun fillPerm l =
        if l > maxLen then ()
        else
          let
            fun scan s =
              if s >= alphaSize then ()
              else
                (if Array.sub (lens, s) = l then
                   (Array.update (perm, !pp, s); pp := !pp + 1)
                 else ();
                 scan (s + 1))
          in
            scan 0;
            fillPerm (l + 1)
          end
      val () = fillPerm minLen

      val base = Array.array (23, 0)
      val limit = Array.array (23, ~1)
      fun countBase s =
        if s >= alphaSize then ()
        else
          let val l = Array.sub (lens, s)
          in Array.update (base, l + 1, Array.sub (base, l + 1) + 1); countBase (s + 1) end
      val () = countBase 0
      fun prefixBase i =
        if i >= 23 then ()
        else (Array.update (base, i, Array.sub (base, i) + Array.sub (base, i - 1)); prefixBase (i + 1))
      val () = prefixBase 1

      fun fillLimit (l, vec) =
        if l > maxLen then ()
        else
          let
            val vec' = vec + (Array.sub (base, l + 1) - Array.sub (base, l))
          in
            Array.update (limit, l, vec' - 1);
            fillLimit (l + 1, vec' * 2)
          end
      val () = fillLimit (minLen, 0)

      fun shiftBase l =
        if l > maxLen then ()
        else
          (Array.update (base, l, ((Array.sub (limit, l - 1) + 1) * 2) - Array.sub (base, l));
           shiftBase (l + 1))
      val () = shiftBase (minLen + 1)

      val fastSymArr = Array.array (bzFastSize, ~1)
      val fastLenArr = Array.array (bzFastSize, 0)
      fun fillFast p =
        if p >= alphaSize then ()
        else
          let
            val sym = Array.sub (perm, p)
            val l = Array.sub (lens, sym)
          in
            if l >= 1 andalso l <= bzFastBits then
              let
                val code = p + Array.sub (base, l)
                val maxCodeForL = Word.toInt (Word.<< (0w1, Word.fromInt l))
              in
                if code >= 0 andalso code < maxCodeForL then
                  let
                    val span = Word.toInt (Word.<< (0w1, Word.fromInt (bzFastBits - l)))
                    val start = code * span
                    fun fillSlot k =
                      if k >= span then ()
                      else
                        (if Array.sub (fastLenArr, start + k) = 0 then
                           (Array.update (fastSymArr, start + k, sym);
                            Array.update (fastLenArr, start + k, l))
                         else ();
                         fillSlot (k + 1))
                  in
                    fillSlot 0
                  end
                else ()
              end
            else ();
            fillFast (p + 1)
          end
      val () = fillFast 0
    in
      {minLen = minLen, maxLen = maxLen, limit = limit, base = base, perm = perm,
       fastSym = Array.vector fastSymArr, fastLen = Array.vector fastLenArr}
    end

  type block_hdr = {
    maxBlockLen : int,
    combinedCrc : Word32.word,
    expectedBlockCrc : Word32.word,
    randomized : bool,
    origPtr : int
  }

  datatype inf_state =
      StStreamHdr
    | StBetweenStreams
    | StBlockMagic of {maxBlockLen : int, combinedCrc : Word32.word}
    | StStreamCrc of {combinedCrc : Word32.word}
    | StBlockCrc of {maxBlockLen : int, combinedCrc : Word32.word}
    | StBlockMeta of {maxBlockLen : int, combinedCrc : Word32.word, expectedBlockCrc : Word32.word}
    | StBitmapGroups of block_hdr
    | StBitmapMasks of {
        hdr : block_hdr, usedGroups : int, g : int,
        seqToUnseq : int array, nInUse : int
      }
    | StGroupHeader of {
        hdr : block_hdr, seqToUnseq : int array, nInUse : int
      }
    | StSelectors of {
        hdr : block_hdr, seqToUnseq : int array, nInUse : int,
        nGroups : int, nSelectors : int, selIdx : int,
        selectors : int array, selMtf : int array, unaryCnt : int
      }
    | StTableStart of {
        hdr : block_hdr, seqToUnseq : int array, nInUse : int,
        nGroups : int, nSelectors : int, selectors : int array,
        tables : bz_huff_table list, gIdx : int
      }
    | StTableDeltas of {
        hdr : block_hdr, seqToUnseq : int array, nInUse : int,
        nGroups : int, nSelectors : int, selectors : int array,
        tables : bz_huff_table list, gIdx : int,
        lens : int array, sIdx : int, curr : int, waitingSign : bool
      }
    | StMtfData of {
        hdr : block_hdr, nInUse : int, eobSym : int,
        nSelectors : int, selectors : int array, tables : bz_huff_table vector,
        bwtBuf : Word8Array.array, bwtLen : int ref,
        mtf : int array, groupNo : int ref, groupPos : int ref,
        curTable : bz_huff_table ref,
        runWeight : int ref, runTotal : int ref
      }
    | StFinished
    | StFailed of {code : string, message : string, byteOffset : int}

  type inflater = {
    maxOutput : IntInf.int option,
    multiStream : bool,
    bitBuf : Word64.word ref,
    bitCount : int ref,
    totalIn : IntInf.int ref,
    outTotal : IntInf.int ref,
    state : inf_state ref
  }

  fun newInflater {maxOutput, multiStream} : inflater =
    let
      val () =
        case maxOutput of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
    in
      {maxOutput = maxOutput,
       multiStream = multiStream,
       bitBuf = ref 0w0,
       bitCount = ref 0,
       totalIn = ref 0,
       outTotal = ref 0,
       state = ref StStreamHdr}
    end

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#outTotal inf),
     finished =
       case !(#state inf) of
         StFinished => true
       | StBetweenStreams => true
       | _ => false}

  fun clampOff (n : IntInf.int) : int =
    if IntInf.< (n, 0) then 0
    else
      case Int.maxInt of
        SOME m => if IntInf.> (n, IntInf.fromInt m) then m else IntInf.toInt n
      | NONE => IntInf.toInt n

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
      val stopOff = baseOff + sliceLen
      val pos = ref baseOff
      val chunkIn = ref 0
      val bitBuf = #bitBuf inf
      val bitCount = #bitCount inf
      val totalIn = #totalIn inf
      val outTotal = #outTotal inf
      val state = #state inf
      val maxOutput = #maxOutput inf
      val multiStream = #multiStream inf

      fun syncIn () =
        let val di = !chunkIn
        in
          if di <> 0 then
            (totalIn := IntInf.+ (!totalIn, IntInf.fromInt di);
             chunkIn := 0)
          else ()
        end

      fun curByteOffset () =
        (syncIn ();
         clampOff (IntInf.- (!totalIn, IntInf.fromInt (!bitCount div 8))))

      fun failInf (code, msg) =
        let val off = curByteOffset ()
        in
          state := StFailed {code = code, message = msg, byteOffset = off};
          fail (code, msg, off)
        end

      fun ensureBits n =
        if !bitCount >= n orelse !pos >= stopOff then ()
        else
          let val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (srcVec, !pos)))
          in
            bitBuf := Word64.orb (Word64.<< (!bitBuf, 0w8), b);
            bitCount := !bitCount + 8;
            pos := !pos + 1;
            chunkIn := !chunkIn + 1;
            ensureBits n
          end

      fun dropBits n =
        let val rem = !bitCount - n
        in
          bitCount := rem;
          if rem = 0 then bitBuf := 0w0
          else
            let val mask = Word64.- (Word64.<< (0w1, Word.fromInt rem), 0w1)
            in bitBuf := Word64.andb (!bitBuf, mask) end
        end

      fun takeBits n =
        let
          val shift = Word.fromInt (!bitCount - n)
          val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
          val v = Word64.toInt (Word64.andb (Word64.>> (!bitBuf, shift), mask))
        in
          dropBits n;
          v
        end

      fun takeBitsW32 () =
        let
          val shift = Word.fromInt (!bitCount - 32)
          val v = Word32.fromLarge (Word64.toLarge (Word64.andb (Word64.>> (!bitBuf, shift), 0wxFFFFFFFF)))
        in
          dropBits 32;
          v
        end

      fun alignDropSubByte () =
        let val drop = !bitCount mod 8
        in if drop > 0 then dropBits drop else () end

      fun returnUnusedBytesToSlice () =
        let
          val () = alignDropSubByte ()
          val whole = !bitCount div 8
        in
          if whole > 0 then
            (bitBuf := 0w0;
             bitCount := 0;
             pos := !pos - whole;
             chunkIn := !chunkIn - whole)
          else ()
        end

      fun tryDecodeBzSym ({minLen, maxLen, limit, base, perm, fastSym, fastLen} : bz_huff_table) : int option =
        let
          val () = ensureBits maxLen
          val avail = !bitCount
        in
          if avail < minLen then NONE
          else
            let
              val bb = !bitBuf
              val fastHit =
                if avail >= bzFastBits then
                  let
                    val top9 = Word64.toInt (Word64.andb (Word64.>> (bb, Word.fromInt (avail - bzFastBits)), 0w511))
                    val fl = Vector.sub (fastLen, top9)
                  in
                    if fl > 0 then (dropBits fl; SOME (Vector.sub (fastSym, top9)))
                    else NONE
                  end
                else NONE
            in
              case fastHit of
                SOME s => SOME s
              | NONE =>
                  let
                    fun go (l, code) =
                      if l > maxLen then
                        failInf ("BZIP2-HUFFMAN", "invalid bzip2 Huffman code")
                      else if code <= Array.sub (limit, l) then
                        let val idx = code - Array.sub (base, l)
                        in
                          if idx < 0 orelse idx >= Array.length perm then
                            failInf ("BZIP2-HUFFMAN", "bzip2 Huffman index out of range")
                          else
                            (dropBits l; SOME (Array.sub (perm, idx)))
                        end
                      else if l >= maxLen then
                        failInf ("BZIP2-HUFFMAN", "invalid bzip2 Huffman code")
                      else if l >= avail then
                        NONE
                      else
                        let
                          val shift = Word.fromInt (avail - l - 1)
                          val bit = Word64.toInt (Word64.andb (Word64.>> (bb, shift), 0w1))
                        in
                          go (l + 1, code * 2 + bit)
                        end
                    val initShift = Word.fromInt (avail - minLen)
                    val initMask = Word64.- (Word64.<< (0w1, Word.fromInt minLen), 0w1)
                    val initCode = Word64.toInt (Word64.andb (Word64.>> (bb, initShift), initMask))
                  in
                    go (minLen, initCode)
                  end
            end
        end

      fun finishBlock (hdr : block_hdr, bwtBuf : Word8Array.array, n : int) : Word32.word =
        let
          val origPtr = #origPtr hdr
          val randomized = #randomized hdr
          val expectedBlockCrc = #expectedBlockCrc hdr
          val () =
            if n = 0 orelse origPtr < 0 orelse origPtr >= n then
              failInf ("BZIP2-BLOCK", "bzip2 origPtr out of block bounds")
            else ()

          (* O(N) inverse BWT *)
          val cftab = Array.array (257, 0)
          fun countChars i =
            if i >= n then ()
            else
              let val c = Word8.toInt (Word8Array.sub (bwtBuf, i))
              in Array.update (cftab, c + 1, Array.sub (cftab, c + 1) + 1); countChars (i + 1) end
          val () = countChars 0
          fun prefixChars i =
            if i >= 257 then ()
            else (Array.update (cftab, i, Array.sub (cftab, i) + Array.sub (cftab, i - 1)); prefixChars (i + 1))
          val () = prefixChars 1

          val tt = Array.array (n, 0)
          fun buildTt i =
            if i >= n then ()
            else
              let
                val c = Word8.toInt (Word8Array.sub (bwtBuf, i))
                val p = Array.sub (cftab, c)
              in
                Array.update (cftab, c, p + 1);
                Array.update (tt, p, i);
                buildTt (i + 1)
              end
          val () = buildTt 0

          val bigCap = 536870912
          val bigCapInf = IntInf.fromInt bigCap
          val blockRem = ref (
            case maxOutput of
              NONE => 0
            | SOME lim =>
                let val r = IntInf.- (lim, !outTotal)
                in
                  if IntInf.<= (r, 0) then 0
                  else if IntInf.> (r, bigCapInf) then bigCap
                  else IntInf.toInt r
                end)
          val blockOut = ref 0

          fun checkAdd (count : int) =
            case maxOutput of
              NONE => blockOut := !blockOut + count
            | SOME lim =>
                if count <= !blockRem then
                  (blockRem := !blockRem - count;
                   blockOut := !blockOut + count)
                else
                  let
                    val curTotal = IntInf.+ (!outTotal, IntInf.fromInt (!blockOut))
                    val nextTotal = IntInf.+ (curTotal, IntInf.fromInt count)
                  in
                    if IntInf.> (nextTotal, lim) then
                      failInf ("OUTPUT-LIMIT", "bzip2 decompressed output exceeds maxOutput limit")
                    else
                      let val remAfter = IntInf.- (lim, nextTotal)
                      in
                        blockRem := (if IntInf.> (remAfter, bigCapInf) then bigCap else IntInf.toInt remAfter);
                        blockOut := !blockOut + count
                      end
                  end

          val outBuf = ByteBuf.new (Int.min (65536, n))
          val blockCrc = ref Crc32Bzip2.init
          val rPos = ref 0
          val rToGo = ref 0

          fun nextByte p =
            let val raw = Word8.toInt (Word8Array.sub (bwtBuf, p))
            in
              if not randomized then raw
              else
                let
                  val () =
                    if !rToGo = 0 then
                      (rToGo := Vector.sub (rNums, !rPos);
                       rPos := (!rPos + 1) mod 512)
                    else ()
                  val () = rToGo := !rToGo - 1
                in
                  if !rToGo = 1 then Word.toInt (Word.xorb (Word.fromInt raw, 0w1))
                  else raw
                end
            end

          fun emitExpanded (b, count) =
            let
              val () = checkAdd count
              val wb = Word8.fromInt b
              fun go 0 = ()
                | go k =
                    (ByteBuf.pushByte (outBuf, wb);
                     blockCrc := Crc32Bzip2.updateByte (!blockCrc, wb);
                     go (k - 1))
            in
              go count
            end

          fun walkRle1 (rem, p, prev, runCnt) =
            if rem <= 0 then ()
            else
              let
                val p' = Array.sub (tt, p)
                val b = nextByte p'
              in
                if runCnt = 4 then
                  (emitExpanded (prev, b);
                   walkRle1 (rem - 1, p', ~1, 0))
                else if b = prev then
                  (emitExpanded (b, 1);
                   walkRle1 (rem - 1, p', b, runCnt + 1))
                else
                  (emitExpanded (b, 1);
                   walkRle1 (rem - 1, p', b, 1))
              end
          val () = walkRle1 (n, origPtr, ~1, 0)

          val actualBlockCrc = Crc32Bzip2.finish (!blockCrc)
          val () =
            if actualBlockCrc <> expectedBlockCrc then
              failInf ("BZIP2-CRC", "bzip2 block CRC mismatch")
            else ()
          val () = outTotal := IntInf.+ (!outTotal, IntInf.fromInt (!blockOut))
          val () = syncIn ()
          val vec = ByteBuf.toVector outBuf
          val () = if Word8Vector.length vec > 0 then emit (Word8VectorSlice.full vec) else ()
        in
          combineCrc (#combinedCrc hdr, actualBlockCrc)
        end

      fun step () =
        case !state of
          StFailed {code, message, byteOffset} => fail (code, message, byteOffset)
        | StFinished => ()
        | StBetweenStreams =>
            if !bitCount >= 8 orelse !pos < stopOff then
              (state := StStreamHdr; step ())
            else ()
        | StStreamHdr =>
            let val () = ensureBits 32
            in
              if !bitCount < 32 then ()
              else
                let
                  val b0 = takeBits 8
                  val b1 = takeBits 8
                  val b2 = takeBits 8
                  val b3 = takeBits 8
                in
                  if b0 <> 0x42 orelse b1 <> 0x5A orelse b2 <> 0x68 orelse b3 < 0x31 orelse b3 > 0x39 then
                    failInf ("BZIP2-HEADER", "invalid bzip2 stream header")
                  else
                    (state := StBlockMagic {maxBlockLen = (b3 - 0x30) * 100000, combinedCrc = 0w0};
                     step ())
                end
            end
        | StBlockMagic {maxBlockLen, combinedCrc} =>
            let val () = ensureBits 48
            in
              if !bitCount < 48 then ()
              else
                let
                  val mHi = takeBits 24
                  val mLo = takeBits 24
                in
                  if mHi = 0x177245 andalso mLo = 0x385090 then
                    (state := StStreamCrc {combinedCrc = combinedCrc};
                     step ())
                  else if mHi = 0x314159 andalso mLo = 0x265359 then
                    (state := StBlockCrc {maxBlockLen = maxBlockLen, combinedCrc = combinedCrc};
                     step ())
                  else
                    failInf ("BZIP2-MAGIC", "invalid bzip2 block magic")
                end
            end
        | StStreamCrc {combinedCrc} =>
            let val () = ensureBits 32
            in
              if !bitCount < 32 then ()
              else
                let val expectedCombined = takeBitsW32 ()
                in
                  if expectedCombined <> combinedCrc then
                    failInf ("BZIP2-CRC", "bzip2 combined stream CRC mismatch")
                  else if not multiStream then
                    (returnUnusedBytesToSlice ();
                     state := StFinished)
                  else
                    (alignDropSubByte ();
                     state := StBetweenStreams;
                     step ())
                end
            end
        | StBlockCrc {maxBlockLen, combinedCrc} =>
            let val () = ensureBits 32
            in
              if !bitCount < 32 then ()
              else
                let val expectedBlockCrc = takeBitsW32 ()
                in
                  state := StBlockMeta {
                    maxBlockLen = maxBlockLen,
                    combinedCrc = combinedCrc,
                    expectedBlockCrc = expectedBlockCrc
                  };
                  step ()
                end
            end
        | StBlockMeta {maxBlockLen, combinedCrc, expectedBlockCrc} =>
            let val () = ensureBits 25
            in
              if !bitCount < 25 then ()
              else
                let
                  val randomized = (takeBits 1 = 1)
                  val origPtr = takeBits 24
                  val hdr : block_hdr = {
                    maxBlockLen = maxBlockLen,
                    combinedCrc = combinedCrc,
                    expectedBlockCrc = expectedBlockCrc,
                    randomized = randomized,
                    origPtr = origPtr
                  }
                in
                  state := StBitmapGroups hdr;
                  step ()
                end
            end
        | StBitmapGroups hdr =>
            let val () = ensureBits 16
            in
              if !bitCount < 16 then ()
              else
                let val usedGroups = takeBits 16
                in
                  state := StBitmapMasks {
                    hdr = hdr,
                    usedGroups = usedGroups,
                    g = 0,
                    seqToUnseq = Array.array (256, 0),
                    nInUse = 0
                  };
                  step ()
                end
            end
        | StBitmapMasks {hdr, usedGroups, g, seqToUnseq, nInUse} =>
            let
              fun scanGroups (gi, niu) =
                if gi >= 16 then
                  if niu = 0 then
                    failInf ("BZIP2-BLOCK", "empty bzip2 symbol map")
                  else
                    (state := StGroupHeader {hdr = hdr, seqToUnseq = seqToUnseq, nInUse = niu};
                     step ())
                else
                  let
                    val gbit = Word.toInt (Word.andb (Word.>> (Word.fromInt usedGroups, Word.fromInt (15 - gi)), 0w1))
                  in
                    if gbit = 0 then
                      scanGroups (gi + 1, niu)
                    else
                      let val () = ensureBits 16
                      in
                        if !bitCount < 16 then
                          state := StBitmapMasks {
                            hdr = hdr, usedGroups = usedGroups, g = gi,
                            seqToUnseq = seqToUnseq, nInUse = niu
                          }
                        else
                          let
                            val mask = takeBits 16
                            fun scanJ (j, cnt) =
                              if j >= 16 then cnt
                              else
                                let val bbit = Word.toInt (Word.andb (Word.>> (Word.fromInt mask, Word.fromInt (15 - j)), 0w1))
                                in
                                  if bbit = 1 then
                                    (Array.update (seqToUnseq, cnt, gi * 16 + j);
                                     scanJ (j + 1, cnt + 1))
                                  else scanJ (j + 1, cnt)
                                end
                            val niu' = scanJ (0, niu)
                          in
                            scanGroups (gi + 1, niu')
                          end
                      end
                  end
            in
              scanGroups (g, nInUse)
            end
        | StGroupHeader {hdr, seqToUnseq, nInUse} =>
            let val () = ensureBits 18
            in
              if !bitCount < 18 then ()
              else
                let
                  val nGroups = takeBits 3
                  val nSelectors = takeBits 15
                in
                  if nGroups < 2 orelse nGroups > 6 then
                    failInf ("BZIP2-BLOCK", "invalid bzip2 Huffman group count")
                  else if nSelectors < 1 then
                    failInf ("BZIP2-BLOCK", "invalid bzip2 selector count")
                  else
                    (state := StSelectors {
                       hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                       nGroups = nGroups, nSelectors = nSelectors, selIdx = 0,
                       selectors = Array.array (nSelectors, 0),
                       selMtf = Array.tabulate (nGroups, fn i => i),
                       unaryCnt = 0
                     };
                     step ())
                end
            end
        | StSelectors {hdr, seqToUnseq, nInUse, nGroups, nSelectors, selIdx, selectors, selMtf, unaryCnt} =>
            let
              fun loopSel (si, uc) =
                if si >= nSelectors then
                  (state := StTableStart {
                     hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                     nGroups = nGroups, nSelectors = nSelectors, selectors = selectors,
                     tables = [], gIdx = 0
                   };
                   step ())
                else
                  let val () = ensureBits 1
                  in
                    if !bitCount < 1 then
                      state := StSelectors {
                        hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                        nGroups = nGroups, nSelectors = nSelectors, selIdx = si,
                        selectors = selectors, selMtf = selMtf, unaryCnt = uc
                      }
                    else if takeBits 1 = 1 then
                      if uc + 1 >= nGroups then
                        failInf ("BZIP2-BLOCK", "bzip2 selector MTF index out of range")
                      else
                        loopSel (si, uc + 1)
                    else
                      let
                        val chosen = Array.sub (selMtf, uc)
                        fun shift j =
                          if j <= 0 then Array.update (selMtf, 0, chosen)
                          else (Array.update (selMtf, j, Array.sub (selMtf, j - 1)); shift (j - 1))
                        val () = shift uc
                      in
                        Array.update (selectors, si, chosen);
                        loopSel (si + 1, 0)
                      end
                  end
            in
              loopSel (selIdx, unaryCnt)
            end
        | StTableStart {hdr, seqToUnseq, nInUse, nGroups, nSelectors, selectors, tables, gIdx} =>
            if gIdx >= nGroups then
              let
                val tablesVec = Vector.fromList (List.rev tables)
                val bwtBuf = Word8Array.array (#maxBlockLen hdr, 0w0)
                val mtf = Array.tabulate (nInUse, fn i => Array.sub (seqToUnseq, i))
              in
                state := StMtfData {
                  hdr = hdr, nInUse = nInUse, eobSym = nInUse + 1,
                  nSelectors = nSelectors, selectors = selectors, tables = tablesVec,
                  bwtBuf = bwtBuf, bwtLen = ref 0,
                  mtf = mtf, groupNo = ref 0, groupPos = ref 0,
                  curTable = ref (Vector.sub (tablesVec, Array.sub (selectors, 0))),
                  runWeight = ref 1, runTotal = ref 0
                };
                step ()
              end
            else
              let val () = ensureBits 5
              in
                if !bitCount < 5 then ()
                else
                  let val c0 = takeBits 5
                  in
                    state := StTableDeltas {
                      hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                      nGroups = nGroups, nSelectors = nSelectors, selectors = selectors,
                      tables = tables, gIdx = gIdx,
                      lens = Array.array (nInUse + 2, 0), sIdx = 0, curr = c0, waitingSign = false
                    };
                    step ()
                  end
              end
        | StTableDeltas {hdr, seqToUnseq, nInUse, nGroups, nSelectors, selectors,
                         tables, gIdx, lens, sIdx, curr, waitingSign} =>
            let
              val alphaSize = nInUse + 2
              fun loopSym (si, c, ws) =
                if si >= alphaSize then
                  let val tab = buildBzDecodeTable (lens, alphaSize)
                  in
                    state := StTableStart {
                      hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                      nGroups = nGroups, nSelectors = nSelectors, selectors = selectors,
                      tables = tab :: tables, gIdx = gIdx + 1
                    };
                    step ()
                  end
                else if ws then
                  let val () = ensureBits 1
                  in
                    if !bitCount < 1 then
                      state := StTableDeltas {
                        hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                        nGroups = nGroups, nSelectors = nSelectors, selectors = selectors,
                        tables = tables, gIdx = gIdx,
                        lens = lens, sIdx = si, curr = c, waitingSign = true
                      }
                    else
                      let val c' = c + (if takeBits 1 = 0 then 1 else ~1)
                      in loopSym (si, c', false) end
                  end
                else if c < 1 orelse c > 20 then
                  failInf ("BZIP2-HUFFMAN", "bzip2 code length out of range 1..20")
                else
                  let val () = ensureBits 1
                  in
                    if !bitCount < 1 then
                      state := StTableDeltas {
                        hdr = hdr, seqToUnseq = seqToUnseq, nInUse = nInUse,
                        nGroups = nGroups, nSelectors = nSelectors, selectors = selectors,
                        tables = tables, gIdx = gIdx,
                        lens = lens, sIdx = si, curr = c, waitingSign = false
                      }
                    else if takeBits 1 = 1 then
                      loopSym (si, c, true)
                    else
                      (Array.update (lens, si, c);
                       loopSym (si + 1, c, false))
                  end
            in
              loopSym (sIdx, curr, waitingSign)
            end
        | StMtfData {hdr, nInUse, eobSym, nSelectors, selectors, tables,
                     bwtBuf, bwtLen, mtf, groupNo, groupPos, curTable, runWeight, runTotal} =>
            let
              val maxBlockLen = #maxBlockLen hdr
              fun mtfLoop () =
                let
                  val () =
                    if !groupPos = 0 then
                      (if !groupNo >= nSelectors then
                         failInf ("BZIP2-BLOCK", "bzip2 block exceeds selector count")
                       else ();
                       curTable := Vector.sub (tables, Array.sub (selectors, !groupNo));
                       groupNo := !groupNo + 1;
                       groupPos := 50)
                    else ()
                in
                  case tryDecodeBzSym (!curTable) of
                    NONE => ()
                  | SOME sym =>
                      let val () = groupPos := !groupPos - 1
                      in
                        if sym = 0 orelse sym = 1 then
                          let
                            val add = (sym + 1) * !runWeight
                            val total' = !runTotal + add
                          in
                            if total' > maxBlockLen - !bwtLen then
                              failInf ("BZIP2-BLOCK", "bzip2 RLE2 run exceeds block size")
                            else
                              (runWeight := !runWeight * 2;
                               runTotal := total';
                               mtfLoop ())
                          end
                        else
                          let
                            val rt = !runTotal
                            val () =
                              if rt > 0 then
                                let
                                  val b = Word8.fromInt (Array.sub (mtf, 0))
                                  val base = !bwtLen
                                  fun fill k =
                                    if k >= rt then ()
                                    else (Word8Array.update (bwtBuf, base + k, b); fill (k + 1))
                                in
                                  fill 0;
                                  bwtLen := base + rt;
                                  runWeight := 1;
                                  runTotal := 0
                                end
                              else ()
                          in
                            if sym = eobSym then
                              let val newCombined = finishBlock (hdr, bwtBuf, !bwtLen)
                              in
                                state := StBlockMagic {
                                  maxBlockLen = maxBlockLen,
                                  combinedCrc = newCombined
                                };
                                step ()
                              end
                            else if sym <= nInUse then
                              let
                                val idx = sym - 1
                                val v = Array.sub (mtf, idx)
                                fun shift j =
                                  if j <= 0 then Array.update (mtf, 0, v)
                                  else (Array.update (mtf, j, Array.sub (mtf, j - 1)); shift (j - 1))
                                val () = shift idx
                                val bl = !bwtLen
                              in
                                if bl >= maxBlockLen then
                                  failInf ("BZIP2-BLOCK", "bzip2 block exceeds declared block size")
                                else
                                  (Word8Array.update (bwtBuf, bl, Word8.fromInt v);
                                   bwtLen := bl + 1;
                                   mtfLoop ())
                              end
                            else
                              failInf ("BZIP2-HUFFMAN", "bzip2 symbol out of alphabet range")
                          end
                      end
                end
            in
              mtfLoop ()
            end

      val () = step ()
      val () = syncIn ()
      val finished =
        case !state of
          StFinished => true
        | StBetweenStreams => true
        | _ => false
    in
      {consumed = !pos - baseOff, finished = finished}
    end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit s =
        if Word8VectorSlice.length s > 0 then
          chunks := Word8VectorSlice.vector s :: !chunks
        else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) : unit =
    case !(#state inf) of
      StFinished => ()
    | StBetweenStreams => #state inf := StFinished
    | StFailed {code, message, byteOffset} => fail (code, message, byteOffset)
    | _ => fail ("TRUNCATED", "truncated bzip2 stream", clampOff (!(#totalIn inf)))

  fun decompressSlice (maxOut : IntInf.int option) (sl : Word8VectorSlice.slice) =
    let
      val inf = newInflater {maxOutput = maxOut, multiStream = false}
      val {out, consumed, ...} = inflateChunk (inf, sl)
      val () = finishInflate inf
    in
      {data = out, consumed = consumed}
    end

  fun decompressWithLimit (maxOut : IntInf.int option) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val inf = newInflater {maxOutput = maxOut, multiStream = true}
      val {out, ...} = inflateChunk (inf, Word8VectorSlice.full data)
      val () = finishInflate inf
    in
      out
    end

  val decompressWith = decompressWithLimit

  fun decompress (data : Word8Vector.vector) : Word8Vector.vector =
    decompressWith (SOME (IntInf.fromInt Deflate.defaultMaxOutput)) data
end
