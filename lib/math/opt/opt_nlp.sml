(* Smooth nonlinear programming (NLP) solvers: IPOPT-class filter-line-search
   interior-point method over `SparseLdlt` with exact Sylvester inertia
   regularization, SNOPT-class active-set SQP over `OptQp`, PHR augmented
   Lagrangian, Trust-Region Newton-CG (Steihaug-Toint) / SR1, and FOAS
   box-constrained L-BFGS-B.

   Implements: OPT_NLP *)
structure OptNlp :> OPT_NLP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype method =
      Ipm
    | Sqp
    | Alm
    | TrustRegion
    | Foas
    | Auto

  datatype hessian_mode =
      ExactHessian
    | Lbfgs
    | Sr1
    | FiniteDiff

  type problem = {
    sense : sense,
    n : int,
    m : int,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    conLower : RealVector.vector,
    conUpper : RealVector.vector,
    evalObj : RealVector.vector -> real,
    evalGrad : (RealVector.vector -> RealVector.vector) option,
    evalCon : (RealVector.vector -> RealVector.vector) option,
    evalJac : (RealVector.vector -> SparseMat.f64) option,
    evalHessLag : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
    linA : SparseMat.f64 option,
    linLower : RealVector.vector option,
    linUpper : RealVector.vector option
  }

  type options = {
    method : method,
    hessianMode : hessian_mode,
    tolFeas : real,
    tolOpt : real,
    tolComp : real,
    maxIter : int,
    maxFuncEvals : int,
    initMu : real,
    initTrustRadius : real,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    objVal : real,
    x : RealVector.vector,
    yCon : RealVector.vector,
    yLin : RealVector.vector,
    zLower : RealVector.vector,
    zUpper : RealVector.vector,
    primalRes : real,
    dualRes : real,
    compRes : real,
    iterations : int,
    funcEvals : int
  }

  val defaultOptions : options = {
    method = Auto,
    hessianMode = ExactHessian,
    tolFeas = 1.0e~7,
    tolOpt = 1.0e~7,
    tolComp = 1.0e~7,
    maxIter = 500,
    maxFuncEvals = 10000,
    initMu = 0.1,
    initTrustRadius = 1.0,
    limits = L.default
  }

  (* ================================================================
     Validation & Unified Evaluation Harness
     ================================================================ *)

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
      else if not (Real.isFinite (#tolOpt opts)) orelse #tolOpt opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolOpt must be finite and positive")
      else if not (Real.isFinite (#tolComp opts)) orelse #tolComp opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolComp must be finite and positive")
      else if #maxIter opts <= 0 then
        E.fail (E.InvalidConfig, "maxIter must be positive")
      else if #maxFuncEvals opts <= 0 then
        E.fail (E.InvalidConfig, "maxFuncEvals must be positive")
      else if not (Real.isFinite (#initMu opts)) orelse #initMu opts <= 0.0 then
        E.fail (E.InvalidConfig, "initMu must be finite and positive")
      else if not (Real.isFinite (#initTrustRadius opts)) orelse #initTrustRadius opts <= 0.0 then
        E.fail (E.InvalidConfig, "initTrustRadius must be finite and positive")
      else ()
    end

  (* Internal normalized minimization problem merging linear constraints into total constraints *)
  type norm_prob = {
    n : int,
    mNl : int,
    mLin : int,
    mTot : int,
    sign : real,
    x0 : RealVector.vector,
    colLo : RealVector.vector,
    colHi : RealVector.vector,
    conLo : RealVector.vector,
    conHi : RealVector.vector,
    linA : SparseMat.f64 option,
    evalF : RealVector.vector -> real,
    evalG : RealVector.vector -> RealVector.vector,
    evalC : RealVector.vector -> RealVector.vector,
    evalJ : RealVector.vector -> SparseMat.f64,
    evalHL : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
    evalCount : int ref,
    maxEvals : int
  }

  fun fdGrad (f : RealVector.vector -> real, x : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length x
      val arr = C.vecToArr x
      val out = RealArray.array (n, 0.0)
      fun loop j =
        if j >= n then ()
        else
          let
            val xj = RealArray.sub (arr, j)
            val h = C.cbrtEps * Real.max (1.0, Real.abs xj)
            val () = RealArray.update (arr, j, xj + h)
            val fp = f (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj - h)
            val fm = f (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj)
            val g = (fp - fm) / (2.0 * h)
          in
            if Real.isFinite g then RealArray.update (out, j, g)
            else E.fail (E.NonFiniteInput, "finite-difference gradient produced non-finite value");
            loop (j + 1)
          end
    in
      loop 0;
      RealArray.vector out
    end

  fun fdJac (cFn : RealVector.vector -> RealVector.vector, m : int, x : RealVector.vector) : SparseMat.f64 =
    let
      val n = RealVector.length x
      val arr = C.vecToArr x
      val trips = ref ([] : (int * int * real) list)
      fun colLoop j =
        if j >= n then ()
        else
          let
            val xj = RealArray.sub (arr, j)
            val h = C.cbrtEps * Real.max (1.0, Real.abs xj)
            val () = RealArray.update (arr, j, xj + h)
            val cp = cFn (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj - h)
            val cm = cFn (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj)
            fun rowLoop i =
              if i >= m then ()
              else
                let val d = (RealVector.sub (cp, i) - RealVector.sub (cm, i)) / (2.0 * h)
                in
                  if not (Real.isFinite d) then
                    E.fail (E.NonFiniteInput, "finite-difference Jacobian produced non-finite value")
                  else if Real.abs d > 0.0 then
                    trips := (i, j, d) :: !trips
                  else ();
                  rowLoop (i + 1)
                end
          in
            rowLoop 0;
            colLoop (j + 1)
          end
    in
      colLoop 0;
      SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = !trips}
    end

  fun fdHessLag (np : norm_prob, x : RealVector.vector, sigma : real, y : RealVector.vector) : SparseMat.f64 =
    let
      val n = #n np
      fun gradLag xv =
        let
          val g = #evalG np xv
          val jMat = #evalJ np xv
          val jty = if #mTot np = 0 then C.zerosVec n else C.spmvTSafe (jMat, y)
        in
          RealVector.tabulate (n, fn j => sigma * RealVector.sub (g, j) + RealVector.sub (jty, j))
        end
      val arr = C.vecToArr x
      val hDense = RealArray.array (n * n, 0.0)
      fun colLoop j =
        if j >= n then ()
        else
          let
            val xj = RealArray.sub (arr, j)
            val h = 1.0e~5 * Real.max (1.0, Real.abs xj)
            val () = RealArray.update (arr, j, xj + h)
            val gp = gradLag (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj - h)
            val gm = gradLag (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj)
            fun rowLoop i =
              if i >= n then ()
              else
                let val d = (RealVector.sub (gp, i) - RealVector.sub (gm, i)) / (2.0 * h)
                in
                  RealArray.update (hDense, i * n + j, d);
                  rowLoop (i + 1)
                end
          in
            rowLoop 0;
            colLoop (j + 1)
          end
      val () = colLoop 0
      val trips = ref ([] : (int * int * real) list)
      fun symI i =
        if i >= n then ()
        else
          let
            fun symJ j =
              if j >= n then ()
              else
                let
                  val v = 0.5 * (RealArray.sub (hDense, i * n + j) + RealArray.sub (hDense, j * n + i))
                in
                  if Real.abs v > 0.0 then
                    (trips := (i, j, v) :: !trips;
                     if i <> j then trips := (j, i, v) :: !trips else ())
                  else ();
                  symJ (j + 1)
                end
          in symJ i; symI (i + 1) end
      val () = symI 0
    in
      SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = !trips}
    end

  fun normalizeProblem (opts : options, prob : problem) : norm_prob =
    let
      val lim = #limits opts
      val n = #n prob
      val mNl = #m prob
      val () =
        if n < 0 then E.fail (E.InvalidModel, "n must be non-negative")
        else if mNl < 0 then E.fail (E.InvalidModel, "m must be non-negative")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds OptLimits.maxVars")
        else ()
      val () =
        if RealVector.length (#x0 prob) <> n then
          E.fail (E.ShapeMismatch, "x0 length must equal n")
        else (C.checkFiniteVec ("x0", #x0 prob);
              C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n);
              C.checkBoundVecs ("con", #conLower prob, #conUpper prob, mNl))
      val () =
        if mNl > 0 andalso not (isSome (#evalCon prob)) then
          E.fail (E.InvalidModel, "evalCon is required when m > 0")
        else ()
      val (mLin, linAOpt, linLo, linHi) =
        case (#linA prob, #linLower prob, #linUpper prob) of
          (NONE, NONE, NONE) => (0, NONE, C.zerosVec 0, C.zerosVec 0)
        | (SOME a, SOME lo, SOME hi) =>
            let
              val (mr, nc) = SparseMat.shape a
              val () =
                if nc <> n then E.fail (E.ShapeMismatch, "linA column count must equal n")
                else if SparseMat.nnz a > #maxNnz lim then E.fail (E.LimitExceeded, "linA nnz exceeds maxNnz")
                else (C.checkFiniteSparse ("linA", a);
                      C.checkBoundVecs ("lin", lo, hi, mr))
            in (mr, SOME a, lo, hi) end
        | _ => E.fail (E.InvalidModel, "linA, linLower, and linUpper must all be SOME or all NONE")
      val mTot = mNl + mLin
      val () =
        if mTot > #maxCons lim then E.fail (E.LimitExceeded, "total constraints exceed OptLimits.maxCons")
        else ()
      val conLo = RealVector.tabulate (mTot, fn i =>
        if i < mNl then RealVector.sub (#conLower prob, i)
        else RealVector.sub (linLo, i - mNl))
      val conHi = RealVector.tabulate (mTot, fn i =>
        if i < mNl then RealVector.sub (#conUpper prob, i)
        else RealVector.sub (linHi, i - mNl))
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals lim)

      fun evalF (x : RealVector.vector) : real =
        let
          val () = evalCount := !evalCount + 1
          val v = sign * (#evalObj prob x)
        in
          if Real.isFinite v then v
          else E.fail (E.NonFiniteInput, "evalObj returned non-finite value")
        end

      fun evalG (x : RealVector.vector) : RealVector.vector =
        case #evalGrad prob of
          SOME gFn =>
            let
              val g = gFn x
              val () =
                if RealVector.length g <> n then E.fail (E.ShapeMismatch, "evalGrad length must equal n")
                else C.checkFiniteVec ("evalGrad", g)
            in
              if Real.== (sign, 1.0) then g else RealVector.map (fn z => ~z) g
            end
        | NONE => fdGrad (evalF, x)

      fun evalCNl (x : RealVector.vector) : RealVector.vector =
        if mNl = 0 then C.zerosVec 0
        else
          let
            val cFn = valOf (#evalCon prob)
            val c = cFn x
            val () =
              if RealVector.length c <> mNl then E.fail (E.ShapeMismatch, "evalCon length must equal m")
              else C.checkFiniteVec ("evalCon", c)
          in c end

      fun evalC (x : RealVector.vector) : RealVector.vector =
        if mTot = 0 then C.zerosVec 0
        else
          let
            val cNl = evalCNl x
            val cLin =
              case linAOpt of
                NONE => C.zerosVec 0
              | SOME a => C.spmvSafe (a, x)
          in
            RealVector.tabulate (mTot, fn i =>
              if i < mNl then RealVector.sub (cNl, i) else RealVector.sub (cLin, i - mNl))
          end

      val linTrips =
        case linAOpt of
          NONE => []
        | SOME a => List.map (fn (r, c, v) => (r + mNl, c, v)) (C.sparseToTriplets a)

      fun evalJ (x : RealVector.vector) : SparseMat.f64 =
        if mTot = 0 then SparseMat.empty TensorDtype.f64 (0, n)
        else
          let
            val nlTrips =
              if mNl = 0 then []
              else
                let
                  val jNl =
                    case #evalJac prob of
                      SOME jFn =>
                        let
                          val jm = jFn x
                          val (r, c) = SparseMat.shape jm
                          val () =
                            if r <> mNl orelse c <> n then
                              E.fail (E.ShapeMismatch, "evalJac shape must be [m, n]")
                            else C.checkFiniteSparse ("evalJac", jm)
                        in jm end
                    | NONE => fdJac (evalCNl, mNl, x)
                in C.sparseToTriplets jNl end
          in
            SparseMat.fromTriplets TensorDtype.f64 {
              rows = mTot, cols = n, entries = nlTrips @ linTrips
            }
          end

      val evalHLOpt =
        case #evalHessLag prob of
          NONE => NONE
        | SOME hFn =>
            SOME (fn (x, sigma, yTot) =>
              let
                val yNl = RealVector.tabulate (mNl, fn i => RealVector.sub (yTot, i))
                val hm = hFn (x, sign * sigma, yNl)
                val (r, c) = SparseMat.shape hm
                val () =
                  if r <> n orelse c <> n then
                    E.fail (E.ShapeMismatch, "evalHessLag shape must be [n, n]")
                  else C.checkFiniteSparse ("evalHessLag", hm)
              in C.symmetrizeSparse hm end)
    in
      {n = n, mNl = mNl, mLin = mLin, mTot = mTot, sign = sign,
       x0 = #x0 prob, colLo = #colLower prob, colHi = #colUpper prob,
       conLo = conLo, conHi = conHi, linA = linAOpt,
       evalF = evalF, evalG = evalG, evalC = evalC, evalJ = evalJ,
       evalHL = evalHLOpt, evalCount = evalCount, maxEvals = maxEvals}
    end

  fun checkBoundsFeasible (lo : RealVector.vector, hi : RealVector.vector) : bool =
    let
      val n = RealVector.length lo
      fun go i =
        if i >= n then true
        else if RealVector.sub (lo, i) > RealVector.sub (hi, i) + 1.0e~12 then false
        else go (i + 1)
    in go 0 end

  fun projectBox (lo : RealVector.vector, hi : RealVector.vector, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn i =>
      C.clamp (RealVector.sub (lo, i), RealVector.sub (hi, i), RealVector.sub (x, i)))

  fun primalViolation (np : norm_prob, x : RealVector.vector, c : RealVector.vector) : real =
    let
      val n = #n np
      val m = #mTot np
      fun vBox (j, mx) =
        if j >= n then mx
        else
          let
            val xj = RealVector.sub (x, j)
            val lo = RealVector.sub (#colLo np, j)
            val hi = RealVector.sub (#colHi np, j)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - xj) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, xj - hi) else 0.0
          in vBox (j + 1, Real.max (mx, Real.max (v1, v2))) end
      fun vCon (i, mx) =
        if i >= m then mx
        else
          let
            val ci = RealVector.sub (c, i)
            val lo = RealVector.sub (#conLo np, i)
            val hi = RealVector.sub (#conHi np, i)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - ci) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, ci - hi) else 0.0
          in vCon (i + 1, Real.max (mx, Real.max (v1, v2))) end
    in
      vCon (0, vBox (0, 0.0))
    end

  fun l1Violation (np : norm_prob, x : RealVector.vector, c : RealVector.vector) : real =
    let
      val n = #n np
      val m = #mTot np
      fun vBox (j, acc) =
        if j >= n then acc
        else
          let
            val xj = RealVector.sub (x, j)
            val lo = RealVector.sub (#colLo np, j)
            val hi = RealVector.sub (#colHi np, j)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - xj) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, xj - hi) else 0.0
          in vBox (j + 1, acc + v1 + v2) end
      fun vCon (i, acc) =
        if i >= m then acc
        else
          let
            val ci = RealVector.sub (c, i)
            val lo = RealVector.sub (#conLo np, i)
            val hi = RealVector.sub (#conHi np, i)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - ci) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, ci - hi) else 0.0
          in vCon (i + 1, acc + v1 + v2) end
    in
      vCon (0, vBox (0, 0.0))
    end

  (* Compute exact KKT residuals (primalRes, dualRes, compRes) *)
  fun computeKkt (np : norm_prob, x : RealVector.vector, y : RealVector.vector,
                  zL : RealVector.vector, zU : RealVector.vector) : {pRes : real, dRes : real, cRes : real} =
    let
      val n = #n np
      val m = #mTot np
      val g = #evalG np x
      val c = #evalC np x
      val jMat = #evalJ np x
      val jty = if m = 0 then C.zerosVec n else C.spmvTSafe (jMat, y)
      val pRes = primalViolation (np, x, c)
      fun dLoop (j, mx) =
        if j >= n then mx
        else
          let
            val r = RealVector.sub (g, j) + RealVector.sub (jty, j)
                    - RealVector.sub (zL, j) + RealVector.sub (zU, j)
          in dLoop (j + 1, Real.max (mx, Real.abs r)) end
      val dRes = dLoop (0, 0.0)
      fun cBox (j, mx) =
        if j >= n then mx
        else
          let
            val xj = RealVector.sub (x, j)
            val lo = RealVector.sub (#colLo np, j)
            val hi = RealVector.sub (#colHi np, j)
            val zl = RealVector.sub (zL, j)
            val zu = RealVector.sub (zU, j)
            val c1 = if Real.isFinite lo then Real.abs (zl * (xj - lo)) else Real.abs zl
            val c2 = if Real.isFinite hi then Real.abs (zu * (hi - xj)) else Real.abs zu
          in cBox (j + 1, Real.max (mx, Real.max (c1, c2))) end
      fun cCon (i, mx) =
        if i >= m then mx
        else
          let
            val ci = RealVector.sub (c, i)
            val lo = RealVector.sub (#conLo np, i)
            val hi = RealVector.sub (#conHi np, i)
            val yi = RealVector.sub (y, i)
            val isEq = Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12
            val cm =
              if isEq then 0.0
              else if yi > 0.0 andalso Real.isFinite hi then Real.abs (yi * (hi - ci))
              else if yi < 0.0 andalso Real.isFinite lo then Real.abs ((~yi) * (ci - lo))
              else if Real.abs yi > 0.0 then Real.abs yi
              else 0.0
          in cCon (i + 1, Real.max (mx, cm)) end
      val cRes = cCon (0, cBox (0, 0.0))
    in
      {pRes = pRes, dRes = dRes, cRes = cRes}
    end

  fun makeSolution (np : norm_prob, st : status, x : RealVector.vector,
                    yTot : RealVector.vector, zL : RealVector.vector, zU : RealVector.vector,
                    iters : int) : solution =
    let
      val fVal = (#sign np) * (#evalF np x)
      val {pRes, dRes, cRes} = computeKkt (np, x, yTot, zL, zU)
      val yCon = RealVector.tabulate (#mNl np, fn i => RealVector.sub (yTot, i))
      val yLin = RealVector.tabulate (#mLin np, fn i => RealVector.sub (yTot, #mNl np + i))
    in
      {status = st, objVal = fVal, x = x, yCon = yCon, yLin = yLin,
       zLower = zL, zUpper = zU, primalRes = pRes, dualRes = dRes,
       compRes = cRes, iterations = iters, funcEvals = !(#evalCount np)}
    end

  (* Recover box multipliers zL, zU from gradient of Lagrangian for box-only problems *)
  fun recoverBoxDuals (lo : RealVector.vector, hi : RealVector.vector,
                       x : RealVector.vector, g : RealVector.vector, tol : real)
      : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length x
      val zL = RealArray.array (n, 0.0)
      val zU = RealArray.array (n, 0.0)
      val bTol = Real.max (1.0e~6, 100.0 * tol)
      fun loop j =
        if j >= n then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val lj = RealVector.sub (lo, j)
            val uj = RealVector.sub (hi, j)
            val gj = RealVector.sub (g, j)
            val atLo = Real.isFinite lj andalso (xj - lj) <= bTol * Real.max (1.0, Real.abs lj)
            val atHi = Real.isFinite uj andalso (uj - xj) <= bTol * Real.max (1.0, Real.abs uj)
          in
            if atLo andalso atHi then
              if gj >= 0.0 then RealArray.update (zL, j, gj)
              else RealArray.update (zU, j, ~gj)
            else if atLo andalso gj > 0.0 then
              RealArray.update (zL, j, gj)
            else if atHi andalso gj < 0.0 then
              RealArray.update (zU, j, ~gj)
            else ();
            loop (j + 1)
          end
    in
      loop 0;
      (RealArray.vector zL, RealArray.vector zU)
    end

  (* Dense Powell-damped BFGS update on symmetric [n, n] matrix B stored as RealArray *)
  fun bfgsDampedUpdate (n : int, bArr : RealArray.array,
                        s : RealVector.vector, y : RealVector.vector) : unit =
    let
      val bs = RealArray.array (n, 0.0)
      fun compBs i =
        if i >= n then ()
        else
          let
            val base = i * n
            fun go (j, acc) =
              if j >= n then acc
              else go (j + 1, acc + RealArray.sub (bArr, base + j) * RealVector.sub (s, j))
          in RealArray.update (bs, i, go (0, 0.0)); compBs (i + 1) end
      val () = compBs 0
      val sbs = C.dotArrVec (bs, s)
      val sy = C.dot (s, y)
    in
      if sbs <= 1.0e~18 then ()
      else
        let
          val theta =
            if sy >= 0.2 * sbs then 1.0
            else (0.8 * sbs) / (sbs - sy)
          val r = RealVector.tabulate (n, fn i =>
            theta * RealVector.sub (y, i) + (1.0 - theta) * RealArray.sub (bs, i))
          val sr = C.dot (s, r)
        in
          if sr <= 1.0e~18 then ()
          else
            let
              fun updI i =
                if i >= n then ()
                else
                  let
                    val bsi = RealArray.sub (bs, i)
                    val ri = RealVector.sub (r, i)
                    val base = i * n
                    fun updJ j =
                      if j >= n then ()
                      else
                        let
                          val bsj = RealArray.sub (bs, j)
                          val rj = RealVector.sub (r, j)
                          val cur = RealArray.sub (bArr, base + j)
                          val nxt = cur - (bsi * bsj) / sbs + (ri * rj) / sr
                        in
                          RealArray.update (bArr, base + j, nxt);
                          updJ (j + 1)
                        end
                  in updJ 0; updI (i + 1) end
            in updI 0 end
        end
    end

  (* Symmetric Rank-1 (SR1) update on symmetric [n, n] matrix B stored as RealArray *)
  fun sr1Update (n : int, bArr : RealArray.array,
                 s : RealVector.vector, y : RealVector.vector) : unit =
    let
      val diff = RealVector.tabulate (n, fn i =>
        let
          val base = i * n
          fun go (j, acc) =
            if j >= n then acc
            else go (j + 1, acc + RealArray.sub (bArr, base + j) * RealVector.sub (s, j))
        in RealVector.sub (y, i) - go (0, 0.0) end)
      val denom = C.dot (s, diff)
      val sn = C.norm2 s
      val dn = C.norm2 diff
    in
      if Real.abs denom <= 1.0e~8 * sn * dn orelse Real.abs denom <= 1.0e~20 then ()
      else
        let
          fun updI i =
            if i >= n then ()
            else
              let
                val di = RealVector.sub (diff, i)
                val base = i * n
                fun updJ j =
                  if j >= n then ()
                  else
                    let val dj = RealVector.sub (diff, j)
                    in
                      RealArray.update (bArr, base + j, RealArray.sub (bArr, base + j) + (di * dj) / denom);
                      updJ (j + 1)
                    end
              in updJ 0; updI (i + 1) end
        in updI 0 end
    end

  fun eyeDenseArr (n : int) : RealArray.array =
    let
      val arr = RealArray.array (n * n, 0.0)
      fun loop i = if i >= n then () else (RealArray.update (arr, i * n + i, 1.0); loop (i + 1))
    in loop 0; arr end

  fun denseArrToSparse (n : int, arr : RealArray.array) : SparseMat.f64 =
    let
      val trips = ref ([] : (int * int * real) list)
      fun loopI i =
        if i >= n then ()
        else
          let
            val base = i * n
            fun loopJ j =
              if j >= n then ()
              else
                let val v = 0.5 * (RealArray.sub (arr, base + j) + RealArray.sub (arr, j * n + i))
                in
                  if Real.abs v > 1.0e~16 then
                    (trips := (i, j, v) :: !trips;
                     if i <> j then trips := (j, i, v) :: !trips else ())
                  else ();
                  loopJ (j + 1)
                end
          in loopJ i; loopI (i + 1) end
    in
      loopI 0;
      SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = !trips}
    end

  (* ================================================================
     1. FOAS: First-Order Active-Set Box-Constrained Solver (`e04kf`)
     ================================================================ *)

  fun solveFoas (opts : options, np : norm_prob) : solution =
    let
      val n = #n np
      val () =
        if #mTot np > 0 then
          E.fail (E.UnsupportedProblemClass, "OptNlp.foas only supports box-constrained or unconstrained problems")
        else ()
    in
      if n = 0 then
        makeSolution (np, Optimal, C.zerosVec 0, C.zerosVec 0, C.zerosVec 0, C.zerosVec 0, 0)
      else if not (checkBoundsFeasible (#colLo np, #colHi np)) then
        makeSolution (np, Infeasible, #x0 np, C.zerosVec 0, C.zerosVec 0, C.zerosVec 0, 0)
      else
        let
          val xInit = projectBox (#colLo np, #colHi np, #x0 np)
          val loOpt = Vector.tabulate (n, fn j =>
            let val v = RealVector.sub (#colLo np, j)
            in if Real.isFinite v then SOME v else NONE end)
          val hiOpt = Vector.tabulate (n, fn j =>
            let val v = RealVector.sub (#colHi np, j)
            in if Real.isFinite v then SOME v else NONE end)
          val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
          val res = Optimize.lbfgsB {
            objective = #evalF np,
            grad = #evalG np,
            initial = xInit,
            lower = loOpt,
            upper = hiOpt,
            historySize = 10,
            gradTol = #tolOpt opts,
            stepTol = Real.min (1.0e~12, #tolOpt opts * 1.0e~3),
            maxIter = maxIters
          }
          val xSol = projectBox (#colLo np, #colHi np, #params res)
          val gSol = #evalG np xSol
          val (zL, zU) = recoverBoxDuals (#colLo np, #colHi np, xSol, gSol, #tolOpt opts)
          val kkt = computeKkt (np, xSol, C.zerosVec 0, zL, zU)
          val st =
            if #pRes kkt <= #tolFeas opts andalso #dRes kkt <= #tolOpt opts * 10.0
               andalso #cRes kkt <= #tolComp opts * 10.0 then Optimal
            else if #converged res then Optimal
            else if #iterations res >= maxIters then MaxIter
            else if !(#evalCount np) >= #maxEvals np then MaxEvals
            else Suboptimal
        in
          makeSolution (np, st, xSol, C.zerosVec 0, zL, zU, #iterations res)
        end
    end

  (* ================================================================
     2. IPOPT-class Filter-Line-Search Primal-Dual Interior-Point NLP
        over `SparseLdlt` with Exact Sylvester Inertia Regularization
     ================================================================ *)

  fun pushInterior (x : real, lo : real, hi : real) : real =
    let
      val hasLo = Real.isFinite lo
      val hasHi = Real.isFinite hi
    in
      if hasLo andalso hasHi then
        let
          val span = hi - lo
          val margin = Real.min (0.01 * Real.max (1.0, Real.max (Real.abs lo, Real.abs hi)), 0.1 * span)
        in C.clamp (lo + margin, hi - margin, x) end
      else if hasLo then
        let val margin = 0.01 * Real.max (1.0, Real.abs lo)
        in Real.max (lo + margin, x) end
      else if hasHi then
        let val margin = 0.01 * Real.max (1.0, Real.abs hi)
        in Real.min (hi - margin, x) end
      else x
    end

  fun solveIpm (opts : options, np : norm_prob) : solution =
    let
      val n = #n np
      val mTot = #mTot np
    in
      if n = 0 then
        makeSolution (np, Optimal, C.zerosVec 0, C.zerosVec mTot, C.zerosVec 0, C.zerosVec 0, 0)
      else if not (checkBoundsFeasible (#colLo np, #colHi np))
              orelse not (checkBoundsFeasible (#conLo np, #conHi np)) then
        makeSolution (np, Infeasible, #x0 np, C.zerosVec mTot, C.zerosVec n, C.zerosVec n, 0)
      else
        let
          (* Classify variables (fixed vs bounded) and constraints (equality vs inequality with slack) *)
          val fixedVarsRev = ref ([] : (int * real) list)
          val isFixedVar = Array.array (n, false)
          val () =
            let
              fun scan j =
                if j >= n then ()
                else
                  let
                    val lo = RealVector.sub (#colLo np, j)
                    val hi = RealVector.sub (#colHi np, j)
                  in
                    if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                      (Array.update (isFixedVar, j, true);
                       fixedVarsRev := (j, 0.5 * (lo + hi)) :: !fixedVarsRev)
                    else ();
                    scan (j + 1)
                  end
            in scan 0 end
          val fixedVars = Vector.fromList (List.rev (!fixedVarsRev))
          val nFixed = Vector.length fixedVars

          (* Map each original constraint i in 0..mTot-1:
             - if both bounds infinite: skip
             - if equality (hi - lo <= 1e~12): equality row with no slack
             - else: equality row c_i(x) - s_k = 0 with slack variable s_k in [lo, hi] *)
          datatype con_map =
              ConFree
            | ConEq of {eqIdx : int, rhs : real}
            | ConSlack of {eqIdx : int, slackIdx : int, lo : real, hi : real}

          val eqCount = ref 0
          val slackCount = ref 0
          val slackLoRev = ref ([] : real list)
          val slackHiRev = ref ([] : real list)
          val eqToOrigRev = ref ([] : int list) (* >= 0 for original con i, ~1-k for fixed var k *)
          val conMaps = Vector.tabulate (mTot, fn i =>
            let
              val lo = RealVector.sub (#conLo np, i)
              val hi = RealVector.sub (#conHi np, i)
            in
              if not (Real.isFinite lo) andalso not (Real.isFinite hi) then ConFree
              else if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                let val e = !eqCount
                in eqCount := e + 1; eqToOrigRev := i :: !eqToOrigRev;
                   ConEq {eqIdx = e, rhs = 0.5 * (lo + hi)} end
              else
                let
                  val e = !eqCount
                  val s = !slackCount
                in
                  eqCount := e + 1;
                  slackCount := s + 1;
                  eqToOrigRev := i :: !eqToOrigRev;
                  slackLoRev := lo :: !slackLoRev;
                  slackHiRev := hi :: !slackHiRev;
                  ConSlack {eqIdx = e, slackIdx = s, lo = lo, hi = hi}
                end
            end)

          val mConEq = !eqCount
          val () =
            let
              fun addFix k =
                if k >= nFixed then ()
                else (eqToOrigRev := (~1 - k) :: !eqToOrigRev; eqCount := !eqCount + 1; addFix (k + 1))
            in addFix 0 end

          val nSlacks = !slackCount
          val bigN = n + nSlacks
          val bigM = !eqCount
          val slackLoVec = RealVector.fromList (List.rev (!slackLoRev))
          val slackHiVec = RealVector.fromList (List.rev (!slackHiRev))

          (* Bounds on augmented w = (x, s) of length bigN *)
          val wLo = RealVector.tabulate (bigN, fn k =>
            if k < n then
              if Array.sub (isFixedVar, k) then Real.negInf else RealVector.sub (#colLo np, k)
            else RealVector.sub (slackLoVec, k - n))
          val wHi = RealVector.tabulate (bigN, fn k =>
            if k < n then
              if Array.sub (isFixedVar, k) then Real.posInf else RealVector.sub (#colHi np, k)
            else RealVector.sub (slackHiVec, k - n))
          val hasLo = Vector.tabulate (bigN, fn k => Real.isFinite (RealVector.sub (wLo, k)))
          val hasHi = Vector.tabulate (bigN, fn k => Real.isFinite (RealVector.sub (wHi, k)))

          (* Initial strictly interior w, duals zL, zU, y *)
          val xInit = RealVector.tabulate (n, fn j =>
            if Array.sub (isFixedVar, j) then
              0.5 * (RealVector.sub (#colLo np, j) + RealVector.sub (#colHi np, j))
            else pushInterior (RealVector.sub (#x0 np, j),
                               RealVector.sub (#colLo np, j),
                               RealVector.sub (#colHi np, j)))
          val cInit = #evalC np xInit
          val wArr = RealArray.tabulate (bigN, fn k =>
            if k < n then RealVector.sub (xInit, k)
            else
              let
                val sIdx = k - n
                (* Find corresponding original constraint value *)
                fun findC i =
                  if i >= mTot then 0.0
                  else case Vector.sub (conMaps, i) of
                    ConSlack {slackIdx, ...} => if slackIdx = sIdx then RealVector.sub (cInit, i) else findC (i + 1)
                  | _ => findC (i + 1)
              in pushInterior (findC 0, RealVector.sub (wLo, k), RealVector.sub (wHi, k)) end)
          val zLArr = RealArray.tabulate (bigN, fn k => if Vector.sub (hasLo, k) then 1.0 else 0.0)
          val zUArr = RealArray.tabulate (bigN, fn k => if Vector.sub (hasHi, k) then 1.0 else 0.0)
          val yArr = RealArray.array (bigM, 0.0)

          fun extractX (w : RealVector.vector) : RealVector.vector =
            RealVector.tabulate (n, fn j => RealVector.sub (w, j))

          fun extractYOrig (y : RealVector.vector) : RealVector.vector =
            RealVector.tabulate (mTot, fn i =>
              case Vector.sub (conMaps, i) of
                ConFree => 0.0
              | ConEq {eqIdx, ...} => RealVector.sub (y, eqIdx)
              | ConSlack {eqIdx, ...} => RealVector.sub (y, eqIdx))

          fun evalH (w : RealVector.vector) : RealVector.vector =
            if bigM = 0 then C.zerosVec 0
            else
              let
                val x = extractX w
                val c = #evalC np x
                val hOut = RealArray.array (bigM, 0.0)
                val () = Vector.appi (fn (i, cm) =>
                  case cm of
                    ConFree => ()
                  | ConEq {eqIdx, rhs} => RealArray.update (hOut, eqIdx, RealVector.sub (c, i) - rhs)
                  | ConSlack {eqIdx, slackIdx, ...} =>
                      RealArray.update (hOut, eqIdx, RealVector.sub (c, i) - RealVector.sub (w, n + slackIdx))) conMaps
                val () = Vector.appi (fn (k, (jVar, rhs)) =>
                  RealArray.update (hOut, mConEq + k, RealVector.sub (w, jVar) - rhs)) fixedVars
              in RealArray.vector hOut end

          fun evalJhTriplets (w : RealVector.vector) : (int * int * real) list =
            if bigM = 0 then []
            else
              let
                val x = extractX w
                val jOrig = #evalJ np x
                val trips = C.sparseToTriplets jOrig
                val out = ref ([] : (int * int * real) list)
                val () = List.app (fn (i, j, v) =>
                  case Vector.sub (conMaps, i) of
                    ConFree => ()
                  | ConEq {eqIdx, ...} => out := (eqIdx, j, v) :: !out
                  | ConSlack {eqIdx, ...} => out := (eqIdx, j, v) :: !out) trips
                val () = Vector.app (fn cm =>
                  case cm of
                    ConSlack {eqIdx, slackIdx, ...} => out := (eqIdx, n + slackIdx, ~1.0) :: !out
                  | _ => ()) conMaps
                val () = Vector.appi (fn (k, (jVar, _)) =>
                  out := (mConEq + k, jVar, 1.0) :: !out) fixedVars
              in !out end

          fun barrierObj (w : RealVector.vector, mu : real) : real =
            let
              val f = #evalF np (extractX w)
              fun logSum (k, acc) =
                if k >= bigN then acc
                else
                  let
                    val wk = RealVector.sub (w, k)
                    val a1 =
                      if Vector.sub (hasLo, k) then
                        let val d = wk - RealVector.sub (wLo, k)
                        in if d <= 0.0 then Real.posInf else acc - mu * Math.ln d end
                      else acc
                    val a2 =
                      if Vector.sub (hasHi, k) then
                        let val d = RealVector.sub (wHi, k) - wk
                        in if d <= 0.0 then Real.posInf else a1 - mu * Math.ln d end
                      else a1
                  in logSum (k + 1, a2) end
            in logSum (0, f) end

          fun thetaNorm (h : RealVector.vector) : real =
            let
              val m = RealVector.length h
              fun go (i, acc) = if i >= m then acc else go (i + 1, acc + Real.abs (RealVector.sub (h, i)))
            in go (0, 0.0) end

          (* SparseLdlt options for symmetric indefinite KKT *)
          val ldltOpts : SparseLdlt.options = {
            mode = SparseLdlt.LdltIndefinite,
            ordering = SparseOrder.Amd,
            pivTol = 0.01,
            refineSteps = 1,
            limits = C.toSparseLimits (#limits opts)
          }

          val useExactH =
            case #hessianMode opts of
              ExactHessian => isSome (#evalHL np)
            | _ => false
          val useFdH = (#hessianMode opts = FiniteDiff)
          val bfgsB = eyeDenseArr n

          val deltaWLast = ref 0.0
          val muRef = ref (#initMu opts)
          val filterRef = ref ([] : (real * real) list)

          fun isFilterAcceptable (th : real, ph : real, filt : (real * real) list) : bool =
            if not (Real.isFinite th) orelse not (Real.isFinite ph) then false
            else
              let
                val gammaTh = 1.0e~5
                val gammaPh = 1.0e~5
                fun ok [] = true
                  | ok ((tf, pf) :: rest) =
                      if th <= (1.0 - gammaTh) * tf orelse ph <= pf - gammaPh * tf then ok rest
                      else false
              in ok filt end

          fun addToFilter (th : real, ph : real) : unit =
            let
              val filtered = List.filter (fn (tf, pf) => not (th <= tf andalso ph <= pf)) (!filterRef)
            in filterRef := (th, ph) :: filtered end

          (* Assemble symmetric KKT matrix K(deltaW, deltaC) of size (bigN + bigM) *)
          fun buildKkt (hTrips : (int * int * real) list, jhTrips : (int * int * real) list,
                        w : RealVector.vector, zL : RealVector.vector, zU : RealVector.vector,
                        deltaW : real, deltaC : real) : SparseMat.f64 =
            let
              val kDim = bigN + bigM
              val trips = ref ([] : (int * int * real) list)
              (* Hessian block W on top-left n x n *)
              val () = List.app (fn (r, c, v) => trips := (r, c, v) :: !trips) hTrips
              (* Sigma_L + Sigma_U + deltaW on diagonal 0..bigN-1 *)
              fun diagW k =
                if k >= bigN then ()
                else
                  let
                    val wk = RealVector.sub (w, k)
                    val sL =
                      if Vector.sub (hasLo, k) then
                        RealVector.sub (zL, k) / Real.max (1.0e~16, wk - RealVector.sub (wLo, k))
                      else 0.0
                    val sU =
                      if Vector.sub (hasHi, k) then
                        RealVector.sub (zU, k) / Real.max (1.0e~16, RealVector.sub (wHi, k) - wk)
                      else 0.0
                    val d = sL + sU + deltaW
                  in
                    if Real.abs d > 0.0 orelse k >= n then
                      trips := (k, k, Real.max (d, 1.0e~14)) :: !trips
                    else ();
                    diagW (k + 1)
                  end
              val () = diagW 0
              (* J_h and J_h^T off-diagonal blocks *)
              val () = List.app (fn (r, c, v) =>
                (trips := (bigN + r, c, v) :: !trips;
                 trips := (c, bigN + r, v) :: !trips)) jhTrips
              (* -deltaC * I on bottom-right bigM x bigM *)
              fun diagC i =
                if i >= bigM then ()
                else
                  (if deltaC > 0.0 then trips := (bigN + i, bigN + i, ~deltaC) :: !trips else ();
                   diagC (i + 1))
              val () = diagC 0
            in
              SparseMat.fromTriplets TensorDtype.f64 {rows = kDim, cols = kDim, entries = !trips}
            end

          (* Factorize KKT via SparseLdlt with exact Sylvester inertia check: (pos=bigN, neg=bigM, zero=0) *)
          fun tryFactor (hTrips, jhTrips, w, zL, zU, dw, dc) : (real SparseLdlt.factor * SparseLdlt.inertia) option =
            let
              val kMat = buildKkt (hTrips, jhTrips, w, zL, zU, dw, dc)
              val sym = SparseLdlt.analyze ldltOpts kMat
              val fac = SparseLdlt.factorize (sym, kMat)
              val inert = SparseLdlt.inertia fac
            in
              SOME (fac, inert)
            end
            handle _ => NONE

          fun solveInertiaKkt (hTrips, jhTrips, w, zL, zU, mu) : real SparseLdlt.factor option =
            let
              val dcBase = if bigM = 0 then 0.0 else 1.0e~8 * Math.pow (Real.max (mu, 1.0e~12), 0.25)
              fun inertiaOk ({pos, zero, neg} : SparseLdlt.inertia) =
                pos = bigN andalso neg = bigM andalso zero = 0
              (* 1. Try unregularized first *)
              val first = tryFactor (hTrips, jhTrips, w, zL, zU, 0.0, 0.0)
            in
              case first of
                SOME (fac, inert) =>
                  if inertiaOk inert then (deltaWLast := 0.0; SOME fac)
                  else
                    let
                      val needDc = (#zero inert > 0) orelse (#neg inert < bigM)
                      val dc0 = if needDc then dcBase else 0.0
                      val dw0 =
                        if !deltaWLast > 0.0 then Real.max (1.0e~6, !deltaWLast / 3.0)
                        else 1.0e~4
                      fun grow (dw, dc, tries) =
                        if tries > 22 then
                          (* Last-resort heavy regularization *)
                          (case tryFactor (hTrips, jhTrips, w, zL, zU, 1.0e8, Real.max (dc, 1.0e~4)) of
                             SOME (f, _) => SOME f
                           | NONE => NONE)
                        else
                          case tryFactor (hTrips, jhTrips, w, zL, zU, dw, dc) of
                            SOME (f, in2) =>
                              if inertiaOk in2 then (deltaWLast := dw; SOME f)
                              else
                                let
                                  val dc' = if #zero in2 > 0 orelse #neg in2 < bigM then
                                              Real.max (dc * 10.0, dcBase)
                                            else dc
                                in grow (dw * 8.0, Real.min (dc', 1.0e~2), tries + 1) end
                          | NONE => grow (dw * 8.0, Real.min (Real.max (dc * 10.0, dcBase), 1.0e~2), tries + 1)
                    in grow (dw0, dc0, 0) end
              | NONE =>
                  let
                    val dw0 = if !deltaWLast > 0.0 then !deltaWLast else 1.0e~3
                    fun grow (dw, dc, tries) =
                      if tries > 22 then NONE
                      else
                        case tryFactor (hTrips, jhTrips, w, zL, zU, dw, dc) of
                          SOME (f, in2) =>
                            if inertiaOk in2 then (deltaWLast := dw; SOME f)
                            else grow (dw * 8.0, Real.min (Real.max (dc * 10.0, dcBase), 1.0e~2), tries + 1)
                        | NONE => grow (dw * 8.0, Real.min (Real.max (dc * 10.0, dcBase), 1.0e~2), tries + 1)
                  in grow (dw0, dcBase, 0) end
            end

          (* Fraction-to-the-boundary step length *)
          fun fracToBoundaryPrimal (w : RealVector.vector, dw : RealVector.vector, tau : real) : real =
            let
              fun go (k, aMax) =
                if k >= bigN then aMax
                else
                  let
                    val wk = RealVector.sub (w, k)
                    val dk = RealVector.sub (dw, k)
                    val a1 =
                      if Vector.sub (hasLo, k) andalso dk < 0.0 then
                        Real.min (aMax, (~tau * (wk - RealVector.sub (wLo, k))) / dk)
                      else aMax
                    val a2 =
                      if Vector.sub (hasHi, k) andalso dk > 0.0 then
                        Real.min (a1, (tau * (RealVector.sub (wHi, k) - wk)) / dk)
                      else a1
                  in go (k + 1, a2) end
            in C.clamp (0.0, 1.0, go (0, 1.0)) end

          fun fracToBoundaryDual (z : RealVector.vector, dz : RealVector.vector,
                                  mask : bool vector, tau : real) : real =
            let
              fun go (k, aMax) =
                if k >= bigN then aMax
                else if Vector.sub (mask, k) andalso RealVector.sub (dz, k) < 0.0 then
                  go (k + 1, Real.min (aMax, (~tau * RealVector.sub (z, k)) / RealVector.sub (dz, k)))
                else go (k + 1, aMax)
            in C.clamp (0.0, 1.0, go (0, 1.0)) end

          (* Feasibility restoration phase: minimize 0.5 ||h(w)||_2^2 + 1e-6 ||w - wRef||_2^2 inside interior bounds *)
          fun feasibilityRestoration (wRef : RealVector.vector) : RealVector.vector option =
            if bigM = 0 then NONE
            else
              let
                val wCur = C.vecToArr wRef
                val h0 = evalH wRef
                val th0 = thetaNorm h0
                fun stepRest (it) =
                  if it >= 25 orelse !(#evalCount np) >= #maxEvals np then
                    let val wEnd = RealArray.vector wCur
                    in if thetaNorm (evalH wEnd) < 0.9 * th0 then SOME wEnd else NONE end
                  else
                    let
                      val wv = RealArray.vector wCur
                      val hv = evalH wv
                      val th = thetaNorm hv
                    in
                      if th < 0.5 * th0 andalso th <= 1.0e~4 then SOME wv
                      else
                        let
                          val jhTrips = evalJhTriplets wv
                          val jhMat = SparseMat.fromTriplets TensorDtype.f64 {
                            rows = bigM, cols = bigN, entries = jhTrips
                          }
                          val jth = C.spmvTSafe (jhMat, hv)
                          val gradR = RealVector.tabulate (bigN, fn k =>
                            RealVector.sub (jth, k) + 1.0e~6 * (RealVector.sub (wv, k) - RealVector.sub (wRef, k)))
                          val gNorm = C.norm2 gradR
                        in
                          if gNorm <= 1.0e~12 then SOME wv
                          else
                            let
                              val dir = RealVector.map (fn v => ~v / Real.max (1.0, gNorm)) gradR
                              val aMax = fracToBoundaryPrimal (wv, dir, 0.99)
                              val obj0 = 0.5 * C.dot (hv, hv)
                              fun bt (a, k) =
                                if k > 15 orelse a < 1.0e~8 then false
                                else
                                  let
                                    val wTry = RealVector.tabulate (bigN, fn j =>
                                      RealVector.sub (wv, j) + a * RealVector.sub (dir, j))
                                    val hTry = evalH wTry
                                    val obj1 = 0.5 * C.dot (hTry, hTry)
                                  in
                                    if obj1 < obj0 then
                                      (let fun cp j = if j >= bigN then () else (RealArray.update (wCur, j, RealVector.sub (wTry, j)); cp (j + 1))
                                       in cp 0; true end)
                                    else bt (0.5 * a, k + 1)
                                  end
                            in
                              if bt (aMax, 0) then stepRest (it + 1)
                              else SOME wv
                            end
                        end
                    end
              in stepRest 0 end

          (* Compute scaled barrier KKT error E_mu *)
          fun barrierKktError (w : RealVector.vector, y : RealVector.vector,
                               zL : RealVector.vector, zU : RealVector.vector,
                               gX : RealVector.vector, h : RealVector.vector,
                               jhMat : SparseMat.f64, mu : real) : real * real * real * real =
            let
              val jty = if bigM = 0 then C.zerosVec bigN else C.spmvTSafe (jhMat, y)
              fun statLoop (k, mx) =
                if k >= bigN then mx
                else
                  let
                    val gk = if k < n then RealVector.sub (gX, k) else 0.0
                    val r = gk + RealVector.sub (jty, k) - RealVector.sub (zL, k) + RealVector.sub (zU, k)
                  in statLoop (k + 1, Real.max (mx, Real.abs r)) end
              val dErr = statLoop (0, 0.0)
              val pErr = C.normInf h
              fun compLoop (k, mxMu, mx0) =
                if k >= bigN then (mxMu, mx0)
                else
                  let
                    val wk = RealVector.sub (w, k)
                    val (cLmu, cL0) =
                      if Vector.sub (hasLo, k) then
                        let val p = (wk - RealVector.sub (wLo, k)) * RealVector.sub (zL, k)
                        in (Real.abs (p - mu), Real.abs p) end
                      else (0.0, 0.0)
                    val (cUmu, cU0) =
                      if Vector.sub (hasHi, k) then
                        let val p = (RealVector.sub (wHi, k) - wk) * RealVector.sub (zU, k)
                        in (Real.abs (p - mu), Real.abs p) end
                      else (0.0, 0.0)
                  in compLoop (k + 1, Real.max (mxMu, Real.max (cLmu, cUmu)),
                               Real.max (mx0, Real.max (cL0, cU0))) end
              val (cMu, c0) = compLoop (0, 0.0, 0.0)
              val sD = Real.max (1.0, (C.normInf y + C.normInf zL + C.normInf zU) / 100.0)
              val eMu = Real.max (pErr, Real.max (dErr / sD, cMu / sD))
            in
              (eMu, pErr, dErr, c0)
            end

          val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
          val tolF = #tolFeas opts
          val tolO = #tolOpt opts
          val tolC = #tolComp opts
          val kDim = bigN + bigM

          fun finishWith (st : status, iters : int) : solution =
            let
              val wFinal = RealArray.vector wArr
              val yFinal = RealArray.vector yArr
              val zLFinal = RealArray.vector zLArr
              val zUFinal = RealArray.vector zUArr
              val xOut = projectBox (#colLo np, #colHi np, extractX wFinal)
              val yOrig = extractYOrig yFinal
              val zLOut = RealArray.tabulate (n, fn j => RealVector.sub (zLFinal, j))
              val zUOut = RealArray.tabulate (n, fn j => RealVector.sub (zUFinal, j))
              (* Convert fixed-variable equality multipliers into zL / zU *)
              val () = Vector.appi (fn (k, (jVar, _)) =>
                let val yFix = RealVector.sub (yFinal, mConEq + k)
                in
                  if yFix <= 0.0 then (RealArray.update (zLOut, jVar, ~yFix); RealArray.update (zUOut, jVar, 0.0))
                  else (RealArray.update (zLOut, jVar, 0.0); RealArray.update (zUOut, jVar, yFix))
                end) fixedVars
            in
              makeSolution (np, st, xOut, yOrig, RealArray.vector zLOut, RealArray.vector zUOut, iters)
            end

          fun mainLoop (iter : int, prevXOpt : RealVector.vector option,
                        prevGradLagOpt : RealVector.vector option) : solution =
            if iter >= maxIters then finishWith (MaxIter, iter)
            else if !(#evalCount np) >= #maxEvals np then finishWith (MaxEvals, iter)
            else
              let
                val w = RealArray.vector wArr
                val y = RealArray.vector yArr
                val zL = RealArray.vector zLArr
                val zU = RealArray.vector zUArr
                val x = extractX w
                val gX = #evalG np x
                val h = evalH w
                val jhTrips = evalJhTriplets w
                val jhMat = SparseMat.fromTriplets TensorDtype.f64 {
                  rows = bigM, cols = bigN, entries = jhTrips
                }
                val mu = !muRef
                val (eMu, pErr, dErr, c0) = barrierKktError (w, y, zL, zU, gX, h, jhMat, mu)
              in
                if pErr <= tolF andalso dErr <= tolO andalso c0 <= tolC then
                  finishWith (Optimal, iter)
                else
                  let
                    (* Update barrier parameter mu when current barrier subproblem is solved *)
                    val muNow =
                      if eMu <= 10.0 * mu andalso mu > Real.min (tolC, tolO) * 0.05 then
                        let
                          val nextMu = Real.max (Real.min (tolC, tolO) * 0.05,
                                         Real.min (0.2 * mu, Math.pow (mu, 1.5)))
                        in
                          muRef := nextMu;
                          filterRef := [];
                          nextMu
                        end
                      else mu

                    (* Update quasi-Newton Hessian if not using exact/FD Hessian *)
                    val yOrig = extractYOrig y
                    val jOrig = #evalJ np x
                    val curGradLag =
                      let val jty = if mTot = 0 then C.zerosVec n else C.spmvTSafe (jOrig, yOrig)
                      in RealVector.tabulate (n, fn j => RealVector.sub (gX, j) + RealVector.sub (jty, j)) end
                    val () =
                      if not useExactH andalso not useFdH then
                        case (prevXOpt, prevGradLagOpt) of
                          (SOME px, SOME _) =>
                            let
                              (* Evaluate gradient of Lagrangian at prevX with CURRENT multipliers yOrig *)
                              val pg = #evalG np px
                              val pj = #evalJ np px
                              val pjty = if mTot = 0 then C.zerosVec n else C.spmvTSafe (pj, yOrig)
                              val sVec = RealVector.tabulate (n, fn j => RealVector.sub (x, j) - RealVector.sub (px, j))
                              val yVec = RealVector.tabulate (n, fn j =>
                                RealVector.sub (curGradLag, j) - (RealVector.sub (pg, j) + RealVector.sub (pjty, j)))
                            in
                              if #hessianMode opts = Sr1 then sr1Update (n, bfgsB, sVec, yVec)
                              else bfgsDampedUpdate (n, bfgsB, sVec, yVec)
                            end
                        | _ => ()
                      else ()

                    val hMat =
                      if useExactH then (valOf (#evalHL np)) (x, 1.0, yOrig)
                      else if useFdH then fdHessLag (np, x, 1.0, yOrig)
                      else denseArrToSparse (n, bfgsB)
                    val hTrips = C.sparseToTriplets hMat

                    (* Build barrier gradient + J_h^T y *)
                    val jty = if bigM = 0 then C.zerosVec bigN else C.spmvTSafe (jhMat, y)
                    val gradPhi = RealVector.tabulate (bigN, fn k =>
                      let
                        val gk = if k < n then RealVector.sub (gX, k) else 0.0
                        val wk = RealVector.sub (w, k)
                        val tL = if Vector.sub (hasLo, k) then muNow / Real.max (1.0e~16, wk - RealVector.sub (wLo, k)) else 0.0
                        val tU = if Vector.sub (hasHi, k) then muNow / Real.max (1.0e~16, RealVector.sub (wHi, k) - wk) else 0.0
                      in gk - tL + tU end)

                    fun makeRhs (hVec : RealVector.vector) : Tensor.f64 =
                      Tensor.fromRealVector ([kDim], RealVector.tabulate (kDim, fn k =>
                        if k < bigN then ~(RealVector.sub (gradPhi, k) + RealVector.sub (jty, k))
                        else ~(RealVector.sub (hVec, k - bigN))))
                  in
                    case solveInertiaKkt (hTrips, jhTrips, w, zL, zU, muNow) of
                      NONE => finishWith (Stalled, iter)
                    | SOME fac =>
                        let
                          val solT = SparseLdlt.solveVec (fac, makeRhs h)
                          val solV = Tensor.toRealVector solT
                          val dw = RealVector.tabulate (bigN, fn k => RealVector.sub (solV, k))
                          val dy = RealVector.tabulate (bigM, fn i => RealVector.sub (solV, bigN + i))
                          val dzL = RealVector.tabulate (bigN, fn k =>
                            if Vector.sub (hasLo, k) then
                              let val d = Real.max (1.0e~16, RealVector.sub (w, k) - RealVector.sub (wLo, k))
                              in (muNow - d * RealVector.sub (zL, k) - RealVector.sub (zL, k) * RealVector.sub (dw, k)) / d end
                            else 0.0)
                          val dzU = RealVector.tabulate (bigN, fn k =>
                            if Vector.sub (hasHi, k) then
                              let val d = Real.max (1.0e~16, RealVector.sub (wHi, k) - RealVector.sub (w, k))
                              in (muNow - d * RealVector.sub (zU, k) + RealVector.sub (zU, k) * RealVector.sub (dw, k)) / d end
                            else 0.0)

                          val tau = Real.max (0.995, 1.0 - muNow)
                          val aMaxP = fracToBoundaryPrimal (w, dw, tau)
                          val aMaxD = Real.min (fracToBoundaryDual (zL, dzL, hasLo, tau),
                                                fracToBoundaryDual (zU, dzU, hasHi, tau))
                          val th0 = thetaNorm h
                          val ph0 = barrierObj (w, muNow)
                          val dirDeriv = C.dot (gradPhi, dw)

                          (* Filter line search with second-order correction (SOC) *)
                          fun tryStep (wTrial : RealVector.vector, alpha : real) : bool =
                            let
                              val h1 = evalH wTrial
                              val th1 = thetaNorm h1
                              val ph1 = barrierObj (wTrial, muNow)
                              val filtOk = isFilterAcceptable (th1, ph1, !filterRef)
                            in
                              if not filtOk then false
                              else if th0 <= 1.0e~5 andalso dirDeriv < 0.0 then
                                (* Armijo switching condition *)
                                if ph1 <= ph0 + 1.0e~4 * alpha * dirDeriv then true
                                else false
                              else
                                (* Filter pair improvement over current point *)
                                if th1 <= (1.0 - 1.0e~5) * th0 orelse ph1 <= ph0 - 1.0e~5 * th0 then
                                  (addToFilter (th0, ph0); true)
                                else false
                            end

                          fun lineSearch (alpha : real, stepNo : int) : (RealVector.vector * real) option =
                            if stepNo > 24 orelse alpha < 1.0e~10 then NONE
                            else
                              let
                                val wTry = RealVector.tabulate (bigN, fn k =>
                                  RealVector.sub (w, k) + alpha * RealVector.sub (dw, k))
                              in
                                if tryStep (wTry, alpha) then SOME (wTry, alpha)
                                else if stepNo = 0 andalso bigM > 0 then
                                  (* Attempt Second-Order Correction (SOC) using the same SparseLdlt factor *)
                                  let
                                    val hTry = evalH wTry
                                  in
                                    if thetaNorm hTry >= th0 then
                                      let
                                        val hSoc = RealVector.tabulate (bigM, fn i =>
                                          alpha * RealVector.sub (h, i) + RealVector.sub (hTry, i))
                                        val socV = Tensor.toRealVector (SparseLdlt.solveVec (fac, makeRhs hSoc))
                                        val dwSoc = RealVector.tabulate (bigN, fn k => RealVector.sub (socV, k))
                                        val aSoc = fracToBoundaryPrimal (w, dwSoc, tau)
                                        val wSoc = RealVector.tabulate (bigN, fn k =>
                                          RealVector.sub (w, k) + aSoc * RealVector.sub (dwSoc, k))
                                      in
                                        if tryStep (wSoc, aSoc) then SOME (wSoc, aSoc)
                                        else lineSearch (0.5 * alpha, stepNo + 1)
                                      end
                                      handle _ => lineSearch (0.5 * alpha, stepNo + 1)
                                    else lineSearch (0.5 * alpha, stepNo + 1)
                                  end
                                else lineSearch (0.5 * alpha, stepNo + 1)
                              end

                          fun applyUpdate (wNew : RealVector.vector, aD : real) : unit =
                            let
                              val kSig = 1.0e10
                              fun updW k =
                                if k >= bigN then ()
                                else
                                  let
                                    val wk = RealVector.sub (wNew, k)
                                    val () = RealArray.update (wArr, k, wk)
                                    val () =
                                      if Vector.sub (hasLo, k) then
                                        let
                                          val d = Real.max (1.0e~16, wk - RealVector.sub (wLo, k))
                                          val zRaw = RealVector.sub (zL, k) + aD * RealVector.sub (dzL, k)
                                          val zSafe = C.clamp (muNow / (kSig * d), kSig * muNow / d, Real.max (1.0e~20, zRaw))
                                        in RealArray.update (zLArr, k, zSafe) end
                                      else ()
                                    val () =
                                      if Vector.sub (hasHi, k) then
                                        let
                                          val d = Real.max (1.0e~16, RealVector.sub (wHi, k) - wk)
                                          val zRaw = RealVector.sub (zU, k) + aD * RealVector.sub (dzU, k)
                                          val zSafe = C.clamp (muNow / (kSig * d), kSig * muNow / d, Real.max (1.0e~20, zRaw))
                                        in RealArray.update (zUArr, k, zSafe) end
                                      else ()
                                  in updW (k + 1) end
                              fun updY i =
                                if i >= bigM then ()
                                else (RealArray.update (yArr, i, RealVector.sub (y, i) + aD * RealVector.sub (dy, i));
                                      updY (i + 1))
                            in updW 0; updY 0 end
                        in
                          case lineSearch (aMaxP, 0) of
                            SOME (wNew, _) =>
                              (applyUpdate (wNew, aMaxD);
                               mainLoop (iter + 1, SOME x, SOME curGradLag))
                          | NONE =>
                              (* Fallback to Feasibility Restoration Phase *)
                              (case feasibilityRestoration w of
                                 SOME wRest =>
                                   let
                                     fun cp k = if k >= bigN then () else (RealArray.update (wArr, k, RealVector.sub (wRest, k)); cp (k + 1))
                                   in
                                     cp 0;
                                     filterRef := [];
                                     mainLoop (iter + 1, SOME x, SOME curGradLag)
                                   end
                               | NONE =>
                                   (* If barrier error already small, accept; else stalled *)
                                   if pErr <= tolF * 10.0 andalso dErr <= tolO * 10.0 then
                                     finishWith (Optimal, iter)
                                   else if pErr > tolF * 100.0 then
                                     finishWith (Infeasible, iter)
                                   else finishWith (Suboptimal, iter))
                        end
                  end
              end
        in
          mainLoop (0, NONE, NONE)
        end
    end

  (* ================================================================
     3. SNOPT-class Active-Set SQP over `OptQp` with Elastic-Mode QP
        & L1 Exact Penalty Merit Line Search
     ================================================================ *)

  fun solveSqp (opts : options, np : norm_prob) : solution =
    let
      val n = #n np
      val mTot = #mTot np
    in
      if n = 0 then
        makeSolution (np, Optimal, C.zerosVec 0, C.zerosVec mTot, C.zerosVec 0, C.zerosVec 0, 0)
      else if not (checkBoundsFeasible (#colLo np, #colHi np))
              orelse not (checkBoundsFeasible (#conLo np, #conHi np)) then
        makeSolution (np, Infeasible, #x0 np, C.zerosVec mTot, C.zerosVec n, C.zerosVec n, 0)
      else
        let
          val xArr = C.vecToArr (projectBox (#colLo np, #colHi np, #x0 np))
          val yArr = RealArray.array (mTot, 0.0)
          val zLArr = RealArray.array (n, 0.0)
          val zUArr = RealArray.array (n, 0.0)
          val bMat = eyeDenseArr n
          val rhoRef = ref 10.0
          val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
          val tolF = #tolFeas opts
          val tolO = #tolOpt opts
          val tolC = #tolComp opts

          val qpOpts : OptQp.options = {
            method = OptQp.ActiveSet,
            tolFeas = Real.min (1.0e~9, tolF * 0.1),
            tolOpt = Real.min (1.0e~9, tolO * 0.1),
            tolGap = Real.min (1.0e~9, tolC * 0.1),
            maxIter = 1000,
            rho = 0.1,
            alpha = 1.6,
            limits = #limits opts
          }

          fun makePosDefHess (hRaw : SparseMat.f64) : SparseMat.f64 =
            let
              val hDense = C.symmetrizeTensor (C.matToTensor2 hRaw)
              val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} hDense
              val ev = Tensor.toRealVector values
              val minE = if n = 0 then 0.0 else RealVector.sub (ev, 0)
            in
              if minE >= 1.0e~6 then hRaw
              else
                let
                  val shift = ~minE + 1.0e~4
                  val hArr = C.vecToArr (Tensor.toRealVector hDense)
                  fun addD i = if i >= n then () else (RealArray.update (hArr, i * n + i, RealArray.sub (hArr, i * n + i) + shift); addD (i + 1))
                in addD 0; denseArrToSparse (n, hArr) end
            end
            handle _ => denseArrToSparse (n, bMat)

          (* Solve linearized QP subproblem, falling back to elastic-mode QP if infeasible *)
          fun solveQpSub (hSp : SparseMat.f64, g : RealVector.vector,
                          jMat : SparseMat.f64, c : RealVector.vector,
                          x : RealVector.vector)
              : (RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector * bool) option =
            let
              val rLo = RealVector.tabulate (mTot, fn i =>
                let val lo = RealVector.sub (#conLo np, i)
                in if Real.isFinite lo then lo - RealVector.sub (c, i) else Real.negInf end)
              val rHi = RealVector.tabulate (mTot, fn i =>
                let val hi = RealVector.sub (#conHi np, i)
                in if Real.isFinite hi then hi - RealVector.sub (c, i) else Real.posInf end)
              val cLo = RealVector.tabulate (n, fn j =>
                let val lo = RealVector.sub (#colLo np, j)
                in if Real.isFinite lo then lo - RealVector.sub (x, j) else Real.negInf end)
              val cHi = RealVector.tabulate (n, fn j =>
                let val hi = RealVector.sub (#colHi np, j)
                in if Real.isFinite hi then hi - RealVector.sub (x, j) else Real.posInf end)

              val qSol = OptQp.solve qpOpts {
                sense = Minimize, h = hSp, c = g, objOffset = 0.0,
                a = jMat, rowLower = rLo, rowUpper = rHi,
                colLower = cLo, colUpper = cHi
              }
              (* Note: OptQp uses H p + g - J^T y_qp - z_qp = 0, so our NLP multipliers are:
                 y_nlp = -y_qp, zL_nlp = max(0, z_qp), zU_nlp = max(0, -z_qp) *)
            in
              if #status qSol = Optimal orelse #status qSol = Suboptimal then
                let
                  val p = #x qSol
                  val yNlp = RealVector.map (fn v => ~v) (#y qSol)
                  val zL = RealVector.map (fn v => Real.max (0.0, v)) (#z qSol)
                  val zU = RealVector.map (fn v => Real.max (0.0, ~v)) (#z qSol)
                in SOME (p, yNlp, zL, zU, false) end
              else if mTot > 0 then
                (* Elastic-mode QP: add nonnegative slacks v_i, w_i >= 0 with large penalty gamma *)
                let
                  val nEl = n + 2 * mTot
                  val gamma = Real.max (1.0e3, 20.0 * C.normInf g)
                  val hTrips = C.sparseToTriplets hSp
                  val hEl = SparseMat.fromTriplets TensorDtype.f64 {
                    rows = nEl, cols = nEl,
                    entries = hTrips @ List.tabulate (2 * mTot, fn k => (n + k, n + k, 1.0e~6))
                  }
                  val cEl = RealVector.tabulate (nEl, fn j =>
                    if j < n then RealVector.sub (g, j) else gamma)
                  val jTrips = C.sparseToTriplets jMat
                  val slackTrips = List.concat (List.tabulate (mTot, fn i =>
                    [(i, n + 2 * i, 1.0), (i, n + 2 * i + 1, ~1.0)]))
                  val aEl = SparseMat.fromTriplets TensorDtype.f64 {
                    rows = mTot, cols = nEl, entries = jTrips @ slackTrips
                  }
                  val cLoEl = RealVector.tabulate (nEl, fn j =>
                    if j < n then RealVector.sub (cLo, j) else 0.0)
                  val cHiEl = RealVector.tabulate (nEl, fn j =>
                    if j < n then RealVector.sub (cHi, j) else Real.posInf)
                  val eSol = OptQp.solve qpOpts {
                    sense = Minimize, h = hEl, c = cEl, objOffset = 0.0,
                    a = aEl, rowLower = rLo, rowUpper = rHi,
                    colLower = cLoEl, colUpper = cHiEl
                  }
                in
                  if #status eSol = Optimal orelse #status eSol = Suboptimal then
                    let
                      val p = RealVector.tabulate (n, fn j => RealVector.sub (#x eSol, j))
                      val yNlp = RealVector.map (fn v => ~v) (#y eSol)
                      val zL = RealVector.tabulate (n, fn j => Real.max (0.0, RealVector.sub (#z eSol, j)))
                      val zU = RealVector.tabulate (n, fn j => Real.max (0.0, ~(RealVector.sub (#z eSol, j))))
                    in SOME (p, yNlp, zL, zU, true) end
                  else NONE
                end
              else NONE
            end
            handle _ => NONE

          val useExact = (#hessianMode opts = ExactHessian) andalso isSome (#evalHL np)

          fun loop (iter : int) : solution =
            let
              val x = RealArray.vector xArr
              val y = RealArray.vector yArr
              val zL = RealArray.vector zLArr
              val zU = RealArray.vector zUArr
              val kkt = computeKkt (np, x, y, zL, zU)
            in
              if iter > 0 andalso #pRes kkt <= tolF andalso #dRes kkt <= tolO andalso #cRes kkt <= tolC then
                makeSolution (np, Optimal, x, y, zL, zU, iter)
              else if iter >= maxIters then
                makeSolution (np, MaxIter, x, y, zL, zU, iter)
              else if !(#evalCount np) >= #maxEvals np then
                makeSolution (np, MaxEvals, x, y, zL, zU, iter)
              else
                let
                  val f0 = #evalF np x
                  val g0 = #evalG np x
                  val c0 = #evalC np x
                  val j0 = #evalJ np x
                  val hSp =
                    if useExact andalso iter > 0 then
                      makePosDefHess ((valOf (#evalHL np)) (x, 1.0, y))
                    else denseArrToSparse (n, bMat)
                in
                  case solveQpSub (hSp, g0, j0, c0, x) of
                    NONE => makeSolution (np, Stalled, x, y, zL, zU, iter)
                  | SOME (p, yQp, zLQp, zUQp, isElastic) =>
                      let
                        val pNorm = C.normInf p
                        val viol0 = l1Violation (np, x, c0)
                      in
                        if pNorm <= 1.0e~12 andalso viol0 <= tolF then
                          let
                            val k2 = computeKkt (np, x, yQp, zLQp, zUQp)
                            val st =
                              if #pRes k2 <= tolF andalso #dRes k2 <= tolO * 10.0 andalso #cRes k2 <= tolC * 10.0
                              then Optimal else Suboptimal
                          in makeSolution (np, st, x, yQp, zLQp, zUQp, iter) end
                        else
                          let
                            val yMax = Real.max (C.normInf yQp, Real.max (C.normInf zLQp, C.normInf zUQp))
                            val rho = Real.max (!rhoRef, yMax + 1.0)
                            val () = rhoRef := rho
                            val phi0 = f0 + rho * viol0
                            val gp = C.dot (g0, p)
                            val dirD = gp - rho * viol0
                            val eta = 1.0e~4

                            fun bt (alpha : real, k : int) : (RealVector.vector * real) option =
                              if k > 24 orelse alpha < 1.0e~10 then NONE
                              else
                                let
                                  val xTry = RealVector.tabulate (n, fn j =>
                                    RealVector.sub (x, j) + alpha * RealVector.sub (p, j))
                                  val fTry = #evalF np xTry
                                  val cTry = #evalC np xTry
                                  val violTry = l1Violation (np, xTry, cTry)
                                  val phiTry = fTry + rho * violTry
                                  val thresh =
                                    if dirD < 0.0 then phi0 + eta * alpha * dirD
                                    else phi0 + 1.0e~12
                                in
                                  if phiTry <= thresh orelse (isElastic andalso violTry < viol0 - 1.0e~10) then
                                    SOME (xTry, alpha)
                                  else bt (0.5 * alpha, k + 1)
                                end
                                handle OptError.Error _ => bt (0.5 * alpha, k + 1)
                          in
                            case bt (1.0, 0) of
                              NONE =>
                                let
                                  val k2 = computeKkt (np, x, yQp, zLQp, zUQp)
                                  val st =
                                    if #pRes k2 <= tolF * 10.0 andalso #dRes k2 <= tolO * 10.0 then Optimal
                                    else if viol0 > tolF * 100.0 then Infeasible
                                    else Suboptimal
                                in makeSolution (np, st, x, yQp, zLQp, zUQp, iter) end
                            | SOME (xNew, alpha) =>
                                let
                                  val sVec = RealVector.tabulate (n, fn j => RealVector.sub (xNew, j) - RealVector.sub (x, j))
                                  val gNew = #evalG np xNew
                                  val jNew = #evalJ np xNew
                                  val jty0 = if mTot = 0 then C.zerosVec n else C.spmvTSafe (j0, yQp)
                                  val jty1 = if mTot = 0 then C.zerosVec n else C.spmvTSafe (jNew, yQp)
                                  val yLag = RealVector.tabulate (n, fn j =>
                                    (RealVector.sub (gNew, j) + RealVector.sub (jty1, j))
                                    - (RealVector.sub (g0, j) + RealVector.sub (jty0, j)))
                                  val () = bfgsDampedUpdate (n, bMat, sVec, yLag)
                                  fun cpX j = if j >= n then () else (RealArray.update (xArr, j, RealVector.sub (xNew, j)); cpX (j + 1))
                                  fun cpY i = if i >= mTot then () else (RealArray.update (yArr, i, RealVector.sub (yQp, i)); cpY (i + 1))
                                  fun cpZ j = if j >= n then () else
                                    (RealArray.update (zLArr, j, RealVector.sub (zLQp, j));
                                     RealArray.update (zUArr, j, RealVector.sub (zUQp, j)); cpZ (j + 1))
                                in
                                  cpX 0; cpY 0; cpZ 0;
                                  ignore alpha;
                                  loop (iter + 1)
                                end
                          end
                      end
                end
            end
        in
          loop 0
        end
    end

  (* ================================================================
     4. Augmented Lagrangian Method (PHR ALM)
     ================================================================ *)

  fun solveAlm (opts : options, np : norm_prob) : solution =
    let
      val n = #n np
      val mTot = #mTot np
    in
      if n = 0 then
        makeSolution (np, Optimal, C.zerosVec 0, C.zerosVec mTot, C.zerosVec 0, C.zerosVec 0, 0)
      else if mTot = 0 then solveFoas (opts, np)
      else if not (checkBoundsFeasible (#colLo np, #colHi np))
              orelse not (checkBoundsFeasible (#conLo np, #conHi np)) then
        makeSolution (np, Infeasible, #x0 np, C.zerosVec mTot, C.zerosVec n, C.zerosVec n, 0)
      else
        let
          val isEq = Vector.tabulate (mTot, fn i =>
            let val lo = RealVector.sub (#conLo np, i)
                val hi = RealVector.sub (#conHi np, i)
            in Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 end)
          val lamEq = RealArray.array (mTot, 0.0)
          val lamU = RealArray.array (mTot, 0.0)
          val lamL = RealArray.array (mTot, 0.0)
          val xCur = C.vecToArr (projectBox (#colLo np, #colHi np, #x0 np))
          val loOpt = Vector.tabulate (n, fn j =>
            let val v = RealVector.sub (#colLo np, j) in if Real.isFinite v then SOME v else NONE end)
          val hiOpt = Vector.tabulate (n, fn j =>
            let val v = RealVector.sub (#colHi np, j) in if Real.isFinite v then SOME v else NONE end)
          val maxOuter = Int.min (60, Int.max (10, #maxIter opts))
          val tolF = #tolFeas opts
          val tolO = #tolOpt opts
          val tolC = #tolComp opts

          fun currentY () : RealVector.vector =
            RealVector.tabulate (mTot, fn i =>
              if Vector.sub (isEq, i) then RealArray.sub (lamEq, i)
              else RealArray.sub (lamU, i) - RealArray.sub (lamL, i))

          fun outerLoop (k : int, rho : real, prevViol : real) : solution =
            let
              val x = RealArray.vector xCur
              val y = currentY ()
              val g0 = #evalG np x
              val j0 = #evalJ np x
              val jty = C.spmvTSafe (j0, y)
              val gLag = RealVector.tabulate (n, fn j => RealVector.sub (g0, j) + RealVector.sub (jty, j))
              val (zL, zU) = recoverBoxDuals (#colLo np, #colHi np, x, gLag, tolO)
              val kkt = computeKkt (np, x, y, zL, zU)
            in
              if k > 0 andalso #pRes kkt <= tolF andalso #dRes kkt <= tolO * 10.0 andalso #cRes kkt <= tolC * 10.0 then
                makeSolution (np, Optimal, x, y, zL, zU, k)
              else if k >= maxOuter then
                let val st = if #pRes kkt <= tolF * 10.0 andalso #dRes kkt <= tolO * 50.0 then Optimal else MaxIter
                in makeSolution (np, st, x, y, zL, zU, k) end
              else if !(#evalCount np) >= #maxEvals np then
                makeSolution (np, MaxEvals, x, y, zL, zU, k)
              else
                let
                  fun augObj (xv : RealVector.vector) : real =
                    let
                      val f = #evalF np xv
                      val cv = #evalC np xv
                      fun acc (i, sum) =
                        if i >= mTot then sum
                        else
                          let
                            val ci = RealVector.sub (cv, i)
                            val lo = RealVector.sub (#conLo np, i)
                            val hi = RealVector.sub (#conHi np, i)
                            val term =
                              if Vector.sub (isEq, i) then
                                let val r = ci - 0.5 * (lo + hi)
                                    val lam = RealArray.sub (lamEq, i)
                                in lam * r + 0.5 * rho * r * r end
                              else
                                let
                                  val tU =
                                    if Real.isFinite hi then
                                      let val lu = RealArray.sub (lamU, i)
                                          val q = Real.max (0.0, lu + rho * (ci - hi))
                                      in (q * q - lu * lu) / (2.0 * rho) end
                                    else 0.0
                                  val tL =
                                    if Real.isFinite lo then
                                      let val ll = RealArray.sub (lamL, i)
                                          val q = Real.max (0.0, ll + rho * (lo - ci))
                                      in (q * q - ll * ll) / (2.0 * rho) end
                                    else 0.0
                                in tU + tL end
                          in acc (i + 1, sum + term) end
                    in acc (0, f) end

                  fun augGrad (xv : RealVector.vector) : RealVector.vector =
                    let
                      val g = #evalG np xv
                      val cv = #evalC np xv
                      val jMat = #evalJ np xv
                      val effY = RealVector.tabulate (mTot, fn i =>
                        let
                          val ci = RealVector.sub (cv, i)
                          val lo = RealVector.sub (#conLo np, i)
                          val hi = RealVector.sub (#conHi np, i)
                        in
                          if Vector.sub (isEq, i) then
                            RealArray.sub (lamEq, i) + rho * (ci - 0.5 * (lo + hi))
                          else
                            let
                              val yU = if Real.isFinite hi then Real.max (0.0, RealArray.sub (lamU, i) + rho * (ci - hi)) else 0.0
                              val yL = if Real.isFinite lo then Real.max (0.0, RealArray.sub (lamL, i) + rho * (lo - ci)) else 0.0
                            in yU - yL end
                        end)
                      val jty = C.spmvTSafe (jMat, effY)
                    in RealVector.tabulate (n, fn j => RealVector.sub (g, j) + RealVector.sub (jty, j)) end

                  val innerTol = Real.max (tolO * 0.1, Real.min (1.0e~2, 1.0 / (rho * 10.0)))
                  val res = Optimize.lbfgsB {
                    objective = augObj,
                    grad = augGrad,
                    initial = x,
                    lower = loOpt,
                    upper = hiOpt,
                    historySize = 10,
                    gradTol = innerTol,
                    stepTol = 1.0e~13,
                    maxIter = 200
                  }
                  val xNext = projectBox (#colLo np, #colHi np, #params res)
                  val cNext = #evalC np xNext
                  val violNext = primalViolation (np, xNext, cNext)
                  (* Update PHR multipliers *)
                  val () =
                    let
                      fun upd i =
                        if i >= mTot then ()
                        else
                          let
                            val ci = RealVector.sub (cNext, i)
                            val lo = RealVector.sub (#conLo np, i)
                            val hi = RealVector.sub (#conHi np, i)
                          in
                            if Vector.sub (isEq, i) then
                              RealArray.update (lamEq, i,
                                C.clamp (~1.0e12, 1.0e12, RealArray.sub (lamEq, i) + rho * (ci - 0.5 * (lo + hi))))
                            else
                              (if Real.isFinite hi then
                                 RealArray.update (lamU, i,
                                   C.clamp (0.0, 1.0e12, RealArray.sub (lamU, i) + rho * (ci - hi)))
                               else ();
                               if Real.isFinite lo then
                                 RealArray.update (lamL, i,
                                   C.clamp (0.0, 1.0e12, RealArray.sub (lamL, i) + rho * (lo - ci)))
                               else ());
                            upd (i + 1)
                          end
                    in upd 0 end
                  val () =
                    let fun cp j = if j >= n then () else (RealArray.update (xCur, j, RealVector.sub (xNext, j)); cp (j + 1))
                    in cp 0 end
                  val rhoNext =
                    if violNext <= 0.25 * prevViol orelse violNext <= tolF then rho
                    else Real.min (1.0e10, rho * 5.0)
                in
                  outerLoop (k + 1, rhoNext, violNext)
                end
            end
        in
          outerLoop (0, 10.0, Real.posInf)
        end
    end

  (* ================================================================
     5. Trust-Region Newton-CG (Steihaug-Toint) & Trust-Region SR1
     ================================================================ *)

  (* Steihaug-Toint truncated CG solving min_{||p||_2 <= delta} g^T p + 0.5 p^T H p *)
  fun steihaugTointCg (n : int, g : RealVector.vector,
                       hv : RealVector.vector -> RealVector.vector,
                       delta : real, tolCg : real) : RealVector.vector * bool =
    let
      val z = RealArray.array (n, 0.0)
      val r = C.vecToArr g
      val d = RealArray.tabulate (n, fn i => ~(RealVector.sub (g, i)))
      val rNorm0 = C.norm2Arr r
      val maxCg = Int.max (2 * n, 20)

      fun boundaryTau (zArr : RealArray.array, dArr : RealArray.array) : real =
        let
          val dd = C.dotArr (dArr, dArr)
          val zd = C.dotArr (zArr, dArr)
          val zz = C.dotArr (zArr, zArr)
          val disc = Real.max (0.0, zd * zd + dd * (delta * delta - zz))
        in
          if dd <= 1.0e~30 then 0.0
          else (~zd + Math.sqrt disc) / dd
        end

      fun stepToBoundary () : RealVector.vector * bool =
        let val tau = boundaryTau (z, d)
        in (RealVector.tabulate (n, fn i => RealArray.sub (z, i) + tau * RealArray.sub (d, i)), true) end

      fun cgLoop (k : int, rr : real) : RealVector.vector * bool =
        if k >= maxCg orelse Math.sqrt rr <= tolCg * rNorm0 then
          (RealArray.vector z, false)
        else
          let
            val dVec = RealArray.vector d
            val hd = hv dVec
            val dhd = C.dot (dVec, hd)
          in
            if dhd <= 1.0e~18 * C.dot (dVec, dVec) then stepToBoundary ()
            else
              let
                val alpha = rr / dhd
                val zNext = RealArray.tabulate (n, fn i => RealArray.sub (z, i) + alpha * RealArray.sub (d, i))
              in
                if C.norm2Arr zNext >= delta then stepToBoundary ()
                else
                  let
                    val () =
                      let fun upd i =
                            if i >= n then ()
                            else (RealArray.update (z, i, RealArray.sub (zNext, i));
                                  RealArray.update (r, i, RealArray.sub (r, i) + alpha * RealVector.sub (hd, i));
                                  upd (i + 1))
                      in upd 0 end
                    val rrNew = C.dotArr (r, r)
                  in
                    if Math.sqrt rrNew <= tolCg * rNorm0 then (RealArray.vector z, false)
                    else
                      let
                        val beta = rrNew / rr
                        fun updD i =
                          if i >= n then ()
                          else (RealArray.update (d, i, ~(RealArray.sub (r, i)) + beta * RealArray.sub (d, i));
                                updD (i + 1))
                      in updD 0; cgLoop (k + 1, rrNew) end
                  end
              end
          end
    in
      if rNorm0 <= 1.0e~16 then (C.zerosVec n, false)
      else cgLoop (0, rNorm0 * rNorm0)
    end

  fun solveTrustRegionUnconstrained (opts : options, np : norm_prob) : solution =
    let
      val n = #n np
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
      val tolO = #tolOpt opts
      val xArr = C.vecToArr (#x0 np)
      val bMat = eyeDenseArr n
      val useExact = (#hessianMode opts = ExactHessian) andalso isSome (#evalHL np)
      val useSr1 = (#hessianMode opts = Sr1)
      val useFd = (#hessianMode opts = FiniteDiff)
      val deltaMax = Real.max (1000.0, #initTrustRadius opts * 100.0)

      fun denseHv (arr : RealArray.array) (v : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (n, fn i =>
          let
            val base = i * n
            fun go (j, acc) =
              if j >= n then acc
              else go (j + 1, acc + RealArray.sub (arr, base + j) * RealVector.sub (v, j))
          in go (0, 0.0) end)

      fun loop (iter : int, delta : real) : solution =
        let
          val x = RealArray.vector xArr
          val f0 = #evalF np x
          val g0 = #evalG np x
          val gInf = C.normInf g0
        in
          if gInf <= tolO then
            makeSolution (np, Optimal, x, C.zerosVec 0, C.zerosVec n, C.zerosVec n, iter)
          else if iter >= maxIters then
            makeSolution (np, MaxIter, x, C.zerosVec 0, C.zerosVec n, C.zerosVec n, iter)
          else if !(#evalCount np) >= #maxEvals np then
            makeSolution (np, MaxEvals, x, C.zerosVec 0, C.zerosVec n, C.zerosVec n, iter)
          else if delta <= 1.0e~14 then
            makeSolution (np, Suboptimal, x, C.zerosVec 0, C.zerosVec n, C.zerosVec n, iter)
          else
            let
              val hvFn : RealVector.vector -> RealVector.vector =
                if useExact then
                  let val hSp = (valOf (#evalHL np)) (x, 1.0, C.zerosVec 0)
                  in fn v => C.spmvSafe (hSp, v) end
                else if useFd then
                  let val hSp = fdHessLag (np, x, 1.0, C.zerosVec 0)
                  in fn v => C.spmvSafe (hSp, v) end
                else denseHv bMat

              val cgTol = Real.min (0.5, Math.sqrt (C.norm2 g0))
              val (p, hitBnd) = steihaugTointCg (n, g0, hvFn, delta, cgTol)
              val hp = hvFn p
              val predRed = ~(C.dot (g0, p) + 0.5 * C.dot (p, hp))
              val xNew = RealVector.tabulate (n, fn j => RealVector.sub (x, j) + RealVector.sub (p, j))
              val fNew = #evalF np xNew
              val actRed = f0 - fNew
              val rho =
                if predRed <= 1.0e~18 then
                  if actRed > 0.0 then 1.0 else ~1.0
                else actRed / predRed

              (* Update quasi-Newton approximation even on rejected step for SR1! *)
              val () =
                if not useExact andalso not useFd andalso C.norm2 p > 1.0e~14 then
                  let
                    val gNew = #evalG np xNew
                    val yVec = RealVector.tabulate (n, fn j => RealVector.sub (gNew, j) - RealVector.sub (g0, j))
                  in
                    if useSr1 then sr1Update (n, bMat, p, yVec)
                    else bfgsDampedUpdate (n, bMat, p, yVec)
                  end
                else ()

              val deltaNext =
                if rho < 0.25 then 0.25 * C.norm2 p
                else if rho > 0.75 andalso hitBnd then Real.min (deltaMax, 2.0 * delta)
                else delta
              val () =
                if rho > 1.0e~4 then
                  let fun cp j = if j >= n then () else (RealArray.update (xArr, j, RealVector.sub (xNew, j)); cp (j + 1))
                  in cp 0 end
                else ()
            in
              loop (iter + 1, deltaNext)
            end
        end
    in
      loop (0, #initTrustRadius opts)
    end

  fun hasFiniteBoxBounds (np : norm_prob) : bool =
    let
      val n = #n np
      fun go j =
        if j >= n then false
        else if Real.isFinite (RealVector.sub (#colLo np, j))
                orelse Real.isFinite (RealVector.sub (#colHi np, j)) then true
        else go (j + 1)
    in go 0 end

  fun solveTrustRegion (opts : options, np : norm_prob) : solution =
    if #n np = 0 then
      makeSolution (np, Optimal, C.zerosVec 0, C.zerosVec (#mTot np), C.zerosVec 0, C.zerosVec 0, 0)
    else if #mTot np = 0 andalso not (hasFiniteBoxBounds np) then
      solveTrustRegionUnconstrained (opts, np)
    else if #mTot np = 0 then
      (* Box-constrained: delegate to FOAS/IPM with Hessian support *)
      if isSome (#evalHL np) andalso #hessianMode opts = ExactHessian then solveIpm (opts, np)
      else solveFoas (opts, np)
    else
      (* Constrained: ALM using smooth subproblems *)
      solveAlm (opts, np)

  (* ================================================================
     Public Entry Points
     ================================================================ *)

  fun solve (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val np = normalizeProblem (opts, prob)
    in
      case #method opts of
        Ipm => solveIpm (opts, np)
      | Sqp => solveSqp (opts, np)
      | Alm => solveAlm (opts, np)
      | TrustRegion => solveTrustRegion (opts, np)
      | Foas => solveFoas (opts, np)
      | Auto =>
          if #mTot np = 0 then
            if isSome (#evalHL np) andalso #hessianMode opts = ExactHessian andalso not (hasFiniteBoxBounds np) then
              solveTrustRegion (opts, np)
            else solveFoas (opts, np)
          else if #n np <= 25 andalso #mTot np <= 40 andalso not (isSome (#evalHL np)) then
            solveSqp (opts, np)
          else
            solveIpm (opts, np)
    end

  fun setMethod (m : method, opts : options) : options = {
    method = m,
    hessianMode = #hessianMode opts,
    tolFeas = #tolFeas opts,
    tolOpt = #tolOpt opts,
    tolComp = #tolComp opts,
    maxIter = #maxIter opts,
    maxFuncEvals = #maxFuncEvals opts,
    initMu = #initMu opts,
    initTrustRadius = #initTrustRadius opts,
    limits = #limits opts
  }

  fun ipm opts prob = solve (setMethod (Ipm, opts)) prob
  fun sqp opts prob = solve (setMethod (Sqp, opts)) prob
  fun alm opts prob = solve (setMethod (Alm, opts)) prob
  fun trustRegion opts prob = solve (setMethod (TrustRegion, opts)) prob
  fun foas opts prob = solve (setMethod (Foas, opts)) prob
end
