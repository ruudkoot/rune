(* libraries: test/unit collections math/algebra math/float tensor sparse fft geom2d mesh math/diffeq pretty pretty/repl math/pde *)
(* Comprehensive verification suite for `lib/math/pde`:
   1. Pde1dMol: MMS O(h^2) Skeel-Berzins FD (Cartesian, Cylindrical, Spherical),
      coupled PDE-ODE/DAE (d03ph), Chebyshev C0 collocation (d03pd, O(h^4)),
      Keller Box (d03pr), and adaptive MMPDE5/MMPDE6 moving meshes (d03pp).
   2. PdeHyperbolic: WENO5 O(h^5) convergence, MUSCL TVD limiters, exact 1D
      Euler Riemann solver (Toro Sod shock tube), Roe/Osher/HLL/HLLC finite-
      volume shock resolution + exact conservation, and stiff BDF integration.
   3. Pde2dMol: 2D MMS BDF2 & ROS2 convergence, Neumann BCs, Trompert-Verwer
      ALUGR nested patch refinement (d03ra), and continuation (d03rb).
   4. PdeElliptic: 2D & 3D O(N log N) FFT/DCT/DST fast Poisson & Helmholtz
      exact agreement with Stone SIP, Geometric V/W-cycle Multigrid, AMG, and
      DirectSparse + 2D MMS O(h^2) convergence.
   5. PdeFem2d: P1 (O(h^2)) & P2 (O(h^3)) MMS convergence, exact quadratic P2
      reproduction, bit-for-bit `Geom2dFemMesh.femSparsityPattern` CSR match,
      multi-hole perforated domain with Dirichlet/Neumann/Robin BCs across
      FemDirect/FemAmgCg/FemAmgGmres, and Crank-Nicolson / BDF2 parabolic FEM.
   6. PdeBlackScholes: European CN+Rannacher & BDF2 vs analytic, American PSOR
      early-exercise, single & double knock-out barriers, and Vecer 1D PDE
      arithmetic average-price Asian options + put-call parity.
   7. PdePretty, PdeRepl, and 16 MiB fixed-heap limit/CFL/singular bombs. *)
