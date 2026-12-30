(* Convex and indefinite quadratic programming (QP) solvers and constrained
   linear least-squares solvers: null-space active-set QP, sparse Mehrotra
   primal-dual QP IPM, OSQP-style ADMM, Lawson-Hanson NNLS, Stark-Parker BVLS,
   and equality/inequality constrained LSEI.

   Implements: OPT_QP *)
structure OptQp :> OPT_QP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype method =
      ActiveSet
    | Ipm
    | Admm
    | Auto

  type problem = {
    sense : sense,
    h : SparseMat.f64,
    c : RealVector.vector,
    objOffset : real,
    a : SparseMat.f64,
    rowLower : RealVector.vector,
    rowUpper : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector
  }

  type options = {
    method : method,
    tolFeas : real,
    tolOpt : real,
    tolGap : real,
    maxIter : int,
    rho : real,
    alpha : real,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    objVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    iterations : int
  }

  type lsq_solution = {
    status : status,
    x : RealVector.vector,
    dual : RealVector.vector,
    residualNorm : real,
    iterations : int
  }

  val defaultOptions : options = {
    method = Auto,
    tolFeas = 1.0e~8,
    tolOpt = 1.0e~8,
    tolGap = 1.0e~8,
    maxIter = 2000,
    rho = 0.1,
    alpha = 1.6,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
      else if not (Real.isFinite (#tolOpt opts)) orelse #tolOpt opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolOpt must be finite and positive")
      else if not (Real.isFinite (#tolGap opts)) orelse #tolGap opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolGap must be finite and positive")
      else if #maxIter opts <= 0 then
        E.fail (E.InvalidConfig, "maxIter must be positive")
      else if not (Real.isFinite (#rho opts)) orelse #rho opts <= 0.0 then
        E.fail (E.InvalidConfig, "rho must be finite and positive")
      else if not (Real.isFinite (#alpha opts)) orelse #alpha opts <= 0.0 orelse #alpha opts >= 2.0 then
        E.fail (E.InvalidConfig, "alpha must lie strictly in (0, 2)")
      else ()
    end

  fun validateProblem (lim : L.t, prob : problem) : int * int =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val (h1, h2) = SparseMat.shape (#h prob)
      val () =
        if h1 <> n orelse h2 <> n then
          E.fail (E.ShapeMismatch, "Hessian H must have shape [n, n] matching cols(A)")
        else if RealVector.length (#c prob) <> n then
          E.fail (E.ShapeMismatch, "c length must equal cols(A)")
        else ()
      val nnzTotal = SparseMat.nnz (#a prob) + SparseMat.nnz (#h prob)
      val () =
        if n > #maxVars lim then
          E.fail (E.LimitExceeded, "number of variables exceeds maxVars")
        else if m > #maxCons lim then
          E.fail (E.LimitExceeded, "number of constraints exceeds maxCons")
        else if nnzTotal > #maxNnz lim * 2 then
          E.fail (E.LimitExceeded, "number of nonzeros exceeds maxNnz")
        else ()
      val () = C.checkFinite ("objOffset", #objOffset prob)
      val () = C.checkFiniteVec ("c", #c prob)
      val () = C.checkFiniteSparse ("H", #h prob)
      val () = C.checkFiniteSparse ("A", #a prob)
      val () = C.checkBoundVecs ("row", #rowLower prob, #rowUpper prob, m)
      val () = C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n)
    in
      (m, n)
    end

  fun computeQpResiduals (h : SparseMat.f64, c : RealVector.vector, a : SparseMat.f64,
                          rL : RealVector.vector, rU : RealVector.vector,
                          cL : RealVector.vector, cU : RealVector.vector,
                          x : RealVector.vector, y : RealVector.vector, z : RealVector.vector)
      : {pRes : real, dRes : real, gap : real} =
    let
      val (m, n) = SparseMat.shape a
      val ax = C.spmvSafe (a, x)
      val hx = C.spmvSafe (h, x)
      val aty = C.spmvTSafe (a, y)
      fun pRow (i, mx) =
        if i >= m then mx
        else
          let
            val v = RealVector.sub (ax, i)
            val lo = RealVector.sub (rL, i)
            val hi = RealVector.sub (rU, i)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in pRow (i + 1, Real.max (mx, Real.max (v1, v2))) end
      fun pCol (j, mx) =
        if j >= n then mx
        else
          let
            val v = RealVector.sub (x, j)
            val lo = RealVector.sub (cL, j)
            val hi = RealVector.sub (cU, j)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in pCol (j + 1, Real.max (mx, Real.max (v1, v2))) end
      fun dLoop (j, mx) =
        if j >= n then mx
        else
          let
            val g = RealVector.sub (hx, j) + RealVector.sub (c, j)
                    - RealVector.sub (aty, j) - RealVector.sub (z, j)
          in dLoop (j + 1, Real.max (mx, Real.abs g)) end
      (* Complementarity gap *)
      fun compRow (i, acc) =
        if i >= m then acc
        else
          let
            val yi = RealVector.sub (y, i)
            val axi = RealVector.sub (ax, i)
            val lo = RealVector.sub (rL, i)
            val hi = RealVector.sub (rU, i)
            val term =
              if yi > 0.0 andalso Real.isFinite lo then Real.abs (yi * (axi - lo))
              else if yi < 0.0 andalso Real.isFinite hi then Real.abs (yi * (hi - axi))
              else 0.0
          in compRow (i + 1, acc + term) end
      fun compCol (j, acc) =
        if j >= n then acc
        else
          let
            val zj = RealVector.sub (z, j)
            val xj = RealVector.sub (x, j)
            val lo = RealVector.sub (cL, j)
            val hi = RealVector.sub (cU, j)
            val term =
              if zj > 0.0 andalso Real.isFinite lo then Real.abs (zj * (xj - lo))
              else if zj < 0.0 andalso Real.isFinite hi then Real.abs (zj * (hi - xj))
              else 0.0
          in compCol (j + 1, acc + term) end
      val objMag = Real.abs (0.5 * C.dot (x, hx) + C.dot (c, x))
      val comp = compCol (0, compRow (0, 0.0)) / (1.0 + objMag)
    in
      {pRes = pCol (0, pRow (0, 0.0)), dRes = dLoop (0, 0.0), gap = comp}
    end

  (* ================================================================
     1. Active-Set Null-Space QP Solver (Convex and Indefinite)
     ================================================================ *)

  datatype con_id =
      EqRow of int
    | LoRow of int
    | HiRow of int
    | EqCol of int
    | LoCol of int
    | HiCol of int

  fun conIdEq (a : con_id, b : con_id) : bool = a = b

  fun solveActiveSet (opts : options,
                      h : SparseMat.f64, c : RealVector.vector, a : SparseMat.f64,
                      rL : RealVector.vector, rU : RealVector.vector,
                      cL : RealVector.vector, cU : RealVector.vector)
      : status * RealVector.vector * RealVector.vector * RealVector.vector * int =
    let
      val (m, n) = SparseMat.shape a
      val tolFeas = #tolFeas opts
      val tolOpt = #tolOpt opts
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
    in
      if n = 0 then (Optimal, C.zerosVec 0, C.zerosVec m, C.zerosVec 0, 0)
      else
        let
          (* Phase I: find feasible starting point via OptLp with zero cost *)
          val lpOpts = {
            method = OptLp.DualSimplex,
            presolve = true,
            scale = true,
            crossover = false,
            tolFeas = tolFeas,
            tolOpt = tolOpt,
            tolGap = #tolGap opts,
            maxIter = maxIters,
            refactorFreq = 40,
            limits = #limits opts
          }
          val p1 = OptLp.solve lpOpts {
            sense = Minimize,
            c = C.zerosVec n,
            objOffset = 0.0,
            a = a,
            rowLower = rL,
            rowUpper = rU,
            colLower = cL,
            colUpper = cU
          }
        in
          if #status p1 <> Optimal then
            (#status p1, C.zerosVec n, C.zerosVec m, C.zerosVec n, #iterations p1)
          else
            let
              val hDense = C.matToDenseVec (n, n, h)
              val aDense = C.matToDenseVec (m, n, a)
              val xArr = C.vecToArr (#x p1)

              fun rowVec (i : int) : RealVector.vector =
                RealVector.tabulate (n, fn j => RealVector.sub (aDense, i * n + j))

              fun conRow (cid : con_id) : RealVector.vector =
                case cid of
                  EqRow i => rowVec i
                | LoRow i => rowVec i
                | HiRow i => rowVec i
                | EqCol j => RealVector.tabulate (n, fn k => if k = j then 1.0 else 0.0)
                | LoCol j => RealVector.tabulate (n, fn k => if k = j then 1.0 else 0.0)
                | HiCol j => RealVector.tabulate (n, fn k => if k = j then 1.0 else 0.0)

              (* Build linearly independent subset of working set via Modified Gram-Schmidt *)
              fun filterIndep (ws : con_id list) : con_id list =
                let
                  fun go ([], _, kept) = List.rev kept
                    | go (cid :: rest, basis, kept) =
                        let
                          val v = C.vecToArr (conRow cid)
                          val () = List.app (fn q =>
                            let
                              val d = C.dotArrVec (v, q)
                              fun sub k =
                                if k >= n then ()
                                else (RealArray.update (v, k, RealArray.sub (v, k) - d * RealVector.sub (q, k));
                                      sub (k + 1))
                            in sub 0 end) basis
                          val nrm = C.norm2Arr v
                        in
                          if nrm > 1.0e~10 then
                            let val q = RealVector.tabulate (n, fn k => RealArray.sub (v, k) / nrm)
                            in go (rest, q :: basis, cid :: kept) end
                          else go (rest, basis, kept)
                        end
                in
                  go (ws, [], [])
                end

              (* Initial working set: all equalities + active bounds at x0 *)
              val initWs =
                let
                  val x0 = RealArray.vector xArr
                  val ax0 = C.denseMatVec (m, n, aDense, x0)
                  fun addRows (i, acc) =
                    if i >= m then acc
                    else
                      let
                        val lo = RealVector.sub (rL, i)
                        val hi = RealVector.sub (rU, i)
                        val v = RealVector.sub (ax0, i)
                      in
                        if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                          addRows (i + 1, EqRow i :: acc)
                        else if Real.isFinite lo andalso Real.abs (v - lo) <= 1.0e~8 then
                          addRows (i + 1, LoRow i :: acc)
                        else if Real.isFinite hi andalso Real.abs (v - hi) <= 1.0e~8 then
                          addRows (i + 1, HiRow i :: acc)
                        else addRows (i + 1, acc)
                      end
                  fun addCols (j, acc) =
                    if j >= n then acc
                    else
                      let
                        val lo = RealVector.sub (cL, j)
                        val hi = RealVector.sub (cU, j)
                        val v = RealVector.sub (x0, j)
                      in
                        if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                          addCols (j + 1, EqCol j :: acc)
                        else if Real.isFinite lo andalso Real.abs (v - lo) <= 1.0e~8 then
                          addCols (j + 1, LoCol j :: acc)
                        else if Real.isFinite hi andalso Real.abs (v - hi) <= 1.0e~8 then
                          addCols (j + 1, HiCol j :: acc)
                        else addCols (j + 1, acc)
                      end
                in
                  filterIndep (addCols (0, addRows (0, [])))
                end

              fun inWs (cid : con_id, ws : con_id list) : bool =
                List.exists (fn w => conIdEq (w, cid)) ws

              fun packMultipliers (ws : con_id list, lam : RealVector.vector) : RealVector.vector * RealVector.vector =
                let
                  val yA = RealArray.array (m, 0.0)
                  val zA = RealArray.array (n, 0.0)
                  fun loop ([], _) = ()
                    | loop (cid :: rest, idx) =
                        let val lv = RealVector.sub (lam, idx)
                        in
                          (case cid of
                             EqRow i => RealArray.update (yA, i, RealArray.sub (yA, i) + lv)
                           | LoRow i => RealArray.update (yA, i, RealArray.sub (yA, i) + lv)
                           | HiRow i => RealArray.update (yA, i, RealArray.sub (yA, i) + lv)
                           | EqCol j => RealArray.update (zA, j, RealArray.sub (zA, j) + lv)
                           | LoCol j => RealArray.update (zA, j, RealArray.sub (zA, j) + lv)
                           | HiCol j => RealArray.update (zA, j, RealArray.sub (zA, j) + lv));
                          loop (rest, idx + 1)
                        end
                in
                  loop (ws, 0);
                  (RealArray.vector yA, RealArray.vector zA)
                end

              fun solveMultipliers (ws : con_id list, g : RealVector.vector) : RealVector.vector =
                let
                  val r = List.length ws
                in
                  if r = 0 then C.zerosVec 0
                  else
                    let
                      val rowsV = Vector.fromList (List.map conRow ws)
                      (* Build A_W^T of shape [n, r] *)
                      val awT = Tensor.fromRealVector ([n, r],
                        RealVector.tabulate (n * r, fn idx =>
                          let val row = idx div r
                              val col = idx mod r
                          in RealVector.sub (Vector.sub (rowsV, col), row) end))
                      val {solution, ...} = Lapack.lstsq {rcond = NONE} (awT, C.vecToTensor1 g)
                    in
                      Tensor.toRealVector solution
                    end
                    handle _ => C.zerosVec r
                end

              fun loop (iter : int, wsRaw : con_id list)
                  : status * RealVector.vector * RealVector.vector * RealVector.vector * int =
                let
                  val ws = filterIndep wsRaw
                  val xVec = RealArray.vector xArr
                  val hx = C.denseMatVec (n, n, hDense, xVec)
                  val g = RealVector.tabulate (n, fn j => RealVector.sub (hx, j) + RealVector.sub (c, j))
                in
                  if iter >= maxIters then
                    let
                      val lam = solveMultipliers (ws, g)
                      val (y, z) = packMultipliers (ws, lam)
                    in (MaxIter, xVec, y, z, iter) end
                  else
                    let
                      val r = List.length ws
                      val nz = n - r
                      (* Compute null-space basis Z of shape [n, nz] *)
                      val zMat : RealVector.vector =
                        if nz <= 0 then C.zerosVec 0
                        else if r = 0 then
                          RealVector.tabulate (n * n, fn idx =>
                            if idx div n = idx mod n then 1.0 else 0.0)
                        else
                          let
                            val rowsV = Vector.fromList (List.map conRow ws)
                            val awT = Tensor.fromRealVector ([n, r],
                              RealVector.tabulate (n * r, fn idx =>
                                let val row = idx div r
                                    val col = idx mod r
                                in RealVector.sub (Vector.sub (rowsV, col), row) end))
                            val {q, ...} = Lapack.qr {mode = Lapack.QrComplete} awT
                            val qFlat = Tensor.toRealVector q
                          in
                            RealVector.tabulate (n * nz, fn idx =>
                              let val row = idx div nz
                                  val col = idx mod nz
                              in RealVector.sub (qFlat, row * n + (r + col)) end)
                          end

                      (* Compute step p = Z pZ and whether it is a negative/zero curvature direction *)
                      val (pVec, isNegCurv) =
                        if nz <= 0 then (C.zerosVec n, false)
                        else
                          let
                            val gZ = C.denseMatVecT (n, nz, zMat, g)
                            val hZMat = C.denseMatMul (n, n, nz, hDense, zMat)
                            (* Z^T (H Z) of size nz x nz *)
                            val redH = RealVector.tabulate (nz * nz, fn idx =>
                              let
                                val i = idx div nz
                                val j = idx mod nz
                                fun dotCol (k, acc) =
                                  if k >= n then acc
                                  else dotCol (k + 1, acc + RealVector.sub (zMat, k * nz + i)
                                                          * RealVector.sub (hZMat, k * nz + j))
                              in dotCol (0, 0.0) end)
                            val redHT = C.symmetrizeTensor (Tensor.fromRealVector ([nz, nz], redH))
                            val negGZ = RealVector.map (fn v => ~v) gZ
                          in
                            case C.denseCholeskySolve (nz, Tensor.toRealVector redHT, negGZ) of
                              SOME pZ => (C.denseMatVec (n, nz, zMat, pZ), false)
                            | NONE =>
                                (* Indefinite or singular reduced Hessian: full eigendecomposition *)
                                let
                                  val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} redHT
                                  val evals = Tensor.toRealVector values
                                  val evecs = Tensor.toRealVector vectors
                                  val lamMin = RealVector.sub (evals, 0)
                                in
                                  if lamMin < ~1.0e~10 then
                                    (* Negative curvature direction along most negative eigenvector *)
                                    let
                                      val v0 = RealVector.tabulate (nz, fn i => RealVector.sub (evecs, i * nz))
                                      val sgn = if C.dot (gZ, v0) > 0.0 then ~1.0 else 1.0
                                      val pZ = RealVector.map (fn v => sgn * v) v0
                                    in
                                      (C.denseMatVec (n, nz, zMat, pZ), true)
                                    end
                                  else
                                    (* PSD singular reduced Hessian: check linear descent in nullspace of H_Z *)
                                    let
                                      val nullDir = RealArray.array (nz, 0.0)
                                      val posDir = RealArray.array (nz, 0.0)
                                      fun eigLoop k =
                                        if k >= nz then ()
                                        else
                                          let
                                            val lk = RealVector.sub (evals, k)
                                            val vk = RealVector.tabulate (nz, fn i => RealVector.sub (evecs, i * nz + k))
                                            val d = C.dot (gZ, vk)
                                          in
                                            if lk <= 1.0e~10 then
                                              (if Real.abs d > tolOpt then
                                                 let fun add i =
                                                       if i >= nz then ()
                                                       else (RealArray.update (nullDir, i,
                                                               RealArray.sub (nullDir, i) - d * RealVector.sub (vk, i));
                                                             add (i + 1))
                                                 in add 0 end
                                               else ())
                                            else
                                              let val coeff = (~d) / lk
                                                  fun add i =
                                                    if i >= nz then ()
                                                    else (RealArray.update (posDir, i,
                                                            RealArray.sub (posDir, i) + coeff * RealVector.sub (vk, i));
                                                          add (i + 1))
                                              in add 0 end;
                                            eigLoop (k + 1)
                                          end
                                      val () = eigLoop 0
                                      val nNrm = C.norm2Arr nullDir
                                    in
                                      if nNrm > tolOpt then
                                        (C.denseMatVec (n, nz, zMat, RealArray.vector nullDir), true)
                                      else
                                        (C.denseMatVec (n, nz, zMat, RealArray.vector posDir), false)
                                    end
                                end
                          end
                      val pNorm = C.norm2 pVec
                    in
                      if pNorm <= tolOpt then
                        (* Stationary on current working set: check multipliers *)
                        let
                          val lam = solveMultipliers (ws, g)
                          fun findDrop ([], _, bestIdx, bestViol) = (bestIdx, bestViol)
                            | findDrop (cid :: rest, idx, bestIdx, bestViol) =
                                let
                                  val lv = RealVector.sub (lam, idx)
                                  val viol =
                                    case cid of
                                      LoRow _ => ~lv
                                    | LoCol _ => ~lv
                                    | HiRow _ => lv
                                    | HiCol _ => lv
                                    | EqRow _ => 0.0
                                    | EqCol _ => 0.0
                                in
                                  if viol > bestViol then findDrop (rest, idx + 1, idx, viol)
                                  else findDrop (rest, idx + 1, bestIdx, bestViol)
                                end
                          val (dropIdx, maxViol) = findDrop (ws, 0, ~1, tolOpt)
                        in
                          if dropIdx < 0 then
                            let val (y, z) = packMultipliers (ws, lam)
                            in (Optimal, xVec, y, z, iter) end
                          else
                            let
                              fun removeAt ([], _, acc) = List.rev acc
                                | removeAt (w :: rest, idx, acc) =
                                    if idx = dropIdx then removeAt (rest, idx + 1, acc)
                                    else removeAt (rest, idx + 1, w :: acc)
                            in
                              loop (iter + 1, removeAt (ws, 0, []))
                            end
                        end
                      else
                        (* Line search to first blocking inactive constraint *)
                        let
                          val ax = C.denseMatVec (m, n, aDense, xVec)
                          val ap = C.denseMatVec (m, n, aDense, pVec)
                          fun scanRows (i, bestA, bestCid) =
                            if i >= m then (bestA, bestCid)
                            else
                              let
                                val api = RealVector.sub (ap, i)
                                val axi = RealVector.sub (ax, i)
                                val lo = RealVector.sub (rL, i)
                                val hi = RealVector.sub (rU, i)
                                val (a1, c1) =
                                  if api < ~1.0e~12 andalso Real.isFinite lo andalso not (inWs (LoRow i, ws)) andalso not (inWs (EqRow i, ws)) then
                                    let val step = Real.max (0.0, (lo - axi) / api)
                                    in if step < bestA then (step, SOME (LoRow i)) else (bestA, bestCid) end
                                  else (bestA, bestCid)
                                val (a2, c2) =
                                  if api > 1.0e~12 andalso Real.isFinite hi andalso not (inWs (HiRow i, ws)) andalso not (inWs (EqRow i, ws)) then
                                    let val step = Real.max (0.0, (hi - axi) / api)
                                    in if step < a1 then (step, SOME (HiRow i)) else (a1, c1) end
                                  else (a1, c1)
                              in scanRows (i + 1, a2, c2) end
                          fun scanCols (j, bestA, bestCid) =
                            if j >= n then (bestA, bestCid)
                            else
                              let
                                val pj = RealVector.sub (pVec, j)
                                val xj = RealVector.sub (xVec, j)
                                val lo = RealVector.sub (cL, j)
                                val hi = RealVector.sub (cU, j)
                                val (a1, c1) =
                                  if pj < ~1.0e~12 andalso Real.isFinite lo andalso not (inWs (LoCol j, ws)) andalso not (inWs (EqCol j, ws)) then
                                    let val step = Real.max (0.0, (lo - xj) / pj)
                                    in if step < bestA then (step, SOME (LoCol j)) else (bestA, bestCid) end
                                  else (bestA, bestCid)
                                val (a2, c2) =
                                  if pj > 1.0e~12 andalso Real.isFinite hi andalso not (inWs (HiCol j, ws)) andalso not (inWs (EqCol j, ws)) then
                                    let val step = Real.max (0.0, (hi - xj) / pj)
                                    in if step < a1 then (step, SOME (HiCol j)) else (a1, c1) end
                                  else (a1, c1)
                              in scanCols (j + 1, a2, c2) end
                          val (aBlock0, cid0) = scanRows (0, C.inf, NONE)
                          val (aBlock, blockCid) = scanCols (0, aBlock0, cid0)
                        in
                          if isNegCurv andalso not (Real.isFinite aBlock) then
                            (Unbounded, xVec, C.zerosVec m, C.zerosVec n, iter)
                          else
                            let
                              val alpha = if isNegCurv then aBlock else Real.min (1.0, aBlock)
                              fun updX j =
                                if j >= n then ()
                                else (RealArray.update (xArr, j, RealArray.sub (xArr, j) + alpha * RealVector.sub (pVec, j));
                                      updX (j + 1))
                              val () = updX 0
                              val wsNext =
                                case blockCid of
                                  SOME cid =>
                                    if isNegCurv orelse aBlock < 1.0 - 1.0e~12 then cid :: ws
                                    else ws
                                | NONE => ws
                            in
                              loop (iter + 1, wsNext)
                            end
                        end
                    end
                end
            in
              loop (0, initWs)
            end
        end
    end

  (* ================================================================
     2. Sparse Mehrotra Primal-Dual QP IPM over SparseLdlt
     ================================================================ *)

  fun solveQpIpm (opts : options,
                  h : SparseMat.f64, c : RealVector.vector, a : SparseMat.f64,
                  rL : RealVector.vector, rU : RealVector.vector,
                  cL : RealVector.vector, cU : RealVector.vector)
      : status * RealVector.vector * RealVector.vector * RealVector.vector * int =
    let
      val (m, n) = SparseMat.shape a
      val nW = n + m (* w = (x, s_r) with A x - s_r = 0 *)
      val loW = RealVector.tabulate (nW, fn j => if j < n then RealVector.sub (cL, j) else RealVector.sub (rL, j - n))
      val hiW = RealVector.tabulate (nW, fn j => if j < n then RealVector.sub (cU, j) else RealVector.sub (rU, j - n))
      val cW = RealVector.tabulate (nW, fn j => if j < n then RealVector.sub (c, j) else 0.0)

      (* Classify bounds on w_j: fixed vs lower/upper inequalities *)
      val fixedList = ref ([] : (int * real) list)
      val loBndIdx = Array.array (nW, ~1)
      val hiBndIdx = Array.array (nW, ~1)
      val nextBnd = ref 0
      val bndInfoList = ref ([] : (int * bool * real) list) (* (wIdx, isLower, boundVal) *)
      val () =
        let
          fun scan j =
            if j >= nW then ()
            else
              let
                val lo = RealVector.sub (loW, j)
                val hi = RealVector.sub (hiW, j)
              in
                if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                  fixedList := (j, 0.5 * (lo + hi)) :: !fixedList
                else
                  (if Real.isFinite lo then
                     let val id = !nextBnd
                     in nextBnd := id + 1; Array.update (loBndIdx, j, id);
                        bndInfoList := (j, true, lo) :: !bndInfoList end
                   else ();
                   if Real.isFinite hi then
                     let val id = !nextBnd
                     in nextBnd := id + 1; Array.update (hiBndIdx, j, id);
                        bndInfoList := (j, false, hi) :: !bndInfoList end
                   else ());
                scan (j + 1)
              end
        in scan 0 end

      val fixedVec = Vector.fromList (List.rev (!fixedList))
      val nFix = Vector.length fixedVec
      val mEq = m + nFix
      val bndVec = Vector.fromList (List.rev (!bndInfoList))
      val nIneq = Vector.length bndVec

      (* Build equality matrix M_all = [A, -I_m; E_fix] (mEq x nW) and rhs bEq *)
      val aTrips = C.sparseToTriplets a
      val mTrips =
        let
          val t1 = aTrips
          fun addSlacks (i, acc) =
            if i >= m then acc else addSlacks (i + 1, (i, n + i, ~1.0) :: acc)
          fun addFix (k, acc) =
            if k >= nFix then acc
            else addFix (k + 1, (m + k, #1 (Vector.sub (fixedVec, k)), 1.0) :: acc)
        in addFix (0, addSlacks (0, t1)) end
      val mAll = SparseMat.fromTriplets TensorDtype.f64 {rows = mEq, cols = nW, entries = mTrips}
      val bEq = RealVector.tabulate (mEq, fn i => if i < m then 0.0 else #2 (Vector.sub (fixedVec, i - m)))

      (* Build H_w (nW x nW) from H *)
      val hTrips = C.sparseToTriplets h
      val hW = SparseMat.fromTriplets TensorDtype.f64 {rows = nW, cols = nW, entries = hTrips}

      (* Static symmetric indefinite KKT matrix of size nKkt = nW + mEq:
         K = [ -(H_w + diag(D) + regP I)   M_all^T ]
             [  M_all                       regD I ] *)
      val nKkt = nW + mEq
      val ldltOpts : SparseLdlt.options = {
        mode = SparseLdlt.LdltIndefinite,
        ordering = SparseOrder.Amd,
        pivTol = 0.01,
        refineSteps = 1,
        limits = C.toSparseLimits (#limits opts)
      }

      fun buildKkt (diagD : RealVector.vector, regP : real, regD : real) : SparseMat.f64 =
        let
          val hPart = List.map (fn (r, col, v) => (r, col, ~v)) hTrips
          fun addDiagW (j, acc) =
            if j >= nW then acc
            else addDiagW (j + 1, (j, j, ~(RealVector.sub (diagD, j) + regP)) :: acc)
          fun addDiagEq (i, acc) =
            if i >= mEq then acc
            else addDiagEq (i + 1, (nW + i, nW + i, regD) :: acc)
          val off = List.foldl (fn ((r, col, v), acc) =>
            (nW + r, col, v) :: (col, nW + r, v) :: acc) hPart mTrips
        in
          SparseMat.fromTriplets TensorDtype.f64
            {rows = nKkt, cols = nKkt, entries = addDiagEq (0, addDiagW (0, off))}
        end

      val kktSym = SparseLdlt.analyze ldltOpts (buildKkt (RealVector.tabulate (nW, fn _ => 1.0), 1.0e~8, 1.0e~8))

      (* Unconstrained / equality-only convex QP fast path when nIneq = 0 *)
      val wA = RealArray.array (nW, 0.0)
      val yA = RealArray.array (mEq, 0.0)
      val vA = RealArray.array (nIneq, 1.0)
      val zA = RealArray.array (nIneq, 1.0)
      val maxIpm = Int.min (Int.min (#maxIter opts, #maxIter (#limits opts)), 150)
      val tolFeas = #tolFeas opts
      val tolOpt = #tolOpt opts
      val tolGap = #tolGap opts
      val normC = 1.0 + C.norm2 cW
      val normB = 1.0 + C.norm2 bEq
    in
      if nIneq = 0 then
        (* Single KKT solve! *)
        let
          val fac =
            SparseLdlt.factorize (kktSym, buildKkt (C.zerosVec nW, 1.0e~11, 1.0e~11))
            handle _ => E.fail (E.SingularKkt, "equality-constrained QP KKT matrix is singular")
          val {pos, neg, zero} = SparseLdlt.inertia fac
          val () =
            if zero > 0 orelse neg < nW then
              E.fail (E.NonConvexProblem, "Hessian is not positive semidefinite on nullspace")
            else ()
          val rhs = RealVector.tabulate (nKkt, fn k =>
            if k < nW then RealVector.sub (cW, k) else RealVector.sub (bEq, k - nW))
          val sol = Tensor.toRealVector (SparseLdlt.solveVec (fac, C.vecToTensor1 rhs))
          val xOut = RealVector.tabulate (n, fn j => RealVector.sub (sol, j))
          val yOut = RealVector.tabulate (m, fn i => RealVector.sub (sol, nW + i))
          val zOut = RealArray.array (n, 0.0)
          val () = Vector.appi (fn (k, (wIdx, _)) =>
            if wIdx < n then RealArray.update (zOut, wIdx, RealVector.sub (sol, nW + m + k)) else ()) fixedVec
        in
          (Optimal, xOut, yOut, RealArray.vector zOut, 1)
        end
      else
        let
          (* Initialize w near midpoint of finite bounds and slacks v >= 1, z >= 1 *)
          val () =
            let
              fun initW j =
                if j >= nW then ()
                else
                  let
                    val lo = RealVector.sub (loW, j)
                    val hi = RealVector.sub (hiW, j)
                    val w0 =
                      if Real.isFinite lo andalso Real.isFinite hi then 0.5 * (lo + hi)
                      else if Real.isFinite lo then lo + 1.0
                      else if Real.isFinite hi then hi - 1.0
                      else 0.0
                  in RealArray.update (wA, j, w0); initW (j + 1) end
            in initW 0 end
          val () = Vector.appi (fn (id, (j, isLo, bVal)) =>
            let
              val wj = RealArray.sub (wA, j)
              val slack = if isLo then wj - bVal else bVal - wj
            in
              RealArray.update (vA, id, Real.max (1.0, slack));
              RealArray.update (zA, id, 1.0)
            end) bndVec

          fun stepBound (arr : RealArray.array, d : RealVector.vector) : real =
            let
              fun go (i, aMax) =
                if i >= nIneq then aMax
                else
                  let val di = RealVector.sub (d, i)
                  in
                    if di < ~1.0e~20 then
                      go (i + 1, Real.min (aMax, ~(RealArray.sub (arr, i)) / di))
                    else go (i + 1, aMax)
                  end
            in Real.max (0.0, go (0, 1.0)) end

          fun solveStep (fac : real SparseLdlt.factor,
                         rd : RealVector.vector,
                         rp : RealVector.vector,
                         rv : RealVector.vector,
                         rc : RealVector.vector)
              : RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector =
            let
              (* Eliminate dv and dz:
                 For lower bound (w_j - v_i = lo_j): dv_i = dw_j + rv_i, dz_i = (rc_i - z_i dv_i) / v_i
                 For upper bound (hi_j - w_j = v_i): dv_i = -dw_j + rv_i, dz_i = (rc_i - z_i dv_i) / v_i
                 Stationarity: H dw - M^T dy - sum s_i dz_i = -rd  (s_i = +1 for lo, -1 for hi)
                 => -(H + diag(z/v)) dw + M^T dy = rd - sum s_i (rc_i - z_i rv_i) / v_i *)
              val rhsW = C.vecToArr rd
              val () = Vector.appi (fn (id, (j, isLo, _)) =>
                let
                  val sgn = if isLo then 1.0 else ~1.0
                  val vi = RealArray.sub (vA, id)
                  val zi = RealArray.sub (zA, id)
                  val rci = RealVector.sub (rc, id)
                  val rvi = RealVector.sub (rv, id)
                in
                  RealArray.update (rhsW, j,
                    RealArray.sub (rhsW, j) - sgn * (rci - zi * rvi) / vi)
                end) bndVec
              val rhs = RealVector.tabulate (nKkt, fn k =>
                if k < nW then RealArray.sub (rhsW, k) else RealVector.sub (rp, k - nW))
              val sol = Tensor.toRealVector (SparseLdlt.solveVec (fac, C.vecToTensor1 rhs))
              val dw = RealVector.tabulate (nW, fn j => RealVector.sub (sol, j))
              val dy = RealVector.tabulate (mEq, fn i => RealVector.sub (sol, nW + i))
              val dv = RealVector.tabulate (nIneq, fn id =>
                let
                  val (j, isLo, _) = Vector.sub (bndVec, id)
                  val sgn = if isLo then 1.0 else ~1.0
                in sgn * RealVector.sub (dw, j) + RealVector.sub (rv, id) end)
              val dz = RealVector.tabulate (nIneq, fn id =>
                (RealVector.sub (rc, id) - RealArray.sub (zA, id) * RealVector.sub (dv, id))
                / RealArray.sub (vA, id))
            in
              (dw, dy, dv, dz)
            end

          fun ipmLoop (iter : int, regP : real, regD : real) : status * int =
            let
              val wV = RealArray.vector wA
              val yV = RealArray.vector yA
              val vV = RealArray.vector vA
              val zV = RealArray.vector zA
              val hw = C.spmvSafe (hW, wV)
              val mw = C.spmvSafe (mAll, wV)
              val mty = C.spmvTSafe (mAll, yV)
              (* rd = H w + c - M^T y - sum s_i z_i *)
              val rdA = RealArray.tabulate (nW, fn j =>
                RealVector.sub (hw, j) + RealVector.sub (cW, j) - RealVector.sub (mty, j))
              val () = Vector.appi (fn (id, (j, isLo, _)) =>
                let val sgn = if isLo then 1.0 else ~1.0
                in RealArray.update (rdA, j, RealArray.sub (rdA, j) - sgn * RealVector.sub (zV, id)) end) bndVec
              val rd = RealArray.vector rdA
              val rp = RealVector.tabulate (mEq, fn i => RealVector.sub (bEq, i) - RealVector.sub (mw, i))
              val rv = RealVector.tabulate (nIneq, fn id =>
                let
                  val (j, isLo, bVal) = Vector.sub (bndVec, id)
                  val wj = RealVector.sub (wV, j)
                  val vi = RealVector.sub (vV, id)
                in if isLo then (wj - bVal) - vi else (bVal - wj) - vi end)
              val pErr = (C.norm2 rp + C.norm2 rv) / normB
              val dErr = C.norm2 rd / (normC + C.norm2 hw)
              val mu = C.dot (vV, zV) / Real.fromInt nIneq
              val objMag = Real.abs (0.5 * C.dot (wV, hw) + C.dot (cW, wV))
              val gapErr = C.dot (vV, zV) / (1.0 + objMag)
            in
              if pErr <= tolFeas andalso dErr <= tolOpt andalso gapErr <= tolGap then
                (Optimal, iter)
              else if iter >= maxIpm then
                if pErr <= 100.0 * tolFeas andalso dErr <= 100.0 * tolOpt andalso gapErr <= 100.0 * tolGap then
                  (Suboptimal, iter)
                else (MaxIter, iter)
              else if C.normInf wV > 1.0e14 orelse C.normInf yV > 1.0e14 then
                (InfeasibleOrUnbounded, iter)
              else
                let
                  val dA = RealArray.array (nW, 0.0)
                  val () = Vector.appi (fn (id, (j, _, _)) =>
                    let val ratio = C.clamp (1.0e~12, 1.0e12, RealArray.sub (zA, id) / RealArray.sub (vA, id))
                    in RealArray.update (dA, j, RealArray.sub (dA, j) + ratio) end) bndVec
                  val diagD = RealArray.vector dA
                  fun tryFac (rpR, rdR, tries) =
                    let
                      val fac = SparseLdlt.factorize (kktSym, buildKkt (diagD, rpR, rdR))
                      val {neg, ...} = SparseLdlt.inertia fac
                    in
                      if neg < nW then
                        if tries <= 0 then E.fail (E.NonConvexProblem, "QP Hessian is non-convex (wrong KKT inertia)")
                        else tryFac (rpR * 100.0, rdR * 10.0, tries - 1)
                      else SOME fac
                    end
                    handle E.Error info => raise E.Error info
                         | _ =>
                            if tries <= 0 then NONE
                            else tryFac (rpR * 100.0, rdR * 100.0, tries - 1)
                in
                  case tryFac (regP, regD, 4) of
                    NONE => (Stalled, iter)
                  | SOME fac =>
                      let
                        val rcAff = RealVector.tabulate (nIneq, fn id =>
                          ~(RealArray.sub (vA, id) * RealArray.sub (zA, id)))
                        val (_, _, dvAff, dzAff) = solveStep (fac, rd, rp, rv, rcAff)
                        val aPAff = stepBound (vA, dvAff)
                        val aDAff = stepBound (zA, dzAff)
                        val muAff =
                          let
                            fun go (id, acc) =
                              if id >= nIneq then acc / Real.fromInt nIneq
                              else
                                let
                                  val vi = RealArray.sub (vA, id) + aPAff * RealVector.sub (dvAff, id)
                                  val zi = RealArray.sub (zA, id) + aDAff * RealVector.sub (dzAff, id)
                                in go (id + 1, acc + Real.max (0.0, vi * zi)) end
                          in go (0, 0.0) end
                        val sigma =
                          if mu > 0.0 then
                            let val r = muAff / mu in C.clamp (1.0e~4, 0.8, r * r * r) end
                          else 0.1
                        val rcCor = RealVector.tabulate (nIneq, fn id =>
                          ~(RealArray.sub (vA, id) * RealArray.sub (zA, id))
                          - RealVector.sub (dvAff, id) * RealVector.sub (dzAff, id)
                          + sigma * mu)
                        val (dw, dy, dv, dz) = solveStep (fac, rd, rp, rv, rcCor)
                        val aP = Real.min (1.0, 0.995 * stepBound (vA, dv))
                        val aD = Real.min (1.0, 0.995 * stepBound (zA, dz))
                        val aBoth = Real.min (aP, aD)
                      in
                        if aBoth < 1.0e~12 then (Stalled, iter)
                        else
                          let
                            fun updW j =
                              if j >= nW then ()
                              else (RealArray.update (wA, j, RealArray.sub (wA, j) + aP * RealVector.sub (dw, j));
                                    updW (j + 1))
                            fun updY i =
                              if i >= mEq then ()
                              else (RealArray.update (yA, i, RealArray.sub (yA, i) + aD * RealVector.sub (dy, i));
                                    updY (i + 1))
                            fun updVZ id =
                              if id >= nIneq then ()
                              else
                                (RealArray.update (vA, id, Real.max (1.0e~15, RealArray.sub (vA, id) + aP * RealVector.sub (dv, id)));
                                 RealArray.update (zA, id, Real.max (1.0e~15, RealArray.sub (zA, id) + aD * RealVector.sub (dz, id)));
                                 updVZ (id + 1))
                          in
                            updW 0; updY 0; updVZ 0;
                            ipmLoop (iter + 1, Real.max (1.0e~11, regP * 0.5), Real.max (1.0e~11, regD * 0.5))
                          end
                      end
                end
            end

          val (st, iters) = ipmLoop (0, 1.0e~8, 1.0e~8)
          val xOut = RealVector.tabulate (n, fn j => RealArray.sub (wA, j))
          val yOut = RealVector.tabulate (m, fn i => RealArray.sub (yA, i))
          val zOutA = RealArray.array (n, 0.0)
          val () = Vector.appi (fn (id, (j, isLo, _)) =>
            if j < n then
              let val sgn = if isLo then 1.0 else ~1.0
              in RealArray.update (zOutA, j, RealArray.sub (zOutA, j) + sgn * RealArray.sub (zA, id)) end
            else ()) bndVec
          val () = Vector.appi (fn (k, (j, _)) =>
            if j < n then
              RealArray.update (zOutA, j, RealArray.sub (zOutA, j) + RealArray.sub (yA, m + k))
            else ()) fixedVec
        in
          (st, xOut, yOut, RealArray.vector zOutA, iters)
        end
    end

  (* ================================================================
     3. OSQP-Style ADMM for Large-Scale Sparse Convex QPs
     ================================================================ *)

  fun solveQpAdmm (opts : options,
                   h : SparseMat.f64, c : RealVector.vector, a : SparseMat.f64,
                   rL : RealVector.vector, rU : RealVector.vector,
                   cL : RealVector.vector, cU : RealVector.vector)
      : status * RealVector.vector * RealVector.vector * RealVector.vector * int =
    let
      val (m, n) = SparseMat.shape a
      val mAll = m + n
      (* Stack A_all = [A; I_n] *)
      val aTrips = C.sparseToTriplets a
      fun addI (j, acc) = if j >= n then acc else addI (j + 1, (m + j, j, 1.0) :: acc)
      val allTrips = addI (0, aTrips)
      val aAll = SparseMat.fromTriplets TensorDtype.f64 {rows = mAll, cols = n, entries = allTrips}
      val lAll = RealVector.tabulate (mAll, fn i => if i < m then RealVector.sub (rL, i) else RealVector.sub (cL, i - m))
      val uAll = RealVector.tabulate (mAll, fn i => if i < m then RealVector.sub (rU, i) else RealVector.sub (cU, i - m))
      val isEq = Vector.tabulate (mAll, fn i =>
        let val lo = RealVector.sub (lAll, i)
            val hi = RealVector.sub (uAll, i)
        in Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 end)
      val isFree = Vector.tabulate (mAll, fn i =>
        not (Real.isFinite (RealVector.sub (lAll, i))) andalso not (Real.isFinite (RealVector.sub (uAll, i))))

      val sigma = 1.0e~6
      val alpha = #alpha opts
      val hTrips = C.sparseToTriplets h
      val nKkt = n + mAll
      val ldltOpts : SparseLdlt.options = {
        mode = SparseLdlt.LdltIndefinite,
        ordering = SparseOrder.Amd,
        pivTol = 0.01,
        refineSteps = 1,
        limits = C.toSparseLimits (#limits opts)
      }

      fun makeRhoVec (rho : real) : RealVector.vector =
        RealVector.tabulate (mAll, fn i =>
          if Vector.sub (isFree, i) then 1.0e~9
          else if Vector.sub (isEq, i) then 1000.0 * rho
          else rho)

      fun buildKkt (rhoVec : RealVector.vector) : SparseMat.f64 =
        let
          fun addHDiag (j, acc) =
            if j >= n then acc else addHDiag (j + 1, (j, j, sigma) :: acc)
          fun addRhoDiag (i, acc) =
            if i >= mAll then acc
            else addRhoDiag (i + 1, (n + i, n + i, ~(1.0 / RealVector.sub (rhoVec, i))) :: acc)
          val off = List.foldl (fn ((r, col, v), acc) =>
            (n + r, col, v) :: (col, n + r, v) :: acc) hTrips allTrips
        in
          SparseMat.fromTriplets TensorDtype.f64
            {rows = nKkt, cols = nKkt, entries = addRhoDiag (0, addHDiag (0, off))}
        end

      val rhoInit = #rho opts
      val rhoVecRef = ref (makeRhoVec rhoInit)
      val kktSym = SparseLdlt.analyze ldltOpts (buildKkt (!rhoVecRef))
      val facRef = ref (SparseLdlt.factorize (kktSym, buildKkt (!rhoVecRef)))

      val xA = RealArray.array (n, 0.0)
      val zA = RealArray.array (mAll, 0.0)
      val yA = RealArray.array (mAll, 0.0) (* OSQP convention: y >= 0 for upper bound, y <= 0 for lower bound *)
      val tolFeas = #tolFeas opts
      val tolOpt = #tolOpt opts
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))

      fun projBound (i : int, v : real) : real =
        let
          val lo = RealVector.sub (lAll, i)
          val hi = RealVector.sub (uAll, i)
          val v1 = if Real.isFinite lo andalso v < lo then lo else v
        in
          if Real.isFinite hi andalso v1 > hi then hi else v1
        end

      fun admmLoop (iter : int, curRho : real) : status * int =
        let
          val rhoV = !rhoVecRef
          val rhs = RealVector.tabulate (nKkt, fn k =>
            if k < n then sigma * RealArray.sub (xA, k) - RealVector.sub (c, k)
            else
              let val i = k - n
              in RealArray.sub (zA, i) - RealArray.sub (yA, i) / RealVector.sub (rhoV, i) end)
          val sol = Tensor.toRealVector (SparseLdlt.solveVec (!facRef, C.vecToTensor1 rhs))
          val xTilde = RealVector.tabulate (n, fn j => RealVector.sub (sol, j))
          val nu = RealVector.tabulate (mAll, fn i => RealVector.sub (sol, n + i))
          val zTilde = RealVector.tabulate (mAll, fn i =>
            RealArray.sub (zA, i) + (RealVector.sub (nu, i) - RealArray.sub (yA, i)) / RealVector.sub (rhoV, i))
          (* Over-relaxation updates *)
          fun updX j =
            if j >= n then ()
            else (RealArray.update (xA, j, alpha * RealVector.sub (xTilde, j) + (1.0 - alpha) * RealArray.sub (xA, j));
                  updX (j + 1))
          val () = updX 0
          fun updZY i =
            if i >= mAll then ()
            else
              let
                val zOld = RealArray.sub (zA, i)
                val zHat = alpha * RealVector.sub (zTilde, i) + (1.0 - alpha) * zOld
                val ri = RealVector.sub (rhoV, i)
                val zNew = projBound (i, zHat + RealArray.sub (yA, i) / ri)
                val yNew =
                  if Vector.sub (isFree, i) then 0.0
                  else RealArray.sub (yA, i) + ri * (zHat - zNew)
              in
                RealArray.update (zA, i, zNew);
                RealArray.update (yA, i, yNew);
                updZY (i + 1)
              end
          val () = updZY 0
        in
          if (iter + 1) mod 25 = 0 orelse iter + 1 >= maxIters then
            let
              val xV = RealArray.vector xA
              val zV = RealArray.vector zA
              val yV = RealArray.vector yA
              val axAll = C.spmvSafe (aAll, xV)
              val hx = C.spmvSafe (h, xV)
              val aty = C.spmvTSafe (aAll, yV)
              val rPrim = RealVector.tabulate (mAll, fn i => RealVector.sub (axAll, i) - RealVector.sub (zV, i))
              val rDual = RealVector.tabulate (n, fn j =>
                RealVector.sub (hx, j) + RealVector.sub (c, j) + RealVector.sub (aty, j))
              val pNorm = C.normInf rPrim
              val dNorm = C.normInf rDual
              val pScale = Real.max (1.0, Real.max (C.normInf axAll, C.normInf zV))
              val dScale = Real.max (1.0, Real.max (C.normInf hx, Real.max (C.normInf c, C.normInf aty)))
              val epsP = tolFeas * pScale
              val epsD = tolOpt * dScale
            in
              if pNorm <= epsP andalso dNorm <= epsD then (Optimal, iter + 1)
              else if iter + 1 >= maxIters then
                if pNorm <= 100.0 * epsP andalso dNorm <= 100.0 * epsD then (Suboptimal, iter + 1)
                else (MaxIter, iter + 1)
              else
                let
                  val ratio =
                    if dNorm > 1.0e~14 andalso pNorm > 1.0e~14 then
                      Math.sqrt ((pNorm / pScale) / (dNorm / dScale))
                    else 1.0
                  val nextRho = C.clamp (1.0e~5, 1.0e5, curRho * ratio)
                  val finalRho =
                    if nextRho > 5.0 * curRho orelse curRho > 5.0 * nextRho then
                      let
                        val nv = makeRhoVec nextRho
                      in
                        (facRef := SparseLdlt.factorize (kktSym, buildKkt nv);
                         rhoVecRef := nv;
                         nextRho)
                        handle _ => curRho
                      end
                    else curRho
                in
                  admmLoop (iter + 1, finalRho)
                end
            end
          else
            admmLoop (iter + 1, curRho)
        end

      val (st, iters) = admmLoop (0, rhoInit)
      (* Convert OSQP dual sign (H x + c + A^T y_osqp = 0) to our convention (H x + c - A^T y - z = 0) *)
      val xOut = RealArray.vector xA
      val yOut = RealVector.tabulate (m, fn i => ~(RealArray.sub (yA, i)))
      val zOut = RealVector.tabulate (n, fn j => ~(RealArray.sub (yA, m + j)))
    in
      (st, xOut, yOut, zOut, iters)
    end

  (* ================================================================
     4. Top-Level QP `solve`
     ================================================================ *)

  fun solve (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val (m, n) = validateProblem (#limits opts, prob)
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val hSym0 = C.symmetrizeSparse (#h prob)
      val hMin = if isMax then SparseMat.neg hSym0 else hSym0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)
      val chosen =
        case #method opts of
          Auto =>
            if n <= 80 andalso m <= 200 then ActiveSet
            else Ipm
        | other => other
      val (st, x, yMin, zMin, iters) =
        case chosen of
          ActiveSet => solveActiveSet (opts, hMin, cMin, #a prob, #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob)
        | Ipm => solveQpIpm (opts, hMin, cMin, #a prob, #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob)
        | Admm => solveQpAdmm (opts, hMin, cMin, #a prob, #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob)
        | Auto => solveActiveSet (opts, hMin, cMin, #a prob, #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob)
      val {pRes, dRes, gap} =
        computeQpResiduals (hMin, cMin, #a prob, #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob, x, yMin, zMin)
      val hx = C.spmvSafe (hMin, x)
      val objMin = 0.5 * C.dot (x, hx) + C.dot (cMin, x) + offsetMin
      val yOut = if isMax then RealVector.map (fn v => ~v) yMin else yMin
      val zOut = if isMax then RealVector.map (fn v => ~v) zMin else zMin
    in
      {status = st, objVal = sign * objMin, x = x, y = yOut, z = zOut,
       primalRes = pRes, dualRes = dRes, dualityGap = gap, iterations = iters}
    end

  (* ================================================================
     5. Lawson-Hanson NNLS, Stark-Parker BVLS, and Lawson-Hanson LSEI
     ================================================================ *)

  fun solveLstsqSub (m : int, aFlat : RealVector.vector, b : RealVector.vector,
                     n : int, passiveCols : int list) : RealVector.vector =
    let
      val k = List.length passiveCols
    in
      if k = 0 then C.zerosVec 0
      else
        let
          val colsV = Vector.fromList passiveCols
          val subA = Tensor.fromRealVector ([m, k],
            RealVector.tabulate (m * k, fn idx =>
              let val r = idx div k
                  val c = idx mod k
              in RealVector.sub (aFlat, r * n + Vector.sub (colsV, c)) end))
          val {solution, ...} = Lapack.lstsq {rcond = NONE} (subA, C.vecToTensor1 b)
        in
          Tensor.toRealVector solution
        end
    end

  fun nnls ({a, b, tol, maxIter, limits} : {
        a : Tensor.f64,
        b : RealVector.vector,
        tol : real option,
        maxIter : int option,
        limits : OptLimits.t option
      }) : lsq_solution =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val (m, n) =
        case Tensor.shape a of
          [r, c] => (r, c)
        | _ => E.fail (E.ShapeMismatch, "nnls requires a 2-D tensor A")
      val () =
        if RealVector.length b <> m then E.fail (E.ShapeMismatch, "nnls b length must equal rows(A)")
        else if n > #maxVars lim orelse m > #maxCons lim then E.fail (E.LimitExceeded, "nnls dimensions exceed limits")
        else ()
      val () = C.checkFiniteTensor ("A", a)
      val () = C.checkFiniteVec ("b", b)
      val tolV = Option.getOpt (tol, 1.0e~10 * Real.fromInt (Int.max (m, n)))
      val maxIt = Int.min (Option.getOpt (maxIter, Int.max (5 * n, 100)), #maxIter lim)
      val () = if tolV <= 0.0 orelse maxIt <= 0 then E.fail (E.InvalidConfig, "invalid nnls tol/maxIter") else ()
      val aFlat = Tensor.toRealVector a
      val xA = RealArray.array (n, 0.0)
      val passive = Array.array (n, false)

      fun computeGrad () =
        let
          val ax = C.denseMatVec (m, n, aFlat, RealArray.vector xA)
          val r = RealVector.tabulate (m, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
        in (r, C.denseMatVecT (m, n, aFlat, r)) end

      fun passiveList () =
        let
          fun go (j, acc) =
            if j >= n then List.rev acc
            else if Array.sub (passive, j) then go (j + 1, j :: acc)
            else go (j + 1, acc)
        in go (0, []) end

      fun outer (iter : int) : status * int =
        let
          val (_, w) = computeGrad () (* w = A^T (b - A x) = -grad *)
          fun findBest (j, bestJ, bestW) =
            if j >= n then (bestJ, bestW)
            else if not (Array.sub (passive, j)) andalso RealVector.sub (w, j) > bestW then
              findBest (j + 1, j, RealVector.sub (w, j))
            else findBest (j + 1, bestJ, bestW)
          val (t, maxW) = findBest (0, ~1, tolV)
        in
          if t < 0 then (Optimal, iter)
          else if iter >= maxIt then (MaxIter, iter)
          else
            let
              val () = Array.update (passive, t, true)
              fun inner (innerIt : int) =
                if innerIt >= maxIt then ()
                else
                  let
                    val pCols = passiveList ()
                    val sSub = solveLstsqSub (m, aFlat, b, n, pCols)
                    val sFull = RealArray.array (n, 0.0)
                    val () = C.listAppi (fn (idx, col) =>
                      RealArray.update (sFull, col, RealVector.sub (sSub, idx))) pCols
                    val minS = List.foldl (fn (col, mn) => Real.min (mn, RealArray.sub (sFull, col))) C.inf pCols
                  in
                    if minS > 0.0 then
                      (List.app (fn col => RealArray.update (xA, col, RealArray.sub (sFull, col))) pCols)
                    else
                      let
                        val alpha = List.foldl (fn (col, aMin) =>
                          let val sc = RealArray.sub (sFull, col)
                              val xc = RealArray.sub (xA, col)
                          in
                            if sc <= 0.0 then
                              Real.min (aMin, xc / (xc - sc))
                            else aMin
                          end) 1.0 pCols
                        val () = List.app (fn col =>
                          let
                            val xn = RealArray.sub (xA, col) + alpha * (RealArray.sub (sFull, col) - RealArray.sub (xA, col))
                          in
                            if xn <= 1.0e~14 then
                              (RealArray.update (xA, col, 0.0); Array.update (passive, col, false))
                            else RealArray.update (xA, col, xn)
                          end) pCols
                      in
                        inner (innerIt + 1)
                      end
                  end
              val () = inner 0
            in
              outer (iter + 1)
            end
        end

      val (st, iters) = if n = 0 then (Optimal, 0) else outer 0
      val (r, w) = computeGrad ()
      val dual = RealVector.map (fn v => ~v) w
    in
      {status = st, x = RealArray.vector xA, dual = dual, residualNorm = C.norm2 r, iterations = iters}
    end

  fun bvls ({a, b, lower, upper, tol, maxIter, limits} : {
        a : Tensor.f64,
        b : RealVector.vector,
        lower : RealVector.vector,
        upper : RealVector.vector,
        tol : real option,
        maxIter : int option,
        limits : OptLimits.t option
      }) : lsq_solution =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val (m, n) =
        case Tensor.shape a of
          [r, c] => (r, c)
        | _ => E.fail (E.ShapeMismatch, "bvls requires a 2-D tensor A")
      val () =
        if RealVector.length b <> m then E.fail (E.ShapeMismatch, "bvls b length must equal rows(A)")
        else if n > #maxVars lim orelse m > #maxCons lim then E.fail (E.LimitExceeded, "bvls dimensions exceed limits")
        else ()
      val () = C.checkFiniteTensor ("A", a)
      val () = C.checkFiniteVec ("b", b)
      val () = C.checkBoundVecs ("bvls", lower, upper, n)
      val tolV = Option.getOpt (tol, 1.0e~10)
      val maxIt = Int.min (Option.getOpt (maxIter, Int.max (5 * n, 200)), #maxIter lim)
      val () = if tolV <= 0.0 orelse maxIt <= 0 then E.fail (E.InvalidConfig, "invalid bvls tol/maxIter") else ()
      val aFlat = Tensor.toRealVector a

      (* Check bound feasibility *)
      fun chkFeas j =
        if j >= n then true
        else if RealVector.sub (lower, j) > RealVector.sub (upper, j) + tolV then false
        else chkFeas (j + 1)
    in
      if not (chkFeas 0) then
        {status = Infeasible, x = C.zerosVec n, dual = C.zerosVec n, residualNorm = C.norm2 b, iterations = 0}
      else if n = 0 then
        {status = Optimal, x = C.zerosVec 0, dual = C.zerosVec 0, residualNorm = C.norm2 b, iterations = 0}
      else
        let
          (* Stark-Parker active set: state = ~1 (at lower), 0 (free), +1 (at upper) *)
          val state = Array.array (n, 0)
          val xA = RealArray.array (n, 0.0)
          val () =
            let
              fun init j =
                if j >= n then ()
                else
                  let
                    val lo = RealVector.sub (lower, j)
                    val hi = RealVector.sub (upper, j)
                  in
                    if Real.isFinite lo andalso Real.isFinite hi then
                      (RealArray.update (xA, j, 0.5 * (lo + hi)); Array.update (state, j, 0))
                    else if Real.isFinite lo then
                      (RealArray.update (xA, j, lo); Array.update (state, j, ~1))
                    else if Real.isFinite hi then
                      (RealArray.update (xA, j, hi); Array.update (state, j, 1))
                    else
                      (RealArray.update (xA, j, 0.0); Array.update (state, j, 0));
                    init (j + 1)
                  end
            in init 0 end

          fun freeList () =
            let
              fun go (j, acc) =
                if j >= n then List.rev acc
                else if Array.sub (state, j) = 0 then go (j + 1, j :: acc)
                else go (j + 1, acc)
            in go (0, []) end

          fun computeGrad () =
            let
              val ax = C.denseMatVec (m, n, aFlat, RealArray.vector xA)
              val r = RealVector.tabulate (m, fn i => RealVector.sub (ax, i) - RealVector.sub (b, i))
            in (r, C.denseMatVecT (m, n, aFlat, r)) end

          fun solveFreeSub () =
            let
              val fCols = freeList ()
              (* Adjusted RHS: b - sum_{bound j} A[:,j] x_j *)
              val bAdj = C.vecToArr b
              fun subBound j =
                if j >= n then ()
                else
                  (if Array.sub (state, j) <> 0 then
                     let val xj = RealArray.sub (xA, j)
                         fun rowLoop i =
                           if i >= m then ()
                           else (RealArray.update (bAdj, i, RealArray.sub (bAdj, i) - RealVector.sub (aFlat, i * n + j) * xj);
                                 rowLoop (i + 1))
                     in if Real.!= (xj, 0.0) then rowLoop 0 else () end
                   else ();
                   subBound (j + 1))
              val () = subBound 0
              val zSub = solveLstsqSub (m, aFlat, RealArray.vector bAdj, n, fCols)
            in
              (fCols, zSub)
            end

          fun innerLoop (innerIt : int) : unit =
            if innerIt >= maxIt then ()
            else
              let
                val (fCols, zSub) = solveFreeSub ()
              in
                case fCols of
                  [] => ()
                | _ =>
                    let
                      (* Check if zSub is feasible in [lower, upper] *)
                      fun scan ([], _, aMin, hitJ, hitS) = (aMin, hitJ, hitS)
                        | scan (col :: rest, idx, aMin, hitJ, hitS) =
                            let
                              val zc = RealVector.sub (zSub, idx)
                              val xc = RealArray.sub (xA, col)
                              val lo = RealVector.sub (lower, col)
                              val hi = RealVector.sub (upper, col)
                            in
                              if Real.isFinite lo andalso zc < lo - 1.0e~14 then
                                let val step = Real.max (0.0, (lo - xc) / (zc - xc))
                                in if step < aMin then scan (rest, idx + 1, step, col, ~1) else scan (rest, idx + 1, aMin, hitJ, hitS) end
                              else if Real.isFinite hi andalso zc > hi + 1.0e~14 then
                                let val step = Real.max (0.0, (hi - xc) / (zc - xc))
                                in if step < aMin then scan (rest, idx + 1, step, col, 1) else scan (rest, idx + 1, aMin, hitJ, hitS) end
                              else scan (rest, idx + 1, aMin, hitJ, hitS)
                            end
                      val (alpha, hitJ, hitS) = scan (fCols, 0, 2.0, ~1, 0)
                    in
                      if hitJ < 0 then
                        C.listAppi (fn (idx, col) => RealArray.update (xA, col, RealVector.sub (zSub, idx))) fCols
                      else
                        (C.listAppi (fn (idx, col) =>
                           let val xc = RealArray.sub (xA, col)
                               val zc = RealVector.sub (zSub, idx)
                           in RealArray.update (xA, col, xc + alpha * (zc - xc)) end) fCols;
                         Array.update (state, hitJ, hitS);
                         RealArray.update (xA, hitJ,
                           if hitS < 0 then RealVector.sub (lower, hitJ) else RealVector.sub (upper, hitJ));
                         innerLoop (innerIt + 1))
                    end
              end

          val () = innerLoop 0

          fun outerLoop (iter : int) : status * int =
            let
              val (_, g) = computeGrad ()
              (* Find bound variable violating KKT sign *)
              fun findBest (j, bestJ, bestViol) =
                if j >= n then (bestJ, bestViol)
                else
                  let
                    val stJ = Array.sub (state, j)
                    val gj = RealVector.sub (g, j)
                    val lo = RealVector.sub (lower, j)
                    val hi = RealVector.sub (upper, j)
                    val isFixed = Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12
                    val viol =
                      if isFixed then 0.0
                      else if stJ = ~1 andalso gj < ~tolV then ~gj
                      else if stJ = 1 andalso gj > tolV then gj
                      else 0.0
                  in
                    if viol > bestViol then findBest (j + 1, j, viol)
                    else findBest (j + 1, bestJ, bestViol)
                  end
              val (t, _) = findBest (0, ~1, tolV)
            in
              if t < 0 then (Optimal, iter)
              else if iter >= maxIt then (MaxIter, iter)
              else
                (Array.update (state, t, 0);
                 innerLoop 0;
                 outerLoop (iter + 1))
            end

          val (st, iters) = outerLoop 0
          val (r, g) = computeGrad ()
        in
          {status = st, x = RealArray.vector xA, dual = g, residualNorm = C.norm2 r, iterations = iters}
        end
    end

  fun lsei ({c, d, e, f, g, h, tol, maxIter, limits} : {
        c : Tensor.f64,
        d : RealVector.vector,
        e : Tensor.f64,
        f : RealVector.vector,
        g : Tensor.f64,
        h : RealVector.vector,
        tol : real option,
        maxIter : int option,
        limits : OptLimits.t option
      }) : lsq_solution =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val (mc, n) =
        case Tensor.shape c of
          [r, cols] => (r, cols)
        | _ => E.fail (E.ShapeMismatch, "lsei C must be a 2-D tensor")
      val (me, ne) =
        case Tensor.shape e of
          [r, cols] => (r, cols)
        | _ => E.fail (E.ShapeMismatch, "lsei E must be a 2-D tensor")
      val (mg, ng) =
        case Tensor.shape g of
          [r, cols] => (r, cols)
        | _ => E.fail (E.ShapeMismatch, "lsei G must be a 2-D tensor")
      val () =
        if (me > 0 andalso ne <> n) orelse (mg > 0 andalso ng <> n) then
          E.fail (E.ShapeMismatch, "lsei E and G column counts must equal cols(C)")
        else if RealVector.length d <> mc orelse RealVector.length f <> me orelse RealVector.length h <> mg then
          E.fail (E.ShapeMismatch, "lsei RHS vector lengths must match matrix row counts")
        else ()
      val () = C.checkFiniteTensor ("C", c)
      val () = C.checkFiniteVec ("d", d)
      val () = C.checkFiniteTensor ("E", e)
      val () = C.checkFiniteVec ("f", f)
      val () = C.checkFiniteTensor ("G", g)
      val () = C.checkFiniteVec ("h", h)
      val tolV = Option.getOpt (tol, 1.0e~9)
      val maxIt = Int.min (Option.getOpt (maxIter, 1000), #maxIter lim)

      (* Form exact QP: min 0.5 x^T (C^T C) x - (C^T d)^T x  s.t.  E x = f, G x >= h *)
      val cFlat = Tensor.toRealVector c
      val hTrips =
        let
          fun loopI (i, acc) =
            if i >= n then acc
            else
              let
                fun loopJ (j, a2) =
                  if j >= n then a2
                  else
                    let
                      fun dotK (k, s) =
                        if k >= mc then s
                        else dotK (k + 1, s + RealVector.sub (cFlat, k * n + i) * RealVector.sub (cFlat, k * n + j))
                      val v = dotK (0, 0.0)
                    in
                      if Real.abs v > 0.0 then loopJ (j + 1, (i, j, v) :: a2) else loopJ (j + 1, a2)
                    end
              in loopI (i + 1, loopJ (0, acc)) end
        in loopI (0, []) end
      val hMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = hTrips}
      val ctd = C.denseMatVecT (mc, n, cFlat, d)
      val cObj = RealVector.map (fn v => ~v) ctd

      val eFlat = Tensor.toRealVector e
      val gFlat = Tensor.toRealVector g
      val mTot = me + mg
      val aTrips =
        let
          fun addE (r, col, acc) =
            if r >= me then acc
            else if col >= n then addE (r + 1, 0, acc)
            else
              let val v = RealVector.sub (eFlat, r * n + col)
              in if Real.abs v > 0.0 then addE (r, col + 1, (r, col, v) :: acc) else addE (r, col + 1, acc) end
          fun addG (r, col, acc) =
            if r >= mg then acc
            else if col >= n then addG (r + 1, 0, acc)
            else
              let val v = RealVector.sub (gFlat, r * n + col)
              in if Real.abs v > 0.0 then addG (r, col + 1, (me + r, col, v) :: acc) else addG (r, col + 1, acc) end
        in addG (0, 0, addE (0, 0, [])) end
      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = mTot, cols = n, entries = aTrips}
      val rLo = RealVector.tabulate (mTot, fn i =>
        if i < me then RealVector.sub (f, i) else RealVector.sub (h, i - me))
      val rHi = RealVector.tabulate (mTot, fn i =>
        if i < me then RealVector.sub (f, i) else C.inf)
      val qpOpts : options = {
        method = ActiveSet,
        tolFeas = tolV,
        tolOpt = tolV,
        tolGap = tolV,
        maxIter = maxIt,
        rho = 0.1,
        alpha = 1.6,
        limits = lim
      }
      val sol = solve qpOpts {
        sense = Minimize,
        h = hMat,
        c = cObj,
        objOffset = 0.5 * C.dot (d, d),
        a = aMat,
        rowLower = rLo,
        rowUpper = rHi,
        colLower = RealVector.tabulate (n, fn _ => C.negInf),
        colUpper = RealVector.tabulate (n, fn _ => C.inf)
      }
      val cx = C.denseMatVec (mc, n, cFlat, #x sol)
      val res = RealVector.tabulate (mc, fn i => RealVector.sub (cx, i) - RealVector.sub (d, i))
      val grad = C.denseMatVecT (mc, n, cFlat, res)
    in
      {status = #status sol, x = #x sol, dual = grad,
       residualNorm = C.norm2 res, iterations = #iterations sol}
    end
end
