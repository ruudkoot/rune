(* libraries: test/unit collections random math/float tensor geom2d mesh simplex math/interp *)
(* Comprehensive verification suite for `lib/math/interp`:
   - Interp1d (Berrut-Trefethen barycentric, Chebyshev, Floater-Hormann,
     osculatory Newton-Hermite, arbitrary-degree banded B-splines)
   - InterpGrid (nD nearest/linear/Catmull-Rom/C2 bicubic/tensor B-spline,
     batch eval, analytical gradients, exact box integration)
   - InterpScattered (KD-tree, 2D/3D/4D Renka Shepard, RBF TPS/MQ/Gaussian/
     Polyharmonic/Wendland, 2D/3D Delaunay linear, 2D C1 Clough-Tocher,
     2D Sibson natural-neighbor)
   - BSplineFit (1D/2D fixed-knot LS, Dierckx FITPACK smoothing, derivatives,
     exact de Boor integration, shape-constrained QP)
   - ChebFit (1D/2D Forsythe LS, Clenshaw, deriv, antideriv, monomial bridge)
   - MinimaxFit (Barrodale-Roberts L1, Barrodale-Phillips Linf + FloatSimplex
     strong duality, continuous second Remez exchange equioscillation)
   - RationalApprox (GGT Robust Pade + Froissart deflation, real & complex AAA)
   - InterpPretty / InterpRepl & 16 MiB fixed-heap limit/degenerate bombs. *)