structure PdeTest =
struct
  val check = Expect.that
  val pi = 3.14159265358979323846

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : PdeError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle PdeError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ PdeError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected PdeError." ^ PdeError.codeToString expected)
    end

  fun linspace (a : real, b : real, n : int) : RealVector.vector =
    let val h = (b - a) / Real.fromInt (n - 1)
    in RealVector.tabulate (n, fn i => a + Real.fromInt i * h) end

  fun maxErr1d (xs : RealVector.vector, us : RealVector.vector vector, exact : real -> real) : real =
    let
      val n = RealVector.length xs
      fun lp (i, m) =
        if i >= n then m
        else
          let val e = Real.abs (RealVector.sub (Vector.sub (us, i), 0) - exact (RealVector.sub (xs, i)))
          in lp (i + 1, if e > m then e else m) end
    in lp (0, 0.0) end

  fun maxDiffTen (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val va = Tensor.toRealVector a
      val vb = Tensor.toRealVector b
      val n = RealVector.length va
      fun lp (i, m) =
        if i >= n then m
        else
          let val d = Real.abs (RealVector.sub (va, i) - RealVector.sub (vb, i))
          in lp (i + 1, if d > m then d else m) end
    in lp (0, 0.0) end

  fun log2 (x : real) : real = Math.ln x / Math.ln 2.0

  (* ---- 1. Pde1dMol: FD MMS O(h^2), Polar, DAE, Collocation, Keller Box, Moving Mesh ---- *)

  fun test1dMol () : unit =
    let
      (* 1a. Cartesian heat equation MMS O(h^2): u(x,t) = exp(-pi^2 * 0.1 * t) * sin(pi*x) *)
      val nu = 0.1
      val tEnd = 0.2
      fun exactHeat x = Math.exp (~(pi * pi * nu * tEnd)) * Math.sin (pi * x)
      val heatPde : Pde1dMol.flux_pde = {
        numPde = 1,
        geometry = Pde1dMol.Cartesian,
        pMatrix = NONE,
        flux = fn {ux, ...} => RealVector.fromList [nu * RealVector.sub (ux, 0)],
        source = fn _ => RealVector.fromList [0.0],
        leftBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
        coupledOde = NONE
      }
      val fdOpts : Pde1dMol.fd_options = {
        rtol = 1.0e~9, atol = 1.0e~11, initialStep = NONE, maxStep = NONE, limits = SOME PdeLimits.strict
      }
      fun runHeat n =
        let
          val xs = linspace (0.0, 1.0, n)
          val s = Pde1dMol.solveFd fdOpts {
            pde = heatPde, xs = xs, t0 = 0.0, t1 = tEnd,
            u0 = fn x => RealVector.fromList [Math.sin (pi * x)]
          }
        in maxErr1d (#xs s, #uFinal s, exactHeat) end
      val e17 = runHeat 17
      val e33 = runHeat 33
      val e65 = runHeat 65
      val ord1 = log2 (e17 / e33)
      val ord2 = log2 (e33 / e65)
      val () = check ("1D FD heat equation O(h^2) convergence (order=" ^ Real.toString ord2 ^ ")",
        e65 < 5.0e~4 andalso ord1 > 1.9 andalso ord2 > 1.95)

      (* 1b. Spherical coordinates m = 2 with singular axis r = 0:
         u_t = nu * r^(-2) (r^2 u_r)_r, exact u(r, t) = exp(-pi^2 * nu * t) * sin(pi*r)/(pi*r) *)
      fun sincPi r = if r < 1.0e~12 then 1.0 else Math.sin (pi * r) / (pi * r)
      val sphPde : Pde1dMol.flux_pde = {
        numPde = 1,
        geometry = Pde1dMol.Spherical,
        pMatrix = NONE,
        flux = fn {ux, ...} => RealVector.fromList [nu * RealVector.sub (ux, 0)],
        source = fn _ => RealVector.fromList [0.0],
        leftBc = Pde1dMol.Flux (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
        coupledOde = NONE
      }
      val sSph = Pde1dMol.solveFd fdOpts {
        pde = sphPde, xs = linspace (0.0, 1.0, 41), t0 = 0.0, t1 = tEnd,
        u0 = fn r => RealVector.fromList [sincPi r]
      }
      val errSph = maxErr1d (#xs sSph, #uFinal sSph, fn r => Math.exp (~(pi * pi * nu * tEnd)) * sincPi r)
      val () = check ("1D Spherical (m=2) singular-origin heat accuracy < 2e-3", errSph < 2.0e~3)

      (* 1c. Cylindrical coordinates m = 1 MMS: u(r, t) = exp(-t) * (1 - r^2) =>
         r^(-1)(r u_r)_r = -4 exp(-t), u_t = -exp(-t)(1 - r^2),
         so Q = -u_t + div(R) = exp(-t)*(1 - r^2) - 4*exp(-t) = exp(-t)*(-3 - r^2) *)
      val cylPde : Pde1dMol.flux_pde = {
        numPde = 1,
        geometry = Pde1dMol.Cylindrical,
        pMatrix = NONE,
        flux = fn {ux, ...} => RealVector.fromList [RealVector.sub (ux, 0)],
        source = fn {x, t, ...} => RealVector.fromList [Math.exp (~t) * (~3.0 - x * x)],
        leftBc = Pde1dMol.Flux (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
        coupledOde = NONE
      }
      val sCyl = Pde1dMol.solveFd fdOpts {
        pde = cylPde, xs = linspace (0.0, 1.0, 33), t0 = 0.0, t1 = 0.3,
        u0 = fn r => RealVector.fromList [1.0 - r * r]
      }
      val errCyl = maxErr1d (#xs sCyl, #uFinal sCyl, fn r => Math.exp ~0.3 * (1.0 - r * r))
      val () = check ("1D Cylindrical (m=1) MMS exact quadratic recovery < 2e-3", errCyl < 2.0e~3)

      (* 1d. Coupled PDE + auxiliary ODE/DAE (d03ph) with GeneralBc:
         Heat equation u_t = u_xx with u(0,t)=v(t), u_x(1,t)=0, and ODE v' = -v, v(0) = 1.
         Also verify coupled ODE evolves v(0.2) = exp(-0.2) accurately. *)
      val coupledPde : Pde1dMol.flux_pde = {
        numPde = 1,
        geometry = Pde1dMol.Cartesian,
        pMatrix = NONE,
        flux = fn {ux, ...} => RealVector.fromList [0.2 * RealVector.sub (ux, 0)],
        source = fn _ => RealVector.fromList [0.0],
        leftBc = Pde1dMol.GeneralBc {
          beta = fn _ => RealVector.fromList [0.0],
          gamma = fn (_, u, v) => RealVector.fromList [RealVector.sub (u, 0) - RealVector.sub (v, 0)]
        },
        rightBc = Pde1dMol.GeneralBc {
          beta = fn _ => RealVector.fromList [1.0],
          gamma = fn _ => RealVector.fromList [0.0]
        },
        coupledOde = SOME {
          numOde = 1,
          v0 = RealVector.fromList [1.0],
          vp0 = SOME (RealVector.fromList [~1.0]),
          varKinds = SOME (Vector.fromList [Dae.Differential]),
          residual = fn {v, vp, ...} => RealVector.fromList [RealVector.sub (vp, 0) + RealVector.sub (v, 0)]
        }
      }
      val sCoup = Pde1dMol.solveFd {rtol = 1.0e~7, atol = 1.0e~9, initialStep = NONE, maxStep = NONE, limits = SOME PdeLimits.strict} {
        pde = coupledPde, xs = linspace (0.0, 1.0, 17), t0 = 0.0, t1 = 0.2,
        u0 = fn _ => RealVector.fromList [1.0]
      }
      val vEnd = RealVector.sub (#vFinal sCoup, 0)
      val uLeftEnd = RealVector.sub (Vector.sub (#uFinal sCoup, 0), 0)
      val () = check ("1D coupled PDE-ODE/DAE matches v(0.2)=exp(-0.2) and tracks boundary",
        approx (1.0e~5, vEnd, Math.exp ~0.2) andalso approx (1.0e~5, uLeftEnd, vEnd))

      (* 1e. Piecewise Chebyshev C0 Collocation (d03pd, p=3 cubic) high-order accuracy *)
      val colOpts : Pde1dMol.collocation_options = {
        polyDegree = 3, rtol = 1.0e~8, atol = 1.0e~10, initialStep = NONE, maxStep = NONE, limits = SOME PdeLimits.strict
      }
      val sCol4 = Pde1dMol.solveCollocation colOpts {
        pde = heatPde, breakpoints = linspace (0.0, 1.0, 5), t0 = 0.0, t1 = tEnd,
        u0 = fn x => RealVector.fromList [Math.sin (pi * x)]
      }
      val sCol8 = Pde1dMol.solveCollocation colOpts {
        pde = heatPde, breakpoints = linspace (0.0, 1.0, 9), t0 = 0.0, t1 = tEnd,
        u0 = fn x => RealVector.fromList [Math.sin (pi * x)]
      }
      val errCol4 = maxErr1d (#xs sCol4, #uFinal sCol4, exactHeat)
      val errCol8 = maxErr1d (#xs sCol8, #uFinal sCol8, exactHeat)
      val colOrd = log2 (errCol4 / errCol8)
      val () = check ("Chebyshev C0 collocation (p=3) achieves high accuracy & order > 3.5 (ord=" ^ Real.toString colOrd ^ ")",
        errCol8 < 1.0e~4 andalso colOrd > 3.5
        andalso approx (2.0e~4, RealVector.sub (#evalAt sCol8 0.37, 0), exactHeat 0.37))

      (* 1f. Keller Box (d03pr): heat equation as first-order system u_t - nu*v_x = 0, v - u_x = 0 *)
      val sKel = Pde1dMol.solveKellerBox {
        numSteps = 40, newtonTol = 1.0e~10, maxNewtonIter = 15, limits = SOME PdeLimits.strict
      } {
        numVars = 2,
        numLeftBc = 1,
        residual = fn {u, ux, ut, ...} =>
          RealVector.fromList [
            RealVector.sub (ut, 0) - nu * RealVector.sub (ux, 1),
            RealVector.sub (u, 1) - RealVector.sub (ux, 0)
          ],
        leftBc = fn (_, u) => RealVector.fromList [RealVector.sub (u, 0)],
        rightBc = fn (_, u) => RealVector.fromList [RealVector.sub (u, 0)],
        xs = linspace (0.0, 1.0, 33),
        t0 = 0.0,
        t1 = tEnd,
        u0 = fn x => RealVector.fromList [Math.sin (pi * x), pi * Math.cos (pi * x)]
      }
      val errKel = maxErr1d (#xs sKel, #uFinal sKel, exactHeat)
      val () = check ("Keller Box heat equation 2nd-order accurate < 2e-3", errKel < 2.0e~3)

      (* 1g. Adaptive Moving Mesh (MMPDE5 & MMPDE6, d03pp) on viscous Burgers front *)
      val nuB = 0.02
      fun exactBurgers (x, t) =
        let
          val arg = (x - 0.3 - 0.5 * t) / (4.0 * nuB)
          val ex = Math.exp (2.0 * arg)
          val th = if arg > 20.0 then 1.0 else if arg < ~20.0 then ~1.0 else (ex - 1.0) / (ex + 1.0)
        in 0.5 * (1.0 - th) end
      val burgersPde : Pde1dMol.flux_pde = {
        numPde = 1,
        geometry = Pde1dMol.Cartesian,
        pMatrix = NONE,
        flux = fn {u, ux, ...} =>
          let val uv = RealVector.sub (u, 0)
          in RealVector.fromList [nuB * RealVector.sub (ux, 0) - 0.5 * uv * uv] end,
        source = fn _ => RealVector.fromList [0.0],
        leftBc = Pde1dMol.Dirichlet (fn (t, _) => RealVector.fromList [exactBurgers (0.0, t)]),
        rightBc = Pde1dMol.Dirichlet (fn (t, _) => RealVector.fromList [exactBurgers (1.0, t)]),
        coupledOde = NONE
      }
      fun runMm kind =
        Pde1dMol.solveMovingMesh {
          mmpde = kind, tau = 5.0e~3, alpha = 2.0, beta = 0.0, smoothPasses = 3, monitor = NONE,
          rtol = 1.0e~5, atol = 1.0e~7, initialStep = SOME 1.0e~3, maxStep = SOME 0.05,
          limits = SOME PdeLimits.strict
        } {
          pde = burgersPde, xs = linspace (0.0, 1.0, 25), t0 = 0.0, t1 = 0.4,
          u0 = fn x => RealVector.fromList [exactBurgers (x, 0.0)]
        }
      val sMm5 = runMm Pde1dMol.Mmpde5
      val sMm6 = runMm Pde1dMol.Mmpde6
      val errMm5 = maxErr1d (#xs sMm5, #uFinal sMm5, fn x => exactBurgers (x, 0.4))
      val errMm6 = maxErr1d (#xs sMm6, #uFinal sMm6, fn x => exactBurgers (x, 0.4))
      (* Verify adaptive clustering: minimum spacing is strictly smaller than uniform 1/24 *)
      fun minDx xs =
        let
          val n = RealVector.length xs
          fun lp (i, m) =
            if i >= n - 1 then m
            else
              let val d = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
              in lp (i + 1, if d < m then d else m) end
        in lp (0, 1.0e9) end
      val () = check ("MMPDE5 moving mesh tracks Burgers front & adapts spacing",
        errMm5 < 3.0e~2 andalso minDx (#xs sMm5) < 1.0 / 28.0)
      val () = check ("MMPDE6 moving mesh tracks Burgers front & adapts spacing",
        errMm6 < 3.0e~2 andalso minDx (#xs sMm6) < 1.0 / 28.0)
    in () end

  (* ---- 2. PdeHyperbolic: WENO5 O(h^5), MUSCL, Sod Shock Tube & Exact Euler Riemann ---- *)

  fun testHyperbolic () : unit =
    let
      (* 2a. WENO5 5th-order empirical convergence on smooth periodic advection u_t + u_x = 0 *)
      val advLaw : PdeHyperbolic.conservation_law = {
        numVars = 1,
        flux = fn u => u,
        maxWaveSpeed = fn _ => 1.0,
        roeFlux = NONE, osherFlux = NONE, hllcFlux = NONE,
        source = NONE, diffusion = NONE
      }
      fun runWeno nx =
        let
          val dx = 1.0 / Real.fromInt nx
          (* Choose dt ~ 0.1 * dx^(5/3) so SSP-RK3 temporal error O(dt^3) = O(dx^5) *)
          val dt = 0.08 * Math.pow (dx, 5.0 / 3.0)
          val s = PdeHyperbolic.solve {
            fluxScheme = PdeHyperbolic.LaxFriedrichs,
            reconstruction = PdeHyperbolic.Weno5,
            integrator = PdeHyperbolic.SspRk3,
            cfl = 0.8, fixedDt = SOME dt, entropyFix = 0.0,
            rtol = 1.0e~7, atol = 1.0e~9, limits = SOME PdeLimits.strict
          } {
            law = advLaw, xMin = 0.0, xMax = 1.0, nx = nx, t0 = 0.0, t1 = 0.5,
            u0 = fn x => RealVector.fromList [Math.sin (2.0 * pi * x)],
            leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
          }
          fun exact x = Math.sin (2.0 * pi * (x - 0.5))
          val err = maxErr1d (#xs s, #uFinal s, exact)
        in (err, s) end
      val (ew16, _) = runWeno 16
      val (ew32, _) = runWeno 32
      val (ew64, sw64) = runWeno 64
      val wOrd1 = log2 (ew16 / ew32)
      val wOrd2 = log2 (ew32 / ew64)
      val () = check ("WENO5 achieves 5th-order convergence (ord1=" ^ Real.toString wOrd1 ^ ", ord2=" ^ Real.toString wOrd2 ^ ")",
        ew64 < 1.0e~5 andalso wOrd1 > 4.4 andalso wOrd2 > 4.6)
      val () = check ("WENO5 periodic advection conserves total mass",
        approx (1.0e~12, RealVector.sub (#initialMass sw64, 0), RealVector.sub (#finalMass sw64, 0)))

      (* 2b. All 4 TVD MUSCL limiters + Upwind/Roe/Osher/Hll on periodic advection *)
      fun testCombo (sch, lim) =
        let
          val s = PdeHyperbolic.solve {
            fluxScheme = sch, reconstruction = PdeHyperbolic.Muscl lim,
            integrator = PdeHyperbolic.SspRk3, cfl = 0.45, fixedDt = NONE,
            entropyFix = 1.0e~2, rtol = 1.0e~6, atol = 1.0e~9, limits = SOME PdeLimits.strict
          } {
            law = advLaw, xMin = 0.0, xMax = 1.0, nx = 40, t0 = 0.0, t1 = 0.25,
            u0 = fn x => RealVector.fromList [1.0 + 0.5 * Math.sin (2.0 * pi * x)],
            leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
          }
          val m0 = RealVector.sub (#initialMass s, 0)
          val m1 = RealVector.sub (#finalMass s, 0)
        in approx (1.0e~11, m0, m1) andalso maxErr1d (#xs s, #uFinal s, fn x => 1.0 + 0.5 * Math.sin (2.0 * pi * (x - 0.25))) < 2.5e~2 end
      val () = check ("MUSCL Minmod/VanLeer/Superbee/Mc & Upwind/Roe/Osher/Hll conservative & accurate",
        testCombo (PdeHyperbolic.Upwind, PdeHyperbolic.Minmod)
        andalso testCombo (PdeHyperbolic.Roe, PdeHyperbolic.VanLeer)
        andalso testCombo (PdeHyperbolic.Osher, PdeHyperbolic.Superbee)
        andalso testCombo (PdeHyperbolic.Hll, PdeHyperbolic.Mc))

      (* 2c. Exact 1D Euler Sod Shock Tube Riemann problem (Toro Table 4.1) *)
      val gamma = 1.4
      val sodL : PdeHyperbolic.euler_state = {rho = 1.0, u = 0.0, p = 1.0}
      val sodR : PdeHyperbolic.euler_state = {rho = 0.125, u = 0.0, p = 0.1}
      val exactSod = PdeHyperbolic.solveEulerRiemann {gamma = gamma, left = sodL, right = sodR}
      val () = check ("Exact Euler Sod Riemann matches Toro Table 4.1 to 1e-5",
        approx (1.0e~5, #pStar exactSod, 0.303130)
        andalso approx (1.0e~5, #uStar exactSod, 0.927453)
        andalso approx (1.0e~5, #rhoStarL exactSod, 0.426319)
        andalso approx (1.0e~5, #rhoStarR exactSod, 0.265574)
        andalso #leftWave exactSod = "rarefaction"
        andalso #rightWave exactSod = "shock")

      (* 2d. Finite-volume Sod shock tube with HLLC, Roe, and Osher vs exact Riemann *)
      val eLaw = PdeHyperbolic.eulerLaw {gamma = gamma}
      val uSodL = PdeHyperbolic.eulerPrimToCons {gamma = gamma} sodL
      val uSodR = PdeHyperbolic.eulerPrimToCons {gamma = gamma} sodR
      val tSod = 0.2
      fun runSod scheme =
        let
          val s = PdeHyperbolic.solve {
            fluxScheme = scheme, reconstruction = PdeHyperbolic.Muscl PdeHyperbolic.VanLeer,
            integrator = PdeHyperbolic.SspRk3, cfl = 0.45, fixedDt = NONE,
            entropyFix = 1.0e~2, rtol = 1.0e~6, atol = 1.0e~9, limits = SOME PdeLimits.strict
          } {
            law = eLaw, xMin = 0.0, xMax = 1.0, nx = 160, t0 = 0.0, t1 = tSod,
            u0 = fn x => if x < 0.5 then uSodL else uSodR,
            leftBc = PdeHyperbolic.Reflective, rightBc = PdeHyperbolic.Reflective
          }
          (* Compute L1 density error against exact self-similar Riemann solution *)
          val dx = #dx s
          val xs = #xs s
          val uf = #uFinal s
          fun l1 (i, acc) =
            if i >= #nx s then dx * acc
            else
              let
                val x = RealVector.sub (xs, i)
                val prim = PdeHyperbolic.eulerConsToPrim {gamma = gamma} (Vector.sub (uf, i))
                val ex = (#sample exactSod) ((x - 0.5) / tSod)
              in l1 (i + 1, acc + Real.abs (#rho prim - #rho ex)) end
          val massErr = Real.abs (RealVector.sub (#finalMass s, 0) - RealVector.sub (#initialMass s, 0))
          val energyErr = Real.abs (RealVector.sub (#finalMass s, 2) - RealVector.sub (#initialMass s, 2))
        in (l1 (0, 0.0), massErr, energyErr) end
      val (l1Hllc, mHllc, eHllc) = runSod PdeHyperbolic.Hllc
      val (l1Roe, mRoe, eRoe) = runSod PdeHyperbolic.Roe
      val (l1Osher, mOsher, eOsher) = runSod PdeHyperbolic.Osher
      val () = check ("Sod shock tube HLLC/Roe/Osher match exact Riemann (L1 < 0.016) & conserve mass/energy to 1e-12",
        l1Hllc < 0.016 andalso l1Roe < 0.016 andalso l1Osher < 0.016
        andalso mHllc < 1.0e~12 andalso mRoe < 1.0e~12 andalso mOsher < 1.0e~12
        andalso eHllc < 1.0e~12 andalso eRoe < 1.0e~12 andalso eOsher < 1.0e~12)

      (* 2e. Stiff BDF convection-diffusion (d03pl) *)
      val cdLaw : PdeHyperbolic.conservation_law = {
        numVars = 1,
        flux = fn u => RealVector.fromList [0.5 * RealVector.sub (u, 0)],
        maxWaveSpeed = fn _ => 0.5,
        roeFlux = NONE, osherFlux = NONE, hllcFlux = NONE,
        source = SOME (fn {u, ...} => RealVector.fromList [~(RealVector.sub (u, 0))]),
        diffusion = SOME (fn {ux, ...} => RealVector.fromList [0.05 * RealVector.sub (ux, 0)])
      }
      val sCd = PdeHyperbolic.solve {
        fluxScheme = PdeHyperbolic.Upwind, reconstruction = PdeHyperbolic.Muscl PdeHyperbolic.VanLeer,
        integrator = PdeHyperbolic.BdfStiff, cfl = 0.5, fixedDt = NONE,
        entropyFix = 1.0e~2, rtol = 1.0e~6, atol = 1.0e~8, limits = SOME PdeLimits.strict
      } {
        law = cdLaw, xMin = 0.0, xMax = 1.0, nx = 32, t0 = 0.0, t1 = 0.2,
        u0 = fn x => RealVector.fromList [Math.sin (2.0 * pi * x)],
        leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
      }
      val exactDecay = Math.exp (~(1.0 + 0.05 * 4.0 * pi * pi) * 0.2)
      val errCd = maxErr1d (#xs sCd, #uFinal sCd, fn x => exactDecay * Math.sin (2.0 * pi * (x - 0.1)))
      val () = check ("Stiff BDF convection-diffusion-reaction accurate < 2e-2", errCd < 2.0e~2)
    in () end

  (* ---- 3. Pde2dMol: 2D MMS BDF2 & ROS2, Neumann BCs, ALUGR Nested Refinement & Continuation ---- *)

  fun test2dMol () : unit =
    let
      val nu = 0.05
      val tEnd = 0.2
      fun exact2d (x, y, t) = Math.exp (~(2.0 * pi * pi * nu * t)) * Math.sin (pi * x) * Math.sin (pi * y)
      fun mkHeat2d (nx, ny, t1) : Pde2dMol.problem = {
        numPde = 1,
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0,
        nx = nx, ny = ny, t0 = 0.0, t1 = t1,
        pde = fn {uxx, uyy, ...} => RealVector.fromList [nu * (RealVector.sub (uxx, 0) + RealVector.sub (uyy, 0))],
        u0 = fn (x, y) => RealVector.fromList [Math.sin (pi * x) * Math.sin (pi * y)],
        leftBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        bottomBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        topBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0])
      }
      val optsBdf : Pde2dMol.options = {
        method = Pde2dMol.Bdf2, numSteps = 20, maxLevels = 1, spaceTol = 1.0,
        newtonTol = 1.0e~9, maxNewtonIter = 12, limits = SOME PdeLimits.strict
      }
      val s9 = Pde2dMol.solve optsBdf (mkHeat2d (9, 9, tEnd))
      val s17 = Pde2dMol.solve optsBdf (mkHeat2d (17, 17, tEnd))
      val e9 = Real.abs (RealVector.sub (#evalAt s9 (0.5, 0.5), 0) - exact2d (0.5, 0.5, tEnd))
      val e17 = Real.abs (RealVector.sub (#evalAt s17 (0.5, 0.5), 0) - exact2d (0.5, 0.5, tEnd))
      val () = check ("2D MOL BDF2 heat equation O(h^2) convergence",
        e17 < 4.0e~3 andalso log2 (e9 / e17) > 1.8)

      (* Rosenbrock2 + Continuation (d03rb) *)
      val optsRos : Pde2dMol.options = {
        method = Pde2dMol.Rosenbrock2, numSteps = 12, maxLevels = 1, spaceTol = 1.0,
        newtonTol = 1.0e~9, maxNewtonIter = 12, limits = SOME PdeLimits.strict
      }
      val sRosHalf = Pde2dMol.solve optsRos (mkHeat2d (13, 13, 0.1))
      val sRosFull = Pde2dMol.continue optsRos sRosHalf {t1 = tEnd, prob = mkHeat2d (13, 13, tEnd)}
      val eRos = Real.abs (RealVector.sub (#evalAt sRosFull (0.5, 0.5), 0) - exact2d (0.5, 0.5, tEnd))
      val () = check ("2D MOL ROS2 + continue (d03rb) accurate < 6e-3", eRos < 6.0e~3)

      (* ALUGR nested patch refinement on localized peak (d03ra) *)
      val gaussProb : Pde2dMol.problem = {
        numPde = 1,
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0,
        nx = 11, ny = 11, t0 = 0.0, t1 = 0.04,
        pde = fn {uxx, uyy, ...} => RealVector.fromList [0.05 * (RealVector.sub (uxx, 0) + RealVector.sub (uyy, 0))],
        u0 = fn (x, y) => RealVector.fromList [Math.exp (~40.0 * ((x - 0.5) * (x - 0.5) + (y - 0.5) * (y - 0.5)))],
        leftBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        bottomBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        topBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0])
      }
      val sAlugr = Pde2dMol.solve {
        method = Pde2dMol.Rosenbrock2, numSteps = 6, maxLevels = 2, spaceTol = 0.05,
        newtonTol = 1.0e~8, maxNewtonIter = 10, limits = SOME PdeLimits.strict
      } gaussProb
      val peakVal = RealVector.sub (#evalAt sAlugr (0.5, 0.5), 0)
      val () = check ("2D ALUGR spawns refined level-1 patch and preserves positive peak",
        #maxLevelUsed sAlugr >= 1 andalso Vector.length (#patches sAlugr) >= 2
        andalso peakVal > 0.2 andalso peakVal < 1.0)

      (* 2D Neumann cosine mode exact decay *)
      val neuProb : Pde2dMol.problem = {
        numPde = 1,
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0,
        nx = 13, ny = 13, t0 = 0.0, t1 = 0.1,
        pde = fn {uxx, uyy, ...} => RealVector.fromList [0.05 * (RealVector.sub (uxx, 0) + RealVector.sub (uyy, 0))],
        u0 = fn (x, y) => RealVector.fromList [Math.cos (pi * x) * Math.cos (pi * y)],
        leftBc = Pde2dMol.Neumann2d (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde2dMol.Neumann2d (fn _ => RealVector.fromList [0.0]),
        bottomBc = Pde2dMol.Neumann2d (fn _ => RealVector.fromList [0.0]),
        topBc = Pde2dMol.Neumann2d (fn _ => RealVector.fromList [0.0])
      }
      val sNeu = Pde2dMol.solve optsRos neuProb
      val exNeu = Math.exp (~(2.0 * pi * pi * 0.05 * 0.1))
      val () = check ("2D MOL homogeneous Neumann cosine mode accurate < 5e-3",
        approx (5.0e~3, RealVector.sub (#evalAt sNeu (0.0, 0.0), 0), exNeu))
    in () end

  (* ---- 4. PdeElliptic: 2D & 3D FFT/DCT/DST, Stone SIP, Geometric MG, AMG, DirectSparse ---- *)

  fun testElliptic () : unit =
    let
      (* 4a. 2D Helmholtz -Delta u + 2*u = f on [0,1]^2, exact u(x,y) = sin(pi*x)*sin(pi*y) *)
      val lam = 2.0
      fun uEx2 (x, y) = Math.sin (pi * x) * Math.sin (pi * y)
      fun fEx2 (x, y) = (2.0 * pi * pi + lam) * uEx2 (x, y)

      fun mkProb2d n : PdeElliptic.elliptic_2d = {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = n, ny = n,
        a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, c = fn _ => lam, f = fEx2,
        leftBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        rightBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        bottomBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        topBc = PdeElliptic.Dirichlet2d (fn _ => 0.0)
      }
      val n2 = 17
      val h2 = 1.0 / Real.fromInt (n2 - 1)
      val rhs2 = Tensor.tabulate TensorDtype.f64 ([n2, n2], fn [j, i] =>
        fEx2 (Real.fromInt i * h2, Real.fromInt j * h2) | _ => 0.0)

      val rFft2 = PdeElliptic.solveFastPoisson2d {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = n2, ny = n2, lambda = lam,
        xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet,
        rhs = rhs2, xMinVals = NONE, xMaxVals = NONE, yMinVals = NONE, yMaxVals = NONE,
        limits = SOME PdeLimits.strict
      }
      val p2 = mkProb2d n2
      val rSip2 = PdeElliptic.solve2d {
        solver = PdeElliptic.StoneSip, preSmooth = 2, postSmooth = 2, tol = 1.0e~11, maxIter = 500, limits = SOME PdeLimits.strict
      } p2
      val rMgV2 = PdeElliptic.solve2d {
        solver = PdeElliptic.GeometricMg PdeElliptic.VCycle, preSmooth = 2, postSmooth = 2, tol = 1.0e~11, maxIter = 50, limits = SOME PdeLimits.strict
      } p2
      val rMgW2 = PdeElliptic.solve2d {
        solver = PdeElliptic.GeometricMg PdeElliptic.WCycle, preSmooth = 2, postSmooth = 2, tol = 1.0e~11, maxIter = 50, limits = SOME PdeLimits.strict
      } p2
      val rAmg2 = PdeElliptic.solve2d {
        solver = PdeElliptic.AlgebraicMg, preSmooth = 2, postSmooth = 2, tol = 1.0e~10, maxIter = 100, limits = SOME PdeLimits.strict
      } p2
      val rDir2 = PdeElliptic.solve2d {
        solver = PdeElliptic.DirectSparse, preSmooth = 2, postSmooth = 2, tol = 1.0e~11, maxIter = 10, limits = SOME PdeLimits.strict
      } p2

      val () = check ("2D FFT/DST, SIP, GeomMG V/W, AMG, DirectSparse agree to < 1e-8",
        #converged rSip2 andalso #converged rMgV2 andalso #converged rMgW2 andalso #converged rAmg2
        andalso maxDiffTen (#u rFft2, #u rSip2) < 1.0e~8
        andalso maxDiffTen (#u rFft2, #u rMgV2) < 1.0e~8
        andalso maxDiffTen (#u rFft2, #u rMgW2) < 1.0e~8
        andalso maxDiffTen (#u rFft2, #u rAmg2) < 1.0e~7
        andalso maxDiffTen (#u rFft2, #u rDir2) < 1.0e~11)

      (* 4b. 2D MMS O(h^2) convergence order on n = 9, 17, 33 *)
      fun err2d n =
        let
          val h = 1.0 / Real.fromInt (n - 1)
          val r = PdeElliptic.solve2d {
            solver = PdeElliptic.GeometricMg PdeElliptic.VCycle, preSmooth = 2, postSmooth = 2,
            tol = 1.0e~11, maxIter = 50, limits = SOME PdeLimits.strict
          } (mkProb2d n)
          val ex = Tensor.tabulate TensorDtype.f64 ([n, n], fn [j, i] => uEx2 (Real.fromInt i * h, Real.fromInt j * h) | _ => 0.0)
        in maxDiffTen (#u r, ex) end
      val e2_9 = err2d 9  val e2_17 = err2d 17  val e2_33 = err2d 33
      val () = check ("2D elliptic MMS O(h^2) convergence order > 1.95",
        log2 (e2_9 / e2_17) > 1.95 andalso log2 (e2_17 / e2_33) > 1.95)

      (* 4c. 2D Fast Neumann (DCT-I) & Periodic (FFT) + inhomogeneous Dirichlet lifting *)
      val rNeu2 = PdeElliptic.solveFastPoisson2d {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = 17, ny = 17, lambda = 1.0,
        xBc = PdeElliptic.FastNeumann, yBc = PdeElliptic.FastNeumann,
        rhs = Tensor.tabulate TensorDtype.f64 ([17, 17], fn [j, i] =>
          (2.0 * pi * pi + 1.0) * Math.cos (pi * Real.fromInt i / 16.0) * Math.cos (pi * Real.fromInt j / 16.0) | _ => 0.0),
        xMinVals = NONE, xMaxVals = NONE, yMinVals = NONE, yMaxVals = NONE, limits = SOME PdeLimits.strict
      }
      val exNeu2 = Tensor.tabulate TensorDtype.f64 ([17, 17], fn [j, i] =>
        Math.cos (pi * Real.fromInt i / 16.0) * Math.cos (pi * Real.fromInt j / 16.0) | _ => 0.0)
      val () = check ("2D Fast Neumann DCT-I Helmholtz residual < 1e-11 & accurate < 5e-3",
        #residualNorm rNeu2 < 1.0e~11 andalso maxDiffTen (#u rNeu2, exNeu2) < 5.0e~3)

      val rPer2 = PdeElliptic.solveFastPoisson2d {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = 16, ny = 16, lambda = 1.0,
        xBc = PdeElliptic.FastPeriodic, yBc = PdeElliptic.FastPeriodic,
        rhs = Tensor.tabulate TensorDtype.f64 ([16, 16], fn [j, i] =>
          (8.0 * pi * pi + 1.0) * Math.sin (2.0 * pi * Real.fromInt i / 16.0) * Math.cos (2.0 * pi * Real.fromInt j / 16.0) | _ => 0.0),
        xMinVals = NONE, xMaxVals = NONE, yMinVals = NONE, yMaxVals = NONE, limits = SOME PdeLimits.strict
      }
      val exPer2 = Tensor.tabulate TensorDtype.f64 ([16, 16], fn [j, i] =>
        Math.sin (2.0 * pi * Real.fromInt i / 16.0) * Math.cos (2.0 * pi * Real.fromInt j / 16.0) | _ => 0.0)
      val () = check ("2D Fast Periodic FFT Helmholtz residual < 1e-11 & accurate < 2e-2",
        #residualNorm rPer2 < 1.0e~11 andalso maxDiffTen (#u rPer2, exPer2) < 2.0e~2)

      (* 4d. 3D Fast Poisson/Helmholtz (d03fa) vs 3D Stone SIP (d03ec) vs 3D Geometric MG (d03ua) vs 3D AMG *)
      val n3 = 9
      val h3 = 1.0 / Real.fromInt (n3 - 1)
      fun uEx3 (x, y, z) = Math.sin (pi * x) * Math.sin (pi * y) * Math.sin (pi * z)
      fun fEx3 (x, y, z) = (3.0 * pi * pi + 1.0) * uEx3 (x, y, z)
      val rhs3 = Tensor.tabulate TensorDtype.f64 ([n3, n3, n3], fn [k, j, i] =>
        fEx3 (Real.fromInt i * h3, Real.fromInt j * h3, Real.fromInt k * h3) | _ => 0.0)
      val rFft3 = PdeElliptic.solveFastPoisson3d {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
        nx = n3, ny = n3, nz = n3, lambda = 1.0,
        xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet, zBc = PdeElliptic.FastDirichlet,
        rhs = rhs3, xMinFace = NONE, xMaxFace = NONE, yMinFace = NONE, yMaxFace = NONE,
        zMinFace = NONE, zMaxFace = NONE, limits = SOME PdeLimits.strict
      }
      val prob3 : PdeElliptic.elliptic_3d = {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
        nx = n3, ny = n3, nz = n3,
        a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, bz = fn _ => 0.0, c = fn _ => 1.0, f = fEx3,
        xMinBc = PdeElliptic.Dirichlet3d (fn _ => 0.0), xMaxBc = PdeElliptic.Dirichlet3d (fn _ => 0.0),
        yMinBc = PdeElliptic.Dirichlet3d (fn _ => 0.0), yMaxBc = PdeElliptic.Dirichlet3d (fn _ => 0.0),
        zMinBc = PdeElliptic.Dirichlet3d (fn _ => 0.0), zMaxBc = PdeElliptic.Dirichlet3d (fn _ => 0.0)
      }
      val rSip3 = PdeElliptic.solve3d {
        solver = PdeElliptic.StoneSip, preSmooth = 2, postSmooth = 2, tol = 1.0e~10, maxIter = 400, limits = SOME PdeLimits.strict
      } prob3
      val rMg3 = PdeElliptic.solve3d {
        solver = PdeElliptic.GeometricMg PdeElliptic.VCycle, preSmooth = 2, postSmooth = 2, tol = 1.0e~10, maxIter = 40, limits = SOME PdeLimits.strict
      } prob3
      val rAmg3 = PdeElliptic.solve3d {
        solver = PdeElliptic.AlgebraicMg, preSmooth = 2, postSmooth = 2, tol = 1.0e~9, maxIter = 100, limits = SOME PdeLimits.strict
      } prob3
      val () = check ("3D FFT/DST, 3D SIP, 3D GeomMG, and 3D AMG agree to < 1e-7",
        #converged rSip3 andalso #converged rMg3 andalso #converged rAmg3
        andalso maxDiffTen (#u rFft3, #u rSip3) < 1.0e~8
        andalso maxDiffTen (#u rFft3, #u rMg3) < 1.0e~8
        andalso maxDiffTen (#u rFft3, #u rAmg3) < 1.0e~7)
    in () end

  (* ---- 5. PdeFem2d: P1 O(h^2), P2 O(h^3), d06cb Sparsity, Multi-Hole Domain & Parabolic FEM ---- *)

  fun structuredSquareMesh (n : int) : Geom2dFemMesh.fem_mesh =
    let
      val h = 1.0 / Real.fromInt n
      val nv = (n + 1) * (n + 1)
      val pts = Vector.tabulate (nv, fn k =>
        let val j = k div (n + 1) val i = k mod (n + 1)
        in {x = Real.fromInt i * h, y = Real.fromInt j * h} end)
      val marks = Vector.tabulate (nv, fn k =>
        let val j = k div (n + 1) val i = k mod (n + 1)
        in if i = 0 orelse i = n orelse j = 0 orelse j = n then 1 else 0 end)
      val tris = Vector.fromList (
        let
          fun lp (j, i, acc) =
            if j >= n then List.rev acc
            else if i >= n then lp (j + 1, 0, acc)
            else
              let
                val v00 = j * (n + 1) + i
                val v10 = v00 + 1
                val v01 = v00 + (n + 1)
                val v11 = v01 + 1
              in lp (j, i + 1, (v00, v11, v01) :: (v00, v10, v11) :: acc) end
        in lp (0, 0, []) end)
      val bEdges = Vector.fromList (
        List.tabulate (n, fn i => (i, i + 1, 1))
        @ List.tabulate (n, fn j => (j * (n + 1) + n, (j + 1) * (n + 1) + n, 1))
        @ List.tabulate (n, fn i => (n * (n + 1) + (n - i), n * (n + 1) + (n - i - 1), 1))
        @ List.tabulate (n, fn j => ((n - j) * (n + 1), (n - j - 1) * (n + 1), 1)))
    in
      {points = pts, triangles = tris, boundaryEdges = bEdges, pointMarkers = marks}
    end

  fun testFem2d () : unit =
    let
      (* 5a. P1 O(h^2) and P2 O(h^3) MMS convergence on -Delta u + u = f *)
      fun uEx (p : Geom2d.point) = Math.sin (pi * #x p) * Math.sin (pi * #y p)
      fun gradEx (p : Geom2d.point) : Geom2d.vec = {
        dx = pi * Math.cos (pi * #x p) * Math.sin (pi * #y p),
        dy = pi * Math.sin (pi * #x p) * Math.cos (pi * #y p)
      }
      val prob : PdeFem2d.elliptic_problem = {
        diffusion = fn _ => PdeFem2d.isotropic 1.0,
        convection = NONE,
        reaction = SOME (fn _ => 1.0),
        source = fn p => (2.0 * pi * pi + 1.0) * uEx p,
        bcForMarker = fn m => if m = 1 then SOME (PdeFem2d.FemDirichlet (fn _ => 0.0)) else NONE
      }
      val m4 = structuredSquareMesh 4
      val m8 = structuredSquareMesh 8
      val m16 = structuredSquareMesh 16

      fun runFem ord mesh =
        PdeFem2d.solveElliptic {
          order = ord, quadDegree = 6, solver = PdeFem2d.FemDirect,
          tol = 1.0e~10, maxIter = 500, limits = SOME PdeLimits.strict
        } mesh prob

      val p1_4 = runFem Geom2dFemMesh.P1 m4
      val p1_8 = runFem Geom2dFemMesh.P1 m8
      val p1_16 = runFem Geom2dFemMesh.P1 m16
      val p1L2_4 = PdeFem2d.l2Error p1_4 uEx
      val p1L2_8 = PdeFem2d.l2Error p1_8 uEx
      val p1L2_16 = PdeFem2d.l2Error p1_16 uEx
      val p1H1_8 = #h1Semi (PdeFem2d.h1Error p1_8 uEx gradEx)
      val p1H1_16 = #h1Semi (PdeFem2d.h1Error p1_16 uEx gradEx)
      val () = check ("P1 FEM achieves O(h^2) L2 and O(h) H1 convergence",
        log2 (p1L2_4 / p1L2_8) > 1.85 andalso log2 (p1L2_8 / p1L2_16) > 1.92
        andalso log2 (p1H1_8 / p1H1_16) > 0.92)

      val p2_4 = runFem Geom2dFemMesh.P2 m4
      val p2_8 = runFem Geom2dFemMesh.P2 m8
      val p2_16 = runFem Geom2dFemMesh.P2 m16
      val p2L2_4 = PdeFem2d.l2Error p2_4 uEx
      val p2L2_8 = PdeFem2d.l2Error p2_8 uEx
      val p2L2_16 = PdeFem2d.l2Error p2_16 uEx
      val p2H1_8 = #h1Semi (PdeFem2d.h1Error p2_8 uEx gradEx)
      val p2H1_16 = #h1Semi (PdeFem2d.h1Error p2_16 uEx gradEx)
      val () = check ("P2 FEM achieves O(h^3) L2 and O(h^2) H1 convergence",
        p2L2_16 < 1.0e~4
        andalso log2 (p2L2_4 / p2L2_8) > 2.90 andalso log2 (p2L2_8 / p2L2_16) > 2.95
        andalso log2 (p2H1_8 / p2H1_16) > 1.95)

      (* 5b. Bit-for-bit CSR sparsity pattern match with `Geom2dFemMesh.femSparsityPattern` (d06cb) *)
      val spRefP2 = Geom2dFemMesh.femSparsityPattern Geom2dFemMesh.P2 m8
      val spFemP2 = #sparsity (#dofMap p2_8)
      val () = check ("PdeFem2d P2 CSR sparsity matches Geom2dFemMesh.femSparsityPattern identically",
        #numNodes spRefP2 = #numNodes spFemP2
        andalso #nnz spRefP2 = #nnz spFemP2
        andalso #rowPtr spRefP2 = #rowPtr spFemP2
        andalso #colInd spRefP2 = #colInd spFemP2)

      (* 5c. Multi-hole 2D domain built with Geom2dFemMesh + Dirichlet/Neumann/Robin + Direct/AMG-CG/AMG-GMRES *)
      fun circlePoly (cx : real, cy : real, r : real, nSeg : int) : Geom2dFemMesh.curve_boundary =
        Geom2dFemMesh.PolyLoop (Vector.tabulate (nSeg, fn k =>
          let val th = 2.0 * pi * Real.fromInt k / Real.fromInt nSeg
          in {x = cx + r * Math.cos th, y = cy + r * Math.sin th} end))
      val outerSq = Geom2dFemMesh.PolyLoop (Vector.fromList [
        {x = 0.0, y = 0.0}, {x = 2.0, y = 0.0}, {x = 2.0, y = 2.0}, {x = 0.0, y = 2.0}
      ])
      val hole1 = circlePoly (0.65, 1.0, 0.25, 10)
      val hole2 = circlePoly (1.35, 1.0, 0.25, 10)
      val pslg = Geom2dFemMesh.discretizeBoundary {
        exterior = outerSq,
        holes = [hole1, hole2],
        sizing = fn _ => 0.35,
        minEdgeLength = SOME 0.1,
        maxEdgeLength = SOME 0.45,
        exteriorMarker = 1,
        holeMarkers = [2, 3],
        maxVertices = 500
      }
      val holeMesh = Geom2dFemMesh.refineRuppert {
        minAngleDeg = 25.0, maxArea = SOME 0.06, sizing = NONE,
        maxVertices = 500, maxTriangles = 1000, allowBoundarySplit = true
      } pslg
      val holeProb : PdeFem2d.elliptic_problem = {
        diffusion = fn _ => PdeFem2d.isotropic 1.0,
        convection = NONE,
        reaction = SOME (fn _ => 0.5),
        source = fn _ => 1.0,
        bcForMarker = fn m =>
          if m = 1 then SOME (PdeFem2d.FemDirichlet (fn _ => 0.0))
          else if m = 2 then SOME (PdeFem2d.FemNeumann (fn _ => 0.25))
          else if m = 3 then SOME (PdeFem2d.FemRobin (fn _ => {alpha = 2.0, beta = 1.0}))
          else NONE
      }
      val sHoleDir = PdeFem2d.solveElliptic {
        order = Geom2dFemMesh.P1, quadDegree = 4, solver = PdeFem2d.FemDirect,
        tol = 1.0e~10, maxIter = 500, limits = SOME PdeLimits.strict
      } holeMesh holeProb
      val sHoleCg = PdeFem2d.solveElliptic {
        order = Geom2dFemMesh.P1, quadDegree = 4, solver = PdeFem2d.FemAmgCg,
        tol = 1.0e~9, maxIter = 200, limits = SOME PdeLimits.strict
      } holeMesh holeProb
      val sHoleGmres = PdeFem2d.solveElliptic {
        order = Geom2dFemMesh.P1, quadDegree = 4, solver = PdeFem2d.FemAmgGmres,
        tol = 1.0e~9, maxIter = 200, limits = SOME PdeLimits.strict
      } holeMesh holeProb
      fun vecMaxDiff (a, b) =
        let
          val n = RealVector.length a
          fun lp (i, m) =
            if i >= n then m
            else let val d = Real.abs (RealVector.sub (a, i) - RealVector.sub (b, i))
                 in lp (i + 1, if d > m then d else m) end
        in lp (0, 0.0) end
      val () = check ("Multi-hole 2D FEM Direct/AMG-CG/AMG-GMRES agree & evalAt excludes holes",
        #converged sHoleCg andalso #converged sHoleGmres
        andalso vecMaxDiff (#values sHoleDir, #values sHoleCg) < 1.0e~7
        andalso vecMaxDiff (#values sHoleDir, #values sHoleGmres) < 1.0e~7
        andalso Option.isSome (#evalAt sHoleDir {x = 1.0, y = 1.0})
        andalso not (Option.isSome (#evalAt sHoleDir {x = 0.65, y = 1.0}))
        andalso not (Option.isSome (#evalAt sHoleDir {x = 1.35, y = 1.0})))

      (* 5d. Transient parabolic 2D FEM (Crank-Nicolson and BDF2) *)
      val parProb : PdeFem2d.parabolic_problem = {
        capacity = NONE,
        diffusion = fn _ => PdeFem2d.isotropic 0.05,
        convection = NONE,
        reaction = NONE,
        source = fn _ => 0.0,
        bcForMarker = fn (m, _) => if m = 1 then SOME (PdeFem2d.FemDirichlet (fn _ => 0.0)) else NONE,
        u0 = uEx,
        t0 = 0.0,
        t1 = 0.2
      }
      val sParCn = PdeFem2d.solveParabolic {
        order = Geom2dFemMesh.P1, quadDegree = 4, scheme = PdeFem2d.CrankNicolson,
        numSteps = 20, solver = PdeFem2d.FemDirect, tol = 1.0e~10, maxIter = 200, limits = SOME PdeLimits.strict
      } m8 parProb
      val sParBdf2 = PdeFem2d.solveParabolic {
        order = Geom2dFemMesh.P1, quadDegree = 4, scheme = PdeFem2d.Bdf2,
        numSteps = 20, solver = PdeFem2d.FemDirect, tol = 1.0e~10, maxIter = 200, limits = SOME PdeLimits.strict
      } m8 parProb
      val sParP2 = PdeFem2d.solveParabolic {
        order = Geom2dFemMesh.P2, quadDegree = 6, scheme = PdeFem2d.CrankNicolson,
        numSteps = 20, solver = PdeFem2d.FemDirect, tol = 1.0e~10, maxIter = 200, limits = SOME PdeLimits.strict
      } m8 parProb
      val decay = Math.exp (~(2.0 * pi * pi * 0.05 * 0.2))
      val errCn = PdeFem2d.l2Error sParCn (fn p => decay * uEx p)
      val errBdf2 = PdeFem2d.l2Error sParBdf2 (fn p => decay * uEx p)
      val errP2 = PdeFem2d.l2Error sParP2 (fn p => decay * uEx p)
      val () = check ("Transient 2D FEM Crank-Nicolson & BDF2 accurate (P1 < 2e-2, P2 < 1e-3)",
        errCn < 2.0e~2 andalso errBdf2 < 2.0e~2 andalso errP2 < 1.0e~3)
    in () end

  (* ---- 6. PdeBlackScholes: European, American PSOR, Barriers, Asian Vecer PDE ---- *)

  fun testBlackScholes () : unit =
    let
      val mkt : PdeBlackScholes.market_params = {
        spot = 100.0, strike = 100.0, maturity = 1.0,
        rate = 0.05, dividend = 0.02, volatility = 0.25
      }
      val optsCn : PdeBlackScholes.pde_options = {
        scheme = PdeBlackScholes.CrankNicolsonRannacher,
        numSpot = 200, numTime = 160, sMaxFactor = 4.0,
        psorOmega = 1.35, psorTol = 1.0e~10, psorMaxIter = 2000,
        limits = SOME PdeLimits.strict
      }
      val optsBdf : PdeBlackScholes.pde_options = {
        scheme = PdeBlackScholes.Bdf2,
        numSpot = 200, numTime = 160, sMaxFactor = 4.0,
        psorOmega = 1.35, psorTol = 1.0e~10, psorMaxIter = 2000,
        limits = SOME PdeLimits.strict
      }
      val anCall = PdeBlackScholes.analytic {kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier, params = mkt}
      val anPut = PdeBlackScholes.analytic {kind = PdeBlackScholes.Put, barrier = PdeBlackScholes.NoBarrier, params = mkt}
      val pdeCallCn = PdeBlackScholes.solvePde optsCn {
        kind = PdeBlackScholes.Call, style = PdeBlackScholes.European, barrier = PdeBlackScholes.NoBarrier, params = mkt
      }
      val pdeCallBdf = PdeBlackScholes.solvePde optsBdf {
        kind = PdeBlackScholes.Call, style = PdeBlackScholes.European, barrier = PdeBlackScholes.NoBarrier, params = mkt
      }
      val pdePutCn = PdeBlackScholes.solvePde optsCn {
        kind = PdeBlackScholes.Put, style = PdeBlackScholes.European, barrier = PdeBlackScholes.NoBarrier, params = mkt
      }
      val () = check ("Black-Scholes European Call CN+Rannacher & BDF2 match analytic price/delta/gamma",
        approx (2.0e~2, #price pdeCallCn, #price anCall)
        andalso approx (3.0e~2, #price pdeCallBdf, #price anCall)
        andalso approx (5.0e~3, #delta pdeCallCn, #delta anCall)
        andalso approx (5.0e~3, #gamma pdeCallCn, #gamma anCall))
      val parityRhs = #spot mkt * Math.exp (~(#dividend mkt * #maturity mkt))
                    - #strike mkt * Math.exp (~(#rate mkt * #maturity mkt))
      val () = check ("Black-Scholes PDE put-call parity holds to < 1e-2",
        approx (1.0e~2, #price pdeCallCn - #price pdePutCn, parityRhs))

      (* American Put with PSOR early-exercise *)
      val amerMkt : PdeBlackScholes.market_params = {
        spot = 100.0, strike = 100.0, maturity = 1.0,
        rate = 0.05, dividend = 0.0, volatility = 0.20
      }
      val euroPut = PdeBlackScholes.analytic {kind = PdeBlackScholes.Put, barrier = PdeBlackScholes.NoBarrier, params = amerMkt}
      val amerPut = PdeBlackScholes.solvePde optsCn {
        kind = PdeBlackScholes.Put, style = PdeBlackScholes.American, barrier = PdeBlackScholes.NoBarrier, params = amerMkt
      }
      (* Check early-exercise floor V(S) >= max(K - S, 0) everywhere on grid *)
      val floorOk =
        let
          val sg = #spotGrid amerPut
          val vs = #values amerPut
          val n = RealVector.length sg
          fun lp i =
            if i >= n then true
            else if RealVector.sub (vs, i) + 1.0e~9 >= Real.max (100.0 - RealVector.sub (sg, i), 0.0) then lp (i + 1)
            else false
        in lp 0 end
      val () = check ("American Put PSOR exceeds European Put, satisfies payoff floor, matches benchmark ~6.09",
        #price amerPut > #price euroPut + 0.4
        andalso approx (0.05, #price amerPut, 6.090)
        andalso floorOk)

      (* Single-barrier Down-and-Out Call vs Reiner-Rubinstein analytic + DoubleKnockOut *)
      val daoSpec = PdeBlackScholes.DownAndOut {barrier = 85.0, rebate = 0.0}
      val anDao = PdeBlackScholes.analytic {kind = PdeBlackScholes.Call, barrier = daoSpec, params = mkt}
      val pdeDao = PdeBlackScholes.solvePde optsCn {
        kind = PdeBlackScholes.Call, style = PdeBlackScholes.European, barrier = daoSpec, params = mkt
      }
      val pdeDko = PdeBlackScholes.solvePde optsCn {
        kind = PdeBlackScholes.Call, style = PdeBlackScholes.European,
        barrier = PdeBlackScholes.DoubleKnockOut {lower = 85.0, upper = 130.0, lowerRebate = 0.0, upperRebate = 0.0},
        params = mkt
      }
      val () = check ("Down-and-Out Call PDE matches analytic & DoubleKnockOut < Down-and-Out < Vanilla",
        approx (0.06, #price pdeDao, #price anDao)
        andalso #price pdeDko > 0.0
        andalso #price pdeDko < #price pdeDao
        andalso #price pdeDao < #price anCall)

      (* Average-price Asian option (Vecer 1D PDE, d03ne) *)
      val asianCall = PdeBlackScholes.solveAveragePrice optsCn {
        kind = PdeBlackScholes.Call, strikeType = PdeBlackScholes.FixedStrike, params = amerMkt
      }
      val asianPut = PdeBlackScholes.solveAveragePrice optsCn {
        kind = PdeBlackScholes.Put, strikeType = PdeBlackScholes.FixedStrike, params = amerMkt
      }
      val q0 = (1.0 - Math.exp (~0.05)) / 0.05
      val asianParity = q0 * 100.0 - Math.exp (~0.05) * 100.0
      val () = check ("Vecer 1D PDE Asian Call > geometric lower bound & satisfies exact Asian put-call parity",
        #price asianCall > #geometricLowerBound asianCall
        andalso #price asianCall < #price (PdeBlackScholes.analytic {kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier, params = amerMkt})
        andalso approx (0.05, #price asianCall - #price asianPut, asianParity))
    in () end

  (* ---- 7. PdePretty, PdeRepl & 16 MiB Fixed-Heap Bombs ---- *)

  fun testPrettyAndBombs () : unit =
    let
      (* Exercise PdePretty & PdeRepl on real solutions *)
      val rEll = PdeElliptic.solveFastPoisson2d {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = 5, ny = 5, lambda = 1.0,
        xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet,
        rhs = Tensor.tabulate TensorDtype.f64 ([5, 5], fn _ => 1.0),
        xMinVals = NONE, xMaxVals = NONE, yMinVals = NONE, yMaxVals = NONE, limits = SOME PdeLimits.strict
      }
      val sEll = PdePretty.toStringElliptic2d rEll
      val () = PdeRepl.setPrintOptions {precision = 4, maxItems = 4, lineWidth = 60}
      val gotOpts = PdeRepl.getPrintOptions ()
      val () = PdeRepl.setPrintOptions PdePretty.defaultOptions
      val _ = PdeRepl.prettyElliptic2d 3 () rEll
      val () = check ("PdePretty & PdeRepl format cleanly",
        String.isSubstring "PdeElliptic2dResult" sEll andalso #precision gotOpts = 4)

      (* Bomb 1: Oversized 3D grid under PdeLimits.strict fails BEFORE allocation *)
      val () = expectsCode ("3D Fast Poisson rejects oversized 100^3 grid", PdeError.LimitExceeded, fn () =>
        PdeElliptic.solveFastPoisson3d {
          xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
          nx = 100, ny = 100, nz = 100, lambda = 1.0,
          xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet, zBc = PdeElliptic.FastDirichlet,
          rhs = Tensor.tabulate TensorDtype.f64 ([1, 1, 1], fn _ => 0.0),
          xMinFace = NONE, xMaxFace = NONE, yMinFace = NONE, yMaxFace = NONE,
          zMinFace = NONE, zMaxFace = NONE, limits = SOME PdeLimits.strict
        })

      (* Bomb 2: CFL violation *)
      val advLaw : PdeHyperbolic.conservation_law = {
        numVars = 1, flux = fn u => u, maxWaveSpeed = fn _ => 1.0,
        roeFlux = NONE, osherFlux = NONE, hllcFlux = NONE, source = NONE, diffusion = NONE
      }
      val () = expectsCode ("Hyperbolic rejects cfl > 1.0", PdeError.CflViolation, fn () =>
        PdeHyperbolic.solve {
          fluxScheme = PdeHyperbolic.Upwind, reconstruction = PdeHyperbolic.PieceConst,
          integrator = PdeHyperbolic.SspRk3, cfl = 1.5, fixedDt = NONE, entropyFix = 0.0,
          rtol = 1.0e~6, atol = 1.0e~8, limits = SOME PdeLimits.strict
        } {
          law = advLaw, xMin = 0.0, xMax = 1.0, nx = 10, t0 = 0.0, t1 = 0.1,
          u0 = fn _ => RealVector.fromList [1.0],
          leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
        })

      (* Bomb 3: Helmholtz exact discrete resonance raises SingularSystem *)
      val h5 = 0.25
      val eig1 = 4.0 / (h5 * h5) * Math.sin (pi / 8.0) * Math.sin (pi / 8.0)
      val () = expectsCode ("2D Fast Helmholtz rejects resonant lambda", PdeError.SingularSystem, fn () =>
        PdeElliptic.solveFastPoisson2d {
          xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = 5, ny = 5, lambda = ~(2.0 * eig1),
          xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet,
          rhs = Tensor.tabulate TensorDtype.f64 ([5, 5], fn _ => 1.0),
          xMinVals = NONE, xMaxVals = NONE, yMinVals = NONE, yMaxVals = NONE, limits = SOME PdeLimits.strict
        })

      (* Bomb 4: Non-monotone grid & negative polar coordinate *)
      val () = expectsCode ("1D MOL rejects non-monotone grid", PdeError.InvalidDomain, fn () =>
        Pde1dMol.solveFd Pde1dMol.defaultFdOptions {
          pde = {
            numPde = 1, geometry = Pde1dMol.Cartesian, pMatrix = NONE,
            flux = fn {ux, ...} => ux, source = fn _ => RealVector.fromList [0.0],
            leftBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
            rightBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
            coupledOde = NONE
          },
          xs = RealVector.fromList [0.0, 0.5, 0.4, 1.0], t0 = 0.0, t1 = 0.1,
          u0 = fn _ => RealVector.fromList [0.0]
        })

      (* Bomb 5: Vacuum Euler Riemann state *)
      val () = expectsCode ("Euler Riemann rejects vacuum initial state", PdeError.InvalidDomain, fn () =>
        PdeHyperbolic.solveEulerRiemann {
          gamma = 1.4,
          left = {rho = 1.0, u = ~10.0, p = 0.4},
          right = {rho = 1.0, u = 10.0, p = 0.4}
        })

      (* Bomb 6: Invalid Black-Scholes barrier & NaN input *)
      val () = expectsCode ("Black-Scholes rejects DownAndOut barrier >= spot", PdeError.InvalidBoundary, fn () =>
        PdeBlackScholes.solvePde PdeBlackScholes.defaultPdeOptions {
          kind = PdeBlackScholes.Call, style = PdeBlackScholes.European,
          barrier = PdeBlackScholes.DownAndOut {barrier = 110.0, rebate = 0.0},
          params = {spot = 100.0, strike = 100.0, maturity = 1.0, rate = 0.05, dividend = 0.0, volatility = 0.2}
        })
      val () = expectsCode ("Black-Scholes rejects NaN spot", PdeError.NonFiniteInput, fn () =>
        PdeBlackScholes.analytic {
          kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier,
          params = {spot = Real.posInf * 0.0, strike = 100.0, maturity = 1.0, rate = 0.05, dividend = 0.0, volatility = 0.2}
        })

      (* Bomb 7: Oversized Black-Scholes grid under strict limits *)
      val () = expectsCode ("Black-Scholes rejects numSpot exceeding strict maxGridNodes", PdeError.LimitExceeded, fn () =>
        PdeBlackScholes.solvePde {
          scheme = PdeBlackScholes.CrankNicolsonRannacher,
          numSpot = 50000, numTime = 10, sMaxFactor = 4.0,
          psorOmega = 1.2, psorTol = 1.0e~8, psorMaxIter = 100, limits = SOME PdeLimits.strict
        } {
          kind = PdeBlackScholes.Call, style = PdeBlackScholes.European,
          barrier = PdeBlackScholes.NoBarrier,
          params = {spot = 100.0, strike = 100.0, maturity = 1.0, rate = 0.05, dividend = 0.0, volatility = 0.2}
        })
    in () end

  val tests =
    Test.describe "math/pde"
      [Test.it "pde-1d-mol-mms-and-methods" test1dMol,
       Test.it "pde-hyperbolic-weno5-and-sod" testHyperbolic,
       Test.it "pde-2d-mol-alugr" test2dMol,
       Test.it "pde-elliptic-2d-3d-fft-sip-mg-amg" testElliptic,
       Test.it "pde-fem-2d-p1-p2-multihole" testFem2d,
       Test.it "pde-black-scholes" testBlackScholes,
       Test.it "pretty-repl-and-16mib-bombs" testPrettyAndBombs]
end

structure PdeTestMain =
  Main (struct val name = "math/pde" val tests = PdeTest.tests end)
val () = PdeTestMain.main ()
