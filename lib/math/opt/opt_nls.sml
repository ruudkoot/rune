(* Bound-constrained nonlinear least squares (TRF Coleman-Li & Dogbox, `e04gg`)
   and general constrained robust data fitting (`L2`, `L1`, `LInf`, `Huber`,
   `SoftL1`, `Cauchy`, `Arctan`, `ElasticNet`, `e04gn`).

   Implements: OPT_NLS *)
structure OptNls :> OPT_NLS =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status

  datatype method =
      Trf
    | Dogbox
    | Auto

  datatype loss =
      L2
    | L1
    | LInf
    | Huber of real
    | SoftL1 of real
    | Cauchy of real
    | Arctan of real
    | ElasticNet of {l1 : real, l2 : real}

  type problem = {
    n : int,
    m : int,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    evalRes : RealVector.vector -> RealVector.vector,
    evalJac : (RealVector.vector -> Tensor.f64) option,
    evalJacSparse : (RealVector.vector -> SparseMat.f64) option,
    jacPattern : (int * int) list option
  }

  type data_fit_problem = {
    n : int,
    m : int,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    evalRes : RealVector.vector -> RealVector.vector,
    evalJac : (RealVector.vector -> Tensor.f64) option,
    loss : loss,
    linA : SparseMat.f64 option,
    linLower : RealVector.vector option,
    linUpper : RealVector.vector option,
    mCon : int,
    conLower : RealVector.vector,
    conUpper : RealVector.vector,
    evalCon : (RealVector.vector -> RealVector.vector) option,
    evalConJac : (RealVector.vector -> SparseMat.f64) option
  }

  type options = {
    method : method,
    tolGrad : real,
    tolStep : real,
    tolCost : real,
    maxIter : int,
    maxFuncEvals : int,
    initTrustRadius : real,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    cost : real,
    x : RealVector.vector,
    residuals : RealVector.vector,
    gradNorm : real,
    primalRes : real,
    iterations : int,
    funcEvals : int
  }

  val defaultOptions : options = {
    method = Auto,
    tolGrad = 1.0e~8,
    tolStep = 1.0e~8,
    tolCost = 1.0e~8,
    maxIter = 500,
    maxFuncEvals = 10000,
    initTrustRadius = 1.0,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#tolGrad opts)) orelse #tolGrad opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolGrad must be finite and positive")
      else if not (Real.isFinite (#tolStep opts)) orelse #tolStep opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolStep must be finite and positive")
      else if not (Real.isFinite (#tolCost opts)) orelse #tolCost opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolCost must be finite and positive")
      else if #maxIter opts <= 0 then
        E.fail (E.InvalidConfig, "maxIter must be positive")
      else if #maxFuncEvals opts <= 0 then
        E.fail (E.InvalidConfig, "maxFuncEvals must be positive")
      else if not (Real.isFinite (#initTrustRadius opts)) orelse #initTrustRadius opts <= 0.0 then
        E.fail (E.InvalidConfig, "initTrustRadius must be finite and positive")
      else ()
    end

  fun validateLoss (ls : loss) : unit =
    case ls of
      L2 => ()
    | L1 => ()
    | LInf => ()
    | Huber d =>
        if not (Real.isFinite d) orelse d <= 0.0 then
          E.fail (E.InvalidConfig, "Huber delta must be finite and positive")
        else ()
    | SoftL1 c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          E.fail (E.InvalidConfig, "SoftL1 scale must be finite and positive")
        else ()
    | Cauchy c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          E.fail (E.InvalidConfig, "Cauchy scale must be finite and positive")
        else ()
    | Arctan c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          E.fail (E.InvalidConfig, "Arctan scale must be finite and positive")
        else ()
    | ElasticNet {l1, l2} =>
        if not (Real.isFinite l1) orelse l1 < 0.0 orelse not (Real.isFinite l2) orelse l2 < 0.0 then
          E.fail (E.InvalidConfig, "ElasticNet l1 and l2 weights must be finite and non-negative")
        else ()

  fun checkBoxFeasible (lo : RealVector.vector, hi : RealVector.vector) : bool =
    let
      val n = RealVector.length lo
      fun go j =
        if j >= n then true
        else if RealVector.sub (lo, j) > RealVector.sub (hi, j) + 1.0e~12 then false
        else go (j + 1)
    in go 0 end

  fun projectBox (lo : RealVector.vector, hi : RealVector.vector, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn j =>
      C.clamp (RealVector.sub (lo, j), RealVector.sub (hi, j), RealVector.sub (x, j)))

  fun fdDenseJac (evalR : RealVector.vector -> RealVector.vector, m : int, x : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length x
      val arr = C.vecToArr x
      val jArr = RealArray.array (m * n, 0.0)
      fun colLoop j =
        if j >= n then ()
        else
          let
            val xj = RealArray.sub (arr, j)
            val h = C.cbrtEps * Real.max (1.0, Real.abs xj)
            val () = RealArray.update (arr, j, xj + h)
            val rp = evalR (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj - h)
            val rm = evalR (RealArray.vector arr)
            val () = RealArray.update (arr, j, xj)
            fun rowLoop i =
              if i >= m then ()
              else
                let val d = (RealVector.sub (rp, i) - RealVector.sub (rm, i)) / (2.0 * h)
                in
                  if Real.isFinite d then RealArray.update (jArr, i * n + j, d)
                  else E.fail (E.NonFiniteInput, "finite-difference Jacobian produced non-finite value");
                  rowLoop (i + 1)
                end
          in rowLoop 0; colLoop (j + 1) end
    in
      colLoop 0;
      RealArray.vector jArr
    end

  (* Evaluate smooth robust rho(z), rho'(z), rho''(z) for z = r_i^2 *)
  fun smoothLossEval (ls : loss, r : real) : real * real * real =
    let val z = r * r
    in
      case ls of
        L2 => (0.5 * z, 1.0, 0.0)
      | Huber d =>
          let val ar = Real.abs r
          in
            if ar <= d then (0.5 * z, 1.0, 0.0)
            else
              let
                val sq = Math.sqrt z
                val rho = d * (ar - 0.5 * d)
                val drho = d / sq
                val d2rho = ~d / (2.0 * z * sq)
              in (rho, drho, d2rho) end
          end
      | SoftL1 c =>
          let
            val c2 = c * c
            val t = Math.sqrt (1.0 + z / c2)
            val rho = c2 * (t - 1.0)
            val drho = 1.0 / t
            val d2rho = ~1.0 / (2.0 * c2 * t * t * t)
          in (rho, drho, d2rho) end
      | Cauchy c =>
          let
            val c2 = c * c
            val t = 1.0 + z / c2
            val rho = 0.5 * c2 * Math.ln t
            val drho = 1.0 / t
            val d2rho = ~1.0 / (c2 * t * t)
          in (rho, drho, d2rho) end
      | Arctan c =>
          let
            val c2 = c * c
            val u = z / c2
            val t = 1.0 + u * u
            val rho = 0.5 * c2 * Math.atan u
            val drho = 1.0 / t
            val d2rho = (~2.0 * u) / (c2 * t * t)
          in (rho, drho, d2rho) end
      | _ => (0.5 * z, 1.0, 0.0)
    end

  fun totalSmoothCost (ls : loss, r : RealVector.vector) : real =
    let
      val m = RealVector.length r
      fun go (i, acc) =
        if i >= m then acc
        else
          let val (v, _, _) = smoothLossEval (ls, RealVector.sub (r, i))
          in go (i + 1, acc + v) end
    in go (0, 0.0) end

  (* Solve exact trust-region subproblem min_{||p||_2 <= delta} g^T p + 0.5 p^T H p
     using symmetric eigendecomposition (More-Sorensen secular equation) for dense n x n H *)
  fun solveTrustSubDense (n : int, hVec : RealVector.vector, gVec : RealVector.vector, delta : real)
      : RealVector.vector =
    if n = 0 then C.zerosVec 0
    else
      let
        val hSym = C.symmetrizeTensor (Tensor.fromRealVector ([n, n], hVec))
        val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} hSym
        val ev = Tensor.toRealVector values
        val qv = Tensor.toRealVector vectors
        (* gHat = Q^T g *)
        val gHat = RealVector.tabulate (n, fn k =>
          let
            fun go (i, acc) =
              if i >= n then acc
              else go (i + 1, acc + RealVector.sub (qv, i * n + k) * RealVector.sub (gVec, i))
          in go (0, 0.0) end)
        val minEv = RealVector.sub (ev, 0)

        fun evalNorm (lam : real) : real =
          let
            fun go (k, acc) =
              if k >= n then Math.sqrt acc
              else
                let
                  val denom = RealVector.sub (ev, k) + lam
                  val v = if Real.abs denom <= 1.0e~30 then 0.0 else RealVector.sub (gHat, k) / denom
                in go (k + 1, acc + v * v) end
          in go (0, 0.0) end

        fun buildStep (lam : real) : RealVector.vector =
          let
            val pHat = RealVector.tabulate (n, fn k =>
              let val denom = RealVector.sub (ev, k) + lam
              in if Real.abs denom <= 1.0e~30 then 0.0 else ~(RealVector.sub (gHat, k)) / denom end)
          in
            RealVector.tabulate (n, fn i =>
              let
                fun go (k, acc) =
                  if k >= n then acc
                  else go (k + 1, acc + RealVector.sub (qv, i * n + k) * RealVector.sub (pHat, k))
              in go (0, 0.0) end)
          end
      in
        if minEv > 1.0e~12 andalso evalNorm 0.0 <= delta then
          buildStep 0.0
        else
          let
            val gNorm = C.norm2 gVec
            val lamLo0 = Real.max (0.0, ~minEv + 1.0e~12 * Real.max (1.0, Real.abs minEv))
            val lamHi0 = Real.max (lamLo0 + 1.0, gNorm / Real.max (1.0e~14, delta) + Real.abs minEv + 1.0)
            (* Check hard case where gHat[0] ~ 0 and ||p(lamLo)|| < delta *)
            val pLoNorm = evalNorm lamLo0
          in
            if pLoNorm < delta andalso minEv < 0.0 then
              let
                val pBase = buildStep lamLo0
                val tau = Math.sqrt (Real.max (0.0, delta * delta - pLoNorm * pLoNorm))
              in
                RealVector.tabulate (n, fn i => RealVector.sub (pBase, i) + tau * RealVector.sub (qv, i * n))
              end
            else
              let
                fun expandHi hi =
                  if evalNorm hi <= delta orelse hi > 1.0e20 then hi else expandHi (2.0 * hi)
                val hiInit = expandHi lamHi0
                fun bisect (lo, hi, it) =
                  if it >= 60 orelse (hi - lo) <= 1.0e~12 * Real.max (1.0, lo) then 0.5 * (lo + hi)
                  else
                    let val mid = 0.5 * (lo + hi)
                    in if evalNorm mid > delta then bisect (mid, hi, it + 1) else bisect (lo, mid, it + 1) end
                val lamStar = bisect (lamLo0, hiInit, 0)
              in buildStep lamStar end
          end
      end
      handle _ =>
        let val gn = C.norm2 gVec
        in if gn <= 1.0e~16 then C.zerosVec n else RealVector.map (fn v => ~(delta / gn) * v) gVec end

  (* Coleman-Li scaling vector v(x) and diagonal derivative dv(x) *)
  fun colemanLiScale (x : RealVector.vector, g : RealVector.vector,
                      lo : RealVector.vector, hi : RealVector.vector)
      : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length x
      val vArr = RealArray.array (n, 1.0)
      val dvArr = RealArray.array (n, 0.0)
      fun loop j =
        if j >= n then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val gj = RealVector.sub (g, j)
            val lj = RealVector.sub (lo, j)
            val uj = RealVector.sub (hi, j)
          in
            if gj < 0.0 andalso Real.isFinite uj then
              (RealArray.update (vArr, j, Real.max (0.0, uj - xj));
               RealArray.update (dvArr, j, ~1.0))
            else if gj > 0.0 andalso Real.isFinite lj then
              (RealArray.update (vArr, j, Real.max (0.0, xj - lj));
               RealArray.update (dvArr, j, 1.0))
            else
              (RealArray.update (vArr, j, 1.0);
               RealArray.update (dvArr, j, 0.0));
            loop (j + 1)
          end
    in
      loop 0;
      (RealArray.vector vArr, RealArray.vector dvArr)
    end

  (* Strictly interior step distance alpha in [0, 1] along step p from x inside [lo, hi] *)
  fun stepToBounds (x : RealVector.vector, p : RealVector.vector,
                    lo : RealVector.vector, hi : RealVector.vector) : real * int =
    let
      val n = RealVector.length x
      fun go (j, aMin, hitIdx) =
        if j >= n then (aMin, hitIdx)
        else
          let
            val xj = RealVector.sub (x, j)
            val pj = RealVector.sub (p, j)
            val lj = RealVector.sub (lo, j)
            val uj = RealVector.sub (hi, j)
            val (a1, h1) =
              if pj < ~1.0e~16 andalso Real.isFinite lj then
                let val a = Real.max (0.0, (lj - xj) / pj)
                in if a < aMin then (a, j) else (aMin, hitIdx) end
              else (aMin, hitIdx)
            val (a2, h2) =
              if pj > 1.0e~16 andalso Real.isFinite uj then
                let val a = Real.max (0.0, (uj - xj) / pj)
                in if a < a1 then (a, j) else (a1, h1) end
              else (a1, h1)
          in go (j + 1, a2, h2) end
    in go (0, 1.0, ~1) end

  fun makeStrictlyFeasible (x : RealVector.vector, lo : RealVector.vector, hi : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn j =>
      let
        val lj = RealVector.sub (lo, j)
        val uj = RealVector.sub (hi, j)
        val xj = C.clamp (lj, uj, RealVector.sub (x, j))
      in
        if Real.isFinite lj andalso Real.isFinite uj andalso (uj - lj) <= 1.0e~12 then 0.5 * (lj + uj)
        else
          let
            val eps = 1.0e~10 * Real.max (1.0, Real.abs xj)
            val x1 = if Real.isFinite lj andalso xj <= lj + eps then lj + Real.min (eps, 0.01 * (uj - lj)) else xj
            val x2 = if Real.isFinite uj andalso x1 >= uj - eps then uj - Real.min (eps, 0.01 * (uj - lj)) else x1
          in C.clamp (lj, uj, x2) end
      end)

  (* Core TRF / Dogbox driver for smooth loss `ls` (L2, Huber, SoftL1, Cauchy, Arctan) *)
  fun solveBoxNls (opts : options, ls : loss, n : int, m : int,
                   x0 : RealVector.vector, colLo : RealVector.vector, colHi : RealVector.vector,
                   evalResRaw : RealVector.vector -> RealVector.vector,
                   evalJacDenseOpt : (RealVector.vector -> RealVector.vector) option) : solution =
    let
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals (#limits opts))
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))

      fun evalR (x : RealVector.vector) : RealVector.vector =
        let
          val () = evalCount := !evalCount + 1
          val r = evalResRaw x
          val () =
            if RealVector.length r <> m then E.fail (E.ShapeMismatch, "evalRes length must equal m")
            else C.checkFiniteVec ("evalRes", r)
        in r end

      fun evalJ (x : RealVector.vector) : RealVector.vector =
        case evalJacDenseOpt of
          SOME jf => jf x
        | NONE => fdDenseJac (evalR, m, x)

      (* Apply robust loss weighting to (r, J) to compute exact gradient g and Gauss-Newton Hessian J^T W J *)
      fun buildModel (r : RealVector.vector, jMat : RealVector.vector)
          : real * RealVector.vector * RealVector.vector =
        let
          val cost = totalSmoothCost (ls, r)
          val rWeighted = RealVector.tabulate (m, fn i =>
            let val ri = RealVector.sub (r, i)
                val (_, drho, _) = smoothLossEval (ls, ri)
            in drho * ri end)
          val g = C.denseMatVecT (m, n, jMat, rWeighted)
          (* Build H = J^T diag(w_i) J with safeguarded positive weights w_i = max(1e-6 * drho, drho + 2*d2rho*r^2) *)
          val hArr = RealArray.array (n * n, 0.0)
          fun rowLoop i =
            if i >= m then ()
            else
              let
                val ri = RealVector.sub (r, i)
                val (_, drho, d2rho) = smoothLossEval (ls, ri)
                val wi = Real.max (1.0e~6 * drho, drho + 2.0 * d2rho * ri * ri)
                val base = i * n
                fun loopA a =
                  if a >= n then ()
                  else
                    let val jia = RealVector.sub (jMat, base + a) * wi
                    in
                      if Real.!= (jia, 0.0) then
                        let
                          fun loopB b =
                            if b >= n then ()
                            else
                              let val v = jia * RealVector.sub (jMat, base + b)
                              in
                                RealArray.update (hArr, a * n + b, RealArray.sub (hArr, a * n + b) + v);
                                if a <> b then
                                  RealArray.update (hArr, b * n + a, RealArray.sub (hArr, b * n + a) + v)
                                else ();
                                loopB (b + 1)
                              end
                        in loopB a end
                      else ();
                      loopA (a + 1)
                    end
              in loopA 0; rowLoop (i + 1) end
          val () = rowLoop 0
        in
          (cost, g, RealArray.vector hArr)
        end

      val useDogbox = (#method opts = Dogbox)
      val xInit = if useDogbox then projectBox (colLo, colHi, x0) else makeStrictlyFeasible (x0, colLo, colHi)
      val xArr = C.vecToArr xInit
      val rInit = evalR xInit
      val delta0 = Real.max (#initTrustRadius opts, 0.1 * C.norm2 xInit)

      fun quadVal (g : RealVector.vector, h : RealVector.vector, p : RealVector.vector) : real =
        let val hp = C.denseMatVec (n, n, h, p)
        in C.dot (g, p) + 0.5 * C.dot (p, hp) end

      (* Compute TRF step (Coleman-Li with reflection and Cauchy fallback) *)
      fun trfStep (x : RealVector.vector, g : RealVector.vector, h : RealVector.vector, delta : real)
          : RealVector.vector * real * bool =
        let
          val (v, dv) = colemanLiScale (x, g, colLo, colHi)
          val dScale = RealVector.tabulate (n, fn j => Math.sqrt (Real.max (1.0e~20, RealVector.sub (v, j))))
          val gHat = RealVector.tabulate (n, fn j => RealVector.sub (dScale, j) * RealVector.sub (g, j))
          val hHat = RealVector.tabulate (n * n, fn idx =>
            let val i = idx div n
                val j = idx mod n
                val base = RealVector.sub (dScale, i) * RealVector.sub (h, idx) * RealVector.sub (dScale, j)
            in if i = j then base + RealVector.sub (g, i) * RealVector.sub (dv, i) else base end)
          val pHat = solveTrustSubDense (n, hHat, gHat, delta)
          val pRaw = RealVector.tabulate (n, fn j => RealVector.sub (dScale, j) * RealVector.sub (pHat, j))
          val (alphaB, hitIdx) = stepToBounds (x, pRaw, colLo, colHi)
          val pFeas =
            if alphaB >= 1.0 then pRaw
            else RealVector.map (fn z => 0.995 * alphaB * z) pRaw
          val qFeas = quadVal (g, h, pFeas)

          (* Optional Coleman-Li reflected step across hitIdx *)
          val (pBest1, qBest1) =
            if hitIdx >= 0 andalso alphaB < 1.0 then
              let
                val pToBnd = RealVector.map (fn z => alphaB * z) pRaw
                val pRefDir = RealVector.tabulate (n, fn j =>
                  let val rem = (1.0 - alphaB) * RealVector.sub (pRaw, j)
                  in if j = hitIdx then ~rem else rem end)
                val xBnd = RealVector.tabulate (n, fn j => RealVector.sub (x, j) + RealVector.sub (pToBnd, j))
                val (aRef, _) = stepToBounds (xBnd, pRefDir, colLo, colHi)
                val pRef = RealVector.tabulate (n, fn j =>
                  RealVector.sub (pToBnd, j) + 0.995 * aRef * RealVector.sub (pRefDir, j))
                (* Enforce trust-region norm in scaled space *)
                val pRefScaledNorm = C.norm2 (RealVector.tabulate (n, fn j =>
                  RealVector.sub (pRef, j) / Real.max (1.0e~12, RealVector.sub (dScale, j))))
                val pRefCapped =
                  if pRefScaledNorm > delta andalso pRefScaledNorm > 0.0 then
                    RealVector.map (fn z => z * (delta / pRefScaledNorm)) pRef
                  else pRef
                val qRef = quadVal (g, h, pRefCapped)
              in if qRef < qFeas then (pRefCapped, qRef) else (pFeas, qFeas) end
            else (pFeas, qFeas)

          (* Scaled steepest-descent Cauchy step safeguard *)
          val sdDir = RealVector.tabulate (n, fn j => ~(RealVector.sub (v, j) * RealVector.sub (g, j)))
          val sdNormS = C.norm2 gHat
          val (pOut, qOut) =
            if sdNormS <= 1.0e~20 then (pBest1, qBest1)
            else
              let
                val hsd = C.denseMatVec (n, n, h, sdDir)
                val curv = C.dot (sdDir, hsd)
                val tUncon = if curv > 1.0e~18 then ~(C.dot (g, sdDir)) / curv else delta / sdNormS
                val tTr = Real.min (tUncon, delta / sdNormS)
                val (tBnd, _) = stepToBounds (x, sdDir, colLo, colHi)
                val tUse = Real.min (tTr, 0.995 * tBnd)
                val pCauchy = RealVector.map (fn z => tUse * z) sdDir
                val qCauchy = quadVal (g, h, pCauchy)
              in if qCauchy < qBest1 then (pCauchy, qCauchy) else (pBest1, qBest1) end
          val pScaledNorm = C.norm2 (RealVector.tabulate (n, fn j =>
            RealVector.sub (pOut, j) / Real.max (1.0e~12, RealVector.sub (dScale, j))))
        in
          (pOut, ~qOut, pScaledNorm >= 0.95 * delta)
        end

      (* Compute Dogbox step inside rectangular box [x - delta, x + delta] intersect [colLo, colHi] *)
      fun dogboxStep (x : RealVector.vector, g : RealVector.vector, h : RealVector.vector, delta : real)
          : RealVector.vector * real * bool =
        let
          val bLo = RealVector.tabulate (n, fn j => Real.max (RealVector.sub (colLo, j) - RealVector.sub (x, j), ~delta))
          val bHi = RealVector.tabulate (n, fn j => Real.min (RealVector.sub (colHi, j) - RealVector.sub (x, j), delta))
          fun projP (p : RealVector.vector) = projectBox (bLo, bHi, p)

          (* Active bounds at x where -g points outward *)
          val gFree = RealVector.tabulate (n, fn j =>
            let val gj = RealVector.sub (g, j)
            in
              if (gj > 0.0 andalso RealVector.sub (bLo, j) >= ~1.0e~14)
                 orelse (gj < 0.0 andalso RealVector.sub (bHi, j) <= 1.0e~14) then 0.0
              else gj
            end)
          val gNorm = C.norm2 gFree
          val pCauchy =
            if gNorm <= 1.0e~20 then C.zerosVec n
            else
              let
                val dir = RealVector.map (fn z => ~z) gFree
                val hd = C.denseMatVec (n, n, h, dir)
                val curv = C.dot (dir, hd)
                val tOpt = if curv > 1.0e~18 then (gNorm * gNorm) / curv else delta / gNorm
                (* Find step to rectangular box boundary *)
                fun bndT (j, tM) =
                  if j >= n then tM
                  else
                    let val dj = RealVector.sub (dir, j)
                    in
                      if dj > 1.0e~16 then bndT (j + 1, Real.min (tM, RealVector.sub (bHi, j) / dj))
                      else if dj < ~1.0e~16 then bndT (j + 1, Real.min (tM, RealVector.sub (bLo, j) / dj))
                      else bndT (j + 1, tM)
                    end
                val tUse = Real.min (tOpt, bndT (0, Real.posInf))
              in projP (RealVector.map (fn z => tUse * z) dir) end

          (* Gauss-Newton step on free variables via damped dense solve *)
          val hReg = C.addDiag (n, h, 1.0e~10 * Real.max (1.0, C.normInf h))
          val pGn =
            case C.denseSolve (n, hReg, RealVector.map (fn z => ~z) gFree) of
              SOME s => s
            | NONE => pCauchy

          (* Dogleg interpolation between pCauchy and pGn inside [bLo, bHi] *)
          val pCand =
            let
              val diff = RealVector.tabulate (n, fn j => RealVector.sub (pGn, j) - RealVector.sub (pCauchy, j))
              fun findAlpha (j, aM) =
                if j >= n then aM
                else
                  let
                    val cj = RealVector.sub (pCauchy, j)
                    val dj = RealVector.sub (diff, j)
                    val lj = RealVector.sub (bLo, j)
                    val uj = RealVector.sub (bHi, j)
                  in
                    if dj > 1.0e~16 then findAlpha (j + 1, Real.min (aM, Real.max (0.0, (uj - cj) / dj)))
                    else if dj < ~1.0e~16 then findAlpha (j + 1, Real.min (aM, Real.max (0.0, (lj - cj) / dj)))
                    else findAlpha (j + 1, aM)
                  end
              val aDog = C.clamp (0.0, 1.0, findAlpha (0, 1.0))
              val pDog = projP (RealVector.tabulate (n, fn j => RealVector.sub (pCauchy, j) + aDog * RealVector.sub (diff, j)))
              val pProjGn = projP pGn
              val qC = quadVal (g, h, pCauchy)
              val qD = quadVal (g, h, pDog)
              val qG = quadVal (g, h, pProjGn)
            in
              if qG <= qD andalso qG <= qC then pProjGn
              else if qD <= qC then pDog
              else pCauchy
            end
        in
          (pCand, ~(quadVal (g, h, pCand)), C.normInf pCand >= 0.95 * delta)
        end

      fun optMeasure (x : RealVector.vector, g : RealVector.vector) : real =
        let val (v, _) = colemanLiScale (x, g, colLo, colHi)
        in
          let
            fun go (j, mx) =
              if j >= n then mx
              else go (j + 1, Real.max (mx, Real.abs (RealVector.sub (v, j) * RealVector.sub (g, j))))
          in go (0, 0.0) end
        end

      fun boxViol (x : RealVector.vector) : real =
        let
          fun go (j, mx) =
            if j >= n then mx
            else
              let
                val xj = RealVector.sub (x, j)
                val lo = RealVector.sub (colLo, j)
                val hi = RealVector.sub (colHi, j)
                val v1 = if Real.isFinite lo then Real.max (0.0, lo - xj) else 0.0
                val v2 = if Real.isFinite hi then Real.max (0.0, xj - hi) else 0.0
              in go (j + 1, Real.max (mx, Real.max (v1, v2))) end
        in go (0, 0.0) end

      fun mainLoop (iter : int, rCur : RealVector.vector, delta : real) : solution =
        let
          val x = RealArray.vector xArr
          val jMat = evalJ x
          val (cost, g, h) = buildModel (rCur, jMat)
          val gOpt = optMeasure (x, g)
        in
          if gOpt <= #tolGrad opts then
            {status = Optimal, cost = cost, x = projectBox (colLo, colHi, x),
             residuals = rCur, gradNorm = gOpt, primalRes = boxViol x,
             iterations = iter, funcEvals = !evalCount}
          else if iter >= maxIters then
            {status = MaxIter, cost = cost, x = projectBox (colLo, colHi, x),
             residuals = rCur, gradNorm = gOpt, primalRes = boxViol x,
             iterations = iter, funcEvals = !evalCount}
          else if !evalCount >= maxEvals then
            {status = MaxEvals, cost = cost, x = projectBox (colLo, colHi, x),
             residuals = rCur, gradNorm = gOpt, primalRes = boxViol x,
             iterations = iter, funcEvals = !evalCount}
          else if delta <= 1.0e~15 then
            {status = Optimal, cost = cost, x = projectBox (colLo, colHi, x),
             residuals = rCur, gradNorm = gOpt, primalRes = boxViol x,
             iterations = iter, funcEvals = !evalCount}
          else
            let
              (* Inner trust-region radius reduction until step accepted or converged *)
              fun innerStep (dCur : real, sub : int) : solution =
                if sub >= 30 orelse !evalCount >= maxEvals then
                  {status = if gOpt <= #tolGrad opts * 100.0 then Optimal else Stalled,
                   cost = cost, x = projectBox (colLo, colHi, x),
                   residuals = rCur, gradNorm = gOpt, primalRes = boxViol x,
                   iterations = iter, funcEvals = !evalCount}
                else
                  let
                    val (p, predRed, hitBnd) =
                      if useDogbox then dogboxStep (x, g, h, dCur)
                      else trfStep (x, g, h, dCur)
                    val pNorm = C.norm2 p
                    val xScale = Real.max (1.0, C.norm2 x)
                  in
                    if pNorm <= #tolStep opts * xScale andalso predRed <= #tolCost opts * Real.max (1.0, cost) then
                      {status = Optimal, cost = cost, x = projectBox (colLo, colHi, x),
                       residuals = rCur, gradNorm = gOpt, primalRes = boxViol x,
                       iterations = iter, funcEvals = !evalCount}
                    else
                      let
                        val xTry = projectBox (colLo, colHi,
                          RealVector.tabulate (n, fn j => RealVector.sub (x, j) + RealVector.sub (p, j)))
                        val rTry = evalR xTry
                        val costTry = totalSmoothCost (ls, rTry)
                        val actRed = cost - costTry
                        val ratio =
                          if predRed > 1.0e~20 then actRed / predRed
                          else if actRed >= 0.0 then 1.0
                          else ~1.0
                      in
                        if ratio > 1.0e~4 andalso costTry <= cost then
                          let
                            val dNext =
                              if ratio < 0.25 then 0.25 * dCur
                              else if ratio > 0.75 andalso hitBnd then Real.min (1.0e8, 2.0 * dCur)
                              else dCur
                            fun cp j = if j >= n then () else (RealArray.update (xArr, j, RealVector.sub (xTry, j)); cp (j + 1))
                            val () = cp 0
                          in
                            if actRed <= #tolCost opts * Real.max (1.0, cost)
                               andalso pNorm <= #tolStep opts * xScale
                               andalso ratio > 0.25 then
                              {status = Optimal, cost = costTry, x = xTry,
                               residuals = rTry, gradNorm = gOpt, primalRes = boxViol xTry,
                               iterations = iter + 1, funcEvals = !evalCount}
                            else mainLoop (iter + 1, rTry, dNext)
                          end
                        else
                          innerStep (0.25 * dCur, sub + 1)
                      end
                  end
            in
              innerStep (delta, 0)
            end
        end
    in
      if n = 0 orelse m = 0 then
        let val r0 = if m = 0 then C.zerosVec 0 else evalR xInit
        in {status = Optimal, cost = totalSmoothCost (ls, r0), x = xInit, residuals = r0,
            gradNorm = 0.0, primalRes = 0.0, iterations = 0, funcEvals = !evalCount} end
      else mainLoop (0, rInit, delta0)
    end

  fun bxnl (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val n = #n prob
      val m = #m prob
      val () =
        if n < 0 orelse m < 0 then E.fail (E.InvalidModel, "n and m must be non-negative")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else if m > #maxCons lim then E.fail (E.LimitExceeded, "m exceeds maxCons")
        else if RealVector.length (#x0 prob) <> n then E.fail (E.ShapeMismatch, "x0 length must equal n")
        else (C.checkFiniteVec ("x0", #x0 prob);
              C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n))
    in
      if not (checkBoxFeasible (#colLower prob, #colUpper prob)) then
        {status = Infeasible, cost = Real.posInf, x = #x0 prob, residuals = C.zerosVec m,
         gradNorm = Real.posInf, primalRes = 1.0, iterations = 0, funcEvals = 0}
      else
        let
          val jacOpt : (RealVector.vector -> RealVector.vector) option =
            case (#evalJac prob, #evalJacSparse prob, #jacPattern prob) of
              (SOME jf, _, _) =>
                SOME (fn x =>
                  let
                    val jt = jf x
                    val () =
                      case Tensor.shape jt of
                        [r, c] => if r <> m orelse c <> n then E.fail (E.ShapeMismatch, "evalJac shape must be [m, n]") else ()
                      | _ => E.fail (E.ShapeMismatch, "evalJac must return 2-D tensor")
                    val v = Tensor.toRealVector jt
                    val () = C.checkFiniteVec ("evalJac", v)
                  in v end)
            | (NONE, SOME jsf, _) =>
                SOME (fn x =>
                  let
                    val js = jsf x
                    val (r, c) = SparseMat.shape js
                    val () =
                      if r <> m orelse c <> n then E.fail (E.ShapeMismatch, "evalJacSparse shape must be [m, n]")
                      else C.checkFiniteSparse ("evalJacSparse", js)
                  in C.matToDenseVec (m, n, js) end)
            | (NONE, NONE, SOME pat) =>
                SOME (fn x =>
                  let
                    val js = OptAutograd.sparseJacobianFd {
                      f = #evalRes prob, rows = m, pattern = pat, step = NONE
                    } x
                  in C.matToDenseVec (m, n, js) end)
            | (NONE, NONE, NONE) => NONE
        in
          solveBoxNls (opts, L2, n, m, #x0 prob, #colLower prob, #colUpper prob, #evalRes prob, jacOpt)
        end
    end

  fun dataFit (opts : options) (prob : data_fit_problem) : solution =
    let
      val () = validateOptions opts
      val () = validateLoss (#loss prob)
      val lim = #limits opts
      val n = #n prob
      val m = #m prob
      val mCon = #mCon prob
      val () =
        if n < 0 orelse m < 0 orelse mCon < 0 then E.fail (E.InvalidModel, "dimensions must be non-negative")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else if m + mCon > #maxCons lim then E.fail (E.LimitExceeded, "residuals + constraints exceed maxCons")
        else if RealVector.length (#x0 prob) <> n then E.fail (E.ShapeMismatch, "x0 length must equal n")
        else (C.checkFiniteVec ("x0", #x0 prob);
              C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n);
              C.checkBoundVecs ("con", #conLower prob, #conUpper prob, mCon))
      val hasLin = isSome (#linA prob)
      val hasGenCons = hasLin orelse mCon > 0
      val jacDenseOpt : (RealVector.vector -> RealVector.vector) option =
        case #evalJac prob of
          NONE => NONE
        | SOME jf =>
            SOME (fn x =>
              let
                val jt = jf x
                val () =
                  case Tensor.shape jt of
                    [r, c] => if r <> m orelse c <> n then E.fail (E.ShapeMismatch, "evalJac shape must be [m, n]") else ()
                  | _ => E.fail (E.ShapeMismatch, "evalJac must return 2-D tensor")
                val v = Tensor.toRealVector jt
                val () = C.checkFiniteVec ("evalJac", v)
              in v end)

      fun evalJacMat x =
        case jacDenseOpt of
          SOME jf => jf x
        | NONE => fdDenseJac (#evalRes prob, m, x)

      fun exactLossCost (ls : loss, x : RealVector.vector, r : RealVector.vector) : real =
        case ls of
          L1 =>
            let fun go (i, a) = if i >= m then a else go (i + 1, a + Real.abs (RealVector.sub (r, i)))
            in go (0, 0.0) end
        | LInf => C.normInf r
        | ElasticNet {l1, l2} =>
            let
              fun l1Sum (j, a) = if j >= n then a else l1Sum (j + 1, a + Real.abs (RealVector.sub (x, j)))
            in 0.5 * C.dot (r, r) + l1 * l1Sum (0, 0.0) + 0.5 * l2 * C.dot (x, x) end
        | smooth => totalSmoothCost (smooth, r)

      val nlpOpts : OptNlp.options = {
        method = OptNlp.Sqp,
        hessianMode = OptNlp.Lbfgs,
        tolFeas = #tolGrad opts,
        tolOpt = #tolGrad opts,
        tolComp = #tolGrad opts,
        maxIter = #maxIter opts,
        maxFuncEvals = #maxFuncEvals opts,
        initMu = 0.1,
        initTrustRadius = #initTrustRadius opts,
        limits = lim
      }
    in
      if not (checkBoxFeasible (#colLower prob, #colUpper prob))
         orelse not (checkBoxFeasible (#conLower prob, #conUpper prob)) then
        {status = Infeasible, cost = Real.posInf, x = #x0 prob, residuals = C.zerosVec m,
         gradNorm = Real.posInf, primalRes = 1.0, iterations = 0, funcEvals = 0}
      else
        case (#loss prob, hasGenCons) of
          (L2, false) =>
            solveBoxNls (opts, L2, n, m, #x0 prob, #colLower prob, #colUpper prob, #evalRes prob, jacDenseOpt)
        | (Huber d, false) =>
            solveBoxNls (opts, Huber d, n, m, #x0 prob, #colLower prob, #colUpper prob, #evalRes prob, jacDenseOpt)
        | (SoftL1 c, false) =>
            solveBoxNls (opts, SoftL1 c, n, m, #x0 prob, #colLower prob, #colUpper prob, #evalRes prob, jacDenseOpt)
        | (Cauchy c, false) =>
            solveBoxNls (opts, Cauchy c, n, m, #x0 prob, #colLower prob, #colUpper prob, #evalRes prob, jacDenseOpt)
        | (Arctan c, false) =>
            solveBoxNls (opts, Arctan c, n, m, #x0 prob, #colLower prob, #colUpper prob, #evalRes prob, jacDenseOpt)
        | (L1, _) =>
            (* Exact L1 epigraph NLP: vars w = (x[0..n-1], u[0..m-1], v[0..m-1]), u,v >= 0,
               min sum(u + v) s.t. r(x) - u + v = 0 and original constraints *)
            let
              val nTot = n + 2 * m
              val r0 = #evalRes prob (#x0 prob)
              val w0 = RealVector.tabulate (nTot, fn k =>
                if k < n then RealVector.sub (#x0 prob, k)
                else if k < n + m then Real.max (0.0, RealVector.sub (r0, k - n)) + 0.01
                else Real.max (0.0, ~(RealVector.sub (r0, k - n - m))) + 0.01)
              val wLo = RealVector.tabulate (nTot, fn k =>
                if k < n then RealVector.sub (#colLower prob, k) else 0.0)
              val wHi = RealVector.tabulate (nTot, fn k =>
                if k < n then RealVector.sub (#colUpper prob, k) else Real.posInf)
              val mAll = m + mCon
              val cLo = RealVector.tabulate (mAll, fn i =>
                if i < m then 0.0 else RealVector.sub (#conLower prob, i - m))
              val cHi = RealVector.tabulate (mAll, fn i =>
                if i < m then 0.0 else RealVector.sub (#conUpper prob, i - m))
              fun splitX w = RealVector.tabulate (n, fn j => RealVector.sub (w, j))
              val linAExt = Option.map (fn a =>
                let val (mr, _) = SparseMat.shape a
                in SparseMat.fromTriplets TensorDtype.f64 {rows = mr, cols = nTot, entries = C.sparseToTriplets a} end)
                (#linA prob)
              val nSol = OptNlp.solve {
                method = OptNlp.Ipm, hessianMode = OptNlp.Lbfgs,
                tolFeas = #tolGrad opts, tolOpt = #tolGrad opts, tolComp = #tolGrad opts,
                maxIter = #maxIter opts, maxFuncEvals = #maxFuncEvals opts,
                initMu = 0.1, initTrustRadius = 1.0, limits = lim
              } {
                sense = OptLp.Minimize, n = nTot, m = mAll, x0 = w0,
                colLower = wLo, colUpper = wHi, conLower = cLo, conUpper = cHi,
                evalObj = fn w =>
                  let fun go (k, s) = if k >= nTot then s else go (k + 1, s + RealVector.sub (w, k))
                  in go (n, 0.0) end,
                evalGrad = SOME (fn _ => RealVector.tabulate (nTot, fn k => if k < n then 0.0 else 1.0)),
                evalCon = SOME (fn w =>
                  let
                    val x = splitX w
                    val r = #evalRes prob x
                    val cOrig = case #evalCon prob of SOME cf => cf x | NONE => C.zerosVec 0
                  in
                    RealVector.tabulate (mAll, fn i =>
                      if i < m then RealVector.sub (r, i) - RealVector.sub (w, n + i) + RealVector.sub (w, n + m + i)
                      else RealVector.sub (cOrig, i - m))
                  end),
                evalJac = SOME (fn w =>
                  let
                    val x = splitX w
                    val jr = evalJacMat x
                    val trips = ref ([] : (int * int * real) list)
                    fun addR i =
                      if i >= m then ()
                      else
                        let
                          fun addC j =
                            if j >= n then ()
                            else
                              let val v = RealVector.sub (jr, i * n + j)
                              in if Real.abs v > 0.0 then trips := (i, j, v) :: !trips else (); addC (j + 1) end
                        in
                          addC 0;
                          trips := (i, n + i, ~1.0) :: (i, n + m + i, 1.0) :: !trips;
                          addR (i + 1)
                        end
                    val () = addR 0
                    val () =
                      if mCon > 0 then
                        case #evalConJac prob of
                          SOME jf =>
                            List.app (fn (r, c, v) => trips := (m + r, c, v) :: !trips) (C.sparseToTriplets (jf x))
                        | NONE =>
                            let val jc = fdDenseJac (valOf (#evalCon prob), mCon, x)
                                fun rr i =
                                  if i >= mCon then ()
                                  else (let fun cc j = if j >= n then () else
                                          let val v = RealVector.sub (jc, i * n + j)
                                          in if Real.abs v > 0.0 then trips := (m + i, j, v) :: !trips else (); cc (j + 1) end
                                        in cc 0; rr (i + 1) end)
                            in rr 0 end
                      else ()
                  in SparseMat.fromTriplets TensorDtype.f64 {rows = mAll, cols = nTot, entries = !trips} end),
                evalHessLag = NONE,
                linA = linAExt, linLower = #linLower prob, linUpper = #linUpper prob
              }
              val xOut = splitX (#x nSol)
              val rOut = #evalRes prob xOut
            in
              {status = #status nSol, cost = exactLossCost (L1, xOut, rOut),
               x = xOut, residuals = rOut, gradNorm = #dualRes nSol,
               primalRes = #primalRes nSol, iterations = #iterations nSol, funcEvals = #funcEvals nSol}
            end
        | (LInf, _) =>
            (* Exact Chebyshev minimax epigraph NLP: vars w = (x[0..n-1], t),
               min t s.t. r_i(x) - t <= 0, -r_i(x) - t <= 0 and original constraints *)
            let
              val nTot = n + 1
              val r0 = #evalRes prob (#x0 prob)
              val t0 = C.normInf r0 + 0.1
              val w0 = RealVector.tabulate (nTot, fn k => if k < n then RealVector.sub (#x0 prob, k) else t0)
              val wLo = RealVector.tabulate (nTot, fn k => if k < n then RealVector.sub (#colLower prob, k) else 0.0)
              val wHi = RealVector.tabulate (nTot, fn k => if k < n then RealVector.sub (#colUpper prob, k) else Real.posInf)
              val mAll = 2 * m + mCon
              val cLo = RealVector.tabulate (mAll, fn i =>
                if i < 2 * m then Real.negInf else RealVector.sub (#conLower prob, i - 2 * m))
              val cHi = RealVector.tabulate (mAll, fn i =>
                if i < 2 * m then 0.0 else RealVector.sub (#conUpper prob, i - 2 * m))
              fun splitX w = RealVector.tabulate (n, fn j => RealVector.sub (w, j))
              val linAExt = Option.map (fn a =>
                let val (mr, _) = SparseMat.shape a
                in SparseMat.fromTriplets TensorDtype.f64 {rows = mr, cols = nTot, entries = C.sparseToTriplets a} end)
                (#linA prob)
              val nSol = OptNlp.solve nlpOpts {
                sense = OptLp.Minimize, n = nTot, m = mAll, x0 = w0,
                colLower = wLo, colUpper = wHi, conLower = cLo, conUpper = cHi,
                evalObj = fn w => RealVector.sub (w, n),
                evalGrad = SOME (fn _ => RealVector.tabulate (nTot, fn k => if k = n then 1.0 else 0.0)),
                evalCon = SOME (fn w =>
                  let
                    val x = splitX w
                    val t = RealVector.sub (w, n)
                    val r = #evalRes prob x
                    val cOrig = case #evalCon prob of SOME cf => cf x | NONE => C.zerosVec 0
                  in
                    RealVector.tabulate (mAll, fn i =>
                      if i < m then RealVector.sub (r, i) - t
                      else if i < 2 * m then ~(RealVector.sub (r, i - m)) - t
                      else RealVector.sub (cOrig, i - 2 * m))
                  end),
                evalJac = SOME (fn w =>
                  let
                    val x = splitX w
                    val jr = evalJacMat x
                    val trips = ref ([] : (int * int * real) list)
                    fun addR i =
                      if i >= m then ()
                      else
                        let
                          fun addC j =
                            if j >= n then ()
                            else
                              let val v = RealVector.sub (jr, i * n + j)
                              in
                                if Real.abs v > 0.0 then
                                  trips := (i, j, v) :: (m + i, j, ~v) :: !trips
                                else ();
                                addC (j + 1)
                              end
                        in
                          addC 0;
                          trips := (i, n, ~1.0) :: (m + i, n, ~1.0) :: !trips;
                          addR (i + 1)
                        end
                    val () = addR 0
                    val () =
                      if mCon > 0 then
                        case #evalConJac prob of
                          SOME jf =>
                            List.app (fn (r, c, v) => trips := (2 * m + r, c, v) :: !trips) (C.sparseToTriplets (jf x))
                        | NONE =>
                            let val jc = fdDenseJac (valOf (#evalCon prob), mCon, x)
                                fun rr i =
                                  if i >= mCon then ()
                                  else (let fun cc j = if j >= n then () else
                                          let val v = RealVector.sub (jc, i * n + j)
                                          in if Real.abs v > 0.0 then trips := (2 * m + i, j, v) :: !trips else (); cc (j + 1) end
                                        in cc 0; rr (i + 1) end)
                            in rr 0 end
                      else ()
                  in SparseMat.fromTriplets TensorDtype.f64 {rows = mAll, cols = nTot, entries = !trips} end),
                evalHessLag = NONE,
                linA = linAExt, linLower = #linLower prob, linUpper = #linUpper prob
              }
              val xOut = splitX (#x nSol)
              val rOut = #evalRes prob xOut
            in
              {status = #status nSol, cost = exactLossCost (LInf, xOut, rOut),
               x = xOut, residuals = rOut, gradNorm = #dualRes nSol,
               primalRes = #primalRes nSol, iterations = #iterations nSol, funcEvals = #funcEvals nSol}
            end
        | (ElasticNet {l1, l2}, _) =>
            (* Split x = xp - xm (xp, xm >= 0) to make l1 * ||x||_1 smooth linear! *)
            let
              val nTot = 2 * n
              val w0 = RealVector.tabulate (nTot, fn k =>
                if k < n then Real.max (0.0, RealVector.sub (#x0 prob, k)) + 0.01
                else Real.max (0.0, ~(RealVector.sub (#x0 prob, k - n))) + 0.01)
              val wLo = C.zerosVec nTot
              val wHi = RealVector.tabulate (nTot, fn _ => Real.posInf)
              fun toX w = RealVector.tabulate (n, fn j => RealVector.sub (w, j) - RealVector.sub (w, n + j))
              (* Original variable bounds colLo <= xp - xm <= colHi become linear constraints *)
              val linRowsOrig = case #linA prob of SOME a => SparseMat.rows a | NONE => 0
              val mLinTot = linRowsOrig + n
              val linTripsOrig =
                case #linA prob of
                  NONE => []
                | SOME a =>
                    List.concat (List.map (fn (r, c, v) => [(r, c, v), (r, n + c, ~v)]) (C.sparseToTriplets a))
              val boxTrips = List.concat (List.tabulate (n, fn j =>
                [(linRowsOrig + j, j, 1.0), (linRowsOrig + j, n + j, ~1.0)]))
              val aComb = SparseMat.fromTriplets TensorDtype.f64 {
                rows = mLinTot, cols = nTot, entries = linTripsOrig @ boxTrips
              }
              val lLoComb = RealVector.tabulate (mLinTot, fn i =>
                if i < linRowsOrig then RealVector.sub (valOf (#linLower prob), i)
                else RealVector.sub (#colLower prob, i - linRowsOrig))
              val lHiComb = RealVector.tabulate (mLinTot, fn i =>
                if i < linRowsOrig then RealVector.sub (valOf (#linUpper prob), i)
                else RealVector.sub (#colUpper prob, i - linRowsOrig))

              val nSol = OptNlp.solve {
                method = OptNlp.Ipm, hessianMode = OptNlp.Lbfgs,
                tolFeas = #tolGrad opts, tolOpt = #tolGrad opts, tolComp = #tolGrad opts,
                maxIter = #maxIter opts, maxFuncEvals = #maxFuncEvals opts,
                initMu = 0.1, initTrustRadius = 1.0, limits = lim
              } {
                sense = OptLp.Minimize, n = nTot, m = mCon, x0 = w0,
                colLower = wLo, colUpper = wHi, conLower = #conLower prob, conUpper = #conUpper prob,
                evalObj = fn w =>
                  let
                    val x = toX w
                    val r = #evalRes prob x
                    fun s1 (k, a) = if k >= nTot then a else s1 (k + 1, a + RealVector.sub (w, k))
                  in 0.5 * C.dot (r, r) + l1 * s1 (0, 0.0) + 0.5 * l2 * C.dot (x, x) end,
                evalGrad = SOME (fn w =>
                  let
                    val x = toX w
                    val r = #evalRes prob x
                    val jr = evalJacMat x
                    val gx = C.denseMatVecT (m, n, jr, r)
                  in
                    RealVector.tabulate (nTot, fn k =>
                      if k < n then RealVector.sub (gx, k) + l2 * RealVector.sub (x, k) + l1
                      else ~(RealVector.sub (gx, k - n) + l2 * RealVector.sub (x, k - n)) + l1)
                  end),
                evalCon = Option.map (fn cf => fn w => cf (toX w)) (#evalCon prob),
                evalJac = Option.map (fn jf => fn w =>
                  let val trips = C.sparseToTriplets (jf (toX w))
                      val ext = List.concat (List.map (fn (r, c, v) => [(r, c, v), (r, n + c, ~v)]) trips)
                  in SparseMat.fromTriplets TensorDtype.f64 {rows = mCon, cols = nTot, entries = ext} end) (#evalConJac prob),
                evalHessLag = NONE,
                linA = SOME aComb, linLower = SOME lLoComb, linUpper = SOME lHiComb
              }
              val xOut = projectBox (#colLower prob, #colUpper prob, toX (#x nSol))
              val rOut = #evalRes prob xOut
            in
              {status = #status nSol, cost = exactLossCost (ElasticNet {l1 = l1, l2 = l2}, xOut, rOut),
               x = xOut, residuals = rOut, gradNorm = #dualRes nSol,
               primalRes = #primalRes nSol, iterations = #iterations nSol, funcEvals = #funcEvals nSol}
            end
        | (smoothLs, true) =>
            (* Smooth robust loss WITH linear and/or nonlinear constraints -> OptNlp.sqp / ipm *)
            let
              val nSol = OptNlp.solve nlpOpts {
                sense = OptLp.Minimize, n = n, m = mCon, x0 = #x0 prob,
                colLower = #colLower prob, colUpper = #colUpper prob,
                conLower = #conLower prob, conUpper = #conUpper prob,
                evalObj = fn x => totalSmoothCost (smoothLs, #evalRes prob x),
                evalGrad = SOME (fn x =>
                  let
                    val r = #evalRes prob x
                    val jr = evalJacMat x
                    val rw = RealVector.tabulate (m, fn i =>
                      let val ri = RealVector.sub (r, i)
                          val (_, drho, _) = smoothLossEval (smoothLs, ri)
                      in drho * ri end)
                  in C.denseMatVecT (m, n, jr, rw) end),
                evalCon = #evalCon prob,
                evalJac = #evalConJac prob,
                evalHessLag = NONE,
                linA = #linA prob, linLower = #linLower prob, linUpper = #linUpper prob
              }
              val xOut = #x nSol
              val rOut = #evalRes prob xOut
            in
              {status = #status nSol, cost = totalSmoothCost (smoothLs, rOut),
               x = xOut, residuals = rOut, gradNorm = #dualRes nSol,
               primalRes = #primalRes nSol, iterations = #iterations nSol, funcEvals = #funcEvals nSol}
            end
    end
end
