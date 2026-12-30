(* Multi-way contingency tables, cross-tabulation, marginalization,
   Deming-Stephan Iterative Proportional Fitting (`loglin`), and binary /
   ordered latent-variable probit models (`G11`, docs/plans/math/nag/stats-g.md,
   P8.M3).

   Implements: CONTINGENCY *)
structure Contingency :> CONTINGENCY =
struct
  datatype table = Table of {
    dims : int vector,
    strides : int vector,
    counts : RealVector.vector
  }

  type loglin_result = {
    fitted : table,
    lrt : real,
    pearson : real,
    df : int,
    lrtPValue : real,
    pearsonPValue : real,
    iterations : int,
    maxMarginDiff : real,
    converged : bool
  }

  type probit_fit = {
    coef : Tensor.f64,
    se : Tensor.f64,
    zStats : Tensor.f64,
    pValues : Tensor.f64,
    fittedProbs : Tensor.f64,
    logLik : real,
    nullLogLik : real,
    deviance : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  type ordered_probit_fit = {
    slopes : Tensor.f64,
    thresholds : Tensor.f64,
    slopeSe : Tensor.f64,
    thresholdSe : Tensor.f64,
    fittedProbs : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    nClasses : int,
    iterations : int,
    converged : bool
  }

  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val translateBoundary = StatsInternal.translateBoundary

  fun clampProb p = if Real.isNan p then 0.0 else if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p

  fun computeStrides (dims : int vector) : int vector * int =
    let
      val k = Vector.length dims
      val () =
        if k < 1 then StatsError.fail (StatsError.EmptyData, "Contingency: table must have >= 1 axis")
        else ()
      val arr = Array.array (k, 1)
      fun lp (i, acc) =
        if i < 0 then acc
        else
          let val d = Vector.sub (dims, i)
          in
            if d < 1 then StatsError.fail (StatsError.InvalidInput, "Contingency: axis dimension must be >= 1")
            else if IntInf.> (IntInf.* (IntInf.fromInt acc, IntInf.fromInt d),
                              IntInf.fromInt (#maxSamples StatsLimits.default)) then
              StatsError.fail (StatsError.LimitExceeded, "Contingency: total table cells exceed maxSamples")
            else (Array.update (arr, i, acc); lp (i - 1, acc * d))
          end
      val tot = lp (k - 1, 1)
    in (Array.vector arr, tot) end

  fun fromCounts {dims : int vector, counts : RealVector.vector} : table =
    let
      val (strides, tot) = computeStrides dims
      val () =
        if RealVector.length counts <> tot then
          StatsError.fail (StatsError.ShapeMismatch, "Contingency.fromCounts: counts length <> product(dims)")
        else if RealVector.all (fn x => Real.isFinite x andalso x >= 0.0) counts then ()
        else StatsError.fail (StatsError.InvalidInput, "Contingency.fromCounts: counts must be finite and >= 0")
    in
      Table {dims = dims, strides = strides, counts = counts}
    end

  fun crosstab {dims : int vector, observations : Tensor.i64} : table =
    translateBoundary (fn () =>
      let
        val (strides, tot) = computeStrides dims
        val k = Vector.length dims
        val (n, cols) =
          case Tensor.shape observations of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Contingency.crosstab: observations must be 2-D [n, k]")
        val () =
          if cols <> k then
            StatsError.fail (StatsError.ShapeMismatch, "Contingency.crosstab: column count <> length(dims)")
          else ()
        val obsV = Tensor.toVector (Tensor.contiguous observations)
        val arr = RealArray.array (tot, 0.0)
        fun rowLp i =
          if i >= n then ()
          else
            let
              fun colLp (j, flat) =
                if j >= k then flat
                else
                  let val c = Int64.toInt (Vector.sub (obsV, i * k + j))
                  in
                    if c < 0 orelse c >= Vector.sub (dims, j) then
                      StatsError.fail (StatsError.InvalidInput, "Contingency.crosstab: category out of bounds")
                    else colLp (j + 1, flat + c * Vector.sub (strides, j))
                  end
              val idx = colLp (0, 0)
            in
              RealArray.update (arr, idx, RealArray.sub (arr, idx) + 1.0);
              rowLp (i + 1)
            end
        val () = rowLp 0
      in
        Table {dims = dims, strides = strides, counts = RealArray.vector arr}
      end)

  fun tableDims (Table t) = #dims t
  fun tableCounts (Table t) = #counts t
  fun totalCount (Table t) = RealVector.foldl (op +) 0.0 (#counts t)

  fun marginal (Table t) (axes : int list) : table =
    let
      val k = Vector.length (#dims t)
      val m = List.length axes
      val () =
        if m = 0 then StatsError.fail (StatsError.InvalidInput, "Contingency.marginal: axes must be non-empty")
        else ()
      val seen = Array.array (k, false)
      val axesV = Vector.fromList axes
      val () =
        let
          fun chk i =
            if i >= m then ()
            else
              let val a = Vector.sub (axesV, i)
              in
                if a < 0 orelse a >= k then
                  StatsError.fail (StatsError.InvalidInput, "Contingency.marginal: axis index out of bounds")
                else if Array.sub (seen, a) then
                  StatsError.fail (StatsError.InvalidInput, "Contingency.marginal: duplicate axis")
                else (Array.update (seen, a, true); chk (i + 1))
              end
        in chk 0 end
      val outDims = Vector.tabulate (m, fn i => Vector.sub (#dims t, Vector.sub (axesV, i)))
      val (outStrides, outTot) = computeStrides outDims
      val outArr = RealArray.array (outTot, 0.0)
      val nCells = RealVector.length (#counts t)
      val dims = #dims t
      val strides = #strides t
      val counts = #counts t
      fun cellLp flat =
        if flat >= nCells then ()
        else
          let
            fun mapIdx (i, dst) =
              if i >= m then dst
              else
                let
                  val ax = Vector.sub (axesV, i)
                  val coord = (flat div Vector.sub (strides, ax)) mod Vector.sub (dims, ax)
                in mapIdx (i + 1, dst + coord * Vector.sub (outStrides, i)) end
            val dst = mapIdx (0, 0)
          in
            RealArray.update (outArr, dst, RealArray.sub (outArr, dst) + RealVector.sub (counts, flat));
            cellLp (flat + 1)
          end
      val () = cellLp 0
    in
      Table {dims = outDims, strides = outStrides, counts = RealArray.vector outArr}
    end

  (* ---- Deming-Stephan IPF Log-Linear Models (`G11`) ---- *)

  fun loglin {
    limits : StatsLimits.t,
    table = tbl as Table t,
    margins : int list list,
    maxIter : int,
    tol : real
  } : loglin_result =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val k = Vector.length (#dims t)
        val nCells = RealVector.length (#counts t)
        val () =
          if List.null margins then
            StatsError.fail (StatsError.InvalidConfig, "Contingency.loglin: margins must be non-empty")
          else if nCells > #maxSamples limits then
            StatsError.fail (StatsError.LimitExceeded, "Contingency.loglin: table cells exceed maxSamples")
          else if maxIter < 1 orelse maxIter > #maxIter limits then
            StatsError.fail (StatsError.InvalidConfig, "Contingency.loglin: maxIter out of range")
          else if not (Real.isFinite tol) orelse tol <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "Contingency.loglin: tol must be > 0")
          else if k > 20 then
            StatsError.fail (StatsError.LimitExceeded, "Contingency.loglin: table rank > 20 exceeds df bitmask limit")
          else ()
        (* Canonicalize each margin clique to a sorted deduplicated axis list + bitmask *)
        fun canonClique (cl : int list) : int list * Word.word =
          let
            val () =
              if List.null cl then
                StatsError.fail (StatsError.InvalidConfig, "Contingency.loglin: empty margin clique")
              else ()
            val arr = Array.fromList cl
            val () = ArraySort.sortInPlace Int.compare arr
            val len = Array.length arr
            fun uniq (i, prevOpt, acc, mask) =
              if i >= len then (List.rev acc, mask)
              else
                let val a = Array.sub (arr, i)
                in
                  if a < 0 orelse a >= k then
                    StatsError.fail (StatsError.InvalidInput, "Contingency.loglin: margin axis out of bounds")
                  else
                    case prevOpt of
                      SOME p => if a = p then uniq (i + 1, prevOpt, acc, mask)
                                else uniq (i + 1, SOME a, a :: acc, Word.orb (mask, Word.<< (0w1, Word.fromInt a)))
                    | NONE => uniq (i + 1, SOME a, a :: acc, Word.orb (mask, Word.<< (0w1, Word.fromInt a)))
                end
          in uniq (0, NONE, [], 0w0) end
        val cliques = Vector.fromList (List.map canonClique margins)
        val nCliques = Vector.length cliques

        (* Exact degrees of freedom: sum_{S subset some clique} prod_{a in S} (d_a - 1) *)
        val nSubsets = Word.toInt (Word.<< (0w1, Word.fromInt k))
        val modelParams =
          let
            fun subLp (s, acc) =
              if s >= nSubsets then acc
              else
                let
                  val sW = Word.fromInt s
                  fun inSomeClique c =
                    if c >= nCliques then false
                    else if Word.andb (sW, #2 (Vector.sub (cliques, c))) = sW then true
                    else inSomeClique (c + 1)
                in
                  if inSomeClique 0 then
                    let
                      fun prodDf (a, p) =
                        if a >= k then p
                        else if Word.andb (sW, Word.<< (0w1, Word.fromInt a)) <> 0w0 then
                          prodDf (a + 1, p * (Vector.sub (#dims t, a) - 1))
                        else prodDf (a + 1, p)
                    in subLp (s + 1, acc + prodDf (0, 1)) end
                  else subLp (s + 1, acc)
                end
          in subLp (0, 0) end
        val df = Int.max (0, nCells - modelParams)

        (* Precompute cell -> marginal cell mapping and observed marginal counts for each clique *)
        val cliqueSpecs = Vector.tabulate (nCliques, fn c =>
          let
            val axes = #1 (Vector.sub (cliques, c))
            val axesV = Vector.fromList axes
            val m = Vector.length axesV
            val mDims = Vector.tabulate (m, fn i => Vector.sub (#dims t, Vector.sub (axesV, i)))
            val (mStrides, mTot) = computeStrides mDims
            val cellMap = Vector.tabulate (nCells, fn flat =>
              let
                fun lp (i, dst) =
                  if i >= m then dst
                  else
                    let
                      val ax = Vector.sub (axesV, i)
                      val coord = (flat div Vector.sub (#strides t, ax)) mod Vector.sub (#dims t, ax)
                    in lp (i + 1, dst + coord * Vector.sub (mStrides, i)) end
              in lp (0, 0) end)
            val obsMarg = RealArray.array (mTot, 0.0)
            val () =
              let
                fun lp flat =
                  if flat >= nCells then ()
                  else
                    let val d = Vector.sub (cellMap, flat)
                    in RealArray.update (obsMarg, d, RealArray.sub (obsMarg, d) + RealVector.sub (#counts t, flat)); lp (flat + 1) end
              in lp 0 end
          in (mTot, cellMap, RealArray.vector obsMarg) end)

        (* Deming-Stephan IPF iterations *)
        val fitArr = RealArray.array (nCells, 1.0)
        fun ipfLoop (it : int) : int * real * bool =
          let
            fun sweep (c : int, maxDiff : real) : real =
              if c >= nCliques then maxDiff
              else
                let
                  val (mTot, cellMap, obsMarg) = Vector.sub (cliqueSpecs, c)
                  val curMarg = RealArray.array (mTot, 0.0)
                  val () =
                    let
                      fun lp flat =
                        if flat >= nCells then ()
                        else
                          let val d = Vector.sub (cellMap, flat)
                          in RealArray.update (curMarg, d, RealArray.sub (curMarg, d) + RealArray.sub (fitArr, flat)); lp (flat + 1) end
                    in lp 0 end
                  val md =
                    let
                      fun lp (d, mx) =
                        if d >= mTot then mx
                        else lp (d + 1, Real.max (mx, Real.abs (RealVector.sub (obsMarg, d) - RealArray.sub (curMarg, d))))
                    in lp (0, maxDiff) end
                  val () =
                    let
                      fun lp flat =
                        if flat >= nCells then ()
                        else
                          let
                            val d = Vector.sub (cellMap, flat)
                            val oVal = RealVector.sub (obsMarg, d)
                            val fVal = RealArray.sub (curMarg, d)
                          in
                            if oVal <= 0.0 then RealArray.update (fitArr, flat, 0.0)
                            else if fVal > 1.0e~300 then
                              RealArray.update (fitArr, flat, RealArray.sub (fitArr, flat) * (oVal / fVal))
                            else ();
                            lp (flat + 1)
                          end
                    in lp 0 end
                in sweep (c + 1, md) end
            val md = sweep (0, 0.0)
          in
            if md <= tol then (it + 1, md, true)
            else if it + 1 >= maxIter then (it + 1, md, false)
            else ipfLoop (it + 1)
          end
        val (iters, maxDiff, conv) = ipfLoop 0
        val fitVec = RealArray.vector fitArr
        val (lrt, pearson) =
          let
            fun lp (i, g2, x2) =
              if i >= nCells then (Real.max (0.0, 2.0 * g2), Real.max (0.0, x2))
              else
                let
                  val obs = RealVector.sub (#counts t, i)
                  val fit = RealVector.sub (fitVec, i)
                  val gTerm = if obs > 0.0 andalso fit > 1.0e~300 then obs * Math.ln (obs / fit) else 0.0
                  val xTerm = if fit > 1.0e~300 then (obs - fit) * (obs - fit) / fit else 0.0
                in lp (i + 1, g2 + gTerm, x2 + xTerm) end
          in lp (0, 0.0, 0.0) end
        val (lrtP, pearsonP) =
          if df <= 0 then (1.0, 1.0)
          else
            let val chi = Dist.ChiSquare {df = Real.fromInt df}
            in (clampProb (Dist.sf chi lrt), clampProb (Dist.sf chi pearson)) end
      in
        {
          fitted = Table {dims = #dims t, strides = #strides t, counts = fitVec},
          lrt = lrt,
          pearson = pearson,
          df = df,
          lrtPValue = lrtP,
          pearsonPValue = pearsonP,
          iterations = iters,
          maxMarginDiff = maxDiff,
          converged = conv
        }
      end)

  (* ---- Binary & Ordered Latent-Variable Probit Models (`G11`) ---- *)

  fun phiPdf (z : real) : real =
    if Real.abs z > 38.0 then 0.0 else invSqrt2Pi * Math.exp (~0.5 * z * z)

  fun fitProbit {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real}
      : probit_fit =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val (n, p) =
          case Tensor.shape x of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Contingency.fitProbit: x must be 2-D [n, p]")
        val () =
          if n <= p orelse p < 1 then
            StatsError.fail (StatsError.InsufficientData, "Contingency.fitProbit: requires n > p >= 1")
          else if n > #maxSamples limits orelse p > #maxFeatures limits then
            StatsError.fail (StatsError.LimitExceeded, "Contingency.fitProbit: dimensions exceed limits")
          else if maxIter < 1 orelse maxIter > #maxIter limits orelse not (Real.isFinite tol) orelse tol <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "Contingency.fitProbit: invalid maxIter or tol")
          else ()
        val () =
          case Tensor.shape y of
            [ny] => if ny = n then () else StatsError.fail (StatsError.ShapeMismatch, "Contingency.fitProbit: y length <> n")
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Contingency.fitProbit: y must be 1-D")
        val xRv = Tensor.toRealVector (Tensor.contiguous x)
        val () =
          if RealVector.all Real.isFinite xRv then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Contingency.fitProbit: non-finite x")
        val yVec = Tensor.toVector (Tensor.contiguous y)
        val yBin = RealVector.tabulate (n, fn i =>
          let val v = Int64.toInt (Vector.sub (yVec, i))
          in
            if v = 0 then 0.0
            else if v = 1 then 1.0
            else StatsError.fail (StatsError.InvalidInput, "Contingency.fitProbit: y must be binary 0 or 1")
          end)
        val nOnes = RealVector.foldl (op +) 0.0 yBin
        val pNull = Real.max (1.0e~12, Real.min (1.0 - 1.0e~12, nOnes / Real.fromInt n))
        val nullLl = nOnes * Math.ln pNull + (Real.fromInt n - nOnes) * Math.ln (1.0 - pNull)

        fun evalModel (beta : RealVector.vector) : real * RealVector.vector * Tensor.f64 =
          let
            val gArr = RealArray.array (p, 0.0)
            val hArr = RealArray.array (p * p, 0.0)
            fun iLp (i, ll) =
              if i >= n then ll
              else
                let
                  fun dot (j, s) =
                    if j >= p then s else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (beta, j))
                  val eta = dot (0, 0.0)
                  val yi = RealVector.sub (yBin, i)
                  val logP = Special.logNdtr eta
                  val logQ = Special.logNdtr (~eta)
                  val pr = Real.max (1.0e~15, Real.min (1.0 - 1.0e~15, Dist.cdf stdNormal eta))
                  val d = phiPdf eta
                  val scoreW =
                    if yi > 0.5 then d / pr else ~(d / (1.0 - pr))
                  val infoW = (d * d) / (pr * (1.0 - pr))
                  fun jLp j =
                    if j >= p then ()
                    else
                      let
                        val xij = RealVector.sub (xRv, i * p + j)
                        val () = RealArray.update (gArr, j, RealArray.sub (gArr, j) + scoreW * xij)
                        fun lLp l =
                          if l > j then ()
                          else (
                            RealArray.update (hArr, j * p + l, RealArray.sub (hArr, j * p + l) + infoW * xij * RealVector.sub (xRv, i * p + l));
                            lLp (l + 1)
                          )
                      in lLp 0; jLp (j + 1) end
                  val () = jLp 0
                  val llTerm = if yi > 0.5 then logP else logQ
                in iLp (i + 1, ll + llTerm) end
            val ll = iLp (0, 0.0)
            fun symJ j =
              if j >= p then ()
              else
                let fun symL l = if l > j then () else (RealArray.update (hArr, l * p + j, RealArray.sub (hArr, j * p + l)); symL (l + 1))
                in symL 0; symJ (j + 1) end
            val () = symJ 0
          in (ll, RealArray.vector gArr, Tensor.fromRealVector ([p, p], RealArray.vector hArr)) end

        (* Fisher scoring with step-halving *)
        fun irls (it : int, beta : RealVector.vector, ll : real) =
          let
            val (_, gVec, infoMat) = evalModel beta
            val stepT =
              let val ch = Lapack.cholesky {uplo = Lapack.Lower} infoMat
              in Lapack.choleskySolve {uplo = Lapack.Lower} (ch, Tensor.fromRealVector ([p], gVec)) end
              handle TensorError.TensorError _ =>
                let val reg = Tensor.mul (Tensor.identity TensorDtype.f64 p, Tensor.scalar TensorDtype.f64 1.0e~8)
                in Lapack.solve (Tensor.add (infoMat, reg), Tensor.fromRealVector ([p], gVec)) end
            val stepRv = Tensor.toRealVector (Tensor.contiguous stepT)
            val maxStep = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 stepRv
          in
            if maxStep <= tol then (beta, ll, infoMat, it, true)
            else if it >= maxIter then (beta, ll, infoMat, it, false)
            else
              let
                fun ls (alpha : real, k : int) =
                  let
                    val bNew = RealVector.tabulate (p, fn j => RealVector.sub (beta, j) + alpha * RealVector.sub (stepRv, j))
                    val (llNew, _, _) = evalModel bNew
                  in
                    if llNew >= ll - 1.0e~12 orelse k >= 15 then (bNew, llNew)
                    else ls (0.5 * alpha, k + 1)
                  end
                val (bNext, llNext) = ls (1.0, 0)
              in irls (it + 1, bNext, llNext) end
          end

        val b0 = RealVector.tabulate (p, fn _ => 0.0)
        val (ll0, _, _) = evalModel b0
        val (bHat, llHat, infoFin, iters, conv) = irls (0, b0, ll0)
        val cov =
          let val ch = Lapack.cholesky {uplo = Lapack.Lower} infoFin
          in Lapack.choleskyInv {uplo = Lapack.Lower} ch end
          handle TensorError.TensorError _ =>
            Lapack.inv (Tensor.add (infoFin, Tensor.mul (Tensor.identity TensorDtype.f64 p, Tensor.scalar TensorDtype.f64 1.0e~8)))
        val covRv = Tensor.toRealVector (Tensor.contiguous cov)
        val seRv = RealVector.tabulate (p, fn j => Math.sqrt (Real.max (0.0, RealVector.sub (covRv, j * p + j))))
        val zRv = RealVector.tabulate (p, fn j =>
          let val s = RealVector.sub (seRv, j) in if s <= 1.0e~30 then 0.0 else RealVector.sub (bHat, j) / s end)
        val pRv = RealVector.tabulate (p, fn j => clampProb (2.0 * Dist.sf stdNormal (Real.abs (RealVector.sub (zRv, j)))))
        val fitProbs = RealVector.tabulate (n, fn i =>
          let fun dot (j, s) = if j >= p then s else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (bHat, j))
          in Dist.cdf stdNormal (dot (0, 0.0)) end)
        val rP = Real.fromInt p
        val rN = Real.fromInt n
      in
        {
          coef = Tensor.fromRealVector ([p], bHat),
          se = Tensor.fromRealVector ([p], seRv),
          zStats = Tensor.fromRealVector ([p], zRv),
          pValues = Tensor.fromRealVector ([p], pRv),
          fittedProbs = Tensor.fromRealVector ([n], fitProbs),
          logLik = llHat,
          nullLogLik = nullLl,
          deviance = ~2.0 * llHat,
          aic = 2.0 * rP - 2.0 * llHat,
          bic = rP * Math.ln rN - 2.0 * llHat,
          iterations = iters,
          converged = conv
        }
      end)

  fun fitOrderedProbit {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real}
      : ordered_probit_fit =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val (n, p) =
          case Tensor.shape x of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Contingency.fitOrderedProbit: x must be 2-D [n, p]")
        val () =
          if n <= p + 2 orelse p < 1 then
            StatsError.fail (StatsError.InsufficientData, "Contingency.fitOrderedProbit: insufficient observations")
          else if n > #maxSamples limits orelse p > #maxFeatures limits then
            StatsError.fail (StatsError.LimitExceeded, "Contingency.fitOrderedProbit: dimensions exceed limits")
          else if maxIter < 1 orelse maxIter > #maxIter limits orelse not (Real.isFinite tol) orelse tol <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "Contingency.fitOrderedProbit: invalid maxIter or tol")
          else ()
        val () =
          case Tensor.shape y of
            [ny] => if ny = n then () else StatsError.fail (StatsError.ShapeMismatch, "Contingency.fitOrderedProbit: y length <> n")
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Contingency.fitOrderedProbit: y must be 1-D")
        val xRv = Tensor.toRealVector (Tensor.contiguous x)
        val () =
          if RealVector.all Real.isFinite xRv then ()
          else StatsError.fail (StatsError.NonFiniteInput, "Contingency.fitOrderedProbit: non-finite x")
        val yVec = Tensor.toVector (Tensor.contiguous y)
        val yInt = Vector.tabulate (n, fn i => Int64.toInt (Vector.sub (yVec, i)))
        val maxY = Vector.foldl Int.max ~1 yInt
        val minY = Vector.foldl Int.min 1000000 yInt
        val kCls = maxY + 1
        val () =
          if minY < 0 orelse kCls < 3 then
            StatsError.fail (StatsError.InvalidInput,
              "Contingency.fitOrderedProbit: y must contain integer class codes in 0..K-1 with K >= 3")
          else ()
        val nCuts = kCls - 1
        val nPar = p + nCuts
        (* Unconstrained parameterization: theta[0..p-1] = beta,
           theta[p] = alpha_0, theta[p + m] = ln(alpha_m - alpha_{m-1}) for m = 1..nCuts-1. *)
        fun unpackCuts (theta : RealVector.vector) : RealVector.vector =
          let
            val arr = RealArray.array (nCuts, 0.0)
            val a0 = RealVector.sub (theta, p)
            val () = RealArray.update (arr, 0, a0)
            fun lp m =
              if m >= nCuts then ()
              else
                let val gap = Math.exp (Real.min (30.0, Real.max (~30.0, RealVector.sub (theta, p + m))))
                in RealArray.update (arr, m, RealArray.sub (arr, m - 1) + gap); lp (m + 1) end
            val () = lp 1
          in RealArray.vector arr end

        fun negLogLik (theta : RealVector.vector) : real =
          let
            val cuts = unpackCuts theta
            fun iLp (i, ll) =
              if i >= n then ~ll
              else
                let
                  fun dot (j, s) =
                    if j >= p then s else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (theta, j))
                  val eta = dot (0, 0.0)
                  val cls = Vector.sub (yInt, i)
                  val lp =
                    if cls = 0 then Special.logNdtr (RealVector.sub (cuts, 0) - eta)
                    else if cls = kCls - 1 then Special.logNdtr (eta - RealVector.sub (cuts, nCuts - 1))
                    else
                      let
                        val hi = Dist.cdf stdNormal (RealVector.sub (cuts, cls) - eta)
                        val lo = Dist.cdf stdNormal (RealVector.sub (cuts, cls - 1) - eta)
                      in Math.ln (Real.max (1.0e~300, hi - lo)) end
                in iLp (i + 1, ll + lp) end
          in iLp (0, 0.0) end

        fun fdGrad (f : RealVector.vector -> real) (v : RealVector.vector) : RealVector.vector =
          RealVector.tabulate (nPar, fn idx =>
            let
              val vj = RealVector.sub (v, idx)
              val h = 1.0e~6 * Real.max (1.0, Real.abs vj)
              val vp = RealVector.tabulate (nPar, fn k => if k = idx then vj + h else RealVector.sub (v, k))
              val vm = RealVector.tabulate (nPar, fn k => if k = idx then vj - h else RealVector.sub (v, k))
            in (f vp - f vm) / (2.0 * h) end)

        (* Initialize thresholds from empirical cumulative proportions *)
        val clsCounts = Array.array (kCls, 0)
        val () = Vector.app (fn c => Array.update (clsCounts, c, Array.sub (clsCounts, c) + 1)) yInt
        val initTheta =
          let
            val arr = RealArray.array (nPar, 0.0)
            fun setCuts (m, cum, prevA) =
              if m >= nCuts then ()
              else
                let
                  val cum' = cum + Array.sub (clsCounts, m)
                  val pr = Real.max (0.01, Real.min (0.99, Real.fromInt cum' / Real.fromInt n))
                  val a = Dist.quantile stdNormal pr
                in
                  if m = 0 then (RealArray.update (arr, p, a); setCuts (1, cum', a))
                  else
                    let val gap = Real.max (0.05, a - prevA)
                    in RealArray.update (arr, p + m, Math.ln gap); setCuts (m + 1, cum', prevA + gap) end
                end
            val () = setCuts (0, 0, 0.0)
          in RealArray.vector arr end

        (* Analytical gradient of negative log-likelihood in unconstrained (beta, a0, log-gaps) coordinates *)
        fun analGrad (theta : RealVector.vector) : RealVector.vector =
          let
            val cuts = unpackCuts theta
            val gBeta = RealArray.array (p, 0.0)
            val gCut = RealArray.array (nCuts, 0.0)
            fun invMillsRight z =
              if z > 8.0 then z + 1.0 / (z + 2.0 / z)
              else phiPdf z / Real.max (1.0e~300, Dist.sf stdNormal z)
            fun invMillsLeft z =
              if z < ~8.0 then ~z - 1.0 / (~z + 2.0 / (~z))
              else phiPdf z / Real.max (1.0e~300, Dist.cdf stdNormal z)
            fun iLp i =
              if i >= n then ()
              else
                let
                  fun dot (j, s) =
                    if j >= p then s else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (theta, j))
                  val eta = dot (0, 0.0)
                  val cls = Vector.sub (yInt, i)
                  val dEta =
                    if cls = 0 then
                      let
                        val z0 = RealVector.sub (cuts, 0) - eta
                        val r = invMillsLeft z0
                      in
                        RealArray.update (gCut, 0, RealArray.sub (gCut, 0) - r);
                        r
                      end
                    else if cls = kCls - 1 then
                      let
                        val zL = RealVector.sub (cuts, nCuts - 1) - eta
                        val r = invMillsRight zL
                      in
                        RealArray.update (gCut, nCuts - 1, RealArray.sub (gCut, nCuts - 1) + r);
                        ~r
                      end
                    else
                      let
                        val zHi = RealVector.sub (cuts, cls) - eta
                        val zLo = RealVector.sub (cuts, cls - 1) - eta
                        val pDiff = Real.max (1.0e~300, Dist.cdf stdNormal zHi - Dist.cdf stdNormal zLo)
                        val dHi = phiPdf zHi / pDiff
                        val dLo = phiPdf zLo / pDiff
                      in
                        RealArray.update (gCut, cls, RealArray.sub (gCut, cls) - dHi);
                        RealArray.update (gCut, cls - 1, RealArray.sub (gCut, cls - 1) + dLo);
                        dHi - dLo
                      end
                  fun jLp j =
                    if j >= p then ()
                    else (
                      RealArray.update (gBeta, j, RealArray.sub (gBeta, j) + dEta * RealVector.sub (xRv, i * p + j));
                      jLp (j + 1)
                    )
                in jLp 0; iLp (i + 1) end
            val () = iLp 0
            (* Chain rule from alpha_m to unconstrained (alpha_0, log-gap_1..log-gap_{nCuts-1}):
               alpha_m = alpha_0 + sum_{r=1..m} exp(theta_{p+r}) *)
            val gOut = RealArray.array (nPar, 0.0)
            val () =
              let fun jLp j = if j >= p then () else (RealArray.update (gOut, j, RealArray.sub (gBeta, j)); jLp (j + 1))
              in jLp 0 end
            val () =
              let
                fun revLp (m, suffixSum) =
                  if m < 0 then ()
                  else
                    let val s' = suffixSum + RealArray.sub (gCut, m)
                    in
                      if m = 0 then RealArray.update (gOut, p, s')
                      else
                        let val gap = Math.exp (Real.min (30.0, Real.max (~30.0, RealVector.sub (theta, p + m))))
                        in RealArray.update (gOut, p + m, s' * gap) end;
                      revLp (m - 1, s')
                    end
              in revLp (nCuts - 1, 0.0) end
          in RealArray.vector gOut end

        val opt = Optimize.lbfgs {
          objective = negLogLik,
          grad = analGrad,
          initial = initTheta,
          historySize = Int.min (15, nPar + 2),
          gradTol = tol,
          stepTol = 1.0e~12,
          maxIter = maxIter
        }
        val thHat = #params opt
        val betaHat = RealVector.tabulate (p, fn j => RealVector.sub (thHat, j))
        val cutsHat = unpackCuts thHat
        val llHat = ~(#objective opt)

        (* Observed Hessian in direct (beta, alpha) coordinates for exact SEs *)
        fun negLlDirect (v : RealVector.vector) : real =
          let
            fun iLp (i, ll) =
              if i >= n then ~ll
              else
                let
                  fun dot (j, s) =
                    if j >= p then s else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (v, j))
                  val eta = dot (0, 0.0)
                  val cls = Vector.sub (yInt, i)
                  val lp =
                    if cls = 0 then Special.logNdtr (RealVector.sub (v, p) - eta)
                    else if cls = kCls - 1 then Special.logNdtr (eta - RealVector.sub (v, p + nCuts - 1))
                    else
                      let
                        val hi = Dist.cdf stdNormal (RealVector.sub (v, p + cls) - eta)
                        val lo = Dist.cdf stdNormal (RealVector.sub (v, p + cls - 1) - eta)
                      in Math.ln (Real.max (1.0e~300, hi - lo)) end
                in iLp (i + 1, ll + lp) end
          in iLp (0, 0.0) end
        val directVec = RealVector.tabulate (nPar, fn idx =>
          if idx < p then RealVector.sub (betaHat, idx) else RealVector.sub (cutsHat, idx - p))
        val hessArr = RealArray.array (nPar * nPar, 0.0)
        val () =
          let
            val epsH = 1.0e~4
            val g0 = fdGrad negLlDirect directVec
            fun colLp j =
              if j >= nPar then ()
              else
                let
                  val vj = RealVector.sub (directVec, j)
                  val hj = epsH * Real.max (1.0, Real.abs vj)
                  val vp = RealVector.tabulate (nPar, fn idx => if idx = j then vj + hj else RealVector.sub (directVec, idx))
                  val gp = fdGrad negLlDirect vp
                  fun rowLp i =
                    if i >= nPar then ()
                    else (RealArray.update (hessArr, i * nPar + j, (RealVector.sub (gp, i) - RealVector.sub (g0, i)) / hj); rowLp (i + 1))
                in rowLp 0; colLp (j + 1) end
            val () = colLp 0
            fun symA a =
              if a >= nPar then ()
              else
                let fun symB b =
                  if b > a then ()
                  else
                    let val avg = 0.5 * (RealArray.sub (hessArr, a * nPar + b) + RealArray.sub (hessArr, b * nPar + a))
                    in RealArray.update (hessArr, a * nPar + b, avg); RealArray.update (hessArr, b * nPar + a, avg); symB (b + 1) end
                in symB 0; symA (a + 1) end
          in symA 0 end
        val hessMat = Tensor.fromRealVector ([nPar, nPar], RealArray.vector hessArr)
        val cov =
          let val ch = Lapack.cholesky {uplo = Lapack.Lower} hessMat
          in Lapack.choleskyInv {uplo = Lapack.Lower} ch end
          handle TensorError.TensorError _ =>
            Lapack.inv (Tensor.add (hessMat, Tensor.mul (Tensor.identity TensorDtype.f64 nPar, Tensor.scalar TensorDtype.f64 1.0e~6)))
        val covRv = Tensor.toRealVector (Tensor.contiguous cov)
        val slopeSe = RealVector.tabulate (p, fn j => Math.sqrt (Real.max (0.0, RealVector.sub (covRv, j * nPar + j))))
        val threshSe = RealVector.tabulate (nCuts, fn m => Math.sqrt (Real.max (0.0, RealVector.sub (covRv, (p + m) * nPar + (p + m)))))
        val probsArr = RealArray.array (n * kCls, 0.0)
        val () =
          let
            fun iLp i =
              if i >= n then ()
              else
                let
                  fun dot (j, s) =
                    if j >= p then s else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (betaHat, j))
                  val eta = dot (0, 0.0)
                  fun cLp c =
                    if c >= kCls then ()
                    else
                      let
                        val hi = if c = kCls - 1 then 1.0 else Dist.cdf stdNormal (RealVector.sub (cutsHat, c) - eta)
                        val lo = if c = 0 then 0.0 else Dist.cdf stdNormal (RealVector.sub (cutsHat, c - 1) - eta)
                      in RealArray.update (probsArr, i * kCls + c, Real.max (0.0, hi - lo)); cLp (c + 1) end
                in cLp 0; iLp (i + 1) end
          in iLp 0 end
        val rPar = Real.fromInt nPar
        val rN = Real.fromInt n
      in
        {
          slopes = Tensor.fromRealVector ([p], betaHat),
          thresholds = Tensor.fromRealVector ([nCuts], cutsHat),
          slopeSe = Tensor.fromRealVector ([p], slopeSe),
          thresholdSe = Tensor.fromRealVector ([nCuts], threshSe),
          fittedProbs = Tensor.fromRealVector ([n, kCls], RealArray.vector probsArr),
          logLik = llHat,
          aic = 2.0 * rPar - 2.0 * llHat,
          bic = rPar * Math.ln rN - 2.0 * llHat,
          nClasses = kCls,
          iterations = #iterations opt,
          converged = #converged opt
        }
      end)
end
