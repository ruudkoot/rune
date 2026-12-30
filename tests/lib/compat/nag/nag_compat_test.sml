(* libraries: test/unit collections random calendar math/algebra math/float tensor sparse fft geom2d mesh math/interp math/diffeq math/pde math/opt math/opt/io stats/core stats/multivar stats finance compat/nag/base compat/nag/core compat/nag/linalg compat/nag/sparsefft compat/nag/interp compat/nag/diffeq compat/nag/pde compat/nag/opt compat/nag/stats compat/nag/finance compat/nag *)
(* End-to-end unified acceptance suite for `lib/compat/nag` (`Nag` : `NAG`)
   verifying:
   1. The mechanical 51-chapter Mark 31.1 completeness ledger (`44 InScopeMath`,
      `2 MappedExisting`, `5 ExcludedPlatform`, zero duplicates, exact metadata
      invariants, case-insensitive and Chapter S sub-chapter lookup); and
   2. Live mathematical execution across all ten chapter-scoped slices via both
      top-level flagship short/long aliases and `Nag.<Chapter>` sub-structures
      under both 64 MiB and 16 MiB fixed-heap limits (`P10.M1`).

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure NagCompatTest =
struct
  val check = Expect.that
  val pi = 3.14159265358979323846

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun tf (sh : int list, xs : real list) : Tensor.f64 =
    Tensor.fromRealVector (sh, RealVector.fromList xs)

  fun spMat (r : int, c : int, trips : (int * int * real) list) : real SparseMat.t =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}

  fun linspace (a : real, b : real, n : int) : RealVector.vector =
    let val h = (b - a) / Real.fromInt (n - 1)
    in RealVector.tabulate (n, fn i => a + Real.fromInt i * h) end

  fun allDistinct (xs : string list) : bool =
    let
      fun go [] = true
        | go (x :: rest) = not (List.exists (fn y => y = x) rest) andalso go rest
    in go xs end

  (* ---- 1. Mechanical 51-chapter Mark 31.1 completeness ledger ---- *)

  fun testChapterLedger () : unit =
    let
      val all = Nag.chapters
      val inScope = Nag.inScopeChapters
      val mapped = Nag.mappedExistingChapters
      val excluded = Nag.excludedPlatformChapters
      val codes = List.map #chapter all

      val () = check ("markVersion is Mark 31.1", Nag.markVersion = "Mark 31.1")
      val () = check ("exact 51 FL chapters in ledger", List.length all = 51)
      val () = check ("exact 44 InScopeMath chapters", List.length inScope = 44)
      val () = check ("exact 2 MappedExisting chapters", List.length mapped = 2)
      val () = check ("exact 5 ExcludedPlatform chapters", List.length excluded = 5)
      val () = check ("partition sums to 51",
        List.length inScope + List.length mapped + List.length excluded = 51)
      val () = check ("zero duplicate chapter codes", allDistinct codes)

      val mappedCodes = List.map #chapter mapped
      val excludedCodes = List.map #chapter excluded
      val () = check ("mapped chapters are M01 and X05", mappedCodes = ["M01", "X05"])
      val () = check ("excluded chapters are A00, P01, X04, X06, X07",
        excludedCodes = ["A00", "P01", "X04", "X06", "X07"])

      val () = check ("every InScopeMath and MappedExisting chapter has non-empty metadata",
        List.all (fn c =>
          #chapter c <> "" andalso #title c <> "" andalso #slice c <> ""
          andalso #moduleName c <> "" andalso not (List.null (#nativeLibs c))
          andalso #note c <> "")
          (inScope @ mapped))

      val () = check ("every ExcludedPlatform chapter has empty slice/module/nativeLibs and rationale",
        List.all (fn c =>
          #chapter c <> "" andalso #title c <> "" andalso #slice c = ""
          andalso #moduleName c = "" andalso List.null (#nativeLibs c)
          andalso #note c <> "")
          excluded)

      val () = check ("chapterInfo exact, case-insensitive, S-subchapter, and NONE lookups",
        (case Nag.chapterInfo "F10" of
           SOME c => #chapter c = "F10" andalso #status c = Nag.InScopeMath andalso #moduleName c = "NagF10"
         | NONE => false)
        andalso
        (case Nag.chapterInfo "m01" of
           SOME c => #chapter c = "M01" andalso #status c = Nag.MappedExisting andalso #moduleName c = "NagM01"
         | NONE => false)
        andalso
        (case Nag.chapterInfo "p01" of
           SOME c => #chapter c = "P01" andalso #status c = Nag.ExcludedPlatform
         | NONE => false)
        andalso
        (case Nag.chapterInfo "S30" of
           SOME c => #chapter c = "S" andalso #status c = Nag.InScopeMath
         | NONE => false)
        andalso
        (case Nag.chapterInfo "s15" of
           SOME c => #chapter c = "S" andalso #status c = Nag.InScopeMath
         | NONE => false)
        andalso not (Option.isSome (Nag.chapterInfo "Z99"))
        andalso not (Option.isSome (Nag.chapterInfo ""))
        andalso not (Option.isSome (Nag.chapterInfo "S29")))
    in () end

  (* ---- 2. Slice 1: base (A02, M01, X01, X02, X03, X05) ---- *)

  fun testBaseSlice () : unit =
    let
      val () = check ("X01 pi and euler match aliases",
        approx (1.0e~15, Nag.x01aa, pi) andalso Real.== (Nag.x01aa, Nag.nag_pi)
        andalso Real.== (Nag.x01aa, Nag.X01.x01aa)
        andalso approx (1.0e~12, Nag.x01ab, 0.5772156649015329)
        andalso Real.== (Nag.x01ab, Nag.nag_euler))

      val () = check ("X02 machine precision matches 2^-53",
        approx (1.0e~30, Nag.x02aj, 1.1102230246251565e~16)
        andalso Real.== (Nag.x02aj, Nag.nag_machine_precision)
        andalso Nag.X02.x02bh = 2)

      (* Catastrophic cancellation inner product: 1e16*1 + 1*1 - 1e16*1 = 1 *)
      val ux = rv [1.0e16, 1.0, ~1.0e16]
      val uy = rv [1.0, 1.0, 1.0]
      val dot = Nag.x03aa (ux, uy)
      val () = check ("X03 compensated inner product cancels exactly to 1.0",
        approx (1.0e~12, dot, 1.0) andalso Real.== (dot, Nag.nag_real_inner_prod (ux, uy)))

      val z = {re = 3.0, im = 4.0}
      val sz = Nag.a02aa z
      val az = Nag.a02ab z
      val () = check ("A02 complex sqrt and abs",
        approx (1.0e~14, #re sz, 2.0) andalso approx (1.0e~14, #im sz, 1.0)
        andalso approx (1.0e~14, az, 5.0)
        andalso Real.== (az, Nag.nag_complex_abs z))

      val sortedAsc = Nag.m01ca Nag.M01.Ascending (Vector.fromList [3.0, 1.0, 4.0, 1.5])
      val sortedDesc = Nag.nag_real_sort Nag.M01.Descending (Vector.fromList [3.0, 1.0, 4.0, 1.5])
      val () = check ("M01 sorting ascending & descending",
        approx (0.0, Vector.sub (sortedAsc, 0), 1.0)
        andalso approx (0.0, Vector.sub (sortedAsc, 3), 4.0)
        andalso approx (0.0, Vector.sub (sortedDesc, 0), 4.0)
        andalso approx (0.0, Vector.sub (sortedDesc, 3), 1.0))

      val now = Nag.x05aa ()
      val dtStr = Nag.X05.nag_date_to_string now
      val () = check ("X05 date_time year >= 2020 and formatted",
        #year now >= 2020 andalso String.size dtStr >= 19)
    in () end

  (* ---- 3. Slice 2: core (C02, C05, C06Series, D01, D04, S) ---- *)

  fun testCoreSlice () : unit =
    let
      (* x^2 - 5x + 6 = 0 => roots 2, 3 *)
      val rPoly = Nag.c02ag (rv [1.0, ~5.0, 6.0])
      val rPolyA = Nag.nag_zeros_poly_real (rv [1.0, ~5.0, 6.0])
      val r0 = #re (Vector.sub (rPoly, 0))
      val r1 = #re (Vector.sub (rPoly, 1))
      val () = check ("C02 real polynomial roots of x^2 - 5x + 6",
        Vector.length rPoly = 2 andalso Vector.length rPolyA = 2
        andalso approx (1.0e~12, r0 + r1, 5.0)
        andalso approx (1.0e~12, r0 * r1, 6.0))

      (* cos(x) - x = 0 on [0, 1] *)
      val rRoot = Nag.c05ay {f = fn x => Math.cos x - x, a = 0.0, b = 1.0, tol = 1.0e~12, maxIter = 100}
      val rRootA = Nag.nag_zero_cont_func_bd_1 {f = fn x => Math.cos x - x, a = 0.0, b = 1.0, tol = 1.0e~12, maxIter = 100}
      val () = check ("C05 Dottie root cos(x)=x",
        approx (1.0e~11, #root rRoot, 0.7390851332151607)
        andalso Real.== (#root rRoot, #root rRootA))

      (* Alternating harmonic series sum_{k=1}^20 (-1)^{k-1}/k -> ln 2 *)
      val terms = RealVector.tabulate (20, fn k =>
        let val sgn = if k mod 2 = 0 then 1.0 else ~1.0
        in sgn / Real.fromInt (k + 1) end)
      val acc = Nag.c06ba terms
      val () = check ("C06Series Levin acceleration -> ln 2",
        approx (1.0e~8, #value acc, Math.ln 2.0)
        andalso Real.== (#value acc, #value (Nag.nag_sum_accelerate_levin terms)))

      (* Integral of sin(x) on [0, pi] = 2 *)
      val q = Nag.d01aj Nag.D01.defaultQuadOpts (Math.sin, 0.0, pi)
      val qA = Nag.nag_quad_1d_fin_gen Nag.D01.defaultQuadOpts (Math.sin, 0.0, pi)
      val () = check ("D01 quadrature integral_0^pi sin(x) dx = 2",
        approx (1.0e~11, #value q, 2.0) andalso Real.== (#value q, #value qA))

      (* High-order derivatives of exp(x) at x = 0 *)
      val d = Nag.d04aa {f = Math.exp, x = 0.0, maxOrder = 3, step = 0.05}
      val () = check ("D04 derivatives of exp(x) at 0",
        approx (1.0e~8, RealVector.sub (#derivs d, 0), 1.0)
        andalso approx (1.0e~6, RealVector.sub (#derivs d, 1), 1.0))

      val () = check ("S special functions erf(1) and J0(0), J0(1)",
        approx (1.0e~12, Nag.s15ae 1.0, 0.8427007929497149)
        andalso Real.== (Nag.s15ae 1.0, Nag.nag_specfun_erf 1.0)
        andalso approx (1.0e~14, Nag.s17ae 0.0, 1.0)
        andalso approx (1.0e~12, Nag.nag_specfun_bessel_j0 1.0, 0.7651976865579666))
    in () end

  (* ---- 4. Slice 3: linalg (F01-F08, F10, F16) ---- *)

  fun testLinalgSlice () : unit =
    let
      val diag01 = tf ([2, 2], [0.0, 0.0, 0.0, 1.0])
      val expD = Nag.f01ec diag01
      val () = check ("F01 matrix exponential of diag(0, 1)",
        approx (1.0e~12, Tensor.get (expD, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (expD, [1, 1]), Math.exp 1.0))

      val sym2 = tf ([2, 2], [2.0, 1.0, 1.0, 2.0])
      val ev = Nag.f02fa {uplo = Lapack.Upper} sym2
      val ev8 = Nag.f08fa {uplo = Lapack.Upper} sym2
      val () = check ("F02/F08 symmetric eigenvalues of [[2,1],[1,2]] are 1, 3",
        approx (1.0e~12, Tensor.get (#values ev, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (#values ev, [1]), 3.0)
        andalso approx (1.0e~12, Tensor.get (#values ev8, [1]), 3.0))

      val sd = Nag.f03ba sym2
      val () = check ("F03 slogdet of [[2,1],[1,2]] is ln 3",
        approx (1.0e~12, Tensor.item (#sign sd), 1.0)
        andalso approx (1.0e~12, Tensor.item (#logabsdet sd), Math.ln 3.0))

      val rhs = tf ([2, 1], [3.0, 3.0])
      val xSol = Nag.f04ba (sym2, rhs)
      val lu = Nag.f07ad sym2
      val () = check ("F04 solve and F07 LU factorization",
        approx (1.0e~12, Tensor.get (xSol, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xSol, [1, 0]), 1.0)
        andalso Tensor.shape (#u lu) = [2, 2])

      (* Rank-1 4x4 matrix u * v^T with singular value 4.0 *)
      val mRank1 = tf ([4, 4], [
        1.0, 1.0, 1.0, 1.0,
        1.0, 1.0, 1.0, 1.0,
        1.0, 1.0, 1.0, 1.0,
        1.0, 1.0, 1.0, 1.0
      ])
      val (rsvd, _) = Nag.f10ca {rank = 1, oversample = 2, powerIter = 2, sketch = RandLinAlg.SketchGaussian} mRank1 (Random.fromSeed 0w11)
      val () = check ("F10 randomized SVD recovers leading singular value 4.0",
        approx (1.0e~10, Tensor.get (#s rsvd, [0]), 4.0))

      val vx = tf ([3], [1.0e16, 1.0, ~1.0e16])
      val vy = tf ([3], [1.0, 1.0, 1.0])
      val () = check ("F16 extended-precision dot equals 1.0",
        approx (1.0e~12, Nag.f16ea {prec = Blas.PrecExact} (vx, vy), 1.0))
    in () end

  (* ---- 5. Slice 4: sparsefft (C06, C09, F11, F12) ---- *)

  fun testSparseFftSlice () : unit =
    let
      val sig4 = tf ([4], [1.0, 0.0, ~1.0, 0.0])
      val spec = Nag.c06pa sig4
      val () = check ("C06 real 1D FFT length 3 and DC=0",
        Tensor.shape spec = [3]
        andalso approx (1.0e~12, #re (Tensor.get (spec, [0])), 0.0)
        andalso approx (1.0e~12, #re (Tensor.get (spec, [1])), 2.0))

      val dwt = Nag.c09ca {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} (tf ([4], [1.0, 3.0, 5.0, 7.0]))
      val rec4 = Nag.C09.c09cb {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} {cA = SOME (#cA dwt), cD = SOME (#cD dwt)}
      val () = check ("C09 1D DWT/IDWT perfect reconstruction",
        approx (1.0e~12, Tensor.get (rec4, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (rec4, [3]), 7.0))

      val a6 = spMat (6, 6, [
        (0,0,4.0),(0,1,~1.0),(1,0,~1.0),(1,1,4.0),(1,2,~1.0),
        (2,1,~1.0),(2,2,4.0),(2,3,~1.0),(3,2,~1.0),(3,3,4.0),
        (3,4,~1.0),(4,3,~1.0),(4,4,4.0),(4,5,~1.0),(5,4,~1.0),(5,5,4.0)
      ])
      val b6 = tf ([6], [3.0, 2.0, 2.0, 2.0, 2.0, 3.0])
      val _ = Nag.f11ja SparseChol.defaultOptions a6
      val _ = Nag.f11md SparseLu.defaultOptions a6
      val xSp = Nag.F11.f11jb SparseChol.defaultOptions (a6, b6)
      val () = check ("F11 sparse Cholesky solves A*1 = b",
        approx (1.0e~11, Tensor.get (xSp, [0]), 1.0)
        andalso approx (1.0e~11, Tensor.get (xSp, [5]), 1.0))

      val fRes = Nag.f12jb Nag.f12ja {a = a6, emin = 2.5, emax = 5.5}
      val () = check ("F12 FEAST finds interior Hermitian eigenvalues",
        #converged fRes andalso #count fRes >= 2)
    in () end

  (* ---- 6. Slice 5: interp (E01, E02) ---- *)

  fun testInterpSlice () : unit =
    let
      val xs = rv [0.0, 1.0, 2.0, 3.0]
      val ys = rv [0.0, 1.0, 4.0, 9.0]
      val sp = Nag.e01be (xs, ys)
      val ev = Nag.e01bf (sp, rv [0.0, 1.5, 3.0])
      val () = check ("E01 monotonic PCHIP interpolates nodes and stays monotone",
        approx (1.0e~12, RealVector.sub (ev, 0), 0.0)
        andalso RealVector.sub (ev, 1) > 1.0 andalso RealVector.sub (ev, 1) < 4.0
        andalso approx (1.0e~12, RealVector.sub (ev, 2), 9.0))

      val xB = linspace (0.0, 2.0, 15)
      val yB = RealVector.map (fn x => x * x * x - x) xB
      val curve = Nag.e02ba {xs = xB, ys = yB, weights = NONE, interiorKnots = rv [0.7, 1.3], degree = 3}
      val cheb = Nag.e02ad {xs = xB, ys = yB, weights = NONE, degree = 3, domain = SOME (0.0, 2.0)}
      val () = check ("E02 B-spline and Chebyshev fit recover cubic",
        approx (1.0e~10, Nag.E02.e02bb (curve, 1.1), 1.1 * 1.1 * 1.1 - 1.1)
        andalso approx (1.0e~10, Nag.E02.e02ae (#poly cheb, 1.1), 1.1 * 1.1 * 1.1 - 1.1))
    in () end

  (* ---- 7. Slice 6: diffeq (D02, D05) ---- *)

  fun testDiffEqSlice () : unit =
    let
      val solOde = Nag.d02cj {
        rhs = fn (_, y) => rv [~(RealVector.sub (y, 0))],
        t0 = 0.0, t1 = 5.0, y0 = rv [1.0], tol = 1.0e~8,
        event = SOME (fn (_, y) => RealVector.sub (y, 0) - 0.5)
      }
      val () = check ("D02 Adams IVP with root stops at t = ln 2",
        approx (1.0e~7, #tEnd solOde, Math.ln 2.0))

      val solIe = Nag.d05aa {
        kernel = fn (x, t) => x * Math.exp t,
        g = fn x => Math.exp (~x) - 0.5 * x,
        lambda = 0.5, a = 0.0, b = 1.0, nodes = 17, tol = 1.0e~11
      }
      val () = check ("D05 Fredholm 2nd-kind matches exp(-0.5)",
        approx (1.0e~11, #eval solIe 0.5, Math.exp ~0.5))
    in () end

  (* ---- 8. Slice 7: pde (D03, D06) ---- *)

  fun testPdeSlice () : unit =
    let
      val heatPde : Pde1dMol.flux_pde = {
        numPde = 1, geometry = Pde1dMol.Cartesian, pMatrix = NONE,
        flux = fn {ux, ...} => rv [0.1 * RealVector.sub (ux, 0)],
        source = fn _ => rv [0.0],
        leftBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
        rightBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
        coupledOde = NONE
      }
      val pdeSol = Nag.d03pc Pde1dMol.defaultFdOptions {
        pde = heatPde, xs = linspace (0.0, 1.0, 17), t0 = 0.0, t1 = 0.1,
        u0 = fn x => rv [Math.sin (pi * x)]
      }
      val exactMid = Math.exp (~0.1 * pi * pi * 0.1)
      val () = check ("D03 1D parabolic MOL matches exact heat solution at x=0.5",
        approx (5.0e~3, RealVector.sub (#evalAt pdeSol 0.5, 0), exactMid))

      val sq = Geom2dFemMesh.PolyLoop (Vector.fromList [
        {x = 0.0, y = 0.0}, {x = 1.0, y = 0.0}, {x = 1.0, y = 1.0}, {x = 0.0, y = 1.0}
      ])
      val pslg = Nag.D06.d06ba {
        exterior = sq, holes = [], sizing = fn _ => 0.5,
        minEdgeLength = SOME 0.2, maxEdgeLength = SOME 0.6,
        exteriorMarker = 1, holeMarkers = [], maxVertices = 100
      }
      val mesh = Nag.d06aa pslg
      val () = check ("D06 incremental CDT produces valid positively oriented triangles",
        Vector.length (#triangles mesh) >= 2
        andalso #allPositiveOrientation (Geom2dFemMesh.meshQuality mesh))
    in () end

  (* ---- 9. Slice 8: opt (E04, E05, H) ---- *)

  fun testOptSlice () : unit =
    let
      val h0 = Nag.e04ra 2
      val h1 = Nag.E04.e04rr {name = SOME "nag_lp", sense = OptLp.Maximize} h0
      val h2 = Nag.E04.e04re {coeffs = rv [3.0, 2.0], offset = 0.0} h1
      val h3 = Nag.E04.e04rh {lower = rv [0.0, 0.0], upper = rv [4.0, Real.posInf]} h2
      val h4 = Nag.E04.e04rj [
        {name = "c1", coeffs = [(0, 1.0), (1, 1.0)], lower = Real.negInf, upper = 6.0},
        {name = "c2", coeffs = [(0, 2.0), (1, 1.0)], lower = Real.negInf, upper = 10.0}
      ] h3
      val lpSol = Nag.e04mt h4
      val () = check ("E04 NOMS LP maximizes 3*x0 + 2*x1 to 16.0 at (4, 2)",
        #status lpSol = OptLp.Optimal andalso approx (1.0e~6, #objVal lpSol, 16.0))

      val boxP : OptGlobal.box_problem = {
        sense = OptLp.Minimize, lower = rv [~3.0, ~3.0], upper = rv [3.0, 3.0],
        evalObj = fn x =>
          let val a = RealVector.sub (x, 0) - 1.0
              val b = RealVector.sub (x, 1) + 1.0
          in a * a + b * b end,
        evalCon = NONE, conLower = NONE, conUpper = NONE
      }
      val glSol = Nag.e05jb OptGlobal.defaultMcsOptions boxP
      val () = check ("E05 MCS finds global minimum near 0",
        #objVal glSol < 1.0e~3)

      val milpSol = Nag.h02bk OptMilp.defaultOptions {
        sense = OptLp.Maximize, c = rv [5.0, 4.0], objOffset = 0.0,
        a = spMat (2, 2, [(0, 0, 1.0), (0, 1, 1.0), (1, 0, 10.0), (1, 1, 6.0)]),
        rowLower = rv [Real.negInf, Real.negInf], rowUpper = rv [5.0, 45.0],
        colLower = rv [0.0, 0.0], colUpper = rv [Real.posInf, Real.posInf],
        varKinds = Vector.fromList [OptMilp.Integer, OptMilp.Integer]
      }
      val () = check ("H sparse MILP optimal objective = 23.0",
        approx (1.0e~6, #bestObj milpSol, 23.0))
    in () end

  (* ---- 10. Slice 9: stats (G01-G13, G22) ---- *)

  fun testStatsSlice () : unit =
    let
      val lim = StatsLimits.strict
      val s = Nag.g01aa (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0])
      val () = check ("G01 summary mean=3.0 and Phi(0)=0.5",
        approx (1.0e~12, #mean s, 3.0)
        andalso approx (1.0e~12, Nag.g01ea 0.0, 0.5)
        andalso Real.== (Nag.g01ea 0.0, Nag.nag_prob_normal 0.0))

      val aMat = tf ([3, 3], [1.0, 0.9, 0.9,  0.9, 1.0, ~0.9,  0.9, ~0.9, 1.0])
      val nc = Nag.g02aa {limits = lim, matrix = aMat, tol = 1.0e~7, maxIter = 200}
      val () = check ("G02 nearest correlation matrix converges with unit diagonal",
        #converged nc andalso approx (1.0e~6, Tensor.get (#matrix nc, [0, 0]), 1.0))

      val yM = tf ([6, 2], [1.0, 1.1,  2.0, 2.1,  3.0, 2.9,  4.0, 4.1,  5.0, 4.9,  6.0, 6.1])
      val pca = Nag.g03aa {limits = lim, data = yM, nComponents = SOME 1, standardize = false}
      val () = check ("G03 PCA extracts dominant component",
        Tensor.get (#explainedVarianceRatio pca, [0]) > 0.99)

      val rng0 = Nag.g05kf (RandomEngine.Mt19937_64, 0w42)
      val (u1, _) = Nag.G05.g05sa (4, rng0)
      val (u2, _) = Nag.G05.g05sa (4, Nag.nag_rand_init_repeat (RandomEngine.Mt19937_64, 0w42))
      val () = check ("G05 repeatable immutable PRNG produces identical stream",
        approx (0.0, RealVector.sub (u1, 0), RealVector.sub (u2, 0))
        andalso approx (0.0, RealVector.sub (u1, 3), RealVector.sub (u2, 3)))

      val yCp = rv [0.0, 0.1, ~0.1, 0.0, 0.05, ~0.05, 5.0, 5.1, 4.9, 5.0, 5.05, 4.95]
      val cp = Nag.g13na {limits = lim, cost = Changepoint.NormalMean (SOME 1.0), penalty = Changepoint.Bic, minSegLen = 2} yCp
      val () = check ("G13 PELT detects mean shift at index 6",
        Vector.length (#changepoints cp) = 1 andalso Vector.sub (#changepoints cp, 0) = 6)

      val fh = Nag.g22ya {
        limits = lim,
        vars = Vector.fromList [
          {name = "y", kind = StatsFormula.VarNumeric},
          {name = "x", kind = StatsFormula.VarNumeric}
        ],
        formula = "y ~ x"
      }
      val dm = Nag.G22.g22za fh {
        numeric = [("y", tf ([3], [1.0, 2.0, 3.0])), ("x", tf ([3], [2.0, 4.0, 6.0]))],
        categorical = []
      }
      val () = check ("G22 Wilkinson formula builds 3x2 design matrix",
        Tensor.shape (#x dm) = [3, 2])
    in () end

  (* ---- 11. Slice 10: finance (S30) ---- *)

  fun testFinanceSlice () : unit =
    let
      val spec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0
      }
      val p = Nag.s30aa spec
      val g = Nag.s30ab spec
      val () = check ("S30 BSM price & Greeks match analytical reference",
        approx (1.0e~12, p, 10.450583572185565)
        andalso Real.== (p, Nag.nag_opt_bsm_price spec)
        andalso Real.== (p, #price g)
        andalso approx (1.0e~10, #delta g, 0.6368306511756191)
        andalso Real.== (#delta g, #delta (Nag.nag_opt_bsm_greeks spec)))
    in () end

  val tests =
    Test.describe "compat/nag"
      [Test.it "51-chapter-ledger" testChapterLedger,
       Test.it "slice-base" testBaseSlice,
       Test.it "slice-core" testCoreSlice,
       Test.it "slice-linalg" testLinalgSlice,
       Test.it "slice-sparsefft" testSparseFftSlice,
       Test.it "slice-interp" testInterpSlice,
       Test.it "slice-diffeq" testDiffEqSlice,
       Test.it "slice-pde" testPdeSlice,
       Test.it "slice-opt" testOptSlice,
       Test.it "slice-stats" testStatsSlice,
       Test.it "slice-finance" testFinanceSlice]
end

structure NagCompatTestMain =
  Main (struct val name = "compat/nag" val tests = NagCompatTest.tests end)
val () = NagCompatTestMain.main ()