structure InterpTest =
struct
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : InterpError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle InterpError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ InterpError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected InterpError." ^ InterpError.codeToString expected)
    end

  fun expectsAnyInterpError (label : string, thunk : unit -> 'a) : unit =
    let
      val raised =
        (ignore (thunk ()); false)
        handle InterpError.Error _ => true
    in
      check (label, raised)
    end

  (* ---- 1. Interp1d ---- *)

  fun testInterp1d () : unit =
    let
      (* SciPy BarycentricInterpolator cross-check *)
      val xs = RealVector.fromList [0.0, 0.4, 1.0, 1.7, 2.5]
      val ys = RealVector.map (fn x => Math.sin x + 0.2 * x * x) xs
      val bl = Interp1d.barycentricLagrange {xs = xs, ys = ys, limits = NONE}
      val qs = [0.2, 0.75, 1.35, 2.1]
      val scipyRef = [0.20617363239398434, 0.7945644255271267, 1.3396476272703244, 1.7466087372986452]
      val () = ListPair.app (fn (q, refV) =>
        check ("barycentricLagrange matches SciPy at " ^ Real.toString q,
          approx (1.0e~12, Interp1d.eval (bl, q), refV))) (qs, scipyRef)
      (* Batch eval *)
      val batchOut = Interp1d.evalBatch (bl, Tensor.fromRealVector ([2, 2], RealVector.fromList qs))
      val () = check ("barycentricLagrange evalBatch shape", Tensor.shape batchOut = [2, 2])
      val () = check ("barycentricLagrange evalBatch val",
        approx (1.0e~12, Tensor.get (batchOut, [1, 0]), List.nth (scipyRef, 2)))

      (* Exact polynomial derivatives at nodes and non-nodes *)
      fun poly3 x = 1.5 - 2.0 * x + 0.75 * x * x - 0.3 * x * x * x
      fun dPoly3 x = ~2.0 + 1.5 * x - 0.9 * x * x
      fun d2Poly3 x = 1.5 - 1.8 * x
      val pXs = RealVector.fromList [~1.5, ~0.4, 0.3, 1.2, 2.1]
      val pYs = RealVector.map poly3 pXs
      val bp = Interp1d.barycentricLagrange {xs = pXs, ys = pYs, limits = NONE}
      val () = check ("barycentricLagrange poly3 deriv at node",
        approx (1.0e~11, Interp1d.deriv (bp, 0.3), dPoly3 0.3))
      val () = check ("barycentricLagrange poly3 2nd deriv at node",
        approx (1.0e~10, Interp1d.derivOrder (bp, 2, 0.3), d2Poly3 0.3))
      val () = check ("barycentricLagrange poly3 2nd deriv off node",
        approx (1.0e~10, Interp1d.derivOrder (bp, 2, 0.8), d2Poly3 0.8))
      val exactInt =
        let fun F x = 1.5 * x - x * x + 0.25 * x * x * x - 0.075 * x * x * x * x
        in F 2.0 - F (~1.0) end
      val () = check ("barycentricLagrange poly3 integral",
        approx (1.0e~11, Interp1d.integrate (bp, ~1.0, 2.0), exactInt))

      (* Chebyshev barycentric on Runge function: zero Runge blowup *)
      fun runge x = 1.0 / (1.0 + 25.0 * x * x)
      val cNodes2 = Interp1d.chebyshevNodes {a = ~1.0, b = 1.0, n = 65, kind = Interp1d.ChebSecondKind}
      val cRunge2 = Interp1d.barycentricChebyshev {
        a = ~1.0, b = 1.0, ys = RealVector.map runge cNodes2,
        kind = Interp1d.ChebSecondKind, limits = NONE
      }
      val () = check ("barycentricChebyshev (2nd kind) Runge accuracy < 1e-5",
        approx (1.0e~5, Interp1d.eval (cRunge2, 0.73), runge 0.73)
        andalso approx (1.0e~5, Interp1d.eval (cRunge2, ~0.17), runge (~0.17)))
      val cNodes1 = Interp1d.chebyshevNodes {a = ~1.0, b = 1.0, n = 64, kind = Interp1d.ChebFirstKind}
      val cRunge1 = Interp1d.barycentricChebyshev {
        a = ~1.0, b = 1.0, ys = RealVector.map runge cNodes1,
        kind = Interp1d.ChebFirstKind, limits = NONE
      }
      val () = check ("barycentricChebyshev (1st kind) Runge accuracy < 1e-5",
        approx (1.0e~5, Interp1d.eval (cRunge1, 0.42), runge 0.42))

      (* Floater-Hormann rational interpolation on equispaced Runge nodes (pole-free!) *)
      val eqXs = RealVector.tabulate (25, fn i => ~1.0 + 2.0 * Real.fromInt i / 24.0)
      val fh = Interp1d.barycentricRational {xs = eqXs, ys = RealVector.map runge eqXs, order = 4, limits = NONE}
      val () = check ("Floater-Hormann Runge pole-free accuracy",
        approx (5.0e~3, Interp1d.eval (fh, 0.85), runge 0.85)
        andalso approx (5.0e~3, Interp1d.eval (fh, ~0.37), runge (~0.37)))
      val fhPoly = Interp1d.barycentricRational {xs = eqXs, ys = RealVector.map poly3 eqXs, order = 3, limits = NONE}
      val () = check ("Floater-Hormann degree-3 exact reproduction",
        approx (1.0e~11, Interp1d.eval (fhPoly, 0.37), poly3 0.37)
        andalso approx (1.0e~10, Interp1d.deriv (fhPoly, 0.37), dPoly3 0.37))

      (* Osculatory Newton-Hermite matching 0th, 1st, 2nd derivatives (e01ae) *)
      fun poly5 x = 1.0 - 0.5 * x + 2.0 * x * x - x * x * x + 0.25 * x * x * x * x - 0.1 * x * x * x * x * x
      fun dp5 x = ~0.5 + 4.0 * x - 3.0 * x * x + x * x * x - 0.5 * x * x * x * x
      fun d2p5 x = 4.0 - 6.0 * x + 3.0 * x * x - 2.0 * x * x * x
      val hNodes = Vector.fromList [
        {x = ~1.0, derivs = RealVector.fromList [poly5 (~1.0), dp5 (~1.0), d2p5 (~1.0)]},
        {x = 0.5, derivs = RealVector.fromList [poly5 0.5, dp5 0.5]},
        {x = 2.0, derivs = RealVector.fromList [poly5 2.0]}
      ]
      val herm = Interp1d.hermite {nodes = hNodes, limits = NONE}
      val () = check ("Newton-Hermite exact degree-5 reproduction",
        approx (1.0e~11, Interp1d.eval (herm, 1.1), poly5 1.1)
        andalso approx (1.0e~11, Interp1d.deriv (herm, ~1.0), dp5 (~1.0))
        andalso approx (1.0e~10, Interp1d.derivOrder (herm, 2, ~1.0), d2p5 (~1.0))
        andalso approx (1.0e~10, Interp1d.derivOrder (herm, 2, 1.1), d2p5 1.1))

      (* Arbitrary-degree banded interpolating B-splines: degrees 1, 2, 3, 5 *)
      val spXs = RealVector.tabulate (11, fn i => Real.fromInt i * 0.3)
      val spYs3 = RealVector.map poly3 spXs
      val bsNotAKnot = Interp1d.bsplineInterp {xs = spXs, ys = spYs3, degree = 3, bc = Interp1d.NotAKnot, limits = NONE}
      val () = check ("bsplineInterp deg 3 NotAKnot exact poly3",
        approx (1.0e~11, Interp1d.eval (bsNotAKnot, 1.37), poly3 1.37)
        andalso approx (1.0e~10, Interp1d.deriv (bsNotAKnot, 1.37), dPoly3 1.37)
        andalso approx (1.0e~10, Interp1d.derivOrder (bsNotAKnot, 2, 1.37), d2Poly3 1.37))
      val bsClamped = Interp1d.bsplineInterp {
        xs = spXs, ys = spYs3, degree = 3, bc = Interp1d.Clamped (dPoly3 0.0, dPoly3 3.0), limits = NONE
      }
      val () = check ("bsplineInterp deg 3 Clamped exact poly3 + exact integral",
        approx (1.0e~11, Interp1d.eval (bsClamped, 2.25), poly3 2.25)
        andalso approx (1.0e~11, Interp1d.integrate (bsClamped, 0.2, 2.7),
          let fun F x = 1.5 * x - x * x + 0.25 * x * x * x - 0.075 * x * x * x * x in F 2.7 - F 0.2 end))
      val bsDeg5 = Interp1d.bsplineInterp {
        xs = spXs, ys = RealVector.map poly5 spXs, degree = 5, bc = Interp1d.NotAKnot, limits = NONE
      }
      val () = check ("bsplineInterp deg 5 NotAKnot exact poly5",
        approx (1.0e~10, Interp1d.eval (bsDeg5, 1.63), poly5 1.63)
        andalso approx (1.0e~9, Interp1d.deriv (bsDeg5, 1.63), dp5 1.63))
      val bsNat = Interp1d.bsplineInterp {
        xs = spXs, ys = RealVector.map Math.sin spXs, degree = 3, bc = Interp1d.Natural, limits = NONE
      }
      val () = check ("bsplineInterp deg 3 Natural zero boundary 2nd deriv",
        approx (1.0e~10, Interp1d.derivOrder (bsNat, 2, 0.0), 0.0)
        andalso approx (1.0e~10, Interp1d.derivOrder (bsNat, 2, 3.0), 0.0))
      val perXs = RealVector.tabulate (13, fn i => (Real.fromInt i / 12.0) * 2.0 * FloatConst.pi)
      val bsPer = Interp1d.bsplineInterp {
        xs = perXs, ys = RealVector.map Math.cos perXs, degree = 3, bc = Interp1d.Periodic, limits = NONE
      }
      val () = check ("bsplineInterp Periodic accuracy on cos",
        approx (1.0e~3, Interp1d.eval (bsPer, 1.23), Math.cos 1.23)
        andalso approx (1.0e~3, Interp1d.eval (bsPer, 1.23 + 2.0 * FloatConst.pi), Math.cos 1.23))
    in () end

  (* ---- 2. InterpGrid ---- *)

  fun testInterpGrid () : unit =
    let
      (* SciPy RectBivariateSpline & RegularGridInterpolator cross-check *)
      val xg = RealVector.fromList [0.0, 0.5, 1.2, 2.0, 3.0]
      val yg = RealVector.fromList [~1.0, ~0.2, 0.7, 1.5, 2.5]
      val zs = Tensor.tabulate TensorDtype.f64 ([5, 5], fn [i, j] =>
        let val x = RealVector.sub (xg, i) val y = RealVector.sub (yg, j)
        in Math.sin x * Math.cos y + 0.1 * x * y end
      | _ => 0.0)
      val gBicub = InterpGrid.bicubic {xs = xg, ys = yg, zs = zs, bounds = InterpGrid.BoundsError, limits = NONE}
      val q = RealVector.fromList [1.0, 0.3]
      val gr = InterpGrid.grad (gBicub, q)
      val () = check ("bicubic matches SciPy RectBivariateSpline value",
        approx (1.0e~12, InterpGrid.eval (gBicub, q), 0.8290728927529888))
      val () = check ("bicubic matches SciPy RectBivariateSpline dx",
        approx (1.0e~11, RealVector.sub (gr, 0), 0.5448138736945394))
      val () = check ("bicubic matches SciPy RectBivariateSpline dy",
        approx (1.0e~11, RealVector.sub (gr, 1), ~0.1413025063707397))
      val () = check ("bicubic matches SciPy RectBivariateSpline integral",
        approx (1.0e~11,
          InterpGrid.integrate (gBicub, RealVector.fromList [0.2, ~0.5], RealVector.fromList [2.4, 1.8]),
          2.9213242948237053))

      (* C2 continuity across interior grid line x = 1.2 *)
      val eps = 1.0e~7
      val d2L = InterpGrid.partialDeriv (gBicub, Vector.fromList [2, 0], RealVector.fromList [1.2 - eps, 0.4])
      val d2R = InterpGrid.partialDeriv (gBicub, Vector.fromList [2, 0], RealVector.fromList [1.2 + eps, 0.4])
      val () = check ("bicubic C2 continuity across x=1.2", approx (1.0e~5, d2L, d2R))

      (* Linear cross-check vs SciPy RegularGridInterpolator *)
      val gLin = InterpGrid.create {
        axes = Vector.fromList [xg, yg], values = zs,
        method = InterpGrid.Linear, bounds = InterpGrid.BoundsFill (~99.0), limits = NONE
      }
      val () = check ("grid Linear matches SciPy",
        approx (1.0e~12, InterpGrid.eval (gLin, q), 0.720739330604218))
      val () = check ("grid BoundsFill outside box",
        approx (1.0e~12, InterpGrid.eval (gLin, RealVector.fromList [5.0, 0.0]), ~99.0))

      (* Catmull-Rom exact bivariate quadratic reproduction & C1 continuity *)
      fun quad2 (x, y) = 1.0 + 2.0 * x - 3.0 * y + 0.5 * x * x - 1.2 * x * y + 0.7 * y * y
      val zQuad = Tensor.tabulate TensorDtype.f64 ([5, 5], fn [i, j] =>
        quad2 (RealVector.sub (xg, i), RealVector.sub (yg, j)) | _ => 0.0)
      val gCat = InterpGrid.create {
        axes = Vector.fromList [xg, yg], values = zQuad,
        method = InterpGrid.CatmullRom, bounds = InterpGrid.BoundsClamp, limits = NONE
      }
      val () = check ("CatmullRom exact quadratic reproduction",
        approx (1.0e~11, InterpGrid.eval (gCat, RealVector.fromList [1.65, 0.95]), quad2 (1.65, 0.95)))
      val gCatGrad = InterpGrid.grad (gCat, RealVector.fromList [1.65, 0.95])
      val () = check ("CatmullRom exact quadratic gradient",
        approx (1.0e~10, RealVector.sub (gCatGrad, 0), 2.0 + 1.65 - 1.2 * 0.95)
        andalso approx (1.0e~10, RealVector.sub (gCatGrad, 1), ~3.0 - 1.2 * 1.65 + 1.4 * 0.95))

      (* 3D tricubic spline exact trilinear/tricubic reproduction + batch + 3D exact box integral *)
      val ax3 = RealVector.fromList [0.0, 0.5, 1.0, 1.5, 2.0]
      fun poly3d (x, y, z) = 1.0 + x * y - 0.5 * y * z + 0.25 * x * x * z + 0.1 * y * y * y
      val v3 = Tensor.tabulate TensorDtype.f64 ([5, 5, 5], fn [i, j, k] =>
        poly3d (RealVector.sub (ax3, i), RealVector.sub (ax3, j), RealVector.sub (ax3, k)) | _ => 0.0)
      val g3 = InterpGrid.create {
        axes = Vector.fromList [ax3, ax3, ax3], values = v3,
        method = InterpGrid.CubicSpline, bounds = InterpGrid.BoundsError, limits = NONE
      }
      val p3 = RealVector.fromList [0.7, 1.3, 1.8]
      val () = check ("3D CubicSpline exact reproduction",
        approx (1.0e~11, InterpGrid.eval (g3, p3), poly3d (0.7, 1.3, 1.8)))
      (* Exact integral of poly3d over [0, 2] x [0, 1] x [0, 2]:
         int (1 + xy - 0.5 yz + 0.25 x^2 z + 0.1 y^3) dx dy dz
         = 4 + 2*(0.5)*2 - 0.5*2*(0.5)*2 + 0.25*(8/3)*1*2 + 0.1*2*(0.25)*2
         = 4 + 2 - 1 + 4/3 + 0.1 = 5.1 + 4/3 = 6.433333333333334 *)
      val exactInt3 = 4.0 + 2.0 - 1.0 + (4.0 / 3.0) + 0.1
      val () = check ("3D CubicSpline exact box integral",
        approx (1.0e~11,
          InterpGrid.integrate (g3, RealVector.fromList [0.0, 0.0, 0.0], RealVector.fromList [2.0, 1.0, 2.0]),
          exactInt3))
      val batch3 = InterpGrid.evalBatch (g3, Tensor.fromList TensorDtype.f64 ([2, 3], [0.7, 1.3, 1.8, 0.2, 0.8, 1.4]))
      val () = check ("3D evalBatch values",
        approx (1.0e~11, Tensor.get (batch3, [0]), poly3d (0.7, 1.3, 1.8))
        andalso approx (1.0e~11, Tensor.get (batch3, [1]), poly3d (0.2, 0.8, 1.4)))
    in () end

  (* ---- 3. InterpScattered ---- *)

  fun testInterpScattered () : unit =
    let
      (* KD-tree exact kNN and radius search in 3D *)
      val rng0 = Random.fromSeed 0wx5CA77E9
      val (pts3T, rng1) = Tensor.randUniform {low = ~2.0, high = 2.0} [40, 3] rng0
      val _ = rng1
      val tree = InterpScattered.buildKdTree {points = pts3T, limits = NONE}
      val q3 = RealVector.fromList [0.3, ~0.7, 1.1]
      val knn5 = InterpScattered.knn (tree, q3, 5)
      (* Brute-force reference *)
      val bfArr = Array.tabulate (40, fn i =>
        let
          val dx = Tensor.get (pts3T, [i, 0]) - 0.3
          val dy = Tensor.get (pts3T, [i, 1]) + 0.7
          val dz = Tensor.get (pts3T, [i, 2]) - 1.1
        in (i, dx * dx + dy * dy + dz * dz) end)
      val () = ArraySort.sort (fn ((i1, d1), (i2, d2)) =>
        case Real.compare (d1, d2) of EQUAL => Int.compare (i1, i2) | o1 => o1) bfArr
      val () = check ("KD-tree kNN exact match with brute force",
        Vector.length knn5 = 5 andalso
        List.all (fn k =>
          #1 (Vector.sub (knn5, k)) = #1 (Array.sub (bfArr, k))
          andalso approx (1.0e~13, #2 (Vector.sub (knn5, k)), #2 (Array.sub (bfArr, k))))
          [0, 1, 2, 3, 4])
      val rHits = InterpScattered.radiusSearch (tree, q3, 1.5)
      val bfCount = Array.foldl (fn ((_, d2), acc) => if d2 <= 2.25 then acc + 1 else acc) 0 bfArr
      val () = check ("KD-tree radiusSearch exact count", Vector.length rHits = bfCount)

      (* RBF SciPy RBFInterpolator cross-check *)
      val ptsList = [
        0.0, 0.0,  1.0, 0.0,  0.0, 1.0,  1.0, 1.0,
        0.5, 0.5,  0.25, 0.75, 0.8, 0.3, 0.3, 0.2, 0.7, 0.85
      ]
      val pts2 = Tensor.fromList TensorDtype.f64 ([9, 2], ptsList)
      fun fSmooth (x, y) = Math.exp (~0.5 * (x * x + y * y)) + 0.3 * x - 0.2 * y
      val vals2 = RealVector.tabulate (9, fn i => fSmooth (Tensor.get (pts2, [i, 0]), Tensor.get (pts2, [i, 1])))
      val qPts = [RealVector.fromList [0.4, 0.6], RealVector.fromList [0.6, 0.4], RealVector.fromList [0.15, 0.5]]

      val rbfTps = InterpScattered.rbf {
        points = pts2, values = vals2, kernel = InterpScattered.ThinPlateSpline,
        polyDegree = SOME 1, smoothing = 0.0, limits = NONE
      }
      val tpsRef = [0.7707331299427265, 0.8714451592269932, 0.8082201665684178]
      val () = ListPair.app (fn (q, r) =>
        check ("RBF ThinPlateSpline matches SciPy", approx (1.0e~11, InterpScattered.eval (rbfTps, q), r)))
        (qPts, tpsRef)
      (* Analytical gradient vs central difference for TPS *)
      val gTps = InterpScattered.grad (rbfTps, RealVector.fromList [0.4, 0.6])
      val h = 1.0e~6
      val gxFd = (InterpScattered.eval (rbfTps, RealVector.fromList [0.4 + h, 0.6])
                  - InterpScattered.eval (rbfTps, RealVector.fromList [0.4 - h, 0.6])) / (2.0 * h)
      val gyFd = (InterpScattered.eval (rbfTps, RealVector.fromList [0.4, 0.6 + h])
                  - InterpScattered.eval (rbfTps, RealVector.fromList [0.4, 0.6 - h])) / (2.0 * h)
      val () = check ("RBF ThinPlateSpline analytical gradient matches FD",
        approx (1.0e~6, RealVector.sub (gTps, 0), gxFd) andalso approx (1.0e~6, RealVector.sub (gTps, 1), gyFd))

      val rbfG = InterpScattered.rbf {
        points = pts2, values = vals2, kernel = InterpScattered.Gaussian 0.8,
        polyDegree = SOME (~1), smoothing = 0.0, limits = NONE
      }
      val gRef = [0.7741377356937874, 0.8669375474214221, 0.8366418283635983]
      val () = ListPair.app (fn (q, r) =>
        check ("RBF Gaussian matches SciPy", approx (1.0e~11, InterpScattered.eval (rbfG, q), r)))
        (qPts, gRef)

      (* Wendland C2 / C4 and Multiquadric nodal interpolation + gradient *)
      val rbfW2 = InterpScattered.rbf {
        points = pts2, values = vals2, kernel = InterpScattered.WendlandC2 1.2,
        polyDegree = SOME 1, smoothing = 0.0, limits = NONE
      }
      val () = check ("RBF WendlandC2 exact nodal interpolation",
        approx (1.0e~11, InterpScattered.eval (rbfW2, RealVector.fromList [0.5, 0.5]), fSmooth (0.5, 0.5)))
      val rbfW4 = InterpScattered.rbf {
        points = pts2, values = vals2, kernel = InterpScattered.WendlandC4 1.5,
        polyDegree = SOME 0, smoothing = 0.0, limits = NONE
      }
      val () = check ("RBF WendlandC4 exact nodal interpolation",
        approx (1.0e~11, InterpScattered.eval (rbfW4, RealVector.fromList [0.8, 0.3]), fSmooth (0.8, 0.3)))

      (* Renka Modified Quadratic & Cubic Shepard: exact polynomial reproduction in 2D and 3D *)
      fun quad2 (x, y) = 1.5 - 0.7 * x + 0.4 * y + 0.6 * x * x - 0.3 * x * y + 0.8 * y * y
      val valsQ2 = RealVector.tabulate (9, fn i => quad2 (Tensor.get (pts2, [i, 0]), Tensor.get (pts2, [i, 1])))
      val shep2 = InterpScattered.shepard {
        points = pts2, values = valsQ2, order = InterpScattered.ShepardQuadratic,
        nq = SOME 8, nw = SOME 8, limits = NONE
      }
      val () = check ("Shepard 2D exact quadratic reproduction",
        approx (1.0e~11, InterpScattered.eval (shep2, RealVector.fromList [0.42, 0.61]), quad2 (0.42, 0.61)))
      val gSh2 = InterpScattered.grad (shep2, RealVector.fromList [0.42, 0.61])
      val () = check ("Shepard 2D exact analytical gradient on quadratic",
        approx (1.0e~10, RealVector.sub (gSh2, 0), ~0.7 + 1.2 * 0.42 - 0.3 * 0.61)
        andalso approx (1.0e~10, RealVector.sub (gSh2, 1), 0.4 - 0.3 * 0.42 + 1.6 * 0.61))

      (* 3D Renka Modified Quadratic Shepard on 40 scattered 3D points *)
      fun quad3 (x, y, z) = 0.5 + 1.1 * x - 0.4 * y + 0.8 * z + 0.3 * x * x - 0.2 * x * y + 0.4 * y * z + 0.1 * z * z
      val valsQ3 = RealVector.tabulate (40, fn i =>
        quad3 (Tensor.get (pts3T, [i, 0]), Tensor.get (pts3T, [i, 1]), Tensor.get (pts3T, [i, 2])))
      val shep3 = InterpScattered.shepard {
        points = pts3T, values = valsQ3, order = InterpScattered.ShepardQuadratic,
        nq = NONE, nw = NONE, limits = NONE
      }
      val () = check ("Shepard 3D exact quadratic reproduction",
        approx (1.0e~10, InterpScattered.eval (shep3, RealVector.fromList [0.2, ~0.3, 0.5]), quad3 (0.2, ~0.3, 0.5)))

      (* Delaunay linear 2D & 3D exact affine reproduction *)
      fun aff2 (x, y) = 2.5 - 1.3 * x + 0.9 * y
      val del2 = InterpScattered.delaunayLinear {
        points = pts2,
        values = RealVector.tabulate (9, fn i => aff2 (Tensor.get (pts2, [i, 0]), Tensor.get (pts2, [i, 1]))),
        fillValue = SOME (~1.0), limits = NONE
      }
      val () = check ("Delaunay 2D linear exact affine + grad",
        approx (1.0e~12, InterpScattered.eval (del2, RealVector.fromList [0.4, 0.6]), aff2 (0.4, 0.6))
        andalso approx (1.0e~12, RealVector.sub (InterpScattered.grad (del2, RealVector.fromList [0.4, 0.6]), 0), ~1.3)
        andalso approx (1.0e~12, InterpScattered.eval (del2, RealVector.fromList [2.5, 2.5]), ~1.0))

      fun aff3 (x, y, z) = 1.2 + 0.7 * x - 0.5 * y + 1.4 * z
      val cubePts = Tensor.fromList TensorDtype.f64 ([9, 3], [
        0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0,  1.0, 1.0, 0.0,
        0.0, 0.0, 1.0,  1.0, 0.0, 1.0,  0.0, 1.0, 1.0,  1.0, 1.0, 1.0,
        0.5, 0.5, 0.5
      ])
      val del3 = InterpScattered.delaunayLinear {
        points = cubePts,
        values = RealVector.tabulate (9, fn i => aff3 (Tensor.get (cubePts, [i, 0]), Tensor.get (cubePts, [i, 1]), Tensor.get (cubePts, [i, 2]))),
        fillValue = SOME (~2.0), limits = NONE
      }
      val () = check ("Delaunay 3D linear exact affine + grad",
        approx (1.0e~11, InterpScattered.eval (del3, RealVector.fromList [0.3, 0.6, 0.4]), aff3 (0.3, 0.6, 0.4))
        andalso approx (1.0e~11, RealVector.sub (InterpScattered.grad (del3, RealVector.fromList [0.3, 0.6, 0.4]), 2), 1.4)
        andalso approx (1.0e~12, InterpScattered.eval (del3, RealVector.fromList [3.0, 0.5, 0.5]), ~2.0))

      (* Clough-Tocher C1 2D: exact quadratic reproduction + C1 continuity across interior edges *)
      val ctQuad = InterpScattered.cloughTocher2d {
        points = pts2, values = valsQ2, grads = NONE, fillValue = NONE, limits = NONE
      }
      val () = List.app (fn q =>
        check ("Clough-Tocher 2D exact quadratic reproduction",
          approx (1.0e~11, InterpScattered.eval (ctQuad, q),
                  quad2 (RealVector.sub (q, 0), RealVector.sub (q, 1))))) qPts
      val ctSmooth = InterpScattered.cloughTocher2d {
        points = pts2, values = vals2, grads = NONE, fillValue = NONE, limits = NONE
      }
      (* Check C1 continuity across diagonal edge near (0.5, 0.5) -> (0.8, 0.3): midpoint (0.65, 0.4) *)
      val eEps = 1.0e~6
      val gL = InterpScattered.grad (ctSmooth, RealVector.fromList [0.65 - eEps, 0.4 - eEps])
      val gR = InterpScattered.grad (ctSmooth, RealVector.fromList [0.65 + eEps, 0.4 + eEps])
      val () = check ("Clough-Tocher 2D C1 gradient continuity across triangle edge",
        approx (1.0e~3, RealVector.sub (gL, 0), RealVector.sub (gR, 0))
        andalso approx (1.0e~3, RealVector.sub (gL, 1), RealVector.sub (gR, 1)))
      val () = check ("Clough-Tocher 2D agrees closely with SciPy on smooth function",
        approx (2.0e~2, InterpScattered.eval (ctSmooth, RealVector.fromList [0.4, 0.6]), 0.7698768382005474))

      (* Sibson Natural-Neighbor 2D: exact affine reproduction + nodal interpolation *)
      val nnAff = InterpScattered.naturalNeighbor2d {
        points = pts2,
        values = RealVector.tabulate (9, fn i => aff2 (Tensor.get (pts2, [i, 0]), Tensor.get (pts2, [i, 1]))),
        fillValue = SOME (~5.0), limits = NONE
      }
      val () = check ("Natural-Neighbor 2D exact affine reproduction",
        approx (1.0e~10, InterpScattered.eval (nnAff, RealVector.fromList [0.4, 0.6]), aff2 (0.4, 0.6))
        andalso approx (1.0e~10, InterpScattered.eval (nnAff, RealVector.fromList [0.6, 0.4]), aff2 (0.6, 0.4))
        andalso approx (1.0e~12, InterpScattered.eval (nnAff, RealVector.fromList [0.5, 0.5]), aff2 (0.5, 0.5))
        andalso approx (1.0e~12, InterpScattered.eval (nnAff, RealVector.fromList [2.0, 2.0]), ~5.0))
    in () end

  (* ---- 4. BSplineFit ---- *)

  fun testBSplineFit () : unit =
    let
      (* 1D Fixed-knot weighted LS cross-check vs SciPy LSQUnivariateSpline *)
      val xf = RealVector.tabulate (21, fn i => Real.fromInt i * 0.2)
      val yf = RealVector.map (fn x => Math.sin x + 0.05 * Math.cos (3.0 * x)) xf
      val curveLS = BSplineFit.fitCurveLS {
        xs = xf, ys = yf, weights = NONE,
        interiorKnots = RealVector.fromList [1.0, 2.0, 3.0],
        degree = 3, lo = NONE, hi = NONE, extrap = NONE, limits = NONE
      }
      val evalRef = [0.4834680382552452, 0.9887823171104976, 0.6102068750776021, ~0.3745898579583759]
      val derivRef = [0.7210244197529767, 0.22358115918973964, ~0.9362725027230301, ~0.8347341567558928]
      val () = ListPair.app (fn (x, r) =>
        check ("fitCurveLS matches SciPy eval", approx (1.0e~11, BSplineFit.evalCurve (curveLS, x), r)))
        ([0.5, 1.5, 2.5, 3.5], evalRef)
      val () = ListPair.app (fn (x, r) =>
        check ("fitCurveLS matches SciPy deriv", approx (1.0e~10, BSplineFit.derivCurve (curveLS, 1, x), r)))
        ([0.5, 1.5, 2.5, 3.5], derivRef)
      val () = check ("fitCurveLS matches SciPy integral",
        approx (1.0e~11, BSplineFit.integrateCurve (curveLS, 0.3, 3.7), 1.7741017735700986))
      val () = check ("fitCurveLS matches SciPy residual",
        approx (1.0e~11, BSplineFit.curveResidual curveLS, 0.00020149909313734712))

      (* Dierckx FITPACK 1D automatic-knot smoothing spline (e02be) *)
      val xSm = RealVector.tabulate (41, fn i => Real.fromInt i * 0.1)
      val ySm = RealVector.tabulate (41, fn i =>
        let val x = RealVector.sub (xSm, i)
            val noise = if i mod 2 = 0 then 0.04 else ~0.04
        in Math.sin x + noise end)
      val targetS = 0.07
      val smCurve = BSplineFit.fitCurveSmooth {
        xs = xSm, ys = ySm, weights = NONE, degree = 3, smoothing = targetS,
        lo = NONE, hi = NONE, maxInteriorKnots = NONE, extrap = NONE, limits = NONE
      }
      val () = check ("fitCurveSmooth matches target smoothing S within 1%",
        approx (0.01 * targetS, BSplineFit.curveResidual smCurve, targetS))
      val () = check ("fitCurveSmooth denoises sine accurately",
        approx (0.05, BSplineFit.evalCurve (smCurve, 1.5), Math.sin 1.5))

      (* Shape-constrained 1D B-spline: NonNegative + MonotoneIncreasing + Convex + ClampLeft *)
      val yNoisyQuad = RealVector.tabulate (25, fn i =>
        let val x = Real.fromInt i / 24.0
            val jitter = if i mod 3 = 0 then ~0.08 else if i mod 3 = 1 then 0.06 else 0.0
        in x * x + jitter end)
      val xUnit = RealVector.tabulate (25, fn i => Real.fromInt i / 24.0)
      val cCon = BSplineFit.fitCurveConstrained {
        xs = xUnit, ys = yNoisyQuad, weights = NONE,
        interiorKnots = RealVector.fromList [0.25, 0.5, 0.75],
        degree = 3, lo = SOME 0.0, hi = SOME 1.0,
        constraints = [
          BSplineFit.NonNegative,
          BSplineFit.MonotoneIncreasing,
          BSplineFit.Convex,
          BSplineFit.ClampLeft {value = 0.0, deriv = SOME 0.0}
        ],
        extrap = NONE, limits = NONE
      }
      val () = check ("fitCurveConstrained ClampLeft value & slope",
        approx (1.0e~9, BSplineFit.evalCurve (cCon, 0.0), 0.0)
        andalso approx (1.0e~8, BSplineFit.derivCurve (cCon, 1, 0.0), 0.0))
      val () = check ("fitCurveConstrained NonNegative + Monotone + Convex everywhere",
        List.all (fn i =>
          let val x = Real.fromInt i / 50.0
              val ds = BSplineFit.derivCurveAll (cCon, 2, x)
          in RealVector.sub (ds, 0) >= ~1.0e~9
             andalso RealVector.sub (ds, 1) >= ~1.0e~8
             andalso RealVector.sub (ds, 2) >= ~1.0e~7 end)
          (List.tabulate (51, fn i => i)))

      (* 2D B-spline surface: gridded LS (e02dc) & smoothing (e02dd) + exact double integral *)
      val gx = RealVector.tabulate (9, fn i => Real.fromInt i * 0.25)
      val gy = RealVector.tabulate (9, fn i => Real.fromInt i * 0.25)
      fun fSurf (x, y) = 1.0 + 0.5 * x - 0.3 * y + 0.4 * x * x * y - 0.2 * y * y
      val gz = Tensor.tabulate TensorDtype.f64 ([9, 9], fn [i, j] =>
        fSurf (RealVector.sub (gx, i), RealVector.sub (gy, j)) | _ => 0.0)
      val surfG = BSplineFit.fitSurfaceGridLS {
        xGrid = gx, yGrid = gy, zGrid = gz,
        weightsX = NONE, weightsY = NONE,
        interiorKnotsX = RealVector.fromList [0.75, 1.25],
        interiorKnotsY = RealVector.fromList [0.75, 1.25],
        degreeX = 3, degreeY = 3, extrap = NONE, limits = NONE
      }
      val () = check ("fitSurfaceGridLS exact polynomial reproduction",
        approx (1.0e~11, BSplineFit.evalSurface (surfG, 1.1, 0.8), fSurf (1.1, 0.8))
        andalso BSplineFit.surfaceResidual surfG < 1.0e~22)
      val (sx, sy) = BSplineFit.gradSurface (surfG, (1.1, 0.8))
      val () = check ("fitSurfaceGridLS exact analytical gradient",
        approx (1.0e~10, sx, 0.5 + 0.8 * 1.1 * 0.8)
        andalso approx (1.0e~10, sy, ~0.3 + 0.4 * 1.1 * 1.1 - 0.4 * 0.8))
      (* Exact double integral of fSurf over [0, 2] x [0, 2]:
         int (1 + 0.5 x - 0.3 y + 0.4 x^2 y - 0.2 y^2) dx dy
         = 4 + 2 - 1.2 + 0.4*(8/3)*2 - 0.2*2*(8/3) = 4.8 + (6.4 - 3.2)/3 = 4.8 + 3.2/3 *)
      val exactSurfInt = 4.8 + 3.2 / 3.0
      val () = check ("fitSurfaceGridLS exact double integral",
        approx (1.0e~11,
          BSplineFit.integrateSurface (surfG, {xLo = 0.0, xHi = 2.0, yLo = 0.0, yHi = 2.0}),
          exactSurfInt))

      (* 2D FITPACK smoothing surface on scattered noisy data *)
      val sXs = RealVector.tabulate (36, fn k => Real.fromInt (k div 6) * 0.4)
      val sYs = RealVector.tabulate (36, fn k => Real.fromInt (k mod 6) * 0.4)
      val sZs = RealVector.tabulate (36, fn k =>
        let val x = RealVector.sub (sXs, k) val y = RealVector.sub (sYs, k)
            val noise = if k mod 2 = 0 then 0.03 else ~0.03
        in Math.sin x * Math.cos y + noise end)
      val surfSm = BSplineFit.fitSurfaceSmooth {
        xs = sXs, ys = sYs, zs = sZs, weights = NONE,
        degreeX = 2, degreeY = 2, smoothing = 0.05,
        xRange = NONE, yRange = NONE, maxInteriorKnotsX = SOME 3, maxInteriorKnotsY = SOME 3,
        extrap = NONE, limits = NONE
      }
      val () = check ("fitSurfaceSmooth residual bounded by S",
        BSplineFit.surfaceResidual surfSm <= 0.05 * 1.05)
    in () end

  (* ---- 5. ChebFit ---- *)

  fun testChebFit () : unit =
    let
      val xc = RealVector.tabulate (15, fn i => ~2.0 + 5.0 * Real.fromInt i / 14.0)
      val yc = RealVector.map (fn x => Math.exp (0.3 * x) - 0.5 * x) xc
      val fitRes = ChebFit.fit1d {
        xs = xc, ys = yc, weights = NONE, degree = 4, domain = SOME (~2.0, 3.0), limits = NONE
      }
      val p = #poly fitRes
      val npCoeffs = [1.081053061588687, ~0.31588067268570985, 0.17117958535715866,
                      0.021142833719592365, 0.0019688961065482723]
      val () = List.app (fn j =>
        check ("ChebFit.fit1d coeff " ^ Int.toString j ^ " matches NumPy",
          approx (1.0e~11, RealVector.sub (ChebFit.coeffs1d p, j), List.nth (npCoeffs, j))))
        [0, 1, 2, 3, 4]
      val () = check ("ChebFit.eval1d matches NumPy",
        approx (1.0e~12, ChebFit.eval1d (p, 0.7), 0.883631875333768))
      val dp = ChebFit.deriv1d p
      val () = check ("ChebFit.deriv1d matches NumPy",
        approx (1.0e~11, ChebFit.eval1d (dp, 0.7), ~0.13015834620924147))
      val () = check ("ChebFit.integrate1d matches NumPy",
        approx (1.0e~11, ChebFit.integrate1d (p, ~1.0, 2.0), 2.8543308085744865))
      val shMono = ChebFit.toShiftedMonomial p
      val npMono = [0.9118423723380766, ~0.3793091738444869, 0.3266080018619312,
                    0.08457133487836946, 0.01575116885238618]
      val () = List.app (fn j =>
        check ("ChebFit.toShiftedMonomial matches NumPy",
          approx (1.0e~11, RealVector.sub (shMono, j), List.nth (npMono, j))))
        [0, 1, 2, 3, 4]
      (* toMonomial / fromMonomial roundtrip *)
      val pBack = ChebFit.fromMonomial {coeffs = ChebFit.toMonomial p, a = ~2.0, b = 3.0}
      val () = check ("ChebFit monomial roundtrip",
        approx (1.0e~11, ChebFit.eval1d (pBack, 1.3), ChebFit.eval1d (p, 1.3)))

      (* 1D Chebyshev-Lobatto interpolation (e02af) *)
      val cInterp = ChebFit.interp1d {f = Math.cos, a = 0.0, b = FloatConst.pi, degree = 14}
      val () = check ("ChebFit.interp1d spectral accuracy on cos",
        approx (1.0e~12, ChebFit.eval1d (cInterp, 1.234), Math.cos 1.234))

      (* 2D Chebyshev fit, deriv2d, grad2d, integrate2d *)
      val xs2 = RealVector.tabulate (25, fn k => ~1.0 + 0.5 * Real.fromInt (k div 5))
      val ys2 = RealVector.tabulate (25, fn k => 0.0 + 0.5 * Real.fromInt (k mod 5))
      fun f2 (x, y) = 2.0 - x + 3.0 * y + 0.5 * x * x - x * y + 0.25 * y * y
      val zs2 = RealVector.tabulate (25, fn k => f2 (RealVector.sub (xs2, k), RealVector.sub (ys2, k)))
      val {poly = p2, residualSumSq = rss2, ...} = ChebFit.fit2d {
        xs = xs2, ys = ys2, zs = zs2, weights = NONE,
        degreeX = 2, degreeY = 2, xRange = NONE, yRange = NONE, limits = NONE
      }
      val () = check ("ChebFit.fit2d exact quadratic reproduction",
        rss2 < 1.0e~22 andalso approx (1.0e~11, ChebFit.eval2d (p2, (0.3, 1.2)), f2 (0.3, 1.2)))
      val (g2x, g2y) = ChebFit.grad2d (p2, (0.3, 1.2))
      val () = check ("ChebFit.grad2d exact",
        approx (1.0e~11, g2x, ~1.0 + 0.3 - 1.2) andalso approx (1.0e~11, g2y, 3.0 - 0.3 + 0.5 * 1.2))
      (* int_{-1}^1 int_0^2 (2 - x + 3y + 0.5 x^2 - xy + 0.25 y^2) dy dx
         = 8 - 0 + 12 + (2/3) - 0 + 2*(8/12) = 20 + 2/3 + 4/3 = 22.0 *)
      val () = check ("ChebFit.integrate2d exact",
        approx (1.0e~11,
          ChebFit.integrate2d (p2, {xLo = ~1.0, xHi = 1.0, yLo = 0.0, yHi = 2.0}), 22.0))
    in () end

  (* ---- 6. MinimaxFit ---- *)

  fun testMinimaxFit () : unit =
    let
      (* Discrete L1 & Linf cross-check vs SciPy linprog AND FloatSimplex strong duality *)
      val des = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 0.0,  1.0, 1.0,  1.0, 2.0,  1.0, 3.0,  1.0, 4.0,  1.0, 5.0
      ])
      val rhs = RealVector.fromList [1.1, 2.9, 5.0, 7.1, 25.0, 11.0]
      val rL1 = MinimaxFit.fitL1 {design = des, rhs = rhs, limits = NONE}
      val certL1 = MinimaxFit.verifyOptimumL1 {design = des, rhs = rhs}
      val () = check ("fitL1 matches SciPy linprog & FloatSimplex strong duality",
        approx (1.0e~10, #l1Norm rL1, 16.28)
        andalso approx (1.0e~8, #l1Norm rL1, certL1)
        andalso approx (1.0e~10, RealVector.sub (#coeffs rL1, 0), 1.1)
        andalso approx (1.0e~10, RealVector.sub (#coeffs rL1, 1), 1.98))

      val rLinf = MinimaxFit.fitLinf {design = des, rhs = rhs, limits = NONE}
      val certLinf = MinimaxFit.verifyOptimumLinf {design = des, rhs = rhs}
      val () = check ("fitLinf matches SciPy linprog & FloatSimplex strong duality",
        approx (1.0e~10, #maxError rLinf, 8.0125)
        andalso approx (1.0e~8, #maxError rLinf, certLinf)
        andalso approx (1.0e~10, RealVector.sub (#coeffs rLinf, 0), 8.8875)
        andalso approx (1.0e~10, RealVector.sub (#coeffs rLinf, 1), 2.025))

      (* Discrete Linf polynomial fit *)
      val px = RealVector.tabulate (21, fn i => ~1.0 + 0.1 * Real.fromInt i)
      val py = RealVector.map Math.exp px
      val lp = MinimaxFit.fitLinfPoly {xs = px, ys = py, degree = 3, domain = SOME (~1.0, 1.0), limits = NONE}
      val () = check ("fitLinfPoly maxError < 0.006 on exp([-1, 1]) deg 3", #maxError lp < 0.006)

      (* Continuous Second Remez Exchange on exp(x) on [-1, 1] deg 4 *)
      val rem = MinimaxFit.remez {
        f = Math.exp, a = ~1.0, b = 1.0, degree = 4,
        tol = SOME 1.0e~11, maxIter = SOME 50, limits = NONE
      }
      val () = check ("Remez exp(x) deg 4 converged", #converged rem)
      val () = check ("Remez de la Vallee Poussin tight bounds",
        #levelError rem <= #maxError rem + 1.0e~14
        andalso (#maxError rem - #levelError rem) < 1.0e~10
        andalso approx (1.0e~6, #maxError rem, 0.000547198))
      (* Verify exact equioscillation alternation sign & amplitude across all d+2 = 6 reference nodes *)
      val rErrs = #referenceErrors rem
      val () = check ("Remez equioscillation 6 alternating extrema",
        RealVector.length rErrs = 6 andalso
        List.all (fn k =>
          approx (1.0e~9, Real.abs (RealVector.sub (rErrs, k)), #maxError rem))
          [0, 1, 2, 3, 4, 5] andalso
        List.all (fn k =>
          RealVector.sub (rErrs, k) * RealVector.sub (rErrs, k + 1) < 0.0)
          [0, 1, 2, 3, 4])

      (* Remez on non-smooth |x| on [-1, 1] deg 4 *)
      val remAbs = MinimaxFit.remez {
        f = Real.abs, a = ~1.0, b = 1.0, degree = 4,
        tol = SOME 1.0e~7, maxIter = SOME 60, limits = NONE
      }
      val () = check ("Remez |x| deg 4 converges tightly",
        #converged remAbs andalso #maxError remAbs < 0.07)
    in () end

  (* ---- 7. RationalApprox ---- *)

  fun testRationalApprox () : unit =
    let
      (* Robust Pade on exp(x) type (4, 3) cross-checked vs SciPy pade(exp_c, 3, 4) *)
      val expC = RealVector.fromList [1.0, 1.0, 0.5, 1.0/6.0, 1.0/24.0, 1.0/120.0, 1.0/720.0, 1.0/5040.0]
      val pExp = RationalApprox.pade {coeffs = expC, numDeg = 4, denDeg = 3, tol = NONE, limits = NONE}
      val () = check ("Robust Pade exp(0.7) matches SciPy",
        approx (1.0e~12, RationalApprox.eval (pExp, 0.7), 2.013752783964365))
      val () = check ("Robust Pade exp'(0.7) matches exp(0.7)",
        approx (1.0e~5, RationalApprox.deriv (pExp, 0.7), Math.exp 0.7))

      (* Froissart doublet immunity: (1 + 2x) / (1 + 3x) requested at over-specified (5, 5) *)
      (* (1 + 2x)/(1 + 3x) = 1 - x + 3x^2 - 9x^3 + 27x^4 - ... *)
      fun ratTaylor k =
        if k = 0 then 1.0
        else
          let fun pow3 (0, acc) = acc | pow3 (j, acc) = pow3 (j - 1, acc * ~3.0)
          in ~(pow3 (k - 1, 1.0)) end
      val rCoeffs = RealVector.tabulate (11, ratTaylor)
      val pDefl = RationalApprox.pade {coeffs = rCoeffs, numDeg = 5, denDeg = 5, tol = SOME 1.0e~12, limits = NONE}
      val (dm, dn) = RationalApprox.degrees pDefl
      val () = check ("Robust Pade deflates Froissart doublets (5,5) -> (1,1)", dm = 1 andalso dn = 1)
      val () = check ("Robust Pade deflated eval exact",
        approx (1.0e~12, RationalApprox.eval (pDefl, 0.5), (1.0 + 1.0) / (1.0 + 1.5)))
      val pPoles = RationalApprox.poles pDefl
      val () = check ("Robust Pade deflated pole at -1/3",
        Vector.length pPoles = 1 andalso approx (1.0e~11, #re (Vector.sub (pPoles, 0)), ~(1.0 / 3.0)))

      (* Real AAA on 1 / (x^2 + 0.04) with conjugate poles at +-0.2i *)
      val aXs = RealVector.tabulate (81, fn i => ~1.0 + 2.0 * Real.fromInt i / 80.0)
      val aYs = RealVector.map (fn x => 1.0 / (x * x + 0.04)) aXs
      val aaaR = RationalApprox.aaa {
        xs = aXs, ys = aYs, tol = SOME 1.0e~12, maxTerms = SOME 20, cleanup = SOME true, limits = NONE
      }
      val () = check ("AAA real rational accuracy < 1e-12",
        RationalApprox.maxError aaaR < 1.0e~12
        andalso approx (1.0e~11, RationalApprox.eval (aaaR, 0.37), 1.0 / (0.37 * 0.37 + 0.04)))
      val aaaPoles = RationalApprox.poles aaaR
      val hasPosPole = Vector.exists (fn p => approx (1.0e~8, #re p, 0.0) andalso approx (1.0e~8, #im p, 0.2)) aaaPoles
      val hasNegPole = Vector.exists (fn p => approx (1.0e~8, #re p, 0.0) andalso approx (1.0e~8, #im p, ~0.2)) aaaPoles
      val () = check ("AAA recovers exact complex conjugate poles +-0.2i", hasPosPole andalso hasNegPole)
      val () = check ("AAA exact derivative",
        approx (1.0e~10, RationalApprox.deriv (aaaR, 0.37), ~(2.0 * 0.37) / ((0.37 * 0.37 + 0.04) * (0.37 * 0.37 + 0.04))))

      (* Complex AAA on 1/(z - (1 + 2i)) + 2/(z + 1 - i) sampled on circle |z| = 0.7 *)
      val p1 = Complex.rect (1.0, 2.0)
      val p2 = Complex.rect (~1.0, 1.0)
      fun fC z = Complex.add (
        Complex.divide (Complex.one, Complex.sub (z, p1)),
        Complex.divide (Complex.fromReal 2.0, Complex.sub (z, p2)))
      val cZs = Vector.tabulate (48, fn k =>
        Complex.polar (0.7, 2.0 * FloatConst.pi * Real.fromInt k / 48.0))
      val cFs = Vector.map fC cZs
      val aaaC = RationalApprox.aaaComplex {
        zs = cZs, fs = cFs, tol = SOME 1.0e~12, maxTerms = SOME 20, cleanup = SOME true, limits = NONE
      }
      val () = check ("Complex AAA error < 1e-11",
        RationalApprox.maxErrorComplex aaaC < 1.0e~11)
      val testZ = Complex.rect (0.2, ~0.3)
      val () = check ("Complex AAA off-sample accuracy",
        Complex.abs (Complex.sub (RationalApprox.evalComplex (aaaC, testZ), fC testZ)) < 1.0e~10)
      val cRes = RationalApprox.residuesComplex aaaC
      val foundP1 = Vector.exists (fn (p, r) =>
        Complex.abs (Complex.sub (p, p1)) < 1.0e~7 andalso Complex.abs (Complex.sub (r, Complex.one)) < 1.0e~7) cRes
      val foundP2 = Vector.exists (fn (p, r) =>
        Complex.abs (Complex.sub (p, p2)) < 1.0e~7 andalso Complex.abs (Complex.sub (r, Complex.fromReal 2.0)) < 1.0e~7) cRes
      val () = check ("Complex AAA recovers exact poles and residues", foundP1 andalso foundP2)
    in () end

  (* ---- 8. Pretty, Repl & 16 MiB Fixed-Heap Bomb Defenses ---- *)

  fun testPrettyAndBombs () : unit =
    let
      val p1 = Interp1d.barycentricLagrange {
        xs = RealVector.fromList [0.0, 1.0, 2.0],
        ys = RealVector.fromList [1.0, 2.0, 5.0],
        limits = NONE
      }
      val () = check ("InterpPretty.toString1d non-empty", String.size (InterpPretty.toString1d p1) > 10)
      val oldOpts = InterpRepl.getPrintOptions ()
      val () = InterpRepl.setPrintOptions {precision = 4, maxItems = 4, lineWidth = 60}
      val () = check ("InterpRepl options roundtrip", #precision (InterpRepl.getPrintOptions ()) = 4)
      val () = InterpRepl.setPrintOptions oldOpts

      (* Bomb 1: Duplicate scattered sites *)
      val dupPts = Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.5, 0.5])
      val dupVals = RealVector.fromList [1.0, 2.0, 3.0, 4.0]
      val () = expectsCode ("RBF rejects duplicate sites", InterpError.DuplicateNodes, fn () =>
        InterpScattered.rbf {points = dupPts, values = dupVals, kernel = InterpScattered.ThinPlateSpline,
                             polyDegree = SOME 1, smoothing = 0.0, limits = SOME InterpLimits.strict})
      val () = expectsCode ("Delaunay rejects duplicate sites", InterpError.DuplicateNodes, fn () =>
        InterpScattered.delaunayLinear {points = dupPts, values = dupVals, fillValue = NONE, limits = SOME InterpLimits.strict})

      (* Bomb 2: Collinear scattered sites for Delaunay / Clough-Tocher / TPS RBF *)
      val colPts = Tensor.fromList TensorDtype.f64 ([5, 2], [0.0, 0.0, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 4.0, 4.0])
      val colVals = RealVector.fromList [0.0, 1.0, 4.0, 9.0, 16.0]
      val () = expectsCode ("Delaunay rejects collinear sites", InterpError.SingularSystem, fn () =>
        InterpScattered.delaunayLinear {points = colPts, values = colVals, fillValue = NONE, limits = SOME InterpLimits.strict})
      val () = expectsCode ("Clough-Tocher rejects collinear sites", InterpError.SingularSystem, fn () =>
        InterpScattered.cloughTocher2d {points = colPts, values = colVals, grads = NONE, fillValue = NONE, limits = SOME InterpLimits.strict})
      val () = expectsCode ("TPS RBF rejects collinear sites", InterpError.SingularSystem, fn () =>
        InterpScattered.rbf {points = colPts, values = colVals, kernel = InterpScattered.ThinPlateSpline,
                             polyDegree = SOME 1, smoothing = 0.0, limits = SOME InterpLimits.strict})

      (* Bomb 3: Strict resource limit bombs (oversized grid / nodes / degree / knots) *)
      val () = expectsCode ("InterpGrid rejects maxCells bomb", InterpError.LimitExceeded, fn () =>
        let
          val ax = RealVector.tabulate (300, Real.fromInt)
          val dummy = Tensor.zeros TensorDtype.f64 [1, 1]
        in
          (* 300 * 300 = 90000 > strict.maxCells (65536), caught before reading values! *)
          InterpGrid.create {axes = Vector.fromList [ax, ax], values = dummy,
                             method = InterpGrid.Linear, bounds = InterpGrid.BoundsError,
                             limits = SOME InterpLimits.strict}
        end)
      val () = expectsCode ("BSplineFit rejects maxKnots bomb", InterpError.LimitExceeded, fn () =>
        let
          val xs = RealVector.tabulate (10, Real.fromInt)
          val bigKnots = RealVector.tabulate (1100, fn i => 0.001 + 0.005 * Real.fromInt i)
        in
          BSplineFit.fitCurveLS {xs = xs, ys = xs, weights = NONE, interiorKnots = bigKnots,
                                 degree = 3, lo = SOME 0.0, hi = SOME 10.0, extrap = NONE,
                                 limits = SOME InterpLimits.strict}
        end)
      val () = expectsCode ("Robust Pade rejects maxDegree bomb", InterpError.LimitExceeded, fn () =>
        RationalApprox.pade {coeffs = RealVector.tabulate (40, fn _ => 1.0),
                             numDeg = 18, denDeg = 18, tol = NONE, limits = SOME InterpLimits.strict})
      val () = expectsCode ("Remez rejects maxDegree bomb", InterpError.LimitExceeded, fn () =>
        MinimaxFit.remez {f = Math.exp, a = ~1.0, b = 1.0, degree = 20, tol = NONE, maxIter = NONE,
                          limits = SOME InterpLimits.strict})

      (* Bomb 4: Infeasible shape constraints and non-finite inputs *)
      val () = expectsCode ("Constrained BSpline rejects infeasible bounds", InterpError.InvalidConfig, fn () =>
        BSplineFit.fitCurveConstrained {
          xs = RealVector.fromList [0.0, 0.25, 0.5, 0.75, 1.0],
          ys = RealVector.fromList [0.0, 0.25, 0.5, 0.75, 1.0],
          weights = NONE, interiorKnots = RealVector.fromList [0.5],
          degree = 3, lo = SOME 0.0, hi = SOME 1.0,
          constraints = [BSplineFit.Bounds {lower = SOME 5.0, upper = SOME 1.0}],
          extrap = NONE, limits = SOME InterpLimits.strict
        })
      val () = expectsAnyInterpError ("Interp1d rejects NaN input", fn () =>
        Interp1d.barycentricLagrange {xs = RealVector.fromList [0.0, Real.posInf * 0.0],
                                      ys = RealVector.fromList [1.0, 2.0], limits = SOME InterpLimits.strict})
    in () end

  val tests =
    Test.describe "math/interp"
      [Test.it "interp-1d" testInterp1d,
       Test.it "interp-grid" testInterpGrid,
       Test.it "interp-scattered" testInterpScattered,
       Test.it "bspline-fit" testBSplineFit,
       Test.it "cheb-fit" testChebFit,
       Test.it "minimax-fit" testMinimaxFit,
       Test.it "rational-approx" testRationalApprox,
       Test.it "pretty-repl-and-16mib-bombs" testPrettyAndBombs]
end

structure InterpTestMain =
  Main (struct val name = "math/interp" val tests = InterpTest.tests end)
val () = InterpTestMain.main ()
