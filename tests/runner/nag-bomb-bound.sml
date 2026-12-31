(* Pillar 10 (P10.M3) 16 MiB fixed-heap bomb-resistance proof for the NAG
   Mark 31.1 numerical roadmap (`math/@nag-bomb-bound`): verifies all 10
   adversarial bomb classes across the new and extended numerical libraries
   terminate cleanly with structured status values or typed `<Lib>Error.Error`
   / `MathError.Error` exceptions inside `--heap-size 16777216 --heap-limit
   16777216` with zero uncaught exceptions and zero VM OOM aborts:
     1. math-float: degree-1000 Wilkinson overflow + scaled deg-1000 Aberth
        work cap, 1/x^2 non-integrable singularity, 50-D cubature cap,
        Smolyak sparse-grid budget cap, divergent series acceleration, and
        NaN/Inf/domain bombs in Special / FloatConst / RootFind
     2. tensor: oversized Lapack.bandedToFull / Einsum resource cap
        (TensorError.LimitExceeded), singular Lapack.gesvx & unstabilizable
        Lapack.care, invalid RandLinAlg dimensions/non-finite inputs
     3. sparse-fft: oversized SparseEigen FEAST subspace/contour/dimension
        caps & singular shift inverseIteration, oversized Wavelet 3D-DWT /
        invalid level / non-finite input, Fgt resource/domain bombs
     4. math-interp: duplicate & collinear scattered sites (InterpScattered),
        oversized grid/knot/node counts under InterpLimits.strict, degenerate
        high-degree Remez/Pade, invalid non-monotone B-spline knot vectors
     5. math-diffeq: finite-time blowup ODE y' = y^2 (y(0)=1, t in [0, 2]),
        inconsistent singular DAE, unsolvable/singular BVP, tight
        DiffEqLimits.strict maxSteps / maxStateDim caps, SturmLiouville domain
     6. geom2d-mesh-pde: self-intersecting bowtie CDT polygon, impossible
        Ruppert quality angle bound & maxTriangles cap, MeshTetQuality invalid
        dihedral / maxTetrahedra cap, oversized 3D elliptic grid under
        PdeLimits.strict, hyperbolic CFL violation & singular FEM Neumann PDE
     7. math-opt: infeasible & unbounded LP / SOCP, infeasible & non-convex
        QP, infeasible SDP / LMI, infeasible NLP, exponential MILP branch-and-
        bound cleanly capped by OptLimits.strict maxBbNodes, oversized dim cap
     8. math-opt-io-codec: oversized MPS / QPS / SDPA byte cap (maxBytes),
        huge SDPA PSD block cap, malformed/truncated MPS & binary snapshot
        bomb, OptIo bounded file reader cap
     9. stats: high-dim MV Normal/t CDF cap & non-SPD covariance, excessive
        VARMA lag & singular covariance in StatsMultivar, huge Wilkinson
        formula interaction explosion & nesting depth cap (StatsFormula),
        huge PELT / optimalPartitioning & invalid penalty cap (Changepoint)
    10. finance: out-of-bounds arbitrage-violating Black & Bachelier implied
        vol, oversized option grid cap (FinanceLimits.strict), negative
        maturity / NaN spot / negative vol / extreme tree-step / inverted
        double-barrier bombs

   Exact `tests/runner/tools.sml` `boundSpecs` library list:
     ["collections", "random", "math/algebra", "math/float", "tensor",
      "sparse", "fft", "math/interp", "math/diffeq", "geom2d", "geom3d",
      "mesh", "mesh/geom", "math/pde", "math/opt", "math/opt/io",
      "stats/core", "stats/multivar", "stats", "finance"] *)
