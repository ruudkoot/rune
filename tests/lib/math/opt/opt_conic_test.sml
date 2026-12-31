(* libraries: test/unit collections math/float tensor sparse autograd io compress math/opt math/opt/io *)
(* Comprehensive verification suite for Pillar 7 Part A (`lib/math/opt` and `lib/math/opt/io`):
   - OptError & OptLimits validation and strict 16 MiB heap bounds
   - OptAutograd (reverse-mode grad, Dual grad, CPR graph-colored sparse Jacobian,
     exact HVP & sparse Hessian, NAG e04ya checkGrad/checkJacobian/checkHessian with
     CentralFd & ComplexStep)
   - OptLp (presolve + postsolve, Ruiz equilibration, Dual Revised Simplex, Mehrotra IPM
     with Gondzio correctors & crossover, sensitivity ranging, SciPy HiGHS cross-checks,
     infeasible & unbounded certificates)
   - OptQp (Active-Set convex & indefinite, Sparse Mehrotra IPM, OSQP ADMM, Lawson-Hanson
     NNLS, Stark-Parker BVLS, Lawson-Hanson LSEI, exact KKT checks)
   - OptSocp (Homogeneous Self-Dual Nesterov-Todd IPM: Fermat-Weber, minimum enclosing ball,
     portfolio risk SOCP & QCQP cross-check, rotated SOC, infeasible & unbounded certificates)
   - OptSdp (Primal-dual HKM & Nesterov-Todd IPM: Goemans-Williamson Max-Cut C5, Lovasz theta C5,
     dual LMI eigenvalue minimization, and PENNON generalized augmented Lagrangian BMI-SDP)
   - OptModel immutable handle semantics, problem classification & solveConic dispatch
   - OptCodec (fixed/free MPS, Maros-Meszaros QPS, SDPA, compact binary snapshot) &
     OptIo (plain & .gz round-trip + maxBytes bomb protection). *)
