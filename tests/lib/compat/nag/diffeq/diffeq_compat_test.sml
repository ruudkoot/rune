(* libraries: test/unit math/float tensor sparse math/diffeq compat/nag/diffeq *)
(* End-to-end acceptance suite exercising ALL 18 NAG Mark 31.1 Chapter D02
   routines and ALL 5 Chapter D05 routines together with every descriptive
   `nag_ode_*` and `nag_inteq_*` long-name alias in `lib/compat/nag/diffeq`. *)
structure NagDiffEqCompatTest =
struct
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun lastY ys = Vector.sub (ys, Vector.length ys - 1)

  fun testNagD02 () : unit =
    let
      (* d02pv / d02pe + long aliases *)
      val rkOpts = NagD02.d02pv {method = Ivp.DOP853, rtol = 1.0e~9, atol = 1.0e~12, initialStep = NONE, maxStep = NONE}
      val rkOptsA = NagD02.nag_ode_ivp_rk_setup {method = Ivp.DOP853, rtol = 1.0e~9, atol = 1.0e~12, initialStep = NONE, maxStep = NONE}
      fun expRhs (_, y) = RealVector.fromList [~(RealVector.sub (y, 0))]
      val sPe = NagD02.d02pe rkOpts {rhs = expRhs, t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0], events = []}
      val sPeA = NagD02.nag_ode_ivp_rk_range rkOptsA {rhs = expRhs, t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0], events = []}
      val () = check ("D02 d02pv/d02pe & aliases match exp(-1)",
        approx (1.0e~9, RealVector.sub (lastY (#ys sPe), 0), Math.exp ~1.0)
        andalso approx (1.0e~13, RealVector.sub (lastY (#ys sPe), 0), RealVector.sub (lastY (#ys sPeA), 0)))

      (* d02cj / d02qf + aliases (Adams with root stopping) *)
      val sCj = NagD02.d02cj {
        rhs = expRhs, t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [1.0], tol = 1.0e~8,
        event = SOME (fn (_, y) => RealVector.sub (y, 0) - 0.5)
      }
      val sCjA = NagD02.nag_ode_ivp_adams_roots {
        rhs = expRhs, t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [1.0], tol = 1.0e~8,
        event = SOME (fn (_, y) => RealVector.sub (y, 0) - 0.5)
      }
      val () = check ("D02 d02cj & alias stop at exp(-t)=0.5 (t = ln 2)",
        approx (1.0e~7, #tEnd sCj, Math.ln 2.0)
        andalso approx (1.0e~12, #tEnd sCj, #tEnd sCjA))

      val sQf = NagD02.d02qf {
        rhs = expRhs, t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0],
        rtol = 1.0e~8, atol = 1.0e~11, events = []
      }
      val sQfA = NagD02.nag_ode_ivp_adams_gen {
        rhs = expRhs, t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0],
        rtol = 1.0e~8, atol = 1.0e~11, events = []
      }
      val () = check ("D02 d02qf & alias match exp(-1)",
        approx (1.0e~7, RealVector.sub (lastY (#ys sQf), 0), Math.exp ~1.0)
        andalso approx (1.0e~12, RealVector.sub (lastY (#ys sQf), 0), RealVector.sub (lastY (#ys sQfA), 0)))

      (* d02ej + alias (Stiff BDF with root stopping) *)
      val sEj = NagD02.d02ej {
        rhs = fn (_, y) => RealVector.fromList [~100.0 * (RealVector.sub (y, 0) - 0.2)],
        jacobian = SOME (fn _ => Tensor.fromList TensorDtype.f64 ([1, 1], [~100.0])),
        t0 = 0.0, t1 = 2.0, y0 = RealVector.fromList [1.0], tol = 1.0e~7,
        event = SOME (fn (_, y) => RealVector.sub (y, 0) - 0.6)
      }
      val sEjA = NagD02.nag_ode_ivp_bdf_roots {
        rhs = fn (_, y) => RealVector.fromList [~100.0 * (RealVector.sub (y, 0) - 0.2)],
        jacobian = SOME (fn _ => Tensor.fromList TensorDtype.f64 ([1, 1], [~100.0])),
        t0 = 0.0, t1 = 2.0, y0 = RealVector.fromList [1.0], tol = 1.0e~7,
        event = SOME (fn (_, y) => RealVector.sub (y, 0) - 0.6)
      }
      val () = check ("D02 d02ej & alias stiff BDF root at t = ln(2)/100",
        approx (1.0e~5, #tEnd sEj, Math.ln 2.0 / 100.0)
        andalso approx (1.0e~12, #tEnd sEj, #tEnd sEjA))

      (* d02mv / d02nb / d02nc / d02ne + aliases (DASSL dense, banded, sparse) *)
      val mvOpts = NagD02.d02mv {rtol = 1.0e~6, atol = 1.0e~9, maxOrder = SOME 5, initialStep = SOME 1.0e~3, maxStep = NONE}
      val mvOptsA = NagD02.nag_ode_ivp_stiff_dassl_setup {rtol = 1.0e~6, atol = 1.0e~9, maxOrder = SOME 5, initialStep = SOME 1.0e~3, maxStep = NONE}
      fun linDaeRes (_, y, yp) =
        RealVector.fromList [
          RealVector.sub (yp, 0) + 10.0 * RealVector.sub (y, 0) - RealVector.sub (y, 1),
          RealVector.sub (y, 0) + RealVector.sub (y, 1) - 1.0
        ]
      val vks = SOME (Vector.fromList [Dae.Differential, Dae.Algebraic])
      val sNb = NagD02.d02nb mvOpts {
        residual = linDaeRes, jacobian = NONE, t0 = 0.0, t1 = 0.5,
        y0 = RealVector.fromList [1.0, 0.0], yp0 = RealVector.fromList [~10.0, 10.0], varKinds = vks
      }
      val sNbA = NagD02.nag_ode_ivp_stiff_full_jac mvOptsA {
        residual = linDaeRes, jacobian = NONE, t0 = 0.0, t1 = 0.5,
        y0 = RealVector.fromList [1.0, 0.0], yp0 = RealVector.fromList [~10.0, 10.0], varKinds = vks
      }
      val sNc = NagD02.d02nc mvOpts {
        residual = linDaeRes, ml = 1, mu = 1, t0 = 0.0, t1 = 0.5,
        y0 = RealVector.fromList [1.0, 0.0], yp0 = RealVector.fromList [~10.0, 10.0], varKinds = vks
      }
      val sNcA = NagD02.nag_ode_ivp_stiff_band_jac mvOpts {
        residual = linDaeRes, ml = 1, mu = 1, t0 = 0.0, t1 = 0.5,
        y0 = RealVector.fromList [1.0, 0.0], yp0 = RealVector.fromList [~10.0, 10.0], varKinds = vks
      }
      val pat2 = SparseMat.fromTriplets TensorDtype.bool {
        rows = 2, cols = 2, entries = [(0, 0, true), (0, 1, true), (1, 0, true), (1, 1, true)]
      }
      val sNe = NagD02.d02ne mvOpts {
        residual = linDaeRes, pattern = SOME pat2, jacobian = NONE, t0 = 0.0, t1 = 0.5,
        y0 = RealVector.fromList [1.0, 0.0], yp0 = RealVector.fromList [~10.0, 10.0], varKinds = vks
      }
      val sNeA = NagD02.nag_ode_ivp_stiff_spar_jac mvOpts {
        residual = linDaeRes, pattern = SOME pat2, jacobian = NONE, t0 = 0.0, t1 = 0.5,
        y0 = RealVector.fromList [1.0, 0.0], yp0 = RealVector.fromList [~10.0, 10.0], varKinds = vks
      }
      (* Exact solution: y0' + 11 y0 = 1, y0(0) = 1 => y0(t) = (1 + 10 exp(-11 t))/11 *)
      val exDae = (1.0 + 10.0 * Math.exp (~5.5)) / 11.0
      val () = check ("D02 d02mv/nb/nc/ne & aliases match exact DAE solution",
        approx (1.0e~4, RealVector.sub (lastY (#ys sNb), 0), exDae)
        andalso approx (1.0e~12, RealVector.sub (lastY (#ys sNb), 0), RealVector.sub (lastY (#ys sNbA), 0))
        andalso approx (1.0e~4, RealVector.sub (lastY (#ys sNc), 0), exDae)
        andalso approx (1.0e~12, RealVector.sub (lastY (#ys sNc), 0), RealVector.sub (lastY (#ys sNcA), 0))
        andalso approx (1.0e~4, RealVector.sub (lastY (#ys sNe), 0), exDae)
        andalso approx (1.0e~12, RealVector.sub (lastY (#ys sNe), 0), RealVector.sub (lastY (#ys sNeA), 0)))

      (* d02ga / d02gb / d02ha / d02tv / d02tk / d02tz + aliases *)
      val xs = RealVector.tabulate (9, fn i => Real.fromInt i / 8.0)
      val yZero = Vector.tabulate (9, fn _ => RealVector.fromList [0.0, 0.0])
      (* y'' = y, y(0) = 0, y(1) = sinh(1) => y(x) = sinh(x) *)
      val sGa = NagD02.d02ga {
        rhs = fn (_, y) => RealVector.fromList [RealVector.sub (y, 1), RealVector.sub (y, 0)],
        bc = fn (ya, yb) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - Math.sinh 1.0],
        xs = xs, yInit = yZero, tol = 1.0e~7
      }
      val sGaA = NagD02.nag_ode_bvp_fd_nonlin_fixedbc {
        rhs = fn (_, y) => RealVector.fromList [RealVector.sub (y, 1), RealVector.sub (y, 0)],
        bc = fn (ya, yb) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - Math.sinh 1.0],
        xs = xs, yInit = yZero, tol = 1.0e~7
      }
      val sGb = NagD02.d02gb {
        coeffC = fn _ => Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 1.0, 1.0, 0.0]),
        forcingD = fn _ => RealVector.fromList [0.0, 0.0],
        bcA = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 0.0, 0.0]),
        bcB = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 0.0, 1.0, 0.0]),
        gamma = RealVector.fromList [0.0, Math.sinh 1.0],
        xs = xs, tol = 1.0e~7
      }
      val sGbA = NagD02.nag_ode_bvp_fd_lin_gen {
        coeffC = fn _ => Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 1.0, 1.0, 0.0]),
        forcingD = fn _ => RealVector.fromList [0.0, 0.0],
        bcA = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 0.0, 0.0]),
        bcB = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 0.0, 1.0, 0.0]),
        gamma = RealVector.fromList [0.0, Math.sinh 1.0],
        xs = xs, tol = 1.0e~7
      }
      val sHa = NagD02.d02ha {
        rhs = fn (_, y, _) => RealVector.fromList [RealVector.sub (y, 1), RealVector.sub (y, 0)],
        bc = fn (ya, yb, _) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - Math.sinh 1.0],
        xs = RealVector.fromList [0.0, 1.0],
        yInit = Vector.fromList [RealVector.fromList [0.0, 0.8], RealVector.fromList [1.1, 1.5]],
        pInit = RealVector.fromList [], tol = 1.0e~8
      }
      val sHaA = NagD02.nag_ode_bvp_shoot_bval {
        rhs = fn (_, y, _) => RealVector.fromList [RealVector.sub (y, 1), RealVector.sub (y, 0)],
        bc = fn (ya, yb, _) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - Math.sinh 1.0],
        xs = RealVector.fromList [0.0, 1.0],
        yInit = Vector.fromList [RealVector.fromList [0.0, 0.8], RealVector.fromList [1.1, 1.5]],
        pInit = RealVector.fromList [], tol = 1.0e~8
      }
      val tvOpts = NagD02.d02tv {order = Bvp.Order4, tol = 1.0e~7, maxMeshNodes = 200}
      val tvOptsA = NagD02.nag_ode_bvp_coll_nlin_setup {order = Bvp.Order4, tol = 1.0e~7, maxMeshNodes = 200}
      val sTk = NagD02.d02tk tvOpts {
        rhs = fn (_, y, _) => RealVector.fromList [RealVector.sub (y, 1), RealVector.sub (y, 0)],
        bc = fn (ya, yb, _) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - Math.sinh 1.0],
        xs = xs, yInit = yZero, pInit = RealVector.fromList []
      }
      val sTkA = NagD02.nag_ode_bvp_coll_nlin_solve tvOptsA {
        rhs = fn (_, y, _) => RealVector.fromList [RealVector.sub (y, 1), RealVector.sub (y, 0)],
        bc = fn (ya, yb, _) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - Math.sinh 1.0],
        xs = xs, yInit = yZero, pInit = RealVector.fromList []
      }
      val tz = NagD02.d02tz (sTk, 0.5)
      val tzA = NagD02.nag_ode_bvp_coll_nlin_interp (sTkA, 0.5)
      val () = check ("D02 d02ga/gb/ha/tv/tk/tz & aliases match sinh(0.5), cosh(0.5)",
        approx (1.0e~6, RealVector.sub (#eval sGa 0.5, 0), Math.sinh 0.5)
        andalso approx (1.0e~12, RealVector.sub (#eval sGa 0.5, 0), RealVector.sub (#eval sGaA 0.5, 0))
        andalso approx (1.0e~6, RealVector.sub (#eval sGb 0.5, 0), Math.sinh 0.5)
        andalso approx (1.0e~12, RealVector.sub (#eval sGb 0.5, 0), RealVector.sub (#eval sGbA 0.5, 0))
        andalso approx (1.0e~7, RealVector.sub (#eval sHa 0.5, 0), Math.sinh 0.5)
        andalso approx (1.0e~12, RealVector.sub (#eval sHa 0.5, 0), RealVector.sub (#eval sHaA 0.5, 0))
        andalso approx (1.0e~7, RealVector.sub (#y tz, 0), Math.sinh 0.5)
        andalso approx (1.0e~7, RealVector.sub (#yp tz, 0), Math.cosh 0.5)
        andalso approx (1.0e~12, RealVector.sub (#y tz, 0), RealVector.sub (#y tzA, 0)))

      (* d02ka / d02kd / d02ke + aliases *)
      val rKa = NagD02.d02ka {
        p = fn _ => 1.0, q = fn _ => 0.0, w = fn _ => 1.0,
        a = 0.0, b = Math.pi, alphaA = 1.0, betaA = 0.0, alphaB = 1.0, betaB = 0.0,
        k = 2, tol = 1.0e~7
      }
      val rKaA = NagD02.nag_ode_sl2_reg_finite {
        p = fn _ => 1.0, q = fn _ => 0.0, w = fn _ => 1.0,
        a = 0.0, b = Math.pi, alphaA = 1.0, betaA = 0.0, alphaB = 1.0, betaB = 0.0,
        k = 2, tol = 1.0e~7
      }
      val slProb : SturmLiouville.problem = {
        p = fn _ => 1.0, q = fn x => x * x, w = fn _ => 1.0,
        a = SturmLiouville.NegInf, b = SturmLiouville.PosInf,
        bcA = SturmLiouville.SingularAuto, bcB = SturmLiouville.SingularAuto
      }
      val rKd = NagD02.d02kd {problem = slProb, k = 1, tol = 1.0e~6, splitPoint = SOME 0.0}
      val rKdA = NagD02.nag_ode_sl2_brk_finite {problem = slProb, k = 1, tol = 1.0e~6, splitPoint = SOME 0.0}
      val rKe = NagD02.d02ke {problem = slProb, k = 0, tol = 1.0e~6, splitPoint = SOME 0.0, outputNodes = 81}
      val rKeA = NagD02.nag_ode_sl2_brk_finite_ef {problem = slProb, k = 0, tol = 1.0e~6, splitPoint = SOME 0.0, outputNodes = 81}
      val () = check ("D02 d02ka/kd/ke & aliases match exact spectra",
        approx (1.0e~6, #lambda rKa, 9.0)
        andalso approx (1.0e~12, #lambda rKa, #lambda rKaA)
        andalso approx (1.0e~5, #lambda rKd, 3.0)
        andalso approx (1.0e~12, #lambda rKd, #lambda rKdA)
        andalso approx (1.0e~5, #lambda rKe, 1.0)
        andalso approx (1.0e~12, #lambda rKe, #lambda rKeA))
    in () end

  fun testNagD05 () : unit =
    let
      (* d05aa + alias *)
      val sAa = NagD05.d05aa {
        kernel = fn (x, t) => x * Math.exp t,
        g = fn x => Math.exp (~x) - 0.5 * x,
        lambda = 0.5, a = 0.0, b = 1.0, nodes = 17, tol = 1.0e~11
      }
      val sAaA = NagD05.nag_inteq_fredholm2_smooth {
        kernel = fn (x, t) => x * Math.exp t,
        g = fn x => Math.exp (~x) - 0.5 * x,
        lambda = 0.5, a = 0.0, b = 1.0, nodes = 17, tol = 1.0e~11
      }
      val () = check ("D05 d05aa & alias match exp(-x)",
        approx (1.0e~11, #eval sAa 0.5, Math.exp ~0.5)
        andalso approx (1.0e~14, #eval sAa 0.5, #eval sAaA 0.5))

      (* d05ab + alias *)
      val sAb = NagD05.d05ab {
        kLower = fn (x, t) => t * (1.0 - x),
        kUpper = fn (x, t) => x * (1.0 - t),
        g = fn x => 0.5 * x * (1.0 - x),
        lambda = ~1.0, a = 0.0, b = 1.0, nodes = 17, tol = 1.0e~10
      }
      val sAbA = NagD05.nag_inteq_fredholm2_split {
        kLower = fn (x, t) => t * (1.0 - x),
        kUpper = fn (x, t) => x * (1.0 - t),
        g = fn x => 0.5 * x * (1.0 - x),
        lambda = ~1.0, a = 0.0, b = 1.0, nodes = 17, tol = 1.0e~10
      }
      val exSplit = 1.0 - 1.0 / Math.cosh 0.5
      val () = check ("D05 d05ab & alias match Green's solution at x=0.5",
        approx (1.0e~10, #eval sAb 0.5, exSplit)
        andalso approx (1.0e~14, #eval sAb 0.5, #eval sAbA 0.5))

      (* d05ba / d05bd / d05be + aliases *)
      val invSqrtPi = 1.0 / Math.sqrt Math.pi
      val sBa = NagD05.d05ba {
        alpha = 0.5, kernel = fn _ => ~invSqrtPi, g = fn _ => 1.0,
        a = 0.0, b = 1.0, order = 4, steps = 32
      }
      val sBaA = NagD05.nag_inteq_abel_weak_lin {
        alpha = 0.5, kernel = fn _ => ~invSqrtPi, g = fn _ => 1.0,
        a = 0.0, b = 1.0, order = 4, steps = 32
      }
      val () = check ("D05 d05ba & alias match exp(1)*erfc(1)",
        approx (1.0e~3, RealVector.sub (#ys sBa, 32), 0.42758357615580705)
        andalso approx (1.0e~14, RealVector.sub (#ys sBa, 32), RealVector.sub (#ys sBaA, 32)))

      (* Abel 1st kind: int_0^x (x-t)^(-1/2) (1 + t) dt = 2*sqrt(x) + (4/3)*x^(3/2) *)
      val sBd = NagD05.d05bd {
        alpha = 0.5, kernel = fn _ => 1.0,
        g = fn x => 2.0 * Math.sqrt x + (4.0 / 3.0) * x * Math.sqrt x,
        a = 0.0, b = 1.0, order = 3, steps = 24
      }
      val sBdA = NagD05.nag_inteq_abel_weak_first {
        alpha = 0.5, kernel = fn _ => 1.0,
        g = fn x => 2.0 * Math.sqrt x + (4.0 / 3.0) * x * Math.sqrt x,
        a = 0.0, b = 1.0, order = 3, steps = 24
      }
      val () = check ("D05 d05bd & alias invert Abel 1st kind for y(x) = 1 + x",
        approx (1.0e~9, RealVector.sub (#ys sBd, 24), 2.0)
        andalso approx (1.0e~14, RealVector.sub (#ys sBd, 24), RealVector.sub (#ys sBdA, 24)))

      (* Nonlinear Abel 2nd kind: exact y(x) = 1 + x, K = -0.1*y^2 *)
      fun gBe x = (1.0 + x) + 0.1 * (2.0 * Math.sqrt x + (8.0 / 3.0) * x * Math.sqrt x + (16.0 / 15.0) * x * x * Math.sqrt x)
      val sBe = NagD05.d05be {
        alpha = 0.5, kernel = fn (_, _, y) => ~0.1 * y * y, g = gBe,
        a = 0.0, b = 1.0, order = 4, steps = 24
      }
      val sBeA = NagD05.nag_inteq_abel_weak_nonlin {
        alpha = 0.5, kernel = fn (_, _, y) => ~0.1 * y * y, g = gBe,
        a = 0.0, b = 1.0, order = 4, steps = 24
      }
      val () = check ("D05 d05be & alias nonlinear Abel 2nd kind match y(1) = 2",
        approx (1.0e~9, RealVector.sub (#ys sBe, 24), 2.0)
        andalso approx (1.0e~14, RealVector.sub (#ys sBe, 24), RealVector.sub (#ys sBeA, 24)))
    in () end

  val tests =
    Test.describe "compat/nag/diffeq"
      [Test.it "nag-d02-odes-daes-bvps-sl" testNagD02,
       Test.it "nag-d05-integral-equations" testNagD05]
end

structure NagDiffEqCompatTestMain =
  Main (struct val name = "compat/nag/diffeq" val tests = NagDiffEqCompatTest.tests end)
val () = NagDiffEqCompatTestMain.main ()