structure NagBombBound =
struct
  val nanVal : real = 0.0 / 0.0
  val posInfVal : real = Real.posInf
  val negInfVal : real = Real.negInf

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun expectCond (label : string, cond : bool) : bool =
    if cond then true
    else (print ("FAIL " ^ label ^ ": condition false\n"); false)

  fun expectMath (label : string, kinds : MathError.kind list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn MathError.Error {kind, ...} => List.exists (fn k => k = kind) kinds
                    | _ => false
    }

  fun expectTensor (label : string, codes : TensorError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn TensorError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectSparse (label : string, codes : SparseError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn SparseError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectFft (label : string, codes : FftError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn FftError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectInterp (label : string, codes : InterpError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn InterpError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectDiffEq (label : string, codes : DiffEqError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn DiffEqError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectGeom2d (label : string, codes : Geom2dError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn Geom2dError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectMesh (label : string, cats : MeshError.category list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn MeshError.Error {category, ...} => List.exists (fn c => c = category) cats
                    | _ => false
    }

  fun expectPde (label : string, codes : PdeError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn PdeError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectOpt (label : string, codes : OptError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn OptError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectStats (label : string, codes : StatsError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn StatsError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectFinance (label : string, codes : FinanceError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn FinanceError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  (* ---- Bomb 1: lib/math/float ---- *)

  fun testBomb1MathFloat () : bool =
    let
      (* 1a. Degree-1000 unscaled Wilkinson overflows constant term to +inf -> rejected *)
      val wilk1000Overflow =
        RealVector.tabulate (1001, fn k =>
          if k = 0 then 1.0
          else if k = 1000 then posInfVal
          else if k mod 2 = 0 then 1.0 else ~1.0)
      val c1 = expectMath ("float-wilkinson-1000-overflow", [MathError.Domain],
        fn () => PolyRoots.rootsReal wilk1000Overflow)

      (* 1b. Degree-1000 finite scaled Wilkinson-type polynomial: bounded Aberth budget inside 16 MiB *)
      val deg1000Finite =
        RealVector.tabulate (1001, fn k =>
          if k = 0 then 1.0
          else if k = 1 then ~500.5
          else if k = 1000 then 1.0e~20
          else
            let val s = if k mod 2 = 0 then 1.0 else ~1.0
            in s / Real.fromInt (k + 1) end)
      val res1000 = PolyRoots.rootsRealWith {maxIter = 8, tol = 1.0e~12} deg1000Finite
      val c2 = expectCond ("float-deg1000-bounded",
        Vector.length (#roots res1000) = 1000 andalso #iterations res1000 <= 8)

      (* 1c. 1/x^2 non-integrable singularity over [0, 1] *)
      val c3 =
        let
          val ok =
            (let
               val r = Integrate.quad {absTol = 1.0e~10, relTol = 1.0e~10, maxSubdivisions = 40}
                 (fn x => 1.0 / (x * x), Integrate.Finite 0.0, Integrate.Finite 1.0)
             in
               not (#converged r) andalso #evaluations r > 0
             end)
            handle MathError.Error {kind = MathError.Domain, ...} => true
                 | MathError.Error {kind = MathError.Budget, ...} => true
        in
          expectCond ("float-integrate-1overx2-singularity", ok)
        end

      (* 1d. 50-D cubature cap & Smolyak sparse-grid budget cap *)
      val lo50 = RealVector.tabulate (50, fn _ => 0.0)
      val hi50 = RealVector.tabulate (50, fn _ => 1.0)
      val c4 = expectMath ("float-cubature-50d-cap", [MathError.Domain, MathError.Budget],
        fn () => Integrate.cubature Integrate.defaultCubatureOpts
          {f = fn _ => 1.0, lower = lo50, upper = hi50})

      val lo20 = RealVector.tabulate (20, fn _ => 0.0)
      val hi20 = RealVector.tabulate (20, fn _ => 1.0)
      val c5 = expectMath ("float-sparsegrid-20d-budget", [MathError.Budget, MathError.Domain],
        fn () => Integrate.sparseGrid {
          f = fn _ => 1.0,
          lower = lo20,
          upper = hi20,
          level = 6,
          rule = Integrate.NestedClenshawCurtis,
          maxEval = 1000
        })

      (* 1e. Divergent series acceleration (rapidly growing terms) *)
      val divTerms = RealVector.tabulate (40, fn k =>
        let
          fun pow2 (0, acc) = acc
            | pow2 (m, acc) = pow2 (m - 1, acc * 2.0)
          val sign = if k mod 2 = 0 then 1.0 else ~1.0
        in
          sign * pow2 (k, 1.0)
        end)
      val divPartials =
        let
          val arr = Array.array (40, 0.0)
          fun fill (i, acc) =
            if i >= 40 then ()
            else
              let val next = acc + RealVector.sub (divTerms, i)
              in Array.update (arr, i, next); fill (i + 1, next) end
          val () = fill (0, 0.0)
        in
          RealVector.tabulate (40, fn i => Array.sub (arr, i))
        end
      val wynnDiv = Series.wynnEpsilon divPartials
      val levinDiv = Series.levinU divTerms
      val eulerDiv = Series.eulerAlt divTerms
      val c6 = expectCond ("float-series-divergent-bounded",
        #termsUsed wynnDiv <= 40 andalso #termsUsed levinDiv <= 40 andalso #termsUsed eulerDiv <= 40)
      val c7 = expectMath ("float-series-nan-domain", [MathError.Domain],
        fn () => Series.levinU (rv [1.0, nanVal, 0.5]))

      (* 1f. NaN/Inf/domain bombs in Special, FloatConst, and RootFind *)
      val spChecks =
        Real.isNan (Special.erf nanVal)
        andalso Real.isNan (Special.besselJ (0.5, nanVal))
        andalso Real.isNan (Special.besselY (0.0, ~1.0))
        andalso Real.isNan (Special.besselK (1.0, ~2.0))
        andalso Real.isNan (Special.lambertW0 ~1.0)
        andalso Real.isNan (Special.ellipK 2.0)
        andalso Real.isNan (Special.hyp2f1 (1.0, 2.0, ~3.0, 0.5))
        andalso Real.isNan (Special.besselJZero (0.0, 0))
        andalso Real.== (Special.airyAi posInfVal, 0.0)
        andalso Real.isNan (#re (Special.faddeeva (Complex.rect (nanVal, 1.0))))
      val c8 = expectCond ("float-special-nan-inf-domain", spChecks)
      val c9 = expectMath ("float-const-ulp-nan", [MathError.Domain],
        fn () => FloatConst.ulp nanVal)
      val c10 = expectMath ("float-rootfind-no-bracket", [MathError.Domain],
        fn () => RootFind.brent {f = fn x => x * x + 1.0, a = ~1.0, b = 1.0, tol = 1.0e~10, maxIter = 50})
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9 andalso c10
    end

  (* ---- Bomb 2: lib/tensor ---- *)

  fun testBomb2Tensor () : bool =
    let
      (* 2a. Oversized bandedToFull pre-allocation cap (1e6 x 1e6 -> LimitExceeded) *)
      val hugeBanded : real Blas.banded = {
        m = 1000000,
        n = 1000000,
        kl = 1,
        ku = 1,
        data = Tensor.zeros TensorDtype.f64 [3, 1]
      }
      val c1 = expectTensor ("tensor-bandedToFull-limit", [TensorError.LimitExceeded],
        fn () => Lapack.bandedToFull hugeBanded)

      (* 2b. Oversized symmetric banded & Einsum strict intermediate limit *)
      val hugeSymBanded : real Blas.sym_banded = {
        uplo = Blas.Upper,
        n = 1000000,
        k = 1,
        data = Tensor.zeros TensorDtype.f64 [2, 1]
      }
      val c2 = expectTensor ("tensor-symBandedToFull-limit", [TensorError.LimitExceeded],
        fn () => Lapack.symBandedToFull {kind = Lapack.PackSymmetric} hugeSymBanded)

      (* 2c. Singular system in Lapack.gesvx *)
      val singA = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 2.0, 3.0,
        2.0, 4.0, 6.0,
        3.0, 6.0, 9.0
      ])
      val rhs3 = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      val c3 = expectTensor ("tensor-gesvx-singular", [TensorError.SingularMatrix],
        fn () => Lapack.gesvx {equilibrate = true} (singA, rhs3))

      (* 2d. Singular R / unstabilizable system in Lapack.care *)
      val eye2 = Tensor.eye TensorDtype.f64 {rows = 2, cols = 2, k = 0}
      val zero21 = Tensor.zeros TensorDtype.f64 [2, 1]
      val zero11 = Tensor.zeros TensorDtype.f64 [1, 1]
      val c4 = expectTensor ("tensor-care-singular-r",
        [TensorError.NotPositiveDefinite, TensorError.SingularMatrix, TensorError.ConvergenceFailure],
        fn () => Lapack.care {a = eye2, b = zero21, q = eye2, r = zero11, s = NONE})

      val one11 = Tensor.ones TensorDtype.f64 [1, 1]
      val c5 = expectTensor ("tensor-care-unstabilizable",
        [TensorError.SingularMatrix, TensorError.ConvergenceFailure, TensorError.NotPositiveDefinite],
        fn () => Lapack.care {a = eye2, b = zero21, q = eye2, r = one11, s = NONE})

      (* 2e. Invalid RandLinAlg dimensions & non-finite inputs *)
      val g0 = Random.fromSeed 0w12345
      val mat34 = Tensor.ones TensorDtype.f64 [3, 4]
      val vec4 = Tensor.ones TensorDtype.f64 [4]
      val nanMat = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, nanVal, 0.0, 1.0])
      val c6 = expectTensor ("tensor-rsvd-zero-rank", [TensorError.InvalidShape],
        fn () => RandLinAlg.rsvd {rank = 0, oversample = 2, powerIter = 1, sketch = RandLinAlg.SketchGaussian} mat34 g0)
      val c7 = expectTensor ("tensor-rsvd-1d-input", [TensorError.ShapeMismatch, TensorError.InvalidShape],
        fn () => RandLinAlg.rsvd {rank = 2, oversample = 1, powerIter = 0, sketch = RandLinAlg.SketchGaussian} vec4 g0)
      val c8 = expectTensor ("tensor-rsvd-nan", [TensorError.NonFiniteInput],
        fn () => RandLinAlg.rsvd {rank = 1, oversample = 0, powerIter = 0, sketch = RandLinAlg.SketchGaussian} nanMat g0)
      val c9 = expectTensor ("tensor-dctproj-targetdim-gt-n", [TensorError.InvalidShape, TensorError.ShapeMismatch],
        fn () => RandLinAlg.dctProjection {targetDim = 10} mat34 g0)
      val c10 = expectTensor ("tensor-nystrom-nonsquare", [TensorError.ShapeMismatch, TensorError.InvalidShape],
        fn () => RandLinAlg.nystrom {rank = 2, oversample = 0} mat34 g0)
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9 andalso c10
    end

  (* ---- Bomb 3: lib/sparse & lib/fft ---- *)

  fun testBomb3SparseAndFft () : bool =
    let
      (* 3a. SparseEigen FEAST oversized subspace, oversized dim, invalid contour *)
      val spEye16 = SparseMat.eye TensorDtype.f64 16
      val tightSparseLim : SparseLimits.t = {
        maxDim = #maxDim SparseLimits.strict,
        maxNnz = #maxNnz SparseLimits.strict,
        maxFactorNnz = #maxFactorNnz SparseLimits.strict,
        maxDenseBytes = IntInf.fromInt 64,
        maxFormatBytes = #maxFormatBytes SparseLimits.strict,
        maxTensorRank = #maxTensorRank SparseLimits.strict,
        maxBlockSize = #maxBlockSize SparseLimits.strict
      }
      val strictFeast : SparseEigen.feast_options = {
        m0 = 16,
        numNodes = 4,
        quadrature = SparseEigen.FeastGaussLegendre,
        linearSolver = SparseEigen.FeastDirectLu,
        tol = 1.0e~8,
        maxIter = 5,
        adaptive = false,
        seed = 0w7,
        limits = tightSparseLim
      }
      val c1 = expectSparse ("sparse-feast-oversized-subspace", [SparseError.LimitExceeded],
        fn () => SparseEigen.feastHermitian strictFeast {a = spEye16, emin = 0.0, emax = 2.0})
      val spEye4 = SparseMat.eye TensorDtype.f64 4

      val hugeDimFeast : SparseEigen.feast_options = {
        m0 = 4,
        numNodes = 4,
        quadrature = SparseEigen.FeastGaussLegendre,
        linearSolver = SparseEigen.FeastDirectLu,
        tol = 1.0e~8,
        maxIter = 5,
        adaptive = false,
        seed = 0w7,
        limits = SparseLimits.strict
      }
      val c2 = expectSparse ("sparse-feastInit-oversized-n", [SparseError.LimitExceeded],
        fn () => SparseEigen.feastInit hugeDimFeast {
          n = 100000000,
          hermitian = true,
          generalized = false,
          contour = SparseEigen.FeastInterval {emin = 0.0, emax = 1.0}
        })

      val c3 = expectSparse ("sparse-feast-inverted-interval", [SparseError.InvalidOption],
        fn () => SparseEigen.feastHermitian SparseEigen.defaultFeastOptions {a = spEye4, emin = 5.0, emax = 1.0})

      val c4 = expectSparse ("sparse-feast-bad-polygon", [SparseError.InvalidOption],
        fn () => SparseEigen.feastGeneral SparseEigen.defaultFeastOptions {
          a = spEye4,
          contour = SparseEigen.FeastPolygon [{re = 0.0, im = 0.0}, {re = 1.0, im = 0.0}]
        })

      (* 3b. Singular shift in SparseEigen.inverseIteration *)
      val spZero4 = SparseMat.fromTriplets TensorDtype.f64 {rows = 4, cols = 4, entries = []}
      val c5 = expectSparse ("sparse-inviter-singular-shift", [SparseError.SingularMatrix],
        fn () => SparseEigen.inverseIteration {shift = 0.0, tol = 1.0e~8, maxIter = 10, seed = 0w1} spZero4)

      (* 3c. Wavelet 3D-DWT limit cap, invalid wavelet level, unsupported family, NaN input *)
      val vol8 = Tensor.ones TensorDtype.f64 [8, 8, 8]
      val tightFftLim : FftError.limits = {
        maxElements = IntInf.fromInt 64,
        maxPlanBytes = IntInf.fromInt 4096,
        maxRank = 4,
        maxNufftGrid = IntInf.fromInt 1024,
        maxSegments = 16,
        maxWaveletLevel = 2
      }
      val c6 = expectFft ("fft-dwt3d-maxElements-cap", [FftError.LimitExceeded],
        fn () => Wavelet.dwt3d {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, limits = tightFftLim} vol8)

      val vol4 = Tensor.ones TensorDtype.f64 [4, 4, 4]
      val c7 = expectFft ("fft-wavedec3-excess-level", [FftError.LimitExceeded, FftError.InvalidArgument],
        fn () => Wavelet.wavedec3 {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, level = SOME 500, limits = tightFftLim} vol4)

      val c8 = expectFft ("fft-wavelet-unsupported-db99", [FftError.UnsupportedWavelet],
        fn () => Wavelet.dwt3d {wavelet = Wavelet.Db 99, mode = Wavelet.Symmetric, limits = FftLimits.strict} vol4)

      val nanSig = Tensor.fromList TensorDtype.f64 ([8], [1.0, nanVal, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
      val c9 = expectFft ("fft-wavelet-nan-input", [FftError.NonFiniteInput],
        fn () => Wavelet.denoise1d {
          wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, level = SOME 1,
          rule = Wavelet.VisuShrink, threshMode = Wavelet.Soft, limits = FftLimits.strict
        } nanSig)

      (* 3d. FGT limit cap, bad bandwidth, NaN input *)
      val pts100 = Tensor.zeros TensorDtype.f64 [100, 2]
      val wts100 = Tensor.ones TensorDtype.f64 [100]
      val fgtTight : Fgt.options = {
        h = 0.5,
        eps = 1.0e~6,
        method = Fgt.Auto,
        maxClusters = NONE,
        maxOrder = NONE,
        limits = tightFftLim
      }
      val c10 = expectFft ("fft-fgt-maxElements-cap", [FftError.LimitExceeded],
        fn () => Fgt.evaluate fgtTight {sources = pts100, weights = wts100, targets = pts100})

      val pts4 = Tensor.zeros TensorDtype.f64 [4, 2]
      val wts4 = Tensor.ones TensorDtype.f64 [4]
      val c11 = expectFft ("fft-fgt-nonpos-bandwidth", [FftError.InvalidArgument],
        fn () => Fgt.evaluate (Fgt.defaultOptions {h = ~0.5, eps = 1.0e~6}) {sources = pts4, weights = wts4, targets = pts4})

      val nanWts = Tensor.fromList TensorDtype.f64 ([4], [1.0, nanVal, 1.0, 1.0])
      val c12 = expectFft ("fft-fgt-nan-weights", [FftError.NonFiniteInput],
        fn () => Fgt.evaluate (Fgt.defaultOptions {h = 0.5, eps = 1.0e~6}) {sources = pts4, weights = nanWts, targets = pts4})
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6
      andalso c7 andalso c8 andalso c9 andalso c10 andalso c11 andalso c12
    end

  (* ---- Bomb 4: lib/math/interp ---- *)

  fun testBomb4MathInterp () : bool =
    let
      (* 4a. Duplicate scattered sites (8 sites >= 7 required for quadratic Shepard) *)
      val dupPts = Tensor.fromList TensorDtype.f64 ([8, 2], [
        0.0, 0.0,
        1.0, 0.0,
        0.0, 1.0,
        1.0, 1.0,
        0.5, 0.2,
        0.2, 0.5,
        0.8, 0.7,
        0.0, 0.0
      ])
      val vals8 = rv [1.0, 2.0, 3.0, 4.0, 2.5, 1.5, 3.5, 4.0]
      val c1 = expectInterp ("interp-shepard-duplicate-sites", [InterpError.DuplicateNodes],
        fn () => InterpScattered.shepard {
          points = dupPts, values = vals8, order = InterpScattered.ShepardQuadratic,
          nq = NONE, nw = NONE, limits = SOME InterpLimits.strict
        })
      val c2 = expectInterp ("interp-rbf-duplicate-sites", [InterpError.DuplicateNodes, InterpError.SingularSystem],
        fn () => InterpScattered.rbf {
          points = dupPts, values = vals8, kernel = InterpScattered.ThinPlateSpline,
          polyDegree = NONE, smoothing = 0.0, limits = SOME InterpLimits.strict
        })

      (* 4b. Collinear 2D scattered sites *)
      val colPts = Tensor.fromList TensorDtype.f64 ([5, 2], [
        0.0, 0.0,
        1.0, 1.0,
        2.0, 2.0,
        3.0, 3.0,
        4.0, 4.0
      ])
      val vals5 = rv [0.0, 1.0, 2.0, 3.0, 4.0]
      val c3 = expectInterp ("interp-cloughTocher-collinear",
        [InterpError.SingularSystem, InterpError.InsufficientData, InterpError.InvalidInput],
        fn () => InterpScattered.cloughTocher2d {
          points = colPts, values = vals5, grads = NONE, fillValue = NONE,
          limits = SOME InterpLimits.strict
        })
      val c4 = expectInterp ("interp-delaunay-collinear",
        [InterpError.SingularSystem, InterpError.InsufficientData, InterpError.InvalidInput],
        fn () => InterpScattered.delaunayLinear {
          points = colPts, values = vals5, fillValue = NONE,
          limits = SOME InterpLimits.strict
        })

      (* 4c. Oversized grid dim & cell cap under InterpLimits.strict *)
      val axes7 = Vector.tabulate (7, fn _ => rv [0.0, 1.0])
      val grid7 = Tensor.zeros TensorDtype.f64 [2, 2, 2, 2, 2, 2, 2]
      val c5 = expectInterp ("interp-grid-7d-strict-cap", [InterpError.LimitExceeded],
        fn () => InterpGrid.create {
          axes = axes7, values = grid7, method = InterpGrid.Linear,
          bounds = InterpGrid.BoundsClamp, limits = SOME InterpLimits.strict
        })

      val tightInterpLim : InterpLimits.t = {
        maxNodes = 6,
        maxDim = 3,
        maxDegree = 4,
        maxKnots = 8,
        maxIter = 50,
        maxCells = IntInf.fromInt 16
      }
      val ax5 = rv [0.0, 1.0, 2.0, 3.0, 4.0]
      val grid25 = Tensor.zeros TensorDtype.f64 [5, 5]
      val c6 = expectInterp ("interp-grid-maxCells-cap", [InterpError.LimitExceeded],
        fn () => InterpGrid.create {
          axes = Vector.fromList [ax5, ax5], values = grid25, method = InterpGrid.Linear,
          bounds = InterpGrid.BoundsClamp, limits = SOME tightInterpLim
        })

      (* 4d. Oversized knot / degree / node counts *)
      val xs10 = RealVector.tabulate (10, fn i => Real.fromInt i)
      val c7 = expectInterp ("interp-1d-maxNodes-cap", [InterpError.LimitExceeded],
        fn () => Interp1d.barycentricLagrange {xs = xs10, ys = xs10, limits = SOME tightInterpLim})

      val knots10 = RealVector.tabulate (10, fn i => Real.fromInt (i + 1) * 0.5)
      val c8 = expectInterp ("interp-bspline-maxKnots-cap", [InterpError.LimitExceeded],
        fn () => BSplineFit.fitCurveLS {
          xs = xs10, ys = xs10, weights = NONE, interiorKnots = knots10,
          degree = 3, lo = NONE, hi = NONE, extrap = NONE, limits = SOME tightInterpLim
        })

      (* 4e. Degenerate high-degree Remez & Pade *)
      val c9 = expectInterp ("interp-remez-deg50-strict-cap", [InterpError.LimitExceeded],
        fn () => MinimaxFit.remez {
          f = Math.exp, a = ~1.0, b = 1.0, degree = 50,
          tol = NONE, maxIter = NONE, limits = SOME InterpLimits.strict
        })
      val c10 = expectInterp ("interp-pade-deg30-strict-cap", [InterpError.LimitExceeded],
        fn () => RationalApprox.pade {
          coeffs = RealVector.tabulate (65, fn _ => 1.0),
          numDeg = 30, denDeg = 30, tol = NONE, limits = SOME InterpLimits.strict
        })
      val c11 = expectInterp ("interp-rational-zero-denom", [InterpError.InvalidInput, InterpError.SingularSystem],
        fn () => RationalApprox.fromPolyQuotient {num = rv [1.0], den = rv [0.0, 0.0]})

      (* 4f. Invalid non-monotone knot vector *)
      val c12 = expectInterp ("interp-bspline-unsorted-knots", [InterpError.UnsortedNodes, InterpError.InvalidInput],
        fn () => BSplineFit.fromKnotsCoeffs {
          knots = rv [0.0, 0.0, 1.0, 0.5, 2.0, 2.0],
          coeffs = rv [1.0, 1.0, 1.0, 1.0],
          degree = 1,
          extrap = Spline.ExtrapClamp
        })
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6
      andalso c7 andalso c8 andalso c9 andalso c10 andalso c11 andalso c12
    end

  (* ---- Bomb 5: lib/math/diffeq ---- *)

  fun testBomb5MathDiffEq () : bool =
    let
      val tightLim : DiffEqLimits.t = {
        maxStateDim = 8,
        maxSteps = 80,
        maxMeshNodes = 40,
        maxNewtonIter = 20,
        maxQuadNodes = 64,
        maxBytes = IntInf.fromInt 1048576
      }

      (* 5a. Finite-time blowup ODE y' = y^2, y(0) = 1 on [0, 2] (blows up at t = 1) *)
      fun runBlowup (meth : Ivp.method) : bool =
        let
          val opts : Ivp.options = {
            method = meth,
            rtol = 1.0e~6,
            atol = 1.0e~9,
            atolVec = NONE,
            initialStep = SOME 0.05,
            minStep = 1.0e~12,
            maxStep = SOME 0.25,
            maxOrder = NONE,
            stiffCheck = false,
            limits = SOME tightLim
          }
          val prob = {
            rhs = fn (_, y) =>
              let val v = RealVector.sub (y, 0)
              in rv [v * v] end,
            t0 = 0.0,
            t1 = 2.0,
            y0 = rv [1.0],
            jacobian = Ivp.FiniteDiffDense,
            mass = Ivp.MassIdentity,
            events = []
          }
        in
          (let val sol = Ivp.solve opts prob
           in #status sol <> Ivp.Completed end)
          handle DiffEqError.Error {code, ...} =>
            code = DiffEqError.StepUnderflow
            orelse code = DiffEqError.LimitExceeded
            orelse code = DiffEqError.NonFiniteInput
            orelse code = DiffEqError.ConvergenceFailure
            orelse code = DiffEqError.SingularJacobian
        end
      val c1 = expectCond ("diffeq-blowup-rk45", runBlowup Ivp.RK45)
      val c2 = expectCond ("diffeq-blowup-radau", runBlowup Ivp.RadauIIA5)

      (* 5b. Inconsistent singular DAE: F(t, y, y') = [y0' - y1, 0*y1 + 1] = 0 *)
      val c3 = expectDiffEq ("diffeq-dae-inconsistent-singular",
        [DiffEqError.InconsistentInitial, DiffEqError.SingularJacobian, DiffEqError.ConvergenceFailure],
        fn () => Dae.solve {
          method = Dae.BdfDassl,
          rtol = 1.0e~6,
          atol = 1.0e~9,
          atolVec = NONE,
          initialStep = NONE,
          minStep = 1.0e~12,
          maxStep = NONE,
          maxOrder = NONE,
          excludeAlgebraic = true,
          computeConsistentIC = true,
          limits = SOME tightLim
        } {
          residual = fn (_, y, yp) =>
            rv [RealVector.sub (yp, 0) - RealVector.sub (y, 1), 1.0],
          t0 = 0.0,
          t1 = 1.0,
          y0 = rv [0.0, 0.0],
          yp0 = rv [0.0, 0.0],
          varKinds = SOME (Vector.fromList [Dae.Differential, Dae.Algebraic]),
          jacobian = Dae.DaeFiniteDiffDense,
          events = []
        })

      (* 5c. Unsolvable / singular BVP: y'' = 0 with contradictory y'(0)=0 and y'(1)=1 *)
      val c4 =
        let
          val unsOk =
            (let
               val sol = Bvp.collocate {
                 order = Bvp.Order4,
                 tol = 1.0e~6,
                 bcTol = 1.0e~8,
                 maxMeshNodes = 25,
                 maxMeshIter = 5,
                 maxNewtonIter = 10,
                 limits = SOME tightLim
               } {
                 rhs = fn (_, y, _) => rv [RealVector.sub (y, 1), 0.0],
                 bc = fn (ya, yb, _) =>
                   rv [RealVector.sub (ya, 1), RealVector.sub (yb, 1) - 1.0],
                 xs = rv [0.0, 0.25, 0.5, 0.75, 1.0],
                 yInit = Vector.tabulate (5, fn _ => rv [0.0, 0.0]),
                 pInit = rv [],
                 jacobians = Bvp.noJacobians
               }
             in
               #status sol <> Bvp.Converged
             end)
            handle DiffEqError.Error _ => true
        in
          expectCond ("diffeq-bvp-unsolvable-singular", unsOk)
        end

      (* 5d. Tight maxSteps cap & maxStateDim cap *)
      val stepCapLim : DiffEqLimits.t = {
        maxStateDim = 4,
        maxSteps = 3,
        maxMeshNodes = 40,
        maxNewtonIter = 20,
        maxQuadNodes = 64,
        maxBytes = IntInf.fromInt 1048576
      }
      val c5 =
        let
          val ok =
            (let
               val sol = Ivp.solve {
                 method = Ivp.RK45,
                 rtol = 1.0e~8,
                 atol = 1.0e~10,
                 atolVec = NONE,
                 initialStep = SOME 0.01,
                 minStep = 1.0e~14,
                 maxStep = SOME 0.1,
                 maxOrder = NONE,
                 stiffCheck = false,
                 limits = SOME stepCapLim
               } {
                 rhs = fn (_, y) => rv [RealVector.sub (y, 1), ~(RealVector.sub (y, 0))],
                 t0 = 0.0,
                 t1 = 100.0,
                 y0 = rv [1.0, 0.0],
                 jacobian = Ivp.FiniteDiffDense,
                 mass = Ivp.MassIdentity,
                 events = []
               }
             in
               #status sol = Ivp.StepLimitReached
             end)
            handle DiffEqError.Error {code = DiffEqError.LimitExceeded, ...} => true
        in
          expectCond ("diffeq-ivp-maxSteps-cap", ok)
        end

      val c6 = expectDiffEq ("diffeq-ivp-maxStateDim-cap", [DiffEqError.LimitExceeded],
        fn () => Ivp.solve {
          method = Ivp.RK45,
          rtol = 1.0e~6,
          atol = 1.0e~9,
          atolVec = NONE,
          initialStep = NONE,
          minStep = 1.0e~14,
          maxStep = NONE,
          maxOrder = NONE,
          stiffCheck = false,
          limits = SOME stepCapLim
        } {
          rhs = fn (_, y) => y,
          t0 = 0.0,
          t1 = 1.0,
          y0 = RealVector.tabulate (10, fn _ => 1.0),
          jacobian = Ivp.FiniteDiffDense,
          mass = Ivp.MassIdentity,
          events = []
        })

      (* 5e. Invalid Sturm-Liouville negative index *)
      val c7 = expectDiffEq ("diffeq-sl-neg-index", [DiffEqError.InvalidInput, DiffEqError.InvalidConfig],
        fn () => SturmLiouville.eigenvalue SturmLiouville.defaultOptions {
          p = fn _ => 1.0,
          q = fn _ => 0.0,
          w = fn _ => 1.0,
          a = SturmLiouville.Finite 0.0,
          b = SturmLiouville.Finite 1.0,
          bcA = SturmLiouville.Regular {alpha = 1.0, beta = 0.0},
          bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
        } ~1)
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6 andalso c7
    end

  (* ---- Bomb 6: lib/geom2d, lib/mesh/geom, lib/math/pde ---- *)

  fun testBomb6GeomMeshPde () : bool =
    let
      (* 6a. Self-intersecting CDT polygon (both asymmetric non-simple & zero-area bowtie) *)
      val asymSelfInt : Geom2dMesh.polygon_with_holes = {
        exterior = Vector.fromList [
          {x = 0.0, y = 0.0},
          {x = 3.0, y = 0.0},
          {x = 3.0, y = 2.0},
          {x = 1.0, y = ~1.0},
          {x = 0.0, y = 2.0}
        ],
        holes = Vector.fromList []
      }
      val symBowtie : Geom2dMesh.polygon_with_holes = {
        exterior = Vector.fromList [
          {x = 0.0, y = 0.0},
          {x = 1.0, y = 1.0},
          {x = 1.0, y = 0.0},
          {x = 0.0, y = 1.0}
        ],
        holes = Vector.fromList []
      }
      val c1 = expectGeom2d ("geom2d-self-intersecting-nonsimple", [Geom2dError.NonSimplePolygon],
        fn () => Geom2dFemMesh.pslgFromPolygon asymSelfInt)
        andalso expectGeom2d ("geom2d-bowtie-degenerate", [Geom2dError.DegenerateGeometry, Geom2dError.NonSimplePolygon],
        fn () => Geom2dFemMesh.pslgFromPolygon symBowtie)

      (* 6b. Impossible Ruppert quality angle bound (> 34 deg) & maxTriangles cap *)
      val unitSquare : Geom2dMesh.polygon_with_holes = {
        exterior = Vector.fromList [
          {x = 0.0, y = 0.0},
          {x = 1.0, y = 0.0},
          {x = 1.0, y = 1.0},
          {x = 0.0, y = 1.0}
        ],
        holes = Vector.fromList []
      }
      val sqPslg = Geom2dFemMesh.pslgFromPolygon unitSquare
      val c2 = expectGeom2d ("geom2d-ruppert-impossible-angle45", [Geom2dError.InvalidInput],
        fn () => Geom2dFemMesh.refineRuppert {
          minAngleDeg = 45.0,
          maxArea = NONE,
          sizing = NONE,
          maxVertices = 200,
          maxTriangles = 400,
          allowBoundarySplit = true
        } sqPslg)

      val c3 =
        let
          val ok =
            (let
               val m = Geom2dFemMesh.refineRuppert {
                 minAngleDeg = 25.0,
                 maxArea = SOME 1.0e~6,
                 sizing = NONE,
                 maxVertices = 12,
                 maxTriangles = 12,
                 allowBoundarySplit = true
               } sqPslg
             in
               Vector.length (#triangles m) <= 12
             end)
            handle Geom2dError.Error {code = Geom2dError.LimitExceeded, ...} => true
        in
          expectCond ("geom2d-ruppert-maxTriangles-cap", ok)
        end

      (* 6c. MeshTetQuality invalid dihedral threshold & tight maxTetrahedra cap *)
      val c4 = expectMesh ("mesh-tet-invalid-sliver-deg", [MeshError.Degenerate],
        fn () => MeshTetQuality.tetMetrics {sliverDihedralDeg = 90.0}
          ({x = 0.0, y = 0.0, z = 0.0},
           {x = 1.0, y = 0.0, z = 0.0},
           {x = 0.0, y = 1.0, z = 0.0},
           {x = 0.0, y = 0.0, z = 1.0}))

      val cubePts = Vector.fromList [
        {x = 0.0, y = 0.0, z = 0.0}, {x = 1.0, y = 0.0, z = 0.0},
        {x = 1.0, y = 1.0, z = 0.0}, {x = 0.0, y = 1.0, z = 0.0},
        {x = 0.0, y = 0.0, z = 1.0}, {x = 1.0, y = 0.0, z = 1.0},
        {x = 1.0, y = 1.0, z = 1.0}, {x = 0.0, y = 1.0, z = 1.0}
      ]
      val cubeTets = MeshHull.delaunay3d cubePts
      val c5 =
        let
          val ok =
            (let
               val refined = MeshTetQuality.refineDelaunay3d {
                 maxRadiusEdgeRatio = 1.5,
                 maxVolume = SOME 1.0e~6,
                 maxEdgeLength = NONE,
                 minDihedralDeg = NONE,
                 maxVertices = 10,
                 maxTetrahedra = 10,
                 smoothIterations = 0
               } cubeTets
             in
               Vector.length (#tetrahedra refined) <= 10
             end)
            handle MeshError.Error {category = MeshError.LimitExceeded, ...} => true
        in
          expectCond ("mesh-tet-maxTetrahedra-cap", ok)
        end

      (* 6d. Oversized 3D elliptic grid under PdeLimits.strict (200^3 = 8M > 16384) *)
      val zeroBc3 = PdeElliptic.Dirichlet3d (fn (_, _, _) => 0.0)
      val c6 = expectPde ("pde-elliptic-3d-200cube-cap", [PdeError.LimitExceeded],
        fn () => PdeElliptic.solve3d {
          solver = PdeElliptic.GeometricMg PdeElliptic.VCycle,
          preSmooth = 1,
          postSmooth = 1,
          tol = 1.0e~6,
          maxIter = 10,
          limits = SOME PdeLimits.strict
        } {
          xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
          nx = 200, ny = 200, nz = 200,
          a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, bz = fn _ => 0.0,
          c = fn _ => 0.0, f = fn _ => 1.0,
          xMinBc = zeroBc3, xMaxBc = zeroBc3,
          yMinBc = zeroBc3, yMaxBc = zeroBc3,
          zMinBc = zeroBc3, zMaxBc = zeroBc3
        })

      (* 6e. Hyperbolic CFL violation bomb & 1D MOL invalid domain *)
      val euler = PdeHyperbolic.eulerLaw {gamma = 1.4}
      val uConst = PdeHyperbolic.eulerPrimToCons {gamma = 1.4} {rho = 1.0, u = 0.0, p = 1.0}
      val c7 = expectPde ("pde-hyperbolic-cfl-violation", [PdeError.CflViolation, PdeError.InvalidConfig],
        fn () => PdeHyperbolic.solve {
          fluxScheme = PdeHyperbolic.Hllc,
          reconstruction = PdeHyperbolic.PieceConst,
          integrator = PdeHyperbolic.SspRk3,
          cfl = 5.0,
          fixedDt = SOME 5.0,
          entropyFix = 1.0e~2,
          rtol = 1.0e~6,
          atol = 1.0e~9,
          limits = SOME PdeLimits.strict
        } {
          law = euler,
          xMin = 0.0,
          xMax = 1.0,
          nx = 20,
          t0 = 0.0,
          t1 = 1.0,
          u0 = fn _ => uConst,
          leftBc = PdeHyperbolic.Transmissive,
          rightBc = PdeHyperbolic.Transmissive
        })

      val c8 = expectPde ("pde-1d-mol-unsorted-grid", [PdeError.InvalidDomain],
        fn () => Pde1dMol.solveFd {
          rtol = 1.0e~6,
          atol = 1.0e~9,
          initialStep = NONE,
          maxStep = NONE,
          limits = SOME PdeLimits.strict
        } {
          pde = {
            numPde = 1,
            geometry = Pde1dMol.Cartesian,
            pMatrix = NONE,
            flux = fn {ux, ...} => ux,
            source = fn _ => rv [0.0],
            leftBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
            rightBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
            coupledOde = NONE
          },
          xs = rv [0.0, 0.5, 0.3, 1.0],
          t0 = 0.0,
          t1 = 0.1,
          u0 = fn _ => rv [0.0]
        })

      (* 6f. Singular zero-diffusion 2D FEM Poisson & tight maxElements limit cap *)
      val sqMesh = Geom2dFemMesh.constrainedDelaunay sqPslg
      val tightFemLim : PdeLimits.t = {
        maxGridNodes = #maxGridNodes PdeLimits.strict,
        maxElements = 1,
        maxTimeSteps = #maxTimeSteps PdeLimits.strict,
        maxRefinementLevels = #maxRefinementLevels PdeLimits.strict,
        maxComponents = #maxComponents PdeLimits.strict,
        maxBytes = #maxBytes PdeLimits.strict
      }
      val c9 = expectPde ("pde-fem2d-singular-zero-diffusion", [PdeError.SingularSystem, PdeError.InvalidConfig],
        fn () => PdeFem2d.solveElliptic {
          order = PdeFem2d.P1,
          quadDegree = 3,
          solver = PdeFem2d.FemDirect,
          tol = 1.0e~8,
          maxIter = 100,
          limits = SOME PdeLimits.strict
        } sqMesh {
          diffusion = fn _ => PdeFem2d.isotropic 0.0,
          convection = NONE,
          reaction = NONE,
          source = fn _ => 1.0,
          bcForMarker = fn _ => NONE
        })
        andalso expectPde ("pde-fem2d-maxElements-cap", [PdeError.LimitExceeded],
        fn () => PdeFem2d.solveElliptic {
          order = PdeFem2d.P1,
          quadDegree = 3,
          solver = PdeFem2d.FemDirect,
          tol = 1.0e~8,
          maxIter = 100,
          limits = SOME tightFemLim
        } sqMesh {
          diffusion = fn _ => PdeFem2d.isotropic 1.0,
          convection = NONE,
          reaction = NONE,
          source = fn _ => 1.0,
          bcForMarker = fn m => if m = 1 then SOME (PdeFem2d.FemDirichlet (fn _ => 0.0)) else NONE
        })
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9
    end

  (* ---- Bomb 7: lib/math/opt ---- *)

  fun testBomb7MathOpt () : bool =
    let
      val lpOpts : OptLp.options = {
        method = OptLp.Auto,
        presolve = true,
        scale = true,
        crossover = true,
        tolFeas = 1.0e~8,
        tolOpt = 1.0e~8,
        tolGap = 1.0e~8,
        maxIter = 500,
        refactorFreq = 50,
        limits = OptLimits.strict
      }

      (* 7a. Infeasible LP: x0 + x1 <= 1 and x0 + x1 >= 3 *)
      val aInfLp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.0)]
      }
      val solInfLp = OptLp.solve lpOpts {
        sense = OptLp.Minimize,
        c = rv [1.0, 1.0],
        objOffset = 0.0,
        a = aInfLp,
        rowLower = rv [negInfVal, 3.0],
        rowUpper = rv [1.0, posInfVal],
        colLower = rv [0.0, 0.0],
        colUpper = rv [posInfVal, posInfVal]
      }
      val c1 = expectCond ("opt-lp-infeasible", #status solInfLp = OptLp.Infeasible)

      (* 7b. Unbounded LP: min -x0 - x1 s.t. x0 - x1 <= 1, x >= 0 *)
      val aUnbLp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 1, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, ~1.0)]
      }
      val solUnbLp = OptLp.solve lpOpts {
        sense = OptLp.Minimize,
        c = rv [~1.0, ~1.0],
        objOffset = 0.0,
        a = aUnbLp,
        rowLower = rv [negInfVal],
        rowUpper = rv [1.0],
        colLower = rv [0.0, 0.0],
        colUpper = rv [posInfVal, posInfVal]
      }
      val c2 = expectCond ("opt-lp-unbounded",
        #status solUnbLp = OptLp.Unbounded orelse #status solUnbLp = OptLp.InfeasibleOrUnbounded)

      (* 7c. Non-convex QP rejected by convex IPM + infeasible QP *)
      val negH = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 2, entries = [(0, 0, ~2.0), (1, 1, ~2.0)]
      }
      val posH = SparseMat.eye TensorDtype.f64 2
      val qpIpmOpts : OptQp.options = {
        method = OptQp.Ipm,
        tolFeas = 1.0e~8,
        tolOpt = 1.0e~8,
        tolGap = 1.0e~8,
        maxIter = 200,
        rho = 0.1,
        alpha = 1.6,
        limits = OptLimits.strict
      }
      val c3 = expectOpt ("opt-qp-nonconvex-ipm", [OptError.NonConvexProblem],
        fn () => OptQp.solve qpIpmOpts {
          sense = OptLp.Minimize,
          h = negH,
          c = rv [0.0, 0.0],
          objOffset = 0.0,
          a = aInfLp,
          rowLower = rv [negInfVal, negInfVal],
          rowUpper = rv [10.0, 10.0],
          colLower = rv [0.0, 0.0],
          colUpper = rv [5.0, 5.0]
        })

      val solInfQp = OptQp.solve {
        method = OptQp.ActiveSet,
        tolFeas = 1.0e~8,
        tolOpt = 1.0e~8,
        tolGap = 1.0e~8,
        maxIter = 200,
        rho = 0.1,
        alpha = 1.6,
        limits = OptLimits.strict
      } {
        sense = OptLp.Minimize,
        h = posH,
        c = rv [0.0, 0.0],
        objOffset = 0.0,
        a = aInfLp,
        rowLower = rv [negInfVal, 3.0],
        rowUpper = rv [1.0, posInfVal],
        colLower = rv [0.0, 0.0],
        colUpper = rv [1.0, 1.0]
      }
      val c4 = expectCond ("opt-qp-infeasible", #status solInfQp = OptLp.Infeasible)

      (* 7d. Infeasible & unbounded SOCP *)
      val socpOpts : OptSocp.options = {
        tolFeas = 1.0e~7,
        tolGap = 1.0e~7,
        tolInfeas = 1.0e~7,
        maxIter = 80,
        limits = OptLimits.strict
      }
      (* G x + s = h, s in Soc 2, with G = -I_2, h = [-1, 0] and x0 = 0 => s = [-1, 0] not in Soc 2 *)
      val gInfSocp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 1, entries = [(1, 0, 1.0)]
      }
      val solInfSocp = OptSocp.solve socpOpts {
        sense = OptLp.Minimize,
        c = rv [1.0],
        objOffset = 0.0,
        a = NONE,
        b = NONE,
        g = gInfSocp,
        h = rv [~1.0, 0.0],
        cones = [OptSocp.Soc 2]
      }
      val c5 = expectCond ("opt-socp-infeasible",
        #status solInfSocp = OptLp.Infeasible orelse #status solInfSocp = OptLp.InfeasibleOrUnbounded)

      val gUnbSocp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 2, entries = [(0, 0, ~1.0), (1, 1, ~1.0)]
      }
      val solUnbSocp = OptSocp.solve socpOpts {
        sense = OptLp.Minimize,
        c = rv [~1.0, 0.0],
        objOffset = 0.0,
        a = NONE,
        b = NONE,
        g = gUnbSocp,
        h = rv [0.0, 0.0],
        cones = [OptSocp.Soc 2]
      }
      val c6 = expectCond ("opt-socp-unbounded",
        #status solUnbSocp = OptLp.Unbounded orelse #status solUnbSocp = OptLp.InfeasibleOrUnbounded)

      (* 7e. Infeasible SDP: Tr(X) = -1, X >= 0 *)
      val sdpOpts : OptSdp.options = {
        direction = OptSdp.NesterovTodd,
        tolFeas = 1.0e~6,
        tolGap = 1.0e~6,
        maxIter = 50,
        initPenalty = 1.0,
        limits = OptLimits.strict
      }
      val eye2 = Tensor.eye TensorDtype.f64 {rows = 2, cols = 2, k = 0}
      val solInfSdp = OptSdp.solve sdpOpts {
        blockStruct = [OptSdp.PsdBlock 2],
        b = rv [~1.0],
        cBlocks = [eye2],
        aBlocks = [(0, 0, eye2)]
      }
      val c7 = expectCond ("opt-sdp-infeasible",
        #status solInfSdp <> OptLp.Optimal)

      (* 7f. Infeasible NLP: min x^2 s.t. x^2 <= -1 *)
      val nlpOpts : OptNlp.options = {
        method = OptNlp.Ipm,
        hessianMode = OptNlp.Lbfgs,
        tolFeas = 1.0e~6,
        tolOpt = 1.0e~6,
        tolComp = 1.0e~6,
        maxIter = 40,
        maxFuncEvals = 200,
        initMu = 0.1,
        initTrustRadius = 1.0,
        limits = OptLimits.strict
      }
      val solInfNlp = OptNlp.ipm nlpOpts {
        sense = OptLp.Minimize,
        n = 1,
        m = 1,
        x0 = rv [0.5],
        colLower = rv [~10.0],
        colUpper = rv [10.0],
        conLower = rv [negInfVal],
        conUpper = rv [~1.0],
        evalObj = fn x => let val v = RealVector.sub (x, 0) in v * v end,
        evalGrad = SOME (fn x => rv [2.0 * RealVector.sub (x, 0)]),
        evalCon = SOME (fn x => let val v = RealVector.sub (x, 0) in rv [v * v] end),
        evalJac = SOME (fn x => SparseMat.fromTriplets TensorDtype.f64 {
          rows = 1, cols = 1, entries = [(0, 0, 2.0 * RealVector.sub (x, 0))]
        }),
        evalHessLag = NONE,
        linA = NONE,
        linLower = NONE,
        linUpper = NONE
      }
      val c8 = expectCond ("opt-nlp-infeasible-bounded",
        #status solInfNlp <> OptLp.Optimal andalso #iterations solInfNlp <= 40)

      (* 7g. Exponential MILP branch-and-bound cleanly capped by maxBbNodes *)
      (* sum_{i=0}^{24} 2 * x_i = 25, x_i in {0, 1}: exponential B&B tree without cuts *)
      val nMilp = 25
      val aMilp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 1, cols = nMilp,
        entries = List.tabulate (nMilp, fn j => (0, j, 2.0))
      }
      val tightBbLim : OptLimits.t = {
        maxVars = #maxVars OptLimits.strict,
        maxCons = #maxCons OptLimits.strict,
        maxNnz = #maxNnz OptLimits.strict,
        maxSdpDim = #maxSdpDim OptLimits.strict,
        maxIter = #maxIter OptLimits.strict,
        maxFuncEvals = #maxFuncEvals OptLimits.strict,
        maxBbNodes = 30,
        maxBytes = #maxBytes OptLimits.strict
      }
      val solMilpCap = OptMilp.solve {
        branchRule = OptMilp.MostFractional,
        enableCuts = false,
        maxCutRounds = 0,
        enableHeuristics = false,
        tolInt = 1.0e~6,
        tolFeas = 1.0e~7,
        tolGap = 1.0e~6,
        tolAbsGap = 1.0e~7,
        maxNodes = 1000000,
        limits = tightBbLim
      } {
        sense = OptLp.Minimize,
        c = RealVector.tabulate (nMilp, fn _ => 1.0),
        objOffset = 0.0,
        a = aMilp,
        rowLower = rv [25.0],
        rowUpper = rv [25.0],
        colLower = RealVector.tabulate (nMilp, fn _ => 0.0),
        colUpper = RealVector.tabulate (nMilp, fn _ => 1.0),
        varKinds = Vector.tabulate (nMilp, fn _ => OptMilp.Binary)
      }
      val c9 = expectCond ("opt-milp-maxBbNodes-cap",
        (#status solMilpCap = OptLp.MaxNodes orelse #status solMilpCap = OptLp.Infeasible)
        andalso #nodesExplored solMilpCap <= 35)

      (* 7h. Oversized problem dimension cap under OptLimits.strict *)
      val hugeVars = 1200 (* > #maxVars OptLimits.strict = 1000 *)
      val c10 = expectOpt ("opt-lp-maxVars-cap", [OptError.LimitExceeded],
        fn () => OptLp.solve lpOpts {
          sense = OptLp.Minimize,
          c = RealVector.tabulate (hugeVars, fn _ => 1.0),
          objOffset = 0.0,
          a = SparseMat.fromTriplets TensorDtype.f64 {rows = 1, cols = hugeVars, entries = [(0, 0, 1.0)]},
          rowLower = rv [0.0],
          rowUpper = rv [1.0],
          colLower = RealVector.tabulate (hugeVars, fn _ => 0.0),
          colUpper = RealVector.tabulate (hugeVars, fn _ => 1.0)
        })
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9 andalso c10
    end

  (* ---- Bomb 8: lib/math/opt/io & OptCodec ---- *)

  fun testBomb8OptIoAndCodec () : bool =
    let
      val tinyBytesLim : OptLimits.t = {
        maxVars = #maxVars OptLimits.strict,
        maxCons = #maxCons OptLimits.strict,
        maxNnz = #maxNnz OptLimits.strict,
        maxSdpDim = #maxSdpDim OptLimits.strict,
        maxIter = #maxIter OptLimits.strict,
        maxFuncEvals = #maxFuncEvals OptLimits.strict,
        maxBbNodes = #maxBbNodes OptLimits.strict,
        maxBytes = IntInf.fromInt 256
      }

      (* 8a. Oversized MPS / QPS / SDPA byte cap via BombHarness.repeatStr *)
      val padLine = "    X0001    R0001    1.0\n"
      val bigMps = "NAME BOMB\nROWS\n N OBJ\n L R0001\nCOLUMNS\n" ^ BombHarness.repeatStr (padLine, 20) ^ "ENDATA\n"
      val c1 = expectOpt ("optcodec-mps-maxBytes", [OptError.LimitExceeded],
        fn () => OptCodec.parseMps tinyBytesLim bigMps)
      val c2 = expectOpt ("optcodec-qps-maxBytes", [OptError.LimitExceeded],
        fn () => OptCodec.parseQps tinyBytesLim bigMps)

      val bigSdpa = "\"comment\"\n1\n1\n2\n1.0\n" ^ BombHarness.repeatStr ("0 1 1 1 1.0\n", 40)
      val c3 = expectOpt ("optcodec-sdpa-maxBytes", [OptError.LimitExceeded],
        fn () => OptCodec.parseSdpa tinyBytesLim bigSdpa)

      (* 8b. SDPA huge claimed PSD block dimension (100000 > maxSdpDim = 32) rejected pre-alloc *)
      val hugeSdpBlock = "1\n1\n100000\n1.0\n0 1 1 1 1.0\n"
      val c4 = expectOpt ("optcodec-sdpa-maxSdpDim", [OptError.LimitExceeded],
        fn () => OptCodec.parseSdpa OptLimits.strict hugeSdpBlock)

      (* 8c. Malformed / truncated MPS & binary snapshot bomb *)
      val badMps = "NAME TRUNC\nROWS\n N OBJ\n L R1\nCOLUMNS\n    X1 R1 not_a_number\n"
      val c5 = expectOpt ("optcodec-mps-malformed", [OptError.CodecError, OptError.NonFiniteInput],
        fn () => OptCodec.parseMps OptLimits.strict badMps)

      val badBin = Word8Vector.fromList [0wx52, 0wx4F, 0wx50, 0wx54, 0wx00, 0wxFF, 0wxFF]
      val c6 = expectOpt ("optcodec-binary-malformed", [OptError.CodecError, OptError.LimitExceeded],
        fn () => OptCodec.decodeBinary OptLimits.strict badBin)

      val emptyBin = Word8Vector.fromList []
      val c7 = expectOpt ("optcodec-binary-empty", [OptError.CodecError],
        fn () => OptCodec.decodeBinary OptLimits.strict emptyBin)

      (* 8d. OptIo bounded file reader cap with guaranteed temp-file cleanup *)
      val c8 =
        let
          val tmpRoot =
            case OS.Process.getEnv "TMPDIR" of
              SOME s => if String.size s > 0 then s else "/tmp"
            | NONE => "/tmp"
          val path = tmpRoot ^ "/rune_nag_bomb_optio_"
                     ^ LargeInt.toString (Time.toMilliseconds (Time.now ())) ^ ".mps"
          fun rmSafe () = (OS.FileSys.remove path) handle _ => ()
          val os = TextIO.openOut path
          val () = (TextIO.output (os, bigMps); TextIO.closeOut os)
                   handle ex => ((TextIO.closeOut os handle _ => ()); rmSafe (); raise ex)
          val ok =
            (expectOpt ("optio-readMps-maxBytes", [OptError.LimitExceeded],
               fn () => OptIo.readMps tinyBytesLim path)
             andalso expectOpt ("optio-readAuto-maxBytes", [OptError.LimitExceeded],
               fn () => OptIo.readAuto tinyBytesLim path))
            handle ex => (rmSafe (); raise ex)
          val () = rmSafe ()
        in
          ok
        end
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6 andalso c7 andalso c8
    end

  (* ---- Bomb 9: lib/stats/core, lib/stats/multivar, lib/stats ---- *)

  fun testBomb9Stats () : bool =
    let
      val g0 = Random.fromSeed 0w99

      (* 9a. High-dim / oversized draw MV Normal CDF cap & non-SPD covariance *)
      val lo3 = rv [~1.0, ~1.0, ~1.0]
      val hi3 = rv [1.0, 1.0, 1.0]
      val mu3 = rv [0.0, 0.0, 0.0]
      val eye3 = Tensor.eye TensorDtype.f64 {rows = 3, cols = 3, k = 0}
      val c1 = expectStats ("stats-mvnormal-maxDraws-cap", [StatsError.LimitExceeded],
        fn () => StatsMvProb.mvNormalCdf {
          limits = StatsLimits.strict,
          lower = lo3, upper = hi3, mean = mu3, cov = eye3,
          nSamples = 200000, nShifts = 4, rng = g0
        })

      val badCov3 = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 2.0, 0.0,
        2.0, 1.0, 0.0,
        0.0, 0.0, 1.0
      ])
      val c2 = expectStats ("stats-mvnormal-nonspd",
        [StatsError.SingularMatrix, StatsError.InvalidDistribution, StatsError.InvalidInput],
        fn () => StatsMvProb.mvNormalCdf {
          limits = StatsLimits.strict,
          lower = lo3, upper = hi3, mean = mu3, cov = badCov3,
          nSamples = 64, nShifts = 2, rng = g0
        })

      (* 9b. Excessive VARMA lag order & singular covariance in StatsMultivar *)
      val tsMat = Tensor.fromList TensorDtype.f64 ([30, 2],
        List.tabulate (60, fn i => Math.sin (Real.fromInt i * 0.3)))
      val c3 = expectStats ("stats-varma-excessive-lag",
        [StatsError.LimitExceeded, StatsError.InvalidConfig, StatsError.InsufficientData],
        fn () => TimeSeries.fitVarma {
          limits = StatsLimits.strict,
          p = 100, q = 0, maxIter = 10
        } tsMat)

      val singData = Tensor.fromList TensorDtype.f64 ([10, 3],
        List.concat (List.tabulate (10, fn i =>
          let val v = Real.fromInt i
          in [v, 2.0 * v, 3.0 * v] end)))
      val c4 = expectStats ("stats-multivar-singular-partialcorr",
        [StatsError.SingularMatrix, StatsError.RankDeficient],
        fn () => StatsMultivar.partialCorrelation {limits = StatsLimits.strict, data = singData})

      (* 9c. Huge formula interaction explosion & nesting depth bomb (StatsFormula) *)
      val c5 = expectStats ("stats-formula-interaction-explosion", [StatsError.LimitExceeded],
        fn () => StatsFormula.parseWithLimits StatsLimits.strict
          "y ~ (a + b + c + d + e + f + g + h + i + j)^5")

      val deepFormula = "y ~ " ^ BombHarness.repeatStr ("(", 24) ^ "x" ^ BombHarness.repeatStr (")", 24)
      val c6 = expectStats ("stats-formula-nesting-depth", [StatsError.LimitExceeded, StatsError.InvalidFormula],
        fn () => StatsFormula.parseWithLimits StatsLimits.strict deepFormula)

      (* 9d. Huge Changepoint optimalPartitioning, PELT sample cap, invalid penalty *)
      val series500 = RealVector.tabulate (500, fn i => Math.sin (Real.fromInt i * 0.1))
      val c7 = expectStats ("stats-changepoint-optpart-maxExactStates", [StatsError.LimitExceeded],
        fn () => Changepoint.optimalPartitioning {
          limits = StatsLimits.strict,
          cost = Changepoint.NormalMean NONE,
          penalty = Changepoint.Bic,
          minSegLen = 2
        } series500)

      val tightSampleLim : StatsLimits.t = {
        maxSamples = 100,
        maxFeatures = #maxFeatures StatsLimits.strict,
        maxGroups = #maxGroups StatsLimits.strict,
        maxChains = #maxChains StatsLimits.strict,
        maxDraws = #maxDraws StatsLimits.strict,
        maxTreeDepth = #maxTreeDepth StatsLimits.strict,
        maxFormulaDepth = #maxFormulaDepth StatsLimits.strict,
        maxFormulaTerms = #maxFormulaTerms StatsLimits.strict,
        maxLag = #maxLag StatsLimits.strict,
        maxOrder = #maxOrder StatsLimits.strict,
        maxIter = #maxIter StatsLimits.strict,
        maxExactStates = #maxExactStates StatsLimits.strict,
        maxBytes = #maxBytes StatsLimits.strict,
        maxJsonDepth = #maxJsonDepth StatsLimits.strict
      }
      val c8 = expectStats ("stats-changepoint-pelt-maxSamples", [StatsError.LimitExceeded],
        fn () => Changepoint.pelt {
          limits = tightSampleLim,
          cost = Changepoint.NormalMean NONE,
          penalty = Changepoint.Bic,
          minSegLen = 2
        } series500)

      val c9 = expectStats ("stats-changepoint-negative-penalty",
        [StatsError.InvalidConfig, StatsError.InvalidInput],
        fn () => Changepoint.pelt {
          limits = StatsLimits.strict,
          cost = Changepoint.NormalMean NONE,
          penalty = Changepoint.CustomPenalty ~5.0,
          minSegLen = 2
        } (rv [1.0, 2.0, 1.5, 5.0, 6.0, 5.5]))
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9
    end

  (* ---- Bomb 10: lib/finance (OptionPricing S30) ---- *)

  fun testBomb10Finance () : bool =
    let
      (* 10a. Arbitrage-violating Black & Bachelier implied vol prices *)
      val c1 = expectFinance ("finance-iv-black-below-intrinsic",
        [FinanceError.InvalidContract, FinanceError.InvalidAmount, FinanceError.InvalidSurface, FinanceError.ConvergenceFailure],
        fn () => OptionPricing.impliedVolBlack {
          kind = Instrument.Call,
          forward = 120.0,
          strike = 100.0,
          discountFactor = 1.0,
          expiry = 1.0,
          targetPrice = 5.0
        })
      val c2 = expectFinance ("finance-iv-black-above-upper-bound",
        [FinanceError.InvalidContract, FinanceError.InvalidAmount, FinanceError.InvalidSurface, FinanceError.ConvergenceFailure],
        fn () => OptionPricing.impliedVolBlack {
          kind = Instrument.Call,
          forward = 100.0,
          strike = 100.0,
          discountFactor = 1.0,
          expiry = 1.0,
          targetPrice = 105.0
        })
      val c3 = expectFinance ("finance-iv-normal-below-intrinsic",
        [FinanceError.InvalidContract, FinanceError.InvalidAmount, FinanceError.InvalidSurface, FinanceError.ConvergenceFailure],
        fn () => OptionPricing.impliedVolNormal {
          kind = Instrument.Call,
          forward = 110.0,
          strike = 100.0,
          discountFactor = 1.0,
          expiry = 1.0,
          targetPrice = 2.0
        })

      (* 10b. Oversized option grid rejected pre-allocation by FinanceLimits.strict *)
      val strikes2000 = Tensor.fromRealVector ([2000],
        RealVector.tabulate (2000, fn i => 50.0 + Real.fromInt i * 0.05))
      val expiries2000 = Tensor.fromRealVector ([2000],
        RealVector.tabulate (2000, fn i => 0.05 + Real.fromInt i * 0.01))
      val c4 = expectFinance ("finance-bs-grid-4M-limit", [FinanceError.LimitExceeded],
        fn () => OptionPricing.blackScholesGrid {
          limits = FinanceLimits.strict,
          kind = Instrument.Call,
          spot = 100.0,
          strikes = strikes2000,
          expiries = expiries2000,
          rate = 0.03,
          divYield = 0.01,
          vol = 0.2
        })
      val c5 = expectFinance ("finance-heston-grid-4M-limit", [FinanceError.LimitExceeded],
        fn () => OptionPricing.hestonGrid {
          limits = FinanceLimits.strict,
          kind = Instrument.Call,
          spot = 100.0,
          strikes = strikes2000,
          expiries = expiries2000,
          rate = 0.03,
          divYield = 0.01,
          params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.3, rho = ~0.6}
        })

      (* 10c. Negative maturity, NaN spot, negative vol, extreme tree steps, inverted barriers *)
      val c6 = expectFinance ("finance-bs-neg-maturity",
        [FinanceError.InvalidContract, FinanceError.InvalidDate, FinanceError.InvalidAmount],
        fn () => OptionPricing.blackScholes {
          kind = Instrument.Call,
          spot = 100.0, strike = 100.0, rate = 0.02, divYield = 0.0, vol = 0.2, expiry = ~0.5
        })
      val c7 = expectFinance ("finance-bs-nan-spot",
        [FinanceError.InvalidContract, FinanceError.InvalidAmount],
        fn () => OptionPricing.blackScholes {
          kind = Instrument.Call,
          spot = nanVal, strike = 100.0, rate = 0.02, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
      val c8 = expectFinance ("finance-bs-neg-vol",
        [FinanceError.InvalidContract, FinanceError.InvalidAmount, FinanceError.InvalidSurface],
        fn () => OptionPricing.blackScholes {
          kind = Instrument.Put,
          spot = 100.0, strike = 100.0, rate = 0.02, divYield = 0.0, vol = ~0.2, expiry = 1.0
        })
      val c9 = expectFinance ("finance-tree-100k-steps", [FinanceError.LimitExceeded, FinanceError.InvalidAmount, FinanceError.InvalidContract],
        fn () => OptionPricing.americanTree {
          kind = Instrument.Put,
          method = OptionPricing.CoxRossRubinstein,
          steps = 100000,
          richardson = false,
          spot = 100.0, strike = 100.0, rate = 0.03, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
      val c10 = expectFinance ("finance-double-barrier-inverted", [FinanceError.InvalidContract, FinanceError.InvalidAmount],
        fn () => OptionPricing.doubleBarrier {
          kind = Instrument.Call,
          doubleBarrierKind = OptionPricing.DoubleKnockOut,
          spot = 100.0, strike = 100.0, lowerBarrier = 120.0, upperBarrier = 80.0,
          rebate = 0.0, monitoringSteps = NONE, rate = 0.03, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9 andalso c10
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "nag-bomb-bound",
      checks = [
        ("1-math-float", testBomb1MathFloat),
        ("2-tensor-lapack-randlinalg", testBomb2Tensor),
        ("3-sparse-feast-fft-wavelet-fgt", testBomb3SparseAndFft),
        ("4-math-interp-scattered-bspline-remez-pade", testBomb4MathInterp),
        ("5-math-diffeq-blowup-dae-bvp-limits", testBomb5MathDiffEq),
        ("6-geom2d-mesh-pde-cdt-elliptic-cfl", testBomb6GeomMeshPde),
        ("7-math-opt-lp-qp-socp-sdp-nlp-milp-bbcap", testBomb7MathOpt),
        ("8-math-opt-io-codec-mps-sdpa-binary", testBomb8OptIoAndCodec),
        ("9-stats-mvprob-varma-formula-pelt", testBomb9Stats),
        ("10-finance-iv-grid-domain", testBomb10Finance)
      ]
    }
end

val () = NagBombBound.main ()
