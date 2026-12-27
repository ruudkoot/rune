(* Internal classic LHarc / LArc / PMarc byte-stream codecs for `lib/compress`:
   -lh1- (encode + decode), -lzs- (encode + decode), -lz5- (encode + decode),
   and -pm2- (bounded decode with GHSA-j2m3-h278-rrg9 guard).
   Not exported in library.build (docs/plans/lib/lha.md, M2). *)
structure LzhClassic =
struct
  fun fail (code, msg) =
    raise Deflate.CompressError {byteOffset = 0, code = code, message = msg}

  (* ===================================================================== *)
  (* 1. -lh1- (4 KiB LZSS + 314-symbol Dynamic/Adaptive Huffman)           *)
  (* ===================================================================== *)

  val lh1RingSize = 4096
  val lh1NumCodes = 314
  val lh1NumNodes = 627 (* 314 * 2 - 1 *)
  val lh1ReorderLimit = 32768
  val lh1MaxMatch = 60
  val lh1Threshold = 3

  val (lh1OffLookup, lh1OffLens, lh1OffCodes) : int vector * int vector * int vector =
    let
      val fdist = [1, 3, 8, 12, 24, 16]
      val lookup = Array.array (256, 0)
      val lens = Array.array (64, 0)
      val codes = Array.array (64, 0)
      val codeR = ref 0
      val offR = ref 0
      fun loopDist (_, []) = ()
        | loopDist (i, cnt :: rest) =
            let
              val len = i + 3
              val step = LzhHuff.pow2 (8 - len)
              fun loopJ j =
                if j >= cnt then ()
                else
                  let
                    val c = !codeR
                    val oIdx = !offR
                    fun fill k =
                      if k >= step then ()
                      else (Array.update (lookup, c + k, oIdx); fill (k + 1))
                  in
                    fill 0;
                    Array.update (lens, oIdx, len);
                    Array.update (codes, oIdx, c div step);
                    codeR := c + step;
                    offR := oIdx + 1;
                    loopJ (j + 1)
                  end
            in
              loopJ 0;
              loopDist (i + 1, rest)
            end
      val () = loopDist (0, fdist)
    in
      (Array.vector lookup, Array.vector lens, Array.vector codes)
    end

  type lh1_tree = {
    leaf : bool array,
    childIdx : int array,
    parent : int array,
    freq : int array,
    group : int array,
    leafNodes : int array,
    groups : int array,
    numGroups : int ref,
    groupLeader : int array
  }

  fun newLh1Tree () : lh1_tree =
    let
      val leaf = Array.array (lh1NumNodes, false)
      val childIdx = Array.array (lh1NumNodes, 0)
      val parent = Array.array (lh1NumNodes, 0)
      val freq = Array.array (lh1NumNodes, 0)
      val group = Array.array (lh1NumNodes, 0)
      val leafNodes = Array.array (lh1NumCodes, 0)
      val groups = Array.tabulate (lh1NumNodes, fn i => i)
      val numGroups = ref 0
      val groupLeader = Array.array (lh1NumNodes, 0)

      fun allocGrp () =
        let val g = Array.sub (groups, !numGroups)
        in numGroups := !numGroups + 1; g end

      val leafGrp = allocGrp ()
      fun initLeaves i =
        if i >= lh1NumCodes then ()
        else
          let val ni = lh1NumNodes - 1 - i
          in
            Array.update (leaf, ni, true);
            Array.update (childIdx, ni, i);
            Array.update (freq, ni, 1);
            Array.update (group, ni, leafGrp);
            Array.update (groupLeader, leafGrp, ni);
            Array.update (leafNodes, i, ni);
            initLeaves (i + 1)
          end
      val () = initLeaves 0

      fun initBranches (ni, ch) =
        if ni < 0 then ()
        else
          let
            val f = Array.sub (freq, ch) + Array.sub (freq, ch - 1)
            val g =
              if f = Array.sub (freq, ni + 1) then Array.sub (group, ni + 1)
              else allocGrp ()
          in
            Array.update (leaf, ni, false);
            Array.update (childIdx, ni, ch);
            Array.update (parent, ch, ni);
            Array.update (parent, ch - 1, ni);
            Array.update (freq, ni, f);
            Array.update (group, ni, g);
            Array.update (groupLeader, g, ni);
            initBranches (ni - 1, ch - 2)
          end
      val () = initBranches (lh1NumNodes - 1 - lh1NumCodes, lh1NumNodes - 1)
    in
      {leaf = leaf, childIdx = childIdx, parent = parent, freq = freq,
       group = group, leafNodes = leafNodes, groups = groups,
       numGroups = numGroups, groupLeader = groupLeader}
    end

  fun lh1Increment (t : lh1_tree, code : int) : unit =
    let
      val leaf = #leaf t
      val childIdx = #childIdx t
      val parent = #parent t
      val freq = #freq t
      val group = #group t
      val leafNodes = #leafNodes t
      val groups = #groups t
      val numGroups = #numGroups t
      val groupLeader = #groupLeader t

      fun allocGrp () =
        let val g = Array.sub (groups, !numGroups)
        in numGroups := !numGroups + 1; g end

      fun freeGrp g =
        (numGroups := !numGroups - 1;
         Array.update (groups, !numGroups, g))

      fun reconstruct () =
        let
          val tmpLeafC = Array.array (lh1NumCodes, 0)
          val tmpLeafF = Array.array (lh1NumCodes, 0)
          fun collect (i, k) =
            if i >= lh1NumNodes then ()
            else if Array.sub (leaf, i) then
              (Array.update (tmpLeafC, k, Array.sub (childIdx, i));
               Array.update (tmpLeafF, k, (Array.sub (freq, i) + 1) div 2);
               collect (i + 1, k + 1))
            else collect (i + 1, k)
          val () = collect (0, 0)

          fun build (i, leafIdx, ch) =
            if i < 0 then ()
            else
              let
                fun copyUntilTwo (ii, li) =
                  if ch - ii >= 2 then (ii, li)
                  else
                    let val c = Array.sub (tmpLeafC, li)
                        val f = Array.sub (tmpLeafF, li)
                    in
                      Array.update (leaf, ii, true);
                      Array.update (childIdx, ii, c);
                      Array.update (freq, ii, f);
                      Array.update (leafNodes, c, ii);
                      copyUntilTwo (ii - 1, li - 1)
                    end
                val (i1, li1) = copyUntilTwo (i, leafIdx)
                val fSum = Array.sub (freq, ch) + Array.sub (freq, ch - 1)
                fun copyHigher (ii, li) =
                  if li >= 0 andalso fSum >= Array.sub (tmpLeafF, li) then
                    let val c = Array.sub (tmpLeafC, li)
                        val f = Array.sub (tmpLeafF, li)
                    in
                      Array.update (leaf, ii, true);
                      Array.update (childIdx, ii, c);
                      Array.update (freq, ii, f);
                      Array.update (leafNodes, c, ii);
                      copyHigher (ii - 1, li - 1)
                    end
                  else (ii, li)
                val (i2, li2) = copyHigher (i1, li1)
              in
                Array.update (leaf, i2, false);
                Array.update (freq, i2, fSum);
                Array.update (childIdx, i2, ch);
                Array.update (parent, ch, i2);
                Array.update (parent, ch - 1, i2);
                build (i2 - 1, li2, ch - 2)
              end
          val () = build (lh1NumNodes - 1, lh1NumCodes - 1, lh1NumNodes - 1)

          fun resetGrps i = if i >= lh1NumNodes then () else (Array.update (groups, i, i); resetGrps (i + 1))
          val () = (resetGrps 0; numGroups := 0)
          val g0 = allocGrp ()
          val () = (Array.update (group, 0, g0); Array.update (groupLeader, g0, 0))
          fun assignGrps i =
            if i >= lh1NumNodes then ()
            else
              (if Array.sub (freq, i) = Array.sub (freq, i - 1) then
                 Array.update (group, i, Array.sub (group, i - 1))
               else
                 let val g = allocGrp ()
                 in Array.update (group, i, g); Array.update (groupLeader, g, i) end;
               assignGrps (i + 1))
        in
          assignGrps 1
        end

      val () = if Array.sub (freq, 0) >= lh1ReorderLimit then reconstruct () else ()
      val () = Array.update (freq, 0, Array.sub (freq, 0) + 1)

      fun makeLeader ni =
        let
          val g = Array.sub (group, ni)
          val li = Array.sub (groupLeader, g)
        in
          if li = ni then ni
          else
            let
              val lfN = Array.sub (leaf, ni)
              val ciN = Array.sub (childIdx, ni)
              val lfL = Array.sub (leaf, li)
              val ciL = Array.sub (childIdx, li)
            in
              Array.update (leaf, ni, lfL);
              Array.update (childIdx, ni, ciL);
              Array.update (leaf, li, lfN);
              Array.update (childIdx, li, ciN);
              if lfL then Array.update (leafNodes, ciL, ni)
              else (Array.update (parent, ciL, ni); Array.update (parent, ciL - 1, ni));
              if lfN then Array.update (leafNodes, ciN, li)
              else (Array.update (parent, ciN, li); Array.update (parent, ciN - 1, li));
              li
            end
        end

      fun bump ni =
        let
          val f' = Array.sub (freq, ni) + 1
          val () = Array.update (freq, ni, f')
          val g = Array.sub (group, ni)
          val otherF = Array.sub (freq, ni - 1)
          val otherG = Array.sub (group, ni - 1)
        in
          if ni < lh1NumNodes - 1 andalso g = Array.sub (group, ni + 1) then
            (Array.update (groupLeader, g, Array.sub (groupLeader, g) + 1);
             if f' = otherF then Array.update (group, ni, otherG)
             else
               let val ng = allocGrp ()
               in Array.update (group, ni, ng); Array.update (groupLeader, ng, ni) end)
          else if f' = otherF then
            (freeGrp g; Array.update (group, ni, otherG))
          else ()
        end

      fun walkUp ni =
        if ni = 0 then ()
        else
          let val li = makeLeader ni
          in bump li; walkUp (Array.sub (parent, li)) end
    in
      walkUp (Array.sub (leafNodes, code))
    end

  datatype lh1_state =
      Lh1Walk of int
    | Lh1OffTop of int
    | Lh1OffLow of {matchLen : int, top6 : int}
    | Lh1Done

  type lh1_inflater = {
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    ring : Word8Array.array,
    ringPos : int ref,
    tree : lh1_tree,
    state : lh1_state ref,
    bits : Word32.word ref,
    nbits : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newLh1Inflater (expectedSize : IntInf.int, maxOutput : IntInf.int option) : lh1_inflater =
    let val done0 = (expectedSize = IntInf.fromInt 0)
    in
      {expectedSize = expectedSize,
       maxOutput = maxOutput,
       ring = Word8Array.array (lh1RingSize, 0wx20),
       ringPos = ref 0,
       tree = newLh1Tree (),
       state = ref (if done0 then Lh1Done else Lh1Walk 0),
       bits = ref 0w0,
       nbits = ref 0,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       finished = ref done0}
    end

  fun inflateLh1Into (inf : lh1_inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val inLen = Word8VectorSlice.length sl
      val inPos = ref 0
      val bitsR = #bits inf
      val nbitsR = #nbits inf
      val totalInR = #totalIn inf
      val totalOutR = #totalOut inf
      val ring = #ring inf
      val ringPosR = #ringPos inf
      val expSize = #expectedSize inf
      val maxOutOpt = #maxOutput inf
      val finR = #finished inf
      val state = #state inf
      val tree = #tree inf
      val outArr = Word8Array.array (4096, 0w0)
      val outLen = ref 0

      fun flushOut () =
        let val n = !outLen
        in
          if n > 0 then
            (let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (outArr, 0, SOME n))
             in outLen := 0; emit (Word8VectorSlice.full v) end)
          else ()
        end

      fun emitByte (b : Word8.word) =
        let
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt 1)
          val () = case maxOutOpt of SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "LZH -lh1- exceeds maxOutput") else () | NONE => ()
          val () = if IntInf.> (nextOut, expSize) then fail ("OUTPUT-LIMIT", "LZH -lh1- exceeds expectedSize") else ()
          val rp = !ringPosR
          val () = Word8Array.update (ring, rp, b)
          val () = ringPosR := (if rp + 1 >= lh1RingSize then 0 else rp + 1)
          val () = totalOutR := nextOut
          val op0 = !outLen
          val () = Word8Array.update (outArr, op0, b)
          val () = outLen := op0 + 1
        in if op0 + 1 >= 4096 then flushOut () else () end

      fun fillBits () =
        while !nbitsR <= 24 andalso !inPos < inLen do
          let val b32 = Word32.fromLargeWord (Word8.toLargeWord (Word8VectorSlice.sub (sl, !inPos)))
          in
            inPos := !inPos + 1;
            totalInR := IntInf.+ (!totalInR, IntInf.fromInt 1);
            bitsR := Word32.orb (Word32.<< (!bitsR, 0w8), b32);
            nbitsR := !nbitsR + 8
          end

      fun takeBits k =
        (fillBits ();
         if !nbitsR < k then NONE
         else
           let
             val nb = !nbitsR
             val v = Word32.toInt (Word32.andb (Word32.>> (!bitsR, Word.fromInt (nb - k)), LzhHuff.mask32 k))
             val nb' = nb - k
           in nbitsR := nb'; bitsR := Word32.andb (!bitsR, LzhHuff.mask32 nb'); SOME v end)

      fun decodeOffTop () =
        (fillBits ();
         let val nb = !nbitsR
         in
           if nb = 0 then NONE
           else
             let
               val top8 =
                 if nb >= 8 then Word32.toInt (Word32.andb (Word32.>> (!bitsR, Word.fromInt (nb - 8)), 0wxFF))
                 else Word32.toInt (Word32.andb (Word32.<< (!bitsR, Word.fromInt (8 - nb)), 0wxFF))
               val off = Vector.sub (lh1OffLookup, top8)
               val need = Vector.sub (lh1OffLens, off)
             in
               if need > nb then NONE
               else
                 let val nb' = nb - need
                 in nbitsR := nb'; bitsR := Word32.andb (!bitsR, LzhHuff.mask32 nb'); SOME off end
             end
         end)

      fun loop () =
        if !finR then ()
        else if !totalOutR = expSize then (finR := true; state := Lh1Done)
        else
          let
            val progressed =
              case !state of
                Lh1Done => (finR := true; false)
              | Lh1Walk nd =>
                  if Array.sub (#leaf tree, nd) then
                    let val code = Array.sub (#childIdx tree, nd)
                        val () = lh1Increment (tree, code)
                    in
                      if code < 256 then
                        (emitByte (Word8.fromInt code);
                         if !totalOutR = expSize then (finR := true; state := Lh1Done) else state := Lh1Walk 0;
                         true)
                      else
                        (state := Lh1OffTop (code - 256 + lh1Threshold); true)
                    end
                  else
                    (case takeBits 1 of
                       NONE => false
                     | SOME b =>
                         (state := Lh1Walk (Array.sub (#childIdx tree, nd) - b); true))
              | Lh1OffTop mLen =>
                  (case decodeOffTop () of
                     NONE => false
                   | SOME top6 => (state := Lh1OffLow {matchLen = mLen, top6 = top6}; true))
              | Lh1OffLow {matchLen, top6} =>
                  (case takeBits 6 of
                     NONE => false
                   | SOME low6 =>
                       let
                         val off = top6 * 64 + low6
                         val start = (!ringPosR - off + lh1RingSize - 1) mod lh1RingSize
                         fun cp i =
                           if i >= matchLen then ()
                           else (emitByte (Word8Array.sub (ring, (start + i) mod lh1RingSize)); cp (i + 1))
                       in
                         cp 0;
                         if !totalOutR = expSize then (finR := true; state := Lh1Done) else state := Lh1Walk 0;
                         true
                       end)
          in if progressed then loop () else () end

      val () = if !finR then () else loop ()
      val () = flushOut ()
    in
      {consumed = !inPos, finished = !finR}
    end

  val classicHashSize = 4096
  val classicHashMask = 4095
  val classicMaxChain = 64

  fun classicHash3 (b0 : Word8.word, b1 : Word8.word, b2 : Word8.word) : int =
    let
      val w0 = Word.fromInt (Word8.toInt b0)
      val w1 = Word.fromInt (Word8.toInt b1)
      val w2 = Word.fromInt (Word8.toInt b2)
      val h = Word.xorb (Word.<< (Word.xorb (Word.<< (w0, 0w4), w1), 0w4), w2)
    in Word.toInt (Word.andb (h, Word.fromInt classicHashMask)) end

  fun shiftClassicHash (head : int array, prev : int array, absPosR : int ref, ringSize : int) : unit =
    let
      val cur = !absPosR
      val rawShift = cur - ringSize
      val shift = rawShift - (rawShift mod ringSize)
    in
      if shift <= 0 then ()
      else
        let
          fun adj (a, n, i) =
            if i >= n then ()
            else
              let val v = Array.sub (a, i) - shift
              in Array.update (a, i, if v < 0 then ~1 else v); adj (a, n, i + 1) end
        in
          adj (head, Array.length head, 0);
          adj (prev, Array.length prev, 0);
          absPosR := cur - shift
        end
    end

  type lh1_deflater = {
    tree : lh1_tree,
    bw : LzhHuff.bit_writer,
    ring : Word8Array.array,
    ringPos : int ref,
    absPos : int ref,
    head : int array,
    prev : int array,
    look : Word8Array.array,
    lookLen : int ref,
    lookPos : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newLh1Deflater () : lh1_deflater = {
    tree = newLh1Tree (),
    bw = LzhHuff.newBitWriter 4096,
    ring = Word8Array.array (lh1RingSize, 0wx20),
    ringPos = ref 0,
    absPos = ref 0,
    head = Array.array (classicHashSize, ~1),
    prev = Array.array (lh1RingSize, ~1),
    look = Word8Array.array (8192, 0w0),
    lookLen = ref 0,
    lookPos = ref 0,
    totalIn = ref (IntInf.fromInt 0),
    totalOut = ref (IntInf.fromInt 0),
    finished = ref false
  }

  fun lh1EmitCode (d : lh1_deflater, code : int) : unit =
    let
      val t = #tree d
      fun collect (ni, acc) =
        if ni = 0 then acc
        else
          let
            val p = Array.sub (#parent t, ni)
            val bit = Array.sub (#childIdx t, p) - ni
          in collect (p, bit :: acc) end
      val bits = collect (Array.sub (#leafNodes t, code), [])
      val bw = #bw d
      val () = List.app (fn b => LzhHuff.putBits (bw, 1, b)) bits
    in
      lh1Increment (t, code)
    end

  fun lh1EncodeAvail (d : lh1_deflater, flushing : bool) : unit =
    let
      val ring = #ring d
      val head = #head d
      val prev = #prev d
      val absPosR = #absPos d
      val look = #look d
      val lookLen = !(#lookLen d)
      val minRem = if flushing then 0 else lh1MaxMatch + 2
      val bw = #bw d
      val maxDist = lh1RingSize - 1

      fun pushRing b =
        let val rp = !(#ringPos d)
        in Word8Array.update (ring, rp, b); #ringPos d := (if rp + 1 >= lh1RingSize then 0 else rp + 1) end

      fun insHash (t : int, lp : int) : int =
        let
          val h = classicHash3 (Word8Array.sub (look, lp), Word8Array.sub (look, lp + 1), Word8Array.sub (look, lp + 2))
          val old = Array.sub (head, h)
        in
          Array.update (head, h, t);
          Array.update (prev, t mod lh1RingSize, old);
          old
        end

      fun bestMatch (lp, rem, curT, cand0) =
        let
          val maxL = Int.min (lh1MaxMatch, rem)
          val rp = !(#ringPos d)
          val b0 = Word8Array.sub (look, lp)
          val b1 = Word8Array.sub (look, lp + 1)
          val b2 = Word8Array.sub (look, lp + 2)
          fun walk (cand, steps, bestL, bestOff) =
            if cand < 0 orelse steps <= 0 then (bestL, bestOff)
            else
              let val dist = curT - cand
              in
                if dist <= 0 orelse dist > maxDist then (bestL, bestOff)
                else
                  let
                    val s = (rp - dist + lh1RingSize) mod lh1RingSize
                    fun srcByte k =
                      if k < dist then Word8Array.sub (ring, (s + k) mod lh1RingSize)
                      else Word8Array.sub (look, lp + k - dist)
                    val nextCand = Array.sub (prev, cand mod lh1RingSize)
                    val (bestL', bestOff') =
                      if srcByte 0 = b0 andalso srcByte 1 = b1 andalso srcByte 2 = b2 then
                        let
                          fun ml k =
                            if k >= maxL then k
                            else if srcByte k = Word8Array.sub (look, lp + k) then ml (k + 1)
                            else k
                          val l = ml 3
                        in
                          if l > bestL then (l, dist - 1) else (bestL, bestOff)
                        end
                      else (bestL, bestOff)
                  in
                    if bestL' >= maxL orelse nextCand >= cand then (bestL', bestOff')
                    else walk (nextCand, steps - 1, bestL', bestOff')
                  end
              end
        in
          if maxL < lh1Threshold then (0, 0) else walk (cand0, classicMaxChain, 0, 0)
        end

      fun step () =
        let val lp = !(#lookPos d)
            val rem = lookLen - lp
        in
          if rem <= minRem orelse rem <= 0 then ()
          else
            let
              val () = if !absPosR >= 1000000000 then shiftClassicHash (head, prev, absPosR, lh1RingSize) else ()
              val curT = !absPosR
              val (mLen, mOff) =
                if rem < lh1Threshold then (0, 0)
                else
                  let val cand0 = insHash (curT, lp)
                  in bestMatch (lp, rem, curT, cand0) end
            in
              if mLen < lh1Threshold then
                let val b = Word8Array.sub (look, lp)
                in
                  lh1EmitCode (d, Word8.toInt b);
                  pushRing b;
                  absPosR := curT + 1;
                  #lookPos d := lp + 1;
                  step ()
                end
              else
                let
                  val top6 = mOff div 64
                  val low6 = mOff mod 64
                  val () = lh1EmitCode (d, mLen + 256 - lh1Threshold)
                  val () = LzhHuff.putBits (bw, Vector.sub (lh1OffLens, top6), Vector.sub (lh1OffCodes, top6))
                  val () = LzhHuff.putBits (bw, 6, low6)
                  fun adv k =
                    if k >= mLen then ()
                    else
                      (if k > 0 andalso lp + k + 2 < lookLen then ignore (insHash (curT + k, lp + k)) else ();
                       pushRing (Word8Array.sub (look, lp + k));
                       adv (k + 1))
                in
                  adv 0;
                  absPosR := curT + mLen;
                  #lookPos d := lp + mLen;
                  step ()
                end
            end
        end
      val () = step ()
      val lp = !(#lookPos d)
      val rem = lookLen - lp
      val () =
        if lp > 0 then
          (if rem > 0 then
             Word8ArraySlice.copy {src = Word8ArraySlice.slice (look, lp, SOME rem), dst = look, di = 0}
           else ();
           #lookPos d := 0;
           #lookLen d := rem)
        else ()
    in () end

  fun deflateLh1Chunk (d : lh1_deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then fail ("LZH-FINISHED", "deflateChunk called after finishDeflate")
    else
      let
        val n = Word8VectorSlice.length sl
        val look = #look d
        val cap = Word8Array.length look
        fun feed off =
          if off >= n then ()
          else
            let
              val cur = !(#lookLen d)
              val take = Int.min (n - off, cap - cur)
              val () =
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.subslice (sl, off, SOME take),
                  dst = look,
                  di = cur
                }
            in
              #lookLen d := cur + take;
              #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt take);
              lh1EncodeAvail (d, false);
              feed (off + take)
            end
        val () = feed 0
        val out = LzhHuff.takeBitWriterBytes (#bw d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  fun finishLh1Deflate (d : lh1_deflater) : Word8Vector.vector =
    if !(#finished d) then fail ("LZH-FINISHED", "finishDeflate called twice")
    else
      let
        val () = lh1EncodeAvail (d, true)
        val () = LzhHuff.flushBitWriter (#bw d)
        val () = #finished d := true
        val out = LzhHuff.takeBitWriterBytes (#bw d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  (* ===================================================================== *)
  (* 2. -lzs- (LArc 2 KiB LZSS, MSB-first 1b flag + 8b lit / 11b pos+4b l) *)
  (* ===================================================================== *)

  val lzsRingSize = 2048
  val lzsStartPos = 2031 (* 2048 - 17 *)
  val lzsThreshold = 2
  val lzsMaxMatch = 17

  datatype lzs_state = LzsFlag | LzsLit | LzsMatch | LzsDone

  type lzs_inflater = {
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    ring : Word8Array.array,
    ringPos : int ref,
    state : lzs_state ref,
    bits : Word32.word ref,
    nbits : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newLzsInflater (expectedSize : IntInf.int, maxOutput : IntInf.int option) : lzs_inflater =
    let val done0 = (expectedSize = IntInf.fromInt 0)
    in
      {expectedSize = expectedSize, maxOutput = maxOutput,
       ring = Word8Array.array (lzsRingSize, 0wx20), ringPos = ref lzsStartPos,
       state = ref (if done0 then LzsDone else LzsFlag),
       bits = ref 0w0, nbits = ref 0,
       totalIn = ref (IntInf.fromInt 0), totalOut = ref (IntInf.fromInt 0),
       finished = ref done0}
    end

  fun inflateLzsInto (inf : lzs_inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val inLen = Word8VectorSlice.length sl
      val inPos = ref 0
      val bitsR = #bits inf
      val nbitsR = #nbits inf
      val totalInR = #totalIn inf
      val totalOutR = #totalOut inf
      val ring = #ring inf
      val ringPosR = #ringPos inf
      val expSize = #expectedSize inf
      val maxOutOpt = #maxOutput inf
      val finR = #finished inf
      val state = #state inf
      val outArr = Word8Array.array (4096, 0w0)
      val outLen = ref 0

      fun flushOut () =
        let val n = !outLen
        in if n > 0 then (let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (outArr, 0, SOME n)) in outLen := 0; emit (Word8VectorSlice.full v) end) else () end

      fun emitByte (b : Word8.word) =
        let
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt 1)
          val () = case maxOutOpt of SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "LZH -lzs- exceeds maxOutput") else () | NONE => ()
          val () = if IntInf.> (nextOut, expSize) then fail ("OUTPUT-LIMIT", "LZH -lzs- exceeds expectedSize") else ()
          val rp = !ringPosR
          val () = Word8Array.update (ring, rp, b)
          val () = ringPosR := (if rp + 1 >= lzsRingSize then 0 else rp + 1)
          val () = totalOutR := nextOut
          val op0 = !outLen
          val () = Word8Array.update (outArr, op0, b)
          val () = outLen := op0 + 1
        in if op0 + 1 >= 4096 then flushOut () else () end

      fun fillBits () =
        while !nbitsR <= 24 andalso !inPos < inLen do
          let val b32 = Word32.fromLargeWord (Word8.toLargeWord (Word8VectorSlice.sub (sl, !inPos)))
          in
            inPos := !inPos + 1;
            totalInR := IntInf.+ (!totalInR, IntInf.fromInt 1);
            bitsR := Word32.orb (Word32.<< (!bitsR, 0w8), b32);
            nbitsR := !nbitsR + 8
          end

      fun takeBits k =
        (fillBits ();
         if !nbitsR < k then NONE
         else
           let val nb = !nbitsR
               val v = Word32.toInt (Word32.andb (Word32.>> (!bitsR, Word.fromInt (nb - k)), LzhHuff.mask32 k))
               val nb' = nb - k
           in nbitsR := nb'; bitsR := Word32.andb (!bitsR, LzhHuff.mask32 nb'); SOME v end)

      fun loop () =
        if !finR then ()
        else if !totalOutR = expSize then (finR := true; state := LzsDone)
        else
          let
            val prog =
              case !state of
                LzsDone => (finR := true; false)
              | LzsFlag =>
                  (case takeBits 1 of
                     NONE => false
                   | SOME b => (state := (if b = 1 then LzsLit else LzsMatch); true))
              | LzsLit =>
                  (case takeBits 8 of
                     NONE => false
                   | SOME b =>
                       (emitByte (Word8.fromInt b);
                        if !totalOutR = expSize then (finR := true; state := LzsDone) else state := LzsFlag;
                        true))
              | LzsMatch =>
                  (case takeBits 15 of
                     NONE => false
                   | SOME v =>
                       let val pos = v div 16
                           val len = (v mod 16) + lzsThreshold
                           fun cp i = if i >= len then () else (emitByte (Word8Array.sub (ring, (pos + i) mod lzsRingSize)); cp (i + 1))
                       in
                         cp 0;
                         if !totalOutR = expSize then (finR := true; state := LzsDone) else state := LzsFlag;
                         true
                       end)
          in if prog then loop () else () end
      val () = if !finR then () else loop ()
      val () = flushOut ()
    in {consumed = !inPos, finished = !finR} end

  type lzs_deflater = {
    bw : LzhHuff.bit_writer,
    ring : Word8Array.array,
    ringPos : int ref,
    absPos : int ref,
    head : int array,
    prev : int array,
    look : Word8Array.array,
    lookLen : int ref,
    lookPos : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newLzsDeflater () : lzs_deflater = {
    bw = LzhHuff.newBitWriter 4096,
    ring = Word8Array.array (lzsRingSize, 0wx20),
    ringPos = ref lzsStartPos,
    absPos = ref 0,
    head = Array.array (classicHashSize, ~1),
    prev = Array.array (lzsRingSize, ~1),
    look = Word8Array.array (4096, 0w0),
    lookLen = ref 0,
    lookPos = ref 0,
    totalIn = ref (IntInf.fromInt 0),
    totalOut = ref (IntInf.fromInt 0),
    finished = ref false
  }

  fun lzsEncodeAvail (d : lzs_deflater, flushing : bool) =
    let
      val ring = #ring d
      val head = #head d
      val prev = #prev d
      val absPosR = #absPos d
      val look = #look d
      val lookLen = !(#lookLen d)
      val minRem = if flushing then 0 else lzsMaxMatch + 2
      val bw = #bw d
      val maxDist = lzsRingSize - lzsMaxMatch - 1

      fun pushR b =
        let val rp = !(#ringPos d)
        in Word8Array.update (ring, rp, b); #ringPos d := (if rp + 1 >= lzsRingSize then 0 else rp + 1) end

      fun insHash (t : int, lp : int) : int =
        let
          val h = classicHash3 (Word8Array.sub (look, lp), Word8Array.sub (look, lp + 1), Word8Array.sub (look, lp + 2))
          val old = Array.sub (head, h)
        in
          Array.update (head, h, t);
          Array.update (prev, t mod lzsRingSize, old);
          old
        end

      fun findM (lp, rem, curT, cand0) =
        let
          val maxL = Int.min (lzsMaxMatch, rem)
          val rp = !(#ringPos d)
          val b0 = Word8Array.sub (look, lp)
          val b1 = Word8Array.sub (look, lp + 1)
          val b2 = Word8Array.sub (look, lp + 2)
          fun walk (cand, steps, bestL, bestPos) =
            if cand < 0 orelse steps <= 0 then (bestL, bestPos)
            else
              let val dist = curT - cand
              in
                if dist <= 0 orelse dist > maxDist then (bestL, bestPos)
                else
                  let
                    val s = (rp - dist + lzsRingSize) mod lzsRingSize
                    fun srcByte k =
                      if k < dist then Word8Array.sub (ring, (s + k) mod lzsRingSize)
                      else Word8Array.sub (look, lp + k - dist)
                    val nextCand = Array.sub (prev, cand mod lzsRingSize)
                    val (bestL', bestPos') =
                      if srcByte 0 = b0 andalso srcByte 1 = b1 andalso srcByte 2 = b2 then
                        let
                          fun ml k =
                            if k >= maxL then k
                            else if srcByte k = Word8Array.sub (look, lp + k) then ml (k + 1)
                            else k
                          val l = ml 3
                        in if l > bestL then (l, s) else (bestL, bestPos) end
                      else (bestL, bestPos)
                  in
                    if bestL' >= maxL orelse nextCand >= cand then (bestL', bestPos')
                    else walk (nextCand, steps - 1, bestL', bestPos')
                  end
              end
        in if maxL < 3 then (0, 0) else walk (cand0, classicMaxChain, 0, 0) end

      fun step () =
        let val lp = !(#lookPos d)
            val rem = lookLen - lp
        in
          if rem <= minRem orelse rem <= 0 then ()
          else
            let
              val () = if !absPosR >= 1000000000 then shiftClassicHash (head, prev, absPosR, lzsRingSize) else ()
              val curT = !absPosR
              val (mL, mPos) =
                if rem < 3 then (0, 0)
                else
                  let val cand0 = insHash (curT, lp)
                  in findM (lp, rem, curT, cand0) end
            in
              if mL < 3 then
                let val b = Word8Array.sub (look, lp)
                in LzhHuff.putBits (bw, 9, 256 + Word8.toInt b); pushR b; absPosR := curT + 1; #lookPos d := lp + 1; step () end
              else
                let
                  val () = LzhHuff.putBits (bw, 1, 0)
                  val () = LzhHuff.putBits (bw, 11, mPos)
                  val () = LzhHuff.putBits (bw, 4, mL - lzsThreshold)
                  fun adv k =
                    if k >= mL then ()
                    else
                      (if k > 0 andalso lp + k + 2 < lookLen then ignore (insHash (curT + k, lp + k)) else ();
                       pushR (Word8Array.sub (look, lp + k));
                       adv (k + 1))
                in adv 0; absPosR := curT + mL; #lookPos d := lp + mL; step () end
            end
        end
      val () = step ()
      val lp = !(#lookPos d)
      val rem = lookLen - lp
      val () =
        if lp > 0 then
          (if rem > 0 then
             Word8ArraySlice.copy {src = Word8ArraySlice.slice (look, lp, SOME rem), dst = look, di = 0}
           else ();
           #lookPos d := 0;
           #lookLen d := rem)
        else ()
    in () end

  fun deflateLzsChunk (d : lzs_deflater, sl : Word8VectorSlice.slice) =
    if !(#finished d) then fail ("LZH-FINISHED", "deflateChunk called after finishDeflate")
    else
      let
        val n = Word8VectorSlice.length sl
        val look = #look d
        val cap = Word8Array.length look
        fun feed off =
          if off >= n then ()
          else
            let
              val cur = !(#lookLen d)
              val take = Int.min (n - off, cap - cur)
              val () =
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.subslice (sl, off, SOME take),
                  dst = look,
                  di = cur
                }
            in #lookLen d := cur + take; #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt take); lzsEncodeAvail (d, false); feed (off + take) end
        val () = feed 0
        val out = LzhHuff.takeBitWriterBytes (#bw d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  fun finishLzsDeflate (d : lzs_deflater) =
    if !(#finished d) then fail ("LZH-FINISHED", "finishDeflate called twice")
    else
      let
        val () = lzsEncodeAvail (d, true)
        val () = LzhHuff.flushBitWriter (#bw d)
        val () = #finished d := true
        val out = LzhHuff.takeBitWriterBytes (#bw d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  (* ===================================================================== *)
  (* 3. -lz5- (LArc 3.x 4 KiB LZSS, iconic dictionary pre-fill)            *)
  (* ===================================================================== *)

  val lz5RingSize = 4096
  val lz5StartPos = 4078 (* 4096 - 18 *)
  val lz5Threshold = 3
  val lz5MaxMatch = 18

  fun mkLz5Ring () : Word8Array.array =
    let
      val r = Word8Array.array (lz5RingSize, 0w0)
      val p = ref 0
      fun put b = (Word8Array.update (r, !p, Word8.fromInt b); p := !p + 1)
      fun fill13 i = if i >= 256 then () else (let fun rep 0 = () | rep k = (put i; rep (k - 1)) in rep 13 end; fill13 (i + 1))
      fun fillAsc i = if i >= 256 then () else (put i; fillAsc (i + 1))
      fun fillDesc i = if i >= 256 then () else (put (255 - i); fillDesc (i + 1))
      fun fillRep (0, _) = () | fillRep (k, v) = (put v; fillRep (k - 1, v))
    in
      fill13 0; fillAsc 0; fillDesc 0;
      fillRep (128, 0); fillRep (110, 32); fillRep (18, 0);
      r
    end

  datatype lz5_state =
      Lz5Bitmap
    | Lz5Cmd of {bitmap : int, bit : int}
    | Lz5MatchHi of {bitmap : int, bit : int, lo : int}
    | Lz5Done

  type lz5_inflater = {
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    ring : Word8Array.array,
    ringPos : int ref,
    state : lz5_state ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newLz5Inflater (expectedSize : IntInf.int, maxOutput : IntInf.int option) : lz5_inflater =
    let val done0 = (expectedSize = IntInf.fromInt 0)
    in
      {expectedSize = expectedSize, maxOutput = maxOutput,
       ring = mkLz5Ring (), ringPos = ref lz5StartPos,
       state = ref (if done0 then Lz5Done else Lz5Bitmap),
       totalIn = ref (IntInf.fromInt 0), totalOut = ref (IntInf.fromInt 0),
       finished = ref done0}
    end

  fun inflateLz5Into (inf : lz5_inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val inLen = Word8VectorSlice.length sl
      val inPos = ref 0
      val totalInR = #totalIn inf
      val totalOutR = #totalOut inf
      val ring = #ring inf
      val ringPosR = #ringPos inf
      val expSize = #expectedSize inf
      val maxOutOpt = #maxOutput inf
      val finR = #finished inf
      val state = #state inf
      val outArr = Word8Array.array (4096, 0w0)
      val outLen = ref 0

      fun flushOut () =
        let val n = !outLen
        in if n > 0 then (let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (outArr, 0, SOME n)) in outLen := 0; emit (Word8VectorSlice.full v) end) else () end

      fun emitByte (b : Word8.word) =
        let
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt 1)
          val () = case maxOutOpt of SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "LZH -lz5- exceeds maxOutput") else () | NONE => ()
          val () = if IntInf.> (nextOut, expSize) then fail ("OUTPUT-LIMIT", "LZH -lz5- exceeds expectedSize") else ()
          val rp = !ringPosR
          val () = Word8Array.update (ring, rp, b)
          val () = ringPosR := (if rp + 1 >= lz5RingSize then 0 else rp + 1)
          val () = totalOutR := nextOut
          val op0 = !outLen
          val () = Word8Array.update (outArr, op0, b)
          val () = outLen := op0 + 1
        in if op0 + 1 >= 4096 then flushOut () else () end

      fun takeByte () =
        if !inPos >= inLen then NONE
        else
          let val b = Word8VectorSlice.sub (sl, !inPos)
          in inPos := !inPos + 1; totalInR := IntInf.+ (!totalInR, IntInf.fromInt 1); SOME b end

      fun advanceCmd (bm, bit) =
        if bit + 1 >= 8 then state := Lz5Bitmap else state := Lz5Cmd {bitmap = bm, bit = bit + 1}

      fun loop () =
        if !finR then ()
        else if !totalOutR = expSize then (finR := true; state := Lz5Done)
        else
          let
            val prog =
              case !state of
                Lz5Done => (finR := true; false)
              | Lz5Bitmap =>
                  (case takeByte () of
                     NONE => false
                   | SOME b => (state := Lz5Cmd {bitmap = Word8.toInt b, bit = 0}; true))
              | Lz5Cmd {bitmap, bit} =>
                  let val isLit = Word.andb (Word.>> (Word.fromInt bitmap, Word.fromInt bit), 0w1) <> 0w0
                  in
                    case takeByte () of
                      NONE => false
                    | SOME b =>
                        if isLit then
                          (emitByte b;
                           if !totalOutR = expSize then (finR := true; state := Lz5Done) else advanceCmd (bitmap, bit);
                           true)
                        else
                          (state := Lz5MatchHi {bitmap = bitmap, bit = bit, lo = Word8.toInt b}; true)
                  end
              | Lz5MatchHi {bitmap, bit, lo} =>
                  (case takeByte () of
                     NONE => false
                   | SOME b =>
                       let
                         val hi = Word8.toInt b
                         val start = (hi div 16) * 256 + lo
                         val len = (hi mod 16) + lz5Threshold
                         fun cp i = if i >= len then () else (emitByte (Word8Array.sub (ring, (start + i) mod lz5RingSize)); cp (i + 1))
                       in
                         cp 0;
                         if !totalOutR = expSize then (finR := true; state := Lz5Done) else advanceCmd (bitmap, bit);
                         true
                       end)
          in if prog then loop () else () end
      val () = if !finR then () else loop ()
      val () = flushOut ()
    in {consumed = !inPos, finished = !finR} end

  type lz5_deflater = {
    out : ByteBuf.t,
    ring : Word8Array.array,
    ringPos : int ref,
    absPos : int ref,
    head : int array,
    prev : int array,
    look : Word8Array.array,
    lookLen : int ref,
    lookPos : int ref,
    cmdBuf : Word8Array.array,
    cmdLen : int ref,
    cmdBit : int ref,
    cmdMap : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newLz5Deflater () : lz5_deflater = {
    out = ByteBuf.new 4096,
    ring = mkLz5Ring (),
    ringPos = ref lz5StartPos,
    absPos = ref 0,
    head = Array.array (classicHashSize, ~1),
    prev = Array.array (lz5RingSize, ~1),
    look = Word8Array.array (8192, 0w0),
    lookLen = ref 0,
    lookPos = ref 0,
    cmdBuf = Word8Array.array (16, 0w0),
    cmdLen = ref 0,
    cmdBit = ref 0,
    cmdMap = ref 0,
    totalIn = ref (IntInf.fromInt 0),
    totalOut = ref (IntInf.fromInt 0),
    finished = ref false
  }

  fun lz5FlushCmd (d : lz5_deflater) =
    if !(#cmdBit d) = 0 then ()
    else
      let
        val () = ByteBuf.pushIntByte (#out d, !(#cmdMap d))
        val cl = !(#cmdLen d)
        fun cp i = if i >= cl then () else (ByteBuf.pushByte (#out d, Word8Array.sub (#cmdBuf d, i)); cp (i + 1))
      in
        cp 0;
        #cmdLen d := 0;
        #cmdBit d := 0;
        #cmdMap d := 0
      end

  fun lz5EncodeAvail (d : lz5_deflater, flushing : bool) =
    let
      val ring = #ring d
      val head = #head d
      val prev = #prev d
      val absPosR = #absPos d
      val look = #look d
      val lookLen = !(#lookLen d)
      val minRem = if flushing then 0 else lz5MaxMatch + 2
      val maxDist = lz5RingSize - lz5MaxMatch - 1

      fun pushR b =
        let val rp = !(#ringPos d)
        in Word8Array.update (ring, rp, b); #ringPos d := (if rp + 1 >= lz5RingSize then 0 else rp + 1) end

      fun emitLit b =
        let val bit = !(#cmdBit d)
            val cl = !(#cmdLen d)
        in
          #cmdMap d := !(#cmdMap d) + LzhHuff.pow2 bit;
          Word8Array.update (#cmdBuf d, cl, b);
          #cmdLen d := cl + 1;
          #cmdBit d := bit + 1;
          if bit + 1 >= 8 then lz5FlushCmd d else ()
        end

      fun emitMatch (pos, len) =
        let val bit = !(#cmdBit d)
            val cl = !(#cmdLen d)
            val lo = pos mod 256
            val hi = (pos div 256) * 16 + (len - lz5Threshold)
        in
          Word8Array.update (#cmdBuf d, cl, Word8.fromInt lo);
          Word8Array.update (#cmdBuf d, cl + 1, Word8.fromInt hi);
          #cmdLen d := cl + 2;
          #cmdBit d := bit + 1;
          if bit + 1 >= 8 then lz5FlushCmd d else ()
        end

      fun insHash (t : int, lp : int) : int =
        let
          val h = classicHash3 (Word8Array.sub (look, lp), Word8Array.sub (look, lp + 1), Word8Array.sub (look, lp + 2))
          val old = Array.sub (head, h)
        in
          Array.update (head, h, t);
          Array.update (prev, t mod lz5RingSize, old);
          old
        end

      fun findM (lp, rem, curT, cand0) =
        let
          val maxL = Int.min (lz5MaxMatch, rem)
          val rp = !(#ringPos d)
          val b0 = Word8Array.sub (look, lp)
          val b1 = Word8Array.sub (look, lp + 1)
          val b2 = Word8Array.sub (look, lp + 2)
          fun walk (cand, steps, bestL, bestPos) =
            if cand < 0 orelse steps <= 0 then (bestL, bestPos)
            else
              let val dist = curT - cand
              in
                if dist <= 0 orelse dist > maxDist then (bestL, bestPos)
                else
                  let
                    val s = (rp - dist + lz5RingSize) mod lz5RingSize
                    fun srcByte k =
                      if k < dist then Word8Array.sub (ring, (s + k) mod lz5RingSize)
                      else Word8Array.sub (look, lp + k - dist)
                    val nextCand = Array.sub (prev, cand mod lz5RingSize)
                    val (bestL', bestPos') =
                      if srcByte 0 = b0 andalso srcByte 1 = b1 andalso srcByte 2 = b2 then
                        let
                          fun ml k =
                            if k >= maxL then k
                            else if srcByte k = Word8Array.sub (look, lp + k) then ml (k + 1)
                            else k
                          val l = ml 3
                        in if l > bestL then (l, s) else (bestL, bestPos) end
                      else (bestL, bestPos)
                  in
                    if bestL' >= maxL orelse nextCand >= cand then (bestL', bestPos')
                    else walk (nextCand, steps - 1, bestL', bestPos')
                  end
              end
        in if maxL < lz5Threshold then (0, 0) else walk (cand0, classicMaxChain, 0, 0) end

      fun step () =
        let val lp = !(#lookPos d)
            val rem = lookLen - lp
        in
          if rem <= minRem orelse rem <= 0 then ()
          else
            let
              val () = if !absPosR >= 1000000000 then shiftClassicHash (head, prev, absPosR, lz5RingSize) else ()
              val curT = !absPosR
              val (mL, mPos) =
                if rem < lz5Threshold then (0, 0)
                else
                  let val cand0 = insHash (curT, lp)
                  in findM (lp, rem, curT, cand0) end
            in
              if mL < lz5Threshold then
                let val b = Word8Array.sub (look, lp)
                in emitLit b; pushR b; absPosR := curT + 1; #lookPos d := lp + 1; step () end
              else
                let
                  fun adv k =
                    if k >= mL then ()
                    else
                      (if k > 0 andalso lp + k + 2 < lookLen then ignore (insHash (curT + k, lp + k)) else ();
                       pushR (Word8Array.sub (look, lp + k));
                       adv (k + 1))
                in emitMatch (mPos, mL); adv 0; absPosR := curT + mL; #lookPos d := lp + mL; step () end
            end
        end
      val () = step ()
      val lp = !(#lookPos d)
      val rem = lookLen - lp
      val () =
        if lp > 0 then
          (if rem > 0 then
             Word8ArraySlice.copy {src = Word8ArraySlice.slice (look, lp, SOME rem), dst = look, di = 0}
           else ();
           #lookPos d := 0;
           #lookLen d := rem)
        else ()
    in () end

  fun deflateLz5Chunk (d : lz5_deflater, sl : Word8VectorSlice.slice) =
    if !(#finished d) then fail ("LZH-FINISHED", "deflateChunk called after finishDeflate")
    else
      let
        val n = Word8VectorSlice.length sl
        val look = #look d
        val cap = Word8Array.length look
        fun feed off =
          if off >= n then ()
          else
            let
              val cur = !(#lookLen d)
              val take = Int.min (n - off, cap - cur)
              val () =
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.subslice (sl, off, SOME take),
                  dst = look,
                  di = cur
                }
            in #lookLen d := cur + take; #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt take); lz5EncodeAvail (d, false); feed (off + take) end
        val () = feed 0
        val out = ByteBuf.toVector (#out d)
        val () = ByteBuf.clear (#out d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  fun finishLz5Deflate (d : lz5_deflater) =
    if !(#finished d) then fail ("LZH-FINISHED", "finishDeflate called twice")
    else
      let
        val () = lz5EncodeAvail (d, true)
        val () = lz5FlushCmd d
        val () = #finished d := true
        val out = ByteBuf.toVector (#out d)
        val () = ByteBuf.clear (#out d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  (* ===================================================================== *)
  (* 4. -pm2- (MSX PMarc2 8 KiB LZSS + dynamic history list, decode)       *)
  (* ===================================================================== *)

  val pm2RingSize = 8192
  val pm2LeafBit = 128

  val pm2HistOff : int vector = Vector.fromList [0, 8, 16, 32, 64, 96, 128, 192]
  val pm2HistBits : int vector = Vector.fromList [3, 3, 4, 5, 5, 5, 6, 6]
  val pm2CopyOff : int vector = Vector.fromList [17, 25, 33, 65, 129, 256]
  val pm2CopyBits : int vector = Vector.fromList [3, 3, 5, 6, 7, 0]

  fun buildPm2Tree (tree : int array, lens : int array, numCodes : int) : unit =
    let
      val treeLen = Array.length tree
      fun initT i = if i >= treeLen then () else (Array.update (tree, i, ~1); initT (i + 1))
      val () = initT 0
      val hasAny =
        let fun scan i = if i >= numCodes then false else if Array.sub (lens, i) > 0 then true else scan (i + 1)
        in scan 0 end
      val () = if not hasAny then fail ("LZH-BAD-TABLE", "PM2 empty Huffman tree") else ()
      val nextEntry = ref 0
      val allocated = ref 1
      fun expand () =
        let
          val ne = !nextEntry
          val al = !allocated
          val newNodes = (al - ne) * 2
        in
          if al + newNodes > treeLen then fail ("LZH-BAD-TABLE", "PM2 Huffman tree overflow")
          else
            let
              fun lp (cur, dst) =
                if cur >= al then (nextEntry := cur; allocated := dst)
                else (Array.update (tree, cur, dst); lp (cur + 1, dst + 2))
            in lp (ne, al) end
        end
      fun addDepth d =
        let
          val rem = ref false
          fun lp i =
            if i >= numCodes then ()
            else
              let val l = Array.sub (lens, i)
              in
                if l = d then
                  let val ne = !nextEntry
                  in
                    if ne >= !allocated then fail ("LZH-BAD-TABLE", "PM2 oversubscribed tree")
                    else (nextEntry := ne + 1; Array.update (tree, ne, i + pm2LeafBit))
                  end
                else if l > d then rem := true
                else ();
                lp (i + 1)
              end
          val () = lp 0
        in !rem end
      fun loop d =
        (expand ();
         if d > 16 then fail ("LZH-BAD-TABLE", "PM2 tree depth exceeds 16")
         else if addDepth d then loop (d + 1) else ())
    in
      loop 1
    end

  (* Complete bounded -pm2- decode on accumulated buffer, enforcing maxOutput and GHSA-j2m3-h278-rrg9 *)
  fun decodePm2Buffer (expectedSize : IntInf.int, maxOutput : IntInf.int option, src : Word8Vector.vector)
      : Word8Vector.vector =
    if expectedSize = IntInf.fromInt 0 then Word8Vector.fromList []
    else
      let
        val br = BitReader.fromVector (BitReader.MsbFirst, src)

        fun readBits k =
          if k = 0 then 0
          else
            Word32.toInt (BitReader.readBits (br, k))
            handle BitReader.BitEof => fail ("TRUNCATED", "truncated -pm2- bitstream")

        fun readFromTree (tree : int array) =
          let
            fun walk nd =
              if nd < 0 then fail ("LZH-BAD-TABLE", "invalid codeword in PM2 Huffman tree")
              else if nd >= pm2LeafBit then nd - pm2LeafBit
              else walk (Array.sub (tree, nd + readBits 1))
          in walk (Array.sub (tree, 0)) end

        val codeTree = Array.array (65, pm2LeafBit)
        val offTree = Array.array (17, pm2LeafBit)
        val needOff = ref false

        fun readCodeTree () =
          let
            val numCodes = readBits 5
            val minLen = readBits 3
            val () =
              if numCodes <= 0 orelse numCodes > 29 then
                fail ("LZH-BAD-TABLE", "PM2 num_codes out of range 1..29 (GHSA-j2m3-h278-rrg9)")
              else ()
            val () = needOff := (numCodes >= 10 andalso not (numCodes = 29 andalso minLen = 0))
          in
            if minLen = 0 then
              Array.update (codeTree, 0, (numCodes - 1) + pm2LeafBit)
            else
              let
                val lenBits = readBits 3
                val lens = Array.array (31, 0)
                fun rd i =
                  if i >= numCodes then ()
                  else
                    let val v = readBits lenBits
                    in Array.update (lens, i, if v = 0 then 0 else minLen + v - 1); rd (i + 1) end
              in rd 0; buildPm2Tree (codeTree, lens, numCodes) end
          end

        fun readOffTree numOffs =
          if not (!needOff) then ()
          else
            let
              val lens = Array.array (8, 0)
              val cnt = ref 0
              val single = ref 0
              fun rd i =
                if i >= numOffs then ()
                else
                  let val l = readBits 3
                  in Array.update (lens, i, l); if l <> 0 then (cnt := !cnt + 1; single := i) else (); rd (i + 1) end
              val () = rd 0
            in
              if !cnt = 1 then Array.update (offTree, 0, !single + pm2LeafBit)
              else if !cnt > 1 then buildPm2Tree (offTree, lens, numOffs)
              else ()
            end

        (* History linked list matching lhasa pma_common.c *)
        val hPrev = Array.tabulate (256, fn i => (i + 1) mod 256)
        val hNext = Array.tabulate (256, fn i => (i + 255) mod 256)
        val hHead = ref 0x20
        val () =
          (Array.update (hPrev, 0x7F, 0x00); Array.update (hNext, 0x00, 0x7F);
           Array.update (hPrev, 0x1F, 0xA0); Array.update (hNext, 0xA0, 0x1F);
           Array.update (hPrev, 0xDF, 0x80); Array.update (hNext, 0x80, 0xDF);
           Array.update (hPrev, 0x9F, 0xE0); Array.update (hNext, 0xE0, 0x9F);
           Array.update (hPrev, 0xFF, 0x20); Array.update (hNext, 0x20, 0xFF))

        fun findHist cnt =
          if cnt < 128 then
            let fun lp (0, c) = c | lp (k, c) = lp (k - 1, Array.sub (hPrev, c))
            in lp (cnt, !hHead) end
          else
            let fun lp (0, c) = c | lp (k, c) = lp (k - 1, Array.sub (hNext, c))
            in lp (256 - cnt, !hHead) end

        fun updateHist b =
          let val hd0 = !hHead
          in
            if hd0 = b then ()
            else
              let
                val bNext = Array.sub (hNext, b)
                val bPrev = Array.sub (hPrev, b)
                val hdNext = Array.sub (hNext, hd0)
              in
                Array.update (hPrev, bNext, bPrev);
                Array.update (hNext, bPrev, bNext);
                Array.update (hPrev, b, hd0);
                Array.update (hNext, b, hdNext);
                Array.update (hPrev, hdNext, b);
                Array.update (hNext, hd0, b);
                hHead := b
              end
          end

        val ring = Word8Array.array (pm2RingSize, 0wx20)
        val ringPos = ref 0
        val treeStage = ref 0 (* 0=unbuilt, 1=b1, 2=b2, 3=b3, 4=cont *)
        val nextRebuild = ref (IntInf.fromInt 0)

        fun rebuild () =
          case !treeStage of
            0 => (readCodeTree (); readOffTree 5; treeStage := 1; nextRebuild := IntInf.fromInt 1024)
          | 1 => (readOffTree 6; treeStage := 2; nextRebuild := IntInf.fromInt 2048)
          | 2 => (readOffTree 7; treeStage := 3; nextRebuild := IntInf.fromInt 4096)
          | 3 => (if readBits 1 = 1 then readCodeTree () else (); readOffTree 8; treeStage := 4; nextRebuild := IntInf.fromInt 8192)
          | _ => (if readBits 1 = 1 then (readCodeTree (); readOffTree 8) else (); nextRebuild := IntInf.+ (!nextRebuild, IntInf.fromInt 4096))

        val capBound =
          case maxOutput of
            SOME m => IntInf.min (expectedSize, IntInf.min (m, IntInf.fromInt 65536))
          | NONE => IntInf.min (expectedSize, IntInf.fromInt 65536)
        val outBuf = ByteBuf.new (Int.max (16, IntInf.toInt capBound))
        val totalOut = ref (IntInf.fromInt 0)

        fun emitByte (b : int) =
          let
            val next = IntInf.+ (!totalOut, IntInf.fromInt 1)
            val () = case maxOutput of SOME m => if IntInf.> (next, m) then fail ("OUTPUT-LIMIT", "LZH -pm2- exceeds maxOutput") else () | NONE => ()
            val () = if IntInf.> (next, expectedSize) then fail ("OUTPUT-LIMIT", "LZH -pm2- exceeds expectedSize") else ()
            val rp = !ringPos
          in
            Word8Array.update (ring, rp, Word8.fromInt b);
            ringPos := (if rp + 1 >= pm2RingSize then 0 else rp + 1);
            ByteBuf.pushIntByte (outBuf, b);
            totalOut := next;
            updateHist b
          end

        val _ = readBits 1 (* discard initial bit *)
        val () = rebuild ()

        fun mainLoop () =
          if !totalOut = expectedSize then ()
          else
            let
              val () = if IntInf.>= (!totalOut, !nextRebuild) then rebuild () else ()
              val code = readFromTree codeTree
            in
              if code < 8 then
                let
                  val off = Vector.sub (pm2HistOff, code) + readBits (Vector.sub (pm2HistBits, code))
                  val b = findHist off
                in emitByte b; mainLoop () end
              else
                let
                  val cc = code - 8
                  val toCopy =
                    if cc < 15 then cc + 2
                    else if cc - 15 >= 6 then fail ("LZH-BAD-TABLE", "PM2 copy code out of bounds")
                    else Vector.sub (pm2CopyOff, cc - 15) + readBits (Vector.sub (pm2CopyBits, cc - 15))
                  val off =
                    if cc = 0 then readBits 6
                    else if cc < 20 then
                      let val v = readFromTree offTree
                      in
                        if v = 0 then readBits 6
                        else LzhHuff.pow2 (v + 5) + readBits (v + 5)
                      end
                    else 0
                  val start = (!ringPos + pm2RingSize - 1 - off) mod pm2RingSize
                  fun cp i =
                    if i >= toCopy then ()
                    else (emitByte (Word8.toInt (Word8Array.sub (ring, (start + i) mod pm2RingSize))); cp (i + 1))
                in
                  cp 0;
                  mainLoop ()
                end
            end
        val () = mainLoop ()
      in
        ByteBuf.toVector outBuf
      end
end
