(* libraries: test/unit collections random math/algebra math/float tensor sparse fft math/interp math/diffeq geom2d math/pde math/opt stats/core stats/multivar stats finance *)
(* Pillar 10 Milestone P10.M3 deterministic -O2 --count benchmark suite across
 * all 10 NAG Mark 31.1 numerical pillars (docs/plans/math/nag/compat-oracle.md).
 *
 * Runs representative, self-verifying computational workloads across Pillars
 * P0-P9 inside a 16 MiB fixed heap (--heap-size 16777216 --heap-limit 16777216),
 * prints a clean deterministic Markdown table of workloads and verified
 * invariants, and asserts every mathematical invariant via `test/unit`.
 *)
structure NagBench =
struct
  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun fmtSci (x : real) : string = Real.fmt (StringCvt.SCI (SOME 2)) x
  fun fmtFix (x : real) : string = Real.fmt (StringCvt.FIX (SOME 4)) x

  fun printRow (pillar : string, workload : string, invariant : string) : unit =
    print ("| " ^ padR (12, pillar) ^ " | " ^ padR (44, workload) ^ " | " ^ invariant ^ " |\n")

  fun matFrobErr2d (a : Tensor.f64, b : Tensor.f64) : real =
    case (Tensor.shape a, Tensor.shape b) of
      ([m, n], [m2, n2]) =>
        if m <> m2 orelse n <> n2 then Real.posInf
        else
          let
            fun loop (i, j, acc) =
              if i >= m then Math.sqrt acc
              else if j >= n then loop (i + 1, 0, acc)
              else
                let val d = Tensor.get (a, [i, j]) - Tensor.get (b, [i, j])
                in loop (i, j + 1, acc + d * d) end
          in
            loop (0, 0, 0.0)
          end
    | _ => Real.posInf

  fun cmatFrobErr2d (a : Tensor.c128, b : Tensor.f64) : real =
    case (Tensor.shape a, Tensor.shape b) of
      ([m, n], [m2, n2]) =>
        if m <> m2 orelse n <> n2 then Real.posInf
        else
          let
            fun loop (i, j, acc) =
              if i >= m then Math.sqrt acc
              else if j >= n then loop (i + 1, 0, acc)
              else
                let
                  val {re, im} = Tensor.get (a, [i, j])
                  val dr = re - Tensor.get (b, [i, j])
                in
                  loop (i, j + 1, acc + dr * dr + im * im)
                end
          in
            loop (0, 0, 0.0)
          end
    | _ => Real.posInf

  (* ---- P0: FloatConst / DotAcc exact cancellation + Rank + 20D Joe-Kuo Sobol QMC ---- *)

  fun benchP0Foundations () : unit =
    let
      (* Catastrophic cancellation: naive sum yields 0.0, DotAcc.sumExact & dotExact recover exact 1.0 *)
      val cancelXs = rv [1.0e16, 1.0, ~1.0e16, 1.0e15, ~1.0e15, 0.25, ~0.25]
      val exactSum = DotAcc.sumExact cancelXs
      val dotA = rv [1.0e8, 1.0, ~1.0e8, 3.0, ~3.0]
      val dotB = rv [1.0e8, 2.5, 1.0e8, 1.0e7, 1.0e7]
      val exactDot = DotAcc.dotExact (dotA, dotB)

      (* Rank & permutation roundtrip on 200 elements with ties *)
      val data200 = Vector.tabulate (200, fn i => Real.fromInt ((i * 37) mod 50))
      val ord = Rank.orderReal data200
      val invOrd = Rank.invertPerm ord
      val sorted = Rank.applyPerm (ord, data200)
      val restored = Rank.applyPerm (invOrd, sorted)
      val ranks = Rank.rankReal Rank.Average data200
      val sumRanks = Vector.foldl (op +) 0.0 ranks
      val expectedSumRanks = Real.fromInt (200 * 201) * 0.5
      val monoOk =
        let
          fun chk i =
            if i >= 199 then true
            else Vector.sub (sorted, i) <= Vector.sub (sorted, i + 1) andalso chk (i + 1)
        in chk 0 end
      val restoreOk =
        let
          fun chk i =
            if i >= 200 then true
            else Real.== (Vector.sub (restored, i), Vector.sub (data200, i)) andalso chk (i + 1)
        in chk 0 end

      (* 20D Joe-Kuo Sobol QMC sequence: 256 points *)
      val st0 = Qmc.init {sequence = Qmc.Sobol, dim = 20, scrambling = Qmc.Unscrambled, skip = 1}
      val (pts, _) = Qmc.take (256, st0)
      val maxMeanErr =
        let
          fun dimErr (d, best) =
            if d >= 20 then best
            else
              let
                fun sumD (i, acc) =
                  if i >= 256 then acc / 256.0
                  else sumD (i + 1, acc + RealVector.sub (Vector.sub (pts, i), d))
                val err = Real.abs (sumD (0, 0.0) - 0.5)
              in
                dimErr (d + 1, Real.max (best, err))
              end
        in
          dimErr (0, 0.0)
        end
    in
      Expect.that ("P0 FloatConst unitRoundoff = 0.5*eps",
        Real.== (FloatConst.unitRoundoff, 0.5 * FloatConst.machineEps));
      Expect.that ("P0 DotAcc.sumExact cancellation = 1.0", Real.abs (exactSum - 1.0) < 1.0e~15);
      Expect.that ("P0 DotAcc.dotExact cancellation = 2.5", Real.abs (exactDot - 2.5) < 1.0e~15);
      Expect.that ("P0 Rank valid perm + monotone + roundtrip",
        Rank.isValidPerm ord andalso monoOk andalso restoreOk);
      Expect.that ("P0 Rank average sum = n(n+1)/2", Real.abs (sumRanks - expectedSumRanks) < 1.0e~9);
      Expect.that ("P0 20D Sobol mean discrepancy < 0.02", maxMeanErr < 0.02);
      printRow ("P0 base", "DotAcc + Rank(200) + 20D Sobol QMC(256)",
        "sum=1.0, dot=2.5, sobolErr=" ^ fmtSci maxMeanErr)
    end

  (* ---- P1: Special Bessel/Airy/Hypergeometric burst + Integrate Genz-Malik 4D & Smolyak 6D ---- *)

  fun benchP1Core () : unit =
    let
      (* Airy Wronskian Ai(x)Bi'(x) - Ai'(x)Bi(x) = 1/pi across 25 points *)
      val airyMaxErr =
        let
          fun loop (i, best) =
            if i >= 25 then best
            else
              let
                val x = ~5.0 + 0.35 * Real.fromInt i
                val w = Special.airyAi x * Special.airyBiPrime x
                        - Special.airyAiPrime x * Special.airyBi x
                val err = Real.abs (w - FloatConst.invPi)
              in
                loop (i + 1, Real.max (best, err))
              end
        in
          loop (0, 0.0)
        end

      (* Bessel Wronskian J_nu(x)Y_{nu+1}(x) - J_{nu+1}(x)Y_nu(x) = -2/(pi*x) across 20 points *)
      val besselMaxErr =
        let
          fun loop (i, best) =
            if i >= 20 then best
            else
              let
                val x = 0.5 + 0.6 * Real.fromInt i
                val nu = 0.25 + 0.15 * Real.fromInt (i mod 5)
                val w = Special.besselJ (nu, x) * Special.besselY (nu + 1.0, x)
                        - Special.besselJ (nu + 1.0, x) * Special.besselY (nu, x)
                val exact = ~2.0 / (FloatConst.pi * x)
              in
                loop (i + 1, Real.max (best, Real.abs (w - exact)))
              end
        in
          loop (0, 0.0)
        end

      (* Hypergeometric identity 2F1(1, 1; 2; x) = -ln(1-x)/x and 1F1(1; 1; x) = exp(x) *)
      val hypMaxErr =
        let
          fun loop (i, best) =
            if i >= 15 then best
            else
              let
                val x = 0.05 * Real.fromInt (i + 1)
                val e2 = Real.abs (Special.hyp2f1 (1.0, 1.0, 2.0, x) - (~(Math.ln (1.0 - x)) / x))
                val e1 = Real.abs (Special.hyp1f1 (1.0, 1.0, x) - Math.exp x)
              in
                loop (i + 1, Real.max (best, Real.max (e2, e1)))
              end
        in
          loop (0, 0.0)
        end

      (* Genz-Malik 4D cubature: int_{[0,1]^4} prod cos(x_i) = (sin 1)^4 *)
      val s1 = Math.sin 1.0
      val exact4d = s1 * s1 * s1 * s1
      val cub4 = Integrate.cubature {absTol = 1.0e~7, relTol = 1.0e~7, maxEval = 15000} {
        f = fn v =>
          Math.cos (RealVector.sub (v, 0)) * Math.cos (RealVector.sub (v, 1))
          * Math.cos (RealVector.sub (v, 2)) * Math.cos (RealVector.sub (v, 3)),
        lower = rv [0.0, 0.0, 0.0, 0.0],
        upper = rv [1.0, 1.0, 1.0, 1.0]
      }
      val cubErr = Real.abs (#value cub4 - exact4d)

      (* Smolyak 6D sparse-grid quadrature: int_{[0,1]^6} sum_i x_i^2 + prod(1 + 0.5*x_i) *)
      val exactSmolyak = 6.0 / 3.0 + Math.pow (1.25, 6.0)
      val sg6 = Integrate.sparseGrid {
        f = fn v =>
          let
            fun lp (i, s, p) =
              if i >= 6 then s + p
              else
                let val xi = RealVector.sub (v, i)
                in lp (i + 1, s + xi * xi, p * (1.0 + 0.5 * xi)) end
          in lp (0, 0.0, 1.0) end,
        lower = RealVector.tabulate (6, fn _ => 0.0),
        upper = RealVector.tabulate (6, fn _ => 1.0),
        level = 3,
        rule = Integrate.KronrodPatterson,
        maxEval = 10000
      }
      val sgErr = Real.abs (#value sg6 - exactSmolyak)
    in
      Expect.that ("P1 Airy Wronskian err < 1e-11", airyMaxErr < 1.0e~11);
      Expect.that ("P1 Bessel Wronskian err < 1e-11", besselMaxErr < 1.0e~11);
      Expect.that ("P1 Hypergeometric 1F1/2F1 err < 1e-12", hypMaxErr < 1.0e~12);
      Expect.that ("P1 Genz-Malik 4D cubature err < 1e-7", #converged cub4 andalso cubErr < 1.0e~7);
      Expect.that ("P1 Smolyak 6D sparseGrid err < 1e-11", #converged sg6 andalso sgErr < 1.0e~11);
      printRow ("P1 core", "Special(Airy/Bessel/Hyp) + GM4D + Smolyak6D",
        "Wronsk=" ^ fmtSci (Real.max (airyMaxErr, besselMaxErr)) ^ ", GM4=" ^ fmtSci cubErr)
    end

  (* ---- P2: Lapack ggsvd3, funm, care + RandLinAlg.rsvd ---- *)

  fun benchP2LinAlg () : unit =
    let
      (* ggsvd3 on (6x4, 5x4) pair *)
      val aG = Tensor.fromList TensorDtype.f64 ([6, 4], [
        1.0, 2.0, 0.5, ~1.0,
        0.5, 3.0, 1.0, 0.2,
        ~1.0, 0.4, 2.5, 1.1,
        2.0, ~0.5, 0.3, 1.7,
        0.8, 1.2, ~0.9, 0.4,
        ~0.3, 0.7, 1.4, ~1.5
      ])
      val bG = Tensor.fromList TensorDtype.f64 ([5, 4], [
        2.0, 0.1, ~0.4, 0.8,
        0.3, 1.5, 0.6, ~0.2,
        ~0.5, 0.2, 2.2, 0.5,
        0.7, ~0.6, 0.1, 1.8,
        0.4, 0.9, ~0.3, 0.6
      ])
      val gsvd = Lapack.ggsvd3 (aG, bG)
      val eye4 = Tensor.eye TensorDtype.f64 {rows = 4, cols = 4, k = 0}
      val qOrthErr = matFrobErr2d (Blas.matmul (Tensor.transpose2d (#q gsvd), #q gsvd), eye4)
      val csErr =
        let
          val m = #l gsvd
          fun lp (i, best) =
            if i >= m then best
            else
              let
                val ci = Tensor.get (#c gsvd, [i])
                val si = Tensor.get (#s gsvd, [i])
              in lp (i + 1, Real.max (best, Real.abs (ci * ci + si * si - 1.0))) end
        in lp (0, 0.0) end

      (* funmReal(exp) vs Lapack.expm on 5x5 matrix *)
      val m5 = Tensor.fromList TensorDtype.f64 ([5, 5], [
        ~0.4, 0.3, 0.1, 0.0, ~0.1,
        ~0.2, ~0.5, 0.4, 0.1, 0.0,
        0.1, ~0.3, ~0.6, 0.2, 0.1,
        0.0, 0.1, ~0.2, ~0.3, 0.3,
        0.1, 0.0, 0.1, ~0.1, ~0.7
      ])
      fun cExp ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
        let val er = Math.exp re
        in {re = er * Math.cos im, im = er * Math.sin im} end
      val fExp = Lapack.funmReal {f = cExp, deriv = SOME (fn (_, z) => cExp z)} m5
      val refExp = Lapack.expm m5
      val funmErr = cmatFrobErr2d (fExp, refExp)

      (* CARE 4x4 coupled double-integrator LQR *)
      val aCare = Tensor.fromList TensorDtype.f64 ([4, 4], [
        0.0, 1.0, 0.0, 0.0,
        ~1.0, ~0.2, 0.5, 0.0,
        0.0, 0.0, 0.0, 1.0,
        0.5, 0.0, ~1.0, ~0.2
      ])
      val bCare = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        1.0, 0.0,
        0.0, 0.0,
        0.0, 1.0
      ])
      val qCare = Tensor.eye TensorDtype.f64 {rows = 4, cols = 4, k = 0}
      val rCare = Tensor.eye TensorDtype.f64 {rows = 2, cols = 2, k = 0}
      val xCare = Lapack.care {a = aCare, b = bCare, q = qCare, r = rCare, s = NONE}
      (* Residual: A^T X + X A - X B B^T X + Q *)
      val atX = Blas.matmul (Tensor.transpose2d aCare, xCare)
      val xA = Blas.matmul (xCare, aCare)
      val xB = Blas.matmul (xCare, bCare)
      val quadTerm = Blas.matmul (xB, Tensor.transpose2d xB)
      val careResMat = Tensor.add (Tensor.sub (Tensor.add (atX, xA), quadTerm), qCare)
      val careRes = matFrobErr2d (careResMat, Tensor.zeros TensorDtype.f64 [4, 4])

      (* RandLinAlg.rsvd on exact rank-4 28x20 matrix *)
      val uRaw = Tensor.fromList TensorDtype.f64 ([28, 4],
        List.tabulate (28 * 4, fn idx =>
          let val r = idx div 4; val c = idx mod 4
          in Math.sin (Real.fromInt ((r + 1) * (c + 1)) * 0.27) end))
      val vRaw = Tensor.fromList TensorDtype.f64 ([4, 20],
        List.tabulate (4 * 20, fn idx =>
          let val r = idx div 20; val c = idx mod 20
          in Math.cos (Real.fromInt ((r + 2) * (c + 1)) * 0.31) end))
      val lowRank = Blas.matmul (uRaw, vRaw)
      val ({u, s, vt}, _) = RandLinAlg.rsvd {
        rank = 4, oversample = 4, powerIter = 2, sketch = RandLinAlg.SketchGaussian
      } lowRank (Random.fromSeed 0w2026)
      val sDiag = Tensor.fromList TensorDtype.f64 ([4, 4],
        List.tabulate (16, fn idx =>
          if idx div 4 = idx mod 4 then Tensor.get (s, [idx div 4]) else 0.0))
      val recon = Blas.matmul (Blas.matmul (u, sDiag), vt)
      val rsvdErr = matFrobErr2d (lowRank, recon)
    in
      Expect.that ("P2 ggsvd3 k+l=4 & Q orthogonal & c^2+s^2=1",
        #k gsvd + #l gsvd = 4 andalso qOrthErr < 1.0e~12 andalso csErr < 1.0e~12);
      Expect.that ("P2 funmReal(exp) matches expm < 1e-11", funmErr < 1.0e~11);
      Expect.that ("P2 CARE 4x4 Riccati residual < 1e-10", careRes < 1.0e~10);
      Expect.that ("P2 RandLinAlg.rsvd rank-4 err < 1e-10", rsvdErr < 1.0e~10);
      printRow ("P2 linalg", "ggsvd3 + funm(5x5) + CARE(4x4) + rSVD(28x20)",
        "funm=" ^ fmtSci funmErr ^ ", care=" ^ fmtSci careRes ^ ", rsvd=" ^ fmtSci rsvdErr)
    end

  (* ---- P3: SparseEigen.feastHermitian + Fgt + Wavelet 3D DWT ---- *)

  fun benchP3SparseFft () : unit =
    let
      (* 1D tridiagonal Laplacian n = 40; interior cluster [0.5, 1.5] has 8 exact eigenvalues *)
      val nLap = 40
      val lapEntries =
        List.concat (List.tabulate (nLap, fn i =>
          (i, i, 2.0)
          :: (if i > 0 then [(i, i - 1, ~1.0)] else [])
          @ (if i + 1 < nLap then [(i, i + 1, ~1.0)] else [])))
      val lapMat = SparseMat.fromTriplets TensorDtype.f64 {
        rows = nLap, cols = nLap, entries = lapEntries
      }
      val feastOpts : SparseEigen.feast_options = {
        m0 = 14,
        numNodes = 8,
        quadrature = SparseEigen.FeastGaussLegendre,
        linearSolver = SparseEigen.FeastDirectLu,
        tol = 1.0e~10,
        maxIter = 15,
        adaptive = true,
        seed = 0w42,
        limits = SparseLimits.strict
      }
      val feastRes = SparseEigen.feastHermitian feastOpts {a = lapMat, emin = 0.5, emax = 1.5}
      val maxFeastRes =
        let
          fun lp (i, best) =
            if i >= #count feastRes then best
            else lp (i + 1, Real.max (best, Tensor.get (#residuals feastRes, [i])))
        in lp (0, 0.0) end

      (* Fast Gauss Transform 2D: 64 sources -> 64 targets vs direct *)
      val nPts = 64
      val src2d = Tensor.fromList TensorDtype.f64 ([nPts, 2],
        List.concat (List.tabulate (nPts, fn i =>
          let val t = Real.fromInt i / Real.fromInt nPts
          in [t, Math.sin (t * 6.28318530718) * 0.4 + 0.5] end)))
      val tgt2d = Tensor.fromList TensorDtype.f64 ([nPts, 2],
        List.concat (List.tabulate (nPts, fn i =>
          let val t = (Real.fromInt i + 0.5) / Real.fromInt nPts
          in [t, Math.cos (t * 6.28318530718) * 0.4 + 0.5] end)))
      val wts = Tensor.fromList TensorDtype.f64 ([nPts],
        List.tabulate (nPts, fn i => if i mod 2 = 0 then 1.0 else ~0.5))
      val fgtFast = Fgt.evaluate (Fgt.defaultOptions {h = 0.3, eps = 1.0e~6}) {
        sources = src2d, weights = wts, targets = tgt2d
      }
      val fgtRef = Fgt.evaluateDirect {h = 0.3, limits = FftLimits.strict} {
        sources = src2d, weights = wts, targets = tgt2d
      }
      val fgtMaxErr =
        let
          fun lp (i, best) =
            if i >= nPts then best
            else lp (i + 1, Real.max (best, Real.abs (Tensor.get (fgtFast, [i]) - Tensor.get (fgtRef, [i]))))
        in lp (0, 0.0) end

      (* Wavelet 3D DWT roundtrip on 8x8x8 volume with Db 2 *)
      val vol = Tensor.fromList TensorDtype.f64 ([8, 8, 8],
        List.tabulate (512, fn idx => Math.sin (Real.fromInt idx * 0.13) + 0.2 * Math.cos (Real.fromInt idx * 0.07)))
      val dec3 = Wavelet.wavedec3 {
        wavelet = Wavelet.Db 2, mode = Wavelet.Symmetric, level = SOME 2, limits = FftLimits.strict
      } vol
      val rec3 = Wavelet.waverec3 {
        wavelet = Wavelet.Db 2, mode = Wavelet.Symmetric, limits = FftLimits.strict
      } dec3
      val dwt3Err =
        let
          fun lp (i, j, k, best) =
            if i >= 8 then best
            else if j >= 8 then lp (i + 1, 0, 0, best)
            else if k >= 8 then lp (i, j + 1, 0, best)
            else
              let val d = Real.abs (Tensor.get (vol, [i, j, k]) - Tensor.get (rec3, [i, j, k]))
              in lp (i, j, k + 1, Real.max (best, d)) end
        in lp (0, 0, 0, 0.0) end
    in
      Expect.eq Int.toString ("P3 FEAST interior cluster count = 8", 8, fn () => #count feastRes);
      Expect.that ("P3 FEAST converged & residual < 1e-9", #converged feastRes andalso maxFeastRes < 1.0e~9);
      Expect.that ("P3 FGT 2D max err < 1e-4", fgtMaxErr < 1.0e~4);
      Expect.that ("P3 Wavelet 3D DWT roundtrip err < 1e-11", dwt3Err < 1.0e~11);
      printRow ("P3 sp/fft", "FEAST(n=40) + FGT(64x2) + 3D-DWT(8^3 Db2)",
        "k=8 res=" ^ fmtSci maxFeastRes ^ ", fgt=" ^ fmtSci fgtMaxErr ^ ", 3d=" ^ fmtSci dwt3Err)
    end

  (* ---- P4: BSplineFit 2D surface + InterpScattered Shepard + RationalApprox.aaa ---- *)

  fun benchP4Interp () : unit =
    let
      (* 2D FITPACK B-spline surface on 9x9 grid of sin(x) * cos(y) over [0, 1]^2 *)
      val g9 = RealVector.tabulate (9, fn i => Real.fromInt i / 8.0)
      val zGrid = Tensor.fromList TensorDtype.f64 ([9, 9],
        List.tabulate (81, fn idx =>
          let
            val x = RealVector.sub (g9, idx div 9)
            val y = RealVector.sub (g9, idx mod 9)
          in Math.sin x * Math.cos y end))
      val surf = BSplineFit.fitSurfaceGridLS {
        xGrid = g9, yGrid = g9, zGrid = zGrid,
        weightsX = NONE, weightsY = NONE,
        interiorKnotsX = rv [0.25, 0.5, 0.75],
        interiorKnotsY = rv [0.25, 0.5, 0.75],
        degreeX = 3, degreeY = 3,
        extrap = SOME Spline.ExtrapClamp,
        limits = SOME InterpLimits.strict
      }
      val surfInt = BSplineFit.integrateSurface (surf, {xLo = 0.0, xHi = 1.0, yLo = 0.0, yHi = 1.0})
      val exactInt = (1.0 - Math.cos 1.0) * Math.sin 1.0
      val surfErr = Real.abs (surfInt - exactInt)

      (* Renka modified quadratic Shepard on 36 scattered 2D points of quadratic polynomial *)
      fun quadFn (x, y) = 1.0 + 2.0 * x - 0.5 * y + 0.75 * x * x - 0.4 * x * y + 1.2 * y * y
      val scPts = Tensor.fromList TensorDtype.f64 ([36, 2],
        List.concat (List.tabulate (36, fn i =>
          let
            val r = Real.fromInt (i div 6) / 5.0
            val c = Real.fromInt (i mod 6) / 5.0
            val jitter = 0.02 * Math.sin (Real.fromInt (i * 7))
          in [r + jitter, c - jitter] end)))
      val scVals = RealVector.tabulate (36, fn i =>
        quadFn (Tensor.get (scPts, [i, 0]), Tensor.get (scPts, [i, 1])))
      val shep = InterpScattered.shepard {
        points = scPts, values = scVals,
        order = InterpScattered.ShepardQuadratic,
        nq = SOME 13, nw = SOME 19,
        limits = SOME InterpLimits.strict
      }
      val shepErr = Real.abs (InterpScattered.eval (shep, rv [0.37, 0.63]) - quadFn (0.37, 0.63))

      (* AAA rational approximation of Runge function 1 / (1 + 25 x^2) on [-1, 1] *)
      val xsAaa = RealVector.tabulate (81, fn i => ~1.0 + 2.0 * Real.fromInt i / 80.0)
      val ysAaa = RealVector.tabulate (81, fn i =>
        let val x = RealVector.sub (xsAaa, i) in 1.0 / (1.0 + 25.0 * x * x) end)
      val aaaRat = RationalApprox.aaa {
        xs = xsAaa, ys = ysAaa,
        tol = SOME 1.0e~12, maxTerms = SOME 16, cleanup = SOME true,
        limits = SOME InterpLimits.strict
      }
      val aaaMidErr = Real.abs (RationalApprox.eval (aaaRat, 0.13) - 1.0 / (1.0 + 25.0 * 0.13 * 0.13))
    in
      Expect.that ("P4 FITPACK 2D surface integral err < 1e-5", surfErr < 1.0e~5);
      Expect.that ("P4 Renka Shepard reproduces quadratic < 1e-10", shepErr < 1.0e~10);
      Expect.that ("P4 AAA Runge err < 1e-10", RationalApprox.maxError aaaRat < 1.0e~10 andalso aaaMidErr < 1.0e~10);
      printRow ("P4 interp", "FITPACK-2D(9x9) + Shepard(36) + AAA(Runge)",
        "surf=" ^ fmtSci surfErr ^ ", shep=" ^ fmtSci shepErr ^ ", aaa=" ^ fmtSci aaaMidErr)
    end

  (* ---- P5: Stiff Robertson IVP (RadauIIA5) + BVP Collocation + Sturm-Liouville ---- *)

  fun benchP5DiffEq () : unit =
    let
      (* Hairer-Wanner stiff Robertson chemical kinetics on [0, 100] via RadauIIA5 *)
      fun robRhs (_, y) =
        let
          val y1 = RealVector.sub (y, 0)
          val y2 = RealVector.sub (y, 1)
          val y3 = RealVector.sub (y, 2)
        in
          rv [
            ~0.04 * y1 + 1.0e4 * y2 * y3,
            0.04 * y1 - 1.0e4 * y2 * y3 - 3.0e7 * y2 * y2,
            3.0e7 * y2 * y2
          ]
        end
      val robSol = Ivp.solve {
        method = Ivp.RadauIIA5,
        rtol = 1.0e~6,
        atol = 1.0e~10,
        atolVec = NONE,
        initialStep = SOME 1.0e~5,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = NONE,
        stiffCheck = false,
        limits = SOME DiffEqLimits.strict
      } {
        rhs = robRhs,
        t0 = 0.0,
        t1 = 100.0,
        y0 = rv [1.0, 0.0, 0.0],
        jacobian = Ivp.FiniteDiffDense,
        mass = Ivp.MassIdentity,
        events = []
      }
      val yEnd = #eval robSol 100.0
      val robMassErr = Real.abs (RealVector.sub (yEnd, 0) + RealVector.sub (yEnd, 1) + RealVector.sub (yEnd, 2) - 1.0)

      (* BVP collocation: y'' + y = 0, y(0) = 0, y(pi/2) = 1 -> exact y(x) = sin x *)
      val halfPi = FloatConst.halfPi
      val bvpXs = RealVector.tabulate (11, fn i => halfPi * Real.fromInt i / 10.0)
      val bvpSol = Bvp.collocate {
        order = Bvp.Order4,
        tol = 1.0e~7,
        bcTol = 1.0e~9,
        maxMeshNodes = 200,
        maxMeshIter = 10,
        maxNewtonIter = 20,
        limits = SOME DiffEqLimits.strict
      } {
        rhs = fn (_, y, _) => rv [RealVector.sub (y, 1), ~(RealVector.sub (y, 0))],
        bc = fn (ya, yb, _) => rv [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - 1.0],
        xs = bvpXs,
        yInit = Vector.tabulate (11, fn _ => rv [0.5, 0.5]),
        pInit = rv [],
        jacobians = Bvp.noJacobians
      }
      val bvpMidErr = Real.abs (RealVector.sub (#eval bvpSol (0.5 * halfPi), 0) - Math.sin (0.5 * halfPi))

      (* Sturm-Liouville -y'' = lambda y on [0, pi], Dirichlet: lambda_k = (k+1)^2 *)
      val slProb : SturmLiouville.problem = {
        p = fn _ => 1.0,
        q = fn _ => 0.0,
        w = fn _ => 1.0,
        a = SturmLiouville.Finite 0.0,
        b = SturmLiouville.Finite FloatConst.pi,
        bcA = SturmLiouville.Regular {alpha = 1.0, beta = 0.0},
        bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
      }
      val sl2 = SturmLiouville.eigenpair {
        tol = 1.0e~7, splitPoint = NONE, initialBracket = NONE,
        outputNodes = 65, limits = SOME DiffEqLimits.strict
      } slProb 2
      val slErr = Real.abs (#lambda sl2 - 9.0)
    in
      Expect.that ("P5 Robertson RadauIIA5 completed & mass conserved < 1e-9",
        #status robSol = Ivp.Completed andalso robMassErr < 1.0e~9);
      Expect.that ("P5 BVP collocation converged & err < 1e-7",
        #status bvpSol = Bvp.Converged andalso bvpMidErr < 1.0e~7);
      Expect.that ("P5 Sturm-Liouville lambda_2 = 9 & unit L2 norm",
        #converged sl2 andalso slErr < 1.0e~6 andalso Real.abs (#l2Norm sl2 - 1.0) < 1.0e~5);
      printRow ("P5 diffeq", "Robertson(Radau5) + BVP(Order4) + SL(k=2)",
        "mass=" ^ fmtSci robMassErr ^ ", bvp=" ^ fmtSci bvpMidErr ^ ", sl=" ^ fmtSci slErr)
    end

  (* ---- P6: 2D CDT + P1/P2 FEM Poisson + Sod Shock Tube WENO5 ---- *)

  fun benchP6GeomPde () : unit =
    let
      val pi = FloatConst.pi
      val pslg = Geom2dFemMesh.discretizeBoundary {
        exterior = Geom2dFemMesh.PolyLoop (Vector.fromList [
          {x = 0.0, y = 0.0}, {x = 1.0, y = 0.0},
          {x = 1.0, y = 1.0}, {x = 0.0, y = 1.0}
        ]),
        holes = [],
        sizing = fn _ => 0.16,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [],
        maxVertices = 256
      }
      val mesh = Geom2dFemMesh.refineRuppert {
        minAngleDeg = 25.0,
        maxArea = SOME 0.015,
        sizing = NONE,
        maxVertices = 300,
        maxTriangles = 600,
        allowBoundarySplit = true
      } pslg
      val qual = Geom2dFemMesh.meshQuality mesh

      (* -Delta u = 2 pi^2 sin(pi x) sin(pi y), u = 0 on boundary *)
      fun uExact ({x, y} : Geom2d.point) = Math.sin (pi * x) * Math.sin (pi * y)
      val femProb : PdeFem2d.elliptic_problem = {
        diffusion = fn _ => PdeFem2d.isotropic 1.0,
        convection = NONE,
        reaction = NONE,
        source = fn {x, y} => 2.0 * pi * pi * Math.sin (pi * x) * Math.sin (pi * y),
        bcForMarker = fn m => if m = 1 then SOME (PdeFem2d.FemDirichlet (fn _ => 0.0)) else NONE
      }
      val solP1 = PdeFem2d.solveElliptic {
        order = PdeFem2d.P1, quadDegree = 4, solver = PdeFem2d.FemDirect,
        tol = 1.0e~10, maxIter = 200, limits = SOME PdeLimits.strict
      } mesh femProb
      val solP2 = PdeFem2d.solveElliptic {
        order = PdeFem2d.P2, quadDegree = 6, solver = PdeFem2d.FemDirect,
        tol = 1.0e~10, maxIter = 200, limits = SOME PdeLimits.strict
      } mesh femProb
      val errP1 = PdeFem2d.l2Error solP1 uExact
      val errP2 = PdeFem2d.l2Error solP2 uExact

      (* Sod shock tube WENO5 + HLLC + SSP-RK3 on nx = 60, t1 = 0.15 *)
      val gamma = 1.4
      val leftS : PdeHyperbolic.euler_state = {rho = 1.0, u = 0.0, p = 1.0}
      val rightS : PdeHyperbolic.euler_state = {rho = 0.125, u = 0.0, p = 0.1}
      val leftU = PdeHyperbolic.eulerPrimToCons {gamma = gamma} leftS
      val rightU = PdeHyperbolic.eulerPrimToCons {gamma = gamma} rightS
      val sodSol = PdeHyperbolic.solve {
        fluxScheme = PdeHyperbolic.Hllc,
        reconstruction = PdeHyperbolic.Weno5,
        integrator = PdeHyperbolic.SspRk3,
        cfl = 0.4,
        fixedDt = NONE,
        entropyFix = 1.0e~2,
        rtol = 1.0e~6,
        atol = 1.0e~9,
        limits = SOME PdeLimits.strict
      } {
        law = PdeHyperbolic.eulerLaw {gamma = gamma},
        xMin = 0.0,
        xMax = 1.0,
        nx = 60,
        t0 = 0.0,
        t1 = 0.15,
        u0 = fn x => if x < 0.5 then leftU else rightU,
        leftBc = PdeHyperbolic.Transmissive,
        rightBc = PdeHyperbolic.Transmissive
      }
      val sodRiem = PdeHyperbolic.solveEulerRiemann {gamma = gamma, left = leftS, right = rightS}
      val sodMassErr = Real.abs (RealVector.sub (#finalMass sodSol, 0) - RealVector.sub (#initialMass sodSol, 0))
      val sodL1Rho =
        let
          fun lp (i, acc) =
            if i >= #nx sodSol then acc * #dx sodSol
            else
              let
                val xi = RealVector.sub (#xs sodSol, i)
                val numRho = RealVector.sub (Vector.sub (#uFinal sodSol, i), 0)
                val exRho = #rho (#sample sodRiem ((xi - 0.5) / 0.15))
              in lp (i + 1, acc + Real.abs (numRho - exRho)) end
        in lp (0, 0.0) end
    in
      Expect.that ("P6 CDT Euler=1, positive, Delaunay, area=1",
        #eulerCharacteristic qual = 1
        andalso #allPositiveOrientation qual
        andalso #isConstrainedDelaunay qual
        andalso Real.abs (#totalArea qual - 1.0) < 1.0e~12);
      Expect.that ("P6 FEM P2 L2 err < P1 L2 err & < 1e-3",
        #converged solP1 andalso #converged solP2 andalso errP2 < errP1 andalso errP2 < 1.0e~3);
      Expect.that ("P6 Sod WENO5 mass conserved & L1(rho) < 0.03",
        sodMassErr < 1.0e~10 andalso sodL1Rho < 0.03);
      printRow ("P6 geom/pde", "CDT + P1/P2-FEM Poisson + Sod WENO5(nx=60)",
        "P1=" ^ fmtSci errP1 ^ ", P2=" ^ fmtSci errP2 ^ ", SodL1=" ^ fmtFix sodL1Rho)
    end

  (* ---- P7: OptLp + OptSocp + OptNlp (HS71) + OptMilp ---- *)

  fun benchP7Opt () : unit =
    let
      (* LP: 6-variable resource allocation *)
      val lpA = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 3, cols = 6,
        entries = [
          (0, 0, 1.0), (0, 1, 2.0), (0, 2, 1.0), (0, 3, 0.5), (0, 4, 1.0), (0, 5, 0.0),
          (1, 0, 2.0), (1, 1, 1.0), (1, 2, 0.5), (1, 3, 2.0), (1, 4, 0.0), (1, 5, 1.0),
          (2, 0, 1.0), (2, 1, 1.0), (2, 2, 1.0), (2, 3, 1.0), (2, 4, 1.0), (2, 5, 1.0)
        ]
      }
      val lpSol = OptLp.solve {
        method = OptLp.Auto, presolve = true, scale = true, crossover = true,
        tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolGap = 1.0e~8,
        maxIter = 500, refactorFreq = 50, limits = OptLimits.strict
      } {
        sense = OptLp.Maximize,
        c = rv [3.0, 5.0, 2.5, 4.0, 1.5, 2.0],
        objOffset = 0.0,
        a = lpA,
        rowLower = rv [Real.negInf, Real.negInf, Real.negInf],
        rowUpper = rv [10.0, 12.0, 8.0],
        colLower = rv [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        colUpper = rv [5.0, 5.0, 5.0, 5.0, 5.0, 5.0]
      }

      (* SOCP: min t s.t. ||x - [1, 2]||_2 <= t, x0 + x1 = 1 -> exact opt = sqrt(2) at x = [0, 1] *)
      (* Variables [t, x0, x1]; eq: x0 + x1 = 1; cone s = h - G[t,x0,x1] = [t, x0 - 1, x1 - 2] in Soc 3 *)
      val socpA = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 1, cols = 3, entries = [(0, 1, 1.0), (0, 2, 1.0)]
      }
      val socpG = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 3, cols = 3, entries = [(0, 0, ~1.0), (1, 1, ~1.0), (2, 2, ~1.0)]
      }
      val socpSol = OptSocp.solve {
        tolFeas = 1.0e~8, tolGap = 1.0e~8, tolInfeas = 1.0e~8,
        maxIter = 100, limits = OptLimits.strict
      } {
        sense = OptLp.Minimize,
        c = rv [1.0, 0.0, 0.0],
        objOffset = 0.0,
        a = SOME socpA,
        b = SOME (rv [1.0]),
        g = socpG,
        h = rv [0.0, ~1.0, ~2.0],
        cones = [OptSocp.Soc 3]
      }
      val socpExact = Math.sqrt 2.0
      val socpErr = Real.abs (#objVal socpSol - socpExact)

      (* NLP: Hock-Schittkowski HS71 (f* = 17.0140173) *)
      val hs71Sol = OptNlp.ipm {
        method = OptNlp.Ipm,
        hessianMode = OptNlp.Lbfgs,
        tolFeas = 1.0e~7, tolOpt = 1.0e~6, tolComp = 1.0e~6,
        maxIter = 150, maxFuncEvals = 1000,
        initMu = 0.1, initTrustRadius = 1.0, limits = OptLimits.strict
      } {
        sense = OptLp.Minimize,
        n = 4, m = 2,
        x0 = rv [1.0, 5.0, 5.0, 1.0],
        colLower = rv [1.0, 1.0, 1.0, 1.0],
        colUpper = rv [5.0, 5.0, 5.0, 5.0],
        conLower = rv [25.0, 40.0],
        conUpper = rv [Real.posInf, 40.0],
        evalObj = fn x =>
          let
            val x0 = RealVector.sub (x, 0); val x1 = RealVector.sub (x, 1)
            val x2 = RealVector.sub (x, 2); val x3 = RealVector.sub (x, 3)
          in x0 * x3 * (x0 + x1 + x2) + x2 end,
        evalGrad = SOME (fn x =>
          let
            val x0 = RealVector.sub (x, 0); val x1 = RealVector.sub (x, 1)
            val x2 = RealVector.sub (x, 2); val x3 = RealVector.sub (x, 3)
          in rv [
            x3 * (2.0 * x0 + x1 + x2),
            x0 * x3,
            x0 * x3 + 1.0,
            x0 * (x0 + x1 + x2)
          ] end),
        evalCon = SOME (fn x =>
          let
            val x0 = RealVector.sub (x, 0); val x1 = RealVector.sub (x, 1)
            val x2 = RealVector.sub (x, 2); val x3 = RealVector.sub (x, 3)
          in rv [x0 * x1 * x2 * x3, x0 * x0 + x1 * x1 + x2 * x2 + x3 * x3] end),
        evalJac = SOME (fn x =>
          let
            val x0 = RealVector.sub (x, 0); val x1 = RealVector.sub (x, 1)
            val x2 = RealVector.sub (x, 2); val x3 = RealVector.sub (x, 3)
          in SparseMat.fromTriplets TensorDtype.f64 {
            rows = 2, cols = 4,
            entries = [
              (0, 0, x1 * x2 * x3), (0, 1, x0 * x2 * x3),
              (0, 2, x0 * x1 * x3), (0, 3, x0 * x1 * x2),
              (1, 0, 2.0 * x0), (1, 1, 2.0 * x1), (1, 2, 2.0 * x2), (1, 3, 2.0 * x3)
            ]
          } end),
        evalHessLag = NONE,
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val hs71Err = Real.abs (#objVal hs71Sol - 17.0140172892)

      (* MILP: 8-item 0-1 knapsack *)
      val knapA = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 1, cols = 8,
        entries = [(0, 0, 2.0), (0, 1, 3.0), (0, 2, 4.0), (0, 3, 5.0),
                   (0, 4, 9.0), (0, 5, 7.0), (0, 6, 6.0), (0, 7, 8.0)]
      }
      val milpSol = OptMilp.solve {
        branchRule = OptMilp.PseudocostStrong,
        enableCuts = true, maxCutRounds = 5, enableHeuristics = true,
        tolInt = 1.0e~6, tolFeas = 1.0e~7, tolGap = 1.0e~6, tolAbsGap = 1.0e~7,
        maxNodes = 400, limits = OptLimits.strict
      } {
        sense = OptLp.Maximize,
        c = rv [3.0, 4.0, 5.0, 8.0, 10.0, 9.0, 8.0, 11.0],
        objOffset = 0.0,
        a = knapA,
        rowLower = rv [Real.negInf],
        rowUpper = rv [15.0],
        colLower = RealVector.tabulate (8, fn _ => 0.0),
        colUpper = RealVector.tabulate (8, fn _ => 1.0),
        varKinds = Vector.tabulate (8, fn _ => OptMilp.Binary)
      }
    in
      Expect.that ("P7 LP optimal & KKT residuals < 1e-7",
        #status lpSol = OptLp.Optimal andalso #primalRes lpSol < 1.0e~7 andalso #dualRes lpSol < 1.0e~7);
      Expect.that ("P7 SOCP optimal & strong duality < 1e-6",
        #status socpSol = OptLp.Optimal andalso socpErr < 1.0e~6
        andalso Real.abs (#objVal socpSol - #dualObjVal socpSol) < 1.0e~6);
      Expect.that ("P7 NLP HS71 optimal & f* = 17.0140",
        #status hs71Sol = OptLp.Optimal andalso hs71Err < 1.0e~4);
      Expect.that ("P7 MILP knapsack optimal = 22.0",
        #status milpSol = OptLp.Optimal andalso Real.abs (#bestObj milpSol - 22.0) < 1.0e~6);
      printRow ("P7 opt", "LP(6v) + SOCP + HS71(IPM) + MILP(8b)",
        "socp=" ^ fmtSci socpErr ^ ", HS71=" ^ fmtFix (#objVal hs71Sol) ^ ", mip=" ^ fmtFix (#bestObj milpSol))
    end

  (* ---- P8: StatsMvProb MV Normal CDF + Qi-Sun Nearest Correlation + PELT 2000 ---- *)

  fun benchP8Stats () : unit =
    let
      (* 6D equicorrelated MV normal CDF (rho = 0.5, symmetric [-2, 2]^6) + exact 2D identity *)
      val biv0 = StatsMvProb.bivNormalCdf {x = 0.0, y = 0.0, rho = 0.5}
      val bivErr = Real.abs (biv0 - (0.25 + Math.asin 0.5 / FloatConst.twoPi))

      val cov6 = Tensor.fromList TensorDtype.f64 ([6, 6],
        List.tabulate (36, fn idx => if idx div 6 = idx mod 6 then 1.0 else 0.5))
      val mv6 = StatsMvProb.mvNormalCdf {
        limits = StatsLimits.strict,
        lower = RealVector.tabulate (6, fn _ => ~2.0),
        upper = RealVector.tabulate (6, fn _ => 2.0),
        mean = RealVector.tabulate (6, fn _ => 0.0),
        cov = cov6,
        nSamples = 512,
        nShifts = 4,
        rng = Random.fromSeed 0w888
      }

      (* Qi-Sun Nearest Correlation Matrix on 20x20 perturbed indefinite symmetric matrix *)
      val nCorr = 20
      val rawCorr = Tensor.fromList TensorDtype.f64 ([nCorr, nCorr],
        List.tabulate (nCorr * nCorr, fn idx =>
          let
            val i = idx div nCorr; val j = idx mod nCorr
          in
            if i = j then 1.0
            else
              let
                val a = Int.min (i, j); val b = Int.max (i, j)
              in
                if b - a = 1 then 0.92
                else if b - a = 2 then ~0.45
                else 0.1 * Math.cos (Real.fromInt (a + 2 * b))
              end
          end))
      val ncm = StatsMultivar.nearestCorrelation {
        limits = StatsLimits.strict,
        matrix = rawCorr,
        weights = NONE,
        minEigenvalue = 1.0e~6,
        tol = 1.0e~7,
        maxIter = 80
      }
      val {values = eigVals, ...} = Lapack.eigh {uplo = Lapack.Upper} (#matrix ncm)
      val minEigNcm = Tensor.get (eigVals, [0])
      val diagErr =
        let
          fun lp (i, best) =
            if i >= nCorr then best
            else lp (i + 1, Real.max (best, Real.abs (Tensor.get (#matrix ncm, [i, i]) - 1.0)))
        in lp (0, 0.0) end

      (* PELT changepoint detection on 2,000-point piecewise-constant series *)
      val series2000 = RealVector.tabulate (2000, fn i =>
        let
          val base =
            if i < 500 then 0.0
            else if i < 1000 then 4.0
            else if i < 1500 then ~2.0
            else 5.0
          val noise = 0.25 * Math.sin (Real.fromInt i * 0.73) + 0.15 * Math.cos (Real.fromInt i * 1.19)
        in base + noise end)
      val peltRes = Changepoint.pelt {
        limits = StatsLimits.strict,
        cost = Changepoint.NormalMean NONE,
        penalty = Changepoint.Bic,
        minSegLen = 20
      } series2000
      val cps = Vector.foldr (op ::) [] (#changepoints peltRes)
    in
      Expect.that ("P8 bivNormalCdf(0,0,0.5) = 1/3 < 1e-13", bivErr < 1.0e~13);
      Expect.that ("P8 6D MV Normal CDF in (0.75, 0.90) & low SE",
        #probability mv6 > 0.75 andalso #probability mv6 < 0.90 andalso #stdError mv6 < 1.0e~2);
      Expect.that ("P8 Qi-Sun 20x20 NCM converged, unit diag, PSD",
        #converged ncm andalso diagErr < 1.0e~7 andalso minEigNcm >= ~1.0e~6);
      Expect.that ("P8 PELT 2000 exact 3 changepoints [500,1000,1500]", cps = [500, 1000, 1500]);
      printRow ("P8 stats", "MVNorm(6D) + Qi-Sun NCM(20x20) + PELT(2k)",
        "P=" ^ fmtFix (#probability mv6) ^ ", minEig=" ^ fmtSci minEigNcm ^ ", cps=3")
    end

  (* ---- P9: OptionPricing vectorized Heston + Barrier + Jaeckel IV smile ---- *)

  fun benchP9Finance () : unit =
    let
      val strikes = Tensor.fromList TensorDtype.f64 ([5], [85.0, 92.5, 100.0, 107.5, 115.0])
      val expiries = Tensor.fromList TensorDtype.f64 ([3], [0.25, 0.5, 1.0])
      val spot = 100.0
      val rate = 0.04
      val divY = 0.01
      val vol = 0.22
      val hParams : OptionPricing.heston_params = {
        v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.3, rho = ~0.6
      }

      (* Vectorized Heston call vs put parity on 5x3 grid *)
      val hCalls = OptionPricing.hestonGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call,
        spot = spot, strikes = strikes, expiries = expiries,
        rate = rate, divYield = divY, params = hParams
      }
      val hPuts = OptionPricing.hestonGrid {
        limits = FinanceLimits.strict, kind = Instrument.Put,
        spot = spot, strikes = strikes, expiries = expiries,
        rate = rate, divYield = divY, params = hParams
      }
      val hestonParityErr =
        let
          fun lp (i, j, best) =
            if i >= 5 then best
            else if j >= 3 then lp (i + 1, 0, best)
            else
              let
                val k = Tensor.get (strikes, [i])
                val t = Tensor.get (expiries, [j])
                val lhs = Tensor.get (hCalls, [i, j]) - Tensor.get (hPuts, [i, j])
                val rhs = spot * Math.exp (~divY * t) - k * Math.exp (~rate * t)
              in lp (i, j + 1, Real.max (best, Real.abs (lhs - rhs))) end
        in lp (0, 0, 0.0) end

      (* Vectorized Barrier in-out parity: UpAndIn + UpAndOut = BlackScholes *)
      val bsCalls = OptionPricing.blackScholesGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call,
        spot = spot, strikes = strikes, expiries = expiries,
        rate = rate, divYield = divY, vol = vol
      }
      val bIn = OptionPricing.barrierGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call,
        barrierKind = OptionPricing.UpAndIn,
        spot = spot, strikes = strikes, expiries = expiries,
        barrierLevel = 125.0, rebate = 0.0, rate = rate, divYield = divY, vol = vol
      }
      val bOut = OptionPricing.barrierGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call,
        barrierKind = OptionPricing.UpAndOut,
        spot = spot, strikes = strikes, expiries = expiries,
        barrierLevel = 125.0, rebate = 0.0, rate = rate, divYield = divY, vol = vol
      }
      val barrierParityErr = matFrobErr2d (Tensor.add (bIn, bOut), bsCalls)

      (* Jaeckel vectorized Black IV inversion smile roundtrip on Heston & BSM grids *)
      val forwards = Tensor.fromList TensorDtype.f64 ([3],
        List.tabulate (3, fn j => spot * Math.exp ((rate - divY) * Tensor.get (expiries, [j]))))
      val dfs = Tensor.fromList TensorDtype.f64 ([3],
        List.tabulate (3, fn j => Math.exp (~rate * Tensor.get (expiries, [j]))))
      val ivBs = OptionPricing.impliedVolBlackGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call,
        forwards = forwards, strikes = strikes, expiries = expiries,
        discountFactors = dfs, targetPrices = bsCalls
      }
      val ivErr =
        let
          fun lp (i, j, best) =
            if i >= 5 then best
            else if j >= 3 then lp (i + 1, 0, best)
            else lp (i, j + 1, Real.max (best, Real.abs (Tensor.get (ivBs, [i, j]) - vol)))
        in lp (0, 0, 0.0) end
      val ivHeston = OptionPricing.impliedVolBlackGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call,
        forwards = forwards, strikes = strikes, expiries = expiries,
        discountFactors = dfs, targetPrices = hCalls
      }
      (* Negative Heston rho = -0.6 implies downward-sloping equity skew: IV(85) > IV(115) *)
      val skewOk = Tensor.get (ivHeston, [0, 2]) > Tensor.get (ivHeston, [4, 2])
    in
      Expect.that ("P9 Heston 5x3 put-call parity < 1e-8", hestonParityErr < 1.0e~8);
      Expect.that ("P9 Barrier UpIn+UpOut=BS parity < 1e-11", barrierParityErr < 1.0e~11);
      Expect.that ("P9 Jaeckel IV roundtrip < 1e-12 & Heston skew > 0", ivErr < 1.0e~12 andalso skewOk);
      printRow ("P9 finance", "Heston(5x3) + Barrier(5x3) + Jaeckel IV",
        "Hpar=" ^ fmtSci hestonParityErr ^ ", Bpar=" ^ fmtSci barrierParityErr ^ ", iv=" ^ fmtSci ivErr)
    end

  fun printHeader () : unit = (
    print "NAG Mark 31.1 Numerical Benchmark Suite (Deterministic -O2 --count)\n";
    print ("| " ^ padR (12, "Pillar") ^ " | " ^ padR (44, "Workload") ^ " | Verified Invariants |\n");
    print ("|" ^ CharVector.tabulate (14, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (46, fn _ => #"-")
           ^ "|-------------------------------------------------------|\n")
  )

  val tests =
    Test.describe "math/nag_bench" [
      Test.it "header" printHeader,
      Test.it "p0/base-dotacc-rank-sobol20d" benchP0Foundations,
      Test.it "p1/core-special-genzmalik-smolyak" benchP1Core,
      Test.it "p2/linalg-ggsvd3-funm-care-rsvd" benchP2LinAlg,
      Test.it "p3/sparse-feast-fgt-wavelet3d" benchP3SparseFft,
      Test.it "p4/interp-bspline2d-shepard-aaa" benchP4Interp,
      Test.it "p5/diffeq-robertson-bvp-sturmliouville" benchP5DiffEq,
      Test.it "p6/geom-pde-cdt-fem-sod-weno5" benchP6GeomPde,
      Test.it "p7/opt-lp-socp-hs71-milp" benchP7Opt,
      Test.it "p8/stats-mvnorm-qisun-pelt2000" benchP8Stats,
      Test.it "p9/finance-heston-barrier-jaeckel-iv" benchP9Finance
    ]
end

structure NagBenchMain =
  Main (struct val name = "math/nag_bench" val tests = NagBench.tests end)

val () = NagBenchMain.main ()
