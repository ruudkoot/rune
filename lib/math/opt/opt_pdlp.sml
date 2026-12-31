(* Matrix-free first-order Primal-Dual Hybrid Gradient (PDLP) solver for sparse
   linear programs and diagonal convex quadratic programs: alternating Ruiz
   L-infinity equilibration and Pock-Chambolle diagonal rescaling, Chambolle-Pock
   primal-dual steps with exact diagonal-QP and two-sided-bound proximal
   operators, adaptive / Malitsky-Pock / constant step-size rules, adaptive and
   fixed restarts with smoothed primal-weight updates, optional Halpern
   anchoring, L2 / LInf / componentwise termination norms, and certified Farkas
   and recession rays.

   Implements: OPT_PDLP *)
structure OptPdlp :> OPT_PDLP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype optimality_norm =
      L2
    | LInf
    | LInfComponentwise

  datatype step_rule =
      AdaptiveLinesearch
    | MalitskyPock
    | ConstantStep

  datatype restart_scheme =
      AdaptiveRestart
    | FixedFrequency of int
    | NoRestart

  type problem = {
    sense : sense,
    q : RealVector.vector option,
    c : RealVector.vector,
    objOffset : real,
    a : SparseMat.f64,
    rowLower : RealVector.vector,
    rowUpper : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector
  }

  type options = {
    norm : optimality_norm,
    epsPrimalAbs : real,
    epsPrimalRel : real,
    epsDualAbs : real,
    epsDualRel : real,
    epsGapAbs : real,
    epsGapRel : real,
    epsPrimalInfeas : real,
    epsDualInfeas : real,
    stepRule : step_rule,
    restartScheme : restart_scheme,
    ruizIters : int,
    usePockChambolle : bool,
    pockChambolleAlpha : real,
    halpernWeight : real,
    maxIter : int,
    maxKktPasses : int,
    checkInterval : int,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    objVal : real,
    dualObjVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    reducedCosts : RealVector.vector,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    iterations : int,
    kktPasses : int,
    restarts : int,
    infeasibleRay : RealVector.vector option,
    unboundedRay : RealVector.vector option
  }

  val defaultOptions : options = {
    norm = L2,
    epsPrimalAbs = 1.0e~6,
    epsPrimalRel = 1.0e~6,
    epsDualAbs = 1.0e~6,
    epsDualRel = 1.0e~6,
    epsGapAbs = 1.0e~6,
    epsGapRel = 1.0e~6,
    epsPrimalInfeas = 1.0e~8,
    epsDualInfeas = 1.0e~8,
    stepRule = AdaptiveLinesearch,
    restartScheme = AdaptiveRestart,
    ruizIters = 10,
    usePockChambolle = true,
    pockChambolleAlpha = 1.0,
    halpernWeight = 0.0,
    maxIter = 10000,
    maxKktPasses = 25000,
    checkInterval = 64,
    limits = L.default
  }

  (* ================================================================
     1. Validation Helpers
     ================================================================ *)

  fun checkNonNegFinite (label : string, x : real) : unit =
    if Real.isFinite x andalso x >= 0.0 then ()
    else E.fail (E.InvalidConfig, label ^ " must be finite and non-negative")

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
      val () = checkNonNegFinite ("epsPrimalAbs", #epsPrimalAbs opts)
      val () = checkNonNegFinite ("epsPrimalRel", #epsPrimalRel opts)
      val () = checkNonNegFinite ("epsDualAbs", #epsDualAbs opts)
      val () = checkNonNegFinite ("epsDualRel", #epsDualRel opts)
      val () = checkNonNegFinite ("epsGapAbs", #epsGapAbs opts)
      val () = checkNonNegFinite ("epsGapRel", #epsGapRel opts)
      val () = checkNonNegFinite ("epsPrimalInfeas", #epsPrimalInfeas opts)
      val () = checkNonNegFinite ("epsDualInfeas", #epsDualInfeas opts)
      val alpha = #pockChambolleAlpha opts
      val hw = #halpernWeight opts
      val () =
        if #ruizIters opts < 0 then
          E.fail (E.InvalidConfig, "ruizIters must be non-negative")
        else if not (Real.isFinite alpha) orelse alpha < 0.0 orelse alpha > 2.0 then
          E.fail (E.InvalidConfig, "pockChambolleAlpha must lie in [0.0, 2.0]")
        else if not (Real.isFinite hw) orelse hw < 0.0 orelse hw > 1.0 then
          E.fail (E.InvalidConfig, "halpernWeight must lie in [0.0, 1.0]")
        else if #maxIter opts <= 0 then
          E.fail (E.InvalidConfig, "maxIter must be positive")
        else if #maxKktPasses opts <= 0 then
          E.fail (E.InvalidConfig, "maxKktPasses must be positive")
        else if #checkInterval opts <= 0 then
          E.fail (E.InvalidConfig, "checkInterval must be positive")
        else ()
      val () =
        case #restartScheme opts of
          FixedFrequency freq =>
            if freq <= 0 then
              E.fail (E.InvalidConfig, "FixedFrequency period must be positive")
            else ()
        | AdaptiveRestart => ()
        | NoRestart => ()
    in
      ()
    end

  fun checkOrderedBounds (label : string, lo : RealVector.vector, hi : RealVector.vector, len : int) : unit =
    let
      fun loop i =
        if i >= len then ()
        else if RealVector.sub (lo, i) > RealVector.sub (hi, i) then
          E.fail (E.InvalidModel,
            label ^ " lower bound exceeds upper bound at index " ^ Int.toString i)
        else loop (i + 1)
    in
      loop 0
    end

  fun validateProblem (lim : L.t, prob : problem) : int * int * bool =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val nnz = SparseMat.nnz (#a prob)
      val () =
        if n > #maxVars lim then
          E.fail (E.LimitExceeded, "number of variables " ^ Int.toString n ^ " exceeds maxVars")
        else if m > #maxCons lim then
          E.fail (E.LimitExceeded, "number of constraints " ^ Int.toString m ^ " exceeds maxCons")
        else if nnz > #maxNnz lim then
          E.fail (E.LimitExceeded, "number of nonzeros " ^ Int.toString nnz ^ " exceeds maxNnz")
        else ()
      val () =
        if RealVector.length (#c prob) <> n then
          E.fail (E.ShapeMismatch, "objective vector c length does not match cols(A)")
        else ()
      val () = C.checkFinite ("objOffset", #objOffset prob)
      val () = C.checkFiniteVec ("c", #c prob)
      val () = C.checkFiniteSparse ("A", #a prob)
      val () = C.checkBoundVecs ("row", #rowLower prob, #rowUpper prob, m)
      val () = C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n)
      val () = checkOrderedBounds ("row", #rowLower prob, #rowUpper prob, m)
      val () = checkOrderedBounds ("col", #colLower prob, #colUpper prob, n)
      val isMax = (#sense prob = Maximize)
      val hasQ =
        case #q prob of
          NONE => false
        | SOME qv =>
            let
              val () =
                if RealVector.length qv <> n then
                  E.fail (E.ShapeMismatch, "quadratic diagonal q length does not match cols(A)")
                else ()
              val () = C.checkFiniteVec ("q", qv)
              fun checkQ (j, anyPos) =
                if j >= n then anyPos
                else
                  let
                    val qj = RealVector.sub (qv, j)
                    val qMinJ = if isMax then ~qj else qj
                  in
                    if qMinJ < 0.0 then
                      E.fail (E.NonConvexProblem,
                        "diagonal quadratic term must be convex at index " ^ Int.toString j)
                    else checkQ (j + 1, anyPos orelse qMinJ > 0.0)
                  end
            in
              checkQ (0, false)
            end
    in
      (m, n, hasQ)
    end

  fun validateStart (m : int, n : int, {x0, y0} : {x0 : RealVector.vector, y0 : RealVector.vector}) : unit =
    let
      val () =
        if RealVector.length x0 <> n then
          E.fail (E.ShapeMismatch, "initial primal vector x0 length does not match cols(A)")
        else if RealVector.length y0 <> m then
          E.fail (E.ShapeMismatch, "initial dual vector y0 length does not match rows(A)")
        else ()
      val () = C.checkFiniteVec ("x0", x0)
      val () = C.checkFiniteVec ("y0", y0)
    in
      ()
    end

  (* ================================================================
     2. Unboxed Matrix-Free Scratch & SpMV Helpers
     ================================================================ *)

  fun copyArrInPlace (src : RealArray.array, dst : RealArray.array) : unit =
    let
      val len = RealArray.length src
      fun loop i =
        if i >= len then ()
        else (RealArray.update (dst, i, RealArray.sub (src, i)); loop (i + 1))
    in
      loop 0
    end

  fun zeroArr (a : RealArray.array) : unit =
    let
      val len = RealArray.length a
      fun loop i =
        if i >= len then ()
        else (RealArray.update (a, i, 0.0); loop (i + 1))
    in
      loop 0
    end

  fun spmvCsr (m : int, rowPtr : int vector, colIdx : int vector,
               csrVals : RealArray.array, x : RealArray.array,
               out : RealArray.array) : unit =
    let
      fun rowLoop r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (rowPtr, r)
            val e = Vector.sub (rowPtr, r + 1)
            fun colLoop (p, acc) =
              if p >= e then acc
              else
                colLoop (p + 1,
                  acc + RealArray.sub (csrVals, p) * RealArray.sub (x, Vector.sub (colIdx, p)))
          in
            RealArray.update (out, r, colLoop (s, 0.0));
            rowLoop (r + 1)
          end
    in
      rowLoop 0
    end

  fun spmvCscT (n : int, colPtr : int vector, rowIdx : int vector,
                cscVals : RealArray.array, y : RealArray.array,
                out : RealArray.array) : unit =
    let
      fun colLoop c =
        if c >= n then ()
        else
          let
            val s = Vector.sub (colPtr, c)
            val e = Vector.sub (colPtr, c + 1)
            fun rowLoop (p, acc) =
              if p >= e then acc
              else
                rowLoop (p + 1,
                  acc + RealArray.sub (cscVals, p) * RealArray.sub (y, Vector.sub (rowIdx, p)))
          in
            RealArray.update (out, c, rowLoop (s, 0.0));
            colLoop (c + 1)
          end
    in
      colLoop 0
    end

  fun spmvCscTVec (n : int, colPtr : int vector, rowIdx : int vector,
                   cscVals : RealVector.vector, y : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (n, fn c =>
      let
        val s = Vector.sub (colPtr, c)
        val e = Vector.sub (colPtr, c + 1)
        fun rowLoop (p, acc) =
          if p >= e then acc
          else
            rowLoop (p + 1,
              acc + RealVector.sub (cscVals, p) * RealVector.sub (y, Vector.sub (rowIdx, p)))
      in
        rowLoop (s, 0.0)
      end)

  fun sqNorm2Arr (a : RealArray.array) : real =
    let
      val len = RealArray.length a
      fun loop (i, acc) =
        if i >= len then acc
        else
          let val v = RealArray.sub (a, i)
          in loop (i + 1, acc + v * v) end
    in
      loop (0, 0.0)
    end

  fun dist2Arr (a : RealArray.array, b : RealArray.array) : real =
    let
      val len = RealArray.length a
      fun maxLoop (i, mx) =
        if i >= len then mx
        else maxLoop (i + 1, Real.max (mx, Real.abs (RealArray.sub (a, i) - RealArray.sub (b, i))))
      val s = maxLoop (0, 0.0)
    in
      if Real.== (s, 0.0) then 0.0
      else if not (Real.isFinite s) then C.inf
      else
        let
          fun loop (i, acc) =
            if i >= len then s * Math.sqrt acc
            else
              let val d = (RealArray.sub (a, i) - RealArray.sub (b, i)) / s
              in loop (i + 1, acc + d * d) end
        in
          loop (0, 0.0)
        end
    end

  fun weightedAvgAdd (avg : RealArray.array, x : RealArray.array,
                      sumW : real, weight : real) : real =
    if weight <= 0.0 then sumW
    else
      let
        val newSum = sumW + weight
        val ratio = weight / newSum
        val len = RealArray.length avg
        fun loop i =
          if i >= len then ()
          else
            let
              val ai = RealArray.sub (avg, i)
              val xi = RealArray.sub (x, i)
            in
              RealArray.update (avg, i, ai + ratio * (xi - ai));
              loop (i + 1)
            end
      in
        loop 0;
        newSum
      end

  fun combineBound (lo : real, hi : real) : real =
    let
      val a = if Real.isFinite lo then Real.abs lo else 0.0
      val b = if Real.isFinite hi then Real.abs hi else 0.0
    in
      Real.max (a, b)
    end

  fun epsilonRatio (epsAbs : real, epsRel : real) : real =
    if Real.== (epsAbs, epsRel) then 1.0
    else if Real.== (epsRel, 0.0) then C.inf
    else epsAbs / epsRel

  fun powAbs (v : real, e : real) : real =
    let
      val av = Real.abs v
    in
      if Real.== (av, 0.0) then 0.0
      else if Real.== (e, 0.0) then 1.0
      else if Real.== (e, 1.0) then av
      else if Real.== (e, 2.0) then av * av
      else Math.pow (av, e)
    end

  (* ================================================================
     3. Degenerate / Trivial Closed-Form Cases (n = 0 or m = 0 or nnz = 0)
     ================================================================ *)

  fun solveZeroMatrixOrEmpty (prob : problem, m : int, n : int, hasQ : bool,
                              cMin : RealVector.vector, qMin : RealVector.vector,
                              offMin : real, sign : real) : solution =
    let
      val rL = #rowLower prob
      val rU = #rowUpper prob
      val cL = #colLower prob
      val cU = #colUpper prob

      (* Check if any constraint row is infeasible when A x = 0. *)
      fun findInfRow i =
        if i >= m then NONE
        else
          let
            val lo = RealVector.sub (rL, i)
            val hi = RealVector.sub (rU, i)
          in
            if Real.isFinite lo andalso lo > 0.0 then SOME (i, 1.0, lo)
            else if Real.isFinite hi andalso hi < 0.0 then SOME (i, ~1.0, ~hi)
            else findInfRow (i + 1)
          end
    in
      case findInfRow 0 of
        SOME (badI, dir, viol) =>
          let
            val ray = RealVector.tabulate (m, fn i => if i = badI then dir else 0.0)
            val x0 = RealVector.tabulate (n, fn j => C.clamp (RealVector.sub (cL, j), RealVector.sub (cU, j), 0.0))
            val zMin = RealVector.tabulate (n, fn j =>
              (if hasQ then RealVector.sub (qMin, j) * RealVector.sub (x0, j) else 0.0) + RealVector.sub (cMin, j))
            val zOut = if sign < 0.0 then RealVector.map (fn v => ~v) zMin else zMin
          in
            {status = Infeasible, objVal = 0.0, dualObjVal = 0.0,
             x = x0, y = C.zerosVec m, reducedCosts = zOut,
             primalRes = viol, dualRes = 0.0, dualityGap = 0.0,
             iterations = 0, kktPasses = 0, restarts = 0,
             infeasibleRay = SOME ray, unboundedRay = NONE}
          end
      | NONE =>
          let
            val xArr = RealArray.array (n, 0.0)
            val rayArr = RealArray.array (n, 0.0)
            fun solveCols (j, anyUnb) =
              if j >= n then anyUnb
              else
                let
                  val lo = RealVector.sub (cL, j)
                  val hi = RealVector.sub (cU, j)
                  val cj = RealVector.sub (cMin, j)
                  val qj = if hasQ then RealVector.sub (qMin, j) else 0.0
                in
                  if qj > 0.0 then
                    (RealArray.update (xArr, j, C.clamp (lo, hi, ~cj / qj));
                     solveCols (j + 1, anyUnb))
                  else if cj > 0.0 then
                    if Real.isFinite lo then
                      (RealArray.update (xArr, j, lo);
                       solveCols (j + 1, anyUnb))
                    else
                      (RealArray.update (xArr, j, C.clamp (lo, hi, 0.0));
                       RealArray.update (rayArr, j, ~1.0);
                       solveCols (j + 1, true))
                  else if cj < 0.0 then
                    if Real.isFinite hi then
                      (RealArray.update (xArr, j, hi);
                       solveCols (j + 1, anyUnb))
                    else
                      (RealArray.update (xArr, j, C.clamp (lo, hi, 0.0));
                       RealArray.update (rayArr, j, 1.0);
                       solveCols (j + 1, true))
                  else
                    (RealArray.update (xArr, j, C.clamp (lo, hi, 0.0));
                     solveCols (j + 1, anyUnb))
                end
            val isUnb = solveCols (0, false)
            val xVec = RealArray.vector xArr
            val zMin = RealVector.tabulate (n, fn j =>
              (if hasQ then RealVector.sub (qMin, j) * RealVector.sub (xVec, j) else 0.0) + RealVector.sub (cMin, j))
            val zOut = if sign < 0.0 then RealVector.map (fn v => ~v) zMin else zMin
            fun objLoop (j, qAcc, lAcc) =
              if j >= n then (qAcc, lAcc)
              else
                let
                  val xj = RealVector.sub (xVec, j)
                  val qj = if hasQ then RealVector.sub (qMin, j) else 0.0
                in
                  objLoop (j + 1, qAcc + 0.5 * qj * xj * xj, lAcc + RealVector.sub (cMin, j) * xj)
                end
            val (qVal, lVal) = objLoop (0, 0.0, 0.0)
            val objVal = sign * (qVal + lVal + offMin)
          in
            if isUnb then
              {status = Unbounded, objVal = objVal, dualObjVal = objVal,
               x = xVec, y = C.zerosVec m, reducedCosts = zOut,
               primalRes = 0.0, dualRes = 0.0, dualityGap = 0.0,
               iterations = 0, kktPasses = 0, restarts = 0,
               infeasibleRay = NONE, unboundedRay = SOME (RealArray.vector rayArr)}
            else
              {status = Optimal, objVal = objVal, dualObjVal = objVal,
               x = xVec, y = C.zerosVec m, reducedCosts = zOut,
               primalRes = 0.0, dualRes = 0.0, dualityGap = 0.0,
               iterations = 0, kktPasses = 0, restarts = 0,
               infeasibleRay = NONE, unboundedRay = NONE}
          end
    end

  (* ================================================================
     4. Power Iteration for Constant-Step Singular Value Upper Bound
     ================================================================ *)

  fun estimateNorm2 (m : int, n : int,
                     rowPtr : int vector, colIdx : int vector, csrVals : RealArray.array,
                     colPtr : int vector, rowIdx : int vector, cscVals : RealArray.array,
                     vBuf : RealArray.array, wBuf : RealArray.array,
                     vNextBuf : RealArray.array) : real =
    let
      (* Deterministic golden-angle initialization with mixed signs. *)
      fun initV j =
        if j >= n then ()
        else
          let
            val g = Math.cos (Real.fromInt (j + 1) * 2.399963229728653)
            val valJ = if Real.abs g < 0.05 then 0.5 else g
          in
            RealArray.update (vBuf, j, valJ);
            initV (j + 1)
          end
      val () = initV 0
      val initNorm = C.norm2Arr vBuf
      fun scaleArr (a : RealArray.array, len : int, inv : real) =
        let
          fun loop i =
            if i >= len then ()
            else (RealArray.update (a, i, RealArray.sub (a, i) * inv); loop (i + 1))
        in loop 0 end
      val () = if initNorm > 0.0 then scaleArr (vBuf, n, 1.0 / initNorm) else ()

      fun powerLoop (k : int, prevSv : real) : real =
        if k >= 60 then prevSv
        else
          let
            val () = spmvCsr (m, rowPtr, colIdx, csrVals, vBuf, wBuf)
            val () = spmvCscT (n, colPtr, rowIdx, cscVals, wBuf, vNextBuf)
            val lam = C.dotArr (vBuf, vNextBuf)
            val sv = if lam > 0.0 then Math.sqrt lam else 0.0
            val nrm = C.norm2Arr vNextBuf
          in
            if Real.== (nrm, 0.0) orelse not (Real.isFinite sv) then sv
            else
              let
                val () = copyArrInPlace (vNextBuf, vBuf)
                val () = scaleArr (vBuf, n, 1.0 / nrm)
              in
                if k >= 10 andalso sv > 0.0 andalso Real.abs (sv - prevSv) <= 1.0e~6 * sv then
                  sv
                else
                  powerLoop (k + 1, sv)
              end
          end

      val svEst = powerLoop (0, 0.0)
      val frob = C.norm2Arr csrVals
    in
      if svEst > 0.0 andalso Real.isFinite svEst then
        Real.min (svEst * 1.05, if frob > 0.0 then frob else svEst * 1.05)
      else frob
    end

  (* ================================================================
     5. Core PDLP Solver (`solveCore`)
     ================================================================ *)

  type eval_stats = {
    isOptimal : bool,
    pOk : bool,
    pObj : real,
    dObj : real,
    repPRes : real,
    repDRes : real,
    pL2 : real,
    dL2 : real,
    relGap : real,
    kktScore : real
  }

  datatype step_outcome =
      StepOk of {
        stepSize : real,
        ratioLastTwo : real,
        rejectedAdded : int,
        halfPassesAdded : int,
        sumWeightsX : real,
        sumWeightsY : real,
        forceStop : bool
      }
    | StepNumericalStop of {
        stepSize : real,
        rejectedAdded : int,
        halfPassesAdded : int,
        resetAvg : bool
      }

  fun solveCore (opts : options, startOpt : {x0 : RealVector.vector, y0 : RealVector.vector} option,
                 prob : problem) : solution =
    let
      val () = validateOptions opts
      val (m, n, hasQ) = validateProblem (#limits opts, prob)
      val () =
        case startOpt of
          NONE => ()
        | SOME st => validateStart (m, n, st)

      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val qMin =
        case #q prob of
          NONE => C.zerosVec n
        | SOME qv => if isMax then RealVector.map (fn v => ~v) qv else qv
      val offMin = sign * (#objOffset prob)
      val nnz = SparseMat.nnz (#a prob)
    in
      if n = 0 orelse m = 0 orelse nnz = 0 then
        solveZeroMatrixOrEmpty (prob, m, n, hasQ, cMin, qMin, offMin, sign)
      else
        let
          (* Extract canonical CSR and CSC once (100% matrix-free). *)
          val aCsr = SparseMat.toCsr (#a prob)
          val aCsc = SparseMat.toCsc (#a prob)
          val rowPtr = SparseMat.rowPtr aCsr
          val colIdx = SparseMat.colIdx aCsr
          val origCsrVals = SparseMat.valuesReal aCsr
          val colPtr = SparseMat.colPtr aCsc
          val rowIdx = SparseMat.rowIdx aCsc
          val origCscVals = SparseMat.valuesReal aCsc

          (* Check if all stored entries are numerically zero. *)
          val maxOrigA =
            let
              val len = RealVector.length origCsrVals
              fun loop (p, mx) =
                if p >= len then mx
                else loop (p + 1, Real.max (mx, Real.abs (RealVector.sub (origCsrVals, p))))
            in loop (0, 0.0) end
        in
          if Real.== (maxOrigA, 0.0) then
            solveZeroMatrixOrEmpty (prob, m, n, hasQ, cMin, qMin, offMin, sign)
          else
            let
              val rLOrig = #rowLower prob
              val rUOrig = #rowUpper prob
              val cLOrig = #colLower prob
              val cUOrig = #colUpper prob

              (* Original-problem bound norms for relative termination criteria. *)
              val (normBL2, normBLInf) =
                let
                  fun loop (i, sumSq, mx) =
                    if i >= m then (Math.sqrt sumSq, mx)
                    else
                      let val b = combineBound (RealVector.sub (rLOrig, i), RealVector.sub (rUOrig, i))
                      in loop (i + 1, sumSq + b * b, Real.max (mx, b)) end
                in loop (0, 0.0, 0.0) end

              val (normCL2, normCLInf) =
                let
                  fun loop (j, sumSq, mx) =
                    if j >= n then (Math.sqrt sumSq, mx)
                    else
                      let val cj = Real.abs (RealVector.sub (cMin, j))
                      in loop (j + 1, sumSq + cj * cj, Real.max (mx, cj)) end
                in loop (0, 0.0, 0.0) end

              val epsPAbs = #epsPrimalAbs opts
              val epsPRel = #epsPrimalRel opts
              val epsDAbs = #epsDualAbs opts
              val epsDRel = #epsDualRel opts
              val epsGAbs = #epsGapAbs opts
              val epsGRel = #epsGapRel opts
              val epsPInf = #epsPrimalInfeas opts
              val epsDInf = #epsDualInfeas opts
              val epsRatioP = epsilonRatio (epsPAbs, epsPRel)
              val epsRatioD = epsilonRatio (epsDAbs, epsDRel)
              val optNorm = #norm opts
              val stepRule = #stepRule opts
              val restartScheme = #restartScheme opts
              val halpernW = #halpernWeight opts
              val useHalpern = halpernW > 0.0
              val effectiveMaxIter = Int.min (#maxIter opts, #maxIter (#limits opts))
              val maxKktPasses = #maxKktPasses opts
              val checkInterval = #checkInterval opts

              (* ---- Ruiz L-infinity + Pock-Chambolle Diagonal Rescaling ---- *)
              val rowScale = RealArray.array (m, 1.0)
              val colScale = RealArray.array (n, 1.0)
              val tmpRow = RealArray.array (m, 0.0)
              val tmpCol = RealArray.array (n, 0.0)

              fun ruizPass iter =
                if iter >= #ruizIters opts then ()
                else
                  let
                    fun rowLoop r =
                      if r >= m then ()
                      else
                        let
                          val dr = RealArray.sub (rowScale, r)
                          val s = Vector.sub (rowPtr, r)
                          val e = Vector.sub (rowPtr, r + 1)
                          fun pLoop (p, mx) =
                            if p >= e then mx
                            else
                              let
                                val dc = RealArray.sub (colScale, Vector.sub (colIdx, p))
                                val av = Real.abs (dr * RealVector.sub (origCsrVals, p) * dc)
                              in pLoop (p + 1, Real.max (mx, av)) end
                        in
                          RealArray.update (tmpRow, r, pLoop (s, 0.0));
                          rowLoop (r + 1)
                        end
                    fun colLoop c =
                      if c >= n then ()
                      else
                        let
                          val dc = RealArray.sub (colScale, c)
                          val s = Vector.sub (colPtr, c)
                          val e = Vector.sub (colPtr, c + 1)
                          fun pLoop (p, mx) =
                            if p >= e then mx
                            else
                              let
                                val dr = RealArray.sub (rowScale, Vector.sub (rowIdx, p))
                                val av = Real.abs (dr * RealVector.sub (origCscVals, p) * dc)
                              in pLoop (p + 1, Real.max (mx, av)) end
                        in
                          RealArray.update (tmpCol, c, pLoop (s, 0.0));
                          colLoop (c + 1)
                        end
                    fun updRow r =
                      if r >= m then ()
                      else
                        let val v = RealArray.sub (tmpRow, r)
                        in
                          if v > 0.0 andalso Real.isFinite v then
                            RealArray.update (rowScale, r, RealArray.sub (rowScale, r) / Math.sqrt v)
                          else ();
                          updRow (r + 1)
                        end
                    fun updCol c =
                      if c >= n then ()
                      else
                        let val v = RealArray.sub (tmpCol, c)
                        in
                          if v > 0.0 andalso Real.isFinite v then
                            RealArray.update (colScale, c, RealArray.sub (colScale, c) / Math.sqrt v)
                          else ();
                          updCol (c + 1)
                        end
                  in
                    rowLoop 0;
                    colLoop 0;
                    updRow 0;
                    updCol 0;
                    ruizPass (iter + 1)
                  end
              val () = ruizPass 0

              val () =
                if #usePockChambolle opts then
                  let
                    val alpha = #pockChambolleAlpha opts
                    val rowExp = 2.0 - alpha
                    fun rowLoop r =
                      if r >= m then ()
                      else
                        let
                          val dr = RealArray.sub (rowScale, r)
                          val s = Vector.sub (rowPtr, r)
                          val e = Vector.sub (rowPtr, r + 1)
                          fun pLoop (p, acc) =
                            if p >= e then acc
                            else
                              let
                                val dc = RealArray.sub (colScale, Vector.sub (colIdx, p))
                                val v = dr * RealVector.sub (origCsrVals, p) * dc
                              in pLoop (p + 1, acc + powAbs (v, rowExp)) end
                        in
                          RealArray.update (tmpRow, r, pLoop (s, 0.0));
                          rowLoop (r + 1)
                        end
                    fun colLoop c =
                      if c >= n then ()
                      else
                        let
                          val dc = RealArray.sub (colScale, c)
                          val s = Vector.sub (colPtr, c)
                          val e = Vector.sub (colPtr, c + 1)
                          fun pLoop (p, acc) =
                            if p >= e then acc
                            else
                              let
                                val dr = RealArray.sub (rowScale, Vector.sub (rowIdx, p))
                                val v = dr * RealVector.sub (origCscVals, p) * dc
                              in pLoop (p + 1, acc + powAbs (v, alpha)) end
                        in
                          RealArray.update (tmpCol, c, pLoop (s, 0.0));
                          colLoop (c + 1)
                        end
                    fun updRow r =
                      if r >= m then ()
                      else
                        let val v = RealArray.sub (tmpRow, r)
                        in
                          if v > 0.0 andalso Real.isFinite v then
                            RealArray.update (rowScale, r, RealArray.sub (rowScale, r) / Math.sqrt v)
                          else ();
                          updRow (r + 1)
                        end
                    fun updCol c =
                      if c >= n then ()
                      else
                        let val v = RealArray.sub (tmpCol, c)
                        in
                          if v > 0.0 andalso Real.isFinite v then
                            RealArray.update (colScale, c, RealArray.sub (colScale, c) / Math.sqrt v)
                          else ();
                          updCol (c + 1)
                        end
                  in
                    rowLoop 0;
                    colLoop 0;
                    updRow 0;
                    updCol 0
                  end
                else ()

              (* Clamp extreme scale factors for numerical safety. *)
              fun clampScale (arr : RealArray.array, len : int) =
                let
                  fun loop i =
                    if i >= len then ()
                    else
                      let
                        val v = RealArray.sub (arr, i)
                        val clamped =
                          if not (Real.isFinite v) orelse v <= 0.0 then 1.0
                          else C.clamp (1.0e~15, 1.0e15, v)
                      in
                        RealArray.update (arr, i, clamped);
                        loop (i + 1)
                      end
                in loop 0 end
              val () = clampScale (rowScale, m)
              val () = clampScale (colScale, n)

              (* Build scaled CSR and CSC value arrays and scaled problem vectors. *)
              val csrVals = RealArray.array (RealVector.length origCsrVals, 0.0)
              val cscVals = RealArray.array (RealVector.length origCscVals, 0.0)
              val () =
                let
                  fun rowLoop r =
                    if r >= m then ()
                    else
                      let
                        val dr = RealArray.sub (rowScale, r)
                        val s = Vector.sub (rowPtr, r)
                        val e = Vector.sub (rowPtr, r + 1)
                        fun pLoop p =
                          if p >= e then ()
                          else
                            (RealArray.update (csrVals, p,
                               dr * RealVector.sub (origCsrVals, p) *
                               RealArray.sub (colScale, Vector.sub (colIdx, p)));
                             pLoop (p + 1))
                      in
                        pLoop s;
                        rowLoop (r + 1)
                      end
                  fun colLoop c =
                    if c >= n then ()
                    else
                      let
                        val dc = RealArray.sub (colScale, c)
                        val s = Vector.sub (colPtr, c)
                        val e = Vector.sub (colPtr, c + 1)
                        fun pLoop p =
                          if p >= e then ()
                          else
                            (RealArray.update (cscVals, p,
                               RealArray.sub (rowScale, Vector.sub (rowIdx, p)) *
                               RealVector.sub (origCscVals, p) * dc);
                             pLoop (p + 1))
                      in
                        pLoop s;
                        colLoop (c + 1)
                      end
                in
                  rowLoop 0;
                  colLoop 0
                end

              val cS = RealArray.tabulate (n, fn j => RealVector.sub (cMin, j) * RealArray.sub (colScale, j))
              val qS = RealArray.tabulate (n, fn j =>
                if hasQ then
                  let val dc = RealArray.sub (colScale, j)
                  in RealVector.sub (qMin, j) * dc * dc end
                else 0.0)
              val cLS = RealArray.tabulate (n, fn j =>
                let val lo = RealVector.sub (cLOrig, j)
                in if Real.isFinite lo then lo / RealArray.sub (colScale, j) else lo end)
              val cUS = RealArray.tabulate (n, fn j =>
                let val hi = RealVector.sub (cUOrig, j)
                in if Real.isFinite hi then hi / RealArray.sub (colScale, j) else hi end)
              val rLS = RealArray.tabulate (m, fn i =>
                let val lo = RealVector.sub (rLOrig, i)
                in if Real.isFinite lo then lo * RealArray.sub (rowScale, i) else lo end)
              val rUS = RealArray.tabulate (m, fn i =>
                let val hi = RealVector.sub (rUOrig, i)
                in if Real.isFinite hi then hi * RealArray.sub (rowScale, i) else hi end)

              (* ---- Unboxed Scratch Buffers (Allocated Once) ---- *)
              val curX = RealArray.array (n, 0.0)
              val curY = RealArray.array (m, 0.0)
              val nextX = RealArray.array (n, 0.0)
              val nextY = RealArray.array (m, 0.0)
              val dxBuf = RealArray.array (n, 0.0)
              val dyBuf = RealArray.array (m, 0.0)
              val curDx = RealArray.array (n, 0.0)
              val curDy = RealArray.array (m, 0.0)
              val avgX = RealArray.array (n, 0.0)
              val avgY = RealArray.array (m, 0.0)
              val anchorX = RealArray.array (n, 0.0)
              val anchorY = RealArray.array (m, 0.0)
              val xBar = RealArray.array (n, 0.0)
              val curDualProd = RealArray.array (n, 0.0)
              val nextDualProd = RealArray.array (n, 0.0)
              val anchorDualProd = RealArray.array (n, 0.0)
              val curPrimalProd = RealArray.array (m, 0.0)
              val nextPrimalProd = RealArray.array (m, 0.0)
              val anchorPrimalProd = RealArray.array (m, 0.0)
              val axScratch = RealArray.array (m, 0.0)
              val evalAx = RealArray.array (m, 0.0)
              val evalAty = RealArray.array (n, 0.0)
              val rayXBuf = RealArray.array (n, 0.0)
              val rayYBuf = RealArray.array (m, 0.0)
              val epochDx = RealArray.array (n, 0.0)
              val epochDy = RealArray.array (m, 0.0)

              (* Project initial primal/dual onto bounds/dual cone, then scale. *)
              val () =
                let
                  fun initPrimal j =
                    if j >= n then ()
                    else
                      let
                        val x0j =
                          case startOpt of
                            NONE => 0.0
                          | SOME {x0, ...} => RealVector.sub (x0, j)
                        val xProj = C.clamp (RealVector.sub (cLOrig, j), RealVector.sub (cUOrig, j), x0j)
                      in
                        RealArray.update (curX, j, xProj / RealArray.sub (colScale, j));
                        initPrimal (j + 1)
                      end
                  fun initDual i =
                    if i >= m then ()
                    else
                      let
                        val y0i =
                          case startOpt of
                            NONE => 0.0
                          | SOME {y0, ...} =>
                              let val v = RealVector.sub (y0, i)
                              in if isMax then ~v else v end
                        val y1 = if not (Real.isFinite (RealVector.sub (rUOrig, i))) then Real.max (y0i, 0.0) else y0i
                        val y2 = if not (Real.isFinite (RealVector.sub (rLOrig, i))) then Real.min (y1, 0.0) else y1
                      in
                        RealArray.update (curY, i, y2 / RealArray.sub (rowScale, i));
                        initDual (i + 1)
                      end
                in
                  initPrimal 0;
                  initDual 0;
                  copyArrInPlace (curX, anchorX);
                  copyArrInPlace (curY, anchorY)
                end

              (* Initial products A^T y and (if MalitskyPock) A x. *)
              val () = spmvCscT (n, colPtr, rowIdx, cscVals, curY, curDualProd)
              val () = copyArrInPlace (curDualProd, anchorDualProd)
              val () =
                if stepRule = MalitskyPock then
                  (spmvCsr (m, rowPtr, colIdx, csrVals, curX, curPrimalProd);
                   copyArrInPlace (curPrimalProd, anchorPrimalProd))
                else ()

              (* Initial step size and primal weight on the scaled problem. *)
              val initStepSize =
                case stepRule of
                  ConstantStep =>
                    let
                      val sv = estimateNorm2 (m, n, rowPtr, colIdx, csrVals,
                                              colPtr, rowIdx, cscVals,
                                              nextX, axScratch, dxBuf)
                    in
                      if sv > 0.0 andalso Real.isFinite sv then 1.0 / sv else 1.0
                    end
                | _ =>
                    let
                      val maxA = C.normInfArr csrVals
                    in
                      if maxA > 1.0e~20 then 1.0 / maxA else 1.0
                    end

              val initPrimalWeight =
                let
                  val normCS = C.norm2Arr cS
                  fun bScaledNorm (i, sumSq) =
                    if i >= m then Math.sqrt sumSq
                    else
                      let val b = combineBound (RealArray.sub (rLS, i), RealArray.sub (rUS, i))
                      in bScaledNorm (i + 1, sumSq + b * b) end
                  val normBS = bScaledNorm (0, 0.0)
                in
                  if normCS > 1.0e~12 andalso normBS > 1.0e~12 then
                    C.clamp (1.0e~5, 1.0e5, normCS / normBS)
                  else 1.0
                end

              (* ---- Original-Space Convergence Evaluation ---- *)
              fun evalCandidate (xHat : RealArray.array, yHat : RealArray.array,
                                 cachedAx : RealArray.array option,
                                 cachedAty : RealArray.array option) : eval_stats =
                let
                  val axArr =
                    case cachedAx of
                      SOME a => a
                    | NONE => (spmvCsr (m, rowPtr, colIdx, csrVals, xHat, evalAx); evalAx)
                  val atyArr =
                    case cachedAty of
                      SOME a => a
                    | NONE => (spmvCscT (n, colPtr, rowIdx, cscVals, yHat, evalAty); evalAty)

                  (* Row primal residuals & dual objective bounds term h(y). *)
                  fun rowLoop (i, pInf, pSumSq, pComp, pCompOk, dObjB) =
                    if i >= m then (pInf, pSumSq, pComp, pCompOk, dObjB)
                    else
                      let
                        val v = RealArray.sub (axArr, i)
                        val lo = RealArray.sub (rLS, i)
                        val hi = RealArray.sub (rUS, i)
                        val dr = RealArray.sub (rowScale, i)
                        val (sRes, violB) =
                          if v > hi then (v - hi, hi / dr)
                          else if v < lo then (lo - v, lo / dr)
                          else (0.0, 0.0)
                        val res = sRes / dr
                        val pInf' = Real.max (pInf, res)
                        val pSumSq' = pSumSq + res * res
                        val (pComp', pCompOk') =
                          if res > 0.0 then
                            let
                              val avb = Real.abs violB
                              val okI = res <= epsPAbs + epsPRel * avb
                              val compI = if epsPRel > 0.0 then res / (epsRatioP + avb) else res
                            in (Real.max (pComp, compI), pCompOk andalso okI) end
                          else (pComp, pCompOk)
                        val yi = RealArray.sub (yHat, i)
                        val dObjB' =
                          if yi > 0.0 andalso Real.isFinite lo then dObjB + lo * yi
                          else if yi < 0.0 andalso Real.isFinite hi then dObjB + hi * yi
                          else dObjB
                      in
                        rowLoop (i + 1, pInf', pSumSq', pComp', pCompOk', dObjB')
                      end
                  val (pInf0, pSumSq0, pComp0, pCompOk0, dObjBounds) =
                    rowLoop (0, 0.0, 0.0, 0.0, true, 0.0)

                  (* Variable bound residuals, primal/dual objectives, and dual residuals. *)
                  fun colLoop (j, pInf, pSumSq, pComp, pCompOk,
                               qObj, lObj, dCorr, dInf, dSumSq, dComp, dCompOk) =
                    if j >= n then
                      (pInf, pSumSq, pComp, pCompOk, qObj, lObj, dCorr, dInf, dSumSq, dComp, dCompOk)
                    else
                      let
                        val xj = RealArray.sub (xHat, j)
                        val dc = RealArray.sub (colScale, j)
                        val lo = RealArray.sub (cLS, j)
                        val hi = RealArray.sub (cUS, j)
                        val (bRes, bViol) =
                          if xj > hi then ((xj - hi) * dc, hi * dc)
                          else if xj < lo then ((lo - xj) * dc, lo * dc)
                          else (0.0, 0.0)
                        val pInf' = Real.max (pInf, bRes)
                        val pSumSq' = pSumSq + bRes * bRes
                        val (pComp', pCompOk') =
                          if bRes > 0.0 then
                            let
                              val avb = Real.abs bViol
                              val okJ = bRes <= epsPAbs + epsPRel * avb
                              val compJ = if epsPRel > 0.0 then bRes / (epsRatioP + avb) else bRes
                            in (Real.max (pComp, compJ), pCompOk andalso okJ) end
                          else (pComp, pCompOk)

                        val cjS = RealArray.sub (cS, j)
                        val qxj = if hasQ then RealArray.sub (qS, j) * xj else 0.0
                        val qObj' = qObj + 0.5 * qxj * xj
                        val lObj' = lObj + cjS * xj
                        val gHat = qxj + cjS - RealArray.sub (atyArr, j)

                        val (dCorr', dInf', dSumSq', dComp', dCompOk') =
                          if Real.== (gHat, 0.0) then
                            (dCorr, dInf, dSumSq, dComp, dCompOk)
                          else
                            let
                              val effLo =
                                if Real.isFinite lo andalso Real.abs (xj - lo) <= Real.abs xj then lo
                                else C.negInf
                              val effHi =
                                if Real.isFinite hi andalso Real.abs (xj - hi) <= Real.abs xj then hi
                                else C.inf
                              val (primB, secB) =
                                if gHat >= 0.0 then (effLo, effHi) else (effHi, effLo)
                              val dualB =
                                if Real.isFinite primB then primB
                                else if Real.isFinite secB then secB
                                else 0.0
                              val dCorrNext = dCorr + dualB * gHat
                            in
                              if not (Real.isFinite primB) then
                                let
                                  val dRes = Real.abs gHat / dc
                                  val cOrigAbs = Real.abs (RealVector.sub (cMin, j))
                                  val okJ = dRes <= epsDAbs + epsDRel * cOrigAbs
                                  val compJ = if epsDRel > 0.0 then dRes / (epsRatioD + cOrigAbs) else dRes
                                in
                                  (dCorrNext, Real.max (dInf, dRes), dSumSq + dRes * dRes,
                                   Real.max (dComp, compJ), dCompOk andalso okJ)
                                end
                              else
                                (dCorrNext, dInf, dSumSq, dComp, dCompOk)
                            end
                      in
                        colLoop (j + 1, pInf', pSumSq', pComp', pCompOk',
                                 qObj', lObj', dCorr', dInf', dSumSq', dComp', dCompOk')
                      end
                  val (pInf, pSumSq, pComp, pCompOk, qObj, lObj, dCorr, dInf, dSumSq, dComp, dCompOk) =
                    colLoop (0, pInf0, pSumSq0, pComp0, pCompOk0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true)

                  val pL2 = Math.sqrt pSumSq
                  val dL2 = Math.sqrt dSumSq
                  val pObj = sign * (qObj + lObj + offMin)
                  val dObj = sign * (~qObj + dObjBounds + dCorr + offMin)
                  val absObj = Real.abs pObj + Real.abs dObj
                  val absGap = Real.abs (pObj - dObj)
                  val finiteAll =
                    Real.isFinite pL2 andalso Real.isFinite dL2 andalso
                    Real.isFinite pObj andalso Real.isFinite dObj andalso
                    Real.isFinite absObj andalso Real.isFinite absGap
                  val relGap = if finiteAll then absGap / (1.0 + absObj) else C.inf

                  val (pOk, dOk, repPRes, repDRes) =
                    case optNorm of
                      L2 =>
                        (finiteAll andalso pL2 <= epsPAbs + epsPRel * normBL2,
                         finiteAll andalso dL2 <= epsDAbs + epsDRel * normCL2,
                         pL2, dL2)
                    | LInf =>
                        (finiteAll andalso pInf <= epsPAbs + epsPRel * normBLInf,
                         finiteAll andalso dInf <= epsDAbs + epsDRel * normCLInf,
                         pInf, dInf)
                    | LInfComponentwise =>
                        (finiteAll andalso pCompOk,
                         finiteAll andalso dCompOk,
                         if epsPRel > 0.0 then pComp else pInf,
                         if epsDRel > 0.0 then dComp else dInf)
                  val gOk = finiteAll andalso absGap <= epsGAbs + epsGRel * absObj
                  val rpRel = pL2 / (1.0 + normBL2)
                  val rdRel = dL2 / (1.0 + normCL2)
                  val kktScore =
                    if finiteAll then Math.sqrt (rpRel * rpRel + rdRel * rdRel + relGap * relGap)
                    else C.inf
                in
                  {isOptimal = pOk andalso dOk andalso gOk,
                   pOk = pOk,
                   pObj = pObj,
                   dObj = dObj,
                   repPRes = repPRes,
                   repDRes = repDRes,
                   pL2 = pL2,
                   dL2 = dL2,
                   relGap = relGap,
                   kktScore = kktScore}
                end

              (* ---- Certified Farkas Dual Ray Check (Primal Infeasibility) ---- *)
              fun checkDualRay (yCand : RealArray.array) : RealVector.vector option =
                let
                  fun projAndNorm (i, mx) =
                    if i >= m then mx
                    else
                      let
                        val y0 = RealArray.sub (yCand, i)
                        val y1 = if not (Real.isFinite (RealArray.sub (rUS, i))) then Real.max (y0, 0.0) else y0
                        val y2 = if not (Real.isFinite (RealArray.sub (rLS, i))) then Real.min (y1, 0.0) else y1
                      in
                        RealArray.update (rayYBuf, i, y2);
                        projAndNorm (i + 1, Real.max (mx, Real.abs (y2 * RealArray.sub (rowScale, i))))
                      end
                  val lInfY = projAndNorm (0, 0.0)
                in
                  if not (Real.isFinite lInfY) orelse lInfY <= 1.0e~30 then NONE
                  else
                    let
                      val () = spmvCscT (n, colPtr, rowIdx, cscVals, rayYBuf, evalAty)
                      fun rowObjLoop (i, acc) =
                        if i >= m then acc
                        else
                          let
                            val yi = RealArray.sub (rayYBuf, i)
                            val lo = RealArray.sub (rLS, i)
                            val hi = RealArray.sub (rUS, i)
                            val acc' =
                              if yi > 0.0 andalso Real.isFinite lo then acc + lo * yi
                              else if yi < 0.0 andalso Real.isFinite hi then acc + hi * yi
                              else acc
                          in rowObjLoop (i + 1, acc') end
                      val dObjB = rowObjLoop (0, 0.0)

                      fun colLoop (j, corr, maxInf) =
                        if j >= n then (corr, maxInf)
                        else
                          let
                            val gHat = ~(RealArray.sub (evalAty, j))
                            val lo = RealArray.sub (cLS, j)
                            val hi = RealArray.sub (cUS, j)
                            val dc = RealArray.sub (colScale, j)
                          in
                            if gHat > 0.0 then
                              if Real.isFinite lo then colLoop (j + 1, corr + lo * gHat, maxInf)
                              else colLoop (j + 1, corr, Real.max (maxInf, gHat / dc))
                            else if gHat < 0.0 then
                              if Real.isFinite hi then colLoop (j + 1, corr + hi * gHat, maxInf)
                              else colLoop (j + 1, corr, Real.max (maxInf, (~gHat) / dc))
                            else colLoop (j + 1, corr, maxInf)
                          end
                      val (dCorr, maxInf) = colLoop (0, 0.0, 0.0)
                      val rayObj = dObjB + dCorr
                      val minRayObj = 1.0e~12 * Real.max (1.0, normBLInf)
                    in
                      if Real.isFinite rayObj andalso Real.isFinite maxInf andalso
                         rayObj > minRayObj * lInfY andalso
                         maxInf / rayObj <= epsPInf then
                        SOME (RealVector.tabulate (m, fn i =>
                          RealArray.sub (rayYBuf, i) * RealArray.sub (rowScale, i) / lInfY))
                      else NONE
                    end
                end

              (* ---- Certified Primal Recession Ray Check (Dual Infeasibility) ---- *)
              fun checkPrimalRay (xCand : RealArray.array) : RealVector.vector option =
                let
                  fun projAndNorm (j, mx, linAcc, qMax) =
                    if j >= n then (mx, linAcc, qMax)
                    else
                      let
                        val x0 = RealArray.sub (xCand, j)
                        val x1 = if Real.isFinite (RealArray.sub (cLS, j)) then Real.max (x0, 0.0) else x0
                        val x2 = if Real.isFinite (RealArray.sub (cUS, j)) then Real.min (x1, 0.0) else x1
                        val dc = RealArray.sub (colScale, j)
                        val qTerm = if hasQ then Real.abs (RealArray.sub (qS, j) * x2) / dc else 0.0
                      in
                        RealArray.update (rayXBuf, j, x2);
                        projAndNorm (j + 1, Real.max (mx, Real.abs (x2 * dc)),
                                     linAcc + RealArray.sub (cS, j) * x2,
                                     Real.max (qMax, qTerm))
                      end
                  val (lInfD, linObj, quadNorm) = projAndNorm (0, 0.0, 0.0, 0.0)
                  val minNegLin = 1.0e~12 * Real.max (1.0, normCLInf)
                in
                  if not (Real.isFinite lInfD) orelse lInfD <= 1.0e~30 orelse
                     not (Real.isFinite linObj) orelse not (Real.isFinite quadNorm) orelse
                     (~linObj) <= minNegLin * lInfD orelse
                     quadNorm / (~linObj) > epsDInf then
                    NONE
                  else
                    let
                      val () = spmvCsr (m, rowPtr, colIdx, csrVals, rayXBuf, evalAx)
                      fun rowLoop (i, maxInf) =
                        if i >= m then maxInf
                        else
                          let
                            val v = RealArray.sub (evalAx, i)
                            val violLo = if Real.isFinite (RealArray.sub (rLS, i)) then Real.max (0.0, ~v) else 0.0
                            val violHi = if Real.isFinite (RealArray.sub (rUS, i)) then Real.max (0.0, v) else 0.0
                            val res = Real.max (violLo, violHi) / RealArray.sub (rowScale, i)
                          in rowLoop (i + 1, Real.max (maxInf, res)) end
                      val maxInf = rowLoop (0, 0.0)
                    in
                      if Real.isFinite maxInf andalso maxInf / (~linObj) <= epsDInf then
                        SOME (RealVector.tabulate (n, fn j =>
                          RealArray.sub (rayXBuf, j) * RealArray.sub (colScale, j) / lInfD))
                      else NONE
                    end
                end

              (* ---- Assemble Final Unscaled Solution ---- *)
              fun buildSolution (st : status, xHat : RealArray.array, yHat : RealArray.array,
                                 ev : eval_stats, iters : int, halfPasses : int, rests : int,
                                 infRay : RealVector.vector option,
                                 unbRay : RealVector.vector option) : solution =
                let
                  val xOut = RealVector.tabulate (n, fn j =>
                    RealArray.sub (xHat, j) * RealArray.sub (colScale, j))
                  val yMin = RealVector.tabulate (m, fn i =>
                    RealArray.sub (yHat, i) * RealArray.sub (rowScale, i))
                  val atyOrig = spmvCscTVec (n, colPtr, rowIdx, origCscVals, yMin)
                  val zMin = RealVector.tabulate (n, fn j =>
                    (if hasQ then RealVector.sub (qMin, j) * RealVector.sub (xOut, j) else 0.0)
                    + RealVector.sub (cMin, j) - RealVector.sub (atyOrig, j))
                  val yOut = if isMax then RealVector.map (fn v => ~v) yMin else yMin
                  val zOut = if isMax then RealVector.map (fn v => ~v) zMin else zMin
                in
                  {status = st,
                   objVal = #pObj ev,
                   dualObjVal = #dObj ev,
                   x = xOut,
                   y = yOut,
                   reducedCosts = zOut,
                   primalRes = #repPRes ev,
                   dualRes = #repDRes ev,
                   dualityGap = #relGap ev,
                   iterations = iters,
                   kktPasses = halfPasses div 2,
                   restarts = rests,
                   infeasibleRay = infRay,
                   unboundedRay = unbRay}
                end

              (* ---- Core PDHG Primal & Dual Proximal Steps ---- *)
              fun computeNextPrimal (tau : real) : unit =
                let
                  fun loop j =
                    if j >= n then ()
                    else
                      let
                        val xj = RealArray.sub (curX, j)
                        val grad = RealArray.sub (cS, j) - RealArray.sub (curDualProd, j)
                        val raw = xj - tau * grad
                        val stepVal =
                          if hasQ then raw / (1.0 + tau * RealArray.sub (qS, j))
                          else raw
                        val xNew = C.clamp (RealArray.sub (cLS, j), RealArray.sub (cUS, j), stepVal)
                      in
                        RealArray.update (nextX, j, xNew);
                        RealArray.update (dxBuf, j, xNew - xj);
                        loop (j + 1)
                      end
                in
                  loop 0
                end

              fun computeNextDualFromAx (sigma : real, axVec : RealArray.array) : unit =
                let
                  fun loop i =
                    if i >= m then ()
                    else
                      let
                        val yi = RealArray.sub (curY, i)
                        val t = yi - sigma * RealArray.sub (axVec, i)
                        val lo = RealArray.sub (rLS, i)
                        val hi = RealArray.sub (rUS, i)
                        val hiTerm = if Real.isFinite hi then Real.min (0.0, t + sigma * hi) else 0.0
                        val yNew = if Real.isFinite lo then Real.max (hiTerm, t + sigma * lo) else hiTerm
                      in
                        RealArray.update (nextY, i, yNew);
                        RealArray.update (dyBuf, i, yNew - yi);
                        loop (i + 1)
                      end
                in
                  loop 0
                end

              fun computeMovement (primalWeight : real) : real =
                0.5 * primalWeight * sqNorm2Arr dxBuf +
                (0.5 / primalWeight) * sqNorm2Arr dyBuf

              fun applyAcceptedStep (itersSinceRestart : int, useMpPrimalProd : bool) : unit =
                let
                  val () = copyArrInPlace (dxBuf, curDx)
                  val () = copyArrInPlace (dyBuf, curDy)
                in
                  if useHalpern then
                    let
                      val alpha = halpernW / Real.fromInt (itersSinceRestart + 2)
                      val beta = 1.0 - alpha
                      fun blendX j =
                        if j >= n then ()
                        else
                          (RealArray.update (curX, j,
                             alpha * RealArray.sub (anchorX, j) + beta * RealArray.sub (nextX, j));
                           RealArray.update (curDualProd, j,
                             alpha * RealArray.sub (anchorDualProd, j) + beta * RealArray.sub (nextDualProd, j));
                           blendX (j + 1))
                      fun blendY i =
                        if i >= m then ()
                        else
                          (RealArray.update (curY, i,
                             alpha * RealArray.sub (anchorY, i) + beta * RealArray.sub (nextY, i));
                           if useMpPrimalProd then
                             RealArray.update (curPrimalProd, i,
                               alpha * RealArray.sub (anchorPrimalProd, i) +
                               beta * RealArray.sub (nextPrimalProd, i))
                           else ();
                           blendY (i + 1))
                    in
                      blendX 0;
                      blendY 0
                    end
                  else
                    (copyArrInPlace (nextX, curX);
                     copyArrInPlace (nextY, curY);
                     copyArrInPlace (nextDualProd, curDualProd);
                     if useMpPrimalProd then copyArrInPlace (nextPrimalProd, curPrimalProd) else ())
                end

              (* ---- Step Rule 1: Adaptive Linesearch (OR-Tools / Applegate et al. 2021) ---- *)
              fun takeAdaptiveStep (stepSize0 : real, primalWeight : real,
                                    itersCompleted : int, totalRejected : int,
                                    itersSinceRestart : int,
                                    sumWX : real, sumWY : real) : step_outcome =
                let
                  fun innerLoop (inner : int, curStep : real) : step_outcome =
                    if inner >= 60 orelse not (Real.isFinite curStep) orelse curStep <= 1.0e~30 then
                      StepNumericalStop {stepSize = curStep, rejectedAdded = inner,
                                         halfPassesAdded = 2 * inner, resetAvg = true}
                    else
                      let
                        val tau = curStep / primalWeight
                        val sigma = curStep * primalWeight
                        val () = computeNextPrimal tau
                        fun buildXBar j =
                          if j >= n then ()
                          else
                            (RealArray.update (xBar, j,
                               RealArray.sub (nextX, j) + RealArray.sub (dxBuf, j));
                             buildXBar (j + 1))
                        val () = buildXBar 0
                        val () = spmvCsr (m, rowPtr, colIdx, csrVals, xBar, axScratch)
                        val () = computeNextDualFromAx (sigma, axScratch)
                        val movement = computeMovement primalWeight
                      in
                        if not (Real.isFinite movement) orelse movement > 1.0e100 then
                          StepNumericalStop {stepSize = curStep, rejectedAdded = inner,
                                             halfPassesAdded = 2 * inner + 1, resetAvg = false}
                        else if Real.== (movement, 0.0) then
                          StepNumericalStop {stepSize = curStep, rejectedAdded = inner,
                                             halfPassesAdded = 2 * inner + 1, resetAvg = true}
                        else
                          let
                            val () = spmvCscT (n, colPtr, rowIdx, cscVals, nextY, nextDualProd)
                            fun nlLoop (j, acc) =
                              if j >= n then acc
                              else
                                nlLoop (j + 1,
                                  acc - RealArray.sub (dxBuf, j) *
                                        (RealArray.sub (nextDualProd, j) - RealArray.sub (curDualProd, j)))
                            val nonlinearity = nlLoop (0, 0.0)
                            val stepLimit = if nonlinearity > 0.0 then movement / nonlinearity else C.inf
                            val totalAttempted = Real.fromInt (totalRejected + inner + itersCompleted + 1)
                            val firstTerm =
                              if Real.isFinite stepLimit then
                                (1.0 - Math.pow (totalAttempted + 1.0, ~0.3)) * stepLimit
                              else C.inf
                            val secondTerm =
                              (1.0 + Math.pow (totalAttempted + 1.0, ~0.6)) * curStep
                            val nextStep = C.clamp (1.0e~30, 1.0e15, Real.min (firstTerm, secondTerm))
                          in
                            if curStep <= stepLimit then
                              let
                                val () = applyAcceptedStep (itersSinceRestart, false)
                                val swx' = weightedAvgAdd (avgX, curX, sumWX, curStep)
                                val swy' = weightedAvgAdd (avgY, curY, sumWY, curStep)
                              in
                                StepOk {stepSize = nextStep,
                                        ratioLastTwo = 1.0,
                                        rejectedAdded = inner,
                                        halfPassesAdded = 2 * (inner + 1),
                                        sumWeightsX = swx',
                                        sumWeightsY = swy',
                                        forceStop = false}
                              end
                            else
                              innerLoop (inner + 1, nextStep)
                          end
                      end
                in
                  innerLoop (0, stepSize0)
                end

              (* ---- Step Rule 2: Malitsky-Pock Backtracking Linesearch (2016) ---- *)
              fun takeMalitskyPockStep (stepSize0 : real, primalWeight : real,
                                        ratioLastTwo : real, itersSinceRestart : int,
                                        sumWX : real, sumWY : real) : step_outcome =
                let
                  val tau = stepSize0 / primalWeight
                  val () = computeNextPrimal tau
                  val () = spmvCsr (m, rowPtr, colIdx, csrVals, nextX, nextPrimalProd)
                  val dilating = Math.sqrt (1.0 + ratioLastTwo)
                  val dualWeight = primalWeight * primalWeight

                  fun innerLoop (inner : int, newTau : real) : step_outcome =
                    if inner >= 60 orelse not (Real.isFinite newTau) orelse newTau <= 1.0e~30 then
                      StepNumericalStop {stepSize = stepSize0, rejectedAdded = inner,
                                         halfPassesAdded = 1 + inner, resetAvg = true}
                    else
                      let
                        val theta = newTau / tau
                        val newSigma = dualWeight * newTau
                        fun buildAxBar i =
                          if i >= m then ()
                          else
                            (RealArray.update (axScratch, i,
                               (1.0 + theta) * RealArray.sub (nextPrimalProd, i) -
                               theta * RealArray.sub (curPrimalProd, i));
                             buildAxBar (i + 1))
                        val () = buildAxBar 0
                        val () = computeNextDualFromAx (newSigma, axScratch)
                        val () = spmvCscT (n, colPtr, rowIdx, cscVals, nextY, nextDualProd)
                        val dyNorm = C.norm2Arr dyBuf
                        val dDualProdNorm = dist2Arr (curDualProd, nextDualProd)
                      in
                        if Real.== (dyNorm, 0.0) orelse
                           primalWeight * newTau * dDualProdNorm <= 0.99 * dyNorm then
                          let
                            val newStep = C.clamp (1.0e~30, 1.0e15, newTau * primalWeight)
                            val swx0 =
                              if sumWX <= 0.0 then weightedAvgAdd (avgX, curX, sumWX, newTau * theta)
                              else sumWX
                            val movement = computeMovement primalWeight
                            val () = applyAcceptedStep (itersSinceRestart, true)
                            val swx' = weightedAvgAdd (avgX, curX, swx0, newTau)
                            val swy' = weightedAvgAdd (avgY, curY, sumWY, newTau)
                            val badMove = not (Real.isFinite movement) orelse
                                          Real.== (movement, 0.0) orelse
                                          movement > 1.0e100
                          in
                            StepOk {stepSize = newStep,
                                    ratioLastTwo = theta,
                                    rejectedAdded = inner,
                                    halfPassesAdded = 1 + inner + 1,
                                    sumWeightsX = swx',
                                    sumWeightsY = swy',
                                    forceStop = badMove}
                          end
                        else
                          innerLoop (inner + 1, 0.7 * newTau)
                      end
                in
                  innerLoop (0, tau * dilating)
                end

              (* ---- Step Rule 3: Constant Step Size ---- *)
              fun takeConstantStep (stepSize0 : real, primalWeight : real,
                                    itersSinceRestart : int,
                                    sumWX : real, sumWY : real) : step_outcome =
                let
                  val tau = stepSize0 / primalWeight
                  val sigma = stepSize0 * primalWeight
                  val () = computeNextPrimal tau
                  fun buildXBar j =
                    if j >= n then ()
                    else
                      (RealArray.update (xBar, j,
                         RealArray.sub (nextX, j) + RealArray.sub (dxBuf, j));
                       buildXBar (j + 1))
                  val () = buildXBar 0
                  val () = spmvCsr (m, rowPtr, colIdx, csrVals, xBar, axScratch)
                  val () = computeNextDualFromAx (sigma, axScratch)
                  val movement = computeMovement primalWeight
                in
                  if not (Real.isFinite movement) orelse movement > 1.0e100 then
                    StepNumericalStop {stepSize = stepSize0, rejectedAdded = 0,
                                       halfPassesAdded = 1, resetAvg = false}
                  else if Real.== (movement, 0.0) then
                    StepNumericalStop {stepSize = stepSize0, rejectedAdded = 0,
                                       halfPassesAdded = 1, resetAvg = true}
                  else
                    let
                      val () = spmvCscT (n, colPtr, rowIdx, cscVals, nextY, nextDualProd)
                      val () = applyAcceptedStep (itersSinceRestart, false)
                      val swx' = weightedAvgAdd (avgX, curX, sumWX, stepSize0)
                      val swy' = weightedAvgAdd (avgY, curY, sumWY, stepSize0)
                    in
                      StepOk {stepSize = stepSize0,
                              ratioLastTwo = 1.0,
                              rejectedAdded = 0,
                              halfPassesAdded = 2,
                              sumWeightsX = swx',
                              sumWeightsY = swy',
                              forceStop = false}
                    end
                end

              (* ---- Helper: Perform Restart & Primal Weight Update ---- *)
              fun performRestart (restartToAvg : bool, primalWeight : real) : real =
                let
                  val () =
                    if restartToAvg then
                      (copyArrInPlace (avgX, curX);
                       copyArrInPlace (avgY, curY);
                       spmvCscT (n, colPtr, rowIdx, cscVals, curY, curDualProd);
                       if stepRule = MalitskyPock then
                         spmvCsr (m, rowPtr, colIdx, csrVals, curX, curPrimalProd)
                       else ())
                    else ()
                  val dxDist = dist2Arr (curX, anchorX)
                  val dyDist = dist2Arr (curY, anchorY)
                  val newPW =
                    if dxDist > 1.0e~10 andalso dxDist < 1.0e10 andalso
                       dyDist > 1.0e~10 andalso dyDist < 1.0e10 then
                      let
                        val raw = Math.exp (0.5 * Math.ln (dyDist / dxDist) + 0.5 * Math.ln primalWeight)
                      in
                        if Real.isFinite raw then C.clamp (1.0e~6, 1.0e6, raw)
                        else primalWeight
                      end
                    else primalWeight
                  val () = zeroArr avgX
                  val () = zeroArr avgY
                  val () = copyArrInPlace (curX, anchorX)
                  val () = copyArrInPlace (curY, anchorY)
                  val () = copyArrInPlace (curDualProd, anchorDualProd)
                  val () = if stepRule = MalitskyPock then copyArrInPlace (curPrimalProd, anchorPrimalProd) else ()
                in
                  newPW
                end

              (* ---- Check All Candidate Rays (Current, Average, StepDelta, EpochDelta) ---- *)
              fun findDualRay (hasAvg : bool, hasDelta : bool) : RealVector.vector option =
                case checkDualRay curY of
                  SOME r => SOME r
                | NONE =>
                    (case if hasAvg then checkDualRay avgY else NONE of
                       SOME r => SOME r
                     | NONE =>
                         (case if hasDelta then checkDualRay curDy else NONE of
                            SOME r => SOME r
                          | NONE =>
                              let
                                fun buildEpoch i =
                                  if i >= m then ()
                                  else (RealArray.update (epochDy, i,
                                          RealArray.sub (curY, i) - RealArray.sub (anchorY, i));
                                        buildEpoch (i + 1))
                              in
                                if hasDelta then (buildEpoch 0; checkDualRay epochDy) else NONE
                              end))

              fun findPrimalRay (hasAvg : bool, hasDelta : bool) : RealVector.vector option =
                case checkPrimalRay curX of
                  SOME r => SOME r
                | NONE =>
                    (case if hasAvg then checkPrimalRay avgX else NONE of
                       SOME r => SOME r
                     | NONE =>
                         (case if hasDelta then checkPrimalRay curDx else NONE of
                            SOME r => SOME r
                          | NONE =>
                              let
                                fun buildEpoch j =
                                  if j >= n then ()
                                  else (RealArray.update (epochDx, j,
                                          RealArray.sub (curX, j) - RealArray.sub (anchorX, j));
                                        buildEpoch (j + 1))
                              in
                                if hasDelta then (buildEpoch 0; checkPrimalRay epochDx) else NONE
                              end))

              (* ---- Main PDLP Iteration Loop ---- *)
              val initEval = evalCandidate (curX, curY,
                               if stepRule = MalitskyPock then SOME curPrimalProd else NONE,
                               SOME curDualProd)

              fun mainLoop (iter : int, halfPasses : int, totalRejected : int,
                            restarts : int, itersSinceRestart : int,
                            stepSize : real, primalWeight : real, ratioLastTwo : real,
                            sumWX : real, sumWY : real,
                            scoreAtLastRestart : real, scoreAtLastTrial : real,
                            forceStop : bool, unbChecksWaited : int) : solution =
                let
                  val hasAvg = sumWX > 0.0 andalso sumWY > 0.0
                  val hitIterLimit = iter >= effectiveMaxIter
                  val hitKktLimit = (halfPasses div 2) >= maxKktPasses
                  val isMajor = iter > 0 andalso (iter mod checkInterval = 0)
                  val isFixedRestartDue =
                    case restartScheme of
                      FixedFrequency freq => itersSinceRestart >= freq andalso hasAvg
                    | _ => false
                  val needCheck =
                    iter = 0 orelse isMajor orelse hitIterLimit orelse hitKktLimit orelse forceStop

                  fun continueAfterCheck (evCurOpt : eval_stats option, evAvgOpt : eval_stats option) =
                    let
                      val (restarts', itersSince', pw', ratio', swx', swy', scoreRest', scoreTrial') =
                        case restartScheme of
                          NoRestart =>
                            (restarts, itersSinceRestart, primalWeight, ratioLastTwo,
                             sumWX, sumWY, scoreAtLastRestart, scoreAtLastTrial)
                        | FixedFrequency _ =>
                            if isFixedRestartDue then
                              let val pwNew = performRestart (true, primalWeight)
                              in (restarts + 1, 0, pwNew, 1.0, 0.0, 0.0, C.inf, C.inf) end
                            else
                              (restarts, itersSinceRestart, primalWeight, ratioLastTwo,
                               sumWX, sumWY, scoreAtLastRestart, scoreAtLastTrial)
                        | AdaptiveRestart =>
                            if isMajor andalso hasAvg then
                              let
                                val evCur =
                                  case evCurOpt of
                                    SOME e => e
                                  | NONE => evalCandidate (curX, curY,
                                              if stepRule = MalitskyPock then SOME curPrimalProd else NONE,
                                              SOME curDualProd)
                                val evAvg =
                                  case evAvgOpt of
                                    SOME e => e
                                  | NONE => evalCandidate (avgX, avgY, NONE, NONE)
                                val scoreAvg = #kktScore evAvg
                                val scoreCur = #kktScore evCur
                                val useAvg = scoreAvg <= scoreCur
                                val bestScore = if useAvg then scoreAvg else scoreCur
                                val sufficient = bestScore <= 0.2 * scoreAtLastRestart
                                val necessary =
                                  bestScore <= 0.8 * scoreAtLastRestart andalso
                                  bestScore > scoreAtLastTrial
                                val artificial =
                                  Real.fromInt itersSinceRestart >= 0.36 * Real.fromInt iter
                              in
                                if sufficient orelse necessary orelse artificial then
                                  let val pwNew = performRestart (useAvg, primalWeight)
                                  in (restarts + 1, 0, pwNew, 1.0, 0.0, 0.0, bestScore, C.inf) end
                                else
                                  (restarts, itersSinceRestart, primalWeight, ratioLastTwo,
                                   sumWX, sumWY, scoreAtLastRestart, bestScore)
                              end
                            else
                              (restarts, itersSinceRestart, primalWeight, ratioLastTwo,
                               sumWX, sumWY, scoreAtLastRestart, scoreAtLastTrial)

                      val outcome =
                        case stepRule of
                          AdaptiveLinesearch =>
                            takeAdaptiveStep (stepSize, pw', iter, totalRejected, itersSince', swx', swy')
                        | MalitskyPock =>
                            takeMalitskyPockStep (stepSize, pw', ratio', itersSince', swx', swy')
                        | ConstantStep =>
                            takeConstantStep (stepSize, pw', itersSince', swx', swy')
                    in
                      case outcome of
                        StepOk r =>
                          mainLoop (iter + 1,
                                    halfPasses + #halfPassesAdded r,
                                    totalRejected + #rejectedAdded r,
                                    restarts',
                                    itersSince' + 1,
                                    #stepSize r,
                                    pw',
                                    #ratioLastTwo r,
                                    #sumWeightsX r,
                                    #sumWeightsY r,
                                    scoreRest',
                                    scoreTrial',
                                    #forceStop r,
                                    unbChecksWaited)
                      | StepNumericalStop r =>
                          let
                            val (swxStop, swyStop) =
                              if #resetAvg r then
                                (copyArrInPlace (curX, avgX);
                                 copyArrInPlace (curY, avgY);
                                 (1.0, 1.0))
                              else (swx', swy')
                          in
                            mainLoop (iter,
                                      halfPasses + #halfPassesAdded r,
                                      totalRejected + #rejectedAdded r,
                                      restarts',
                                      itersSince',
                                      #stepSize r,
                                      pw',
                                      ratio',
                                      swxStop,
                                      swyStop,
                                      scoreRest',
                                      scoreTrial',
                                      true,
                                      unbChecksWaited)
                          end
                    end
                in
                  if not needCheck then
                    continueAfterCheck (NONE, NONE)
                  else
                    let
                      val evCur =
                        if iter = 0 then initEval
                        else evalCandidate (curX, curY,
                               if stepRule = MalitskyPock then SOME curPrimalProd else NONE,
                               SOME curDualProd)
                      val evAvgOpt =
                        if hasAvg then SOME (evalCandidate (avgX, avgY, NONE, NONE))
                        else NONE
                      val avgWins =
                        case evAvgOpt of
                          SOME evA => #isOptimal evA
                        | NONE => false
                      val (bestX, bestY, bestEv) =
                        case evAvgOpt of
                          SOME evA =>
                            if #kktScore evA <= #kktScore evCur then (avgX, avgY, evA)
                            else (curX, curY, evCur)
                        | NONE => (curX, curY, evCur)
                    in
                      if avgWins then
                        buildSolution (Optimal, avgX, avgY, valOf evAvgOpt,
                                       iter, halfPasses, restarts, NONE, NONE)
                      else if #isOptimal evCur then
                        buildSolution (Optimal, curX, curY, evCur,
                                       iter, halfPasses, restarts, NONE, NONE)
                      else
                        case (if iter > 0 then findDualRay (hasAvg, true) else NONE) of
                          SOME dRay =>
                            buildSolution (Infeasible, bestX, bestY, bestEv,
                                           iter, halfPasses, restarts, SOME dRay, NONE)
                        | NONE =>
                            let
                              val pRayOpt = if iter > 0 then findPrimalRay (hasAvg, true) else NONE
                              val primalFeasWitnessed =
                                #pOk evCur orelse
                                (case evAvgOpt of SOME evA => #pOk evA | NONE => false) orelse
                                (#pL2 bestEv <= 1.0e~4 * (1.0 + normBL2))
                            in
                              case pRayOpt of
                                SOME pRay =>
                                  if primalFeasWitnessed then
                                    buildSolution (Unbounded, bestX, bestY, bestEv,
                                                   iter, halfPasses, restarts, NONE, SOME pRay)
                                  else if hitIterLimit orelse hitKktLimit orelse forceStop orelse
                                          unbChecksWaited >= 4 then
                                    buildSolution (InfeasibleOrUnbounded, bestX, bestY, bestEv,
                                                   iter, halfPasses, restarts, NONE, SOME pRay)
                                  else
                                    (* Give a few checks to resolve whether a Farkas ray or primal feasibility appears. *)
                                    let
                                      val outcome =
                                        case stepRule of
                                          AdaptiveLinesearch =>
                                            takeAdaptiveStep (stepSize, primalWeight, iter, totalRejected,
                                                              itersSinceRestart, sumWX, sumWY)
                                        | MalitskyPock =>
                                            takeMalitskyPockStep (stepSize, primalWeight, ratioLastTwo,
                                                                  itersSinceRestart, sumWX, sumWY)
                                        | ConstantStep =>
                                            takeConstantStep (stepSize, primalWeight,
                                                              itersSinceRestart, sumWX, sumWY)
                                    in
                                      case outcome of
                                        StepOk r =>
                                          mainLoop (iter + 1,
                                                    halfPasses + #halfPassesAdded r,
                                                    totalRejected + #rejectedAdded r,
                                                    restarts,
                                                    itersSinceRestart + 1,
                                                    #stepSize r,
                                                    primalWeight,
                                                    #ratioLastTwo r,
                                                    #sumWeightsX r,
                                                    #sumWeightsY r,
                                                    scoreAtLastRestart,
                                                    scoreAtLastTrial,
                                                    #forceStop r,
                                                    unbChecksWaited + 1)
                                      | StepNumericalStop r =>
                                          buildSolution (InfeasibleOrUnbounded, bestX, bestY, bestEv,
                                                         iter, halfPasses + #halfPassesAdded r,
                                                         restarts, NONE, SOME pRay)
                                    end
                              | NONE =>
                                  if hitIterLimit orelse hitKktLimit then
                                    buildSolution (MaxIter, bestX, bestY, bestEv,
                                                   iter, halfPasses, restarts, NONE, NONE)
                                  else if forceStop then
                                    buildSolution (Stalled, bestX, bestY, bestEv,
                                                   iter, halfPasses, restarts, NONE, NONE)
                                  else
                                    continueAfterCheck (SOME evCur, evAvgOpt)
                            end
                    end
                end
            in
              mainLoop (0, 0, 0, 0, 0, initStepSize, initPrimalWeight, 1.0,
                        0.0, 0.0, #kktScore initEval, C.inf, false, 0)
            end
        end
    end

  (* ================================================================
     6. Public Entry Points
     ================================================================ *)

  fun solve (opts : options) (prob : problem) : solution =
    solveCore (opts, NONE, prob)

  fun solveFromStart (opts : options) (start : {x0 : RealVector.vector, y0 : RealVector.vector})
                     (prob : problem) : solution =
    solveCore (opts, SOME start, prob)

  fun solveLp (opts : options) (prob : OptLp.problem) : solution =
    solveCore (opts, NONE, {
      sense = #sense prob,
      q = NONE,
      c = #c prob,
      objOffset = #objOffset prob,
      a = #a prob,
      rowLower = #rowLower prob,
      rowUpper = #rowUpper prob,
      colLower = #colLower prob,
      colUpper = #colUpper prob
    })
end
