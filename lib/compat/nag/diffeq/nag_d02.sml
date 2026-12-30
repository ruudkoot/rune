(* NAG Mark 31.1 Chapter D02 compatibility facade delegating to `lib/math/diffeq`.

   Implements: NAG_D02 *)
structure NagD02 :> NAG_D02 =
struct
  (* ---- Explicit Runge-Kutta IVP (`D02PV`, `D02PE`) ---- *)

  fun d02pv {method, rtol, atol, initialStep, maxStep} : Ivp.options =
    {
      method = method,
      rtol = rtol,
      atol = atol,
      atolVec = NONE,
      initialStep = initialStep,
      minStep = 1.0e~14,
      maxStep = maxStep,
      maxOrder = NONE,
      stiffCheck = false,
      limits = NONE
    }
  fun nag_ode_ivp_rk_setup args = d02pv args

  fun d02pe (opts : Ivp.options) {rhs, t0, t1, y0, events} =
    Ivp.solve opts {
      rhs = rhs, t0 = t0, t1 = t1, y0 = y0,
      jacobian = Ivp.FiniteDiffDense,
      mass = Ivp.MassIdentity,
      events = events
    }
  fun nag_ode_ivp_rk_range opts prob = d02pe opts prob

  (* ---- Variable-Order Adams IVP (`D02CJ`, `D02QF`) ---- *)

  fun d02cj {rhs, t0, t1, y0, tol, event} =
    let
      val evs =
        case event of
          NONE => []
        | SOME g => [{name = "d02cj_root", g = g, direction = Ivp.Both, terminal = true}]
      val opts : Ivp.options = {
        method = Ivp.Adams,
        rtol = tol,
        atol = tol * 1.0e~3,
        atolVec = NONE,
        initialStep = NONE,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = SOME 12,
        stiffCheck = false,
        limits = NONE
      }
    in
      Ivp.solve opts {
        rhs = rhs, t0 = t0, t1 = t1, y0 = y0,
        jacobian = Ivp.FiniteDiffDense,
        mass = Ivp.MassIdentity,
        events = evs
      }
    end
  fun nag_ode_ivp_adams_roots prob = d02cj prob

  fun d02qf {rhs, t0, t1, y0, rtol, atol, events} =
    let
      val opts : Ivp.options = {
        method = Ivp.Adams,
        rtol = rtol,
        atol = atol,
        atolVec = NONE,
        initialStep = NONE,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = SOME 12,
        stiffCheck = false,
        limits = NONE
      }
    in
      Ivp.solve opts {
        rhs = rhs, t0 = t0, t1 = t1, y0 = y0,
        jacobian = Ivp.FiniteDiffDense,
        mass = Ivp.MassIdentity,
        events = events
      }
    end
  fun nag_ode_ivp_adams_gen prob = d02qf prob

  (* ---- Stiff BDF & DAE Solvers (`D02EJ`, `D02MV`, `D02NB`, `D02NC`, `D02NE`) ---- *)

  fun d02ej {rhs, jacobian, t0, t1, y0, tol, event} =
    let
      val evs =
        case event of
          NONE => []
        | SOME g => [{name = "d02ej_root", g = g, direction = Ivp.Both, terminal = true}]
      val jac =
        case jacobian of
          NONE => Ivp.FiniteDiffDense
        | SOME jf => Ivp.AnalyticDense jf
      val opts : Ivp.options = {
        method = Ivp.Bdf,
        rtol = tol,
        atol = tol * 1.0e~3,
        atolVec = NONE,
        initialStep = NONE,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = SOME 5,
        stiffCheck = false,
        limits = NONE
      }
    in
      Ivp.solve opts {
        rhs = rhs, t0 = t0, t1 = t1, y0 = y0,
        jacobian = jac,
        mass = Ivp.MassIdentity,
        events = evs
      }
    end
  fun nag_ode_ivp_bdf_roots prob = d02ej prob

  fun d02mv {rtol, atol, maxOrder, initialStep, maxStep} : Dae.options =
    {
      method = Dae.BdfDassl,
      rtol = rtol,
      atol = atol,
      atolVec = NONE,
      initialStep = initialStep,
      minStep = 1.0e~14,
      maxStep = maxStep,
      maxOrder = maxOrder,
      excludeAlgebraic = true,
      computeConsistentIC = true,
      limits = NONE
    }
  fun nag_ode_ivp_stiff_dassl_setup args = d02mv args

  fun d02nb (opts : Dae.options) {residual, jacobian, t0, t1, y0, yp0, varKinds} =
    let
      val jac =
        case jacobian of
          NONE => Dae.DaeFiniteDiffDense
        | SOME jf => Dae.DaeAnalyticDense jf
    in
      Dae.solve opts {
        residual = residual, t0 = t0, t1 = t1, y0 = y0, yp0 = yp0,
        varKinds = varKinds, jacobian = jac, events = []
      }
    end
  fun nag_ode_ivp_stiff_full_jac opts prob = d02nb opts prob

  fun d02nc (opts : Dae.options) {residual, ml, mu, t0, t1, y0, yp0, varKinds} =
    Dae.solve opts {
      residual = residual, t0 = t0, t1 = t1, y0 = y0, yp0 = yp0,
      varKinds = varKinds,
      jacobian = Dae.DaeFiniteDiffBanded {ml = ml, mu = mu},
      events = []
    }
  fun nag_ode_ivp_stiff_band_jac opts prob = d02nc opts prob

  fun d02ne (opts : Dae.options) {residual, pattern, jacobian, t0, t1, y0, yp0, varKinds} =
    let
      val jac =
        case (jacobian, pattern) of
          (SOME jf, _) => Dae.DaeAnalyticSparse jf
        | (NONE, SOME pat) => Dae.DaeFiniteDiffSparse pat
        | (NONE, NONE) => Dae.DaeFiniteDiffDense
    in
      Dae.solve opts {
        residual = residual, t0 = t0, t1 = t1, y0 = y0, yp0 = yp0,
        varKinds = varKinds, jacobian = jac, events = []
      }
    end
  fun nag_ode_ivp_stiff_spar_jac opts prob = d02ne opts prob

  (* ---- Boundary-Value Problems (`D02GA`, `D02GB`, `D02HA`, `D02TV`, `D02TK`, `D02TZ`) ---- *)

  fun d02ga {rhs, bc, xs, yInit, tol} =
    let
      val opts : Bvp.fd_options = {
        tol = tol,
        maxMeshNodes = 2000,
        maxCorrections = 3,
        maxNewtonIter = 25,
        limits = NONE
      }
    in
      Bvp.deferredCorr opts {
        rhs = fn (x, y, _) => rhs (x, y),
        bc = fn (ya, yb, _) => bc (ya, yb),
        xs = xs,
        yInit = yInit,
        pInit = RealVector.fromList [],
        jacobians = Bvp.noJacobians
      }
    end
  fun nag_ode_bvp_fd_nonlin_fixedbc prob = d02ga prob

  fun d02gb {coeffC, forcingD, bcA, bcB, gamma, xs, tol} =
    let
      val n = RealVector.length gamma
      fun matVec (m : Tensor.f64, v : RealVector.vector) : RealVector.vector =
        let
          val flat = Tensor.toRealVector (Tensor.contiguous m)
        in
          RealVector.tabulate (n, fn r =>
            let
              fun lp (c, acc) =
                if c >= n then acc
                else lp (c + 1, acc + RealVector.sub (flat, r * n + c) * RealVector.sub (v, c))
            in lp (0, 0.0) end)
        end
      val m = RealVector.length xs
      val yZero = Vector.tabulate (m, fn _ => RealVector.tabulate (n, fn _ => 0.0))
      val opts : Bvp.fd_options = {
        tol = tol,
        maxMeshNodes = 2000,
        maxCorrections = 3,
        maxNewtonIter = 15,
        limits = NONE
      }
      val jacs : Bvp.jacobians = {
        dfdy = SOME (fn (x, _, _) => coeffC x),
        dfdp = NONE,
        dbcdya = SOME (fn _ => bcA),
        dbcdyb = SOME (fn _ => bcB),
        dbcdp = NONE
      }
    in
      Bvp.deferredCorr opts {
        rhs = fn (x, y, _) =>
          let
            val cy = matVec (coeffC x, y)
            val dx = forcingD x
          in
            RealVector.tabulate (n, fn i => RealVector.sub (cy, i) + RealVector.sub (dx, i))
          end,
        bc = fn (ya, yb, _) =>
          let
            val aya = matVec (bcA, ya)
            val byb = matVec (bcB, yb)
          in
            RealVector.tabulate (n, fn i =>
              RealVector.sub (aya, i) + RealVector.sub (byb, i) - RealVector.sub (gamma, i))
          end,
        xs = xs,
        yInit = yZero,
        pInit = RealVector.fromList [],
        jacobians = jacs
      }
    end
  fun nag_ode_bvp_fd_lin_gen prob = d02gb prob

  fun d02ha {rhs, bc, xs, yInit, pInit, tol} =
    let
      val opts : Bvp.shooting_options = {
        tol = tol,
        ivpMethod = Ivp.DOP853,
        ivpRtol = Real.min (1.0e~10, 0.01 * tol),
        ivpAtol = Real.min (1.0e~12, 0.001 * tol),
        maxNewtonIter = 30,
        limits = NONE
      }
    in
      Bvp.shooting opts {rhs = rhs, bc = bc, xs = xs, yInit = yInit, pInit = pInit}
    end
  fun nag_ode_bvp_shoot_bval prob = d02ha prob

  fun d02tv {order, tol, maxMeshNodes} : Bvp.collocate_options =
    {
      order = order,
      tol = tol,
      bcTol = Real.min (tol, 1.0e~8),
      maxMeshNodes = maxMeshNodes,
      maxMeshIter = 20,
      maxNewtonIter = 25,
      limits = NONE
    }
  fun nag_ode_bvp_coll_nlin_setup args = d02tv args

  fun d02tk (opts : Bvp.collocate_options) {rhs, bc, xs, yInit, pInit} =
    Bvp.collocate opts {
      rhs = rhs, bc = bc, xs = xs, yInit = yInit, pInit = pInit,
      jacobians = Bvp.noJacobians
    }
  fun nag_ode_bvp_coll_nlin_solve opts prob = d02tk opts prob

  fun d02tz (sol : Bvp.solution, x : real) =
    {y = #eval sol x, yp = #evalDeriv sol x}
  fun nag_ode_bvp_coll_nlin_interp args = d02tz args

  (* ---- Sturm-Liouville Eigenvalue Problems (`D02KA`, `D02KD`, `D02KE`) ---- *)

  fun d02ka {p, q, w, a, b, alphaA, betaA, alphaB, betaB, k, tol} =
    let
      val opts : SturmLiouville.options = {
        tol = tol,
        splitPoint = NONE,
        initialBracket = NONE,
        outputNodes = 201,
        limits = NONE
      }
      val prob : SturmLiouville.problem = {
        p = p, q = q, w = w,
        a = SturmLiouville.Finite a,
        b = SturmLiouville.Finite b,
        bcA = SturmLiouville.Regular {alpha = alphaA, beta = betaA},
        bcB = SturmLiouville.Regular {alpha = alphaB, beta = betaB}
      }
    in
      SturmLiouville.eigenvalue opts prob k
    end
  fun nag_ode_sl2_reg_finite prob = d02ka prob

  fun d02kd {problem, k, tol, splitPoint} =
    let
      val opts : SturmLiouville.options = {
        tol = tol,
        splitPoint = splitPoint,
        initialBracket = NONE,
        outputNodes = 201,
        limits = NONE
      }
    in
      SturmLiouville.eigenvalue opts problem k
    end
  fun nag_ode_sl2_brk_finite prob = d02kd prob

  fun d02ke {problem, k, tol, splitPoint, outputNodes} =
    let
      val opts : SturmLiouville.options = {
        tol = tol,
        splitPoint = splitPoint,
        initialBracket = NONE,
        outputNodes = outputNodes,
        limits = NONE
      }
    in
      SturmLiouville.eigenpair opts problem k
    end
  fun nag_ode_sl2_brk_finite_ef prob = d02ke prob
end
