(* Two-point nonlinear boundary-value problem (BVP) solvers: Kierzenka-Shampine
   4th- and 6th-order Lobatto IIIA collocation with adaptive mesh refinement
   and sparse ABD LU (`SparseLu`), Pereyra-Lentini finite differences with
   iterated deferred correction, and single/multiple shooting over `Ivp`.

   Implements: BVP *)
structure Bvp :> BVP =
struct
  structure I = DiffEqInternal

  datatype collocation_order =
      Order4
    | Order6

  datatype status =
      Converged
    | MaxMeshNodesReached
    | MaxIterReached
    | SingularSystem

  type jacobians = {
    dfdy : (real * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dfdp : (real * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dbcdya : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dbcdyb : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dbcdp : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option
  }

  val noJacobians : jacobians = {
    dfdy = NONE, dfdp = NONE, dbcdya = NONE, dbcdyb = NONE, dbcdp = NONE
  }

  type collocate_options = {
    order : collocation_order,
    tol : real,
    bcTol : real,
    maxMeshNodes : int,
    maxMeshIter : int,
    maxNewtonIter : int,
    limits : DiffEqLimits.t option
  }

  type fd_options = {
    tol : real,
    maxMeshNodes : int,
    maxCorrections : int,
    maxNewtonIter : int,
    limits : DiffEqLimits.t option
  }

  type shooting_options = {
    tol : real,
    ivpMethod : Ivp.method,
    ivpRtol : real,
    ivpAtol : real,
    maxNewtonIter : int,
    limits : DiffEqLimits.t option
  }

  type solution = {
    status : status,
    method : string,
    xs : RealVector.vector,
    ys : RealVector.vector vector,
    params : RealVector.vector,
    eval : real -> RealVector.vector,
    evalDeriv : real -> RealVector.vector,
    maxResidual : real,
    rmsResidual : real,
    meshIterations : int,
    newtonIterations : int
  }

  val defaultCollocateOptions : collocate_options = {
    order = Order4,
    tol = 1.0e~6,
    bcTol = 1.0e~8,
    maxMeshNodes = 1000,
    maxMeshIter = 20,
    maxNewtonIter = 25,
    limits = NONE
  }

  val defaultFdOptions : fd_options = {
    tol = 1.0e~6,
    maxMeshNodes = 1000,
    maxCorrections = 3,
    maxNewtonIter = 25,
    limits = NONE
  }

  val defaultShootingOptions : shooting_options = {
    tol = 1.0e~8,
    ivpMethod = Ivp.DOP853,
    ivpRtol = 1.0e~10,
    ivpAtol = 1.0e~12,
    maxNewtonIter = 30,
    limits = NONE
  }

  fun statusName s =
    case s of
      Converged => "Converged"
    | MaxMeshNodesReached => "MaxMeshNodesReached"
    | MaxIterReached => "MaxIterReached"
    | SingularSystem => "SingularSystem"

  (* ---- Shared validation & Jacobian helpers ---- *)

  fun validateMeshAndInit (ctx : string, lim : DiffEqLimits.t, maxNodes : int,
                           xs : RealVector.vector, yInit : RealVector.vector vector,
                           pInit : RealVector.vector) : int * int * int =
    let
      val m = RealVector.length xs
      val () =
        if m < 2 then
          DiffEqError.fail (DiffEqError.InvalidInput, ctx ^ ": mesh must contain at least 2 nodes")
        else if m > maxNodes orelse m > #maxMeshNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, ctx ^ ": initial mesh exceeds maxMeshNodes")
        else ()
      val () = I.checkFiniteVec (ctx ^ " xs", xs)
      val () = I.checkFiniteVec (ctx ^ " pInit", pInit)
      val () =
        let
          fun chk i =
            if i >= m - 1 then ()
            else if RealVector.sub (xs, i + 1) <= RealVector.sub (xs, i) then
              DiffEqError.fail (DiffEqError.InvalidInput, ctx ^ ": mesh nodes xs must be strictly increasing")
            else chk (i + 1)
        in
          chk 0
        end
      val () = I.checkDim (ctx ^ " yInit length", m, Vector.length yInit)
      val n = RealVector.length (Vector.sub (yInit, 0))
      val () = I.checkStateDim (lim, ctx, n)
      val () =
        let
          fun chk i =
            if i >= m then ()
            else
              let val yi = Vector.sub (yInit, i)
              in I.checkDim (ctx ^ " yInit[i]", n, RealVector.length yi);
                 I.checkFiniteVec (ctx ^ " yInit[i]", yi);
                 chk (i + 1) end
        in
          chk 0
        end
      val k = RealVector.length pInit
    in
      (m, n, k)
    end

  fun evalDfDy (jacs : jacobians, rhs, n : int, x : real, y : RealVector.vector,
                p : RealVector.vector, f0 : RealVector.vector) : RealVector.vector =
    case #dfdy jacs of
      SOME jf => I.tensorToFlatMat ("Bvp dfdy", jf (x, y, p), n, n)
    | NONE => #1 (I.fdDenseJacobian (fn yy => rhs (x, yy, p), y, f0))

  fun evalDfDp (jacs : jacobians, rhs, n : int, k : int, x : real, y : RealVector.vector,
                p : RealVector.vector, f0 : RealVector.vector) : RealVector.vector =
    if k = 0 then RealVector.fromList []
    else
      case #dfdp jacs of
        SOME jf => I.tensorToFlatMat ("Bvp dfdp", jf (x, y, p), n, k)
      | NONE => #1 (I.fdDenseJacobian (fn pp => rhs (x, y, pp), p, f0))

  fun evalBcJacs (jacs : jacobians, bc, n : int, k : int,
                  ya : RealVector.vector, yb : RealVector.vector,
                  p : RealVector.vector, bc0 : RealVector.vector)
      : RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val nbc = n + k
      val dya =
        case #dbcdya jacs of
          SOME jf => I.tensorToFlatMat ("Bvp dbcdya", jf (ya, yb, p), nbc, n)
        | NONE => #1 (I.fdDenseJacobian (fn y => bc (y, yb, p), ya, bc0))
      val dyb =
        case #dbcdyb jacs of
          SOME jf => I.tensorToFlatMat ("Bvp dbcdyb", jf (ya, yb, p), nbc, n)
        | NONE => #1 (I.fdDenseJacobian (fn y => bc (ya, y, p), yb, bc0))
      val dp =
        if k = 0 then RealVector.fromList []
        else
          case #dbcdp jacs of
            SOME jf => I.tensorToFlatMat ("Bvp dbcdp", jf (ya, yb, p), nbc, k)
          | NONE => #1 (I.fdDenseJacobian (fn pp => bc (ya, yb, pp), p, bc0))
    in
      (dya, dyb, dp)
    end

  fun matMulNN (n : int, a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (n * n, fn idx =>
      let
        val r = idx div n
        val c = idx mod n
        fun lp (j, acc) =
          if j >= n then acc
          else lp (j + 1, acc + RealVector.sub (a, r * n + j) * RealVector.sub (b, j * n + c))
      in
        lp (0, 0.0)
      end)

  fun matMulNK (n : int, k : int, a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    if k = 0 then RealVector.fromList []
    else
      RealVector.tabulate (n * k, fn idx =>
        let
          val r = idx div k
          val c = idx mod k
          fun lp (j, acc) =
            if j >= n then acc
            else lp (j + 1, acc + RealVector.sub (a, r * n + j) * RealVector.sub (b, j * k + c))
        in
          lp (0, 0.0)
        end)

  fun pushBlock (bld : real SparseBuild.CooBuilder.t, rowOff : int, colOff : int,
                 rows : int, cols : int, mat : RealVector.vector) : unit =
    let
      fun rLoop r =
        if r >= rows then ()
        else
          let
            fun cLoop c =
              if c >= cols then ()
              else
                let val v = RealVector.sub (mat, r * cols + c)
                in
                  if Real.!= (v, 0.0) then SparseBuild.CooBuilder.push (bld, rowOff + r, colOff + c, v) else ();
                  cLoop (c + 1)
                end
          in
            cLoop 0; rLoop (r + 1)
          end
    in
      rLoop 0
    end

  fun buildHermiteEvaluators (xs : RealVector.vector, ys : RealVector.vector vector,
                              fs : RealVector.vector vector)
      : (real -> RealVector.vector) * (real -> RealVector.vector) =
    let
      val m = RealVector.length xs
      fun evalY x =
        let
          val () = I.checkFiniteReal ("Bvp.eval", x)
          val i = Int.max (0, Int.min (m - 2, I.findSegment (xs, x)))
          val x0 = RealVector.sub (xs, i)
          val h = RealVector.sub (xs, i + 1) - x0
        in
          I.evalCubicHermite (x0, h, Vector.sub (ys, i), Vector.sub (fs, i),
                              Vector.sub (ys, i + 1), Vector.sub (fs, i + 1), x)
        end
      fun evalYp x =
        let
          val () = I.checkFiniteReal ("Bvp.evalDeriv", x)
          val i = Int.max (0, Int.min (m - 2, I.findSegment (xs, x)))
          val x0 = RealVector.sub (xs, i)
          val h = RealVector.sub (xs, i + 1) - x0
        in
          I.evalCubicHermiteDeriv (x0, h, Vector.sub (ys, i), Vector.sub (fs, i),
                                   Vector.sub (ys, i + 1), Vector.sub (fs, i + 1), x)
        end
    in
      (evalY, evalYp)
    end

  (* ========================================================================
     1. Lobatto IIIA Collocation (`collocate`: Order4 bvp4c & Order6 bvp6c)
     ======================================================================== *)

  (* Order 4 (3-point Lobatto IIIA Simpson collocation) *)
  fun solveCollocate4 (opts : collocate_options, lim : DiffEqLimits.t,
                       rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
                       bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
                       xs0 : RealVector.vector, yInit0 : RealVector.vector vector,
                       pInit0 : RealVector.vector, jacs : jacobians) : solution =
    let
      val n = RealVector.length (Vector.sub (yInit0, 0))
      val k = RealVector.length pInit0
      val maxNodes = Int.min (#maxMeshNodes opts, #maxMeshNodes lim)
      val maxNewton = Int.min (#maxNewtonIter opts, #maxNewtonIter lim)
      val maxMeshIt = #maxMeshIter opts
      val tol = #tol opts
      val bcTol = #bcTol opts
      (* 5-point Lobatto interior quadrature points on [0, 1] *)
      val sLob1 = 0.5 - 0.5 * Math.sqrt (3.0 / 7.0)
      val sLob2 = 0.5 + 0.5 * Math.sqrt (3.0 / 7.0)
      val wLob = 49.0 / 180.0

      fun pack (ys : RealVector.vector vector, p : RealVector.vector) : RealVector.vector =
        let val m = Vector.length ys
        in
          RealVector.tabulate (m * n + k, fn idx =>
            if idx < m * n then RealVector.sub (Vector.sub (ys, idx div n), idx mod n)
            else RealVector.sub (p, idx - m * n))
        end

      fun unpack (m : int, u : RealVector.vector) : RealVector.vector vector * RealVector.vector =
        (Vector.tabulate (m, fn i => RealVector.tabulate (n, fn j => RealVector.sub (u, i * n + j))),
         RealVector.tabulate (k, fn j => RealVector.sub (u, m * n + j)))

      fun evalResidual (xs : RealVector.vector, ys : RealVector.vector vector, p : RealVector.vector)
          : RealVector.vector * RealVector.vector vector * RealVector.vector vector * RealVector.vector vector * RealVector.vector =
        let
          val m = RealVector.length xs
          val fs = Vector.tabulate (m, fn i => rhs (RealVector.sub (xs, i), Vector.sub (ys, i), p))
          val yMids = Vector.tabulate (m - 1, fn i =>
            let
              val h = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
              val yi = Vector.sub (ys, i)
              val yi1 = Vector.sub (ys, i + 1)
              val fi = Vector.sub (fs, i)
              val fi1 = Vector.sub (fs, i + 1)
            in
              RealVector.tabulate (n, fn r =>
                0.5 * (RealVector.sub (yi, r) + RealVector.sub (yi1, r))
                - 0.125 * h * (RealVector.sub (fi1, r) - RealVector.sub (fi, r)))
            end)
          val fMids = Vector.tabulate (m - 1, fn i =>
            let val xm = 0.5 * (RealVector.sub (xs, i) + RealVector.sub (xs, i + 1))
            in rhs (xm, Vector.sub (yMids, i), p) end)
          val bcVal = bc (Vector.sub (ys, 0), Vector.sub (ys, m - 1), p)
          val res = RealArray.array (m * n + k, 0.0)
          val () =
            let
              fun fillI i =
                if i >= m - 1 then ()
                else
                  let
                    val h = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
                    val yi = Vector.sub (ys, i)
                    val yi1 = Vector.sub (ys, i + 1)
                    val fi = Vector.sub (fs, i)
                    val fm = Vector.sub (fMids, i)
                    val fi1 = Vector.sub (fs, i + 1)
                    fun fillR r =
                      if r >= n then ()
                      else
                        (RealArray.update (res, i * n + r,
                           RealVector.sub (yi1, r) - RealVector.sub (yi, r)
                           - (h / 6.0) * (RealVector.sub (fi, r) + 4.0 * RealVector.sub (fm, r) + RealVector.sub (fi1, r)));
                         fillR (r + 1))
                  in
                    fillR 0; fillI (i + 1)
                  end
              fun fillBc r =
                if r >= n + k then ()
                else (RealArray.update (res, (m - 1) * n + r, RealVector.sub (bcVal, r)); fillBc (r + 1))
            in
              fillI 0; fillBc 0
            end
        in
          (RealArray.vector res, fs, yMids, fMids, bcVal)
        end

      fun buildSparseJac (xs : RealVector.vector, ys : RealVector.vector vector, p : RealVector.vector,
                          fs : RealVector.vector vector, yMids : RealVector.vector vector,
                          fMids : RealVector.vector vector, bcVal : RealVector.vector) : SparseMat.f64 =
        let
          val m = RealVector.length xs
          val total = m * n + k
          val () = I.checkBytes (lim, "Bvp.collocate4 ABD matrix",
                     IntInf.fromInt (total * (2 * n + k + 2) * 16))
          val bld = SparseBuild.CooBuilder.create TensorDtype.f64 (total, total)
          val jNodes = Vector.tabulate (m, fn i =>
            evalDfDy (jacs, rhs, n, RealVector.sub (xs, i), Vector.sub (ys, i), p, Vector.sub (fs, i)))
          val pNodes = Vector.tabulate (m, fn i =>
            evalDfDp (jacs, rhs, n, k, RealVector.sub (xs, i), Vector.sub (ys, i), p, Vector.sub (fs, i)))
          val () =
            let
              fun fillI i =
                if i >= m - 1 then ()
                else
                  let
                    val h = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
                    val xm = 0.5 * (RealVector.sub (xs, i) + RealVector.sub (xs, i + 1))
                    val ji = Vector.sub (jNodes, i)
                    val ji1 = Vector.sub (jNodes, i + 1)
                    val jm = evalDfDy (jacs, rhs, n, xm, Vector.sub (yMids, i), p, Vector.sub (fMids, i))
                    val jmJi = matMulNN (n, jm, ji)
                    val jmJi1 = matMulNN (n, jm, ji1)
                    val h6 = h / 6.0
                    val h2_12 = (h * h) / 12.0
                    val dPhiDyi = RealVector.tabulate (n * n, fn idx =>
                      let val id = if idx div n = idx mod n then ~1.0 else 0.0
                      in id - h6 * (RealVector.sub (ji, idx) + 2.0 * RealVector.sub (jm, idx))
                         - h2_12 * RealVector.sub (jmJi, idx) end)
                    val dPhiDyi1 = RealVector.tabulate (n * n, fn idx =>
                      let val id = if idx div n = idx mod n then 1.0 else 0.0
                      in id - h6 * (RealVector.sub (ji1, idx) + 2.0 * RealVector.sub (jm, idx))
                         + h2_12 * RealVector.sub (jmJi1, idx) end)
                    val () = pushBlock (bld, i * n, i * n, n, n, dPhiDyi)
                    val () = pushBlock (bld, i * n, (i + 1) * n, n, n, dPhiDyi1)
                    val () =
                      if k > 0 then
                        let
                          val pi = Vector.sub (pNodes, i)
                          val pi1 = Vector.sub (pNodes, i + 1)
                          val pm = evalDfDp (jacs, rhs, n, k, xm, Vector.sub (yMids, i), p, Vector.sub (fMids, i))
                          val pDiff = I.vecSub (pi, pi1)
                          val jmPDiff = matMulNK (n, k, jm, pDiff)
                          val dPhiDp = RealVector.tabulate (n * k, fn idx =>
                            ~h6 * (RealVector.sub (pi, idx) + 4.0 * RealVector.sub (pm, idx) + RealVector.sub (pi1, idx))
                            - h2_12 * RealVector.sub (jmPDiff, idx))
                        in
                          pushBlock (bld, i * n, m * n, n, k, dPhiDp)
                        end
                      else ()
                  in
                    fillI (i + 1)
                  end
            in
              fillI 0
            end
          val (dya, dyb, dp) = evalBcJacs (jacs, bc, n, k, Vector.sub (ys, 0), Vector.sub (ys, m - 1), p, bcVal)
          val () = pushBlock (bld, (m - 1) * n, 0, n + k, n, dya)
          val () = pushBlock (bld, (m - 1) * n, (m - 1) * n, n + k, n, dyb)
          val () = if k > 0 then pushBlock (bld, (m - 1) * n, m * n, n + k, k, dp) else ()
        in
          SparseBuild.CooBuilder.toCsr SparseBuild.Sum bld
        end

      fun solveOnMesh (xs : RealVector.vector, ysInit : RealVector.vector vector, pInit : RealVector.vector)
          : bool * bool * RealVector.vector vector * RealVector.vector * RealVector.vector vector * int =
        let
          val m = RealVector.length xs
          val u0 = pack (ysInit, pInit)
          val nTol = Real.min (1.0e~10, 0.01 * Real.min (tol, bcTol))

          fun newton (it, u) =
            let
              val (ys, p) = unpack (m, u)
              val (res, fs, yMids, fMids, bcVal) = evalResidual (xs, ys, p)
              val resInf = I.vecNormInf res
              val res2 = I.vecNorm2 res
            in
              if resInf <= nTol then (true, false, ys, p, fs, it)
              else if it >= maxNewton then (resInf <= Real.max (tol, bcTol) * 10.0, false, ys, p, fs, it)
              else
                let
                  val jSm = buildSparseJac (xs, ys, p, fs, yMids, fMids, bcVal)
                  val fac = I.sparseLuFactorF64 jSm
                  val du = I.sparseLuSolveF64 (fac, I.vecScale (~1.0, res))
                  (* Damped Newton Armijo backtracking on ||res||_2 *)
                  fun ls (lam, tries) =
                    let
                      val uTry = I.vecAxpy (lam, du, u)
                      val (ysT, pT) = unpack (m, uTry)
                      val (resT, fsT, _, _, _) = evalResidual (xs, ysT, pT)
                      val r2T = I.vecNorm2 resT
                    in
                      if (Real.isFinite r2T andalso r2T < (1.0 - 1.0e~4 * lam) * res2)
                         orelse tries >= 12 then
                        (uTry, ysT, pT, fsT, resT)
                      else
                        ls (0.5 * lam, tries + 1)
                    end
                  val (uNext, ysN, pN, fsN, resN) = ls (1.0, 0)
                  val duInf = I.vecNormInf du
                in
                  if I.vecNormInf resN <= nTol orelse duInf <= 1.0e~13 * (1.0 + I.vecNormInf uNext) then
                    (I.vecNormInf resN <= Real.max (tol, bcTol) * 10.0, false, ysN, pN, fsN, it + 1)
                  else
                    newton (it + 1, uNext)
                end
                handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                  (false, true, ys, p, fs, it)
            end
        in
          newton (0, u0)
        end

      (* Continuous Kierzenka-Shampine 5-point Lobatto weighted residual per subinterval *)
      fun estimateResiduals (xs : RealVector.vector, ys : RealVector.vector vector,
                             fs : RealVector.vector vector, p : RealVector.vector)
          : RealVector.vector * real * real =
        let
          val m = RealVector.length xs
          val resArr = RealArray.array (m - 1, 0.0)
          fun evalPt (i, s) =
            let
              val x0 = RealVector.sub (xs, i)
              val h = RealVector.sub (xs, i + 1) - x0
              val x = x0 + s * h
              val yS = I.evalCubicHermite (x0, h, Vector.sub (ys, i), Vector.sub (fs, i),
                                           Vector.sub (ys, i + 1), Vector.sub (fs, i + 1), x)
              val ypS = I.evalCubicHermiteDeriv (x0, h, Vector.sub (ys, i), Vector.sub (fs, i),
                                                 Vector.sub (ys, i + 1), Vector.sub (fs, i + 1), x)
              val fS = rhs (x, yS, p)
              fun sumSq (r, acc) =
                if r >= n then acc
                else
                  let
                    val diff = RealVector.sub (ypS, r) - RealVector.sub (fS, r)
                    val sc = 1.0 + Real.abs (RealVector.sub (fS, r))
                    val q = diff / sc
                  in
                    sumSq (r + 1, acc + q * q)
                  end
            in
              sumSq (0, 0.0) / Real.fromInt n
            end
          fun loop (i, maxR, sumSqR) =
            if i >= m - 1 then
              (RealArray.vector resArr, maxR, Math.sqrt (sumSqR / Real.fromInt (m - 1)))
            else
              let
                val h = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
                val rSq = h * wLob * (evalPt (i, sLob1) + evalPt (i, sLob2))
                val rVal = Math.sqrt (Real.max (0.0, rSq))
                val () = RealArray.update (resArr, i, rVal)
              in
                loop (i + 1, Real.max (maxR, rVal), sumSqR + rVal * rVal)
              end
        in
          loop (0, 0.0, 0.0)
        end

      fun refineMesh (xs : RealVector.vector, resPerInt : RealVector.vector,
                      evalY : real -> RealVector.vector)
          : (RealVector.vector * RealVector.vector vector) option =
        let
          val m = RealVector.length xs
          fun build (i, accX) =
            if i >= m - 1 then List.rev (RealVector.sub (xs, m - 1) :: accX)
            else
              let
                val x0 = RealVector.sub (xs, i)
                val x1 = RealVector.sub (xs, i + 1)
                val ri = RealVector.sub (resPerInt, i)
              in
                if ri > 100.0 * tol then
                  let val dx = (x1 - x0) / 3.0
                  in build (i + 1, (x0 + 2.0 * dx) :: (x0 + dx) :: x0 :: accX) end
                else if ri > tol then
                  build (i + 1, (0.5 * (x0 + x1)) :: x0 :: accX)
                else
                  build (i + 1, x0 :: accX)
              end
          val newList = build (0, [])
          val mNew = List.length newList
        in
          if mNew > maxNodes then NONE
          else
            let
              val xsNew = RealVector.fromList newList
              val ysNew = Vector.tabulate (mNew, fn i => evalY (RealVector.sub (xsNew, i)))
            in
              SOME (xsNew, ysNew)
            end
        end

      fun meshLoop (meshIt, xs, ysCur, pCur, totalNewton) =
        let
          val (ok, isSing, ysSol, pSol, fsSol, nIt) = solveOnMesh (xs, ysCur, pCur)
          val totalN = totalNewton + nIt
          val (evY, evYp) = buildHermiteEvaluators (xs, ysSol, fsSol)
          val (resPerInt, maxRes, rmsRes) = estimateResiduals (xs, ysSol, fsSol, pSol)
          val bcRes = I.vecNormInf (bc (Vector.sub (ysSol, 0), Vector.sub (ysSol, Vector.length ysSol - 1), pSol))
          val maxAll = Real.max (maxRes, bcRes)
        in
          if isSing then
            {status = SingularSystem, method = "LobattoIIIA4", xs = xs, ys = ysSol, params = pSol,
             eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
             meshIterations = meshIt, newtonIterations = totalN}
          else if ok andalso maxRes <= tol andalso bcRes <= bcTol then
            {status = Converged, method = "LobattoIIIA4", xs = xs, ys = ysSol, params = pSol,
             eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
             meshIterations = meshIt, newtonIterations = totalN}
          else if meshIt >= maxMeshIt then
            {status = MaxIterReached, method = "LobattoIIIA4", xs = xs, ys = ysSol, params = pSol,
             eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
             meshIterations = meshIt, newtonIterations = totalN}
          else
            case refineMesh (xs, resPerInt, evY) of
              NONE =>
                {status = MaxMeshNodesReached, method = "LobattoIIIA4", xs = xs, ys = ysSol, params = pSol,
                 eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                 meshIterations = meshIt, newtonIterations = totalN}
            | SOME (xsNext, ysNext) =>
                if RealVector.length xsNext = RealVector.length xs then
                  {status = if ok then Converged else MaxIterReached,
                   method = "LobattoIIIA4", xs = xs, ys = ysSol, params = pSol,
                   eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                   meshIterations = meshIt, newtonIterations = totalN}
                else
                  meshLoop (meshIt + 1, xsNext, ysNext, pSol, totalN)
        end
    in
      meshLoop (1, xs0, yInit0, pInit0, 0)
    end

  (* Order 6 (4-point Lobatto IIIA quintic collocation, `Order6`) *)
  fun solveCollocate6 (opts : collocate_options, lim : DiffEqLimits.t,
                       rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
                       bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
                       xs0 : RealVector.vector, yInit0 : RealVector.vector vector,
                       pInit0 : RealVector.vector, jacs : jacobians) : solution =
    let
      val n = RealVector.length (Vector.sub (yInit0, 0))
      val k = RealVector.length pInit0
      val maxNodes = Int.min (#maxMeshNodes opts, #maxMeshNodes lim)
      val maxNewton = Int.min (#maxNewtonIter opts, #maxNewtonIter lim)
      val maxMeshIt = #maxMeshIter opts
      val tol = #tol opts
      val bcTol = #bcTol opts

      val s5 = Math.sqrt 5.0
      val c2 = (5.0 - s5) / 10.0
      val c3 = (5.0 + s5) / 10.0
      val a21 = (11.0 + s5) / 120.0   val a22 = (25.0 - s5) / 120.0
      val a23 = (25.0 - 13.0 * s5) / 120.0  val a24 = (~1.0 + s5) / 120.0
      val a31 = (11.0 - s5) / 120.0   val a32 = (25.0 + 13.0 * s5) / 120.0
      val a33 = (25.0 + s5) / 120.0   val a34 = (~1.0 - s5) / 120.0
      val b1 = 1.0 / 12.0  val b2 = 5.0 / 12.0  val b3 = 5.0 / 12.0  val b4 = 1.0 / 12.0

      (* Layout of unknowns for m mesh nodes (m-1 intervals):
         For interval i in 0..m-2: [y_i (n), y_{i,2} (n), y_{i,3} (n)] at offset 3*i*n
         Then y_{m-1} (n) at offset 3*(m-1)*n
         Then p (k) at offset (3*m - 2)*n. Total = (3*m - 2)*n + k. *)
      fun idxNode i = 3 * i * n
      fun idxStage2 i = (3 * i + 1) * n
      fun idxStage3 i = (3 * i + 2) * n
      fun idxParams m = (3 * m - 2) * n

      fun buildInitialU (xs : RealVector.vector, ys : RealVector.vector vector, p : RealVector.vector)
          : RealVector.vector =
        let
          val m = RealVector.length xs
          val total = (3 * m - 2) * n + k
          val u = RealArray.array (total, 0.0)
          fun putVec (off, v) =
            let fun lp r = if r >= n then () else (RealArray.update (u, off + r, RealVector.sub (v, r)); lp (r + 1))
            in lp 0 end
          fun fillI i =
            if i >= m - 1 then ()
            else
              let
                val yi = Vector.sub (ys, i)
                val yi1 = Vector.sub (ys, i + 1)
                val y2 = RealVector.tabulate (n, fn r => (1.0 - c2) * RealVector.sub (yi, r) + c2 * RealVector.sub (yi1, r))
                val y3 = RealVector.tabulate (n, fn r => (1.0 - c3) * RealVector.sub (yi, r) + c3 * RealVector.sub (yi1, r))
              in
                putVec (idxNode i, yi);
                putVec (idxStage2 i, y2);
                putVec (idxStage3 i, y3);
                fillI (i + 1)
              end
          val () = fillI 0
          val () = putVec (idxNode (m - 1), Vector.sub (ys, m - 1))
          val pOff = idxParams m
          fun fillP r = if r >= k then () else (RealArray.update (u, pOff + r, RealVector.sub (p, r)); fillP (r + 1))
          val () = fillP 0
        in
          RealArray.vector u
        end

      fun getSlice (u : RealVector.vector, off : int, len : int) : RealVector.vector =
        RealVector.tabulate (len, fn r => RealVector.sub (u, off + r))

      fun evalResAndJac (xs : RealVector.vector, u : RealVector.vector, needJac : bool)
          : RealVector.vector * SparseMat.f64 option =
        let
          val m = RealVector.length xs
          val total = (3 * m - 2) * n + k
          val pOff = idxParams m
          val p = getSlice (u, pOff, k)
          val res = RealArray.array (total, 0.0)
          val bldOpt =
            if needJac then
              (I.checkBytes (lim, "Bvp.collocate6 ABD matrix", IntInf.fromInt (total * (4 * n + k + 2) * 16));
               SOME (SparseBuild.CooBuilder.create TensorDtype.f64 (total, total)))
            else NONE

          val yNodes = Vector.tabulate (m, fn i => getSlice (u, idxNode i, n))
          val fNodes = Vector.tabulate (m, fn i => rhs (RealVector.sub (xs, i), Vector.sub (yNodes, i), p))
          val jNodesOpt =
            if needJac then
              SOME (Vector.tabulate (m, fn i =>
                evalDfDy (jacs, rhs, n, RealVector.sub (xs, i), Vector.sub (yNodes, i), p, Vector.sub (fNodes, i))))
            else NONE
          val pNodesOpt =
            if needJac andalso k > 0 then
              SOME (Vector.tabulate (m, fn i =>
                evalDfDp (jacs, rhs, n, k, RealVector.sub (xs, i), Vector.sub (yNodes, i), p, Vector.sub (fNodes, i))))
            else NONE

          fun pushScaled (bld, rOff, cOff, rows, cols, s, mat) =
            pushBlock (bld, rOff, cOff, rows, cols, I.vecScale (s, mat))
          fun pushDiag (bld, rOff, cOff, v) =
            let fun lp r = if r >= n then () else (SparseBuild.CooBuilder.push (bld, rOff + r, cOff + r, v); lp (r + 1))
            in lp 0 end

          fun fillI i =
            if i >= m - 1 then ()
            else
              let
                val x0 = RealVector.sub (xs, i)
                val h = RealVector.sub (xs, i + 1) - x0
                val y1 = Vector.sub (yNodes, i)
                val y4 = Vector.sub (yNodes, i + 1)
                val y2 = getSlice (u, idxStage2 i, n)
                val y3 = getSlice (u, idxStage3 i, n)
                val f1 = Vector.sub (fNodes, i)
                val f4 = Vector.sub (fNodes, i + 1)
                val f2 = rhs (x0 + c2 * h, y2, p)
                val f3 = rhs (x0 + c3 * h, y3, p)
                val rOff1 = 3 * i * n
                val rOff2 = (3 * i + 1) * n
                val rOff3 = (3 * i + 2) * n
                fun fillR r =
                  if r >= n then ()
                  else
                    let
                      val v1 = RealVector.sub (y1, r)
                      val v2 = RealVector.sub (y2, r)
                      val v3 = RealVector.sub (y3, r)
                      val v4 = RealVector.sub (y4, r)
                      val g1 = RealVector.sub (f1, r)
                      val g2 = RealVector.sub (f2, r)
                      val g3 = RealVector.sub (f3, r)
                      val g4 = RealVector.sub (f4, r)
                    in
                      RealArray.update (res, rOff1 + r, v2 - v1 - h * (a21 * g1 + a22 * g2 + a23 * g3 + a24 * g4));
                      RealArray.update (res, rOff2 + r, v3 - v1 - h * (a31 * g1 + a32 * g2 + a33 * g3 + a34 * g4));
                      RealArray.update (res, rOff3 + r, v4 - v1 - h * (b1 * g1 + b2 * g2 + b3 * g3 + b4 * g4));
                      fillR (r + 1)
                    end
                val () = fillR 0
                val () =
                  case bldOpt of
                    NONE => ()
                  | SOME bld =>
                      let
                        val j1 = Vector.sub (valOf jNodesOpt, i)
                        val j4 = Vector.sub (valOf jNodesOpt, i + 1)
                        val j2 = evalDfDy (jacs, rhs, n, x0 + c2 * h, y2, p, f2)
                        val j3 = evalDfDy (jacs, rhs, n, x0 + c3 * h, y3, p, f3)
                        val c1Off = idxNode i
                        val c2Off = idxStage2 i
                        val c3Off = idxStage3 i
                        val c4Off = idxNode (i + 1)
                        (* Row 1: y2 - y1 - h*(a21*f1 + a22*f2 + a23*f3 + a24*f4) *)
                        val () = (pushDiag (bld, rOff1, c1Off, ~1.0); pushScaled (bld, rOff1, c1Off, n, n, ~h * a21, j1))
                        val () = (pushDiag (bld, rOff1, c2Off, 1.0);  pushScaled (bld, rOff1, c2Off, n, n, ~h * a22, j2))
                        val () = pushScaled (bld, rOff1, c3Off, n, n, ~h * a23, j3)
                        val () = pushScaled (bld, rOff1, c4Off, n, n, ~h * a24, j4)
                        (* Row 2: y3 - y1 - h*(a31*f1 + a32*f2 + a33*f3 + a34*f4) *)
                        val () = (pushDiag (bld, rOff2, c1Off, ~1.0); pushScaled (bld, rOff2, c1Off, n, n, ~h * a31, j1))
                        val () = pushScaled (bld, rOff2, c2Off, n, n, ~h * a32, j2)
                        val () = (pushDiag (bld, rOff2, c3Off, 1.0);  pushScaled (bld, rOff2, c3Off, n, n, ~h * a33, j3))
                        val () = pushScaled (bld, rOff2, c4Off, n, n, ~h * a34, j4)
                        (* Row 3: y4 - y1 - h*(b1*f1 + b2*f2 + b3*f3 + b4*f4) *)
                        val () = (pushDiag (bld, rOff3, c1Off, ~1.0); pushScaled (bld, rOff3, c1Off, n, n, ~h * b1, j1))
                        val () = pushScaled (bld, rOff3, c2Off, n, n, ~h * b2, j2)
                        val () = pushScaled (bld, rOff3, c3Off, n, n, ~h * b3, j3)
                        val () = (pushDiag (bld, rOff3, c4Off, 1.0);  pushScaled (bld, rOff3, c4Off, n, n, ~h * b4, j4))
                        val () =
                          if k > 0 then
                            let
                              val p1 = Vector.sub (valOf pNodesOpt, i)
                              val p4 = Vector.sub (valOf pNodesOpt, i + 1)
                              val p2 = evalDfDp (jacs, rhs, n, k, x0 + c2 * h, y2, p, f2)
                              val p3 = evalDfDp (jacs, rhs, n, k, x0 + c3 * h, y3, p, f3)
                              fun combP (w1, w2, w3, w4) = RealVector.tabulate (n * k, fn idx =>
                                ~h * (w1 * RealVector.sub (p1, idx) + w2 * RealVector.sub (p2, idx)
                                      + w3 * RealVector.sub (p3, idx) + w4 * RealVector.sub (p4, idx)))
                            in
                              pushBlock (bld, rOff1, pOff, n, k, combP (a21, a22, a23, a24));
                              pushBlock (bld, rOff2, pOff, n, k, combP (a31, a32, a33, a34));
                              pushBlock (bld, rOff3, pOff, n, k, combP (b1, b2, b3, b4))
                            end
                          else ()
                      in () end
              in
                fillI (i + 1)
              end
          val () = fillI 0
          val bcRowOff = 3 * (m - 1) * n
          val bcVal = bc (Vector.sub (yNodes, 0), Vector.sub (yNodes, m - 1), p)
          fun fillBc r =
            if r >= n + k then ()
            else (RealArray.update (res, bcRowOff + r, RealVector.sub (bcVal, r)); fillBc (r + 1))
          val () = fillBc 0
          val smOpt =
            case bldOpt of
              NONE => NONE
            | SOME bld =>
                let
                  val (dya, dyb, dp) = evalBcJacs (jacs, bc, n, k, Vector.sub (yNodes, 0), Vector.sub (yNodes, m - 1), p, bcVal)
                  val () = pushBlock (bld, bcRowOff, idxNode 0, n + k, n, dya)
                  val () = pushBlock (bld, bcRowOff, idxNode (m - 1), n + k, n, dyb)
                  val () = if k > 0 then pushBlock (bld, bcRowOff, pOff, n + k, k, dp) else ()
                in
                  SOME (SparseBuild.CooBuilder.toCsr SparseBuild.Sum bld)
                end
        in
          (RealArray.vector res, smOpt)
        end

      fun solveOnMesh (xs : RealVector.vector, ysInit : RealVector.vector vector, pInit : RealVector.vector)
          : bool * bool * RealVector.vector vector * RealVector.vector * RealVector.vector vector * int =
        let
          val m = RealVector.length xs
          val u0 = buildInitialU (xs, ysInit, pInit)
          val nTol = Real.min (1.0e~11, 0.01 * Real.min (tol, bcTol))
          fun extract u =
            let
              val ys = Vector.tabulate (m, fn i => getSlice (u, idxNode i, n))
              val p = getSlice (u, idxParams m, k)
              val fs = Vector.tabulate (m, fn i => rhs (RealVector.sub (xs, i), Vector.sub (ys, i), p))
            in (ys, p, fs) end

          fun newton (it, u) =
            let
              val (res, jOpt) = evalResAndJac (xs, u, true)
              val rInf = I.vecNormInf res
              val r2 = I.vecNorm2 res
            in
              if rInf <= nTol then
                let val (ys, p, fs) = extract u in (true, false, ys, p, fs, it) end
              else if it >= maxNewton then
                let val (ys, p, fs) = extract u in (rInf <= Real.max (tol, bcTol) * 10.0, false, ys, p, fs, it) end
              else
                let
                  val fac = I.sparseLuFactorF64 (valOf jOpt)
                  val du = I.sparseLuSolveF64 (fac, I.vecScale (~1.0, res))
                  fun ls (lam, tries) =
                    let
                      val uTry = I.vecAxpy (lam, du, u)
                      val (resT, _) = evalResAndJac (xs, uTry, false)
                      val r2T = I.vecNorm2 resT
                    in
                      if (Real.isFinite r2T andalso r2T < (1.0 - 1.0e~4 * lam) * r2) orelse tries >= 12 then
                        (uTry, resT)
                      else
                        ls (0.5 * lam, tries + 1)
                    end
                  val (uNext, resN) = ls (1.0, 0)
                in
                  if I.vecNormInf resN <= nTol orelse I.vecNormInf du <= 1.0e~13 * (1.0 + I.vecNormInf uNext) then
                    let val (ys, p, fs) = extract uNext
                    in (I.vecNormInf resN <= Real.max (tol, bcTol) * 10.0, false, ys, p, fs, it + 1) end
                  else
                    newton (it + 1, uNext)
                end
                handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                  let val (ys, p, fs) = extract u in (false, true, ys, p, fs, it) end
            end
        in
          newton (0, u0)
        end

      fun meshLoop (meshIt, xs, ysCur, pCur, totalNewton) =
        let
          val (ok, isSing, ysSol, pSol, fsSol, nIt) = solveOnMesh (xs, ysCur, pCur)
          val totalN = totalNewton + nIt
          val (evY, evYp) = buildHermiteEvaluators (xs, ysSol, fsSol)
          val m = RealVector.length xs
          (* Estimate residual at subinterval midpoints & quarter-points *)
          val resArr = RealArray.array (m - 1, 0.0)
          fun evalRes (i, maxR, sumSq) =
            if i >= m - 1 then (RealArray.vector resArr, maxR, Math.sqrt (sumSq / Real.fromInt (m - 1)))
            else
              let
                val x0 = RealVector.sub (xs, i)
                val h = RealVector.sub (xs, i + 1) - x0
                fun ptErr s =
                  let
                    val x = x0 + s * h
                    val yS = evY x val ypS = evYp x val fS = rhs (x, yS, pSol)
                    fun lp (r, a) =
                      if r >= n then Math.sqrt (a / Real.fromInt n)
                      else
                        let val d = (RealVector.sub (ypS, r) - RealVector.sub (fS, r)) / (1.0 + Real.abs (RealVector.sub (fS, r)))
                        in lp (r + 1, a + d * d) end
                  in lp (0, 0.0) end
                val ri = h * Real.max (ptErr 0.25, Real.max (ptErr 0.5, ptErr 0.75))
                val () = RealArray.update (resArr, i, ri)
              in
                evalRes (i + 1, Real.max (maxR, ri), sumSq + ri * ri)
              end
          val (resPerInt, maxRes, rmsRes) = evalRes (0, 0.0, 0.0)
          val bcRes = I.vecNormInf (bc (Vector.sub (ysSol, 0), Vector.sub (ysSol, m - 1), pSol))
          val maxAll = Real.max (maxRes, bcRes)
        in
          if isSing then
            {status = SingularSystem, method = "LobattoIIIA6", xs = xs, ys = ysSol, params = pSol,
             eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
             meshIterations = meshIt, newtonIterations = totalN}
          else if ok andalso maxRes <= tol andalso bcRes <= bcTol then
            {status = Converged, method = "LobattoIIIA6", xs = xs, ys = ysSol, params = pSol,
             eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
             meshIterations = meshIt, newtonIterations = totalN}
          else if meshIt >= maxMeshIt then
            {status = MaxIterReached, method = "LobattoIIIA6", xs = xs, ys = ysSol, params = pSol,
             eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
             meshIterations = meshIt, newtonIterations = totalN}
          else
            let
              fun build (i, accX) =
                if i >= m - 1 then List.rev (RealVector.sub (xs, m - 1) :: accX)
                else
                  let val x0 = RealVector.sub (xs, i) val x1 = RealVector.sub (xs, i + 1)
                  in
                    if RealVector.sub (resPerInt, i) > tol then
                      build (i + 1, (0.5 * (x0 + x1)) :: x0 :: accX)
                    else build (i + 1, x0 :: accX)
                  end
              val newList = build (0, [])
              val mNew = List.length newList
            in
              if mNew > maxNodes then
                {status = MaxMeshNodesReached, method = "LobattoIIIA6", xs = xs, ys = ysSol, params = pSol,
                 eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                 meshIterations = meshIt, newtonIterations = totalN}
              else if mNew = m then
                {status = if ok then Converged else MaxIterReached,
                 method = "LobattoIIIA6", xs = xs, ys = ysSol, params = pSol,
                 eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                 meshIterations = meshIt, newtonIterations = totalN}
              else
                let
                  val xsNext = RealVector.fromList newList
                  val ysNext = Vector.tabulate (mNew, fn i => evY (RealVector.sub (xsNext, i)))
                in
                  meshLoop (meshIt + 1, xsNext, ysNext, pSol, totalN)
                end
            end
        end
    in
      meshLoop (1, xs0, yInit0, pInit0, 0)
    end

  fun collocate (opts : collocate_options) {rhs, bc, xs, yInit, pInit, jacobians} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () =
        if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0
           orelse not (Real.isFinite (#bcTol opts)) orelse #bcTol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Bvp.collocate: tolerances must be positive and finite")
        else if #maxMeshNodes opts < 2 orelse #maxMeshIter opts < 1 orelse #maxNewtonIter opts < 1 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Bvp.collocate: iteration and mesh bounds must be positive")
        else ()
      val (_, n, k) = validateMeshAndInit ("Bvp.collocate", lim, #maxMeshNodes opts, xs, yInit, pInit)
      fun checkedRhs (x, y, p) =
        let val fy = rhs (x, y, p) val () = I.checkDim ("Bvp.collocate rhs", n, RealVector.length fy) in fy end
      fun checkedBc (ya, yb, p) =
        let val b = bc (ya, yb, p) val () = I.checkDim ("Bvp.collocate bc", n + k, RealVector.length b) in b end
    in
      case #order opts of
        Order4 => solveCollocate4 (opts, lim, checkedRhs, checkedBc, xs, yInit, pInit, jacobians)
      | Order6 => solveCollocate6 (opts, lim, checkedRhs, checkedBc, xs, yInit, pInit, jacobians)
    end

  (* ========================================================================
     2. Finite-Difference with Iterated Deferred Correction (`deferredCorr`)
     ======================================================================== *)

  (* Exact integral of degree-(d-1) polynomial through `(pts[0..d-1], vals[0..d-1])`
     over `[xa, xb]` via 5-point Gauss-Legendre quadrature (exact up to degree 9!). *)
  fun interpPolyIntegral (n : int, pts : real vector, vals : RealVector.vector vector,
                          xa : real, xb : real) : RealVector.vector =
    let
      val d = Vector.length pts
      (* 5-point Gauss-Legendre on [-1, 1] *)
      val glX = [~0.906179845938664, ~0.5384693101056831, 0.0, 0.5384693101056831, 0.906179845938664]
      val glW = [0.23692688505618908, 0.47862867049936647, 0.5688888888888889, 0.47862867049936647, 0.23692688505618908]
      val mid = 0.5 * (xa + xb)
      val half = 0.5 * (xb - xa)
      val acc = RealArray.array (n, 0.0)
      fun evalLagrangeWeights x =
        Vector.tabulate (d, fn j =>
          let
            val xj = Vector.sub (pts, j)
            fun prod (l, p) =
              if l >= d then p
              else if l = j then prod (l + 1, p)
              else prod (l + 1, p * (x - Vector.sub (pts, l)) / (xj - Vector.sub (pts, l)))
          in
            prod (0, 1.0)
          end)
      fun addPt (xi, wi) =
        let
          val x = mid + half * xi
          val lw = evalLagrangeWeights x
          val wScaled = half * wi
          fun lpR r =
            if r >= n then ()
            else
              let
                fun sumJ (j, s) =
                  if j >= d then s
                  else sumJ (j + 1, s + Vector.sub (lw, j) * RealVector.sub (Vector.sub (vals, j), r))
              in
                RealArray.update (acc, r, RealArray.sub (acc, r) + wScaled * sumJ (0, 0.0));
                lpR (r + 1)
              end
        in
          lpR 0
        end
      val () = ListPair.app addPt (glX, glW)
    in
      RealArray.vector acc
    end

  fun deferredCorr (opts : fd_options) {rhs, bc, xs, yInit, pInit, jacobians} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () =
        if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Bvp.deferredCorr: tol must be positive and finite")
        else if #maxMeshNodes opts < 2 orelse #maxCorrections opts < 0 orelse #maxNewtonIter opts < 1 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Bvp.deferredCorr: invalid iteration/mesh bounds")
        else ()
      val (_, n, k) = validateMeshAndInit ("Bvp.deferredCorr", lim, #maxMeshNodes opts, xs, yInit, pInit)
      val maxNodes = Int.min (#maxMeshNodes opts, #maxMeshNodes lim)
      val maxNewton = Int.min (#maxNewtonIter opts, #maxNewtonIter lim)
      val maxCorr = #maxCorrections opts
      val tol = #tol opts

      fun checkedRhs (x, y, p) =
        let val fy = rhs (x, y, p) val () = I.checkDim ("Bvp.deferredCorr rhs", n, RealVector.length fy) in fy end
      fun checkedBc (ya, yb, p) =
        let val b = bc (ya, yb, p) val () = I.checkDim ("Bvp.deferredCorr bc", n + k, RealVector.length b) in b end

      fun pack (ys, p) =
        let val m = Vector.length ys
        in RealVector.tabulate (m * n + k, fn idx =>
             if idx < m * n then RealVector.sub (Vector.sub (ys, idx div n), idx mod n)
             else RealVector.sub (p, idx - m * n)) end

      fun unpack (m, u) =
        (Vector.tabulate (m, fn i => RealVector.tabulate (n, fn j => RealVector.sub (u, i * n + j))),
         RealVector.tabulate (k, fn j => RealVector.sub (u, m * n + j)))

      (* Solve trapezoidal FD system with optional deferred correction defect `defects[i]` per interval *)
      fun solveTrap (xsC : RealVector.vector, ysStart : RealVector.vector vector, pStart : RealVector.vector,
                     defects : RealVector.vector vector)
          : bool * bool * RealVector.vector vector * RealVector.vector * RealVector.vector vector * int =
        let
          val m = RealVector.length xsC
          val total = m * n + k
          val () = I.checkBytes (lim, "Bvp.deferredCorr matrix", IntInf.fromInt (total * (2 * n + k + 2) * 16))
          val nTol = Real.min (1.0e~11, 0.01 * tol)

          fun evalRes (ys, p) =
            let
              val fs = Vector.tabulate (m, fn i => checkedRhs (RealVector.sub (xsC, i), Vector.sub (ys, i), p))
              val bcVal = checkedBc (Vector.sub (ys, 0), Vector.sub (ys, m - 1), p)
              val res = RealArray.array (total, 0.0)
              fun fillI i =
                if i >= m - 1 then ()
                else
                  let
                    val h = RealVector.sub (xsC, i + 1) - RealVector.sub (xsC, i)
                    val yi = Vector.sub (ys, i)
                    val yi1 = Vector.sub (ys, i + 1)
                    val fi = Vector.sub (fs, i)
                    val fi1 = Vector.sub (fs, i + 1)
                    val defI = Vector.sub (defects, i)
                    fun lp r =
                      if r >= n then ()
                      else
                        (RealArray.update (res, i * n + r,
                           RealVector.sub (yi1, r) - RealVector.sub (yi, r)
                           - 0.5 * h * (RealVector.sub (fi, r) + RealVector.sub (fi1, r))
                           - RealVector.sub (defI, r));
                         lp (r + 1))
                  in lp 0; fillI (i + 1) end
              fun fillBc r =
                if r >= n + k then ()
                else (RealArray.update (res, (m - 1) * n + r, RealVector.sub (bcVal, r)); fillBc (r + 1))
              val () = (fillI 0; fillBc 0)
            in
              (RealArray.vector res, fs, bcVal)
            end

          fun buildJac (ys, p, fs, bcVal) =
            let
              val bld = SparseBuild.CooBuilder.create TensorDtype.f64 (total, total)
              val jNodes = Vector.tabulate (m, fn i =>
                evalDfDy (jacobians, checkedRhs, n, RealVector.sub (xsC, i), Vector.sub (ys, i), p, Vector.sub (fs, i)))
              val pNodes = Vector.tabulate (m, fn i =>
                evalDfDp (jacobians, checkedRhs, n, k, RealVector.sub (xsC, i), Vector.sub (ys, i), p, Vector.sub (fs, i)))
              fun fillI i =
                if i >= m - 1 then ()
                else
                  let
                    val h2 = 0.5 * (RealVector.sub (xsC, i + 1) - RealVector.sub (xsC, i))
                    val ji = Vector.sub (jNodes, i)
                    val ji1 = Vector.sub (jNodes, i + 1)
                    val b0 = RealVector.tabulate (n * n, fn idx =>
                      (if idx div n = idx mod n then ~1.0 else 0.0) - h2 * RealVector.sub (ji, idx))
                    val b1 = RealVector.tabulate (n * n, fn idx =>
                      (if idx div n = idx mod n then 1.0 else 0.0) - h2 * RealVector.sub (ji1, idx))
                    val () = pushBlock (bld, i * n, i * n, n, n, b0)
                    val () = pushBlock (bld, i * n, (i + 1) * n, n, n, b1)
                    val () =
                      if k > 0 then
                        let
                          val pi = Vector.sub (pNodes, i) val pi1 = Vector.sub (pNodes, i + 1)
                          val bp = RealVector.tabulate (n * k, fn idx =>
                            ~h2 * (RealVector.sub (pi, idx) + RealVector.sub (pi1, idx)))
                        in pushBlock (bld, i * n, m * n, n, k, bp) end
                      else ()
                  in fillI (i + 1) end
              val () = fillI 0
              val (dya, dyb, dp) = evalBcJacs (jacobians, checkedBc, n, k, Vector.sub (ys, 0), Vector.sub (ys, m - 1), p, bcVal)
              val () = pushBlock (bld, (m - 1) * n, 0, n + k, n, dya)
              val () = pushBlock (bld, (m - 1) * n, (m - 1) * n, n + k, n, dyb)
              val () = if k > 0 then pushBlock (bld, (m - 1) * n, m * n, n + k, k, dp) else ()
            in
              SparseBuild.CooBuilder.toCsr SparseBuild.Sum bld
            end

          fun newton (it, u) =
            let
              val (ys, p) = unpack (m, u)
              val (res, fs, bcVal) = evalRes (ys, p)
              val rInf = I.vecNormInf res
              val r2 = I.vecNorm2 res
            in
              if rInf <= nTol then (true, false, ys, p, fs, it)
              else if it >= maxNewton then (rInf <= tol * 10.0, false, ys, p, fs, it)
              else
                let
                  val fac = I.sparseLuFactorF64 (buildJac (ys, p, fs, bcVal))
                  val du = I.sparseLuSolveF64 (fac, I.vecScale (~1.0, res))
                  fun ls (lam, tries) =
                    let
                      val uT = I.vecAxpy (lam, du, u)
                      val (ysT, pT) = unpack (m, uT)
                      val (resT, fsT, _) = evalRes (ysT, pT)
                      val r2T = I.vecNorm2 resT
                    in
                      if (Real.isFinite r2T andalso r2T < (1.0 - 1.0e~4 * lam) * r2) orelse tries >= 12 then
                        (uT, ysT, pT, fsT, resT)
                      else ls (0.5 * lam, tries + 1)
                    end
                  val (uNext, ysN, pN, fsN, resN) = ls (1.0, 0)
                in
                  if I.vecNormInf resN <= nTol orelse I.vecNormInf du <= 1.0e~13 * (1.0 + I.vecNormInf uNext) then
                    (I.vecNormInf resN <= tol * 10.0, false, ysN, pN, fsN, it + 1)
                  else
                    newton (it + 1, uNext)
                end
                handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                  (false, true, ys, p, fs, it)
            end
        in
          newton (0, pack (ysStart, pStart))
        end

      (* Compute deferred-correction defect D_i = int_{x_i}^{x_{i+1}} P_{order-1}(f)(x) dx - 0.5*h_i*(f_i + f_{i+1}) *)
      fun computeDefects (xsC : RealVector.vector, fs : RealVector.vector vector, stencil : int)
          : RealVector.vector vector =
        let
          val m = RealVector.length xsC
          val s = Int.min (m, stencil)
        in
          Vector.tabulate (m - 1, fn i =>
            let
              val j0 = Int.max (0, Int.min (m - s, i - (s div 2) + 1))
              val pts = Vector.tabulate (s, fn q => RealVector.sub (xsC, j0 + q))
              val vals = Vector.tabulate (s, fn q => Vector.sub (fs, j0 + q))
              val x0 = RealVector.sub (xsC, i)
              val x1 = RealVector.sub (xsC, i + 1)
              val h = x1 - x0
              val polyInt = interpPolyIntegral (n, pts, vals, x0, x1)
              val fi = Vector.sub (fs, i)
              val fi1 = Vector.sub (fs, i + 1)
            in
              RealVector.tabulate (n, fn r =>
                RealVector.sub (polyInt, r) - 0.5 * h * (RealVector.sub (fi, r) + RealVector.sub (fi1, r)))
            end)
        end

      fun meshLoop (meshIt, xsC, ysCur, pCur, totalN) =
        let
          val m = RealVector.length xsC
          val zeroDef = Vector.tabulate (m - 1, fn _ => I.vecZero n)
          val (ok0, sing0, ys0, p0, fs0, nIt0) = solveTrap (xsC, ysCur, pCur, zeroDef)
        in
          if sing0 then
            let val (evY, evYp) = buildHermiteEvaluators (xsC, ys0, fs0)
            in {status = SingularSystem, method = "DeferredCorrFD", xs = xsC, ys = ys0, params = p0,
                eval = evY, evalDeriv = evYp, maxResidual = Real.posInf, rmsResidual = Real.posInf,
                meshIterations = meshIt, newtonIterations = totalN + nIt0} end
          else
            let
              (* Iterated deferred corrections: stencil 4 (order 4), then 6 (order 6), then 8 (order 8) *)
              fun corrLoop (cIt, ysPrev, pPrev, fsPrev, nAcc, lastDiffPerInt) =
                if cIt >= maxCorr orelse m < 4 then
                  (ysPrev, pPrev, fsPrev, nAcc, lastDiffPerInt)
                else
                  let
                    val stencil = Int.min (m, 4 + 2 * cIt)
                    val defs = computeDefects (xsC, fsPrev, stencil)
                    val (okC, singC, ysC, pC, fsC, nItC) = solveTrap (xsC, ysPrev, pPrev, defs)
                  in
                    if not okC orelse singC then
                      (ysPrev, pPrev, fsPrev, nAcc + nItC, lastDiffPerInt)
                    else
                      let
                        val diffPerInt = RealVector.tabulate (m - 1, fn i =>
                          let
                            val d0 = I.vecNormInf (I.vecSub (Vector.sub (ysC, i), Vector.sub (ysPrev, i)))
                            val d1 = I.vecNormInf (I.vecSub (Vector.sub (ysC, i + 1), Vector.sub (ysPrev, i + 1)))
                            val sc = 1.0 + Real.max (I.vecNormInf (Vector.sub (ysC, i)), I.vecNormInf (Vector.sub (ysC, i + 1)))
                          in
                            Real.max (d0, d1) / sc
                          end)
                        val maxD = I.vecNormInf diffPerInt
                      in
                        if maxD <= 0.1 * tol then
                          (ysC, pC, fsC, nAcc + nItC, diffPerInt)
                        else
                          corrLoop (cIt + 1, ysC, pC, fsC, nAcc + nItC, diffPerInt)
                      end
                  end
              val initErr = RealVector.tabulate (m - 1, fn _ => 1.0)
              val (ysSol, pSol, fsSol, totN, errPerInt) =
                corrLoop (0, ys0, p0, fs0, totalN + nIt0, initErr)
              val (evY, evYp) = buildHermiteEvaluators (xsC, ysSol, fsSol)
              (* Continuous residual check at subinterval midpoints *)
              val resPerInt = RealVector.tabulate (m - 1, fn i =>
                let
                  val x0 = RealVector.sub (xsC, i)
                  val h = RealVector.sub (xsC, i + 1) - x0
                  val xm = x0 + 0.5 * h
                  val ym = evY xm val ypm = evYp xm val fm = checkedRhs (xm, ym, pSol)
                  val rDiff = I.vecNormInf (I.vecSub (ypm, fm)) / (1.0 + I.vecNormInf fm)
                  val dcErr = RealVector.sub (errPerInt, i)
                in
                  if maxCorr > 0 andalso m >= 4 then Real.min (dcErr, h * rDiff) else h * rDiff
                end)
              val maxRes = I.vecNormInf resPerInt
              val rmsRes = I.vecNorm2 resPerInt / Math.sqrt (Real.fromInt (m - 1))
              val bcRes = I.vecNormInf (checkedBc (Vector.sub (ysSol, 0), Vector.sub (ysSol, m - 1), pSol))
              val maxAll = Real.max (maxRes, bcRes)
            in
              if ok0 andalso maxRes <= tol andalso bcRes <= tol then
                {status = Converged, method = "DeferredCorrFD", xs = xsC, ys = ysSol, params = pSol,
                 eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                 meshIterations = meshIt, newtonIterations = totN}
              else if meshIt >= 12 then
                {status = MaxIterReached, method = "DeferredCorrFD", xs = xsC, ys = ysSol, params = pSol,
                 eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                 meshIterations = meshIt, newtonIterations = totN}
              else
                let
                  fun build (i, accX) =
                    if i >= m - 1 then List.rev (RealVector.sub (xsC, m - 1) :: accX)
                    else
                      let val x0 = RealVector.sub (xsC, i) val x1 = RealVector.sub (xsC, i + 1)
                      in
                        if RealVector.sub (resPerInt, i) > tol orelse m < 6 then
                          build (i + 1, (0.5 * (x0 + x1)) :: x0 :: accX)
                        else build (i + 1, x0 :: accX)
                      end
                  val newList = build (0, [])
                  val mNew = List.length newList
                in
                  if mNew > maxNodes then
                    {status = MaxMeshNodesReached, method = "DeferredCorrFD", xs = xsC, ys = ysSol, params = pSol,
                     eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                     meshIterations = meshIt, newtonIterations = totN}
                  else if mNew = m then
                    {status = if ok0 then Converged else MaxIterReached,
                     method = "DeferredCorrFD", xs = xsC, ys = ysSol, params = pSol,
                     eval = evY, evalDeriv = evYp, maxResidual = maxAll, rmsResidual = rmsRes,
                     meshIterations = meshIt, newtonIterations = totN}
                  else
                    let
                      val xsNext = RealVector.fromList newList
                      val ysNext = Vector.tabulate (mNew, fn i => evY (RealVector.sub (xsNext, i)))
                    in
                      meshLoop (meshIt + 1, xsNext, ysNext, pSol, totN)
                    end
                end
            end
        end
    in
      meshLoop (1, xs, yInit, pInit, 0)
    end

  (* ========================================================================
     3. Single & Multiple Shooting (`shooting`, `d02ha`)
     ======================================================================== *)

  fun shooting (opts : shooting_options) {rhs, bc, xs, yInit, pInit} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () =
        if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Bvp.shooting: tol must be positive and finite")
        else if #maxNewtonIter opts < 1 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Bvp.shooting: maxNewtonIter must be positive")
        else ()
      val (m, n, k) = validateMeshAndInit ("Bvp.shooting", lim, #maxMeshNodes lim, xs, yInit, pInit)
      val nSegs = m - 1
      val total = nSegs * n + k
      val maxNewton = Int.min (#maxNewtonIter opts, #maxNewtonIter lim)
      val tol = #tol opts

      fun checkedRhs (x, y, p) =
        let val fy = rhs (x, y, p) val () = I.checkDim ("Bvp.shooting rhs", n, RealVector.length fy) in fy end
      fun checkedBc (ya, yb, p) =
        let val b = bc (ya, yb, p) val () = I.checkDim ("Bvp.shooting bc", n + k, RealVector.length b) in b end

      val ivpOpts : Ivp.options = {
        method = #ivpMethod opts,
        rtol = #ivpRtol opts,
        atol = #ivpAtol opts,
        atolVec = NONE,
        initialStep = NONE,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = NONE,
        stiffCheck = false,
        limits = SOME lim
      }

      fun shootSeg (i : int, s : RealVector.vector, p : RealVector.vector) : Ivp.solution =
        Ivp.solve ivpOpts {
          rhs = fn (t, y) => checkedRhs (t, y, p),
          t0 = RealVector.sub (xs, i),
          t1 = RealVector.sub (xs, i + 1),
          y0 = s,
          jacobian = Ivp.FiniteDiffDense,
          mass = Ivp.MassIdentity,
          events = []
        }

      fun endY (sol : Ivp.solution) : RealVector.vector =
        Vector.sub (#ys sol, Vector.length (#ys sol) - 1)

      fun packU (ss : RealVector.vector vector, p : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (total, fn idx =>
          if idx < nSegs * n then RealVector.sub (Vector.sub (ss, idx div n), idx mod n)
          else RealVector.sub (p, idx - nSegs * n))

      fun unpackU (u : RealVector.vector) : RealVector.vector vector * RealVector.vector =
        (Vector.tabulate (nSegs, fn i => RealVector.tabulate (n, fn j => RealVector.sub (u, i * n + j))),
         RealVector.tabulate (k, fn j => RealVector.sub (u, nSegs * n + j)))

      fun evalShoot (u : RealVector.vector) : RealVector.vector * Ivp.solution vector * RealVector.vector =
        let
          val (ss, p) = unpackU u
          val sols = Vector.tabulate (nSegs, fn i => shootSeg (i, Vector.sub (ss, i), p))
          val ends = Vector.tabulate (nSegs, fn i => endY (Vector.sub (sols, i)))
          val yb = Vector.sub (ends, nSegs - 1)
          val bcVal = checkedBc (Vector.sub (ss, 0), yb, p)
          val res = RealArray.array (total, 0.0)
          fun fillMatch i =
            if i >= nSegs - 1 then ()
            else
              let
                val phi = Vector.sub (ends, i)
                val sNext = Vector.sub (ss, i + 1)
                fun lp r =
                  if r >= n then ()
                  else (RealArray.update (res, i * n + r, RealVector.sub (phi, r) - RealVector.sub (sNext, r)); lp (r + 1))
              in lp 0; fillMatch (i + 1) end
          fun fillBc r =
            if r >= n + k then ()
            else (RealArray.update (res, (nSegs - 1) * n + r, RealVector.sub (bcVal, r)); fillBc (r + 1))
          val () = (fillMatch 0; fillBc 0)
        in
          (RealArray.vector res, sols, bcVal)
        end

      fun buildShootJac (u : RealVector.vector, sols : Ivp.solution vector, bcVal : RealVector.vector) : SparseMat.f64 =
        let
          val (ss, p) = unpackU u
          val ends = Vector.tabulate (nSegs, fn i => endY (Vector.sub (sols, i)))
          val bld = SparseBuild.CooBuilder.create TensorDtype.f64 (total, total)
          val gLastRef = ref (I.vecZero (n * n))
          val hLastRef = ref (I.vecZero (n * k))
          fun fillSeg i =
            if i >= nSegs then ()
            else
              let
                val si = Vector.sub (ss, i)
                val phi0 = Vector.sub (ends, i)
                val (gMat, _) = I.fdDenseJacobian (fn sTry => endY (shootSeg (i, sTry, p)), si, phi0)
                val hMat =
                  if k > 0 then #1 (I.fdDenseJacobian (fn pTry => endY (shootSeg (i, si, pTry)), p, phi0))
                  else RealVector.fromList []
                val () =
                  if i < nSegs - 1 then
                    (pushBlock (bld, i * n, i * n, n, n, gMat);
                     let fun lp r = if r >= n then () else (SparseBuild.CooBuilder.push (bld, i * n + r, (i + 1) * n + r, ~1.0); lp (r + 1))
                     in lp 0 end;
                     if k > 0 then pushBlock (bld, i * n, nSegs * n, n, k, hMat) else ())
                  else
                    (gLastRef := gMat; hLastRef := hMat)
              in
                fillSeg (i + 1)
              end
          val () = fillSeg 0
          val yb = Vector.sub (ends, nSegs - 1)
          val (dya, dyb, dp) = evalBcJacs (noJacobians, checkedBc, n, k, Vector.sub (ss, 0), yb, p, bcVal)
          val bcRowOff = (nSegs - 1) * n
          (* d(bc)/d(s_0) = dya; d(bc)/d(s_{M-1}) = dyb * G_{M-1}; d(bc)/dp = dp + dyb * H_{M-1} *)
          val dybG = RealVector.tabulate ((n + k) * n, fn idx =>
            let
              val r = idx div n val c = idx mod n
              fun lp (j, acc) = if j >= n then acc else lp (j + 1, acc + RealVector.sub (dyb, r * n + j) * RealVector.sub (!gLastRef, j * n + c))
            in lp (0, 0.0) end)
          val () = pushBlock (bld, bcRowOff, 0, n + k, n, dya)
          val () = pushBlock (bld, bcRowOff, (nSegs - 1) * n, n + k, n, dybG)
          val () =
            if k > 0 then
              let
                val dybH = RealVector.tabulate ((n + k) * k, fn idx =>
                  let
                    val r = idx div k val c = idx mod k
                    fun lp (j, acc) = if j >= n then acc else lp (j + 1, acc + RealVector.sub (dyb, r * n + j) * RealVector.sub (!hLastRef, j * k + c))
                  in RealVector.sub (dp, idx) + lp (0, 0.0) end)
              in
                pushBlock (bld, bcRowOff, nSegs * n, n + k, k, dybH)
              end
            else ()
        in
          SparseBuild.CooBuilder.toCsr SparseBuild.Sum bld
        end

      val u0 = packU (Vector.tabulate (nSegs, fn i => Vector.sub (yInit, i)), pInit)

      fun makeResult (st : status, u : RealVector.vector, sols : Ivp.solution vector,
                      res : RealVector.vector, iters : int) : solution =
        let
          val (ss, p) = unpackU u
          val ysAll = Vector.tabulate (m, fn i =>
            if i < nSegs then Vector.sub (ss, i)
            else endY (Vector.sub (sols, nSegs - 1)))
          fun evalY x =
            let
              val () = I.checkFiniteReal ("Bvp.shooting eval", x)
              val idx = Int.max (0, Int.min (nSegs - 1, I.findSegment (xs, x)))
            in
              #eval (Vector.sub (sols, idx)) x
            end
          fun evalYp x = checkedRhs (x, evalY x, p)
          val rInf = I.vecNormInf res
          val rRms = I.vecNorm2 res / Math.sqrt (Real.fromInt total)
        in
          {
            status = st,
            method = if nSegs = 1 then "SingleShooting" else "MultipleShooting",
            xs = xs,
            ys = ysAll,
            params = p,
            eval = evalY,
            evalDeriv = evalYp,
            maxResidual = rInf,
            rmsResidual = rRms,
            meshIterations = 1,
            newtonIterations = iters
          }
        end

      fun newton (it, u) =
        let
          val (res, sols, bcVal) = evalShoot u
          val rInf = I.vecNormInf res
          val r2 = I.vecNorm2 res
        in
          if rInf <= tol then makeResult (Converged, u, sols, res, it)
          else if it >= maxNewton then makeResult (MaxIterReached, u, sols, res, it)
          else
            let
              val jSm = buildShootJac (u, sols, bcVal)
              val fac = I.sparseLuFactorF64 jSm
              val du = I.sparseLuSolveF64 (fac, I.vecScale (~1.0, res))
              fun ls (lam, tries) =
                let
                  val uT = I.vecAxpy (lam, du, u)
                  val (resT, solsT, _) = evalShoot uT
                  val r2T = I.vecNorm2 resT
                in
                  if (Real.isFinite r2T andalso r2T < (1.0 - 1.0e~4 * lam) * r2) orelse tries >= 12 then
                    (uT, resT, solsT)
                  else ls (0.5 * lam, tries + 1)
                end
              val (uNext, resN, solsN) = ls (1.0, 0)
            in
              if I.vecNormInf resN <= tol then makeResult (Converged, uNext, solsN, resN, it + 1)
              else if I.vecNormInf du <= 1.0e~13 * (1.0 + I.vecNormInf uNext) then
                makeResult (if I.vecNormInf resN <= tol * 10.0 then Converged else MaxIterReached,
                            uNext, solsN, resN, it + 1)
              else newton (it + 1, uNext)
            end
            handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
              makeResult (SingularSystem, u, sols, res, it)
        end
    in
      newton (0, u0)
    end
end