structure OptConicTest =
struct
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : OptError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ OptError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected OptError." ^ OptError.codeToString expected)
    end

  fun vec (xs : real list) : RealVector.vector = RealVector.fromList xs
  fun mat2 (r : int, c : int, xs : real list) : Tensor.f64 =
    Tensor.fromRealVector ([r, c], RealVector.fromList xs)
  fun spMat (r : int, c : int, trips : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}

  (* ================================================================
     1. OptError, OptLimits & OptAutograd (AD + CPR + e04ya)
     ================================================================ *)

  fun testAutograd () : unit =
    let
      (* Rosenbrock f(x0, x1) = (1 - x0)^2 + 100 (x1 - x0^2)^2 *)
      fun rosenAg (x : Autograd.f64) : Autograd.f64 =
        let
          val x0 = Autograd.slice (x, [Tensor.Idx 0])
          val x1 = Autograd.slice (x, [Tensor.Idx 1])
          val one = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          val t1 = Autograd.sub (one, x0)
          val t2 = Autograd.sub (x1, Autograd.mul (x0, x0))
          val c100 = Autograd.const (Tensor.scalar TensorDtype.f64 100.0)
        in
          Autograd.add (Autograd.mul (t1, t1), Autograd.mul (c100, Autograd.mul (t2, t2)))
        end
      val xPt = vec [1.2, 0.9]
      val (fVal, gVal) = OptAutograd.valueAndGrad rosenAg xPt
      (* Exact: f = (-0.2)^2 + 100*(0.9 - 1.44)^2 = 0.04 + 29.16 = 29.20
         df/dx0 = -2*(1 - 1.2) - 400*1.2*(0.9 - 1.44) = 0.4 + 259.2 = 259.6
         df/dx1 = 200*(0.9 - 1.44) = -108.0 *)
      val () = check ("OptAutograd rosen f", approx (1.0e~10, fVal, 29.20))
      val () = check ("OptAutograd rosen g0", approx (1.0e~10, RealVector.sub (gVal, 0), 259.6))
      val () = check ("OptAutograd rosen g1", approx (1.0e~10, RealVector.sub (gVal, 1), ~108.0))

      (* Dual forward-mode gradient *)
      fun rosenDual (xs : Dual.t vector) : Dual.t =
        let
          val x0 = Vector.sub (xs, 0)
          val x1 = Vector.sub (xs, 1)
          val t1 = Dual.sub (Dual.const 1.0, x0)
          val t2 = Dual.sub (x1, Dual.mul (x0, x0))
        in
          Dual.add (Dual.mul (t1, t1), Dual.scale (100.0, Dual.mul (t2, t2)))
        end
      val (fd, gd) = OptAutograd.valueAndGradDual rosenDual xPt
      val () = check ("OptAutograd dual f", approx (1.0e~10, fd, 29.20))
      val () = check ("OptAutograd dual g0", approx (1.0e~10, RealVector.sub (gd, 0), 259.6))
      val () = check ("OptAutograd dual g1", approx (1.0e~10, RealVector.sub (gd, 1), ~108.0))

      (* Exact HVP and Hessian *)
      val hv = OptAutograd.hvp rosenAg (xPt, vec [1.0, ~2.0])
      val hT = OptAutograd.hessian rosenAg xPt
      (* Exact Rosenbrock Hessian at (1.2, 0.9):
         H00 = 2 - 400*0.9 + 1200*1.44 = 2 - 360 + 1728 = 1370
         H01 = H10 = -400*1.2 = -480
         H11 = 200
         H * [1, -2] = [1370 + 960, -480 - 400] = [2330, -880] *)
      val () = check ("OptAutograd hvp[0]", approx (1.0e~9, RealVector.sub (hv, 0), 2330.0))
      val () = check ("OptAutograd hvp[1]", approx (1.0e~9, RealVector.sub (hv, 1), ~880.0))
      val () = check ("OptAutograd hess[0,0]", approx (1.0e~9, Tensor.get (hT, [0, 0]), 1370.0))
      val () = check ("OptAutograd hess[0,1]", approx (1.0e~9, Tensor.get (hT, [0, 1]), ~480.0))
      val () = check ("OptAutograd hess[1,1]", approx (1.0e~9, Tensor.get (hT, [1, 1]), 200.0))

      (* Curtis-Powell-Reid graph-colored sparse Jacobian on tridiagonal nonlinear map (n=8) *)
      val nTri = 8
      val triPat =
        let
          fun go (i, acc) =
            if i >= nTri then acc
            else
              let
                val a1 = (i, i) :: acc
                val a2 = if i > 0 then (i, i - 1) :: a1 else a1
                val a3 = if i + 1 < nTri then (i, i + 1) :: a2 else a2
              in go (i + 1, a3) end
        in go (0, []) end
      val {numColors, ...} = OptAutograd.colorColumns {rows = nTri, cols = nTri, pattern = triPat}
      (* Tridiagonal matrix needs at most 3 colors regardless of n! *)
      val () = check ("CPR tridiagonal coloring uses <= 3 colors", numColors <= 3)

      fun triF (xs : Dual.t vector) : Dual.t vector =
        Vector.tabulate (nTri, fn i =>
          let
            val xi = Vector.sub (xs, i)
            val base = Dual.mul (xi, xi)
            val left = if i > 0 then Dual.scale (0.5, Vector.sub (xs, i - 1)) else Dual.const 0.0
            val right = if i + 1 < nTri then Dual.mul (Dual.const 2.0, Dual.sin (Vector.sub (xs, i + 1))) else Dual.const 0.0
          in Dual.add (base, Dual.add (left, right)) end)
      val xTri = RealVector.tabulate (nTri, fn i => 0.3 * Real.fromInt (i + 1))
      val jSp = OptAutograd.sparseJacobian {f = triF, rows = nTri, pattern = triPat} xTri
      val () = check ("CPR sparseJacobian diag J[3,3] = 2*x3",
        approx (1.0e~12, SparseMat.sub (jSp, 3, 3), 2.0 * RealVector.sub (xTri, 3)))
      val () = check ("CPR sparseJacobian subdiag J[3,2] = 0.5",
        approx (1.0e~12, SparseMat.sub (jSp, 3, 2), 0.5))
      val () = check ("CPR sparseJacobian superdiag J[3,4] = 2*cos(x4)",
        approx (1.0e~12, SparseMat.sub (jSp, 3, 4), 2.0 * Math.cos (RealVector.sub (xTri, 4))))

      (* NAG e04ya checkGrad (CentralFd + ComplexStep + deliberate error detection) *)
      fun fPlain x =
        let val x0 = RealVector.sub (x, 0)
            val x1 = RealVector.sub (x, 1)
        in Math.exp x0 * Math.sin x1 + x0 * x1 * x1 end
      fun gGood x =
        let val x0 = RealVector.sub (x, 0)
            val x1 = RealVector.sub (x, 1)
        in vec [Math.exp x0 * Math.sin x1 + x1 * x1,
                Math.exp x0 * Math.cos x1 + 2.0 * x0 * x1] end
      fun gBad x =
        let val g = gGood x
        in vec [RealVector.sub (g, 0), RealVector.sub (g, 1) + 0.5] end
      fun fComplex (xc : Complex.t vector) : Complex.t =
        let val z0 = Vector.sub (xc, 0)
            val z1 = Vector.sub (xc, 1)
        in Complex.add (Complex.mul (Complex.exp z0, Complex.sin z1),
                        Complex.mul (z0, Complex.mul (z1, z1))) end
      val repFd = OptAutograd.checkGrad OptAutograd.defaultCheckOptions
                    {f = fPlain, grad = gGood, fComplex = NONE} (vec [0.7, 1.1])
      val () = check ("e04ya checkGrad CentralFd ok", #ok repFd andalso #maxAbsErr repFd < 1.0e~7)
      val csOpts : OptAutograd.check_options = {
        step = NONE, rtol = 1.0e~12, atol = 1.0e~12, method = OptAutograd.ComplexStep
      }
      val repCs = OptAutograd.checkGrad csOpts
                    {f = fPlain, grad = gGood, fComplex = SOME fComplex} (vec [0.7, 1.1])
      val () = check ("e04ya checkGrad ComplexStep 1e-12 accuracy", #ok repCs andalso #maxAbsErr repCs < 1.0e~13)
      val repBad = OptAutograd.checkGrad OptAutograd.defaultCheckOptions
                    {f = fPlain, grad = gBad, fComplex = NONE} (vec [0.7, 1.1])
      val () = check ("e04ya checkGrad catches bad derivative", not (#ok repBad))
      val () = check ("e04ya checkGrad pinpoints col 1",
        case #worstEntry repBad of SOME e => #col e = 1 | NONE => false)

      (* e04ya checkHessian *)
      fun hGood x =
        let val x0 = RealVector.sub (x, 0)
            val x1 = RealVector.sub (x, 1)
            val e0 = Math.exp x0
        in mat2 (2, 2, [e0 * Math.sin x1, e0 * Math.cos x1 + 2.0 * x1,
                        e0 * Math.cos x1 + 2.0 * x1, ~(e0 * Math.sin x1) + 2.0 * x0]) end
      val repH = OptAutograd.checkHessian OptAutograd.defaultCheckOptions
                   {grad = gGood, hess = hGood, gradComplex = NONE} (vec [0.7, 1.1])
      val () = check ("e04ya checkHessian ok", #ok repH andalso #maxAbsErr repH < 1.0e~6)

      (* sparseJacobianFd, sparseHessian, jacobianDense, checkJacobian *)
      fun triFPlain (xs : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (nTri, fn i =>
          let
            val xi = RealVector.sub (xs, i)
            val base = xi * xi
            val left = if i > 0 then 0.5 * RealVector.sub (xs, i - 1) else 0.0
            val right = if i + 1 < nTri then 2.0 * Math.sin (RealVector.sub (xs, i + 1)) else 0.0
          in base + left + right end)
      val jFd = OptAutograd.sparseJacobianFd {f = triFPlain, rows = nTri, pattern = triPat, step = NONE} xTri
      val () = check ("CPR sparseJacobianFd matches Dual",
        approx (1.0e~7, SparseMat.sub (jFd, 3, 3), SparseMat.sub (jSp, 3, 3)) andalso
        approx (1.0e~7, SparseMat.sub (jFd, 3, 4), SparseMat.sub (jSp, 3, 4)))
      val hSp = OptAutograd.sparseHessian {f = rosenAg, pattern = [(0,0),(0,1),(1,0),(1,1)]} xPt
      val () = check ("sparseHessian matches exact Rosenbrock Hessian",
        approx (1.0e~8, SparseMat.sub (hSp, 0, 0), 1370.0) andalso
        approx (1.0e~8, SparseMat.sub (hSp, 0, 1), ~480.0) andalso
        approx (1.0e~8, SparseMat.sub (hSp, 1, 1), 200.0))
      val repJ = OptAutograd.checkJacobian OptAutograd.defaultCheckOptions
                   {f = fn x => vec [RealVector.sub (x, 0) * RealVector.sub (x, 1),
                                     RealVector.sub (x, 0) * RealVector.sub (x, 0) + RealVector.sub (x, 1)],
                    jac = fn x => mat2 (2, 2, [RealVector.sub (x, 1), RealVector.sub (x, 0),
                                               2.0 * RealVector.sub (x, 0), 1.0]),
                    fComplex = NONE} (vec [1.5, ~0.7])
      val () = check ("e04ya checkJacobian ok", #ok repJ andalso #maxAbsErr repJ < 1.0e~7)
    in
      ()
    end

  (* ================================================================
     2. OptLp: Presolve, Dual Simplex, Mehrotra IPM, HiGHS Cross-Check,
        Sensitivity Ranging, Infeasible & Unbounded Certificates
     ================================================================ *)

  fun testLp () : unit =
    let
      val inf = Real.posInf
      val ninf = Real.negInf

      (* LP1: Refinery Blend (8 vars, 5 cons), SciPy HiGHS oracle = 2016.875 *)
      val lp1 : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [12.0, 15.0, 10.0, 8.5, 14.0, 9.0, 11.5, 13.0],
        objOffset = 0.0,
        a = spMat (5, 8, [
          (0,0,1.0),(0,1,1.0),(0,2,1.0),(0,3,1.0),
          (1,4,1.0),(1,5,1.0),(1,6,1.0),(1,7,1.0),
          (2,0,0.04),(2,1,0.02),(2,2,0.05),(2,3,0.06),(2,4,0.03),(2,5,0.07),(2,6,0.02),(2,7,0.01),
          (3,0,0.90),(3,1,0.95),(3,2,0.85),(3,3,0.80),(3,4,0.92),(3,5,0.78),(3,6,0.94),(3,7,0.96),
          (4,0,1.0),(4,2,1.0),(4,4,1.0),(4,6,1.0)
        ]),
        rowLower = vec [100.0, 80.0, ninf, 160.0, ninf],
        rowUpper = vec [100.0, 80.0, 6.2, inf, 110.0],
        colLower = vec [5.0, 0.0, 0.0, 10.0, 0.0, 5.0, 0.0, 0.0],
        colUpper = vec [50.0, 60.0, 40.0, 50.0, 45.0, 35.0, 50.0, 40.0]
      }
      val dsOpts : OptLp.options = {
        method = OptLp.DualSimplex, presolve = true, scale = true, crossover = false,
        tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolGap = 1.0e~8, maxIter = 2000, refactorFreq = 40,
        limits = OptLimits.default
      }
      val ipmNoCrossOpts : OptLp.options = {
        method = OptLp.Ipm, presolve = true, scale = true, crossover = false,
        tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolGap = 1.0e~8, maxIter = 200, refactorFreq = 40,
        limits = OptLimits.default
      }
      val s1Ds = OptLp.solve dsOpts lp1
      val s1Ipm = OptLp.solve ipmNoCrossOpts lp1
      val () = check ("LP1 DualSimplex optimal", #status s1Ds = OptLp.Optimal)
      val () = check ("LP1 DualSimplex matches HiGHS 2016.875", approx (1.0e~6, #objVal s1Ds, 2016.875))
      val () = check ("LP1 DualSimplex residuals & duality",
        #primalRes s1Ds < 1.0e~7 andalso #dualRes s1Ds < 1.0e~7 andalso #dualityGap s1Ds < 1.0e~7)
      val () = check ("LP1 Mehrotra IPM optimal", #status s1Ipm = OptLp.Optimal)
      val () = check ("LP1 Mehrotra IPM matches HiGHS 2016.875", approx (1.0e~5, #objVal s1Ipm, 2016.875))
      val () = check ("LP1 Mehrotra IPM strong duality", #dualityGap s1Ipm < 1.0e~6)

      (* LP2: Netlib AFIRO-style 12-var, 8-row sparse LP with singleton row, fixed var, redundant row
         SciPy HiGHS oracle = -115.4348 *)
      val lp2 : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [~0.4, ~0.32, 0.0, 0.0, 0.0, ~0.6, 0.0, 0.0, 1.4, 0.1, 0.25, 3.0],
        objOffset = 0.0,
        a = spMat (8, 12, [
          (0,0,1.0),(0,2,1.0),
          (1,0,~1.06),(1,3,1.0),
          (2,1,1.0),(2,3,~0.3),(2,4,1.0),
          (3,1,~1.0),(3,5,1.0),(3,6,1.0),
          (4,4,~0.5),(4,5,~0.4),(4,7,1.0),
          (5,8,2.0),
          (6,8,1.0),(6,9,~1.0),(6,10,1.0),(6,11,0.5),
          (7,9,1.0),(7,11,1.0)
        ]),
        rowLower = vec [80.0, 0.0, ninf, ninf, 10.0, 6.0, 5.0, ninf],
        rowUpper = vec [80.0, 0.0, 44.0, 50.0, 10.0, inf, 5.0, 1000.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, ~10.0, 2.0],
        colUpper = vec [80.0, 100.0, 80.0, 100.0, 100.0, 120.0, 100.0, 100.0, 50.0, 20.0, 10.0, 2.0]
      }
      val s2 = OptLp.solve dsOpts lp2
      val () = check ("LP2 AFIRO-style optimal", #status s2 = OptLp.Optimal)
      val () = check ("LP2 presolve eliminated fixed col & singleton/redundant rows",
        #presolveElimCols s2 >= 1 andalso #presolveElimRows s2 >= 2)
      val () = check ("LP2 matches HiGHS -115.4348", approx (1.0e~6, #objVal s2, ~115.4348))
      val () = check ("LP2 exact primal/dual postsolve residuals",
        #primalRes s2 < 1.0e~7 andalso #dualRes s2 < 1.0e~7 andalso #dualityGap s2 < 1.0e~7)

      (* LP3: Maximize production LP + exact sensitivity ranging *)
      val lp3 : OptLp.problem = {
        sense = OptLp.Maximize,
        c = vec [3.0, 2.0],
        objOffset = 0.0,
        a = spMat (3, 2, [(0,0,2.0),(0,1,1.0),(1,0,1.0),(1,1,1.0),(2,0,1.0)]),
        rowLower = vec [ninf, ninf, ninf],
        rowUpper = vec [100.0, 80.0, 40.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val dsNoPre : OptLp.options = {
        method = OptLp.DualSimplex, presolve = false, scale = false, crossover = false,
        tolFeas = 1.0e~9, tolOpt = 1.0e~9, tolGap = 1.0e~9, maxIter = 500, refactorFreq = 40,
        limits = OptLimits.default
      }
      val s3 = OptLp.solve dsNoPre lp3
      val () = check ("LP3 Maximize optimal", #status s3 = OptLp.Optimal)
      val () = check ("LP3 obj = 180", approx (1.0e~9, #objVal s3, 180.0))
      val () = check ("LP3 x = [20, 60]",
        approx (1.0e~8, RealVector.sub (#x s3, 0), 20.0) andalso
        approx (1.0e~8, RealVector.sub (#x s3, 1), 60.0))
      val () = check ("LP3 shadow prices y = [1, 1, 0]",
        approx (1.0e~8, RealVector.sub (#y s3, 0), 1.0) andalso
        approx (1.0e~8, RealVector.sub (#y s3, 1), 1.0) andalso
        approx (1.0e~8, RealVector.sub (#y s3, 2), 0.0))
      val rng = OptLp.sensitivity (lp3, s3)
      val () = check ("LP3 obj range c0 in [2, 4]",
        approx (1.0e~7, RealVector.sub (#objLower rng, 0), 2.0) andalso
        approx (1.0e~7, RealVector.sub (#objUpper rng, 0), 4.0))
      val () = check ("LP3 obj range c1 in [1.5, 3]",
        approx (1.0e~7, RealVector.sub (#objLower rng, 1), 1.5) andalso
        approx (1.0e~7, RealVector.sub (#objUpper rng, 1), 3.0))
      val () = check ("LP3 RHS0 delta in [-20, +20]",
        approx (1.0e~7, RealVector.sub (#rhsLower rng, 0), ~20.0) andalso
        approx (1.0e~7, RealVector.sub (#rhsUpper rng, 0), 20.0))

      (* Infeasible LP *)
      val lpInf : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [1.0, 1.0],
        objOffset = 0.0,
        a = spMat (2, 2, [(0,0,1.0),(0,1,1.0),(1,0,1.0),(1,1,1.0)]),
        rowLower = vec [ninf, 5.0],
        rowUpper = vec [2.0, inf],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sInf = OptLp.solve dsNoPre lpInf
      val () = check ("Infeasible LP detected", #status sInf = OptLp.Infeasible)
      val () = check ("Infeasible LP returns Farkas certificate", isSome (#infeasibleRay sInf))

      (* Unbounded LP: min -x0 - 2 x1 s.t. x0 - x1 <= 1, x >= 0 *)
      val lpUnb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [~1.0, ~2.0],
        objOffset = 0.0,
        a = spMat (1, 2, [(0,0,1.0),(0,1,~1.0)]),
        rowLower = vec [ninf],
        rowUpper = vec [1.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sUnb = OptLp.solve dsOpts lpUnb
      val () = check ("Unbounded LP detected", #status sUnb = OptLp.Unbounded)
      val () = check ("Unbounded LP returns recession ray", isSome (#unboundedRay sUnb))

      (* OptLp.solveDense & IPM with crossover *)
      val sDense = OptLp.solveDense {
        method = OptLp.Ipm, presolve = true, scale = true, crossover = true,
        tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolGap = 1.0e~8, maxIter = 500, refactorFreq = 40,
        limits = OptLimits.default
      } {
        sense = OptLp.Maximize,
        c = vec [3.0, 2.0],
        a = mat2 (3, 2, [2.0, 1.0,  1.0, 1.0,  1.0, 0.0]),
        rowLower = vec [ninf, ninf, ninf],
        rowUpper = vec [100.0, 80.0, 40.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val () = check ("solveDense + IPM crossover = 180",
        #status sDense = OptLp.Optimal andalso approx (1.0e~7, #objVal sDense, 180.0))
    in
      ()
    end

  (* ================================================================
     3. OptQp: Active-Set (Convex & Indefinite), IPM, ADMM, NNLS, BVLS, LSEI
     ================================================================ *)

  fun testQp () : unit =
    let
      val inf = Real.posInf
      val ninf = Real.negInf

      (* Strictly convex constrained QP:
         min 0.5 * (4 x0^2 + 2 x0 x1 + 2 x1^2 + 6 x2^2) - 5 x0 - 3 x1 - 4 x2
         s.t. x0 + x1 + x2 = 2, x0 + 2 x1 <= 2.5, x >= 0 *)
      val qp1 : OptQp.problem = {
        sense = OptLp.Minimize,
        h = spMat (3, 3, [(0,0,4.0),(0,1,1.0),(1,0,1.0),(1,1,2.0),(2,2,6.0)]),
        c = vec [~5.0, ~3.0, ~4.0],
        objOffset = 0.0,
        a = spMat (2, 3, [(0,0,1.0),(0,1,1.0),(0,2,1.0),(1,0,1.0),(1,1,2.0)]),
        rowLower = vec [2.0, ninf],
        rowUpper = vec [2.0, 2.5],
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, inf]
      }
      fun mkOpts mth : OptQp.options = {
        method = mth, tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolGap = 1.0e~8,
        maxIter = 2000, rho = 0.2, alpha = 1.6, limits = OptLimits.default
      }
      val qAs = OptQp.solve (mkOpts OptQp.ActiveSet) qp1
      val qIpm = OptQp.solve (mkOpts OptQp.Ipm) qp1
      val qAdmm = OptQp.solve (mkOpts OptQp.Admm) qp1
      val () = check ("QP1 ActiveSet optimal & KKT",
        #status qAs = OptLp.Optimal andalso #primalRes qAs < 1.0e~7 andalso #dualRes qAs < 1.0e~7)
      val () = check ("QP1 IPM optimal & matches ActiveSet",
        #status qIpm = OptLp.Optimal andalso approx (1.0e~6, #objVal qIpm, #objVal qAs)
        andalso #primalRes qIpm < 1.0e~6 andalso #dualRes qIpm < 1.0e~6)
      val () = check ("QP1 ADMM optimal & matches ActiveSet",
        (#status qAdmm = OptLp.Optimal orelse #status qAdmm = OptLp.Suboptimal)
        andalso approx (1.0e~5, #objVal qAdmm, #objVal qAs))

      (* Indefinite QP on box via ActiveSet:
         min -x0^2 + x1^2 - x0  s.t. 0 <= x0 <= 2, 0 <= x1 <= 2
         Exact optimum: x = [2, 0], obj = -4 + 0 - 2 = -6.0 *)
      val qpIndef : OptQp.problem = {
        sense = OptLp.Minimize,
        h = spMat (2, 2, [(0,0,~2.0),(1,1,2.0)]),
        c = vec [~1.0, 0.0],
        objOffset = 0.0,
        a = SparseMat.empty TensorDtype.f64 (0, 2),
        rowLower = vec [],
        rowUpper = vec [],
        colLower = vec [0.0, 0.0],
        colUpper = vec [2.0, 2.0]
      }
      val qInd = OptQp.solve (mkOpts OptQp.ActiveSet) qpIndef
      val () = check ("Indefinite QP ActiveSet optimal", #status qInd = OptLp.Optimal)
      val () = check ("Indefinite QP obj = -6.0, x = [2, 0]",
        approx (1.0e~8, #objVal qInd, ~6.0) andalso
        approx (1.0e~8, RealVector.sub (#x qInd, 0), 2.0) andalso
        approx (1.0e~8, RealVector.sub (#x qInd, 1), 0.0))

      (* Lawson-Hanson NNLS *)
      val aNnls = mat2 (4, 3, [1.0, 2.0, ~1.0,  2.0, 1.0, 1.0,  ~1.0, 3.0, 2.0,  0.0, 1.0, 3.0])
      val bNnls = vec [1.0, 4.0, 2.0, 3.0]
      val rNnls = OptQp.nnls {a = aNnls, b = bNnls, tol = NONE, maxIter = NONE, limits = NONE}
      val () = check ("NNLS optimal & non-negative",
        #status rNnls = OptLp.Optimal andalso
        RealVector.sub (#x rNnls, 0) >= ~1.0e~12 andalso
        RealVector.sub (#x rNnls, 1) >= ~1.0e~12 andalso
        RealVector.sub (#x rNnls, 2) >= ~1.0e~12)
      (* KKT: dual[j] >= -1e-8 and |x[j] * dual[j]| < 1e-8 *)
      val () = check ("NNLS KKT complementarity",
        let
          fun ok j =
            if j >= 3 then true
            else
              let val xj = RealVector.sub (#x rNnls, j)
                  val dj = RealVector.sub (#dual rNnls, j)
              in dj >= ~1.0e~8 andalso Real.abs (xj * dj) <= 1.0e~8 andalso ok (j + 1) end
        in ok 0 end)

      (* Stark-Parker BVLS *)
      val rBvls = OptQp.bvls {
        a = aNnls, b = bNnls,
        lower = vec [0.5, 0.0, ~1.0],
        upper = vec [1.2, 0.8, 1.0],
        tol = NONE, maxIter = NONE, limits = NONE
      }
      val () = check ("BVLS optimal & feasible",
        #status rBvls = OptLp.Optimal andalso
        RealVector.sub (#x rBvls, 0) >= 0.5 - 1.0e~9 andalso RealVector.sub (#x rBvls, 0) <= 1.2 + 1.0e~9 andalso
        RealVector.sub (#x rBvls, 1) >= ~1.0e~9 andalso RealVector.sub (#x rBvls, 1) <= 0.8 + 1.0e~9)

      (* Lawson-Hanson LSEI: min 0.5 ||I x - [3, 2, 1]||^2 s.t. x0 + x1 + x2 = 3, x0 >= 1.5, x2 >= 0.5 *)
      val rLsei = OptQp.lsei {
        c = Tensor.identity TensorDtype.f64 3,
        d = vec [3.0, 2.0, 1.0],
        e = mat2 (1, 3, [1.0, 1.0, 1.0]),
        f = vec [3.0],
        g = mat2 (2, 3, [1.0, 0.0, 0.0,  0.0, 0.0, 1.0]),
        h = vec [1.5, 0.5],
        tol = NONE, maxIter = NONE, limits = NONE
      }
      (* Unconstrained sum=3 projection of (3,2,1) is (2, 1, 0), so x2 >= 0.5 activates ->
         min (x0-3)^2 + (x1-2)^2 + (0.5-1)^2 s.t. x0 + x1 = 2.5 => x0 = 1.75, x1 = 0.75, x2 = 0.5! *)
      val () = check ("LSEI optimal", #status rLsei = OptLp.Optimal)
      val () = check ("LSEI exact x = [1.75, 0.75, 0.5]",
        approx (1.0e~7, RealVector.sub (#x rLsei, 0), 1.75) andalso
        approx (1.0e~7, RealVector.sub (#x rLsei, 1), 0.75) andalso
        approx (1.0e~7, RealVector.sub (#x rLsei, 2), 0.5))
    in
      ()
    end

  (* ================================================================
     4. OptSocp: Fermat-Weber, MEB, Portfolio SOCP/QCQP, Rotated SOC,
        Infeasible & Unbounded Certificates
     ================================================================ *)

  fun testSocp () : unit =
    let
      val inf = Real.posInf

      (* 4A. Fermat-Weber geometric median of {(0,0), (4,0), (0,4), (4,4)}:
         vars = (x, y, t0, t1, t2, t3), min t0 + t1 + t2 + t3
         s.t. (t_i, x - px_i, y - py_i) in Soc 3
         In G u + s = h (s = h - G u in Q_3):
           s_0 = t_i       => G_0 = -e_{2+i}, h_0 = 0
           s_1 = x - px_i  => G_1 = -e_0,     h_1 = -px_i
           s_2 = y - py_i  => G_2 = -e_1,     h_2 = -py_i *)
      val pts = [(0.0, 0.0), (4.0, 0.0), (0.0, 4.0), (4.0, 4.0)]
      val fwTrips =
        let
          fun go ([], _, acc) = acc
            | go ((px, py) :: rest, i, acc) =
                let val r = 3 * i
                in go (rest, i + 1, (r, 2 + i, ~1.0) :: (r + 1, 0, ~1.0) :: (r + 2, 1, ~1.0) :: acc) end
        in go (pts, 0, []) end
      val fwH = RealVector.fromList (List.concat (List.map (fn (px, py) => [0.0, ~px, ~py]) pts))
      val fwSol = OptSocp.solve OptSocp.defaultOptions {
        sense = OptLp.Minimize,
        c = vec [0.0, 0.0, 1.0, 1.0, 1.0, 1.0],
        objOffset = 0.0,
        a = NONE, b = NONE,
        g = spMat (12, 6, fwTrips),
        h = fwH,
        cones = [OptSocp.Soc 3, OptSocp.Soc 3, OptSocp.Soc 3, OptSocp.Soc 3]
      }
      val exactFw = 8.0 * Math.sqrt 2.0
      val () = check ("Fermat-Weber SOCP optimal", #status fwSol = OptLp.Optimal)
      val () = check ("Fermat-Weber center = (2, 2) & obj = 8*sqrt(2)",
        approx (1.0e~6, RealVector.sub (#x fwSol, 0), 2.0) andalso
        approx (1.0e~6, RealVector.sub (#x fwSol, 1), 2.0) andalso
        approx (1.0e~6, #objVal fwSol, exactFw))
      val () = check ("Fermat-Weber strong duality",
        approx (1.0e~6, #objVal fwSol, #dualObjVal fwSol) andalso #dualityGap fwSol < 1.0e~6)

      (* 4B. Minimum Enclosing Ball in R^3 of 5 unit-axis points: exact center (0,0,0), radius 1.0 *)
      val mebPts = [(1.0, 0.0, 0.0), (~1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, ~1.0, 0.0), (0.0, 0.0, 1.0)]
      val mebTrips =
        let
          fun go ([], _, acc) = acc
            | go (_ :: rest, i, acc) =
                let val r = 4 * i
                in go (rest, i + 1,
                  (r, 3, ~1.0) :: (r + 1, 0, ~1.0) :: (r + 2, 1, ~1.0) :: (r + 3, 2, ~1.0) :: acc) end
        in go (mebPts, 0, []) end
      val mebH = RealVector.fromList (List.concat (List.map (fn (px, py, pz) => [0.0, ~px, ~py, ~pz]) mebPts))
      val mebSol = OptSocp.solve OptSocp.defaultOptions {
        sense = OptLp.Minimize,
        c = vec [0.0, 0.0, 0.0, 1.0],
        objOffset = 0.0,
        a = NONE, b = NONE,
        g = spMat (20, 4, mebTrips),
        h = mebH,
        cones = [OptSocp.Soc 4, OptSocp.Soc 4, OptSocp.Soc 4, OptSocp.Soc 4, OptSocp.Soc 4]
      }
      val () = check ("MEB SOCP optimal & radius = 1.0",
        #status mebSol = OptLp.Optimal andalso approx (1.0e~6, #objVal mebSol, 1.0)
        andalso approx (1.0e~5, RealVector.sub (#x mebSol, 0), 0.0)
        andalso approx (1.0e~5, RealVector.sub (#x mebSol, 1), 0.0)
        andalso approx (1.0e~5, RealVector.sub (#x mebSol, 2), 0.0))

      (* 4C. Rotated SOC test: min t s.t. x >= 5, (t, 0.5, x - 2) in RotatedSoc 3 => t >= (x-2)^2 => t* = 9 *)
      val rotSol = OptSocp.solve OptSocp.defaultOptions {
        sense = OptLp.Minimize,
        c = vec [0.0, 1.0],
        objOffset = 0.0,
        a = NONE, b = NONE,
        g = spMat (4, 2, [(0, 0, ~1.0), (1, 1, ~1.0), (3, 0, ~1.0)]),
        h = vec [~5.0, 0.0, 0.5, ~2.0],
        cones = [OptSocp.NonNeg 1, OptSocp.RotatedSoc 3]
      }
      val () = check ("RotatedSOC optimal & t* = 9, x* = 5",
        #status rotSol = OptLp.Optimal andalso approx (1.0e~6, #objVal rotSol, 9.0)
        andalso approx (1.0e~6, RealVector.sub (#x rotSol, 0), 5.0))

      (* 4D. Portfolio Risk-Constrained SOCP cross-checked against QCQP lifting:
         max mu^T x  s.t.  sum x_i = 1, x >= 0,  ||diag(0.1, 0.2, 0.35) x||_2 <= 0.16 *)
      val mu = vec [0.06, 0.10, 0.16]
      val portSocp = OptSocp.solve OptSocp.defaultOptions {
        sense = OptLp.Maximize,
        c = mu,
        objOffset = 0.0,
        a = SOME (spMat (1, 3, [(0,0,1.0),(0,1,1.0),(0,2,1.0)])),
        b = SOME (vec [1.0]),
        g = spMat (7, 3, [(0,0,~1.0),(1,1,~1.0),(2,2,~1.0),
                          (4,0,~0.1),(5,1,~0.2),(6,2,~0.35)]),
        h = vec [0.0, 0.0, 0.0, 0.16, 0.0, 0.0, 0.0],
        cones = [OptSocp.NonNeg 3, OptSocp.Soc 4]
      }
      (* Equivalent QCQP: 0.5 x^T (2 * Sigma) x <= 0.16^2 *)
      val sigma2 = spMat (3, 3, [(0,0,0.02),(1,1,0.08),(2,2,0.245)])
      val portQcqp = OptSocp.solveQcqp OptSocp.defaultOptions {
        sense = OptLp.Maximize,
        p0 = NONE,
        c = mu,
        objOffset = 0.0,
        quadCons = [{p = sigma2, q = vec [0.0, 0.0, 0.0], r = ~(0.16 * 0.16)}],
        a = SOME (spMat (1, 3, [(0,0,1.0),(0,1,1.0),(0,2,1.0)])),
        rowLower = SOME (vec [1.0]),
        rowUpper = SOME (vec [1.0]),
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, inf]
      }
      val () = check ("Portfolio SOCP & QCQP both optimal and agree",
        #status portSocp = OptLp.Optimal andalso #status portQcqp = OptLp.Optimal
        andalso approx (1.0e~8, #objVal portSocp, #objVal portQcqp)
        andalso approx (1.0e~4, RealVector.sub (#x portSocp, 2), RealVector.sub (#x portQcqp, 2)))

      (* 4E. Infeasible SOCP certificate: ||x|| <= 1 and x0 >= 3 *)
      val socInf = OptSocp.solve OptSocp.defaultOptions {
        sense = OptLp.Minimize,
        c = vec [1.0, 0.0],
        objOffset = 0.0,
        a = NONE, b = NONE,
        g = spMat (4, 2, [(0,0,~1.0), (2,0,~1.0), (3,1,~1.0)]),
        h = vec [~3.0, 1.0, 0.0, 0.0],
        cones = [OptSocp.NonNeg 1, OptSocp.Soc 3]
      }
      val () = check ("Infeasible SOCP detected with certificate",
        #status socInf = OptLp.Infeasible andalso isSome (#infeasibleCert socInf))

      (* 4F. Unbounded SOCP certificate: min -x0 s.t. (x0, x1) in Soc 2 (x0 >= |x1|) *)
      val socUnb = OptSocp.solve OptSocp.defaultOptions {
        sense = OptLp.Minimize,
        c = vec [~1.0, 0.0],
        objOffset = 0.0,
        a = NONE, b = NONE,
        g = spMat (2, 2, [(0,0,~1.0), (1,1,~1.0)]),
        h = vec [0.0, 0.0],
        cones = [OptSocp.Soc 2]
      }
      val () = check ("Unbounded SOCP detected with certificate",
        #status socUnb = OptLp.Unbounded andalso isSome (#unboundedCert socUnb))
    in
      ()
    end

  (* ================================================================
     5. OptSdp: Goemans-Williamson Max-Cut C5, Lovasz Theta C5,
        Dual LMI Eigenvalue Minimization, and PENNON BMI-SDP
     ================================================================ *)

  fun testSdp () : unit =
    let
      (* 5A. Goemans-Williamson Max-Cut SDP on 5-cycle C5:
         min <-0.25 * L_C5, X>  s.t.  X_{ii} = 1 (i = 0..4),  X >= 0
         Exact analytic value: -(25 + 5*sqrt(5)) / 8 = -4.522542485937369 *)
      val negQuarterL = mat2 (5, 5, [
        ~0.5,  0.25, 0.0,  0.0,  0.25,
         0.25, ~0.5, 0.25, 0.0,  0.0,
         0.0,  0.25, ~0.5, 0.25, 0.0,
         0.0,  0.0,  0.25, ~0.5, 0.25,
         0.25, 0.0,  0.0,  0.25, ~0.5
      ])
      fun eii (n, i) =
        Tensor.fromRealVector ([n, n], RealVector.tabulate (n * n, fn idx =>
          if idx div n = i andalso idx mod n = i then 1.0 else 0.0))
      val gwProb : OptSdp.problem = {
        blockStruct = [OptSdp.PsdBlock 5],
        b = vec [1.0, 1.0, 1.0, 1.0, 1.0],
        cBlocks = [negQuarterL],
        aBlocks = List.tabulate (5, fn i => (i, 0, eii (5, i)))
      }
      val gwExact = ~((25.0 + 5.0 * Math.sqrt 5.0) / 8.0)
      val gwNt = OptSdp.solve OptSdp.defaultOptions gwProb
      val hkmOpts : OptSdp.options = {
        direction = OptSdp.Hkm, tolFeas = 1.0e~7, tolGap = 1.0e~7,
        maxIter = 100, initPenalty = 1.0, limits = OptLimits.default
      }
      val gwHkm = OptSdp.solve hkmOpts gwProb
      val () = check ("GW Max-Cut C5 NT optimal & exact -(25+5sqrt5)/8",
        #status gwNt = OptLp.Optimal andalso approx (1.0e~6, #primalObj gwNt, gwExact)
        andalso approx (1.0e~6, #dualObj gwNt, gwExact))
      val () = check ("GW Max-Cut C5 NT PSD certificates >= -1e-7",
        #minEigX gwNt >= ~1.0e~7 andalso #minEigZ gwNt >= ~1.0e~7)
      val () = check ("GW Max-Cut C5 HKM optimal & agrees",
        #status gwHkm = OptLp.Optimal andalso approx (1.0e~6, #primalObj gwHkm, gwExact)
        andalso #minEigX gwHkm >= ~1.0e~7 andalso #minEigZ gwHkm >= ~1.0e~7)

      (* 5B. Lovasz Theta SDP on C5: exact value sqrt(5) = 2.23606797749979
         min <-J, X>  s.t.  tr(X) = 1,  X_{i, (i+1) mod 5} = 0,  X >= 0 *)
      val negJ = Tensor.fromRealVector ([5, 5], RealVector.tabulate (25, fn _ => ~1.0))
      fun symEdge (i, j) =
        Tensor.fromRealVector ([5, 5], RealVector.tabulate (25, fn idx =>
          let val r = idx div 5
              val c = idx mod 5
          in if (r = i andalso c = j) orelse (r = j andalso c = i) then 1.0 else 0.0 end))
      val lovProb : OptSdp.problem = {
        blockStruct = [OptSdp.PsdBlock 5],
        b = vec [1.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        cBlocks = [negJ],
        aBlocks = (0, 0, Tensor.identity TensorDtype.f64 5)
                  :: List.tabulate (5, fn i => (i + 1, 0, symEdge (i, (i + 1) mod 5)))
      }
      val lovSol = OptSdp.solve OptSdp.defaultOptions lovProb
      val () = check ("Lovasz theta C5 optimal & = sqrt(5)",
        #status lovSol = OptLp.Optimal
        andalso approx (1.0e~6, ~(#primalObj lovSol), Math.sqrt 5.0)
        andalso approx (1.0e~6, ~(#dualObj lovSol), Math.sqrt 5.0)
        andalso #minEigX lovSol >= ~1.0e~7 andalso #minEigZ lovSol >= ~1.0e~7)

      (* 5C. Dual LMI-SDP eigenvalue minimization:
         min t  s.t.  t*I - (A0 + x*A1) >= 0,  A0 = [[2,1],[1,0]], A1 = [[0,1],[1,2]]
         Exact analytic solution: x* = -1.0, t* = 2.0 *)
      val lmiSol = OptSdp.solveLmi OptSdp.defaultOptions {
        sense = OptLp.Minimize,
        c = vec [1.0, 0.0], (* vars: [t, x] *)
        objOffset = 0.0,
        lmis = [{
          dim = 2,
          f0 = mat2 (2, 2, [~2.0, ~1.0, ~1.0, 0.0]),
          fi = [(0, mat2 (2, 2, [1.0, 0.0, 0.0, 1.0])),
                (1, mat2 (2, 2, [0.0, ~1.0, ~1.0, ~2.0]))]
        }],
        a = NONE, rowLower = NONE, rowUpper = NONE,
        colLower = vec [~10.0, ~10.0],
        colUpper = vec [10.0, 10.0]
      }
      val () = check ("LMI eigenvalue minimization optimal, t*=2, x*=-1",
        #status lmiSol = OptLp.Optimal
        andalso approx (1.0e~7, #objVal lmiSol, 2.0)
        andalso approx (1.0e~4, RealVector.sub (#x lmiSol, 1), ~1.0)
        andalso #minEig lmiSol >= ~1.0e~6)

      (* 5D. Genuine BMI-SDP via PENNON:
         min x0 + 4 x1  s.t.  G(x) = [[x0*x1 - 1, 0], [0, x0 + x1 - 2]] >= 0,  x0, x1 >= 0.2
         Exact unique optimum: x0 = 2.0, x1 = 0.5, obj = 4.0 *)
      val bmiOpts : OptSdp.options = {
        direction = OptSdp.NesterovTodd, tolFeas = 1.0e~5, tolGap = 1.0e~5,
        maxIter = 80, initPenalty = 1.0, limits = OptLimits.default
      }
      val bmiSol = OptSdp.solveBmi bmiOpts {
        sense = OptLp.Minimize,
        h = NONE,
        c = vec [1.0, 4.0],
        objOffset = 0.0,
        bmis = [{
          dim = 2,
          f0 = mat2 (2, 2, [~1.0, 0.0, 0.0, ~2.0]),
          fi = [(0, mat2 (2, 2, [0.0, 0.0, 0.0, 1.0])),
                (1, mat2 (2, 2, [0.0, 0.0, 0.0, 1.0]))],
          bij = [(0, 1, mat2 (2, 2, [1.0, 0.0, 0.0, 0.0]))]
        }],
        a = NONE, rowLower = NONE, rowUpper = NONE,
        colLower = vec [0.2, 0.2],
        colUpper = vec [10.0, 10.0],
        x0 = SOME (vec [2.5, 1.5])
      }
      val () = check ("PENNON BMI-SDP optimal & exact obj=4, x=(2, 0.5)",
        (#status bmiSol = OptLp.Optimal orelse #status bmiSol = OptLp.Suboptimal)
        andalso approx (1.0e~3, #objVal bmiSol, 4.0)
        andalso approx (1.0e~2, RealVector.sub (#x bmiSol, 0), 2.0)
        andalso approx (1.0e~2, RealVector.sub (#x bmiSol, 1), 0.5)
        andalso #minEig bmiSol >= ~1.0e~4)
    in
      ()
    end

  (* ================================================================
     6. Immutable OptModel, OptCodec (MPS/QPS/SDPA/Binary) & OptIo
     ================================================================ *)

  fun testModelCodecIo () : unit =
    let
      val inf = Real.posInf
      val ninf = Real.negInf

      (* Immutable branching check: adding a constraint to m1 leaves m1 untouched *)
      val m0 = OptModel.withName ("prod_demo", OptModel.setSense (OptLp.Maximize, OptModel.empty ()))
      val m1 = OptModel.addVars {count = 2, names = SOME ["X1", "X2"], lower = 0.0, upper = inf, kind = OptModel.Continuous} m0
      val m2 = OptModel.setLinObj {coeffs = vec [3.0, 2.0], offset = 0.0} m1
      val m3 = OptModel.addLinCon {name = "C1", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 100.0} m2
      val mLp = OptModel.addLinCon {name = "C2", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 80.0} m3
      val mExtra = OptModel.addLinCon {name = "C3", coeffs = [(0, 1.0)], lower = ninf, upper = 10.0} mLp

      val () = check ("OptModel immutability preserved",
        #numLinCons (OptModel.summary mLp) = 2 andalso #numLinCons (OptModel.summary mExtra) = 3)
      val () = check ("OptModel classifies LP", OptModel.classify mLp = OptModel.ClassLp)
      val solLp = OptModel.solveConic mLp
      val solExtra = OptModel.solveConic mExtra
      val () = check ("OptModel solveConic LP = 180",
        #status solLp = OptLp.Optimal andalso approx (1.0e~7, #objVal solLp, 180.0))
      val () = check ("OptModel branched solveConic = 170",
        #status solExtra = OptLp.Optimal andalso approx (1.0e~7, #objVal solExtra, 170.0))

      (* MPS round-trip via OptCodec *)
      val mpsText = OptCodec.formatMps mLp
      val mLpParsed = OptCodec.parseMps OptLimits.default mpsText
      val solParsed = OptModel.solveConic mLpParsed
      val () = check ("MPS format/parse round-trip solves to 180",
        #status solParsed = OptLp.Optimal andalso approx (1.0e~7, #objVal solParsed, 180.0))

      (* Fixed-format MPS with RANGES, INTORG/INTEND markers, FR & BV bounds *)
      val fixedMps =
        "NAME          MILPTEST\n" ^
        "ROWS\n" ^
        " N  OBJ\n" ^
        " L  R1\n" ^
        "COLUMNS\n" ^
        "    X0        OBJ       -2.0          R1        1.0\n" ^
        "    M001      'MARKER'                 'INTORG'\n" ^
        "    Y0        OBJ       -3.0          R1        2.0\n" ^
        "    M002      'MARKER'                 'INTEND'\n" ^
        "RHS\n" ^
        "    RHS1      R1        5.0\n" ^
        "RANGES\n" ^
        "    RNG1      R1        4.0\n" ^
        "BOUNDS\n" ^
        " FR BND1      X0\n" ^
        " BV BND1      Y0\n" ^
        "ENDATA\n"
      val mMilp = OptCodec.parseMps OptLimits.default fixedMps
      val sumMilp = OptModel.summary mMilp
      val () = check ("Fixed-format MPS parses MILP with Binary & RANGES",
        #problemClass sumMilp = OptModel.ClassMilp andalso #numVars sumMilp = 2
        andalso #numBinVars sumMilp = 1)

      (* OptModel.solveConic for ClassSocp, ClassQcqp, and ClassBmiSdp *)
      val mSoc =
        OptModel.addSocCon {
          name = "BALL", kind = OptModel.StandardSoc,
          a = spMat (3, 2, [(1, 0, 1.0), (2, 1, 1.0)]),
          b = vec [1.0, 0.0, 0.0]
        } (OptModel.setLinObj {coeffs = vec [~3.0, ~4.0], offset = 0.0}
            (OptModel.addVars {count = 2, names = NONE, lower = ninf, upper = inf, kind = OptModel.Continuous}
              (OptModel.empty ())))
      val () = check ("OptModel classifies SOCP", OptModel.classify mSoc = OptModel.ClassSocp)
      val solSoc = OptModel.solveConic mSoc
      (* min -3 x0 - 4 x1 s.t. ||x|| <= 1  =>  -5.0 at (0.6, 0.8) *)
      val () = check ("OptModel solveConic SOCP = -5.0",
        #status solSoc = OptLp.Optimal andalso approx (1.0e~6, #objVal solSoc, ~5.0))

      val mQcqp =
        OptModel.addQuadCon {
          name = "DISK", q = spMat (2, 2, [(0, 0, 2.0), (1, 1, 2.0)]),
          lin = [], lower = ninf, upper = 1.0
        } (OptModel.setLinObj {coeffs = vec [~3.0, ~4.0], offset = 0.0}
            (OptModel.addVars {count = 2, names = NONE, lower = ninf, upper = inf, kind = OptModel.Continuous}
              (OptModel.empty ())))
      val () = check ("OptModel classifies QCQP", OptModel.classify mQcqp = OptModel.ClassQcqp)
      val solQcqp = OptModel.solveConic mQcqp
      val () = check ("OptModel solveConic QCQP = -5.0",
        #status solQcqp = OptLp.Optimal andalso approx (1.0e~6, #objVal solQcqp, ~5.0))

      val mBmi =
        OptModel.setOption ("tolFeas", OptModel.OptReal 1.0e~5)
          (OptModel.addSdpCon {
            name = "BMI0", dim = 2,
            f0 = mat2 (2, 2, [~1.0, 0.0, 0.0, ~2.0]),
            fi = [(0, mat2 (2, 2, [0.0, 0.0, 0.0, 1.0])), (1, mat2 (2, 2, [0.0, 0.0, 0.0, 1.0]))],
            bij = [(0, 1, mat2 (2, 2, [1.0, 0.0, 0.0, 0.0]))]
          } (OptModel.setLinObj {coeffs = vec [1.0, 4.0], offset = 0.0}
              (OptModel.addVars {count = 2, names = NONE, lower = 0.2, upper = 10.0, kind = OptModel.Continuous}
                (OptModel.empty ()))))
      val () = check ("OptModel classifies BMI-SDP", OptModel.classify mBmi = OptModel.ClassBmiSdp)
      val solBmiM = OptModel.solveConic mBmi
      val () = check ("OptModel solveConic BMI-SDP = 4.0",
        (#status solBmiM = OptLp.Optimal orelse #status solBmiM = OptLp.Suboptimal)
        andalso approx (1.0e~2, #objVal solBmiM, 4.0))

      (* QPS round-trip via OptCodec *)
      val mQp0 = OptModel.withName ("qp_demo", OptModel.empty ())
      val mQp1 = OptModel.addVars {count = 2, names = SOME ["Y1", "Y2"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous} mQp0
      val mQp2 = OptModel.setLinObj {coeffs = vec [~4.0, ~6.0], offset = 0.0} mQp1
      val mQp3 = OptModel.setQuadObj (spMat (2, 2, [(0,0,2.0),(0,1,0.5),(1,0,0.5),(1,1,4.0)])) mQp2
      val mQp = OptModel.addLinCon {name = "SUM", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 3.0} mQp3
      val () = check ("OptModel classifies QP", OptModel.classify mQp = OptModel.ClassQp)
      val qpsText = OptCodec.formatQps mQp
      val mQpParsed = OptCodec.parseQps OptLimits.default qpsText
      val solQp1 = OptModel.solveConic mQp
      val solQp2 = OptModel.solveConic mQpParsed
      val () = check ("QPS round-trip solves identically",
        #status solQp1 = OptLp.Optimal andalso #status solQp2 = OptLp.Optimal
        andalso approx (1.0e~7, #objVal solQp1, #objVal solQp2))

      (* SDPA round-trip via OptCodec *)
      val sdpaSample =
        "\" Simple 2x2 SDP\n" ^
        "2\n" ^
        "1\n" ^
        "2\n" ^
        "1.0 1.0\n" ^
        "0 1 1 1 1.0\n" ^
        "0 1 1 2 0.5\n" ^
        "0 1 2 2 2.0\n" ^
        "1 1 1 1 1.0\n" ^
        "2 1 2 2 1.0\n"
      val sdpParsed = OptCodec.parseSdpa OptLimits.default sdpaSample
      val sdpText2 = OptCodec.formatSdpa sdpParsed
      val sdpParsed2 = OptCodec.parseSdpa OptLimits.default sdpText2
      val sdpSol1 = OptSdp.solve OptSdp.defaultOptions sdpParsed
      val sdpSol2 = OptSdp.solve OptSdp.defaultOptions sdpParsed2
      val () = check ("SDPA parse/format round-trip solves identically",
        #status sdpSol1 = OptLp.Optimal andalso #status sdpSol2 = OptLp.Optimal
        andalso approx (1.0e~6, #primalObj sdpSol1, #primalObj sdpSol2))

      (* Binary OptModel snapshot round-trip including SOC, SDP, and options *)
      val mSdp =
        OptModel.setOption ("tolFeas", OptModel.OptReal 1.0e~7)
          (OptModel.addSdpCon {
            name = "LMI0", dim = 2,
            f0 = mat2 (2, 2, [~2.0, ~1.0, ~1.0, 0.0]),
            fi = [(0, mat2 (2, 2, [1.0, 0.0, 0.0, 1.0])),
                  (1, mat2 (2, 2, [0.0, ~1.0, ~1.0, ~2.0]))],
            bij = []
          } (OptModel.setLinObj {coeffs = vec [1.0, 0.0], offset = 0.0}
              (OptModel.addVars {count = 2, names = SOME ["T", "X"], lower = ~10.0, upper = 10.0, kind = OptModel.Continuous}
                (OptModel.withName ("lmi_snap", OptModel.empty ())))))
      val binBytes = OptCodec.encodeBinary mSdp
      val mSdpDec = OptCodec.decodeBinary OptLimits.default binBytes
      val solSdpDec = OptModel.solveConic mSdpDec
      val () = check ("Binary snapshot round-trip solves LMI to t*=2.0",
        #status solSdpDec = OptLp.Optimal andalso approx (1.0e~5, #objVal solSdpDec, 2.0))

      (* OptIo plain & .gz file round-trip *)
      val tmpDir = "/tmp/rune-opt-io-test"
      val () = FileIo.mkdirs tmpDir
      val pMps = tmpDir ^ "/prod.mps.gz"
      val pQps = tmpDir ^ "/qp.qps.gz"
      val pSdpa = tmpDir ^ "/sdp.dat-s.gz"
      val pBin = tmpDir ^ "/model.ropt.gz"
      val () = OptIo.writeMps {compress = true} (pMps, mLp)
      val () = OptIo.writeQps {compress = true} (pQps, mQp)
      val () = OptIo.writeSdpa {compress = true} (pSdpa, sdpParsed)
      val () = OptIo.writeBinary {compress = true} (pBin, mSdp)
      val mMpsIo = OptIo.readAuto OptLimits.default pMps
      val mQpsIo = OptIo.readAuto OptLimits.default pQps
      val sdpIo = OptIo.readSdpa OptLimits.default pSdpa
      val mBinIo = OptIo.readAuto OptLimits.default pBin
      val () = check ("OptIo .mps.gz readAuto matches 180",
        approx (1.0e~7, #objVal (OptModel.solveConic mMpsIo), 180.0))
      val () = check ("OptIo .qps.gz readAuto matches QP",
        approx (1.0e~7, #objVal (OptModel.solveConic mQpsIo), #objVal solQp1))
      val () = check ("OptIo .dat-s.gz readSdpa matches SDP",
        approx (1.0e~6, #primalObj (OptSdp.solve OptSdp.defaultOptions sdpIo), #primalObj sdpSol1))
      val () = check ("OptIo .ropt.gz readAuto matches LMI",
        approx (1.0e~5, #objVal (OptModel.solveConic mBinIo), 2.0))

      (* OptIo maxBytes bomb guard *)
      val tinyLim : OptLimits.t = {
        maxVars = 10, maxCons = 10, maxNnz = 50, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 100, maxBbNodes = 10,
        maxBytes = IntInf.fromInt 16
      }
      val () = expectsCode ("OptIo rejects file exceeding maxBytes", OptError.LimitExceeded,
        fn () => OptIo.readMps tinyLim pMps)
      val () = check ("OptIo rejects file exceeding maxBytes", true)
      val () = FileIo.removeTree tmpDir
    in
      ()
    end

  (* ================================================================
     7. 16 MiB Fixed-Heap Bomb & Guardrail Verification
     ================================================================ *)

  fun testBombs () : unit =
    let
      val strict = OptLimits.strict
      val () = expectsCode ("OptLimits rejects non-positive maxVars", OptError.LimitExceeded,
        fn () => OptLimits.validate {
          maxVars = 0, maxCons = 10, maxNnz = 10, maxSdpDim = 4,
          maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10, maxBytes = IntInf.fromInt 100
        })
      val () = expectsCode ("OptModel rejects exceeding maxVars under strict limits", OptError.LimitExceeded,
        fn () => OptModel.addVars {
          count = #maxVars strict + 1, names = NONE, lower = 0.0, upper = 1.0, kind = OptModel.Continuous
        } (OptModel.withLimits (strict, OptModel.empty ())))
      val () = expectsCode ("OptCodec rejects oversized MPS string exceeding maxBytes", OptError.LimitExceeded,
        fn () => OptCodec.parseMps {
          maxVars = 10, maxCons = 10, maxNnz = 10, maxSdpDim = 4,
          maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10, maxBytes = IntInf.fromInt 20
        } "NAME BIG\nROWS\n N OBJ\nENDATA\n")
      val () = expectsCode ("OptCodec rejects corrupt binary magic", OptError.CodecError,
        fn () => OptCodec.decodeBinary strict (Byte.stringToBytes "BADMAGIC1234"))
      val () = expectsCode ("OptLp rejects NaN objective coefficient", OptError.NonFiniteInput,
        fn () => OptLp.solve OptLp.defaultOptions {
          sense = OptLp.Minimize,
          c = vec [0.0 / 0.0],
          objOffset = 0.0,
          a = SparseMat.empty TensorDtype.f64 (0, 1),
          rowLower = vec [], rowUpper = vec [],
          colLower = vec [0.0], colUpper = vec [1.0]
        })
      val () = expectsCode ("OptSocp.solveQcqp rejects non-convex quadratic constraint", OptError.NonConvexProblem,
        fn () => OptSocp.solveQcqp OptSocp.defaultOptions {
          sense = OptLp.Minimize,
          p0 = NONE,
          c = vec [1.0, 1.0],
          objOffset = 0.0,
          quadCons = [{p = spMat (2, 2, [(0,0,~2.0),(1,1,1.0)]), q = vec [0.0, 0.0], r = ~1.0}],
          a = NONE, rowLower = NONE, rowUpper = NONE,
          colLower = vec [0.0, 0.0], colUpper = vec [5.0, 5.0]
        })
      val () = expectsCode ("OptModel.solveConic rejects MILP with UnsupportedProblemClass", OptError.UnsupportedProblemClass,
        fn () =>
          let
            val m = OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 1.0, kind = OptModel.Binary}
                      (OptModel.empty ())
          in OptModel.solveConic m end)
    in
      ()
    end

  val tests =
    Test.describe "math/opt (conic + core)"
      [Test.it "opt-autograd" testAutograd,
       Test.it "opt-lp" testLp,
       Test.it "opt-qp" testQp,
       Test.it "opt-socp" testSocp,
       Test.it "opt-sdp" testSdp,
       Test.it "opt-model-codec-io" testModelCodecIo,
       Test.it "opt-bombs-guardrails" testBombs]
end

structure OptConicTestMain =
  Main (struct val name = "math/opt" val tests = OptConicTest.tests end)
val () = OptConicTestMain.main ()
