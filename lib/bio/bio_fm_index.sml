(* Full-text and k-mer sequence indexing: O(n) SA-IS suffix array, Kasai LCP
   array, BWT with LF-mapping inversion, sampled FM-index, pigeonhole + Myers
   approximate search, minimizer indexes, and PWM motif scanning. *)

(* Implements: BIO_FM_INDEX *)
structure BioFmIndex :> BIO_FM_INDEX =
struct
  type fm_index = {
    seq : BioSeq.seq,
    length : int,
    occSampleRate : int,
    saSampleRate : int,
    sigma : int,
    charToSym : int vector,
    cTable : int vector,
    bwtSyms : int vector,
    dollarPos : int,
    occTable : int vector,
    saSamples : int vector
  }

  structure W64Key =
  struct
    type ord_key = Word64.word
    val compare = Word64.compare
  end
  structure W64Map = OrdMapFn (W64Key)

  type anchor_entry = int * int * bool  (* targetIdx, targetPos, isReverse *)

  type minimizer_index = {
    k : int,
    w : int,
    canonical : bool,
    table : anchor_entry list W64Map.map
  }

  type search_hit = {
    pos : int,
    length : int,
    editDistance : int,
    isReverse : bool
  }

  type pwm = {
    alphabet : BioSeq.alphabet,
    width : int,
    residues : char vector,
    charToIdx : int vector,
    scores : real vector,      (* width * sigma, log2(p / bg) *)
    background : real vector,  (* sigma *)
    scale : real,
    baseOffset : int,
    maxSum : int,
    sf : real vector           (* length maxSum + 1 *)
  }

  type motif_hit = {
    pos : int,
    strand : BioCoord.strand,
    score : real,
    pValue : real
  }

  (* ---- Error helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioFmIndex")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds maximum vector/array size")
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioFmIndex")
    | _ => failBio (BioError.InvalidArgument, "INTERNAL_ERROR", "unexpected error in BioFmIndex")

  (* ---- SA-IS Suffix Array (O(n)) ---- *)

  fun saisCore (t : int vector, n : int, kAlpha : int) : int array =
    if n <= 0 then Array.fromList []
    else if n = 1 then Array.fromList [0]
    else if n = 2 then Array.fromList [1, 0]
    else
      let
        val isS = Array.array (n, false)
        val () = Array.update (isS, n - 1, true)
        fun fillType i =
          if i < 0 then ()
          else
            let
              val ti = Vector.sub (t, i)
              val tip1 = Vector.sub (t, i + 1)
              val s =
                if ti < tip1 then true
                else if ti > tip1 then false
                else Array.sub (isS, i + 1)
            in
              Array.update (isS, i, s);
              fillType (i - 1)
            end
        val () = fillType (n - 2)

        fun isLms i =
          i > 0 andalso Array.sub (isS, i) andalso not (Array.sub (isS, i - 1))

        val bktCnt = Array.array (kAlpha, 0)
        fun countChars i =
          if i >= n then ()
          else
            let val c = Vector.sub (t, i) in
              Array.update (bktCnt, c, Array.sub (bktCnt, c) + 1);
              countChars (i + 1)
            end
        val () = countChars 0

        fun getBuckets (findEnds : bool) : int array =
          let
            val bkt = Array.array (kAlpha, 0)
            fun loop (c, sum) =
              if c >= kAlpha then ()
              else
                let val cnt = Array.sub (bktCnt, c) in
                  if findEnds then
                    let val sum' = sum + cnt in
                      Array.update (bkt, c, sum' - 1);
                      loop (c + 1, sum')
                    end
                  else
                    (Array.update (bkt, c, sum);
                     loop (c + 1, sum + cnt))
                end
          in
            loop (0, 0);
            bkt
          end

        fun induceSort (sa : int array) : unit =
          let
            val bktL = getBuckets false
            fun passL i =
              if i >= n then ()
              else
                let val j = Array.sub (sa, i) - 1 in
                  if j >= 0 andalso not (Array.sub (isS, j)) then
                    let
                      val c = Vector.sub (t, j)
                      val pos = Array.sub (bktL, c)
                    in
                      Array.update (sa, pos, j);
                      Array.update (bktL, c, pos + 1);
                      passL (i + 1)
                    end
                  else passL (i + 1)
                end
            val () = passL 0
            val bktS = getBuckets true
            fun passS i =
              if i < 0 then ()
              else
                let val j = Array.sub (sa, i) - 1 in
                  if j >= 0 andalso Array.sub (isS, j) then
                    let
                      val c = Vector.sub (t, j)
                      val pos = Array.sub (bktS, c)
                    in
                      Array.update (sa, pos, j);
                      Array.update (bktS, c, pos - 1);
                      passS (i - 1)
                    end
                  else passS (i - 1)
                end
          in
            passS (n - 1)
          end

        val sa = Array.array (n, ~1)
        val bktInit = getBuckets true
        fun placeLms i =
          if i >= n then ()
          else
            (if isLms i then
               let
                 val c = Vector.sub (t, i)
                 val pos = Array.sub (bktInit, c)
               in
                 Array.update (sa, pos, i);
                 Array.update (bktInit, c, pos - 1)
               end
             else ();
             placeLms (i + 1))
        val () = placeLms 1
        val () = induceSort sa

        fun lmsEqual (p1 : int, p2 : int) : bool =
          let
            fun cmp d =
              let
                val c1 = Vector.sub (t, p1 + d)
                val c2 = Vector.sub (t, p2 + d)
                val s1 = Array.sub (isS, p1 + d)
                val s2 = Array.sub (isS, p2 + d)
              in
                if c1 <> c2 orelse s1 <> s2 then false
                else if d > 0 andalso (isLms (p1 + d) orelse isLms (p2 + d)) then
                  isLms (p1 + d) andalso isLms (p2 + d)
                else cmp (d + 1)
              end
          in
            cmp 0
          end

        val lmsNames = Array.array (n, ~1)
        fun nameLoop (i, prev, curName) =
          if i >= n then curName + 1
          else
            let val pos = Array.sub (sa, i) in
              if isLms pos then
                if prev < 0 then
                  (Array.update (lmsNames, pos, 0);
                   nameLoop (i + 1, pos, 0))
                else if lmsEqual (prev, pos) then
                  (Array.update (lmsNames, pos, curName);
                   nameLoop (i + 1, pos, curName))
                else
                  let val nextName = curName + 1 in
                    Array.update (lmsNames, pos, nextName);
                    nameLoop (i + 1, pos, nextName)
                  end
              else nameLoop (i + 1, prev, curName)
            end
        val k1 = nameLoop (0, ~1, ~1)

        val lmsPosList = DynArray.new (Int.max (4, n div 4), 0)
        val s1List = DynArray.new (Int.max (4, n div 4), 0)
        fun collectLms i =
          if i >= n then ()
          else
            (if isLms i then
               (DynArray.push (lmsPosList, i);
                DynArray.push (s1List, Array.sub (lmsNames, i)))
             else ();
             collectLms (i + 1))
        val () = collectLms 1

        val n1 = DynArray.length s1List
        val s1 = DynArray.toVector s1List
        val sa1 =
          if k1 < n1 then saisCore (s1, n1, k1)
          else
            let
              val arr = Array.array (n1, 0)
              fun fill j =
                if j >= n1 then ()
                else (Array.update (arr, Vector.sub (s1, j), j); fill (j + 1))
            in
              fill 0;
              arr
            end

        fun resetSa i =
          if i >= n then ()
          else (Array.update (sa, i, ~1); resetSa (i + 1))
        val () = resetSa 0

        val bktFinal = getBuckets true
        fun placeSorted j =
          if j < 0 then ()
          else
            let
              val lmsIdx = Array.sub (sa1, j)
              val pos = DynArray.sub (lmsPosList, lmsIdx)
              val c = Vector.sub (t, pos)
              val slot = Array.sub (bktFinal, c)
            in
              Array.update (sa, slot, pos);
              Array.update (bktFinal, c, slot - 1);
              placeSorted (j - 1)
            end
        val () = placeSorted (n1 - 1)
        val () = induceSort sa
      in
        sa
      end

  fun suffixArray (s : Word8Vector.vector) : int vector =
    (let
       val n = Word8Vector.length s
     in
       if n = 0 then Vector.fromList []
       else if n = 1 then Vector.fromList [0]
       else
         let
           val t = Vector.tabulate (n + 1, fn i =>
             if i = n then 0 else Word8.toInt (Word8Vector.sub (s, i)) + 1)
           val sa = saisCore (t, n + 1, 257)
         in
           Vector.tabulate (n, fn i => Array.sub (sa, i + 1))
         end
     end)
    handle ex => wrapExn ex

  fun lcpArray (s : Word8Vector.vector, sa : int vector) : int vector =
    (let
       val n = Word8Vector.length s
       val m = Vector.length sa
       val () =
         if m <> n then
           failBio (BioError.InvalidArgument, "LCP_LEN_MISMATCH",
                    "lcpArray: suffix array length " ^ Int.toString m ^
                    " does not match text length " ^ Int.toString n)
         else ()
     in
       if n = 0 then Vector.fromList []
       else
         let
           val rank = Array.array (n, ~1)
           fun buildRank r =
             if r >= n then ()
             else
               let val p = Vector.sub (sa, r) in
                 if p < 0 orelse p >= n orelse Array.sub (rank, p) >= 0 then
                   failBio (BioError.InvalidArgument, "INVALID_SUFFIX_ARRAY",
                            "lcpArray: suffix array is not a valid permutation")
                 else
                   (Array.update (rank, p, r); buildRank (r + 1))
               end
           val () = buildRank 0
           val lcp = Array.array (n, 0)
           fun kasai (i, k) =
             if i >= n then ()
             else
               let val r = Array.sub (rank, i) in
                 if r = 0 then kasai (i + 1, 0)
                 else
                   let
                     val j = Vector.sub (sa, r - 1)
                     fun extend k' =
                       if i + k' < n andalso j + k' < n andalso
                          Word8Vector.sub (s, i + k') = Word8Vector.sub (s, j + k')
                       then extend (k' + 1)
                       else k'
                     val k' = extend k
                   in
                     Array.update (lcp, r, k');
                     kasai (i + 1, if k' > 0 then k' - 1 else 0)
                   end
               end
           val () = kasai (0, 0)
         in
           Vector.tabulate (n, fn i => Array.sub (lcp, i))
         end
     end)
    handle ex => wrapExn ex

  (* ---- BWT & LF-Mapping Inversion ---- *)

  fun smallestPeriod (s : Word8Vector.vector) : int =
    let
      val n = Word8Vector.length s
    in
      if n <= 1 then n
      else
        let
          val pi = Array.array (n, 0)
          fun compute (i, j) =
            if i >= n then ()
            else
              let
                val bi = Word8Vector.sub (s, i)
                fun fallback k =
                  if k > 0 andalso Word8Vector.sub (s, k) <> bi then
                    fallback (Array.sub (pi, k - 1))
                  else k
                val j' = fallback j
                val j'' = if Word8Vector.sub (s, j') = bi then j' + 1 else j'
              in
                Array.update (pi, i, j'');
                compute (i + 1, j'')
              end
          val () = compute (1, 0)
          val p = n - Array.sub (pi, n - 1)
        in
          if n mod p = 0 then p else n
        end
    end

  fun bwt (s : Word8Vector.vector) : {bwt : Word8Vector.vector, primaryIndex : int} =
    (let
       val n = Word8Vector.length s
     in
       if n = 0 then {bwt = Word8Vector.fromList [], primaryIndex = 0}
       else if n = 1 then {bwt = s, primaryIndex = 0}
       else
         let
           val p = smallestPeriod s
           val rep = n div p
           val dbl = Vector.tabulate (2 * p + 1, fn i =>
             if i = 2 * p then 0
             else Word8.toInt (Word8Vector.sub (s, i mod p)) + 1)
           val sa = saisCore (dbl, 2 * p + 1, 257)
           val out = Word8Array.array (n, 0w0)
           val outPos = ref 0
           val prim = ref ~1
           fun scan i =
             if i > 2 * p then ()
             else
               let val start = Array.sub (sa, i) in
                 if start < p then
                   let
                     val prevByte = Word8Vector.sub (s, (start + p - 1) mod p)
                     fun emit r =
                       if r >= rep then ()
                       else
                         let val idx = !outPos in
                           if start = 0 andalso !prim < 0 then prim := idx else ();
                           Word8Array.update (out, idx, prevByte);
                           outPos := idx + 1;
                           emit (r + 1)
                         end
                   in
                     emit 0;
                     scan (i + 1)
                   end
                 else scan (i + 1)
               end
           val () = scan 1
         in
           {bwt = Word8Array.vector out, primaryIndex = !prim}
         end
     end)
    handle ex => wrapExn ex

  fun invertBwt {bwt = bv : Word8Vector.vector, primaryIndex : int} : Word8Vector.vector =
    (let
       val n = Word8Vector.length bv
     in
       if n = 0 then
         if primaryIndex = 0 then Word8Vector.fromList []
         else failBio (BioError.InvalidArgument, "INVALID_PRIMARY_INDEX",
                       "invertBwt: primaryIndex must be 0 for empty BWT")
       else if primaryIndex < 0 orelse primaryIndex >= n then
         failBio (BioError.InvalidArgument, "INVALID_PRIMARY_INDEX",
                  "invertBwt: primaryIndex " ^ Int.toString primaryIndex ^
                  " out of range [0, " ^ Int.toString n ^ ")")
       else
         let
           val counts = Array.array (256, 0)
           fun cnt i =
             if i >= n then ()
             else
               let val b = Word8.toInt (Word8Vector.sub (bv, i)) in
                 Array.update (counts, b, Array.sub (counts, b) + 1);
                 cnt (i + 1)
               end
           val () = cnt 0
           val cTab = Array.array (256, 0)
           fun buildC (c, sum) =
             if c >= 256 then ()
             else
               (Array.update (cTab, c, sum);
                buildC (c + 1, sum + Array.sub (counts, c)))
           val () = buildC (0, 0)
           val lf = Array.array (n, 0)
           fun buildLf i =
             if i >= n then ()
             else
               let
                 val b = Word8.toInt (Word8Vector.sub (bv, i))
                 val pos = Array.sub (cTab, b)
               in
                 Array.update (lf, i, pos);
                 Array.update (cTab, b, pos + 1);
                 buildLf (i + 1)
               end
           val () = buildLf 0
           val out = Word8Array.array (n, 0w0)
           fun step (k, idx) =
             if k < 0 then ()
             else
               (Word8Array.update (out, k, Word8Vector.sub (bv, idx));
                step (k - 1, Array.sub (lf, idx)))
           val () = step (n - 1, primaryIndex)
         in
           Word8Array.vector out
         end
     end)
    handle ex => wrapExn ex

  (* ---- Sampled FM-Index ---- *)

  fun buildFmIndex {occSampleRate : int, saSampleRate : int} (seq : BioSeq.seq) : fm_index =
    (let
       val () =
         if occSampleRate <= 0 orelse saSampleRate <= 0 then
           failBio (BioError.InvalidArgument, "INVALID_SAMPLE_RATE",
                    "buildFmIndex requires occSampleRate >= 1 and saSampleRate >= 1")
         else ()
       val bytes = BioSeq.toBytes seq
       val n = Word8Vector.length bytes
       val counts = Array.array (256, 0)
       fun countLoop i =
         if i >= n then ()
         else
           let val b = Word8.toInt (Word8Vector.sub (bytes, i)) in
             Array.update (counts, b, Array.sub (counts, b) + 1);
             countLoop (i + 1)
           end
       val () = countLoop 0
       val charToSymArr = Array.array (256, ~1)
       val symCounts = DynArray.new (16, 0)
       fun mapSyms (b, nextSym) =
         if b >= 256 then nextSym
         else
           let val cnt = Array.sub (counts, b) in
             if cnt > 0 then
               (Array.update (charToSymArr, b, nextSym);
                DynArray.push (symCounts, cnt);
                mapSyms (b + 1, nextSym + 1))
             else mapSyms (b + 1, nextSym)
           end
       val sigma = mapSyms (0, 0)
       val charToSym = Vector.tabulate (256, fn i => Array.sub (charToSymArr, i))
       val cArr = Array.array (sigma, 1)
       fun fillC (c, sum) =
         if c >= sigma then ()
         else
           (Array.update (cArr, c, sum);
            fillC (c + 1, sum + DynArray.sub (symCounts, c)))
       val () = fillC (0, 1)
       val cTable = Vector.tabulate (sigma, fn c => Array.sub (cArr, c))

       val m = n + 1
       val saNoSent = suffixArray bytes
       fun saTAt r = if r = 0 then n else Vector.sub (saNoSent, r - 1)

       val bwtArr = Array.array (m, ~1)
       val dollarRef = ref 0
       val numSaSamples = (m + saSampleRate - 1) div saSampleRate
       val saSampleArr = Array.array (numSaSamples, 0)
       val numOccBlocks = m div occSampleRate + 1
       val occArr = Array.array (numOccBlocks * (Int.max (1, sigma)), 0)
       val runningOcc = Array.array (Int.max (1, sigma), 0)

       fun buildLoop r =
         if r >= m then ()
         else
           let
             val () =
               if r mod occSampleRate = 0 andalso sigma > 0 then
                 let
                   val blkBase = (r div occSampleRate) * sigma
                   fun copyOcc c =
                     if c >= sigma then ()
                     else (Array.update (occArr, blkBase + c, Array.sub (runningOcc, c));
                           copyOcc (c + 1))
                 in
                   copyOcc 0
                 end
               else ()
             val pos = saTAt r
             val () =
               if r mod saSampleRate = 0 then
                 Array.update (saSampleArr, r div saSampleRate, pos)
               else ()
           in
             if pos = 0 then
               (dollarRef := r;
                Array.update (bwtArr, r, ~1);
                buildLoop (r + 1))
             else
               let
                 val b = Word8.toInt (Word8Vector.sub (bytes, pos - 1))
                 val sym = Vector.sub (charToSym, b)
               in
                 Array.update (bwtArr, r, sym);
                 Array.update (runningOcc, sym, Array.sub (runningOcc, sym) + 1);
                 buildLoop (r + 1)
               end
           end
       val () = buildLoop 0
       val () =
         if m mod occSampleRate = 0 andalso sigma > 0 then
           let
             val blkBase = (m div occSampleRate) * sigma
             fun copyFinal c =
               if c >= sigma then ()
               else (Array.update (occArr, blkBase + c, Array.sub (runningOcc, c));
                     copyFinal (c + 1))
           in
             copyFinal 0
           end
         else ()
     in
       {
         seq = seq,
         length = n,
         occSampleRate = occSampleRate,
         saSampleRate = saSampleRate,
         sigma = sigma,
         charToSym = charToSym,
         cTable = cTable,
         bwtSyms = Vector.tabulate (m, fn i => Array.sub (bwtArr, i)),
         dollarPos = !dollarRef,
         occTable = Vector.tabulate (Array.length occArr, fn i => Array.sub (occArr, i)),
         saSamples = Vector.tabulate (numSaSamples, fn i => Array.sub (saSampleArr, i))
       }
     end)
    handle ex => wrapExn ex

  fun fmLength (idx : fm_index) : int = #length idx

  fun occQuery (idx : fm_index, sym : int, bound : int) : int =
    if #sigma idx = 0 orelse bound <= 0 then 0
    else
      let
        val rate = #occSampleRate idx
        val blk = bound div rate
        val blkStart = blk * rate
        val base = Vector.sub (#occTable idx, blk * (#sigma idx) + sym)
        val bwt = #bwtSyms idx
        fun scan (r, acc) =
          if r >= bound then acc
          else scan (r + 1, if Vector.sub (bwt, r) = sym then acc + 1 else acc)
      in
        scan (blkStart, base)
      end

  fun lfStep (idx : fm_index, r : int) : int =
    if r = #dollarPos idx then 0
    else
      let val sym = Vector.sub (#bwtSyms idx, r) in
        Vector.sub (#cTable idx, sym) + occQuery (idx, sym, r)
      end

  fun lookupSa (idx : fm_index, r : int) : int =
    let
      val rate = #saSampleRate idx
      val m = #length idx + 1
      fun step (cur, steps) =
        if cur mod rate = 0 then
          (Vector.sub (#saSamples idx, cur div rate) + steps) mod m
        else
          step (lfStep (idx, cur), steps + 1)
    in
      step (r, 0)
    end

  fun backwardSearchRange (idx : fm_index, pattern : BioSeq.seq) : (int * int) option =
    let
      val pBytes = BioSeq.toBytes pattern
      val pLen = Word8Vector.length pBytes
      val n = #length idx
    in
      if pLen = 0 orelse n = 0 then NONE
      else
        let
          val cToS = #charToSym idx
          val cTab = #cTable idx
          fun loop (j, l, r) =
            if j < 0 then SOME (l, r)
            else
              let
                val b = Word8.toInt (Word8Vector.sub (pBytes, j))
                val sym = Vector.sub (cToS, b)
              in
                if sym < 0 then NONE
                else
                  let
                    val base = Vector.sub (cTab, sym)
                    val l' = base + occQuery (idx, sym, l)
                    val r' = base + occQuery (idx, sym, r + 1) - 1
                  in
                    if l' > r' then NONE else loop (j - 1, l', r')
                  end
              end
        in
          loop (pLen - 1, 0, n)
        end
    end

  fun fmCount (idx : fm_index, pattern : BioSeq.seq) : int =
    (case backwardSearchRange (idx, pattern) of
       NONE => 0
     | SOME (l, r) => r - l + 1)
    handle ex => wrapExn ex

  fun fmLocate (idx : fm_index, pattern : BioSeq.seq) : int list =
    (case backwardSearchRange (idx, pattern) of
       NONE => []
     | SOME (l, r) =>
         let
           fun collect (i, acc) =
             if i > r then acc
             else collect (i + 1, lookupSa (idx, i) :: acc)
         in
           ListSort.sort Int.compare (collect (l, []))
         end)
    handle ex => wrapExn ex

  (* ---- Approximate Search (Pigeonhole Seeds + Myers Verification) ---- *)

  fun searchStrandApprox (idx : fm_index, pat : BioSeq.seq, maxEdits : int, isRev : bool) : search_hit list =
    let
      val m = BioSeq.length pat
      val n = #length idx
      val refSeq = #seq idx
    in
      if m = 0 orelse n = 0 then []
      else if maxEdits = 0 then
        List.map (fn p => {pos = p, length = m, editDistance = 0, isReverse = isRev})
                 (fmLocate (idx, pat))
      else if m <= maxEdits then
        let
          val step = Int.max (1, m)
          val winW = m + maxEdits
          fun scanWin (wStart, acc) =
            if wStart >= n then acc
            else
              let
                val wStop = Int.min (n, wStart + winW)
                val slice = BioSeq.slice (refSeq, wStart, wStop - wStart)
              in
                case BioAlign.myersEditDistance {
                  mode = BioAlign.MyersInfix,
                  maxDistance = SOME maxEdits,
                  findCigar = false
                } (pat, slice) of
                  NONE => scanWin (wStart + step, acc)
                | SOME res =>
                    let
                      val hit = {
                        pos = wStart + #targetStart res,
                        length = #targetStop res - #targetStart res,
                        editDistance = #editDistance res,
                        isReverse = isRev
                      }
                    in
                      scanWin (wStart + step, hit :: acc)
                    end
              end
        in
          scanWin (0, [])
        end
      else
        let
          val d = maxEdits + 1
          fun verifySeed (j, startOff, seedPos, acc) =
            let
              val winStart = Int.max (0, seedPos - startOff - maxEdits)
              val winStop = Int.min (n, seedPos - startOff + m + maxEdits)
              val winLen = winStop - winStart
            in
              if winLen <= 0 then acc
              else
                let val slice = BioSeq.slice (refSeq, winStart, winLen) in
                  case BioAlign.myersEditDistance {
                    mode = BioAlign.MyersInfix,
                    maxDistance = SOME maxEdits,
                    findCigar = false
                  } (pat, slice) of
                    NONE => acc
                  | SOME res =>
                      {
                        pos = winStart + #targetStart res,
                        length = #targetStop res - #targetStart res,
                        editDistance = #editDistance res,
                        isReverse = isRev
                      } :: acc
                end
            end
          fun loopSeeds (j, acc) =
            if j >= d then acc
            else
              let
                val sStart = (j * m) div d
                val sStop = ((j + 1) * m) div d
                val sLen = sStop - sStart
                val seedSeq = BioSeq.slice (pat, sStart, sLen)
                val locs = fmLocate (idx, seedSeq)
                val acc' = List.foldl (fn (p, a) => verifySeed (j, sStart, p, a)) acc locs
              in
                loopSeeds (j + 1, acc')
              end
        in
          loopSeeds (0, [])
        end
    end

  fun hitsOverlap (a : search_hit, b : search_hit) : bool =
    if #isReverse a <> #isReverse b then false
    else
      let
        val aStart = #pos a
        val aStop = aStart + Int.max (1, #length a)
        val bStart = #pos b
        val bStop = bStart + Int.max (1, #length b)
      in
        aStart < bStop andalso bStart < aStop
      end

  fun dedupApproxHits (hits : search_hit list) : search_hit list =
    let
      fun cmpQuality (a : search_hit, b : search_hit) : order =
        case Int.compare (#editDistance a, #editDistance b) of
          EQUAL =>
            (case Int.compare (#pos a, #pos b) of
               EQUAL => Int.compare (#length a, #length b)
             | ord => ord)
        | ord => ord
      val sorted = ListSort.sort cmpQuality hits
      fun accept (h, kept) =
        if List.exists (fn k => hitsOverlap (h, k)) kept then kept else h :: kept
      val kept = List.foldl accept [] sorted
      fun cmpOut (a : search_hit, b : search_hit) : order =
        case Int.compare (#pos a, #pos b) of
          EQUAL =>
            (case (#isReverse a, #isReverse b) of
               (false, true) => LESS
             | (true, false) => GREATER
             | _ => Int.compare (#editDistance a, #editDistance b))
        | ord => ord
    in
      ListSort.sort cmpOut kept
    end

  fun fmSearchApprox {maxEdits : int, checkRevComp : bool} (idx : fm_index, pattern : BioSeq.seq) : search_hit list =
    (let
       val () =
         if maxEdits < 0 then
           failBio (BioError.InvalidArgument, "INVALID_MAX_EDITS",
                    "fmSearchApprox requires maxEdits >= 0")
         else ()
       val fwdHits = searchStrandApprox (idx, pattern, maxEdits, false)
       val alpha = BioSeq.alphabetOf pattern
       val refAlpha = BioSeq.alphabetOf (#seq idx)
       val revHits =
         if checkRevComp andalso
            (alpha = BioSeq.Dna orelse alpha = BioSeq.Rna) andalso
            (refAlpha = BioSeq.Dna orelse refAlpha = BioSeq.Rna)
         then
           searchStrandApprox (idx, BioSeq.reverseComplement pattern, maxEdits, true)
         else []
       val allHits = fwdHits @ revHits
     in
       if maxEdits = 0 then
         let
           fun cmpExact (a : search_hit, b : search_hit) : order =
             case Int.compare (#pos a, #pos b) of
               EQUAL =>
                 (case (#isReverse a, #isReverse b) of
                    (false, true) => LESS
                  | (true, false) => GREATER
                  | _ => EQUAL)
             | ord => ord
         in
           ListSort.sortUnique cmpExact allHits
         end
       else
         dedupApproxHits allHits
     end)
    handle ex => wrapExn ex

  (* ---- Minimizer Index ---- *)

  fun buildMinimizerIndex {k : int, w : int, canonical : bool} (seqs : BioSeq.seq vector) : minimizer_index =
    (let
       val () =
         if k < 1 orelse w < 1 then
           failBio (BioError.InvalidArgument, "INVALID_MINIMIZER_PARAMS",
                    "buildMinimizerIndex requires k >= 1 and w >= 1")
         else ()
       val nSeqs = Vector.length seqs
       fun addSeq (tIdx, tbl) =
         if tIdx >= nSeqs then tbl
         else
           let
             val hits = BioSeq.minimizers {k = k, w = w, canonical = canonical} (Vector.sub (seqs, tIdx))
             val nHits = Vector.length hits
             fun addHits (i, t) =
               if i >= nHits then t
               else
                 let
                   val h = Vector.sub (hits, i)
                   val entry = (tIdx, #pos h, #isReverse h)
                   val t' = W64Map.insertWith (fn (old, new) => new @ old) (t, #hash h, [entry])
                 in
                   addHits (i + 1, t')
                 end
           in
             addSeq (tIdx + 1, addHits (0, tbl))
           end
       val rawTbl = addSeq (0, W64Map.empty)
       val tbl = W64Map.map List.rev rawTbl
     in
       {k = k, w = w, canonical = canonical, table = tbl}
     end)
    handle ex => wrapExn ex

  fun queryMinimizers (idx : minimizer_index, query : BioSeq.seq)
      : {targetIdx : int, targetPos : int, queryPos : int, sameStrand : bool} list =
    (let
       val qHits = BioSeq.minimizers {k = #k idx, w = #w idx, canonical = #canonical idx} query
       val nq = Vector.length qHits
       fun collect (i, acc) =
         if i >= nq then acc
         else
           let
             val qh = Vector.sub (qHits, i)
             val qPos = #pos qh
             val qRev = #isReverse qh
           in
             case W64Map.find (#table idx, #hash qh) of
               NONE => collect (i + 1, acc)
             | SOME anchors =>
                 let
                   val acc' = List.foldl (fn ((tIdx, tPos, tRev), a) =>
                     {
                       targetIdx = tIdx,
                       targetPos = tPos,
                       queryPos = qPos,
                       sameStrand = (tRev = qRev)
                     } :: a) acc anchors
                 in
                   collect (i + 1, acc')
                 end
           end
       fun cmpAnchor (a : {targetIdx : int, targetPos : int, queryPos : int, sameStrand : bool},
                      b : {targetIdx : int, targetPos : int, queryPos : int, sameStrand : bool}) =
         case Int.compare (#targetIdx a, #targetIdx b) of
           EQUAL =>
             (case Int.compare (#queryPos a, #queryPos b) of
                EQUAL => Int.compare (#targetPos a, #targetPos b)
              | ord => ord)
         | ord => ord
     in
       ListSort.sort cmpAnchor (collect (0, []))
     end)
    handle ex => wrapExn ex

  (* ---- PWM / PSSM Motif Scanning & Exact DP P-Values ---- *)

  val ln2 : real = Math.ln 2.0

  fun alphabetResidues (alpha : BioSeq.alphabet, counts : (char * real) list vector, bg : (char * real) list) : char list =
    case alpha of
      BioSeq.Dna => [#"A", #"C", #"G", #"T"]
    | BioSeq.Rna => [#"A", #"C", #"G", #"U"]
    | BioSeq.Protein =>
        [#"A", #"C", #"D", #"E", #"F", #"G", #"H", #"I", #"K", #"L",
         #"M", #"N", #"P", #"Q", #"R", #"S", #"T", #"V", #"W", #"Y"]
    | BioSeq.Custom =>
        let
          val arr = Array.array (256, false)
          fun mark c =
            let val ordC = Char.ord c in
              if ordC >= 0 andalso ordC < 256 then Array.update (arr, ordC, true) else ()
            end
          val () = List.app (fn (c, _) => mark c) bg
          val () = Vector.app (fn col => List.app (fn (c, _) => mark c) col) counts
          fun gather (i, acc) =
            if i < 0 then acc
            else gather (i - 1, if Array.sub (arr, i) then Char.chr i :: acc else acc)
        in
          gather (255, [])
        end

  fun normCharForAlpha (alpha : BioSeq.alphabet, c : char) : char =
    case alpha of
      BioSeq.Custom => c
    | _ => Ascii.toUpperChar c

  fun computePwmDp (width : int, sigma : int, scores : real vector, bg : real vector)
      : real * int * int * real vector =
    let
      fun colRange j =
        let
          fun go (c, lo, hi) =
            if c >= sigma then (lo, hi)
            else
              let val sc = Vector.sub (scores, j * sigma + c) in
                go (c + 1, Real.min (lo, sc), Real.max (hi, sc))
              end
          val s0 = Vector.sub (scores, j * sigma)
        in
          go (1, s0, s0)
        end
      fun totalSpan (j, acc) =
        if j >= width then acc
        else
          let val (lo, hi) = colRange j in
            totalSpan (j + 1, acc + (hi - lo))
          end
      val span = totalSpan (0, 0.0)
      val scale = Real.min (1000.0, 8000.0 / Real.max (1.0, span))

      val colMins = Array.array (width, 0)
      val colSpans = Array.array (width, 0)
      val discScores = Array.array (width * sigma, 0)
      fun discretize j =
        if j >= width then ()
        else
          let
            val lo = ref (Real.round (Vector.sub (scores, j * sigma) * scale))
            val hi = ref (!lo)
            fun findMinMax c =
              if c >= sigma then ()
              else
                let val d = Real.round (Vector.sub (scores, j * sigma + c) * scale) in
                  if d < !lo then lo := d else ();
                  if d > !hi then hi := d else ();
                  findMinMax (c + 1)
                end
            val () = findMinMax 1
            val mn = !lo
            val mx = !hi
            fun fillC c =
              if c >= sigma then ()
              else
                let val d = Real.round (Vector.sub (scores, j * sigma + c) * scale) - mn in
                  Array.update (discScores, j * sigma + c, d);
                  fillC (c + 1)
                end
          in
            Array.update (colMins, j, mn);
            Array.update (colSpans, j, mx - mn);
            fillC 0;
            discretize (j + 1)
          end
      val () = discretize 0

      fun sumArr (arr, j, acc) =
        if j >= width then acc else sumArr (arr, j + 1, acc + Array.sub (arr, j))
      val baseOffset = sumArr (colMins, 0, 0)
      val maxSum = sumArr (colSpans, 0, 0)

      fun dpStep (j, curMax, curDp) =
        if j >= width then curDp
        else
          let
            val cSpan = Array.sub (colSpans, j)
            val nextMax = curMax + cSpan
            val nextDp = Array.array (nextMax + 1, 0.0)
            val jBase = j * sigma
            fun iterS s =
              if s > curMax then ()
              else
                let val p = Array.sub (curDp, s) in
                  if p > 0.0 then
                    let
                      fun iterC c =
                        if c >= sigma then ()
                        else
                          let
                            val idx = s + Array.sub (discScores, jBase + c)
                            val add = p * Vector.sub (bg, c)
                          in
                            Array.update (nextDp, idx, Array.sub (nextDp, idx) + add);
                            iterC (c + 1)
                          end
                    in
                      iterC 0
                    end
                  else ();
                  iterS (s + 1)
                end
          in
            iterS 0;
            dpStep (j + 1, nextMax, nextDp)
          end

      val dp0 = Array.fromList [1.0]
      val dist = dpStep (0, 0, dp0)
      val sfArr = Array.array (maxSum + 1, 0.0)
      fun buildSf (s, running) =
        if s < 0 then ()
        else
          let
            val r' = Real.min (1.0, running + Array.sub (dist, s))
          in
            Array.update (sfArr, s, r');
            buildSf (s - 1, r')
          end
      val () = buildSf (maxSum, 0.0)
    in
      (scale, baseOffset, maxSum, Vector.tabulate (maxSum + 1, fn i => Array.sub (sfArr, i)))
    end

  fun pwmFromCounts {
    alphabet : BioSeq.alphabet,
    counts : (char * real) list vector,
    background : (char * real) list,
    pseudocount : real
  } : pwm =
    (let
       val width = Vector.length counts
       val () =
         if width <= 0 then
           failBio (BioError.InvalidArgument, "EMPTY_PWM", "pwmFromCounts requires non-empty counts")
         else ()
       val () =
         if Real.isNan pseudocount orelse pseudocount < 0.0 then
           failBio (BioError.InvalidArgument, "INVALID_PSEUDOCOUNT", "pseudocount must be >= 0.0")
         else ()
       val resList = alphabetResidues (alphabet, counts, background)
       val sigma = List.length resList
       val () =
         if sigma <= 0 then
           failBio (BioError.InvalidArgument, "EMPTY_ALPHABET", "PWM alphabet has no residues")
         else ()
       val residues = Vector.fromList resList
       val cToIArr = Array.array (256, ~1)
       val () = Vector.appi (fn (i, c) => Array.update (cToIArr, Char.ord c, i)) residues
       val charToIdx = Vector.tabulate (256, fn i => Array.sub (cToIArr, i))

       val bgArr = Array.array (sigma, 0.0)
       val () =
         case background of
           [] =>
             let val u = 1.0 / Real.fromInt sigma in
               Array.modify (fn _ => u) bgArr
             end
         | _ =>
             let
               fun addBg (c, w) =
                 let
                   val () =
                     if Real.isNan w orelse w < 0.0 then
                       failBio (BioError.InvalidArgument, "INVALID_BACKGROUND", "background weight must be >= 0.0")
                     else ()
                   val nc = normCharForAlpha (alphabet, c)
                   val idx = Vector.sub (charToIdx, Char.ord nc)
                 in
                   if idx >= 0 then
                     Array.update (bgArr, idx, Array.sub (bgArr, idx) + w)
                   else ()
                 end
               val () = List.app addBg background
               val bgSum = Array.foldl (op +) 0.0 bgArr
               val () =
                 if bgSum <= 0.0 then
                   failBio (BioError.InvalidArgument, "INVALID_BACKGROUND", "background weights must sum to > 0")
                 else ()
               fun normBg i =
                 if i >= sigma then ()
                 else
                   let
                     val v = Array.sub (bgArr, i) / bgSum
                     val v' = if v <= 0.0 then 1.0e~9 else v
                   in
                     Array.update (bgArr, i, v');
                     normBg (i + 1)
                   end
               val () = normBg 0
               val bgSum2 = Array.foldl (op +) 0.0 bgArr
             in
               Array.modify (fn v => v / bgSum2) bgArr
             end
       val bgVec = Vector.tabulate (sigma, fn i => Array.sub (bgArr, i))

       val scoreArr = Array.array (width * sigma, 0.0)
       fun fillCol j =
         if j >= width then ()
         else
           let
             val colCnt = Array.array (sigma, 0.0)
             fun addCnt (c, v) =
               let
                 val () =
                   if Real.isNan v orelse v < 0.0 then
                     failBio (BioError.InvalidArgument, "INVALID_PWM_COUNT", "PWM count must be >= 0.0")
                   else ()
                 val nc = normCharForAlpha (alphabet, c)
                 val idx = Vector.sub (charToIdx, Char.ord nc)
               in
                 if idx >= 0 then
                   Array.update (colCnt, idx, Array.sub (colCnt, idx) + v)
                 else ()
               end
             val () = List.app addCnt (Vector.sub (counts, j))
             val total = Array.foldl (op +) 0.0 colCnt
             val denom = total + pseudocount
             fun fillSym c =
               if c >= sigma then ()
               else
                 let
                   val b = Vector.sub (bgVec, c)
                   val p =
                     if denom <= 0.0 then b
                     else (Array.sub (colCnt, c) + pseudocount * b) / denom
                   val pSafe = if p <= 0.0 then 1.0e~12 else p
                   val sc = Math.ln (pSafe / b) / ln2
                 in
                   Array.update (scoreArr, j * sigma + c, sc);
                   fillSym (c + 1)
                 end
           in
             fillSym 0;
             fillCol (j + 1)
           end
       val () = fillCol 0
       val scoresVec = Vector.tabulate (width * sigma, fn i => Array.sub (scoreArr, i))
       val (scale, baseOffset, maxSum, sf) = computePwmDp (width, sigma, scoresVec, bgVec)
     in
       {
         alphabet = alphabet,
         width = width,
         residues = residues,
         charToIdx = charToIdx,
         scores = scoresVec,
         background = bgVec,
         scale = scale,
         baseOffset = baseOffset,
         maxSum = maxSum,
         sf = sf
       }
     end)
    handle ex => wrapExn ex

  fun pwmFromMsa {background : (char * real) list, pseudocount : real} (m : BioMsa.msa) : pwm =
    (let
       val w = BioMsa.columnCount m
       val () =
         if w <= 0 then
           failBio (BioError.InvalidArgument, "EMPTY_MSA", "pwmFromMsa requires non-empty MSA columns")
         else ()
       val profs = BioMsa.columnProfiles m
       val counts = Vector.tabulate (w, fn j =>
         let val cp = Vector.sub (profs, j) in
           List.foldr (fn ((c, n), acc) =>
             if c = #"-" orelse c = #"." then acc else (c, Real.fromInt n) :: acc)
             [] (#counts cp)
         end)
     in
       pwmFromCounts {
         alphabet = BioMsa.alphabetOf m,
         counts = counts,
         background = background,
         pseudocount = pseudocount
       }
     end)
    handle ex => wrapExn ex

  fun pwmLength (p : pwm) : int = #width p

  fun pwmThresholdForPValue (p : pwm, alpha : real) : real =
    (let
       val () =
         if Real.isNan alpha orelse alpha <= 0.0 orelse alpha > 1.0 then
           failBio (BioError.InvalidArgument, "INVALID_PVALUE",
                    "pwmThresholdForPValue requires alpha in (0.0, 1.0]")
         else ()
       val sf = #sf p
       val maxS = #maxSum p
       val scale = #scale p
       val baseOff = #baseOffset p
       fun findIdx s =
         if s > maxS then
           Real.fromInt (baseOff + maxS + 1) / scale
         else if Vector.sub (sf, s) <= alpha then
           Real.fromInt (baseOff + s) / scale
         else
           findIdx (s + 1)
     in
       findIdx 0
     end)
    handle ex => wrapExn ex

  fun pValueForScore (p : pwm, sc : real) : real =
    let
      val s = Real.round (sc * (#scale p)) - (#baseOffset p)
    in
      if s <= 0 then 1.0
      else if s > #maxSum p then 0.0
      else Vector.sub (#sf p, s)
    end

  fun complementByte (alpha : BioSeq.alphabet, b : Word8.word) : int =
    case Word8.toInt b of
      65 => if alpha = BioSeq.Rna then 85 else 84  (* A -> T/U *)
    | 84 => 65  (* T -> A *)
    | 85 => 65  (* U -> A *)
    | 67 => 71  (* C -> G *)
    | 71 => 67  (* G -> C *)
    | x => x

  fun scanPwm {pValueThreshold : real, bothStrands : bool} (p : pwm, seq : BioSeq.seq) : motif_hit list =
    (let
       val () =
         if Real.isNan pValueThreshold orelse pValueThreshold <= 0.0 orelse pValueThreshold > 1.0 then
           failBio (BioError.InvalidArgument, "INVALID_PVALUE",
                    "scanPwm requires pValueThreshold in (0.0, 1.0]")
         else ()
       val sAlpha = BioSeq.alphabetOf seq
       val pAlpha = #alphabet p
       val () =
         if sAlpha <> pAlpha then
           failBio (BioError.Alphabet, "ALPHABET_MISMATCH",
                    "scanPwm: sequence alphabet does not match PWM alphabet")
         else ()
       val w = #width p
       val n = BioSeq.length seq
       val bytes = BioSeq.toBytes seq
       val cToI = #charToIdx p
       val scores = #scores p
       val sigma = Vector.length (#residues p)
       val canRev = bothStrands andalso (pAlpha = BioSeq.Dna orelse pAlpha = BioSeq.Rna)

       fun scoreFwd i =
         let
           fun go (j, acc) =
             if j >= w then SOME acc
             else
               let
                 val b = Word8.toInt (Word8Vector.sub (bytes, i + j))
                 val idx = Vector.sub (cToI, b)
               in
                 if idx < 0 then NONE
                 else go (j + 1, acc + Vector.sub (scores, j * sigma + idx))
               end
         in
           go (0, 0.0)
         end

       fun scoreRev i =
         let
           fun go (j, acc) =
             if j >= w then SOME acc
             else
               let
                 val b = complementByte (pAlpha, Word8Vector.sub (bytes, i + w - 1 - j))
                 val idx = Vector.sub (cToI, b)
               in
                 if idx < 0 then NONE
                 else go (j + 1, acc + Vector.sub (scores, j * sigma + idx))
               end
         in
           go (0, 0.0)
         end

       fun scan (i, acc) =
         if i > n - w then List.rev acc
         else
           let
             val acc1 =
               case scoreFwd i of
                 NONE => acc
               | SOME sc =>
                   let val pv = pValueForScore (p, sc) in
                     if pv <= pValueThreshold then
                       {pos = i, strand = BioCoord.Plus, score = sc, pValue = pv} :: acc
                     else acc
                   end
             val acc2 =
               if not canRev then acc1
               else
                 case scoreRev i of
                   NONE => acc1
                 | SOME sc =>
                     let val pv = pValueForScore (p, sc) in
                       if pv <= pValueThreshold then
                         {pos = i, strand = BioCoord.Minus, score = sc, pValue = pv} :: acc1
                       else acc1
                     end
           in
             scan (i + 1, acc2)
           end
     in
       if n < w then [] else scan (0, [])
     end)
    handle ex => wrapExn ex
end
