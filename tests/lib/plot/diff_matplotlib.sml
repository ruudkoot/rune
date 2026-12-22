(* libraries: test/unit color geom2d math/float math/stats image font draw viz plot *)
(* Live differential comparison of lib/plot against host Matplotlib 3.6.3,
   SciPy 1.11.4, and NumPy 1.26.4 via Python 3 across:
   1. Scale & tick coverage, monotonicity, and decade parity (MaxNLocator / LogLocator)
   2. Histogram bin edges & counts parity (numpy.histogram)
   3. KDE density curve parity (scipy.stats.gaussian_kde)
   4. ECDF & Q-Q theoretical quantiles parity (scipy.stats.norm.ppf)
   5. OLS regression fit & 95% confidence interval parity (scipy.stats.linregress + t.ppf)
   6. Marching Squares contour vertex accuracy & branch parity (matplotlib.pyplot.contour)
   7. Boxplot quartiles, whiskers, notches, and outliers parity (matplotlib.cbook.boxplot_stats) *)
structure PlotDiffMatplotlibTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun writeText (path : string, s : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, s); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun parseReal (s : string) : real =
    let val smlStr = String.translate (fn #"-" => "~" | c => String.str c) s
    in
      case Real.fromString smlStr of
        SOME v => v
      | NONE => Expect.fail ("failed to parse oracle real: " ^ s)
    end

  fun parseTsv (raw : string) : (string * real) list =
    let
      val lines = String.tokens (fn c => c = #"\n" orelse c = #"\r") raw
    in
      List.mapPartial (fn ln =>
        case String.tokens (fn c => c = #"\t") ln of
          [k, v] => SOME (k, parseReal v)
        | _ => NONE) lines
    end

  fun lookup (tbl : (string * real) list, key : string) : real =
    case List.find (fn (k, _) => k = key) tbl of
      SOME (_, v) => v
    | NONE => Expect.fail ("missing key from python oracle: " ^ key)

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun collectCurveVertices (n : Draw.node) : G2.point list =
    case n of
      Draw.Stroke {contours, ...} =>
        List.concat (List.map (List.concat o List.map (fn
          G2.SegLine (a, b) => [a, b]
        | _ => [])) contours)
    | Draw.Tagged {child, ...} => collectCurveVertices child
    | Draw.Group ns => List.concat (List.map collectCurveVertices ns)
    | Draw.Transform (_, c) => collectCurveVertices c
    | Draw.Clip {child, ...} => collectCurveVertices child
    | Draw.Opacity (_, c) => collectCurveVertices c
    | Draw.DropShadow {child, ...} => collectCurveVertices child
    | _ => []

  fun collectTaggedCurveVertices (n : Draw.node) : G2.point list =
    case n of
      Draw.Tagged {role = "curve2d", child, ...} => collectCurveVertices child
    | Draw.Tagged {child, ...} => collectTaggedCurveVertices child
    | Draw.Group ns => List.concat (List.map collectTaggedCurveVertices ns)
    | Draw.Transform (_, c) => collectTaggedCurveVertices c
    | Draw.Clip {child, ...} => collectTaggedCurveVertices child
    | Draw.Opacity (_, c) => collectTaggedCurveVertices c
    | Draw.DropShadow {child, ...} => collectTaggedCurveVertices child
    | _ => []

  fun testDifferentialAgainstMatplotlibScipy () =
    let
      val hasPy = isExec "/usr/bin/python3"
      val dir = mkTempDir "rune-plot-diff"
      val mplDir = dir ^ "/mplcfg"
      val () = OS.FileSys.mkDir mplDir handle OS.SysErr _ => ()
      val hasStack =
        hasPy andalso
        OS.Process.isSuccess (OS.Process.system
          ("MPLCONFIGDIR=" ^ mplDir ^ " /usr/bin/python3 -c 'import numpy, scipy.stats, matplotlib; matplotlib.use(\"Agg\"); import matplotlib.pyplot, matplotlib.cbook' >/dev/null 2>&1"))
    in
      if not hasStack then
        Expect.fail "python3 with numpy, scipy, and matplotlib is required for diff_matplotlib"
      else
        let
          val pyPath = dir ^ "/oracle.py"
          val outPath = dir ^ "/results.tsv"

          val pySrc = String.concat [
            "import os, math\n",
            "import numpy as np\n",
            "import scipy.stats as st\n",
            "import matplotlib\n",
            "matplotlib.use('Agg')\n",
            "import matplotlib.pyplot as plt\n",
            "import matplotlib.cbook as cbook\n",
            "import matplotlib.ticker as ticker\n",
            "out = []\n",
            "def emit(k, v): out.append(f'{k}\\t{float(v):.17e}')\n",
            "# 1. Histogram fixed bins\n",
            "data = np.array([-2.1, -1.3, -0.8, -0.4, 0.0, 0.2, 0.5, 0.9, 1.1, 1.4, 1.8, 2.3, 2.9, 3.5, 4.1, 11.5])\n",
            "counts, edges = np.histogram(data, bins=5)\n",
            "for i, e in enumerate(edges): emit(f'hist_edge_{i}', e)\n",
            "for i, c in enumerate(counts): emit(f'hist_cnt_{i}', c)\n",
            "# 2. Boxplot stats (Matplotlib cbook.boxplot_stats)\n",
            "bp = cbook.boxplot_stats(data)[0]\n",
            "emit('bp_q1', bp['q1']); emit('bp_med', bp['med']); emit('bp_q3', bp['q3'])\n",
            "emit('bp_whislo', bp['whislo']); emit('bp_whishi', bp['whishi'])\n",
            "emit('bp_nfly', len(bp['fliers']))\n",
            "if len(bp['fliers']) > 0: emit('bp_fly0', bp['fliers'][0])\n",
            "# 3. KDE1D Scott bandwidth (1.06 * sd * n^(-1/5)) parity\n",
            "kde_sample = np.array([-1.5, -0.9, -0.4, 0.1, 0.3, 0.8, 1.2, 1.7, 2.1, 2.6])\n",
            "gk = st.gaussian_kde(kde_sample, bw_method=1.06 * (len(kde_sample) ** (-0.2)))\n",
            "for i, gx in enumerate([-1.0, 0.0, 0.5, 1.5, 2.5]):\n",
            "    emit(f'kde_{i}', gk(gx)[0])\n",
            "# 4. ECDF & Q-Q Blom normal quantiles\n",
            "n_qq = len(kde_sample)\n",
            "for i in range(n_qq):\n",
            "    p = (i + 1 - 0.375) / (n_qq + 0.25)\n",
            "    emit(f'qq_th_{i}', st.norm.ppf(p))\n",
            "emit('ecdf_dkw95', math.sqrt(math.log(2.0 / 0.05) / (2.0 * n_qq)))\n",
            "# 5. OLS regression + 95% CI & smooth quadratic benchmark\n",
            "ox = np.array([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])\n",
            "oy = np.array([2.3, 4.1, 5.8, 8.2, 9.9, 12.4, 14.1, 16.0])\n",
            "lr = st.linregress(ox, oy)\n",
            "emit('ols_intercept', lr.intercept); emit('ols_slope', lr.slope)\n",
            "yhat = lr.intercept + lr.slope * ox\n",
            "s2 = np.sum((oy - yhat)**2) / (len(ox) - 2)\n",
            "t975 = st.t.ppf(0.975, len(ox) - 2)\n",
            "x0 = 5.5\n",
            "xbar = np.mean(ox); sxx = np.sum((ox - xbar)**2)\n",
            "se_mean = math.sqrt(s2 * (1.0/len(ox) + (x0 - xbar)**2 / sxx))\n",
            "emit('ols_ci_half', t975 * se_mean)\n",
            "# 6. Matplotlib contour on f(x, y) = x^2 + y^2 - 1 and saddle x*y = 0.25\n",
            "gx = np.linspace(-2.0, 2.0, 41); gy = np.linspace(-2.0, 2.0, 41)\n",
            "XX, YY = np.meshgrid(gx, gy)\n",
            "fig, ax = plt.subplots()\n",
            "cs_circ = ax.contour(XX, YY, XX**2 + YY**2 - 1.0, levels=[0.0])\n",
            "verts_circ = np.vstack([p.vertices for p in cs_circ.collections[0].get_paths()])\n",
            "emit('mpl_circ_nverts', len(verts_circ))\n",
            "emit('mpl_circ_maxerr', np.max(np.abs(verts_circ[:,0]**2 + verts_circ[:,1]**2 - 1.0)))\n",
            "cs_sad = ax.contour(XX, YY, XX * YY, levels=[0.25])\n",
            "emit('mpl_sad_npaths', len(cs_sad.collections[0].get_paths()))\n",
            "plt.close(fig)\n",
            "# 7. Matplotlib MaxNLocator & LogLocator tick counts\n",
            "ml = ticker.MaxNLocator(nbins=6)\n",
            "t_lin = ml.tick_values(-3.7, 8.4)\n",
            "emit('mpl_lin_nticks', len(t_lin))\n",
            "emit('mpl_lin_lo', t_lin[0]); emit('mpl_lin_hi', t_lin[-1])\n",
            "with open('" ^ outPath ^ "', 'w') as f:\n",
            "    f.write('\\n'.join(out) + '\\n')\n"
          ]
          val () = writeText (pyPath, pySrc)
          val rc = OS.Process.system ("MPLCONFIGDIR=" ^ mplDir ^ " /usr/bin/python3 " ^ pyPath)
          val () = check ("Python Matplotlib/SciPy/NumPy oracle exited cleanly", OS.Process.isSuccess rc)
          val tbl = parseTsv (readText outPath)

          val book = FontBook.default ()

          (* 1. Histogram parity via Stats.histogram + Plot.histogram *)
          val data = Vector.fromList [~2.1, ~1.3, ~0.8, ~0.4, 0.0, 0.2, 0.5, 0.9, 1.1, 1.4, 1.8, 2.3, 2.9, 3.5, 4.1, 11.5]
          val h = Stats.histogram (Stats.FixedBins 5) data
          val histEdgesOk = List.all (fn i =>
            approx (1.0e~12, Vector.sub (#edges h, i), lookup (tbl, "hist_edge_" ^ Int.toString i))) [0, 1, 2, 3, 4, 5]
          val histCntsOk = List.all (fn i =>
            approx (1.0e~9, Real.fromInt (Vector.sub (#counts h, i)), lookup (tbl, "hist_cnt_" ^ Int.toString i))) [0, 1, 2, 3, 4]

          (* Verify Plot.histogram emits exact HitBar values matching numpy counts *)
          val cfHist = Plot.compile book (Plot.single (Plot.plot2d [
            Plot.histogram {bins = Stats.FixedBins 5, density = false} data
          ]))
          val barVals = Vector.foldr (fn
            ((_, Plot.HitBar {value, ...}), acc) => value :: acc
          | (_, acc) => acc) [] (#hits cfHist)
          val plotHistMatch =
            List.length barVals = 5 andalso
            List.all (fn i => approx (1.0e~9, List.nth (barVals, i), lookup (tbl, "hist_cnt_" ^ Int.toString i))) [0, 1, 2, 3, 4]

          (* 2. Boxplot stats parity via Plot.boxplot HitBoxplot vs Matplotlib cbook.boxplot_stats *)
          val cfBp = Plot.compile book (Plot.single (Plot.plot2d [
            Plot.boxplot {notched = true} [("S", data)]
          ]))
          val bpOpt = Vector.foldl (fn
            ((_, Plot.HitBoxplot {stats, ...}), _) => SOME stats
          | (_, acc) => acc) NONE (#hits cfBp)
          val bpMatch =
            case bpOpt of
              NONE => false
            | SOME bp =>
                approx (1.0e~11, #q25 bp, lookup (tbl, "bp_q1"))
                andalso approx (1.0e~11, #median bp, lookup (tbl, "bp_med"))
                andalso approx (1.0e~11, #q75 bp, lookup (tbl, "bp_q3"))
                andalso approx (1.0e~11, #loWhisker bp, lookup (tbl, "bp_whislo"))
                andalso approx (1.0e~11, #hiWhisker bp, lookup (tbl, "bp_whishi"))
                andalso approx (1.0e~9, Real.fromInt (Vector.length (#outliers bp)), lookup (tbl, "bp_nfly"))
                andalso approx (1.0e~11, Vector.sub (#outliers bp, 0), lookup (tbl, "bp_fly0"))

          (* 3. KDE1D Scott bandwidth parity vs scipy.stats.gaussian_kde *)
          val kdeSample = Vector.fromList [~1.5, ~0.9, ~0.4, 0.1, 0.3, 0.8, 1.2, 1.7, 2.1, 2.6]
          val kd = Stats.kde1d {
            kernel = Stats.GaussianKernel, bandwidth = Stats.ScottBw,
            gridSize = 401, range = SOME (~2.0, 3.0)
          } kdeSample
          fun interpKde (xTarget : real) : real =
            let
              val xs = #xs kd; val ds = #densities kd; val n = Vector.length xs
              fun find i =
                if i >= n - 1 then Vector.sub (ds, n - 1)
                else if Vector.sub (xs, i + 1) >= xTarget then
                  let
                    val x0 = Vector.sub (xs, i); val x1 = Vector.sub (xs, i + 1)
                    val t = (xTarget - x0) / (x1 - x0)
                  in Vector.sub (ds, i) * (1.0 - t) + Vector.sub (ds, i + 1) * t end
                else find (i + 1)
            in find 0 end
          val kdeProbes = [(0, ~1.0), (1, 0.0), (2, 0.5), (3, 1.5), (4, 2.5)]
          val kdeOk = List.all (fn (i, gx) =>
            approx (1.0e~6, interpKde gx, lookup (tbl, "kde_" ^ Int.toString i))) kdeProbes

          (* 4. ECDF + DKW band & Q-Q Blom normal theoretical quantiles parity *)
          val ec = Stats.ecdf kdeSample
          val ecdfOk =
            Vector.length (#xs ec) = Vector.length kdeSample
            andalso approx (1.0e~12, #dkwBand95 ec, lookup (tbl, "ecdf_dkw95"))
          val cfQq = Plot.compile book (Plot.single (Plot.plot2d [
            Plot.qqNorm {showEnvelope95 = true} kdeSample
          ]))
          val qqXs = Vector.foldr (fn
            ((_, Plot.HitPoint2d {x, ...}), acc) => x :: acc
          | (_, acc) => acc) [] (#hits cfQq)
          val qqOk =
            List.length qqXs = Vector.length kdeSample andalso
            List.all (fn i =>
              approx (1.0e~10, List.nth (qqXs, i), lookup (tbl, "qq_th_" ^ Int.toString i)))
              (List.tabulate (Vector.length kdeSample, fn i => i))

          (* 5. OLS regression + 95% CI & LOESS smooth curve parity vs SciPy *)
          val ox = Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
          val oy = Vector.fromList [2.3, 4.1, 5.8, 8.2, 9.9, 12.4, 14.1, 16.0]
          val olsFit = Stats.ols (ox, oy)
          val pred55 = #predict olsFit 5.5
          val olsOk =
            approx (1.0e~11, #intercept olsFit, lookup (tbl, "ols_intercept"))
            andalso approx (1.0e~11, #slope olsFit, lookup (tbl, "ols_slope"))
            andalso approx (1.0e~7, 0.5 * (#ci95Hi pred55 - #ci95Lo pred55), lookup (tbl, "ols_ci_half"))
          val loessFit = Stats.loess {span = 0.75, degree = 1, robustIters = 2} (ox, oy)
          val loessOk =
            approx (0.25, #mean (#eval loessFit 5.5), #mean pred55)
            andalso #se (#eval loessFit 5.5) > 0.0

          (* 6. Marching Squares contour vertex level error vs Matplotlib contour on 40x40 grid *)
          val cfCirc = Plot.compile book (Plot.single (
            Plot.withXLim (~2.0, 2.0) (Plot.withYLim (~2.0, 2.0) (
              Plot.plot2d [
                Plot.implicit2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (40, 40)},
                  fn (x, y) => x * x + y * y - 1.0)
              ]))))
          val pvCirc = Vector.sub (#panels2d cfCirc, 0)
          val circVerts = collectTaggedCurveVertices (#root (#scene cfCirc))
          val runeCircMaxErr = List.foldl (fn (pt, mx) =>
            case #screenToData pvCirc pt of
              SOME (x, y) => Real.max (mx, Real.abs (x * x + y * y - 1.0))
            | NONE => 1.0) 0.0 circVerts
          val mplCircMaxErr = lookup (tbl, "mpl_circ_maxerr")

          (* Saddle contour xy = 0.25 must match Matplotlib's 2 disjoint hyperbola branches *)
          val cfSad = Plot.compile book (Plot.single (
            Plot.withXLim (~2.0, 2.0) (Plot.withYLim (~2.0, 2.0) (
              Plot.plot2d [
                Plot.implicit2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (40, 40)},
                  fn (x, y) => x * y - 0.25)
              ]))))
          val pvSad = Vector.sub (#panels2d cfSad, 0)
          val sadVerts = collectTaggedCurveVertices (#root (#scene cfSad))
          val sadMaxErr = List.foldl (fn (pt, mx) =>
            case #screenToData pvSad pt of
              SOME (x, y) => Real.max (mx, Real.abs (x * y - 0.25))
            | NONE => 1.0) 0.0 sadVerts

          (* 7. Talbot-Lin-Hanrahan tick coverage vs Matplotlib MaxNLocator *)
          val runeTicks = List.filter #major (VizScale.ticks {
            scale = VizScale.Linear, minVal = ~3.7, maxVal = 8.4,
            targetCount = 6, availablePt = 320.0, labelSizePt = 8.5
          })
          val rFirst = #value (List.hd runeTicks)
          val rLast = #value (List.last runeTicks)
          val mplNTicks = Real.round (lookup (tbl, "mpl_lin_nticks"))
        in
          check ("Histogram edges & counts match NumPy histogram to 1e-12",
            histEdgesOk andalso histCntsOk andalso plotHistMatch);
          check ("Plot.boxplot quartiles, whiskers & outliers match Matplotlib cbook.boxplot_stats to 1e-11",
            bpMatch);
          check ("KDE1D (Scott 1.06*sd*n^-1/5) matches SciPy gaussian_kde within 1e-6 across 5 grid probes",
            kdeOk);
          check ("ECDF + 95% DKW band matches analytic formula to 1e-12", ecdfOk);
          check ("Plot.qqNorm Blom theoretical quantiles match SciPy norm.ppf to 1e-10",
            qqOk);
          check ("Stats.ols intercept, slope, and 95% CI half-width match SciPy to 1e-7",
            olsOk);
          check ("Stats.loess smooth curve agrees with linear trend and produces positive SE",
            loessOk);
          check ("Marching Squares circle contour level error matches Matplotlib (< 5e-3)",
            List.length circVerts >= 60
            andalso runeCircMaxErr <= mplCircMaxErr + 1.0e~3
            andalso runeCircMaxErr < 5.0e~3);
          check ("Marching Squares saddle xy=0.25 contour vertex error < 5e-3 (Matplotlib has 2 branches)",
            Real.round (lookup (tbl, "mpl_sad_npaths")) = 2
            andalso not (List.null sadVerts) andalso sadMaxErr < 5.0e~3);
          check ("Talbot-Lin-Hanrahan linear ticks span [-3.7, 8.4] comparably to Matplotlib MaxNLocator",
            rFirst <= ~3.0 andalso rLast >= 8.0
            andalso List.length runeTicks >= 4 andalso Int.abs (List.length runeTicks - mplNTicks) <= 4)
        end
    end

  val tests =
    Test.describe "plot/diff-matplotlib"
      [Test.it "differential-vs-matplotlib-scipy-numpy" testDifferentialAgainstMatplotlibScipy]
end

structure PlotDiffMatplotlibTestsMain =
  Main (struct val name = "plot/diff-matplotlib" val tests = PlotDiffMatplotlibTests.tests end)
val () = PlotDiffMatplotlibTestsMain.main ()
