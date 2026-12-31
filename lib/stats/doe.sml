(* Design of Experiments (`DoE`, `G04`): orthogonal Latin squares, split-plot
   strata ANOVA, BIBD, `2^(k-p)` fractional factorials, CCD/Box-Behnken,
   Fedorov D-optimal design, and Newman-Keuls/Duncan/Scheffe/contrast inference
   (docs/plans/math/nag/stats-g.md, P8.M3).

   Implements: DOE *)
structure Doe :> DOE =
struct
  type anova_row = {
    source : string,
    df : int,
    sumSq : real,
    meanSq : real,
    fStat : real option,
    pValue : real option
  }

  type latin_anova_result = {
    rows : anova_row vector,
    treatmentMeans : RealVector.vector,
    grandMean : real,
    residualMs : real,
    residualDf : int
  }

  type split_plot_result = {
    wholePlotStratum : anova_row vector,
    subPlotStratum : anova_row vector,
    wholePlotErrorMs : real,
    wholePlotErrorDf : int,
    subPlotErrorMs : real,
    subPlotErrorDf : int
  }

  type bibd_design = {
    v : int,
    b : int,
    r : int,
    k : int,
    lambda : int,
    efficiency : real,
    blocks : int vector vector,
    incidence : Tensor.i64
  }

  type bibd_anova_result = {
    rows : anova_row vector,
    adjustedMeans : RealVector.vector,
    efficiency : real,
    residualMs : real,
    residualDf : int
  }

  type frac_factorial_result = {
    design : Tensor.f64,
    k : int,
    p : int,
    nRuns : int,
    resolution : int,
    definingRelation : string vector,
    aliases : (string * string list) vector
  }

  type d_optimal_result = {
    selectedIndices : int vector,
    design : Tensor.f64,
    logDet : real,
    dEfficiency : real,
    iterations : int
  }

  type range_pair = {
    group1 : int,
    group2 : int,
    diff : real,
    se : real,
    statistic : real,
    criticalValue : real,
    pValue : real option,
    ci : (real * real) option,
    significant : bool
  }

  val translateBoundary = StatsInternal.translateBoundary

  fun clampProb p = if Real.isNan p then 0.0 else if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p

  fun fPVal (fStat : real, df1 : int, df2 : int) : real =
    if df1 <= 0 orelse df2 <= 0 orelse not (Real.isFinite fStat) then 1.0
    else if fStat <= 0.0 then 1.0
    else clampProb (Dist.sf (Dist.FisherF {df1 = Real.fromInt df1, df2 = Real.fromInt df2}) fStat)

  fun shufflePerm (n : int, g : Random.gen) : int vector * Random.gen =
    let
      val arr = Array.tabulate (n, fn i => i)
      fun lp (i, curG) =
        if i <= 0 then curG
        else
          let
            val (j, g') = Random.int (0, i) curG
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, g')
          end
      val gFin = lp (n - 1, g)
    in (Array.vector arr, gFin) end

  (* ---- 1. Latin Squares & MOLS ---- *)

  fun latinSquare {n : int, seed : Word64.word} : Tensor.i64 =
    if n < 1 orelse n > 256 then
      StatsError.fail (StatsError.InvalidConfig, "Doe.latinSquare: n must lie in [1, 256]")
    else
      let
        val g0 = Random.fromSeed seed
        val (rPerm, g1) = shufflePerm (n, g0)
        val (cPerm, g2) = shufflePerm (n, g1)
        val (sPerm, _) = shufflePerm (n, g2)
        val elems = List.tabulate (n * n, fn idx =>
          let
            val i = idx div n
            val j = idx mod n
            val sym = (Vector.sub (rPerm, i) + Vector.sub (cPerm, j)) mod n
          in Int64.fromInt (Vector.sub (sPerm, sym)) end)
      in
        Tensor.fromList TensorDtype.i64 ([n, n], elems)
      end

  fun isPrime (n : int) : bool =
    if n < 2 then false
    else
      let
        fun lp d =
          if d * d > n then true
          else if n mod d = 0 then false
          else lp (d + 1)
      in lp 2 end

  (* Small finite-field GF(p^k) addition and multiplication tables for MOLS. *)
  fun gfTables (n : int) : (int * int -> int) * (int * int -> int) =
    if isPrime n then
      (fn (a, b) => (a + b) mod n, fn (a, b) => (a * b) mod n)
    else
      (* Prime power poly representation over GF(p)[x]/(f(x)) *)
      let
        val (p, deg, irred) =
          case n of
            4  => (2, 2, [1, 1, 1])     (* x^2 + x + 1 *)
          | 8  => (2, 3, [1, 1, 0, 1])  (* x^3 + x + 1 *)
          | 9  => (3, 2, [2, 1, 1])     (* x^2 + x + 2 *)
          | 16 => (2, 4, [1, 1, 0, 0, 1]) (* x^4 + x + 1 *)
          | 25 => (5, 2, [2, 0, 1])     (* x^2 + 2 *)
          | 27 => (3, 3, [2, 2, 0, 1])  (* x^3 + 2x + 2 *)
          | _ => StatsError.fail (StatsError.InvalidConfig,
                   "Doe.mutuallyOrthogonalLatinSquares: unsupported order " ^ Int.toString n)
        val irredV = Vector.fromList irred
        fun decode x =
          let
            fun lp (k, rem, acc) =
              if k >= deg then Vector.fromList (List.rev acc)
              else lp (k + 1, rem div p, (rem mod p) :: acc)
          in lp (0, x, []) end
        fun encode (v : int array) =
          let
            fun lp (k, acc, pow) =
              if k >= deg then acc
              else lp (k + 1, acc + (Array.sub (v, k) mod p) * pow, pow * p)
          in lp (0, 0, 1) end
        fun add (a, b) =
          let
            val va = decode a
            val vb = decode b
            val out = Array.tabulate (deg, fn k => (Vector.sub (va, k) + Vector.sub (vb, k)) mod p)
          in encode out end
        fun mul (a, b) =
          let
            val va = decode a
            val vb = decode b
            val prod = Array.array (2 * deg, 0)
            val () =
              let
                fun iLp i =
                  if i >= deg then ()
                  else
                    let fun jLp j =
                      if j >= deg then ()
                      else (Array.update (prod, i + j, (Array.sub (prod, i + j) + Vector.sub (va, i) * Vector.sub (vb, j)) mod p); jLp (j + 1))
                    in jLp 0; iLp (i + 1) end
              in iLp 0 end
            (* Reduce modulo monic irred of degree deg *)
            fun red k =
              if k < deg then ()
              else
                let val c = Array.sub (prod, k) mod p
                in
                  if c <> 0 then
                    let
                      fun subLp j =
                        if j > deg then ()
                        else
                          let
                            val cur = Array.sub (prod, k - deg + j)
                            val subV = (c * Vector.sub (irredV, j)) mod p
                          in
                            Array.update (prod, k - deg + j, (cur - subV + p) mod p);
                            subLp (j + 1)
                          end
                    in subLp 0 end
                  else ();
                  red (k - 1)
                end
            val () = red (2 * deg - 1)
          in encode prod end
      in (add, mul) end

  fun mutuallyOrthogonalLatinSquares {n : int} : Tensor.i64 vector =
    if n < 3 orelse n > 128 then
      StatsError.fail (StatsError.InvalidConfig, "Doe.mutuallyOrthogonalLatinSquares: n must lie in [3, 128]")
    else
      let
        val (gfAdd, gfMul) = gfTables n
      in
        Vector.tabulate (n - 1, fn mIdx =>
          let
            val m = mIdx + 1
            val elems = List.tabulate (n * n, fn idx =>
              let val i = idx div n val j = idx mod n
              in Int64.fromInt (gfAdd (gfMul (m, i), j)) end)
          in Tensor.fromList TensorDtype.i64 ([n, n], elems) end)
      end

  fun mapLevels (v : int vector) : int * int vector =
    let
      val n = Vector.length v
      val sorted = Array.tabulate (n, fn i => Vector.sub (v, i))
      val () = ArraySort.sortInPlace Int.compare sorted
      fun uniq (i, prev, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val x = Array.sub (sorted, i)
          in
            case prev of
              SOME p => if x = p then uniq (i + 1, prev, acc) else uniq (i + 1, SOME x, x :: acc)
            | NONE => uniq (i + 1, SOME x, x :: acc)
          end
      val lvls = uniq (0, NONE, [])
      val k = Vector.length lvls
      fun find x =
        let
          fun bs (lo, hi) =
            let val mid = (lo + hi) div 2
            in
              case Int.compare (x, Vector.sub (lvls, mid)) of
                EQUAL => mid
              | LESS => bs (lo, mid - 1)
              | GREATER => bs (mid + 1, hi)
            end
        in bs (0, k - 1) end
    in
      (k, Vector.tabulate (n, fn i => find (Vector.sub (v, i))))
    end

  fun anovaLatinSquare {y : real vector, row : int vector, col : int vector, treatment : int vector}
      : latin_anova_result =
    translateBoundary (fn () =>
      let
        val nObs = Vector.length y
        val () =
          if nObs < 9 then
            StatsError.fail (StatsError.InsufficientData, "Doe.anovaLatinSquare: requires at least a 3x3 Latin square")
          else if Vector.length row <> nObs orelse Vector.length col <> nObs orelse Vector.length treatment <> nObs then
            StatsError.fail (StatsError.ShapeMismatch, "Doe.anovaLatinSquare: input lengths mismatch")
          else if Vector.all Real.isFinite y then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Doe.anovaLatinSquare: non-finite y")
        val (kR, rIdx) = mapLevels row
        val (kC, cIdx) = mapLevels col
        val (kT, tIdx) = mapLevels treatment
        val () =
          if kR <> kC orelse kR <> kT orelse kR * kR <> nObs orelse kR < 3 then
            StatsError.fail (StatsError.InvalidInput,
              "Doe.anovaLatinSquare: requires balanced p x p Latin square with p >= 3")
          else ()
        val p = kR
        val rSum = RealArray.array (p, 0.0)
        val cSum = RealArray.array (p, 0.0)
        val tSum = RealArray.array (p, 0.0)
        val rCnt = Array.array (p, 0)
        val cCnt = Array.array (p, 0)
        val tCnt = Array.array (p, 0)
        val tot =
          let
            fun lp (i, acc) =
              if i >= nObs then acc
              else
                let
                  val yi = Vector.sub (y, i)
                  val ri = Vector.sub (rIdx, i)
                  val ci = Vector.sub (cIdx, i)
                  val ti = Vector.sub (tIdx, i)
                in
                  RealArray.update (rSum, ri, RealArray.sub (rSum, ri) + yi);
                  RealArray.update (cSum, ci, RealArray.sub (cSum, ci) + yi);
                  RealArray.update (tSum, ti, RealArray.sub (tSum, ti) + yi);
                  Array.update (rCnt, ri, Array.sub (rCnt, ri) + 1);
                  Array.update (cCnt, ci, Array.sub (cCnt, ci) + 1);
                  Array.update (tCnt, ti, Array.sub (tCnt, ti) + 1);
                  lp (i + 1, acc + yi)
                end
          in lp (0, 0.0) end
        val () =
          let
            fun chk i =
              if i >= p then ()
              else if Array.sub (rCnt, i) <> p orelse Array.sub (cCnt, i) <> p orelse Array.sub (tCnt, i) <> p then
                StatsError.fail (StatsError.InvalidInput, "Doe.anovaLatinSquare: unbalanced Latin square counts")
              else chk (i + 1)
          in chk 0 end
        val grandMean = tot / Real.fromInt nObs
        val cf = tot * tot / Real.fromInt nObs
        val ssTot = Vector.foldl (fn (v, s) => s + (v - grandMean) * (v - grandMean)) 0.0 y
        fun ssOf (arr : RealArray.array) : real =
          let fun lp (i, s) = if i >= p then Real.max (0.0, s / Real.fromInt p - cf) else let val v = RealArray.sub (arr, i) in lp (i + 1, s + v * v) end
          in lp (0, 0.0) end
        val ssR = ssOf rSum
        val ssC = ssOf cSum
        val ssT = ssOf tSum
        val ssE = Real.max (0.0, ssTot - ssR - ssC - ssT)
        val dfF = p - 1
        val dfE = (p - 1) * (p - 2)
        val msR = ssR / Real.fromInt dfF
        val msC = ssC / Real.fromInt dfF
        val msT = ssT / Real.fromInt dfF
        val msE = ssE / Real.fromInt dfE
        fun mkRow (src, df, ss, ms) : anova_row =
          let
            val fOpt = if msE <= 1.0e~30 then NONE else SOME (ms / msE)
            val pOpt = Option.map (fn fv => fPVal (fv, df, dfE)) fOpt
          in {source = src, df = df, sumSq = ss, meanSq = ms, fStat = fOpt, pValue = pOpt} end
        val resRow : anova_row = {source = "Residuals", df = dfE, sumSq = ssE, meanSq = msE, fStat = NONE, pValue = NONE}
      in
        {
          rows = Vector.fromList [
            mkRow ("Row", dfF, ssR, msR),
            mkRow ("Column", dfF, ssC, msC),
            mkRow ("Treatment", dfF, ssT, msT),
            resRow
          ],
          treatmentMeans = RealVector.tabulate (p, fn i => RealArray.sub (tSum, i) / Real.fromInt p),
          grandMean = grandMean,
          residualMs = msE,
          residualDf = dfE
        }
      end)

  (* ---- 2. Split-Plot Two-Stratum ANOVA (`G04BC`) ---- *)

  fun anovaSplitPlot {y : real vector, block : int vector, wholePlot : int vector, subPlot : int vector}
      : split_plot_result =
    translateBoundary (fn () =>
      let
        val nObs = Vector.length y
        val () =
          if Vector.length block <> nObs orelse Vector.length wholePlot <> nObs orelse Vector.length subPlot <> nObs then
            StatsError.fail (StatsError.ShapeMismatch, "Doe.anovaSplitPlot: vector lengths mismatch")
          else if nObs < 8 then
            StatsError.fail (StatsError.InsufficientData, "Doe.anovaSplitPlot: insufficient observations")
          else if Vector.all Real.isFinite y then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Doe.anovaSplitPlot: non-finite y")
        val (rB, bIdx) = mapLevels block
        val (aW, wIdx) = mapLevels wholePlot
        val (bS, sIdx) = mapLevels subPlot
        val () =
          if rB < 2 orelse aW < 2 orelse bS < 2 then
            StatsError.fail (StatsError.InsufficientData,
              "Doe.anovaSplitPlot: requires >= 2 blocks, >= 2 whole-plot levels, and >= 2 subplot levels")
          else if rB * aW * bS <> nObs then
            StatsError.fail (StatsError.InvalidInput,
              "Doe.anovaSplitPlot: requires balanced complete r * a * b split-plot layout")
          else ()
        val sumB = RealArray.array (rB, 0.0)
        val sumW = RealArray.array (aW, 0.0)
        val sumS = RealArray.array (bS, 0.0)
        val sumBW = RealArray.array (rB * aW, 0.0)
        val sumWS = RealArray.array (aW * bS, 0.0)
        val cellSeen = Array.array (rB * aW * bS, 0)
        val tot =
          let
            fun lp (i, acc) =
              if i >= nObs then acc
              else
                let
                  val yi = Vector.sub (y, i)
                  val bi = Vector.sub (bIdx, i)
                  val wi = Vector.sub (wIdx, i)
                  val si = Vector.sub (sIdx, i)
                  val cKey = (bi * aW + wi) * bS + si
                in
                  Array.update (cellSeen, cKey, Array.sub (cellSeen, cKey) + 1);
                  RealArray.update (sumB, bi, RealArray.sub (sumB, bi) + yi);
                  RealArray.update (sumW, wi, RealArray.sub (sumW, wi) + yi);
                  RealArray.update (sumS, si, RealArray.sub (sumS, si) + yi);
                  RealArray.update (sumBW, bi * aW + wi, RealArray.sub (sumBW, bi * aW + wi) + yi);
                  RealArray.update (sumWS, wi * bS + si, RealArray.sub (sumWS, wi * bS + si) + yi);
                  lp (i + 1, acc + yi)
                end
          in lp (0, 0.0) end
        val () =
          let
            fun chk i =
              if i >= nObs then ()
              else if Array.sub (cellSeen, i) <> 1 then
                StatsError.fail (StatsError.InvalidInput, "Doe.anovaSplitPlot: duplicate or missing split-plot cell")
              else chk (i + 1)
          in chk 0 end
        val cf = tot * tot / Real.fromInt nObs
        val ssTot = Vector.foldl (fn (v, s) => s + v * v) 0.0 y - cf
        fun sqDiv (arr : RealArray.array, denom : int) : real =
          let
            val len = RealArray.length arr
            fun lp (i, s) = if i >= len then s / Real.fromInt denom else let val v = RealArray.sub (arr, i) in lp (i + 1, s + v * v) end
          in lp (0, 0.0) end
        val ssB = Real.max (0.0, sqDiv (sumB, aW * bS) - cf)
        val ssW = Real.max (0.0, sqDiv (sumW, rB * bS) - cf)
        val ssWP = Real.max (0.0, sqDiv (sumBW, bS) - cf)
        val ssErrA = Real.max (0.0, ssWP - ssB - ssW)
        val ssS = Real.max (0.0, sqDiv (sumS, rB * aW) - cf)
        val ssWS = Real.max (0.0, sqDiv (sumWS, rB) - cf - ssW - ssS)
        val ssErrB = Real.max (0.0, ssTot - ssWP - ssS - ssWS)

        val dfB = rB - 1
        val dfW = aW - 1
        val dfErrA = (rB - 1) * (aW - 1)
        val dfS = bS - 1
        val dfWS = (aW - 1) * (bS - 1)
        val dfErrB = aW * (rB - 1) * (bS - 1)

        val msB = ssB / Real.fromInt dfB
        val msW = ssW / Real.fromInt dfW
        val msErrA = ssErrA / Real.fromInt dfErrA
        val msS = ssS / Real.fromInt dfS
        val msWS = ssWS / Real.fromInt dfWS
        val msErrB = ssErrB / Real.fromInt dfErrB

        fun mkRow (src, df, ss, ms, errMs, errDf) : anova_row =
          let
            val fOpt = if errMs <= 1.0e~30 then NONE else SOME (ms / errMs)
            val pOpt = Option.map (fn fv => fPVal (fv, df, errDf)) fOpt
          in {source = src, df = df, sumSq = ss, meanSq = ms, fStat = fOpt, pValue = pOpt} end
      in
        {
          wholePlotStratum = Vector.fromList [
            mkRow ("Block", dfB, ssB, msB, msErrA, dfErrA),
            mkRow ("WholePlot", dfW, ssW, msW, msErrA, dfErrA),
            {source = "WholePlotError", df = dfErrA, sumSq = ssErrA, meanSq = msErrA, fStat = NONE, pValue = NONE}
          ],
          subPlotStratum = Vector.fromList [
            mkRow ("SubPlot", dfS, ssS, msS, msErrB, dfErrB),
            mkRow ("WholePlot:SubPlot", dfWS, ssWS, msWS, msErrB, dfErrB),
            {source = "SubPlotError", df = dfErrB, sumSq = ssErrB, meanSq = msErrB, fStat = NONE, pValue = NONE}
          ],
          wholePlotErrorMs = msErrA,
          wholePlotErrorDf = dfErrA,
          subPlotErrorMs = msErrB,
          subPlotErrorDf = dfErrB
        }
      end)

  (* ---- 3. Balanced Incomplete Block Designs (BIBD) ---- *)

  fun nChooseK (n : int, k : int) : int =
    if k < 0 orelse k > n then 0
    else if k = 0 orelse k = n then 1
    else
      let
        val kk = Int.min (k, n - k)
        fun lp (i, acc) = if i > kk then acc else lp (i + 1, (acc * (n - kk + i)) div i)
      in lp (1, 1) end

  fun allKSubsets (v : int, k : int) : int vector list =
    let
      fun go (start : int, rem : int, cur : int list, acc : int vector list) =
        if rem = 0 then Vector.fromList (List.rev cur) :: acc
        else if v - start < rem then acc
        else
          let
            val acc1 = go (start + 1, rem - 1, start :: cur, acc)
          in go (start + 1, rem, cur, acc1) end
    in List.rev (go (0, k, [], [])) end

  fun bibdDesign {v : int, k : int, r : int} : bibd_design =
    let
      val () =
        if v < 3 orelse k < 2 orelse k >= v orelse r < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Doe.bibdDesign: require v >= 3, 2 <= k < v, r >= 1")
        else if (v * r) mod k <> 0 orelse (r * (k - 1)) mod (v - 1) <> 0 then
          StatsError.fail (StatsError.InvalidConfig,
            "Doe.bibdDesign: parameters fail necessary BIBD divisibility conditions (vr mod k = 0, r(k-1) mod (v-1) = 0)")
        else ()
      val b = (v * r) div k
      val lambda = (r * (k - 1)) div (v - 1)
      val () =
        if b < v then
          StatsError.fail (StatsError.InvalidConfig, "Doe.bibdDesign: violates Fisher's inequality b >= v")
        else ()
      fun cyclicBlocks (base : int list) : int vector vector =
        Vector.tabulate (v, fn shift =>
          let
            val arr = Array.fromList (List.map (fn x => (x + shift) mod v) base)
            val () = ArraySort.sortInPlace Int.compare arr
          in Array.vector arr end)
      fun cyclicMulti (bases : int list list) : int vector vector =
        Vector.fromList (List.concat (List.map (fn base =>
          List.tabulate (v, fn shift =>
            let
              val arr = Array.fromList (List.map (fn x => (x + shift) mod v) base)
              val () = ArraySort.sortInPlace Int.compare arr
            in Array.vector arr end)) bases))
      val blocksVec : int vector vector =
        if b = nChooseK (v, k) andalso b <= 500 then
          Vector.fromList (allKSubsets (v, k))
        else if b = v then
          (* Try known cyclic difference sets first, then search for a difference set mod v. *)
          let
            val knownOpt =
              case (v, k) of
                (7, 3) => SOME [0, 1, 3]
              | (7, 4) => SOME [0, 1, 2, 4]
              | (11, 5) => SOME [0, 1, 3, 4, 8]
              | (11, 6) => SOME [0, 2, 5, 6, 7, 9]
              | (13, 4) => SOME [0, 1, 3, 9]
              | (15, 7) => SOME [0, 1, 2, 4, 5, 8, 10]
              | (21, 5) => SOME [0, 1, 4, 14, 16]
              | _ => NONE
          in
            case knownOpt of
              SOME ds => cyclicBlocks ds
            | NONE =>
                (* Search cyclic difference set {0, d1, ..., d_{k-1}} mod v *)
                let
                  val diffCnt = Array.array (v, 0)
                  fun search (start : int, rem : int, cur : int list) : int list option =
                    if rem = 0 then
                      let
                        val ok =
                          let fun chk d = if d >= v then true else Array.sub (diffCnt, d) = lambda andalso chk (d + 1)
                          in chk 1 end
                      in if ok then SOME (List.rev cur) else NONE end
                    else if start >= v orelse v - start < rem then NONE
                    else
                      let
                        fun checkAdd [] = true
                          | checkAdd (x :: xs) =
                              let val d1 = (start - x + v) mod v val d2 = (x - start + v) mod v
                              in Array.sub (diffCnt, d1) < lambda andalso Array.sub (diffCnt, d2) < lambda andalso checkAdd xs end
                        fun upd (delta, []) = ()
                          | upd (delta, x :: xs) =
                              let val d1 = (start - x + v) mod v val d2 = (x - start + v) mod v
                              in
                                Array.update (diffCnt, d1, Array.sub (diffCnt, d1) + delta);
                                Array.update (diffCnt, d2, Array.sub (diffCnt, d2) + delta);
                                upd (delta, xs)
                              end
                      in
                        if checkAdd cur then (
                          upd (1, cur);
                          case search (start + 1, rem - 1, start :: cur) of
                            SOME ans => SOME ans
                          | NONE => (upd (~1, cur); search (start + 1, rem, cur))
                        ) else search (start + 1, rem, cur)
                      end
                in
                  case search (1, k - 1, [0]) of
                    SOME ds => cyclicBlocks ds
                  | NONE =>
                      StatsError.fail (StatsError.UnsupportedOperation,
                        "Doe.bibdDesign: no symmetric cyclic BIBD found for requested (v, k, r)")
                end
          end
        else if (v, k, r) = (9, 3, 4) then
          (* Affine plane AG(2, 3): 12 blocks of size 3 *)
          Vector.fromList (List.map Vector.fromList [
            [0, 1, 2], [3, 4, 5], [6, 7, 8],
            [0, 3, 6], [1, 4, 7], [2, 5, 8],
            [0, 4, 8], [1, 5, 6], [2, 3, 7],
            [0, 5, 7], [1, 3, 8], [2, 4, 6]
          ])
        else if (v, k, r) = (6, 3, 5) then
          Vector.fromList (List.map Vector.fromList [
            [0, 1, 2], [0, 1, 3], [0, 2, 4], [0, 3, 5], [0, 4, 5],
            [1, 2, 5], [1, 3, 4], [1, 4, 5], [2, 3, 4], [2, 3, 5]
          ])
        else if (v, k, r) = (13, 3, 6) then
          cyclicMulti [[0, 1, 4], [0, 2, 7]]
        else
          StatsError.fail (StatsError.UnsupportedOperation,
            "Doe.bibdDesign: requested (v, k, r) BIBD is not in the supported construction table")
      val incArr = Array.array (v * b, 0)
      val () =
        let
          fun bLp j =
            if j >= b then ()
            else
              let
                val blk = Vector.sub (blocksVec, j)
                fun mLp m =
                  if m >= Vector.length blk then ()
                  else (Array.update (incArr, Vector.sub (blk, m) * b + j, 1); mLp (m + 1))
              in mLp 0; bLp (j + 1) end
        in bLp 0 end
      val incTensor = Tensor.fromList TensorDtype.i64 ([v, b], List.tabulate (v * b, fn i => Int64.fromInt (Array.sub (incArr, i))))
      val eff = Real.fromInt (lambda * v) / Real.fromInt (r * k)
    in
      {
        v = v, b = b, r = r, k = k, lambda = lambda,
        efficiency = eff, blocks = blocksVec, incidence = incTensor
      }
    end

  fun anovaBibd {y : real vector, treatment : int vector, block : int vector} : bibd_anova_result =
    translateBoundary (fn () =>
      let
        val nObs = Vector.length y
        val () =
          if Vector.length treatment <> nObs orelse Vector.length block <> nObs then
            StatsError.fail (StatsError.ShapeMismatch, "Doe.anovaBibd: vector lengths mismatch")
          else if nObs < 4 then
            StatsError.fail (StatsError.InsufficientData, "Doe.anovaBibd: insufficient observations")
          else if Vector.all Real.isFinite y then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Doe.anovaBibd: non-finite y")
        val (v, tIdx) = mapLevels treatment
        val (b, bIdx) = mapLevels block
        val dfErr = nObs - v - b + 1
        val () =
          if v < 2 orelse b < 2 orelse dfErr < 1 then
            StatsError.fail (StatsError.InsufficientData,
              "Doe.anovaBibd: requires >= 2 treatments, >= 2 blocks, and residual df >= 1")
          else ()
        (* Build block-eliminated reduced normal equations C * tau = Q, sum tau_i = 0 *)
        val tSum = RealArray.array (v, 0.0)
        val bSum = RealArray.array (b, 0.0)
        val rCnt = Array.array (v, 0)
        val kCnt = Array.array (b, 0)
        val nMat = Array.array (v * b, 0)
        val tot =
          let
            fun lp (i, acc) =
              if i >= nObs then acc
              else
                let
                  val yi = Vector.sub (y, i)
                  val ti = Vector.sub (tIdx, i)
                  val bi = Vector.sub (bIdx, i)
                in
                  RealArray.update (tSum, ti, RealArray.sub (tSum, ti) + yi);
                  RealArray.update (bSum, bi, RealArray.sub (bSum, bi) + yi);
                  Array.update (rCnt, ti, Array.sub (rCnt, ti) + 1);
                  Array.update (kCnt, bi, Array.sub (kCnt, bi) + 1);
                  Array.update (nMat, ti * b + bi, Array.sub (nMat, ti * b + bi) + 1);
                  lp (i + 1, acc + yi)
                end
          in lp (0, 0.0) end
        val grandMean = tot / Real.fromInt nObs
        val cf = tot * tot / Real.fromInt nObs
        val ssTot = Vector.foldl (fn (x, s) => s + x * x) 0.0 y - cf
        val ssBlocksUnadj =
          let
            fun lp (j, s) =
              if j >= b then Real.max (0.0, s - cf)
              else
                let val bj = RealArray.sub (bSum, j) val kj = Real.fromInt (Array.sub (kCnt, j))
                in lp (j + 1, s + bj * bj / kj) end
          in lp (0, 0.0) end
        (* Q_i = T_i - sum_j (n_ij / k_j) B_j *)
        val qVec = RealVector.tabulate (v, fn i =>
          let
            fun lp (j, acc) =
              if j >= b then RealArray.sub (tSum, i) - acc
              else
                let val nij = Array.sub (nMat, i * b + j)
                in
                  if nij = 0 then lp (j + 1, acc)
                  else lp (j + 1, acc + (Real.fromInt nij / Real.fromInt (Array.sub (kCnt, j))) * RealArray.sub (bSum, j))
                end
          in lp (0, 0.0) end)
        (* C = diag(r) - N * diag(1/k) * N^T; add (1/v) J to solve subject to sum tau = 0 *)
        val cAug = Tensor.fromRealVector ([v, v], RealVector.tabulate (v * v, fn idx =>
          let
            val i = idx div v
            val l = idx mod v
            fun lp (j, acc) =
              if j >= b then acc
              else
                let val nij = Array.sub (nMat, i * b + j) val nlj = Array.sub (nMat, l * b + j)
                in
                  if nij = 0 orelse nlj = 0 then lp (j + 1, acc)
                  else lp (j + 1, acc + Real.fromInt (nij * nlj) / Real.fromInt (Array.sub (kCnt, j)))
                end
            val cVal = (if i = l then Real.fromInt (Array.sub (rCnt, i)) else 0.0) - lp (0, 0.0)
          in cVal + 1.0 / Real.fromInt v end))
        val qT = Tensor.fromRealVector ([v], qVec)
        val tauT =
          Lapack.solve (cAug, qT)
          handle TensorError.TensorError _ =>
            StatsError.fail (StatsError.RankDeficient, "Doe.anovaBibd: disconnected block design")
        val tauRv = Tensor.toRealVector (Tensor.contiguous tauT)
        val ssTrtAdj =
          let
            fun lp (i, acc) =
              if i >= v then Real.max (0.0, acc)
              else lp (i + 1, acc + RealVector.sub (tauRv, i) * RealVector.sub (qVec, i))
          in lp (0, 0.0) end
        val ssErr = Real.max (0.0, ssTot - ssBlocksUnadj - ssTrtAdj)
        val dfTrt = v - 1
        val dfBlk = b - 1
        val msTrt = ssTrtAdj / Real.fromInt dfTrt
        val msBlk = ssBlocksUnadj / Real.fromInt dfBlk
        val msErr = ssErr / Real.fromInt dfErr
        val fTrtOpt = if msErr <= 1.0e~30 then NONE else SOME (msTrt / msErr)
        val pTrtOpt = Option.map (fn fv => fPVal (fv, dfTrt, dfErr)) fTrtOpt
        (* Average intra-block efficiency factor *)
        val kAvg = Real.fromInt nObs / Real.fromInt b
        val rAvg = Real.fromInt nObs / Real.fromInt v
        val eff = Real.min (1.0, (Real.fromInt v * (kAvg - 1.0)) / (Real.fromInt (v - 1) * kAvg))
        val _ = rAvg
      in
        {
          rows = Vector.fromList [
            {source = "Blocks (unadj)", df = dfBlk, sumSq = ssBlocksUnadj, meanSq = msBlk, fStat = NONE, pValue = NONE},
            {source = "Treatments (adj)", df = dfTrt, sumSq = ssTrtAdj, meanSq = msTrt, fStat = fTrtOpt, pValue = pTrtOpt},
            {source = "Residuals", df = dfErr, sumSq = ssErr, meanSq = msErr, fStat = NONE, pValue = NONE}
          ],
          adjustedMeans = RealVector.tabulate (v, fn i => grandMean + RealVector.sub (tauRv, i)),
          efficiency = eff,
          residualMs = msErr,
          residualDf = dfErr
        }
      end)

  (* ---- 4. 2^(k-p) Fractional Factorial Designs ---- *)

  fun factorLabel (idx : int) : string =
    if idx < 26 then String.str (Char.chr (Char.ord #"A" + idx))
    else "X" ^ Int.toString (idx + 1)

  fun wordMaskToString (k : int, mask : Word.word) : string =
    if mask = 0w0 then "I"
    else
      let
        fun lp (i, acc) =
          if i >= k then String.concat (List.rev acc)
          else if Word.andb (mask, Word.<< (0w1, Word.fromInt i)) <> 0w0 then
            lp (i + 1, factorLabel i :: acc)
          else lp (i + 1, acc)
      in lp (0, []) end

  fun popCount (k : int, mask : Word.word) : int =
    let
      fun lp (i, cnt) =
        if i >= k then cnt
        else lp (i + 1, if Word.andb (mask, Word.<< (0w1, Word.fromInt i)) <> 0w0 then cnt + 1 else cnt)
    in lp (0, 0) end

  fun fractionalFactorial {k : int, generators : (int * int list) list} : frac_factorial_result =
    let
      val p = List.length generators
      val () =
        if k < 2 orelse k > 20 then
          StatsError.fail (StatsError.InvalidConfig, "Doe.fractionalFactorial: k must lie in [2, 20]")
        else if p < 0 orelse p >= k then
          StatsError.fail (StatsError.InvalidConfig, "Doe.fractionalFactorial: require 0 <= p < k")
        else if k - p > 12 then
          StatsError.fail (StatsError.LimitExceeded, "Doe.fractionalFactorial: 2^(k-p) exceeds 4096 runs")
        else ()
      val isGen = Array.array (k, false)
      val genExpr = Array.array (k, ([] : int list))
      val () =
        List.app (fn (col, deps) =>
          if col < 0 orelse col >= k then
            StatsError.fail (StatsError.InvalidConfig, "Doe.fractionalFactorial: generator column out of range")
          else if Array.sub (isGen, col) then
            StatsError.fail (StatsError.InvalidConfig, "Doe.fractionalFactorial: duplicate generator column")
          else if List.null deps then
            StatsError.fail (StatsError.InvalidConfig, "Doe.fractionalFactorial: empty generator expression")
          else (
            Array.update (isGen, col, true);
            Array.update (genExpr, col, deps)
          )) generators
      val baseCols =
        let fun lp (j, acc) = if j >= k then Vector.fromList (List.rev acc) else lp (j + 1, if Array.sub (isGen, j) then acc else j :: acc)
        in lp (0, []) end
      val nBase = Vector.length baseCols
      val () =
        List.app (fn (_, deps) =>
          List.app (fn d =>
            if d < 0 orelse d >= k orelse Array.sub (isGen, d) then
              StatsError.fail (StatsError.InvalidConfig,
                "Doe.fractionalFactorial: generator must reference only base (non-generated) factor indices")
            else ()) deps) generators
      val nRuns = Word.toInt (Word.<< (0w1, Word.fromInt nBase))
      val desArr = RealArray.array (nRuns * k, 0.0)
      val () =
        let
          fun rLp r =
            if r >= nRuns then ()
            else (
              let
                fun bLp b =
                  if b >= nBase then ()
                  else
                    let
                      val col = Vector.sub (baseCols, b)
                      val bit = Word.andb (Word.fromInt r, Word.<< (0w1, Word.fromInt b)) <> 0w0
                    in RealArray.update (desArr, r * k + col, if bit then 1.0 else ~1.0); bLp (b + 1) end
              in bLp 0 end;
              let
                fun gLp j =
                  if j >= k then ()
                  else if not (Array.sub (isGen, j)) then gLp (j + 1)
                  else
                    let
                      val prod = List.foldl (fn (d, acc) => acc * RealArray.sub (desArr, r * k + d)) 1.0 (Array.sub (genExpr, j))
                    in RealArray.update (desArr, r * k + j, prod); gLp (j + 1) end
              in gLp 0 end;
              rLp (r + 1)
            )
        in rLp 0 end

      (* Defining relation group generated by XOR of generator word bitmasks *)
      val genMasks = Vector.fromList (List.map (fn (col, deps) =>
        List.foldl (fn (d, m) => Word.xorb (m, Word.<< (0w1, Word.fromInt d)))
          (Word.<< (0w1, Word.fromInt col)) deps) generators)
      val groupSize = Word.toInt (Word.<< (0w1, Word.fromInt p))
      val defMasks = Vector.tabulate (groupSize, fn s =>
        let
          fun lp (j, m) =
            if j >= p then m
            else if Word.andb (Word.fromInt s, Word.<< (0w1, Word.fromInt j)) <> 0w0 then
              lp (j + 1, Word.xorb (m, Vector.sub (genMasks, j)))
            else lp (j + 1, m)
        in lp (0, 0w0) end)
      val resolution =
        if p = 0 then k + 1
        else
          let
            fun lp (s, best) =
              if s >= groupSize then best
              else
                let val pc = popCount (k, Vector.sub (defMasks, s))
                in if pc > 0 andalso pc < best then lp (s + 1, pc) else lp (s + 1, best) end
          in lp (1, k + 1) end
      val defStrings = Vector.tabulate (groupSize, fn s => wordMaskToString (k, Vector.sub (defMasks, s)))
      val aliases = Vector.tabulate (k, fn j =>
        let
          val mJ = Word.<< (0w1, Word.fromInt j)
          val chain =
            let
              fun lp (s, acc) =
                if s >= groupSize then List.rev acc
                else
                  let val w = Word.xorb (mJ, Vector.sub (defMasks, s))
                  in lp (s + 1, wordMaskToString (k, w) :: acc) end
            in lp (1, []) end
        in (factorLabel j, chain) end)
    in
      {
        design = Tensor.fromRealVector ([nRuns, k], RealArray.vector desArr),
        k = k, p = p, nRuns = nRuns,
        resolution = resolution,
        definingRelation = defStrings,
        aliases = aliases
      }
    end

  (* ---- 5. Central Composite & Box-Behnken Response Surface Designs ---- *)

  fun centralComposite {k : int, alpha : real option, centerPoints : int} : Tensor.f64 =
    let
      val () =
        if k < 2 orelse k > 10 then
          StatsError.fail (StatsError.InvalidConfig, "Doe.centralComposite: k must lie in [2, 10]")
        else if centerPoints < 0 then
          StatsError.fail (StatsError.InvalidConfig, "Doe.centralComposite: centerPoints must be >= 0")
        else ()
      val aVal =
        case alpha of
          NONE => Math.pow (2.0, Real.fromInt k / 4.0)
        | SOME a =>
            if not (Real.isFinite a) orelse a <= 0.0 then
              StatsError.fail (StatsError.InvalidConfig, "Doe.centralComposite: alpha must be finite and > 0")
            else a
      val nFact = Word.toInt (Word.<< (0w1, Word.fromInt k))
      val nAxial = 2 * k
      val nTot = nFact + nAxial + centerPoints
      val out = RealArray.array (nTot * k, 0.0)
      val () =
        let
          fun fLp r =
            if r >= nFact then ()
            else
              let fun jLp j =
                if j >= k then ()
                else
                  let val bit = Word.andb (Word.fromInt r, Word.<< (0w1, Word.fromInt j)) <> 0w0
                  in RealArray.update (out, r * k + j, if bit then 1.0 else ~1.0); jLp (j + 1) end
              in jLp 0; fLp (r + 1) end
          fun axLp j =
            if j >= k then ()
            else (
              RealArray.update (out, (nFact + 2 * j) * k + j, ~aVal);
              RealArray.update (out, (nFact + 2 * j + 1) * k + j, aVal);
              axLp (j + 1)
            )
        in fLp 0; axLp 0 end
    in
      Tensor.fromRealVector ([nTot, k], RealArray.vector out)
    end

  fun boxBehnken {k : int, centerPoints : int} : Tensor.f64 =
    let
      val () =
        if k < 3 orelse k > 12 then
          StatsError.fail (StatsError.InvalidConfig, "Doe.boxBehnken: k must lie in [3, 12]")
        else if centerPoints < 0 then
          StatsError.fail (StatsError.InvalidConfig, "Doe.boxBehnken: centerPoints must be >= 0")
        else ()
      val nPairs = k * (k - 1) div 2
      val nTot = 4 * nPairs + centerPoints
      val out = RealArray.array (nTot * k, 0.0)
      val () =
        let
          fun iLp (i, row) =
            if i >= k then ()
            else
              let
                fun jLp (j, r) =
                  if j >= k then iLp (i + 1, r)
                  else (
                    RealArray.update (out, r * k + i, ~1.0);       RealArray.update (out, r * k + j, ~1.0);
                    RealArray.update (out, (r + 1) * k + i, 1.0);  RealArray.update (out, (r + 1) * k + j, ~1.0);
                    RealArray.update (out, (r + 2) * k + i, ~1.0); RealArray.update (out, (r + 2) * k + j, 1.0);
                    RealArray.update (out, (r + 3) * k + i, 1.0);  RealArray.update (out, (r + 3) * k + j, 1.0);
                    jLp (j + 1, r + 4)
                  )
              in jLp (i + 1, row) end
        in iLp (0, 0) end
    in
      Tensor.fromRealVector ([nTot, k], RealArray.vector out)
    end

  (* ---- 6. Fedorov Coordinate-Exchange D-Optimal Design ---- *)

  fun dOptimalDesign {
    limits : StatsLimits.t,
    candidates : Tensor.f64,
    nRuns : int,
    maxIter : int,
    nRestarts : int,
    rng : Random.gen
  } : d_optimal_result * Random.gen =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val (nCand, p) =
          case Tensor.shape candidates of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Doe.dOptimalDesign: candidates must be 2-D [N, p]")
        val () =
          if nCand < 1 orelse p < 1 then
            StatsError.fail (StatsError.EmptyData, "Doe.dOptimalDesign: candidates must be non-empty")
          else if nRuns < p orelse nRuns > nCand then
            StatsError.fail (StatsError.InvalidConfig, "Doe.dOptimalDesign: require p <= nRuns <= N")
          else if nCand > #maxSamples limits orelse p > #maxFeatures limits then
            StatsError.fail (StatsError.LimitExceeded, "Doe.dOptimalDesign: dimensions exceed limits")
          else if maxIter < 1 orelse maxIter > #maxIter limits orelse nRestarts < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Doe.dOptimalDesign: invalid maxIter or nRestarts")
          else ()
        val cRv = Tensor.toRealVector (Tensor.contiguous candidates)
        val () =
          if RealVector.all Real.isFinite cRv then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Doe.dOptimalDesign: non-finite candidate values")

        fun buildInfoMat (sel : int array) : Tensor.f64 =
          let
            val mArr = RealArray.array (p * p, 0.0)
            fun rLp r =
              if r >= nRuns then ()
              else
                let val base = Array.sub (sel, r) * p
                    fun aLp a =
                      if a >= p then ()
                      else
                        let val xa = RealVector.sub (cRv, base + a)
                            fun bLp b =
                              if b > a then ()
                              else (RealArray.update (mArr, a * p + b, RealArray.sub (mArr, a * p + b) + xa * RealVector.sub (cRv, base + b)); bLp (b + 1))
                        in bLp 0; aLp (a + 1) end
                in aLp 0; rLp (r + 1) end
            val () = rLp 0
            fun symA a =
              if a >= p then ()
              else
                let fun symB b =
                  if b > a then ()
                  else (RealArray.update (mArr, b * p + a, RealArray.sub (mArr, a * p + b)); symB (b + 1))
                in symB 0; symA (a + 1) end
            val () = symA 0
          in Tensor.fromRealVector ([p, p], RealArray.vector mArr) end

        fun infoInvAndLogDet (mMat : Tensor.f64) : (RealVector.vector * real) option =
          let
            val chol = Lapack.cholesky {uplo = Lapack.Lower} mMat
            val cRv = Tensor.toRealVector (Tensor.contiguous chol)
            val ld =
              let fun lp (j, acc) = if j >= p then 2.0 * acc else lp (j + 1, acc + Math.ln (RealVector.sub (cRv, j * p + j)))
              in lp (0, 0.0) end
            val invT = Lapack.choleskyInv {uplo = Lapack.Lower} chol
          in
            if Real.isFinite ld then SOME (Tensor.toRealVector (Tensor.contiguous invT), ld) else NONE
          end
          handle TensorError.TensorError _ => NONE

        fun quadForm (invRv : RealVector.vector, idxU : int, idxV : int) : real =
          let
            val bu = idxU * p
            val bv = idxV * p
            fun aLp (a, acc) =
              if a >= p then acc
              else
                let
                  val ua = RealVector.sub (cRv, bu + a)
                  fun bLp (b, s) =
                    if b >= p then s
                    else bLp (b + 1, s + RealVector.sub (invRv, a * p + b) * RealVector.sub (cRv, bv + b))
                in aLp (a + 1, acc + ua * bLp (0, 0.0)) end
          in aLp (0, 0.0) end

        fun runSingle (g : Random.gen) : (int vector * real * int) option * Random.gen =
          let
            (* Random initial selection of nRuns rows (with replacement allowed in D-optimal exact designs, or distinct). *)
            val (perm, g1) = shufflePerm (nCand, g)
            val sel = Array.tabulate (nRuns, fn i => Vector.sub (perm, i))
            (* Ensure non-singular start by replacing rows if needed via ridge sequential augmentation *)
            val m0 = buildInfoMat sel
            val initOpt =
              case infoInvAndLogDet m0 of
                SOME v => SOME v
              | NONE =>
                  let
                    val eyeReg = Tensor.mul (Tensor.identity TensorDtype.f64 p, Tensor.scalar TensorDtype.f64 1.0e~6)
                  in infoInvAndLogDet (Tensor.add (m0, eyeReg)) end
          in
            case initOpt of
              NONE => (NONE, g1)
            | SOME (inv0, ld0) =>
                let
                  fun fedLoop (it : int, invRv : RealVector.vector, curLd : real) : int vector * real * int =
                    if it >= maxIter then (Array.vector sel, curLd, it)
                    else
                      let
                        (* Precompute d(x_c, x_c) for all candidates c *)
                        val dCand = RealVector.tabulate (nCand, fn c => quadForm (invRv, c, c))
                        fun findBest (r, bestDelta, bestR, bestC) =
                          if r >= nRuns then (bestDelta, bestR, bestC)
                          else
                            let
                              val outIdx = Array.sub (sel, r)
                              val dOut = RealVector.sub (dCand, outIdx)
                              fun cLp (c, bD, bR, bC) =
                                if c >= nCand then (bD, bR, bC)
                                else if c = outIdx then cLp (c + 1, bD, bR, bC)
                                else
                                  let
                                    val dIn = RealVector.sub (dCand, c)
                                    val dCross = quadForm (invRv, c, outIdx)
                                    val ratio = (1.0 + dIn) * (1.0 - dOut) + dCross * dCross
                                  in
                                    if ratio > bD then cLp (c + 1, ratio, r, c)
                                    else cLp (c + 1, bD, bR, bC)
                                  end
                            in findBest (r + 1, #1 (cLp (0, bestDelta, bestR, bestC)),
                                         #2 (cLp (0, bestDelta, bestR, bestC)),
                                         #3 (cLp (0, bestDelta, bestR, bestC))) end
                        val (bestRatio, swapR, swapC) = findBest (0, 1.0 + 1.0e~8, ~1, ~1)
                      in
                        if swapR < 0 orelse bestRatio <= 1.0 + 1.0e~8 then
                          (Array.vector sel, curLd, it)
                        else (
                          Array.update (sel, swapR, swapC);
                          case infoInvAndLogDet (buildInfoMat sel) of
                            NONE => (Array.vector sel, curLd, it)
                          | SOME (invNew, ldNew) => fedLoop (it + 1, invNew, ldNew)
                        )
                      end
                  val (finSel, finLd, finIters) = fedLoop (0, inv0, ld0)
                in
                  (SOME (finSel, finLd, finIters), g1)
                end
          end

        fun restarts (r, bestOpt, g) =
          if r >= nRestarts then (bestOpt, g)
          else
            let
              val (resOpt, g') = runSingle g
              val best' =
                case (resOpt, bestOpt) of
                  (NONE, _) => bestOpt
                | (SOME cand, NONE) => SOME cand
                | (SOME c1, SOME c2) => if #2 c1 > #2 c2 then SOME c1 else SOME c2
            in restarts (r + 1, best', g') end

        val (bestOpt, rngFin) = restarts (0, NONE, rng)
        val (selIdxs, logDet, iters) =
          case bestOpt of
            SOME triple => triple
          | NONE => StatsError.fail (StatsError.RankDeficient,
              "Doe.dOptimalDesign: unable to construct a non-singular design from candidates")
        val desMat = Tensor.fromRealVector ([nRuns, p], RealVector.tabulate (nRuns * p, fn idx =>
          let val r = idx div p val j = idx mod p
          in RealVector.sub (cRv, Vector.sub (selIdxs, r) * p + j) end))
        val dEff = Math.exp (logDet / Real.fromInt p) / Real.fromInt nRuns
      in
        ({selectedIndices = selIdxs, design = desMat, logDet = logDet, dEfficiency = dEff, iterations = iters}, rngFin)
      end)

  (* ---- 7. Multiple Comparisons (Newman-Keuls, Duncan, Scheffe) & Linear Contrasts ---- *)

  fun groupStats (name : string, groups : real vector vector) : int * int * real * RealVector.vector * int vector =
    let
      val k = Vector.length groups
      val () =
        if k < 2 then StatsError.fail (StatsError.InsufficientData, name ^ ": requires at least 2 groups")
        else ()
      val ns = Vector.tabulate (k, fn i =>
        let val g = Vector.sub (groups, i)
            val ni = Vector.length g
        in
          if ni < 1 then StatsError.fail (StatsError.EmptyData, name ^ ": empty group")
          else if Vector.all Real.isFinite g then ni
          else StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite value")
        end)
      val totN = Vector.foldl (op +) 0 ns
      val dfErr = totN - k
      val () =
        if dfErr < 1 then StatsError.fail (StatsError.InsufficientData, name ^ ": zero residual df")
        else ()
      val means = RealVector.tabulate (k, fn i =>
        let val g = Vector.sub (groups, i)
        in Vector.foldl (op +) 0.0 g / Real.fromInt (Vector.length g) end)
      val ssErr =
        let
          fun gLp (i, acc) =
            if i >= k then acc
            else
              let val g = Vector.sub (groups, i) val m = RealVector.sub (means, i)
                  val s = Vector.foldl (fn (x, a) => a + (x - m) * (x - m)) 0.0 g
              in gLp (i + 1, acc + s) end
        in gLp (0, 0.0) end
      val mse = ssErr / Real.fromInt dfErr
      val () =
        if mse <= 1.0e~30 then StatsError.fail (StatsError.InvalidInput, name ^ ": zero within-group MSE")
        else ()
    in (k, dfErr, mse, means, ns) end

  fun rangeStepDown (name : string, duncan : bool, alpha : real, groups : real vector vector) : range_pair vector =
    let
      val () =
        if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
          StatsError.fail (StatsError.InvalidConfig, name ^ ": alpha must lie in (0, 1)")
        else ()
      val (k, dfErr, mse, means, ns) = groupStats (name, groups)
      val order = Array.tabulate (k, fn i => (RealVector.sub (means, i), i))
      val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
        case Real.compare (a, b) of EQUAL => Int.compare (ia, ib) | ord => ord) order
      val blocked = Array.array (k * k, false)
      val sigMat = Array.array (k * k, false)
      val statMat = RealArray.array (k * k, 0.0)
      val critMat = RealArray.array (k * k, 0.0)
      val seMat = RealArray.array (k * k, 0.0)
      val dfR = Real.fromInt dfErr
      (* Step-down from widest range r = k down to 2 *)
      fun spanLp r =
        if r < 2 then ()
        else
          let
            val pLevel = if duncan then Math.pow (1.0 - alpha, Real.fromInt (r - 1)) else 1.0 - alpha
            val qCrit = StatsMvProb.studentizedRangeQuantile {p = pLevel, nGroups = r, df = dfR}
            fun posLp lo =
              if lo + r - 1 >= k then ()
              else
                let
                  val hi = lo + r - 1
                  val (mLo, gLo) = Array.sub (order, lo)
                  val (mHi, gHi) = Array.sub (order, hi)
                  val se = Math.sqrt (0.5 * mse * (1.0 / Real.fromInt (Vector.sub (ns, gLo)) + 1.0 / Real.fromInt (Vector.sub (ns, gHi))))
                  val qStat = (mHi - mLo) / se
                  val isSig = (not (Array.sub (blocked, lo * k + hi))) andalso (qStat > qCrit)
                  val () = (
                    RealArray.update (statMat, lo * k + hi, qStat);
                    RealArray.update (critMat, lo * k + hi, qCrit);
                    RealArray.update (seMat, lo * k + hi, se);
                    Array.update (sigMat, lo * k + hi, isSig)
                  )
                  (* If not significant, block all nested sub-intervals [a, b] subset [lo, hi] *)
                  val () =
                    if not isSig then
                      let
                        fun aLp a =
                          if a > hi then ()
                          else
                            let fun bLp b =
                              if b > hi then ()
                              else (Array.update (blocked, a * k + b, true); bLp (b + 1))
                            in bLp (a + 1); aLp (a + 1) end
                      in aLp lo end
                    else ()
                in posLp (lo + 1) end
          in posLp 0; spanLp (r - 1) end
      val () = spanLp k
      (* Emit all pairs in canonical (group1 < group2) order *)
      val pairs =
        let
          fun loLp (lo, acc) =
            if lo >= k then List.rev acc
            else
              let
                fun hiLp (hi, a) =
                  if hi >= k then a
                  else
                    let
                      val (_, gLo) = Array.sub (order, lo)
                      val (_, gHi) = Array.sub (order, hi)
                      val (g1, g2) = if gLo < gHi then (gLo, gHi) else (gHi, gLo)
                      val entry : range_pair = {
                        group1 = g1,
                        group2 = g2,
                        diff = RealVector.sub (means, g1) - RealVector.sub (means, g2),
                        se = RealArray.sub (seMat, lo * k + hi),
                        statistic = RealArray.sub (statMat, lo * k + hi),
                        criticalValue = RealArray.sub (critMat, lo * k + hi),
                        pValue = NONE,
                        ci = NONE,
                        significant = Array.sub (sigMat, lo * k + hi)
                      }
                    in hiLp (hi + 1, entry :: a) end
              in loLp (lo + 1, hiLp (lo + 1, acc)) end
        in loLp (0, []) end
      val arr = Array.fromList pairs
      val () = ArraySort.sortInPlace (fn (a, b) =>
        case Int.compare (#group1 a, #group1 b) of EQUAL => Int.compare (#group2 a, #group2 b) | ord => ord) arr
    in Array.vector arr end

  fun newmanKeuls {alpha} groups =
    translateBoundary (fn () => rangeStepDown ("Doe.newmanKeuls", false, alpha, groups))

  fun duncanTest {alpha} groups =
    translateBoundary (fn () => rangeStepDown ("Doe.duncanTest", true, alpha, groups))

  fun scheffeTest {confLevel} groups =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite confLevel) orelse confLevel <= 0.0 orelse confLevel >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "Doe.scheffeTest: confLevel must lie in (0, 1)")
          else ()
        val (k, dfErr, mse, means, ns) = groupStats ("Doe.scheffeTest", groups)
        val df1 = Real.fromInt (k - 1)
        val df2 = Real.fromInt dfErr
        val fCrit = Dist.quantile (Dist.FisherF {df1 = df1, df2 = df2}) confLevel
        val sCrit = Math.sqrt (df1 * fCrit)
        fun iLp (i, acc) =
          if i >= k then Vector.fromList (List.rev acc)
          else
            let
              fun jLp (j, a) =
                if j >= k then a
                else
                  let
                    val diff = RealVector.sub (means, i) - RealVector.sub (means, j)
                    val se = Math.sqrt (mse * (1.0 / Real.fromInt (Vector.sub (ns, i)) + 1.0 / Real.fromInt (Vector.sub (ns, j))))
                    val tAbs = Real.abs diff / se
                    val fStat = (tAbs * tAbs) / df1
                    val pVal = clampProb (Dist.sf (Dist.FisherF {df1 = df1, df2 = df2}) fStat)
                    val halfW = sCrit * se
                    val entry : range_pair = {
                      group1 = i,
                      group2 = j,
                      diff = diff,
                      se = se,
                      statistic = tAbs,
                      criticalValue = sCrit,
                      pValue = SOME pVal,
                      ci = SOME (diff - halfW, diff + halfW),
                      significant = tAbs > sCrit
                    }
                  in jLp (j + 1, entry :: a) end
            in iLp (i + 1, jLp (i + 1, acc)) end
      in iLp (0, []) end)

  fun linearContrast {contrast, confLevel} groups =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite confLevel) orelse confLevel <= 0.0 orelse confLevel >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "Doe.linearContrast: confLevel must lie in (0, 1)")
          else ()
        val (k, dfErr, mse, means, ns) = groupStats ("Doe.linearContrast", groups)
        val () =
          if Vector.length contrast <> k then
            StatsError.fail (StatsError.ShapeMismatch, "Doe.linearContrast: contrast length must match number of groups")
          else if Vector.all Real.isFinite contrast then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Doe.linearContrast: non-finite contrast weights")
        val (est, sumC2OverN) =
          let
            fun lp (i, eAcc, vAcc) =
              if i >= k then (eAcc, vAcc)
              else
                let val c = Vector.sub (contrast, i)
                in lp (i + 1, eAcc + c * RealVector.sub (means, i), vAcc + (c * c) / Real.fromInt (Vector.sub (ns, i))) end
          in lp (0, 0.0, 0.0) end
        val () =
          if sumC2OverN <= 1.0e~30 then
            StatsError.fail (StatsError.InvalidInput, "Doe.linearContrast: contrast weights are all zero")
          else ()
        val se = Math.sqrt (mse * sumC2OverN)
        val tStat = est / se
        val df1 = Real.fromInt (k - 1)
        val df2 = Real.fromInt dfErr
        val pVal = clampProb (2.0 * Dist.sf (Dist.StudentT {df = df2}) (Real.abs tStat))
        val tCrit = Dist.quantile (Dist.StudentT {df = df2}) (0.5 + 0.5 * confLevel)
        val fCrit = Dist.quantile (Dist.FisherF {df1 = df1, df2 = df2}) confLevel
        val sCrit = Math.sqrt (df1 * fCrit)
        val schPVal = clampProb (Dist.sf (Dist.FisherF {df1 = df1, df2 = df2}) ((tStat * tStat) / df1))
      in
        {
          estimate = est,
          se = se,
          tStat = tStat,
          df = dfErr,
          pValue = pVal,
          tCi = (est - tCrit * se, est + tCrit * se),
          scheffeCi = (est - sCrit * se, est + sCrit * se),
          scheffePValue = schPVal
        }
      end)
end
