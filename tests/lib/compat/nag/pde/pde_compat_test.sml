(* libraries: test/unit math/float tensor sparse fft geom2d mesh math/diffeq math/pde compat/nag/pde *)
(* End-to-end acceptance suite exercising ALL 25 NAG Mark 31.1 Chapter D03
   routines and ALL 8 Chapter D06 routines together with every descriptive
   `nag_pde_*` and `nag_mesh2d_*` long-name alias in `lib/compat/nag/pde`. *)
structure NagPdeCompatTest =
struct
  val check = Expect.that
  val pi = 3.14159265358979323846

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun maxDiffTen (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val va = Tensor.toRealVector a
      val vb = Tensor.toRealVector b
      val n = RealVector.length va
      fun lp (i, m) =
        if i >= n then m
        else let val d = Real.abs (RealVector.sub (va, i) - RealVector.sub (vb, i))
             in lp (i + 1, if d > m then d else m) end
    in lp (0, 0.0) end

  fun linspace (a : real, b : real, n : int) : RealVector.vector =
    let val h = (b - a) / Real.fromInt (n - 1)
    in RealVector.tabulate (n, fn i => a + Real.fromInt i * h) end

  fun testNagD03 () : unit =
    let
      (* 1. Elliptic D03EA-D03EF, D03FA, D03UA + aliases *)
      val prob2 : PdeElliptic.elliptic_2d = {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = 9, ny = 9,
        a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, c = fn _ => 1.0,
        f = fn (x, y) => (2.0 * pi * pi + 1.0) * Math.sin (pi * x) * Math.sin (pi * y),
        leftBc = PdeElliptic.Dirichlet2d (fn _ => 0.0), rightBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        bottomBc = PdeElliptic.Dirichlet2d (fn _ => 0.0), topBc = PdeElliptic.Dirichlet2d (fn _ => 0.0)
      }
      val asEe = NagD03.d03ee prob2
      val asEeA = NagD03.nag_pde_2d_elliptic_fd7 prob2
      val asEf = NagD03.d03ef prob2
      val asEfA = NagD03.nag_pde_2d_elliptic_fd5 prob2
      val () = check ("D03 d03ee/d03ef & aliases assemble identically",
        maxDiffTen (#rhs asEe, #rhs asEeA) < 1.0e~14
        andalso maxDiffTen (#rhs asEf, #rhs asEfA) < 1.0e~14)

      val sipOpts : PdeElliptic.sip_options = {
        alpha = 0.92, cyclicAlpha = true, omega = 1.0, tol = 1.0e~10, maxIter = 400, limits = SOME PdeLimits.strict
      }
      val rEa = NagD03.d03ea sipOpts (#stencil asEe)
      val rEaA = NagD03.nag_pde_2d_elliptic_sip sipOpts (#stencil asEe)
      val rEb = NagD03.d03eb sipOpts prob2
      val rEbA = NagD03.nag_pde_2d_elliptic_sip_iter sipOpts prob2
      val mgOpts : PdeElliptic.mg_options = {
        solver = PdeElliptic.GeometricMg PdeElliptic.VCycle, preSmooth = 2, postSmooth = 2,
        tol = 1.0e~10, maxIter = 50, limits = SOME PdeLimits.strict
      }
      val rEd = NagD03.d03ed mgOpts prob2
      val rEdA = NagD03.nag_pde_2d_elliptic_mg mgOpts prob2
      val () = check ("D03 d03ea/eb/ed & aliases converge and agree",
        #converged rEa andalso #converged rEb andalso #converged rEd
        andalso maxDiffTen (#u rEa, #u rEaA) < 1.0e~14
        andalso maxDiffTen (#u rEb, #u rEbA) < 1.0e~14
        andalso maxDiffTen (#u rEd, #u rEdA) < 1.0e~14
        andalso maxDiffTen (#u rEa, #u rEd) < 1.0e~8)

      val n3 = 5
      val h3 = 0.25
      val rhs3 = Tensor.tabulate TensorDtype.f64 ([n3, n3, n3], fn [k, j, i] =>
        (3.0 * pi * pi + 1.0) * Math.sin (pi * Real.fromInt i * h3) * Math.sin (pi * Real.fromInt j * h3) * Math.sin (pi * Real.fromInt k * h3)
        | _ => 0.0)
      val faSpec = {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
        nx = n3, ny = n3, nz = n3, lambda = 1.0,
        xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet, zBc = PdeElliptic.FastDirichlet,
        rhs = rhs3, xMinFace = NONE, xMaxFace = NONE, yMinFace = NONE, yMaxFace = NONE,
        zMinFace = NONE, zMaxFace = NONE, limits = SOME PdeLimits.strict
      }
      val rFa = NagD03.d03fa faSpec
      val rFaA = NagD03.nag_pde_3d_helmholtz_fft faSpec
      val prob3 : PdeElliptic.elliptic_3d = {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
        nx = n3, ny = n3, nz = n3,
        a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, bz = fn _ => 0.0, c = fn _ => 1.0,
        f = fn (x, y, z) => (3.0 * pi * pi + 1.0) * Math.sin (pi * x) * Math.sin (pi * y) * Math.sin (pi * z),
        xMinBc = PdeElliptic.Dirichlet3d (fn _ => 0.0), xMaxBc = PdeElliptic.Dirichlet3d (fn _ => 0.0),
        yMinBc = PdeElliptic.Dirichlet3d (fn _ => 0.0), yMaxBc = PdeElliptic.Dirichlet3d (fn _ => 0.0),
        zMinBc = PdeElliptic.Dirichlet3d (fn _ => 0.0), zMaxBc = PdeElliptic.Dirichlet3d (fn _ => 0.0)
      }
      val st3 = #stencil (PdeElliptic.assemble3d prob3)
      val rEc = NagD03.d03ec sipOpts st3
      val rEcA = NagD03.nag_pde_3d_elliptic_sip sipOpts st3
      val rUa = NagD03.d03ua mgOpts prob3
      val rUaA = NagD03.nag_pde_3d_elliptic_mg mgOpts prob3
      val () = check ("D03 d03ec/fa/ua & aliases agree on 3D Helmholtz",
        #converged rEc andalso #converged rFa andalso #converged rUa
        andalso maxDiffTen (#u rFa, #u rFaA) < 1.0e~14
        andalso maxDiffTen (#u rEc, #u rEcA) < 1.0e~14
        andalso maxDiffTen (#u rUa, #u rUaA) < 1.0e~14
        andalso maxDiffTen (#u rFa, #u rEc) < 1.0e~8
        andalso maxDiffTen (#u rFa, #u rUa) < 1.0e~8)

      (* 2. Black-Scholes D03NC, D03ND, D03NE + aliases *)
      val mkt : PdeBlackScholes.market_params = {
        spot = 100.0, strike = 100.0, maturity = 1.0, rate = 0.05, dividend = 0.0, volatility = 0.2
      }
      val bsOpts : PdeBlackScholes.pde_options = {
        scheme = PdeBlackScholes.CrankNicolsonRannacher, numSpot = 120, numTime = 80, sMaxFactor = 4.0,
        psorOmega = 1.3, psorTol = 1.0e~9, psorMaxIter = 1000, limits = SOME PdeLimits.strict
      }
      val rNc = NagD03.d03nc bsOpts {kind = PdeBlackScholes.Call, style = PdeBlackScholes.European, barrier = PdeBlackScholes.NoBarrier, params = mkt}
      val rNcA = NagD03.nag_pde_1d_blackscholes_fd bsOpts {kind = PdeBlackScholes.Call, style = PdeBlackScholes.European, barrier = PdeBlackScholes.NoBarrier, params = mkt}
      val rNd = NagD03.d03nd {kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier, params = mkt}
      val rNdA = NagD03.nag_pde_1d_blackscholes_analytic {kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier, params = mkt}
      val rNe = NagD03.d03ne bsOpts {kind = PdeBlackScholes.Call, strikeType = PdeBlackScholes.FixedStrike, params = mkt}
      val rNeA = NagD03.nag_pde_1d_blackscholes_asian bsOpts {kind = PdeBlackScholes.Call, strikeType = PdeBlackScholes.FixedStrike, params = mkt}
      val () = check ("D03 d03nc/nd/ne & aliases price Vanilla & Asian calls accurately",
        approx (1.0e~12, #price rNc, #price rNcA)
        andalso approx (1.0e~12, #price rNd, #price rNdA)
        andalso approx (1.0e~12, #price rNe, #price rNeA)
        andalso approx (0.04, #price rNc, #price rNd)
        andalso #price rNe > #geometricLowerBound rNe)

      (* 3. 1D Parabolic/DAE MOL D03PC, D03PD, D03PH, D03PP, D03PR + aliases *)
      val heatPde : Pde1dMol.flux_pde = {
        numPde = 1, geometry = Pde1dMol.Cartesian, pMatrix = NONE,
        flux = fn {ux, ...} => RealVector.fromList [0.1 * RealVector.sub (ux, 0)],
        source = fn _ => RealVector.fromList [0.0],
        leftBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde1dMol.Dirichlet (fn _ => RealVector.fromList [0.0]),
        coupledOde = NONE
      }
      val fdSpec = {pde = heatPde, xs = linspace (0.0, 1.0, 17), t0 = 0.0, t1 = 0.1,
                    u0 = fn x => RealVector.fromList [Math.sin (pi * x)]}
      val rPc = NagD03.d03pc Pde1dMol.defaultFdOptions fdSpec
      val rPcA = NagD03.nag_pde_1d_parab_fd Pde1dMol.defaultFdOptions fdSpec
      val rPh = NagD03.d03ph Pde1dMol.defaultFdOptions fdSpec
      val rPhA = NagD03.nag_pde_1d_parab_dae_fd Pde1dMol.defaultFdOptions fdSpec
      val colSpec = {pde = heatPde, breakpoints = linspace (0.0, 1.0, 5), t0 = 0.0, t1 = 0.1,
                     u0 = fn x => RealVector.fromList [Math.sin (pi * x)]}
      val rPd = NagD03.d03pd Pde1dMol.defaultCollocationOptions colSpec
      val rPdA = NagD03.nag_pde_1d_parab_coll Pde1dMol.defaultCollocationOptions colSpec
      val rPp = NagD03.d03pp Pde1dMol.defaultMovingMeshOptions fdSpec
      val rPpA = NagD03.nag_pde_1d_parab_remesh_fd Pde1dMol.defaultMovingMeshOptions fdSpec
      val kelSpec = {
        numVars = 2, numLeftBc = 1,
        residual = fn {u, ux, ut, ...} =>
          RealVector.fromList [RealVector.sub (ut, 0) - 0.1 * RealVector.sub (ux, 1),
                               RealVector.sub (u, 1) - RealVector.sub (ux, 0)],
        leftBc = fn (_, u) => RealVector.fromList [RealVector.sub (u, 0)],
        rightBc = fn (_, u) => RealVector.fromList [RealVector.sub (u, 0)],
        xs = linspace (0.0, 1.0, 17), t0 = 0.0, t1 = 0.1,
        u0 = fn x => RealVector.fromList [Math.sin (pi * x), pi * Math.cos (pi * x)]
      }
      val kelOpts : Pde1dMol.keller_options = {numSteps = 20, newtonTol = 1.0e~9, maxNewtonIter = 15, limits = SOME PdeLimits.strict}
      val rPr = NagD03.d03pr kelOpts kelSpec
      val rPrA = NagD03.nag_pde_1d_parab_keller kelOpts kelSpec
      val exMid = Math.exp (~(pi * pi * 0.01))
      val () = check ("D03 d03pc/pd/ph/pp/pr & aliases match exact 1D heat at x=0.5",
        approx (1.0e~12, RealVector.sub (#evalAt rPc 0.5, 0), RealVector.sub (#evalAt rPcA 0.5, 0))
        andalso approx (1.0e~12, RealVector.sub (#evalAt rPh 0.5, 0), RealVector.sub (#evalAt rPhA 0.5, 0))
        andalso approx (1.0e~12, RealVector.sub (#evalAt rPd 0.5, 0), RealVector.sub (#evalAt rPdA 0.5, 0))
        andalso approx (1.0e~12, RealVector.sub (#evalAt rPp 0.5, 0), RealVector.sub (#evalAt rPpA 0.5, 0))
        andalso approx (1.0e~12, RealVector.sub (#evalAt rPr 0.5, 0), RealVector.sub (#evalAt rPrA 0.5, 0))
        andalso approx (5.0e~3, RealVector.sub (#evalAt rPc 0.5, 0), exMid)
        andalso approx (2.0e~3, RealVector.sub (#evalAt rPd 0.5, 0), exMid)
        andalso approx (5.0e~3, RealVector.sub (#evalAt rPr 0.5, 0), exMid))

      (* 4. 1D Hyperbolic D03PF, D03PL, D03PS, D03PU-D03PX + aliases *)
      val advLaw : PdeHyperbolic.conservation_law = {
        numVars = 1, flux = fn u => u, maxWaveSpeed = fn _ => 1.0,
        roeFlux = NONE, osherFlux = NONE, hllcFlux = NONE, source = NONE, diffusion = NONE
      }
      val hypSpec = {
        law = advLaw, xMin = 0.0, xMax = 1.0, nx = 24, t0 = 0.0, t1 = 0.1,
        u0 = fn x => RealVector.fromList [Math.sin (2.0 * pi * x)],
        leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
      }
      val rPf = NagD03.d03pf PdeHyperbolic.defaultOptions hypSpec
      val rPfA = NagD03.nag_pde_1d_hyp_conv_diff PdeHyperbolic.defaultOptions hypSpec
      val rPl = NagD03.d03pl PdeHyperbolic.defaultOptions hypSpec
      val rPlA = NagD03.nag_pde_1d_hyp_remesh PdeHyperbolic.defaultOptions hypSpec
      val rPs = NagD03.d03ps PdeHyperbolic.defaultOptions hypSpec
      val rPsA = NagD03.nag_pde_1d_hyp_keller_upwind PdeHyperbolic.defaultOptions hypSpec
      val sodArg = {gamma = 1.4, left = {rho = 1.0, u = 0.0, p = 1.0}, right = {rho = 0.125, u = 0.0, p = 0.1}}
      val fPu = NagD03.d03pu sodArg
      val fPuA = NagD03.nag_pde_1d_euler_roe sodArg
      val fPv = NagD03.d03pv sodArg
      val fPvA = NagD03.nag_pde_1d_euler_osher sodArg
      val fPw = NagD03.d03pw sodArg
      val fPwA = NagD03.nag_pde_1d_euler_hll sodArg
      val rPx = NagD03.d03px sodArg
      val rPxA = NagD03.nag_pde_1d_euler_exact sodArg
      val () = check ("D03 d03pf/pl/ps/pu/pv/pw/px & aliases execute and match",
        approx (1.0e~12, RealVector.sub (#finalMass rPf, 0), RealVector.sub (#finalMass rPfA, 0))
        andalso approx (1.0e~12, RealVector.sub (#finalMass rPl, 0), RealVector.sub (#finalMass rPlA, 0))
        andalso approx (1.0e~12, RealVector.sub (#finalMass rPs, 0), RealVector.sub (#finalMass rPsA, 0))
        andalso approx (1.0e~12, RealVector.sub (fPu, 0), RealVector.sub (fPuA, 0))
        andalso approx (1.0e~12, RealVector.sub (fPv, 0), RealVector.sub (fPvA, 0))
        andalso approx (1.0e~12, RealVector.sub (fPw, 0), RealVector.sub (fPwA, 0))
        andalso approx (1.0e~5, #pStar rPx, 0.303130)
        andalso approx (1.0e~12, #pStar rPx, #pStar rPxA))

      (* 5. 2D ALUGR MOL D03RA, D03RB + aliases *)
      val p2d : Pde2dMol.problem = {
        numPde = 1, xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = 9, ny = 9, t0 = 0.0, t1 = 0.05,
        pde = fn {uxx, uyy, ...} => RealVector.fromList [0.05 * (RealVector.sub (uxx, 0) + RealVector.sub (uyy, 0))],
        u0 = fn (x, y) => RealVector.fromList [Math.sin (pi * x) * Math.sin (pi * y)],
        leftBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        rightBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        bottomBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0]),
        topBc = Pde2dMol.Dirichlet2d (fn _ => RealVector.fromList [0.0])
      }
      val m2Opts : Pde2dMol.options = {
        method = Pde2dMol.Rosenbrock2, numSteps = 6, maxLevels = 1, spaceTol = 0.5,
        newtonTol = 1.0e~8, maxNewtonIter = 10, limits = SOME PdeLimits.strict
      }
      val rRa = NagD03.d03ra m2Opts p2d
      val rRaA = NagD03.nag_pde_2d_parab_alugr_init m2Opts p2d
      val rRb = NagD03.d03rb m2Opts rRa {t1 = 0.1, prob = p2d}
      val rRbA = NagD03.nag_pde_2d_parab_alugr_cont m2Opts rRaA {t1 = 0.1, prob = p2d}
      val () = check ("D03 d03ra/rb & aliases advance 2D MOL and continue identically",
        approx (1.0e~12, RealVector.sub (#evalAt rRa (0.5, 0.5), 0), RealVector.sub (#evalAt rRaA (0.5, 0.5), 0))
        andalso approx (1.0e~12, RealVector.sub (#evalAt rRb (0.5, 0.5), 0), RealVector.sub (#evalAt rRbA (0.5, 0.5), 0))
        andalso approx (1.0e~2, RealVector.sub (#evalAt rRb (0.5, 0.5), 0), Math.exp (~(2.0 * pi * pi * 0.005))))
    in () end

  fun testNagD06 () : unit =
    let
      val sq = Geom2dFemMesh.PolyLoop (Vector.fromList [
        {x = 0.0, y = 0.0}, {x = 1.0, y = 0.0}, {x = 1.0, y = 1.0}, {x = 0.0, y = 1.0}
      ])
      val bCfg : Geom2dFemMesh.boundary_config = {
        exterior = sq, holes = [], sizing = fn _ => 0.35,
        minEdgeLength = SOME 0.1, maxEdgeLength = SOME 0.5,
        exteriorMarker = 1, holeMarkers = [], maxVertices = 200
      }
      val pslg = NagD06.d06ba bCfg
      val pslgA = NagD06.nag_mesh2d_bound bCfg
      val () = check ("D06 d06ba & alias discretize boundary identically",
        Vector.length (#points pslg) = Vector.length (#points pslgA))

      val mAa = NagD06.d06aa pslg
      val mAaA = NagD06.nag_mesh2d_inc pslg
      val refOpts : Geom2dFemMesh.refine_options = {
        minAngleDeg = 26.0, maxArea = SOME 0.08, sizing = NONE,
        maxVertices = 300, maxTriangles = 600, allowBoundarySplit = true
      }
      val mAb = NagD06.d06ab refOpts pslg
      val mAbA = NagD06.nag_mesh2d_delaunay refOpts pslg
      val afOpts = Geom2dFemMesh.defaultAdvancingFrontOptions (fn _ => 0.35)
      val mAc = NagD06.d06ac afOpts pslg
      val mAcA = NagD06.nag_mesh2d_front afOpts pslg
      val () = check ("D06 d06aa/ab/ac & aliases build valid quality meshes",
        Vector.length (#triangles mAa) = Vector.length (#triangles mAaA)
        andalso Vector.length (#triangles mAb) = Vector.length (#triangles mAbA)
        andalso Vector.length (#triangles mAc) = Vector.length (#triangles mAcA)
        andalso #allPositiveOrientation (Geom2dFemMesh.meshQuality mAb)
        andalso #allPositiveOrientation (Geom2dFemMesh.meshQuality mAc))

      val mCa = NagD06.d06ca Geom2dFemMesh.defaultSmoothOptions mAb
      val mCaA = NagD06.nag_mesh2d_smooth Geom2dFemMesh.defaultSmoothOptions mAb
      val spCb = NagD06.d06cb Geom2dFemMesh.P2 mCa
      val spCbA = NagD06.nag_mesh2d_sparsity Geom2dFemMesh.P2 mCa
      val transMat = Geom2d.translate (1.0, 0.0)
      val mRight = NagD06.d06da transMat mAa
      val mRightA = NagD06.nag_mesh2d_trans transMat mAa
      val mJoin = NagD06.d06db {tolerance = 1.0e~6} (mAa, mRight)
      val mJoinA = NagD06.nag_mesh2d_join {tolerance = 1.0e~6} (mAa, mRightA)
      val () = check ("D06 d06ca/cb/da/db & aliases smooth, extract sparsity, transform, and join",
        Vector.length (#points mCa) = Vector.length (#points mCaA)
        andalso #nnz spCb = #nnz spCbA
        andalso #numNodes spCb > Vector.length (#points mCa)
        andalso Vector.length (#triangles mJoin) = 2 * Vector.length (#triangles mAa)
        andalso Vector.length (#triangles mJoin) = Vector.length (#triangles mJoinA))
    in () end

  val tests =
    Test.describe "compat/nag/pde"
      [Test.it "nag-d03-all-25-routines-and-aliases" testNagD03,
       Test.it "nag-d06-all-8-routines-and-aliases" testNagD06]
end

structure NagPdeCompatTestMain =
  Main (struct val name = "compat/nag/pde" val tests = NagPdeCompatTest.tests end)
val () = NagPdeCompatTestMain.main ()
