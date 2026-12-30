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
    discScores : int vector,   (* width * sigma, discretized DP offsets >= 0 *)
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

  (* ---- SA-IS Suffix Array, LCP, BWT & LF-Mapping Inversion (via lib/suffix) ---- *)

  fun suffixArray (s : Word8Vector.vector) : int vector =
    SuffixArray.suffixArrayBytes s
    handle exn => wrapExn exn

  fun lcpArray (s : Word8Vector.vector, sa : int vector) : int vector =
    SuffixArray.lcpArrayBytes (s, sa)
    handle Size =>
             failBio (BioError.InvalidArgument, "LCP_LEN_MISMATCH",
                      "lcpArray: suffix array length " ^ Int.toString (Vector.length sa) ^
                      " does not match text length " ^ Int.toString (Word8Vector.length s))
         | Domain =>
             failBio (BioError.InvalidArgument, "INVALID_SUFFIX_ARRAY",
                      "lcpArray: suffix array is not a valid permutation")
         | exn => wrapExn exn

  fun bwt (s : Word8Vector.vector) : {bwt : Word8Vector.vector, primaryIndex : int} =
    SuffixArray.bwt s
    handle exn => wrapExn exn

  fun invertBwt {bwt = bv : Word8Vector.vector, primaryIndex : int} : Word8Vector.vector =
    SuffixArray.invertBwt {bwt = bv, primaryIndex = primaryIndex}
    handle Domain =>
             failBio (BioError.InvalidArgument, "INVALID_PRIMARY_INDEX",
                      "invertBwt: primaryIndex " ^ Int.toString primaryIndex ^
                      " out of range for BWT of length " ^ Int.toString (Word8Vector.length bv))
         | exn => wrapExn exn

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
      : real * int * int * int vector * real vector =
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
      (scale, baseOffset, maxSum,
       Vector.tabulate (width * sigma, fn i => Array.sub (discScores, i)),
       Vector.tabulate (maxSum + 1, fn i => Array.sub (sfArr, i)))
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
         if not (Real.isFinite pseudocount) orelse pseudocount < 0.0 then
           failBio (BioError.InvalidArgument, "INVALID_PSEUDOCOUNT", "pseudocount must be finite and >= 0.0")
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
                     if not (Real.isFinite w) orelse w < 0.0 then
                       failBio (BioError.InvalidArgument, "INVALID_BACKGROUND", "background weight must be finite and >= 0.0")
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
                 if not (Real.isFinite bgSum) orelse bgSum <= 0.0 then
                   failBio (BioError.InvalidArgument, "INVALID_BACKGROUND", "background weights must sum to a finite value > 0")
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
                   if not (Real.isFinite v) orelse v < 0.0 then
                     failBio (BioError.InvalidArgument, "INVALID_PWM_COUNT", "PWM count must be finite and >= 0.0")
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
             val () =
               if not (Real.isFinite denom) then
                 failBio (BioError.InvalidArgument, "INVALID_PWM_COUNT", "PWM column total overflowed to non-finite value")
               else ()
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
       val (scale, baseOffset, maxSum, discScoresVec, sf) = computePwmDp (width, sigma, scoresVec, bgVec)
     in
       {
         alphabet = alphabet,
         width = width,
         residues = residues,
         charToIdx = charToIdx,
         scores = scoresVec,
         discScores = discScoresVec,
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
       val discScores = #discScores p
       val sf = #sf p
       val sigma = Vector.length (#residues p)
       val canRev = bothStrands andalso (pAlpha = BioSeq.Dna orelse pAlpha = BioSeq.Rna)

       fun scoreFwd i =
         let
           fun go (j, acc, dAcc) =
             if j >= w then SOME (acc, dAcc)
             else
               let
                 val b = Word8.toInt (Word8Vector.sub (bytes, i + j))
                 val idx = Vector.sub (cToI, b)
               in
                 if idx < 0 then NONE
                 else
                   let val off = j * sigma + idx in
                     go (j + 1, acc + Vector.sub (scores, off), dAcc + Vector.sub (discScores, off))
                   end
               end
         in
           go (0, 0.0, 0)
         end

       fun scoreRev i =
         let
           fun go (j, acc, dAcc) =
             if j >= w then SOME (acc, dAcc)
             else
               let
                 val b = complementByte (pAlpha, Word8Vector.sub (bytes, i + w - 1 - j))
                 val idx = Vector.sub (cToI, b)
               in
                 if idx < 0 then NONE
                 else
                   let val off = j * sigma + idx in
                     go (j + 1, acc + Vector.sub (scores, off), dAcc + Vector.sub (discScores, off))
                   end
               end
         in
           go (0, 0.0, 0)
         end

       fun scan (i, acc) =
         if i > n - w then List.rev acc
         else
           let
             val acc1 =
               case scoreFwd i of
                 NONE => acc
               | SOME (sc, dIdx) =>
                   let val pv = Vector.sub (sf, dIdx) in
                     if pv <= pValueThreshold then
                       {pos = i, strand = BioCoord.Plus, score = sc, pValue = pv} :: acc
                     else acc
                   end
             val acc2 =
               if not canRev then acc1
               else
                 case scoreRev i of
                   NONE => acc1
                 | SOME (sc, dIdx) =>
                     let val pv = Vector.sub (sf, dIdx) in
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
