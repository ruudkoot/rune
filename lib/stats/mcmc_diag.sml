(* ArviZ/Stan-compatible MCMC convergence diagnostics, information criteria,
   model comparison, bridge sampling marginal likelihoods, and Simulation-Based
   Calibration (`sbc`).

   Implements: MCMC_DIAG *)
structure McmcDiag :> MCMC_DIAG =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack

  type param_summary = {
    name : string,
    mean : real,
    sd : real,
    hdiLo : real,
    hdiHi : real,
    q05 : real,
    median : real,
    q95 : real,
    mcseMean : real,
    mcseSd : real,
    essBulk : real,
    essTail : real,
    rHat : real
  }

  type loo_result = {
    elpdLoo : real,
    se : real,
    pLoo : real,
    looIc : real,
    paretoK : T.f64,
    badKCount : int,
    pointwiseElpd : T.f64
  }

  val lim = StatsLimits.default
  val halfLn2Pi = 0.5 * Math.ln (2.0 * Math.pi)
  val twoPi = 2.0 * Math.pi

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Validation & Array Utilities ---- *)

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains NaN or Inf")
        else loop (i + 1)
    in
      loop 0
    end

  fun allFiniteVec (v : RealVector.vector) : bool =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then true
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  (* Iterative O(N log N) in-place heapsort of RealArray.array (zero recursion depth, zero list allocs). *)
  fun sortRealArrayInPlace (arr : RealArray.array, n : int) : unit =
    let
      fun siftDown (start : int, endIdx : int) : unit =
        let
          fun loop root =
            let val child = 2 * root + 1
            in
              if child > endIdx then ()
              else
                let
                  val swapIdx =
                    if child + 1 <= endIdx andalso
                       RealArray.sub (arr, child) < RealArray.sub (arr, child + 1)
                    then child + 1
                    else child
                in
                  if RealArray.sub (arr, root) < RealArray.sub (arr, swapIdx) then
                    let val tmp = RealArray.sub (arr, root)
                    in
                      RealArray.update (arr, root, RealArray.sub (arr, swapIdx));
                      RealArray.update (arr, swapIdx, tmp);
                      loop swapIdx
                    end
                  else ()
                end
            end
        in
          loop start
        end
      fun heapify i =
        if i < 0 then ()
        else (siftDown (i, n - 1); heapify (i - 1))
      fun drain endIdx =
        if endIdx <= 0 then ()
        else
          let val tmp = RealArray.sub (arr, 0)
          in
            RealArray.update (arr, 0, RealArray.sub (arr, endIdx));
            RealArray.update (arr, endIdx, tmp);
            siftDown (0, endIdx - 1);
            drain (endIdx - 1)
          end
    in
      if n <= 1 then ()
      else (heapify ((n - 2) div 2); drain (n - 1))
    end

  (* Iterative in-place heapsort of integer index array by value in `vals`. *)
  fun sortIndexArrayByReal (vals : RealArray.array, idxs : int array, n : int) : unit =
    let
      fun less (i, j) =
        RealArray.sub (vals, Array.sub (idxs, i)) < RealArray.sub (vals, Array.sub (idxs, j))
      fun siftDown (start : int, endIdx : int) : unit =
        let
          fun loop root =
            let val child = 2 * root + 1
            in
              if child > endIdx then ()
              else
                let
                  val swapIdx =
                    if child + 1 <= endIdx andalso less (child, child + 1) then child + 1
                    else child
                in
                  if less (root, swapIdx) then
                    let val tmp = Array.sub (idxs, root)
                    in
                      Array.update (idxs, root, Array.sub (idxs, swapIdx));
                      Array.update (idxs, swapIdx, tmp);
                      loop swapIdx
                    end
                  else ()
                end
            end
        in
          loop start
        end
      fun heapify i =
        if i < 0 then ()
        else (siftDown (i, n - 1); heapify (i - 1))
      fun drain endIdx =
        if endIdx <= 0 then ()
        else
          let val tmp = Array.sub (idxs, 0)
          in
            Array.update (idxs, 0, Array.sub (idxs, endIdx));
            Array.update (idxs, endIdx, tmp);
            siftDown (0, endIdx - 1);
            drain (endIdx - 1)
          end
    in
      if n <= 1 then ()
      else (heapify ((n - 2) div 2); drain (n - 1))
    end

  val sortedQuantileR7 = StatsInternal.quantileSortedArrR7

  fun isExactConstantArr (arr : RealArray.array, n : int) : bool =
    if n <= 1 then true
    else
      let
        val x0 = RealArray.sub (arr, 0)
        fun loop i =
          if i >= n then true
          else if Real.== (RealArray.sub (arr, i), x0) then loop (i + 1)
          else false
      in
        loop 1
      end

  fun isExactConstantVec (v : RealVector.vector) : bool =
    let
      val n = RealVector.length v
    in
      if n <= 1 then true
      else
        let
          val x0 = RealVector.sub (v, 0)
          fun loop i =
            if i >= n then true
            else if Real.== (RealVector.sub (v, i), x0) then loop (i + 1)
            else false
        in
          loop 1
        end
    end

  fun arrayMeanAndSd (arr : RealArray.array, n : int) : real * real =
    if n <= 0 then (0.0, 0.0)
    else if isExactConstantArr (arr, n) then (RealArray.sub (arr, 0), 0.0)
    else
      let
        fun sumL (i, acc) =
          if i >= n then acc else sumL (i + 1, acc + RealArray.sub (arr, i))
        val mean = sumL (0, 0.0) / Real.fromInt n
      in
        if n <= 1 then (mean, 0.0)
        else
          let
            fun ssL (i, acc) =
              if i >= n then acc
              else
                let val d = RealArray.sub (arr, i) - mean
                in ssL (i + 1, acc + d * d) end
            val varSample = ssL (0, 0.0) / Real.fromInt (n - 1)
          in
            (mean, if varSample > 0.0 then Math.sqrt varSample else 0.0)
          end
      end

  fun sortedHdi (sorted : RealArray.array, n : int, prob : real) : real * real =
    if n = 1 then
      let val v = RealArray.sub (sorted, 0) in (v, v) end
    else
      let
        val incRaw = Real.floor (prob * Real.fromInt n)
        val inc = Int.max (1, Int.min (n - 1, incRaw))
        val nIntervals = n - inc
        fun search (i, bestI, bestW) =
          if i >= nIntervals then
            (RealArray.sub (sorted, bestI), RealArray.sub (sorted, bestI + inc))
          else
            let val w = RealArray.sub (sorted, i + inc) - RealArray.sub (sorted, i)
            in
              if w < bestW then search (i + 1, i, w)
              else search (i + 1, bestI, bestW)
            end
        val w0 = RealArray.sub (sorted, inc) - RealArray.sub (sorted, 0)
      in
        search (1, 0, w0)
      end

  (* ---- Chain Extraction & Blom Rank-Normalization ---- *)

  fun unpackChainMatrix (name : string, x : T.f64) : int * int * RealArray.array =
    let
      val shp = T.shape x
      val (nChains, nDraws) =
        case shp of
          [d] => (1, d)
        | [c, d] => (c, d)
        | c :: d :: rest =>
            let val rem = List.foldl op * 1 rest
            in
              if rem = 1 then (c, d)
              else StatsError.fail (StatsError.ShapeMismatch,
                     name ^ ": expected shape [nDraws], [nChains, nDraws], or [nChains, nDraws, 1]")
            end
        | [] => StatsError.fail (StatsError.ShapeMismatch, name ^ ": scalar tensor is not a chain array")
      val () =
        if nChains < 1 then
          StatsError.fail (StatsError.EmptyData, name ^ ": nChains must be >= 1")
        else if nChains > #maxChains lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": nChains exceeds maxChains limit")
        else if nDraws < 4 then
          StatsError.fail (StatsError.InsufficientData, name ^ ": need at least 4 draws per chain")
        else if nDraws > #maxDraws lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": nDraws exceeds maxDraws limit")
        else ()
      val v = T.toRealVector x
      val () = checkFiniteVec (name, v)
      val arr = RealArray.tabulate (nChains * nDraws, fn i => RealVector.sub (v, i))
    in
      (nChains, nDraws, arr)
    end

  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  (* Vehtari et al. (2021) Blom inverse-normal rank transformation across all S draws. *)
  fun blomRankNormalizeInPlace (vals : RealArray.array, s : int, outZ : RealArray.array) : unit =
    let
      val idxs = Array.tabulate (s, fn i => i)
      val () = sortIndexArrayByReal (vals, idxs, s)
      val denom = Real.fromInt s + 0.25
      fun tieLoop lo =
        if lo >= s then ()
        else
          let
            val vLo = RealArray.sub (vals, Array.sub (idxs, lo))
            fun findHi hi =
              if hi < s andalso Real.== (RealArray.sub (vals, Array.sub (idxs, hi)), vLo) then
                findHi (hi + 1)
              else hi
            val hi = findHi (lo + 1)
            (* Average 1-based rank over [lo..hi-1] is 0.5 * ((lo + 1) + hi). *)
            val avgRank = 0.5 * Real.fromInt (lo + 1 + hi)
            val p = (avgRank - 0.375) / denom
            val z = Dist.quantile stdNormal p
            fun fill k =
              if k >= hi then ()
              else (RealArray.update (outZ, Array.sub (idxs, k), z); fill (k + 1))
          in
            fill lo;
            tieLoop hi
          end
    in
      tieLoop 0
    end

  (* Split each chain into first half [0 .. half-1] and second half [nDraws - half .. nDraws - 1]. *)
  fun splitRhatRaw (nChains : int, nDraws : int, arr : RealArray.array) : real =
    let
      val half = nDraws div 2
      val mSplit = 2 * nChains
      val mReal = Real.fromInt mSplit
      val nReal = Real.fromInt half
      val nMinus1 = Real.fromInt (half - 1)
      val splitMeans = RealArray.array (mSplit, 0.0)
      val splitVars = RealArray.array (mSplit, 0.0)

      fun computeHalf (c, hOff, splitIdx) =
        let
          val baseOff = c * nDraws + hOff
          fun sumL (k, acc) =
            if k >= half then acc
            else sumL (k + 1, acc + RealArray.sub (arr, baseOff + k))
          val mean = sumL (0, 0.0) / nReal
          fun ssL (k, acc) =
            if k >= half then acc
            else
              let val d = RealArray.sub (arr, baseOff + k) - mean
              in ssL (k + 1, acc + d * d) end
          val s2 = ssL (0, 0.0) / nMinus1
        in
          RealArray.update (splitMeans, splitIdx, mean);
          RealArray.update (splitVars, splitIdx, s2)
        end

      fun chainLoop c =
        if c >= nChains then ()
        else (
          computeHalf (c, 0, 2 * c);
          computeHalf (c, nDraws - half, 2 * c + 1);
          chainLoop (c + 1)
        )
      val () = chainLoop 0

      fun sumArr (a, k, acc) =
        if k >= mSplit then acc else sumArr (a, k + 1, acc + RealArray.sub (a, k))
      val grandMean = sumArr (splitMeans, 0, 0.0) / mReal
      val w = sumArr (splitVars, 0, 0.0) / mReal
      fun bSs (k, acc) =
        if k >= mSplit then acc
        else
          let val d = RealArray.sub (splitMeans, k) - grandMean
          in bSs (k + 1, acc + d * d) end
      val b = (nReal / Real.fromInt (mSplit - 1)) * bSs (0, 0.0)
      val varHat = ((nReal - 1.0) / nReal) * w + (1.0 / nReal) * b
    in
      if w <= 1.0e~300 * Real.max (1.0, b) then
        if b <= 1.0e~300 then 1.0 else Real.posInf
      else
        Math.sqrt (varHat / w)
    end

  fun rHatFromArray (nChains : int, nDraws : int, arr : RealArray.array) : real =
    let
      val s = nChains * nDraws
      val zArr = RealArray.array (s, 0.0)
      val () = blomRankNormalizeInPlace (arr, s, zArr)
      val rBulk = splitRhatRaw (nChains, nDraws, zArr)

      (* Compute median for folded rank-normalized split-R-hat (Vehtari et al. 2021). *)
      val sorted = RealArray.tabulate (s, fn i => RealArray.sub (arr, i))
      val () = sortRealArrayInPlace (sorted, s)
      val med = sortedQuantileR7 (sorted, s, 0.5)
      val folded = RealArray.tabulate (s, fn i => Real.abs (RealArray.sub (arr, i) - med))
      val () = blomRankNormalizeInPlace (folded, s, zArr)
      val rTail = splitRhatRaw (nChains, nDraws, zArr)
    in
      if Real.isNan rBulk orelse Real.isNan rTail then 1.0
      else Real.max (rBulk, rTail)
    end

  (* Geyer initial positive + initial monotone sequence ESS on split chains via StatsInternal.autocovarianceFft. *)
  fun geyerEssFromArray (nChains : int, nDraws : int, arr : RealArray.array) : real =
    let
      val half = nDraws div 2
      val mSplit = 2 * nChains
      val mReal = Real.fromInt mSplit
      val nReal = Real.fromInt half
      val nMinus1 = Real.fromInt (half - 1)
      val sTotal = mSplit * half
      val sTotalReal = Real.fromInt sTotal

      val splitMeans = RealArray.array (mSplit, 0.0)
      val splitVars = RealArray.array (mSplit, 0.0)
      val meanAcov = RealArray.array (half, 0.0)
      val scaleBias = nReal / nMinus1

      fun processSplit (c, hOff, splitIdx) =
        let
          val baseOff = c * nDraws + hOff
          val sliceV = RealVector.tabulate (half, fn k => RealArray.sub (arr, baseOff + k))
          val sum = RealVector.foldl (op +) 0.0 sliceV
          val mean = sum / nReal
          val acov = StatsInternal.autocovarianceFft sliceV
          val s2 = RealVector.sub (acov, 0) * scaleBias
          fun accL t =
            if t >= half then ()
            else (
              RealArray.update (meanAcov, t, RealArray.sub (meanAcov, t) + RealVector.sub (acov, t) * scaleBias);
              accL (t + 1)
            )
        in
          RealArray.update (splitMeans, splitIdx, mean);
          RealArray.update (splitVars, splitIdx, s2);
          accL 0
        end

      fun chainLoop c =
        if c >= nChains then ()
        else (
          processSplit (c, 0, 2 * c);
          processSplit (c, nDraws - half, 2 * c + 1);
          chainLoop (c + 1)
        )
      val () = chainLoop 0

      fun sumArr (a, k, acc) =
        if k >= mSplit then acc else sumArr (a, k + 1, acc + RealArray.sub (a, k))
      val grandMean = sumArr (splitMeans, 0, 0.0) / mReal
      val w = sumArr (splitVars, 0, 0.0) / mReal
      fun bSs (k, acc) =
        if k >= mSplit then acc
        else
          let val d = RealArray.sub (splitMeans, k) - grandMean
          in bSs (k + 1, acc + d * d) end
      val b = (nReal / Real.fromInt (mSplit - 1)) * bSs (0, 0.0)
      val varHat = ((nReal - 1.0) / nReal) * w + (1.0 / nReal) * b
    in
      if varHat <= 1.0e~300 then sTotalReal
      else if w <= 1.0e~300 * Real.max (1.0, b) then 1.0
      else
        let
          fun rho t =
            let val cBar = RealArray.sub (meanAcov, t) / mReal
            in 1.0 - (w - cBar) / varHat end
          val rho0 = rho 0
          val rho1 = if half > 1 then rho 1 else 0.0
          val p0 = rho0 + rho1
        in
          if p0 <= 0.0 then sTotalReal
          else
            let
              fun pairLoop (k, prevP, sumP) =
                let val t0 = 2 * k
                    val t1 = t0 + 1
                in
                  if t1 >= half then sumP
                  else
                    let val pk = rho t0 + rho t1
                    in
                      if pk <= 0.0 then sumP
                      else
                        let val pMono = Real.min (prevP, pk)
                        in pairLoop (k + 1, pMono, sumP + pMono) end
                    end
                end
              val sumPairs = pairLoop (1, p0, p0)
              val tauHat = ~1.0 + 2.0 * sumPairs
              val log10S = Math.ln sTotalReal / Math.ln 10.0
              val maxEss = sTotalReal * Real.max (1.0, log10S)
              val minTau = sTotalReal / maxEss
            in
              if tauHat <= minTau then maxEss
              else sTotalReal / tauHat
            end
        end
    end

  fun essBulkFromArray (nChains : int, nDraws : int, arr : RealArray.array) : real =
    let
      val s = nChains * nDraws
      val zArr = RealArray.array (s, 0.0)
      val () = blomRankNormalizeInPlace (arr, s, zArr)
    in
      geyerEssFromArray (nChains, nDraws, zArr)
    end

  fun essTailFromArray (nChains : int, nDraws : int, arr : RealArray.array, sorted : RealArray.array) : real =
    let
      val s = nChains * nDraws
      val q05 = sortedQuantileR7 (sorted, s, 0.05)
      val q95 = sortedQuantileR7 (sorted, s, 0.95)
      val ind05 = RealArray.tabulate (s, fn i => if RealArray.sub (arr, i) <= q05 then 1.0 else 0.0)
      val ind95 = RealArray.tabulate (s, fn i => if RealArray.sub (arr, i) <= q95 then 1.0 else 0.0)
      val e05 = geyerEssFromArray (nChains, nDraws, ind05)
      val e95 = geyerEssFromArray (nChains, nDraws, ind95)
    in
      Real.min (e05, e95)
    end

  (* ---- Public Convergence Diagnostics ---- *)

  fun rHat (x : T.f64) : real =
    translateBoundary (fn () =>
      let val (c, d, arr) = unpackChainMatrix ("McmcDiag.rHat", x)
      in rHatFromArray (c, d, arr) end)

  fun essBulk (x : T.f64) : real =
    translateBoundary (fn () =>
      let val (c, d, arr) = unpackChainMatrix ("McmcDiag.essBulk", x)
      in essBulkFromArray (c, d, arr) end)

  fun essTail (x : T.f64) : real =
    translateBoundary (fn () =>
      let
        val (c, d, arr) = unpackChainMatrix ("McmcDiag.essTail", x)
        val s = c * d
        val sorted = RealArray.tabulate (s, fn i => RealArray.sub (arr, i))
        val () = sortRealArrayInPlace (sorted, s)
      in
        essTailFromArray (c, d, arr, sorted)
      end)

  fun summarize {hdiProb : real} (idata : Mcmc.inference_data) : param_summary vector =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite hdiProb) orelse hdiProb <= 0.0 orelse hdiProb >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "McmcDiag.summarize: hdiProb must lie in (0, 1)")
          else if #nChains idata < 1 then
            StatsError.fail (StatsError.EmptyData, "McmcDiag.summarize: nChains must be >= 1")
          else if #nChains idata > #maxChains lim then
            StatsError.fail (StatsError.LimitExceeded, "McmcDiag.summarize: nChains exceeds maxChains")
          else if #nDraws idata < 4 then
            StatsError.fail (StatsError.InsufficientData, "McmcDiag.summarize: need at least 4 draws per chain")
          else if #nDraws idata > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "McmcDiag.summarize: nDraws exceeds maxDraws")
          else if null (#posterior idata) then
            StatsError.fail (StatsError.EmptyData, "McmcDiag.summarize: posterior is empty")
          else ()

        val nChains = #nChains idata
        val nDraws = #nDraws idata
        val s = nChains * nDraws

        fun coordsToSuffix (elemShape : int list, elemIdx : int) : string =
          case elemShape of
            [] => ""
          | [1] => ""
          | _ =>
              let
                fun dec ([], _, acc) = acc
                  | dec (dimSz :: rest, rem, acc) =
                      dec (rest, rem div dimSz, (rem mod dimSz) :: acc)
                val coords = dec (List.rev elemShape, elemIdx, [])
              in
                "[" ^ String.concatWith "," (List.map Int.toString coords) ^ "]"
              end

        fun summarizeElem (fullName : string, elemCnt : int, elemIdx : int, flatVec : RealVector.vector)
          : param_summary =
          let
            val arr = RealArray.tabulate (s, fn k => RealVector.sub (flatVec, k * elemCnt + elemIdx))
            val sorted = RealArray.tabulate (s, fn k => RealArray.sub (arr, k))
            val () = sortRealArrayInPlace (sorted, s)
            val (mean, sdRaw) = arrayMeanAndSd (arr, s)
            val sd =
              if isExactConstantArr (arr, s) orelse sdRaw <= 1.0e~14 * Real.abs mean then 0.0
              else sdRaw
            val (hdiLo, hdiHi) = sortedHdi (sorted, s, hdiProb)
            val q05 = sortedQuantileR7 (sorted, s, 0.05)
            val median = sortedQuantileR7 (sorted, s, 0.50)
            val q95 = sortedQuantileR7 (sorted, s, 0.95)
            val essRaw = geyerEssFromArray (nChains, nDraws, arr)
            val mcseMean = if essRaw > 0.0 then sd / Math.sqrt essRaw else 0.0
            val mcseSd =
              if sd <= 1.0e~300 then 0.0
              else
                let
                  val devSq = RealArray.tabulate (s, fn k =>
                    let val d = RealArray.sub (arr, k) - mean in d * d end)
                  val (_, sdDevSq) = arrayMeanAndSd (devSq, s)
                  val essVar = geyerEssFromArray (nChains, nDraws, devSq)
                in
                  if essVar > 0.0 then (sdDevSq / Math.sqrt essVar) / (2.0 * sd) else 0.0
                end
            val eb = essBulkFromArray (nChains, nDraws, arr)
            val et = essTailFromArray (nChains, nDraws, arr, sorted)
            val rh = rHatFromArray (nChains, nDraws, arr)
          in
            {
              name = fullName,
              mean = mean,
              sd = sd,
              hdiLo = hdiLo,
              hdiHi = hdiHi,
              q05 = q05,
              median = median,
              q95 = q95,
              mcseMean = mcseMean,
              mcseSd = mcseSd,
              essBulk = eb,
              essTail = et,
              rHat = rh
            }
          end

        fun collectParam ((pName, tensor), acc) =
          let
            val shp = T.shape tensor
            val elemShape =
              case shp of
                c :: d :: rest =>
                  if c = nChains andalso d = nDraws then rest
                  else StatsError.fail (StatsError.ShapeMismatch,
                         "McmcDiag.summarize: parameter \"" ^ pName ^ "\" leading shape mismatch")
              | _ => StatsError.fail (StatsError.ShapeMismatch,
                       "McmcDiag.summarize: parameter \"" ^ pName ^ "\" must have rank >= 2")
            val elemCnt = List.foldl op * 1 elemShape
            val () =
              if elemCnt <= 0 then
                StatsError.fail (StatsError.EmptyData,
                  "McmcDiag.summarize: parameter \"" ^ pName ^ "\" has zero elements")
              else if elemCnt > #maxFeatures lim then
                StatsError.fail (StatsError.LimitExceeded,
                  "McmcDiag.summarize: parameter \"" ^ pName ^ "\" exceeds maxFeatures limit")
              else ()
            val flatVec = T.toRealVector tensor
            val () = checkFiniteVec ("McmcDiag.summarize." ^ pName, flatVec)
            fun loop (idx, a) =
              if idx >= elemCnt then a
              else
                let
                  val nm = pName ^ coordsToSuffix (elemShape, idx)
                  val ps = summarizeElem (nm, elemCnt, idx, flatVec)
                in
                  loop (idx + 1, ps :: a)
                end
          in
            loop (0, acc)
          end
      in
        Vector.fromList (List.rev (List.foldl collectParam [] (#posterior idata)))
      end)

  fun ebfmi (idata : Mcmc.inference_data) : real vector =
    translateBoundary (fn () =>
      case #sampleStats idata of
        NONE => StatsError.fail (StatsError.InvalidInput, "McmcDiag.ebfmi: sampleStats is required")
      | SOME stats =>
          let
            val eT = #energy stats
            val (nChains, nDraws) =
              case T.shape eT of
                [c, d] => (c, d)
              | _ => StatsError.fail (StatsError.ShapeMismatch, "McmcDiag.ebfmi: energy must have shape [nChains, nDraws]")
            val () =
              if nChains < 1 then StatsError.fail (StatsError.EmptyData, "McmcDiag.ebfmi: nChains < 1")
              else if nDraws < 2 then StatsError.fail (StatsError.InsufficientData, "McmcDiag.ebfmi: need >= 2 draws")
              else ()
            val ev = T.toRealVector eT
            val () = checkFiniteVec ("McmcDiag.ebfmi.energy", ev)
          in
            Vector.tabulate (nChains, fn c =>
              let
                val off = c * nDraws
                fun sumL (i, acc) =
                  if i >= nDraws then acc else sumL (i + 1, acc + RealVector.sub (ev, off + i))
                val mean = sumL (0, 0.0) / Real.fromInt nDraws
                fun accLoop (i, numAcc, denAcc) =
                  if i >= nDraws then (numAcc, denAcc)
                  else
                    let
                      val ei = RealVector.sub (ev, off + i)
                      val dMean = ei - mean
                      val numAcc' =
                        if i = 0 then numAcc
                        else
                          let val dStep = ei - RealVector.sub (ev, off + i - 1)
                          in numAcc + dStep * dStep end
                    in
                      accLoop (i + 1, numAcc', denAcc + dMean * dMean)
                    end
                val (num, den) = accLoop (0, 0.0, 0.0)
              in
                if den <= 1.0e~300 then 0.0 else num / den
              end)
          end)

  fun hdi {prob : real} (x : T.f64) : real * real =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite prob) orelse prob <= 0.0 orelse prob >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "McmcDiag.hdi: prob must lie in (0, 1)")
          else ()
        val n = T.size x
        val () =
          if n <= 0 then StatsError.fail (StatsError.EmptyData, "McmcDiag.hdi: empty input tensor")
          else if n > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "McmcDiag.hdi: size exceeds maxSamples")
          else ()
        val v = T.toRealVector x
        val () = checkFiniteVec ("McmcDiag.hdi", v)
        val sorted = RealArray.tabulate (n, fn i => RealVector.sub (v, i))
        val () = sortRealArrayInPlace (sorted, n)
      in
        sortedHdi (sorted, n, prob)
      end)

  (* ---- Single-Chain Stationarity Tests: Geweke & Heidelberger-Welch ---- *)

  fun unpackSingleChain (name : string, x : T.f64) : int * RealVector.vector =
    let
      val n =
        case T.shape x of
          [d] => d
        | [1, d] => d
        | _ => StatsError.fail (StatsError.ShapeMismatch,
                 name ^ ": expected 1-D [nDraws] or [1, nDraws] chain tensor")
      val () =
        if n <= 0 then StatsError.fail (StatsError.EmptyData, name ^ ": empty chain")
        else if n > #maxDraws lim then StatsError.fail (StatsError.LimitExceeded, name ^ ": exceeds maxDraws")
        else ()
      val v = T.toRealVector x
      val () = checkFiniteVec (name, v)
    in
      (n, v)
    end

  (* Spectral density at frequency 0 via Bartlett lag window over O(N log N) FFT autocovariance. *)
  fun spectralDensityZero (seg : RealVector.vector) : real =
    let
      val n = RealVector.length seg
    in
      if n <= 1 orelse isExactConstantVec seg then 0.0
      else
        let
          val mean = RealVector.foldl (op +) 0.0 seg / Real.fromInt n
          val acov = StatsInternal.autocovarianceFft seg
          val g0 = RealVector.sub (acov, 0)
          val maxLag = Int.min (n - 1, Int.max (1, Real.floor (2.0 * Math.pow (Real.fromInt n, 1.0 / 3.0))))
          val denom = Real.fromInt (maxLag + 1)
          fun sumL (k, acc) =
            if k > maxLag then acc
            else
              let val w = 1.0 - Real.fromInt k / denom
              in sumL (k + 1, acc + 2.0 * w * RealVector.sub (acov, k)) end
          val s0Raw = g0 + sumL (1, 0.0)
          val s0 = if s0Raw > 0.0 then s0Raw else Real.max (0.0, g0)
          val varThresh = 1.0e~24 * Real.max (1.0, mean * mean)
        in
          if g0 <= varThresh orelse s0 <= varThresh then 0.0
          else s0
        end
    end

  fun geweke {firstFrac : real, lastFrac : real} (x : T.f64) : real =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite firstFrac) orelse not (Real.isFinite lastFrac) orelse
             firstFrac <= 0.0 orelse lastFrac <= 0.0 orelse
             firstFrac + lastFrac > 1.0 then
            StatsError.fail (StatsError.InvalidConfig,
              "McmcDiag.geweke: require firstFrac > 0, lastFrac > 0, and firstFrac + lastFrac <= 1")
          else ()
        val (n, v) = unpackSingleChain ("McmcDiag.geweke", x)
        val n1 = Real.floor (firstFrac * Real.fromInt n)
        val n2 = Real.floor (lastFrac * Real.fromInt n)
        val () =
          if n1 < 2 orelse n2 < 2 orelse n1 + n2 > n then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.geweke: chain too short for requested firstFrac and lastFrac segments")
          else ()
      in
        if isExactConstantVec v then 0.0
        else
          let
            val seg1 = RealVector.tabulate (n1, fn i => RealVector.sub (v, i))
            val seg2 = RealVector.tabulate (n2, fn i => RealVector.sub (v, n - n2 + i))
            val m1 = RealVector.foldl (op +) 0.0 seg1 / Real.fromInt n1
            val m2 = RealVector.foldl (op +) 0.0 seg2 / Real.fromInt n2
            val s1 = spectralDensityZero seg1
            val s2 = spectralDensityZero seg2
            val se = Math.sqrt (s1 / Real.fromInt n1 + s2 / Real.fromInt n2)
            val scaleMean = Real.max (1.0, Real.max (Real.abs m1, Real.abs m2))
          in
            if se <= 1.0e~300 then
              if Real.abs (m1 - m2) <= 1.0e~12 * scaleMean then 0.0
              else if m1 > m2 then Real.posInf else Real.negInf
            else
              (m1 - m2) / se
          end
      end)

  (* Exact Anderson-Darling / coda::pcramer CDF for the Cramer-von Mises Brownian bridge integral. *)
  fun cramerVonMisesPValue (q : real) : real =
    if q <= 0.0 then 1.0
    else if q >= 15.0 then 0.0
    else
      let
        val sqrtQ = Math.sqrt q
        val invPiSqrtQ = 1.0 / (Math.pi * sqrtQ)
        fun termLoop (k, binomCoeff, acc) =
          if k >= 30 then acc
          else
            let
              val fk = Real.fromInt k
              val r = 4.0 * fk + 1.0
              val z = (r * r) / (16.0 * q)
              val ke = if z > 350.0 then 0.0 else Math.exp (~2.0 * z) * Special.besselKe (0.25, z)
              val term = binomCoeff * Math.sqrt r * ke
              val acc' = acc + term
              val nextBinom = binomCoeff * (fk + 0.5) / (fk + 1.0)
            in
              if k >= 4 andalso Real.abs term <= 1.0e~15 * Real.max (1.0, Real.abs acc') then acc'
              else termLoop (k + 1, nextBinom, acc')
            end
        val cdf = invPiSqrtQ * termLoop (0, 1.0, 0.0)
        val p = 1.0 - cdf
      in
        if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p
      end

  fun heidelbergerWelch (x : T.f64)
    : {passed : bool, startIdx : int, pValue : real, halfwidthPassed : bool} =
    translateBoundary (fn () =>
      let
        val (n, v) = unpackSingleChain ("McmcDiag.heidelbergerWelch", x)
        val () =
          if n < 10 then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.heidelbergerWelch: need at least 10 draws")
          else ()
      in
        if isExactConstantVec v then
          {
            passed = true,
            startIdx = 0,
            pValue = 1.0,
            halfwidthPassed = true
          }
        else
          let
            val halfStart = n div 2
            val secondHalf = RealVector.tabulate (n - halfStart, fn i => RealVector.sub (v, halfStart + i))
            val s0 = spectralDensityZero secondHalf

            fun cvmForStart (startIdx : int) : real * real * real =
              let
                val m = n - startIdx
                val mReal = Real.fromInt m
                val x0 = RealVector.sub (v, startIdx)
                fun isSliceConst i =
                  if i >= n then true
                  else if Real.== (RealVector.sub (v, i), x0) then isSliceConst (i + 1)
                  else false
              in
                if isSliceConst (startIdx + 1) then (0.0, 1.0, x0)
                else
                  let
                    fun sumL (i, acc) =
                      if i >= n then acc else sumL (i + 1, acc + RealVector.sub (v, i))
                    val mean = sumL (startIdx, 0.0) / mReal
                    val varThresh = 1.0e~24 * Real.max (1.0, mean * mean)
                  in
                    if s0 <= varThresh then
                      let
                        fun maxDevL (i, md) =
                          if i >= n then md
                          else maxDevL (i + 1, Real.max (md, Real.abs (RealVector.sub (v, i) - mean)))
                        val maxDev = maxDevL (startIdx, 0.0)
                      in
                        if maxDev <= 1.0e~12 * Real.max (1.0, Real.abs mean) then (0.0, 1.0, mean)
                        else (Real.posInf, 0.0, mean)
                      end
                    else
                      let
                        fun loop (k, partSum, ss) =
                          if k >= m then ss
                          else
                            let
                              val ps' = partSum + RealVector.sub (v, startIdx + k)
                              val diff = ps' - Real.fromInt (k + 1) * mean
                              val b = diff / Math.sqrt (mReal * s0)
                            in
                              loop (k + 1, ps', ss + b * b)
                            end
                        val stat = loop (0, 0.0, 0.0) / mReal
                        val pv = cramerVonMisesPValue stat
                      in
                        (stat, pv, mean)
                      end
                  end
              end

            val stepFracs = [0, 1, 2, 3, 4, 5]
            fun testFracs [] = (false, 0, #2 (cvmForStart 0), #3 (cvmForStart 0))
              | testFracs (f :: rest) =
                  let
                    val sIdx = (f * n) div 10
                  in
                    if n - sIdx < 4 then testFracs rest
                    else
                      let val (_, pv, mn) = cvmForStart sIdx
                      in
                        if pv > 0.05 then (true, sIdx, pv, mn)
                        else testFracs rest
                      end
                  end
            val (passed, bestStart, bestP, bestMean) = testFracs stepFracs
            val retainedLen = n - bestStart
            val retained = RealVector.tabulate (retainedLen, fn i => RealVector.sub (v, bestStart + i))
            val sSub = spectralDensityZero retained
            val z975 = Dist.quantile stdNormal 0.975
            val hw = z975 * Math.sqrt (sSub / Real.fromInt retainedLen)
            val tol = if Real.abs bestMean > 1.0e~12 then 0.1 * Real.abs bestMean else 0.1
            val hwPassed = passed andalso (hw <= tol)
          in
            {
              passed = passed,
              startIdx = bestStart,
              pValue = bestP,
              halfwidthPassed = hwPassed
            }
          end
      end)

  (* ---- PSIS (Zhang-Stephens Empirical-Bayes GPD) & PSIS-LOO / WAIC / looCompare ---- *)

  (* Core PSIS routine operating on `lwArr` of length `s`, returning `(kHat, logSumSmoothedWeights, smoothedSortedLogW)`
     in original index order via `outSmoothed`. *)
  fun psisSmoothInPlace (lwRaw : RealArray.array, s : int, outSmoothed : RealArray.array) : real =
    let
      val maxLw =
        let
          fun lp (i, m) = if i >= s then m else lp (i + 1, Real.max (m, RealArray.sub (lwRaw, i)))
        in
          lp (1, RealArray.sub (lwRaw, 0))
        end
      val idxs = Array.tabulate (s, fn i => i)
      val () = sortIndexArrayByReal (lwRaw, idxs, s)

      val mTailRaw = Int.min (s div 5, Real.floor (3.0 * Math.sqrt (Real.fromInt s)))
      val mTail =
        if mTailRaw >= 5 then mTailRaw
        else Int.min (s - 1, 5)
      val cutPos = s - mTail
      val uRaw = RealArray.sub (lwRaw, Array.sub (idxs, cutPos - 1))
      val uShifted = uRaw - maxLw

      fun copyShifted () =
        let
          fun cp i =
            if i >= s then ()
            else (RealArray.update (outSmoothed, i, RealArray.sub (lwRaw, i) - maxLw); cp (i + 1))
        in
          cp 0
        end
    in
      if maxLw - uRaw <= 1.0e~15 then
        (copyShifted (); 0.0)
      else
        let
          fun scanPos (j, cnt, sumDiff) =
            if j >= mTail then (cnt, sumDiff)
            else
              let val diff = RealArray.sub (lwRaw, Array.sub (idxs, cutPos + j)) - uRaw
              in
                if diff > 0.0 then scanPos (j + 1, cnt + 1, sumDiff + diff)
                else scanPos (j + 1, cnt, sumDiff)
              end
          val (mPos, sumPosDiff) = scanPos (0, 0, 0.0)
        in
          if mPos = 0 then
            (copyShifted (); 0.0)
          else
            let
              val expU = Math.exp uShifted
              val xTail = RealArray.tabulate (mTail, fn j =>
                let
                  val lwj = RealArray.sub (lwRaw, Array.sub (idxs, cutPos + j)) - maxLw
                  val diff = Math.exp lwj - expU
                in
                  if diff > 0.0 then diff else 0.0
                end)
              val xMax = RealArray.sub (xTail, mTail - 1)
              val q25Idx = Int.min (mTail - 1, Int.max (0, (mTail + 1) div 4 - 1))
              val x25Raw = RealArray.sub (xTail, q25Idx)
              val hillK = sumPosDiff / Real.fromInt mPos
            in
              if xMax <= 1.0e~300 orelse x25Raw <= 1.0e~300 orelse (maxLw - uRaw) > 500.0 then
                let
                  val () = copyShifted ()
                  val mPosReal = Real.fromInt mPos
                in
                  if mPos >= 5 then (hillK * mPosReal + 10.0 * 0.5) / (mPosReal + 10.0)
                  else hillK
                end
              else
                let
                  val x25 = x25Raw
                  val mGrid = 30 + Real.floor (Math.sqrt (Real.fromInt mTail))
                  val mTailReal = Real.fromInt mTail
                  val mGridReal = Real.fromInt mGrid

                  val thetaArr = RealArray.array (mGrid, 0.0)
                  val profArr = RealArray.array (mGrid, 0.0)
                  val invXMax = 1.0 / xMax

                  fun evalGrid j =
                    if j >= mGrid then ()
                    else
                      let
                        val th = invXMax + (1.0 - Math.sqrt (mGridReal / (Real.fromInt j + 0.5))) / (3.0 * x25)
                        fun sumLog (i, acc) =
                          if i >= mTail then acc
                          else
                            let val v = 1.0 - th * RealArray.sub (xTail, i)
                            in sumLog (i + 1, acc + Math.ln (if v > 1.0e~300 then v else 1.0e~300)) end
                        val kj = sumLog (0, 0.0) / mTailReal
                        val prof =
                          if Real.abs kj <= 1.0e~12 orelse Real.abs th <= 1.0e~300 then Real.negInf
                          else
                            let val sigmaJ = ~kj / th
                            in
                              if sigmaJ > 0.0 then ~mTailReal * (Math.ln sigmaJ + kj + 1.0)
                              else Real.negInf
                            end
                      in
                        RealArray.update (thetaArr, j, th);
                        RealArray.update (profArr, j, prof);
                        evalGrid (j + 1)
                      end
                  val () = evalGrid 0

                  val maxProf =
                    let
                      fun lp (j, mp) =
                        if j >= mGrid then mp
                        else
                          let val p = RealArray.sub (profArr, j)
                          in if Real.isFinite p then lp (j + 1, Real.max (mp, p)) else lp (j + 1, mp) end
                    in
                      lp (0, Real.negInf)
                    end
                in
                  if not (Real.isFinite maxProf) then
                    (copyShifted (); hillK)
                  else
                    let
                      fun sumW (j, accW, accTh) =
                        if j >= mGrid then (accW, accTh)
                        else
                          let val p = RealArray.sub (profArr, j)
                          in
                            if Real.isFinite p then
                              let val wj = Math.exp (p - maxProf)
                              in sumW (j + 1, accW + wj, accTh + wj * RealArray.sub (thetaArr, j)) end
                            else sumW (j + 1, accW, accTh)
                          end
                      val (sw, sth) = sumW (0, 0.0, 0.0)
                      val thH = if sw > 0.0 then sth / sw else 0.0
                      fun sumLog (i, acc) =
                        if i >= mTail then acc
                        else
                          let val v = 1.0 - thH * RealArray.sub (xTail, i)
                          in sumLog (i + 1, acc + Math.ln (if v > 1.0e~300 then v else 1.0e~300)) end
                      val kMle = sumLog (0, 0.0) / mTailReal
                      val sigRaw = if Real.abs thH > 1.0e~300 then ~kMle / thH else xMax
                      val sigmaHat = if sigRaw > 0.0 then sigRaw else xMax
                      (* Weakly informative empirical-Bayes shrinkage toward k = 0.5 (Vehtari et al. 2024). *)
                      val kHat = (kMle * mTailReal + 10.0 * 0.5) / (mTailReal + 10.0)

                      fun qGpd p =
                        if Real.abs kHat < 1.0e~8 then ~sigmaHat * Math.ln (1.0 - p)
                        else (sigmaHat / kHat) * (Math.pow (1.0 - p, ~kHat) - 1.0)

                      (* Copy body weights (already shifted by maxLw), smooth the M largest tail weights. *)
                      fun cpBody k =
                        if k >= cutPos then ()
                        else
                          let val idx = Array.sub (idxs, k)
                          in
                            RealArray.update (outSmoothed, idx, RealArray.sub (lwRaw, idx) - maxLw);
                            cpBody (k + 1)
                          end
                      val () = cpBody 0

                      fun smoothTail j =
                        if j >= mTail then ()
                        else
                          let
                            val idx = Array.sub (idxs, cutPos + j)
                            val pj = (Real.fromInt j + 0.5) / mTailReal
                            val qj = qGpd pj
                            val wSmooth = expU + (if qj > 0.0 then qj else 0.0)
                            val lwSmooth =
                              if wSmooth > 0.0 then Real.min (0.0, Math.ln wSmooth)
                              else Real.negInf
                          in
                            RealArray.update (outSmoothed, idx, lwSmooth);
                            smoothTail (j + 1)
                          end
                      val () = smoothTail 0
                    in
                      kHat
                    end
                end
            end
        end
    end

  fun psisParetoK (logWeights : T.f64) : real =
    translateBoundary (fn () =>
      let
        val s = T.size logWeights
        val () =
          if s < 5 then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.psisParetoK: need at least 5 log-weights")
          else if s > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded,
              "McmcDiag.psisParetoK: size exceeds maxSamples limit")
          else ()
        val v = T.toRealVector logWeights
        val () = checkFiniteVec ("McmcDiag.psisParetoK", v)
        val lwArr = RealArray.tabulate (s, fn i => RealVector.sub (v, i))
        val outArr = RealArray.array (s, 0.0)
      in
        psisSmoothInPlace (lwArr, s, outArr)
      end)

  fun logSumExpArray (arr : RealArray.array, n : int) : real =
    let
      fun maxL (i, m) = if i >= n then m else maxL (i + 1, Real.max (m, RealArray.sub (arr, i)))
      val m = maxL (1, RealArray.sub (arr, 0))
    in
      if not (Real.isFinite m) then m
      else
        let
          fun sumL (i, acc) =
            if i >= n then acc else sumL (i + 1, acc + Math.exp (RealArray.sub (arr, i) - m))
        in
          m + Math.ln (sumL (0, 0.0))
        end
    end

  fun unpackLogLikelihood (name : string, idata : Mcmc.inference_data)
    : int * int * int * RealVector.vector =
    case #logLikelihood idata of
      NONE => StatsError.fail (StatsError.InvalidInput, name ^ ": idata.logLikelihood is required")
    | SOME llT =>
        let
          val (nChains, nDraws, nObs) =
            case T.shape llT of
              [c, d, n] => (c, d, n)
            | _ => StatsError.fail (StatsError.ShapeMismatch,
                     name ^ ": logLikelihood must have shape [nChains, nDraws, nObs]")
          val () =
            if nChains < 1 orelse nDraws < 1 orelse nObs < 1 then
              StatsError.fail (StatsError.EmptyData, name ^ ": empty logLikelihood")
            else if nChains <> #nChains idata orelse nDraws <> #nDraws idata then
              StatsError.fail (StatsError.ShapeMismatch,
                name ^ ": logLikelihood leading shape disagrees with nChains/nDraws")
            else if nObs > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, name ^ ": nObs exceeds maxSamples limit")
            else ()
          val v = T.toRealVector llT
          val () = checkFiniteVec (name ^ ".logLikelihood", v)
        in
          (nChains, nDraws, nObs, v)
        end

  fun psisLoo (idata : Mcmc.inference_data) : loo_result =
    translateBoundary (fn () =>
      let
        val (nChains, nDraws, nObs, llVec) = unpackLogLikelihood ("McmcDiag.psisLoo", idata)
        val s = nChains * nDraws
        val () =
          if s < 5 then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.psisLoo: need at least 5 total draws for PSIS tail fitting")
          else ()
        val lnS = Math.ln (Real.fromInt s)
        val kArr = RealArray.array (nObs, 0.0)
        val elpdArr = RealArray.array (nObs, 0.0)
        val badRef = ref 0
        val elpdNaiveRef = ref 0.0

        val lwObs = RealArray.array (s, 0.0)
        val lwSmooth = RealArray.array (s, 0.0)
        val llObs = RealArray.array (s, 0.0)
        val prodArr = RealArray.array (s, 0.0)

        fun obsLoop i =
          if i >= nObs then ()
          else
            let
              fun fillS k =
                if k >= s then ()
                else
                  let val llki = RealVector.sub (llVec, k * nObs + i)
                  in
                    RealArray.update (llObs, k, llki);
                    RealArray.update (lwObs, k, ~llki);
                    fillS (k + 1)
                  end
              val () = fillS 0
              val kHat = psisSmoothInPlace (lwObs, s, lwSmooth)
              val () =
                if kHat > 0.7 then badRef := !badRef + 1 else ()
              val logSumW = logSumExpArray (lwSmooth, s)
              fun fillProd k =
                if k >= s then ()
                else (
                  RealArray.update (prodArr, k, RealArray.sub (lwSmooth, k) + RealArray.sub (llObs, k));
                  fillProd (k + 1)
                )
              val () = fillProd 0
              val elpdI = logSumExpArray (prodArr, s) - logSumW
              val lppdI = logSumExpArray (llObs, s) - lnS
            in
              RealArray.update (kArr, i, kHat);
              RealArray.update (elpdArr, i, elpdI);
              elpdNaiveRef := !elpdNaiveRef + lppdI;
              obsLoop (i + 1)
            end
        val () = obsLoop 0

        val elpdLoo =
          let
            fun sumL (i, acc) = if i >= nObs then acc else sumL (i + 1, acc + RealArray.sub (elpdArr, i))
          in sumL (0, 0.0) end
        val se =
          if nObs <= 1 then 0.0
          else
            let
              val (_, sdObs) = arrayMeanAndSd (elpdArr, nObs)
            in
              Math.sqrt (Real.fromInt nObs) * sdObs
            end
        val pLoo = !elpdNaiveRef - elpdLoo
      in
        {
          elpdLoo = elpdLoo,
          se = se,
          pLoo = pLoo,
          looIc = ~2.0 * elpdLoo,
          paretoK = T.fromRealVector ([nObs], RealArray.vector kArr),
          badKCount = !badRef,
          pointwiseElpd = T.fromRealVector ([nObs], RealArray.vector elpdArr)
        }
      end)

  fun waic (idata : Mcmc.inference_data)
    : {elpdWaic : real, se : real, pWaic : real, waic : real, pointwiseElpd : T.f64} =
    translateBoundary (fn () =>
      let
        val (nChains, nDraws, nObs, llVec) = unpackLogLikelihood ("McmcDiag.waic", idata)
        val s = nChains * nDraws
        val () =
          if s < 2 then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.waic: need at least 2 total draws")
          else ()
        val lnS = Math.ln (Real.fromInt s)
        val elpdArr = RealArray.array (nObs, 0.0)
        val pWaicRef = ref 0.0
        val llObs = RealArray.array (s, 0.0)

        fun obsLoop i =
          if i >= nObs then ()
          else
            let
              fun fillS k =
                if k >= s then ()
                else (RealArray.update (llObs, k, RealVector.sub (llVec, k * nObs + i)); fillS (k + 1))
              val () = fillS 0
              val lppdI = logSumExpArray (llObs, s) - lnS
              val (_, sdI) = arrayMeanAndSd (llObs, s)
              val pWaicI = sdI * sdI
              val elpdI = lppdI - pWaicI
            in
              RealArray.update (elpdArr, i, elpdI);
              pWaicRef := !pWaicRef + pWaicI;
              obsLoop (i + 1)
            end
        val () = obsLoop 0

        val elpdWaic =
          let fun sumL (i, acc) = if i >= nObs then acc else sumL (i + 1, acc + RealArray.sub (elpdArr, i))
          in sumL (0, 0.0) end
        val se =
          if nObs <= 1 then 0.0
          else
            let val (_, sdObs) = arrayMeanAndSd (elpdArr, nObs)
            in Math.sqrt (Real.fromInt nObs) * sdObs end
      in
        {
          elpdWaic = elpdWaic,
          se = se,
          pWaic = !pWaicRef,
          waic = ~2.0 * elpdWaic,
          pointwiseElpd = T.fromRealVector ([nObs], RealArray.vector elpdArr)
        }
      end)

  fun looCompare (entries : (string * loo_result) list)
    : {name : string, elpdLoo : real, elpdDiff : real, dSe : real, weight : real} vector =
    translateBoundary (fn () =>
      let
        val () =
          if null entries then
            StatsError.fail (StatsError.EmptyData, "McmcDiag.looCompare: empty model list")
          else ()
        val nModels = List.length entries
        fun checkNames ([], _) = ()
          | checkNames ((nm, _) :: rest, seen) =
              if nm = "" then
                StatsError.fail (StatsError.InvalidInput, "McmcDiag.looCompare: model name cannot be empty")
              else if List.exists (fn s => s = nm) seen then
                StatsError.fail (StatsError.InvalidInput,
                  "McmcDiag.looCompare: duplicate model name \"" ^ nm ^ "\"")
              else checkNames (rest, nm :: seen)
        val () = checkNames (entries, [])

        val firstPw = #pointwiseElpd (#2 (hd entries))
        val nObs =
          case T.shape firstPw of
            [n] => n
          | _ => StatsError.fail (StatsError.ShapeMismatch,
                   "McmcDiag.looCompare: pointwiseElpd must be 1-D")
        val () =
          if nObs < 1 then StatsError.fail (StatsError.EmptyData, "McmcDiag.looCompare: empty pointwiseElpd")
          else ()

        val prepared =
          List.map (fn (nm, res : loo_result) =>
            let
              val () =
                case T.shape (#pointwiseElpd res) of
                  [n] =>
                    if n <> nObs then
                      StatsError.fail (StatsError.ShapeMismatch,
                        "McmcDiag.looCompare: observation count mismatch for \"" ^ nm ^ "\"")
                    else ()
                | _ => StatsError.fail (StatsError.ShapeMismatch,
                         "McmcDiag.looCompare: pointwiseElpd must be 1-D")
              val pw = T.toRealVector (#pointwiseElpd res)
              val () = checkFiniteVec ("McmcDiag.looCompare." ^ nm, pw)
              val () =
                if not (Real.isFinite (#elpdLoo res)) then
                  StatsError.fail (StatsError.NonFiniteInput,
                    "McmcDiag.looCompare: non-finite elpdLoo for \"" ^ nm ^ "\"")
                else ()
            in
              (nm, #elpdLoo res, pw)
            end
          ) entries

        (* Sort descending by elpdLoo. *)
        fun insertDesc (x as (_, e1, _), []) = [x]
          | insertDesc (x as (_, e1, _), (y as (_, e2, _)) :: rest) =
              if e1 >= e2 then x :: y :: rest
              else y :: insertDesc (x, rest)
        val sorted = List.foldl insertDesc [] prepared
        val sortedVec = Vector.fromList sorted
        val (_, bestElpd, bestPw) = Vector.sub (sortedVec, 0)

        (* Stacking weights (Yao et al. 2018) maximizing sum_i ln(sum_k w_k exp(elpd_{k,i})) via EM. *)
        val weights : real vector =
          if nModels = 1 then Vector.fromList [1.0]
          else
            let
              val lMat = RealArray.array (nObs * nModels, 0.0)
              fun fillObs i =
                if i >= nObs then ()
                else
                  let
                    fun maxK (k, m) =
                      if k >= nModels then m
                      else maxK (k + 1, Real.max (m, RealVector.sub (#3 (Vector.sub (sortedVec, k)), i)))
                    val mi = maxK (1, RealVector.sub (#3 (Vector.sub (sortedVec, 0)), i))
                    fun fillK k =
                      if k >= nModels then ()
                      else
                        let val v = RealVector.sub (#3 (Vector.sub (sortedVec, k)), i)
                        in
                          RealArray.update (lMat, i * nModels + k, Math.exp (v - mi));
                          fillK (k + 1)
                        end
                  in
                    fillK 0;
                    fillObs (i + 1)
                  end
              val () = fillObs 0
              val wArr = RealArray.array (nModels, 1.0 / Real.fromInt nModels)
              val wNext = RealArray.array (nModels, 0.0)
              val nObsReal = Real.fromInt nObs

              fun emStep iter =
                if iter >= 500 then ()
                else
                  let
                    fun zeroK k = if k >= nModels then () else (RealArray.update (wNext, k, 0.0); zeroK (k + 1))
                    val () = zeroK 0
                    fun accObs i =
                      if i >= nObs then ()
                      else
                        let
                          val rowOff = i * nModels
                          fun denomL (k, acc) =
                            if k >= nModels then acc
                            else denomL (k + 1, acc + RealArray.sub (wArr, k) * RealArray.sub (lMat, rowOff + k))
                          val den = denomL (0, 0.0)
                        in
                          if den > 1.0e~300 then
                            let
                              fun updK k =
                                if k >= nModels then ()
                                else
                                  let
                                    val contrib =
                                      (RealArray.sub (wArr, k) * RealArray.sub (lMat, rowOff + k)) / den
                                  in
                                    RealArray.update (wNext, k, RealArray.sub (wNext, k) + contrib);
                                    updK (k + 1)
                                  end
                            in
                              updK 0
                            end
                          else ();
                          accObs (i + 1)
                        end
                    val () = accObs 0
                    fun sumNextW (k, acc) =
                      if k >= nModels then acc
                      else sumNextW (k + 1, acc + RealArray.sub (wNext, k))
                    val wNextSum = sumNextW (0, 0.0)
                    fun normAndDiff (k, maxD) =
                      if k >= nModels then maxD
                      else
                        let
                          val wkNew =
                            if wNextSum > 1.0e~300 then RealArray.sub (wNext, k) / wNextSum
                            else 1.0 / Real.fromInt nModels
                          val wkOld = RealArray.sub (wArr, k)
                        in
                          RealArray.update (wArr, k, wkNew);
                          normAndDiff (k + 1, Real.max (maxD, Real.abs (wkNew - wkOld)))
                        end
                    val maxDiff = normAndDiff (0, 0.0)
                    val _ = nObsReal
                  in
                    if maxDiff <= 1.0e~12 then () else emStep (iter + 1)
                  end
              val () = emStep 0
            in
              Vector.tabulate (nModels, fn k => RealArray.sub (wArr, k))
            end

        fun computeDSe (pw : RealVector.vector) : real =
          if nObs <= 1 then 0.0
          else
            let
              val diffArr = RealArray.tabulate (nObs, fn i =>
                RealVector.sub (bestPw, i) - RealVector.sub (pw, i))
              val (_, sdDiff) = arrayMeanAndSd (diffArr, nObs)
            in
              Math.sqrt (Real.fromInt nObs) * sdDiff
            end
      in
        Vector.tabulate (nModels, fn k =>
          let
            val (nm, elpd, pw) = Vector.sub (sortedVec, k)
          in
            {
              name = nm,
              elpdLoo = elpd,
              elpdDiff = if k = 0 then 0.0 else elpd - bestElpd,
              dSe = if k = 0 then 0.0 else computeDSe pw,
              weight = Vector.sub (weights, k)
            }
          end)
      end)

  (* ---- Bridge Sampling (Meng-Wong 1996 / Gronau et al. 2017) & Bayes Factor ---- *)

  fun randnPair (rng : Random.gen) : real * real * Random.gen =
    let
      val (u1Raw, rng1) = Random.real rng
      val (u2, rng2) = Random.real rng1
      val u1 = if u1Raw < 1.0e~300 then 1.0e~300 else u1Raw
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val theta = twoPi * u2
    in
      (r * Math.cos theta, r * Math.sin theta, rng2)
    end

  fun randnVec (d : int, rng : Random.gen) : RealVector.vector * Random.gen =
    let
      val arr = RealArray.array (d, 0.0)
      fun loop (i, r) =
        if i >= d then r
        else if i + 1 < d then
          let val (z1, z2, r') = randnPair r
          in RealArray.update (arr, i, z1); RealArray.update (arr, i + 1, z2); loop (i + 2, r') end
        else
          let val (z1, _, r') = randnPair r
          in RealArray.update (arr, i, z1); r' end
      val rng' = loop (0, rng)
    in
      (RealArray.vector arr, rng')
    end

  fun tryCholeskyWithJitter (d : int, symVec : RealVector.vector) : RealVector.vector =
    let
      fun attempt (jitter, tries) =
        if tries > 8 then
          StatsError.fail (StatsError.SingularMatrix,
            "McmcDiag.bridgeSampling: proposal covariance is not positive definite")
        else
          let
            val matVec =
              if Real.== (jitter, 0.0) then symVec
              else
                RealVector.tabulate (d * d, fn idx =>
                  if idx div d = idx mod d then RealVector.sub (symVec, idx) + jitter
                  else RealVector.sub (symVec, idx))
            val chol = L.cholesky {uplo = L.Lower} (T.fromRealVector ([d, d], matVec))
            val cholV = T.toRealVector chol
          in
            if allFiniteVec cholV then cholV
            else attempt (if Real.== (jitter, 0.0) then 1.0e~8 else jitter * 100.0, tries + 1)
          end
          handle _ => attempt (if Real.== (jitter, 0.0) then 1.0e~8 else jitter * 100.0, tries + 1)
    in
      attempt (0.0, 0)
    end

  fun bridgeSampling {seed : Word64.word} (model : BayesModel.t, idata : Mcmc.inference_data)
    : {logMarginalLik : real, relError : real} =
    translateBoundary (fn () =>
      let
        val nChains = #nChains idata
        val nDraws = #nDraws idata
        val sTotal = nChains * nDraws
        val () =
          if nChains < 1 orelse nDraws < 1 then
            StatsError.fail (StatsError.EmptyData, "McmcDiag.bridgeSampling: empty inference_data")
          else if sTotal < 4 then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.bridgeSampling: need at least 4 total draws")
          else ()

        val specs = BayesModel.paramSpecs model
        val d = BayesModel.unconstrainedDim model
        val () =
          if d < 1 then
            StatsError.fail (StatsError.InvalidInput, "McmcDiag.bridgeSampling: unconstrained dim < 1")
          else ()

        fun lookupPost (nm : string) : RealVector.vector * int list =
          case List.find (fn (k, _) => k = nm) (#posterior idata) of
            NONE => StatsError.fail (StatsError.InvalidInput,
                      "McmcDiag.bridgeSampling: missing parameter \"" ^ nm ^ "\" in posterior")
          | SOME (_, t) =>
              let
                val shp = T.shape t
                val elemShp =
                  case shp of
                    c :: dr :: rest =>
                      if c = nChains andalso dr = nDraws then rest
                      else StatsError.fail (StatsError.ShapeMismatch,
                             "McmcDiag.bridgeSampling: leading shape mismatch for \"" ^ nm ^ "\"")
                  | _ => StatsError.fail (StatsError.ShapeMismatch,
                           "McmcDiag.bridgeSampling: parameter \"" ^ nm ^ "\" has rank < 2")
                val v = T.toRealVector t
                val () = checkFiniteVec ("McmcDiag.bridgeSampling." ^ nm, v)
              in
                (v, elemShp)
              end

        val postLookup = List.map (fn {name, bijector} =>
          let
            val (flatV, elemShp) = lookupPost name
            val cShp = Bijector.constrainedShape bijector
            val () =
              if elemShp <> cShp then
                StatsError.fail (StatsError.ShapeMismatch,
                  "McmcDiag.bridgeSampling: constrained shape mismatch for \"" ^ name ^ "\"")
              else ()
            val cnt = List.foldl op * 1 cShp
          in
            (name, cShp, cnt, flatV)
          end
        ) specs

        fun extractUnconstrained (c : int, drawIdx : int) : RealVector.vector =
          let
            val flatDraw = c * nDraws + drawIdx
            val named =
              List.map (fn (nm, cShp, cnt, flatV) =>
                let
                  val off = flatDraw * cnt
                  val sliceV = RealVector.tabulate (cnt, fn k => RealVector.sub (flatV, off + k))
                in
                  (nm, T.fromRealVector (cShp, sliceV))
                end
              ) postLookup
            val uT = BayesModel.unconstrain model named
          in
            T.toRealVector uT
          end

        (* Split each chain 50/50: first half fits proposal N(mu, Sigma), second half evaluates bridge. *)
        val halfDraws = nDraws div 2
        val fitVecs = ref ([] : RealVector.vector list)
        val evalVecs = ref ([] : RealVector.vector list)
        val () =
          let
            fun chainLoop c =
              if c >= nChains then ()
              else
                let
                  fun drawLoop i =
                    if i >= nDraws then ()
                    else
                      let val u = extractUnconstrained (c, i)
                      in
                        if i < halfDraws then fitVecs := u :: !fitVecs
                        else evalVecs := u :: !evalVecs;
                        drawLoop (i + 1)
                      end
                in
                  drawLoop 0;
                  chainLoop (c + 1)
                end
          in
            chainLoop 0
          end
        val fitSamples = Vector.fromList (List.rev (!fitVecs))
        val evalSamples = Vector.fromList (List.rev (!evalVecs))
        val s1 = Vector.length fitSamples
        val s2 = Vector.length evalSamples
        val () =
          if s1 < 2 orelse s2 < 2 then
            StatsError.fail (StatsError.InsufficientData,
              "McmcDiag.bridgeSampling: need at least 2 draws in each 50/50 split")
          else ()

        (* Fit Gaussian proposal mean and covariance on fitSamples. *)
        val s1Real = Real.fromInt s1
        val muArr = RealArray.array (d, 0.0)
        val () =
          let
            fun accS i =
              if i >= s1 then ()
              else
                let
                  val u = Vector.sub (fitSamples, i)
                  fun accJ j =
                    if j >= d then ()
                    else (RealArray.update (muArr, j, RealArray.sub (muArr, j) + RealVector.sub (u, j));
                          accJ (j + 1))
                in accJ 0; accS (i + 1) end
            val () = accS 0
            fun divJ j =
              if j >= d then ()
              else (RealArray.update (muArr, j, RealArray.sub (muArr, j) / s1Real); divJ (j + 1))
          in
            divJ 0
          end
        val muVec = RealArray.vector muArr

        val covArr = RealArray.array (d * d, 0.0)
        val () =
          let
            fun accS i =
              if i >= s1 then ()
              else
                let
                  val u = Vector.sub (fitSamples, i)
                  fun rowR r =
                    if r >= d then ()
                    else
                      let
                        val dr = RealVector.sub (u, r) - RealVector.sub (muVec, r)
                        fun colC c =
                          if c > r then ()
                          else
                            let
                              val dc = RealVector.sub (u, c) - RealVector.sub (muVec, c)
                              val idx = r * d + c
                            in
                              RealArray.update (covArr, idx, RealArray.sub (covArr, idx) + dr * dc);
                              colC (c + 1)
                            end
                      in colC 0; rowR (r + 1) end
                in rowR 0; accS (i + 1) end
            val () = accS 0
            val denom = s1Real - 1.0
            fun normR r =
              if r >= d then ()
              else
                let
                  fun normC c =
                    if c > r then ()
                    else
                      let
                        val v = RealArray.sub (covArr, r * d + c) / denom
                        val v' = if r = c then Real.max (1.0e~8, v) else v
                      in
                        RealArray.update (covArr, r * d + c, v');
                        RealArray.update (covArr, c * d + r, v');
                        normC (c + 1)
                      end
                in normC 0; normR (r + 1) end
          in
            normR 0
          end
        val cholL = tryCholeskyWithJitter (d, RealArray.vector covArr)

        val logDetSqrt =
          let
            fun lp (i, acc) =
              if i >= d then acc
              else lp (i + 1, acc + Math.ln (RealVector.sub (cholL, i * d + i)))
          in
            lp (0, 0.0)
          end
        val logPropConst = ~(Real.fromInt d) * halfLn2Pi - logDetSqrt

        fun logProposal (u : RealVector.vector) : real =
          let
            val y = RealArray.array (d, 0.0)
            fun fwd i =
              if i >= d then ()
              else
                let
                  val rowOff = i * d
                  fun sumPrev (j, acc) =
                    if j >= i then acc
                    else sumPrev (j + 1, acc + RealVector.sub (cholL, rowOff + j) * RealArray.sub (y, j))
                  val diff = RealVector.sub (u, i) - RealVector.sub (muVec, i)
                in
                  RealArray.update (y, i, (diff - sumPrev (0, 0.0)) / RealVector.sub (cholL, rowOff + i));
                  fwd (i + 1)
                end
            val () = fwd 0
            fun sqSum (i, acc) =
              if i >= d then acc
              else
                let val yi = RealArray.sub (y, i)
                in sqSum (i + 1, acc + yi * yi) end
          in
            logPropConst - 0.5 * sqSum (0, 0.0)
          end

        fun safeEvalLogTarget (u : RealVector.vector) : real =
          let
            val (lp, _) = BayesModel.evalUnconstrained model (T.fromRealVector ([d], u))
          in
            if Real.isFinite lp then lp else Real.negInf
          end
          handle StatsError.Error _ => Real.negInf

        (* Compute l1 = log p*(u) - log g(u) on S2 held-out posterior draws. *)
        val l1Arr = RealArray.array (s2, 0.0)
        val () =
          let
            fun lp i =
              if i >= s2 then ()
              else
                let
                  val u = Vector.sub (evalSamples, i)
                  val lDiff = safeEvalLogTarget u - logProposal u
                in
                  RealArray.update (l1Arr, i, lDiff);
                  lp (i + 1)
                end
          in
            lp 0
          end

        (* Sample N2 = S2 proposal draws and compute l2 = log p*(z) - log g(z). *)
        val n2 = s2
        val l2Arr = RealArray.array (n2, 0.0)
        val finiteL2CountRef = ref 0
        val () =
          let
            val rng0 = Random.fromSeed seed
            fun sampleLoop (j, r) =
              if j >= n2 then ()
              else
                let
                  val (eps, r') = randnVec (d, r)
                  val z = RealVector.tabulate (d, fn row =>
                    let
                      val rowOff = row * d
                      fun dotL (col, acc) =
                        if col > row then acc
                        else dotL (col + 1, acc + RealVector.sub (cholL, rowOff + col) * RealVector.sub (eps, col))
                    in
                      RealVector.sub (muVec, row) + dotL (0, 0.0)
                    end)
                  val lDiff = safeEvalLogTarget z - logProposal z
                  val () = if Real.isFinite lDiff then finiteL2CountRef := !finiteL2CountRef + 1 else ()
                in
                  RealArray.update (l2Arr, j, lDiff);
                  sampleLoop (j + 1, r')
                end
          in
            sampleLoop (0, rng0)
          end
        val () =
          if !finiteL2CountRef = 0 then
            StatsError.fail (StatsError.ConvergenceFailure,
              "McmcDiag.bridgeSampling: proposal samples have zero finite overlap with target")
          else ()

        (* Initialize log r at median of finite l1 values. *)
        val l1Sorted = RealArray.tabulate (s2, fn i => RealArray.sub (l1Arr, i))
        val () = sortRealArrayInPlace (l1Sorted, s2)
        val initLogR =
          let val m = sortedQuantileR7 (l1Sorted, s2, 0.5)
          in if Real.isFinite m then m else 0.0 end

        val s2Real = Real.fromInt s2
        val n2Real = Real.fromInt n2
        val logS1 = Math.ln (s2Real / (s2Real + n2Real))
        val logS2 = Math.ln (n2Real / (s2Real + n2Real))
        val lnS2 = Math.ln s2Real
        val lnN2 = Math.ln n2Real

        fun logSumExp2 (a : real, b : real) : real =
          if Real.== (a, Real.negInf) then b
          else if Real.== (b, Real.negInf) then a
          else
            let val m = Real.max (a, b)
            in m + Math.ln (Math.exp (a - m) + Math.exp (b - m)) end

        val numTerms = RealArray.array (n2, 0.0)
        val denTerms = RealArray.array (s2, 0.0)

        fun iterate (iter : int, logR : real) : real =
          if iter >= 1000 then logR
          else
            let
              val rShift = logR + logS2
              fun fillNum j =
                if j >= n2 then ()
                else
                  let
                    val l2j = RealArray.sub (l2Arr, j)
                    val term =
                      if not (Real.isFinite l2j) then Real.negInf
                      else l2j - logSumExp2 (l2j + logS1, rShift)
                  in
                    RealArray.update (numTerms, j, term);
                    fillNum (j + 1)
                  end
              fun fillDen i =
                if i >= s2 then ()
                else
                  let
                    val l1i = RealArray.sub (l1Arr, i)
                    val term =
                      if not (Real.isFinite l1i) then ~rShift
                      else ~(logSumExp2 (l1i + logS1, rShift))
                  in
                    RealArray.update (denTerms, i, term);
                    fillDen (i + 1)
                  end
              val () = fillNum 0
              val () = fillDen 0
              val logNum = logSumExpArray (numTerms, n2) - lnN2
              val logDen = logSumExpArray (denTerms, s2) - lnS2
              val logRNext = logNum - logDen
            in
              if not (Real.isFinite logRNext) then logR
              else if Real.abs (logRNext - logR) <= 1.0e~11 then logRNext
              else iterate (iter + 1, logRNext)
            end
        val logMl = iterate (0, initLogR)
        val () =
          if not (Real.isFinite logMl) then
            StatsError.fail (StatsError.ConvergenceFailure,
              "McmcDiag.bridgeSampling: bridge iteration produced non-finite log marginal likelihood")
          else ()

        (* Relative error estimate (Gronau et al. 2017 / Fruhwirth-Schnatter 2004). *)
        val s1W = s2Real / (s2Real + n2Real)
        val s2W = n2Real / (s2Real + n2Real)
        val f1 = RealArray.tabulate (s2, fn i =>
          let val l1i = RealArray.sub (l1Arr, i)
          in
            if not (Real.isFinite l1i) then 1.0 / s2W
            else
              let val ratio = Math.exp (Real.min (500.0, l1i - logMl))
              in 1.0 / (s1W * ratio + s2W) end
          end)
        val f2 = RealArray.tabulate (n2, fn j =>
          let val l2j = RealArray.sub (l2Arr, j)
          in
            if not (Real.isFinite l2j) then 0.0
            else
              let val ratio = Math.exp (Real.min (500.0, l2j - logMl))
              in ratio / (s1W * ratio + s2W) end
          end)
        val (m1, sd1) = arrayMeanAndSd (f1, s2)
        val (m2, sd2) = arrayMeanAndSd (f2, n2)
        val term1 = if m1 > 1.0e~300 then (sd1 * sd1) / (s2Real * m1 * m1) else 0.0
        val term2 = if m2 > 1.0e~300 then (sd2 * sd2) / (n2Real * m2 * m2) else 0.0
        val relError = Math.sqrt (Real.max (0.0, term1 + term2))
      in
        {logMarginalLik = logMl, relError = relError}
      end)

  fun bayesFactor {logMl1 : real, logMl2 : real} : real =
    translateBoundary (fn () =>
      if not (Real.isFinite logMl1) orelse not (Real.isFinite logMl2) then
        StatsError.fail (StatsError.NonFiniteInput,
          "McmcDiag.bayesFactor: log marginal likelihoods must be finite")
      else
        Math.exp (logMl1 - logMl2))

  (* ---- Simulation-Based Calibration (Talts et al. 2018) ---- *)

  fun sbc {nSims : int, nRanks : int, seed : Word64.word}
          {priorSample : Random.gen -> T.f64 * Random.gen,
           simData : T.f64 * Random.gen -> 'data * Random.gen,
           fitPosterior : 'data * Random.gen -> T.f64}
    : {ranks : T.i64, chi2Stat : real, pValue : real} =
    translateBoundary (fn () =>
      let
        val () =
          if nSims < 1 then
            StatsError.fail (StatsError.InvalidConfig, "McmcDiag.sbc: nSims must be >= 1")
          else if nSims > #maxIter lim then
            StatsError.fail (StatsError.LimitExceeded, "McmcDiag.sbc: nSims exceeds maxIter limit")
          else if nRanks < 2 then
            StatsError.fail (StatsError.InvalidConfig, "McmcDiag.sbc: nRanks must be >= 2")
          else if nRanks > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "McmcDiag.sbc: nRanks exceeds maxDraws limit")
          else ()

        val baseRng = Random.fromSeed seed
        val paramDimRef : int option ref = ref NONE
        val rankListsRef : int list ref = ref []
        val expectedBins = RealArray.array (nRanks, 0.0)

        fun accumExpectedForDraws (nPostDraws : int) : unit =
          let
            val lp1 = nPostDraws + 1
            val invLp1 = 1.0 / Real.fromInt lp1
            fun loop b =
              if b >= nRanks then ()
              else
                let
                  val rMin = Int.min (lp1, (b * lp1 + nRanks - 1) div nRanks)
                  val rMax =
                    if b + 1 >= nRanks then lp1
                    else Int.min (lp1, ((b + 1) * lp1 + nRanks - 1) div nRanks)
                  val cnt = Int.max (0, rMax - rMin)
                in
                  RealArray.update (expectedBins, b, RealArray.sub (expectedBins, b) + Real.fromInt cnt * invLp1);
                  loop (b + 1)
                end
          in
            loop 0
          end

        fun simLoop (simIdx : int, rng : Random.gen) : unit =
          if simIdx >= nSims then ()
          else
            let
              val (rngRest, rngSim) = Random.split rng
              val rngTie0 = Random.fromSeed (Word64.+ (seed, Word64.fromInt (simIdx + 1)))
              val (thetaT, r1) = priorSample rngSim
              val thetaV = T.toRealVector thetaT
              val () = checkFiniteVec ("McmcDiag.sbc.priorSample", thetaV)
              val d = RealVector.length thetaV
              val () =
                if d < 1 then
                  StatsError.fail (StatsError.EmptyData, "McmcDiag.sbc: priorSample is empty")
                else
                  case !paramDimRef of
                    NONE => paramDimRef := SOME d
                  | SOME dExp =>
                      if d <> dExp then
                        StatsError.fail (StatsError.ShapeMismatch,
                          "McmcDiag.sbc: priorSample dimension changed across simulations")
                      else ()
              val (data, r2) = simData (thetaT, r1)
              val postT = fitPosterior (data, r2)
              val postV = T.toRealVector postT
              val () = checkFiniteVec ("McmcDiag.sbc.fitPosterior", postV)
              val totalPost = RealVector.length postV
              val () =
                if totalPost < d orelse totalPost mod d <> 0 then
                  StatsError.fail (StatsError.ShapeMismatch,
                    "McmcDiag.sbc: fitPosterior size is not a positive multiple of prior dimension")
                else ()
              val nPostDraws = totalPost div d
              val () = accumExpectedForDraws nPostDraws
              val () =
                let
                  fun coordLoop (coord, rTie) =
                    if coord >= d then ()
                    else
                      let
                        val th = RealVector.sub (thetaV, coord)
                        fun countLessEq (j, cntLess, cntEq) =
                          if j >= nPostDraws then (cntLess, cntEq)
                          else
                            let val pj = RealVector.sub (postV, j * d + coord)
                            in
                              if pj < th then countLessEq (j + 1, cntLess + 1, cntEq)
                              else if Real.== (pj, th) then countLessEq (j + 1, cntLess, cntEq + 1)
                              else countLessEq (j + 1, cntLess, cntEq)
                            end
                        val (nLess, nEq) = countLessEq (0, 0, 0)
                        val (rawRank, rTie') =
                          if nEq = 0 then (nLess, rTie)
                          else
                            let val (kTie, rt') = Random.int (0, nEq) rTie
                            in (nLess + kTie, rt') end
                        val binned = (rawRank * nRanks) div (nPostDraws + 1)
                        val rankClamped = Int.max (0, Int.min (nRanks - 1, binned))
                      in
                        rankListsRef := rankClamped :: !rankListsRef;
                        coordLoop (coord + 1, rTie')
                      end
                in
                  coordLoop (0, rngTie0)
                end
            in
              simLoop (simIdx + 1, rngRest)
            end
        val () = simLoop (0, baseRng)

        val d = Option.valOf (!paramDimRef)
        val ranksChrono = Vector.fromList (List.rev (!rankListsRef))
        val ranksShape = if d = 1 then [nSims] else [nSims, d]
        val ranksTensor = T.fromVector D.i64
          (ranksShape, Vector.map Int64.fromInt ranksChrono)

        val activeBins =
          let
            fun cntActive (b, acc) =
              if b >= nRanks then acc
              else if RealArray.sub (expectedBins, b) > 0.0 then cntActive (b + 1, acc + 1)
              else cntActive (b + 1, acc)
          in
            cntActive (0, 0)
          end
        val bins = Array.array (nRanks, 0)
        fun sumChi2Coord coord =
          let
            fun z i = if i >= nRanks then () else (Array.update (bins, i, 0); z (i + 1))
            val () = z 0
            fun cnt i =
              if i >= nSims then ()
              else
                let val b = Vector.sub (ranksChrono, i * d + coord)
                in Array.update (bins, b, Array.sub (bins, b) + 1); cnt (i + 1) end
            val () = cnt 0
            fun chi (b, acc) =
              if b >= nRanks then acc
              else
                let val expB = RealArray.sub (expectedBins, b)
                in
                  if expB <= 0.0 then chi (b + 1, acc)
                  else
                    let val diff = Real.fromInt (Array.sub (bins, b)) - expB
                    in chi (b + 1, acc + (diff * diff) / expB) end
                end
          in
            chi (0, 0.0)
          end
        fun totalChi (coord, acc) =
          if coord >= d then acc
          else totalChi (coord + 1, acc + sumChi2Coord coord)
        val chi2Stat = totalChi (0, 0.0)
        val df = Real.fromInt (d * Int.max (1, activeBins - 1))
        val pValue = Dist.sf (Dist.ChiSquare {df = df}) chi2Stat
      in
        {
          ranks = ranksTensor,
          chi2Stat = chi2Stat,
          pValue = pValue
        }
      end)
end
