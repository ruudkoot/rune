(* libraries: test/unit unicode math/float stats/core *)
(* Live differential oracle suite cross-checking lib/math/float and lib/stats/core against NumPy 1.26.4
   and SciPy 1.11.4 across Complex, Special, Spline, Ode (RK45 + Rosenbrock23Stiff
   vs Radau), Dist (all 10 families), and Stats (all 9 Hyndman-Fan R1..R9
   quantiles, kde1d, ols, corPearson, corSpearman, covMatrix, corMatrix). *)
structure StatsCoreDiffScipyTests =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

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
    in
      tryNext ()
    end

  fun fmtReal (x : real) : string =
    let
      val s = Real.fmt (StringCvt.SCI (SOME 16)) x
    in
      String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun parseReal (s : string) : real =
    let
      val smlStr = String.translate (fn #"-" => "~" | c => String.str c) s
    in
      case Real.fromString smlStr of
        SOME v => v
      | NONE => Expect.fail ("failed to parse real from oracle: " ^ s)
    end

  fun approxRel (rel, absTol, got, refVal) =
    Real.isFinite got andalso Real.isFinite refVal
    andalso Real.abs (got - refVal) <= Real.max (absTol, rel * Real.max (Real.abs got, Real.abs refVal))

  fun runDiffOracle () =
    let
      val hasPy = isExec "/usr/bin/python3"
      val hasScipy =
        hasPy andalso
        OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import numpy, scipy.special, scipy.stats, scipy.integrate, scipy.interpolate' >/dev/null 2>&1")
    in
      if not hasScipy then
        check ("python3/numpy/scipy unavailable (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-math-diff"
          val pyPath = dir ^ "/oracle.py"
          val outPath = dir ^ "/results.tsv"

          val pySrc = String.concat [
            "import math, cmath\n",
            "import numpy as np\n",
            "import scipy.special as sp\n",
            "import scipy.stats as st\n",
            "import scipy.integrate as ig\n",
            "import scipy.interpolate as ip\n",
            "out = []\n",
            "def emit(k, v): out.append(f'{k}\\t{float(v):.17e}')\n",
            "# 1. Complex gamma & inverse trig\n",
            "for idx, z in enumerate([0.5+1.5j, 3.2-2.1j, -0.7+1.2j, -1.3+15.0j]):\n",
            "    g = sp.gamma(z)\n",
            "    emit(f'cgamma_re_{idx}', g.real); emit(f'cgamma_im_{idx}', g.imag)\n",
            "for idx, z in enumerate([2+0j, -2+0j, 0+2j, 0-2j, 1.3-0.7j]):\n",
            "    a = np.arcsin(z); c = np.arccos(z); t = np.arctan(z)\n",
            "    emit(f'casin_re_{idx}', a.real); emit(f'casin_im_{idx}', a.imag)\n",
            "    emit(f'cacos_re_{idx}', c.real); emit(f'cacos_im_{idx}', c.imag)\n",
            "    emit(f'catan_re_{idx}', t.real); emit(f'catan_im_{idx}', t.imag)\n",
            "# 2. Special functions\n",
            "for idx, x in enumerate([-5.5, -1.2, -0.3, 0.0, 0.45, 1.5, 4.2, 8.0]):\n",
            "    emit(f'erf_{idx}', sp.erf(x)); emit(f'erfc_{idx}', sp.erfc(x))\n",
            "for idx, y in enumerate([-0.999, -0.7, -0.1, 0.25, 0.85, 0.9999]):\n",
            "    emit(f'erfinv_{idx}', sp.erfinv(y))\n",
            "for idx, x in enumerate([0.25, 0.5, 1.7, 5.5, 12.3, -1.5, -2.3]):\n",
            "    emit(f'gamma_{idx}', sp.gamma(x)); emit(f'lgamma_{idx}', sp.gammaln(x))\n",
            "    emit(f'digamma_{idx}', sp.digamma(x))\n",
            "for idx, (a, b) in enumerate([(0.5, 0.5), (2.3, 4.7), (15.0, 25.0), (200.0, 350.0)]):\n",
            "    emit(f'lbeta_{idx}', sp.betaln(a, b))\n",
            "for idx, (a, x) in enumerate([(0.5, 0.2), (2.5, 1.5), (2.5, 6.0), (15.0, 12.0), (15.0, 22.0), (120.0, 125.0)]):\n",
            "    emit(f'gammainc_{idx}', sp.gammainc(a, x)); emit(f'gammaincc_{idx}', sp.gammaincc(a, x))\n",
            "for idx, (a, b, x) in enumerate([(0.5, 0.5, 0.25), (2.5, 5.0, 0.3), (2.5, 5.0, 0.8), (10.0, 4.0, 0.7), (0.3, 4.0, 0.05)]):\n",
            "    emit(f'betainc_{idx}', sp.betainc(a, b, x))\n",
            "for idx, (n, x) in enumerate([(0, 0.5), (0, 5.5), (0, 25.0), (0, 55.0), (1, 2.3), (1, 45.0), (3, 4.2), (7, 12.5), (-4, 6.0)]):\n",
            "    emit(f'bessel_{idx}', sp.jv(n, x))\n",
            "for idx, x in enumerate([-2.5, -0.3, 0.0, 0.5, 1.25, 3.0]):\n",
            "    emit(f'sinc_{idx}', sp.sinc(x))\n",
            "# 3. Splines\n",
            "sx = np.array([0.0, 0.7, 1.5, 2.8, 4.0, 5.5])\n",
            "sy = np.array([0.0, 0.8, 0.95, 0.2, -0.5, 0.6])\n",
            "qx = np.array([0.3, 1.1, 2.2, 3.4, 4.9])\n",
            "cs_nat = ip.CubicSpline(sx, sy, bc_type='natural')\n",
            "cs_nak = ip.CubicSpline(sx, sy, bc_type='not-a-knot')\n",
            "cs_clp = ip.CubicSpline(sx, sy, bc_type=((1, 0.5), (1, -0.25)))\n",
            "pc = ip.PchipInterpolator(sx, sy)\n",
            "ak = ip.Akima1DInterpolator(sx, sy)\n",
            "for idx, x in enumerate(qx):\n",
            "    emit(f'sp_nat_{idx}', cs_nat(x)); emit(f'sp_nak_{idx}', cs_nak(x))\n",
            "    emit(f'sp_clp_{idx}', cs_clp(x)); emit(f'sp_pchip_{idx}', pc(x)); emit(f'sp_akima_{idx}', ak(x))\n",
            "# 4. ODE: RK45 Lotka-Volterra & Radau Van der Pol mu=1000 + Robertson\n",
            "sol_lv = ig.solve_ivp(lambda t, y: [1.5*y[0]-1.0*y[0]*y[1], -3.0*y[1]+1.0*y[0]*y[1]], (0.0, 5.0), [2.0, 1.0], method='RK45', rtol=1e-10, atol=1e-13)\n",
            "emit('ode_lv_0', sol_lv.y[0, -1]); emit('ode_lv_1', sol_lv.y[1, -1])\n",
            "sol_vdp = ig.solve_ivp(lambda t, y: [y[1], 1000.0*(1.0-y[0]**2)*y[1]-y[0]], (0.0, 1500.0), [2.0, 0.0], method='Radau', rtol=1e-9, atol=1e-12)\n",
            "emit('ode_vdp_0', sol_vdp.y[0, -1]); emit('ode_vdp_1', sol_vdp.y[1, -1])\n",
            "sol_rob = ig.solve_ivp(lambda t, y: [-0.04*y[0]+1e4*y[1]*y[2], 0.04*y[0]-1e4*y[1]*y[2]-3e7*y[1]**2, 3e7*y[1]**2], (0.0, 1e4), [1.0, 0.0, 0.0], method='Radau', rtol=1e-10, atol=1e-13)\n",
            "emit('ode_rob_0', sol_rob.y[0, -1]); emit('ode_rob_1', sol_rob.y[1, -1]); emit('ode_rob_2', sol_rob.y[2, -1])\n",
            "# 5. All 10 Dist families\n",
            "dists = [\n",
            "    ('norm', st.norm(loc=2.5, scale=1.8), 1.9, 0.82),\n",
            "    ('unif', st.uniform(loc=-2.0, scale=7.0), 1.5, 0.35),\n",
            "    ('t', st.t(df=6.5), 1.4, 0.92),\n",
            "    ('chi2', st.chi2(df=7.0), 5.2, 0.78),\n",
            "    ('f', st.f(dfn=5.0, dfd=11.0), 1.8, 0.88),\n",
            "    ('expon', st.expon(scale=1.0/2.5), 0.7, 0.65),\n",
            "    ('gamma', st.gamma(a=3.5, scale=1.0/2.0), 2.1, 0.73),\n",
            "    ('beta', st.beta(a=2.3, b=4.7), 0.38, 0.62),\n",
            "    ('lognorm', st.lognorm(s=0.7, scale=math.exp(0.4)), 2.2, 0.81),\n",
            "    ('weibull', st.weibull_min(c=2.2, scale=3.5), 2.8, 0.77),\n",
            "]\n",
            "for name, d, x, p in dists:\n",
            "    emit(f'dist_{name}_pdf', d.pdf(x)); emit(f'dist_{name}_logpdf', d.logpdf(x))\n",
            "    emit(f'dist_{name}_cdf', d.cdf(x)); emit(f'dist_{name}_sf', d.sf(x))\n",
            "    emit(f'dist_{name}_q', d.ppf(p)); emit(f'dist_{name}_mean', d.mean()); emit(f'dist_{name}_var', d.var())\n",
            "# 6. Stats: R1..R9 quantiles, gaussian_kde, linregress, pearsonr, spearmanr, cov\n",
            "samp = np.array([3.5, 1.2, 7.8, 2.1, 9.4, 5.5, 4.0, 6.3, 8.1, 2.9])\n",
            "qmethods = ['inverted_cdf','averaged_inverted_cdf','closest_observation','interpolated_inverted_cdf','hazen','weibull','linear','median_unbiased','normal_unbiased']\n",
            "qps = [0.0, 0.15, 0.25, 0.5, 0.75, 0.9, 1.0]\n",
            "for mi, m in enumerate(qmethods):\n",
            "    for pi, p in enumerate(qps):\n",
            "        emit(f'q_{mi}_{pi}', np.quantile(samp, p, method=m))\n",
            "bw_fixed = 1.25\n",
            "kde = st.gaussian_kde(samp, bw_method=bw_fixed / np.std(samp, ddof=1))\n",
            "kgrid = np.linspace(0.0, 11.0, 12)\n",
            "kvals = kde(kgrid)\n",
            "for idx, kv in enumerate(kvals): emit(f'kde_{idx}', kv)\n",
            "ox = np.array([1.0, 2.5, 3.2, 4.8, 6.1, 7.4, 9.0, 10.5])\n",
            "oy = np.array([2.8, 5.9, 7.1, 10.6, 12.9, 15.8, 18.7, 22.1])\n",
            "lr = st.linregress(ox, oy)\n",
            "emit('ols_slope', lr.slope); emit('ols_intercept', lr.intercept)\n",
            "emit('ols_r2', lr.rvalue**2); emit('ols_se', lr.stderr); emit('ols_p', lr.pvalue)\n",
            "emit('cor_pearson', st.pearsonr(ox, oy)[0])\n",
            "tx = np.array([1.0, 2.0, 2.0, 4.0, 5.0, 5.0, 8.0])\n",
            "ty = np.array([3.0, 4.0, 6.0, 5.0, 9.0, 8.0, 12.0])\n",
            "emit('cor_spearman', st.spearmanr(tx, ty)[0])\n",
            "cm = np.cov(np.vstack([ox, oy]))\n",
            "emit('cov_00', cm[0, 0]); emit('cov_01', cm[0, 1]); emit('cov_11', cm[1, 1])\n",
            "crm = np.corrcoef(np.vstack([ox, oy]))\n",
            "emit('cor_00', crm[0, 0]); emit('cor_01', crm[0, 1]); emit('cor_11', crm[1, 1])\n",
            "with open('" ^ outPath ^ "', 'w') as f:\n",
            "    f.write('\\n'.join(out) + '\\n')\n"
          ]
          val () = writeText (pyPath, pySrc)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath)
          val () = check ("python3 oracle executed cleanly", OS.Process.isSuccess rc)
          val lines =
            List.filter (fn s => String.size s > 0)
                        (String.tokens (fn c => c = #"\n" orelse c = #"\r") (readText outPath))
          val table : (string * real) list =
            List.map (fn line =>
              case String.fields (fn c => c = #"\t") line of
                [k, v] => (k, parseReal v)
              | _ => Expect.fail ("malformed oracle line: " ^ line)) lines
          fun getRef key =
            case List.find (fn (k, _) => k = key) table of
              SOME (_, v) => v
            | NONE => Expect.fail ("missing oracle key: " ^ key)

          fun cmp (label, rel, absTol, got, key) =
            let val r = getRef key
            in
              check (label ^ " (got=" ^ fmtReal got ^ " ref=" ^ fmtReal r ^ ")",
                     approxRel (rel, absTol, got, r))
            end

          (* 1. Complex *)
          val cgPts = [
            Complex.rect (0.5, 1.5),
            Complex.rect (3.2, ~2.1),
            Complex.rect (~0.7, 1.2),
            Complex.rect (~1.3, 15.0)
          ]
          val () = List.app (fn (idx, z) =>
            let val g = Complex.gamma z
            in
              cmp ("Complex.gamma re " ^ Int.toString idx, 1.0e~12, 1.0e~14, #re g, "cgamma_re_" ^ Int.toString idx);
              cmp ("Complex.gamma im " ^ Int.toString idx, 1.0e~12, 1.0e~14, #im g, "cgamma_im_" ^ Int.toString idx)
            end) (ListPair.zip ([0, 1, 2, 3], cgPts))

          val ctPts = [
            Complex.rect (2.0, 0.0),
            Complex.rect (~2.0, 0.0),
            Complex.rect (0.0, 2.0),
            Complex.rect (0.0, ~2.0),
            Complex.rect (1.3, ~0.7)
          ]
          val () = List.app (fn (idx, z) =>
            let
              val a = Complex.asin z
              val c = Complex.acos z
              val t = Complex.atan z
              val s = Int.toString idx
            in
              cmp ("Complex.asin re " ^ s, 1.0e~13, 1.0e~14, #re a, "casin_re_" ^ s);
              cmp ("Complex.asin im " ^ s, 1.0e~13, 1.0e~14, #im a, "casin_im_" ^ s);
              cmp ("Complex.acos re " ^ s, 1.0e~13, 1.0e~14, #re c, "cacos_re_" ^ s);
              cmp ("Complex.acos im " ^ s, 1.0e~13, 1.0e~14, #im c, "cacos_im_" ^ s);
              cmp ("Complex.atan re " ^ s, 1.0e~13, 1.0e~14, #re t, "catan_re_" ^ s);
              cmp ("Complex.atan im " ^ s, 1.0e~13, 1.0e~14, #im t, "catan_im_" ^ s)
            end) (ListPair.zip ([0, 1, 2, 3, 4], ctPts))

          (* 2. Special *)
          val () = List.app (fn (idx, x) =>
            let val s = Int.toString idx
            in
              cmp ("Special.erf " ^ s, 1.0e~13, 1.0e~14, Special.erf x, "erf_" ^ s);
              cmp ("Special.erfc " ^ s, 1.0e~13, 1.0e~30, Special.erfc x, "erfc_" ^ s)
            end) (ListPair.zip ([0, 1, 2, 3, 4, 5, 6, 7], [~5.5, ~1.2, ~0.3, 0.0, 0.45, 1.5, 4.2, 8.0]))

          val () = List.app (fn (idx, y) =>
            cmp ("Special.erfinv " ^ Int.toString idx, 1.0e~13, 1.0e~14, Special.erfinv y, "erfinv_" ^ Int.toString idx))
            (ListPair.zip ([0, 1, 2, 3, 4, 5], [~0.999, ~0.7, ~0.1, 0.25, 0.85, 0.9999]))

          val () = List.app (fn (idx, x) =>
            let val s = Int.toString idx
            in
              cmp ("Special.gamma " ^ s, 1.0e~13, 1.0e~14, Special.gamma x, "gamma_" ^ s);
              cmp ("Special.lgamma " ^ s, 1.0e~13, 1.0e~14, Special.lgamma x, "lgamma_" ^ s);
              cmp ("Special.digamma " ^ s, 1.0e~13, 1.0e~14, Special.digamma x, "digamma_" ^ s)
            end) (ListPair.zip ([0, 1, 2, 3, 4, 5, 6], [0.25, 0.5, 1.7, 5.5, 12.3, ~1.5, ~2.3]))

          val () = List.app (fn (idx, (a, b)) =>
            cmp ("Special.lbeta " ^ Int.toString idx, 1.0e~13, 1.0e~14, Special.lbeta (a, b), "lbeta_" ^ Int.toString idx))
            (ListPair.zip ([0, 1, 2, 3], [(0.5, 0.5), (2.3, 4.7), (15.0, 25.0), (200.0, 350.0)]))

          val () = List.app (fn (idx, (a, x)) =>
            let val s = Int.toString idx
            in
              cmp ("Special.regGammaP " ^ s, 1.0e~13, 1.0e~14, Special.regGammaP (a, x), "gammainc_" ^ s);
              cmp ("Special.regGammaQ " ^ s, 1.0e~13, 1.0e~14, Special.regGammaQ (a, x), "gammaincc_" ^ s)
            end) (ListPair.zip ([0, 1, 2, 3, 4, 5], [(0.5, 0.2), (2.5, 1.5), (2.5, 6.0), (15.0, 12.0), (15.0, 22.0), (120.0, 125.0)]))

          val () = List.app (fn (idx, (a, b, x)) =>
            cmp ("Special.regBetaI " ^ Int.toString idx, 1.0e~13, 1.0e~14, Special.regBetaI (a, b, x), "betainc_" ^ Int.toString idx))
            (ListPair.zip ([0, 1, 2, 3, 4], [(0.5, 0.5, 0.25), (2.5, 5.0, 0.3), (2.5, 5.0, 0.8), (10.0, 4.0, 0.7), (0.3, 4.0, 0.05)]))

          val () = List.app (fn (idx, (n, x)) =>
            cmp ("Special.besselJn " ^ Int.toString idx, 1.0e~13, 1.0e~14, Special.besselJn (n, x), "bessel_" ^ Int.toString idx))
            (ListPair.zip ([0, 1, 2, 3, 4, 5, 6, 7, 8],
              [(0, 0.5), (0, 5.5), (0, 25.0), (0, 55.0), (1, 2.3), (1, 45.0), (3, 4.2), (7, 12.5), (~4, 6.0)]))

          val () = List.app (fn (idx, x) =>
            cmp ("Special.sincPi " ^ Int.toString idx, 1.0e~13, 1.0e~15, Special.sincPi x, "sinc_" ^ Int.toString idx))
            (ListPair.zip ([0, 1, 2, 3, 4, 5], [~2.5, ~0.3, 0.0, 0.5, 1.25, 3.0]))

          (* 3. Splines *)
          val sx = RealVector.fromList [0.0, 0.7, 1.5, 2.8, 4.0, 5.5]
          val sy = RealVector.fromList [0.0, 0.8, 0.95, 0.2, ~0.5, 0.6]
          val spNat = Spline.fit Spline.NaturalCubic (sx, sy)
          val spNak = Spline.fit Spline.NotAKnotCubic (sx, sy)
          val spClp = Spline.fit (Spline.ClampedCubic (0.5, ~0.25)) (sx, sy)
          val spPch = Spline.fit Spline.MonotonePchip (sx, sy)
          val spAkm = Spline.fit Spline.Akima (sx, sy)
          val () = List.app (fn (idx, x) =>
            let val s = Int.toString idx
            in
              cmp ("Spline.Natural " ^ s, 1.0e~13, 1.0e~14, Spline.eval (spNat, x), "sp_nat_" ^ s);
              cmp ("Spline.NotAKnot " ^ s, 1.0e~13, 1.0e~14, Spline.eval (spNak, x), "sp_nak_" ^ s);
              cmp ("Spline.Clamped " ^ s, 1.0e~13, 1.0e~14, Spline.eval (spClp, x), "sp_clp_" ^ s);
              cmp ("Spline.Pchip " ^ s, 1.0e~13, 1.0e~14, Spline.eval (spPch, x), "sp_pchip_" ^ s);
              cmp ("Spline.Akima " ^ s, 1.0e~13, 1.0e~14, Spline.eval (spAkm, x), "sp_akima_" ^ s)
            end) (ListPair.zip ([0, 1, 2, 3, 4], [0.3, 1.1, 2.2, 3.4, 4.9]))

          (* 4. ODE: RK45 & Rosenbrock23Stiff vs SciPy RK45 / Radau *)
          val solLv = Ode.solveIvp {
            method = Ode.DormandPrince45,
            rtol = 1.0e~8,
            atol = 1.0e~11,
            minStep = 1.0e~12,
            maxStep = NONE,
            initialStep = NONE,
            maxSteps = 50000
          } {
            rhs = fn (_, y) =>
              let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
              in RealVector.fromList [1.5 * y0 - y0 * y1, ~3.0 * y1 + y0 * y1] end,
            t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [2.0, 1.0]
          }
          val () = check ("Ode LV completed", #status solLv = Ode.Completed)
          val yLv = #eval solLv 5.0
          val () = cmp ("Ode LV y0", 1.0e~6, 1.0e~6, RealVector.sub (yLv, 0), "ode_lv_0")
          val () = cmp ("Ode LV y1", 1.0e~6, 1.0e~6, RealVector.sub (yLv, 1), "ode_lv_1")

          val solVdp = Ode.solveIvp {
            method = Ode.Rosenbrock23Stiff,
            rtol = 1.0e~5,
            atol = 1.0e~8,
            minStep = 1.0e~12,
            maxStep = NONE,
            initialStep = NONE,
            maxSteps = 20000
          } {
            rhs = fn (_, y) =>
              let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
              in RealVector.fromList [y1, 1000.0 * (1.0 - y0 * y0) * y1 - y0] end,
            t0 = 0.0, t1 = 1500.0, y0 = RealVector.fromList [2.0, 0.0]
          }
          val () = check ("Ode VdP completed", #status solVdp = Ode.Completed)
          val yVdp = #eval solVdp 1500.0
          val () = cmp ("Ode VdP y0 vs Radau", 1.0e~3, 1.0e~4, RealVector.sub (yVdp, 0), "ode_vdp_0")
          val () = cmp ("Ode VdP y1 vs Radau", 1.0e~3, 1.0e~5, RealVector.sub (yVdp, 1), "ode_vdp_1")

          val solRob = Ode.solveIvp {
            method = Ode.Rosenbrock23Stiff,
            rtol = 1.0e~6,
            atol = 1.0e~10,
            minStep = 1.0e~12,
            maxStep = NONE,
            initialStep = SOME 1.0e~5,
            maxSteps = 20000
          } {
            rhs = fn (_, y) =>
              let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1) val y2 = RealVector.sub (y, 2)
              in RealVector.fromList [
                ~0.04 * y0 + 1.0e4 * y1 * y2,
                0.04 * y0 - 1.0e4 * y1 * y2 - 3.0e7 * y1 * y1,
                3.0e7 * y1 * y1] end,
            t0 = 0.0, t1 = 1.0e4, y0 = RealVector.fromList [1.0, 0.0, 0.0]
          }
          val () = check ("Ode Robertson completed", #status solRob = Ode.Completed)
          val yRob = #eval solRob 1.0e4
          val () = cmp ("Ode Robertson y0 vs Radau", 1.0e~4, 1.0e~5, RealVector.sub (yRob, 0), "ode_rob_0")
          val () = cmp ("Ode Robertson y1 vs Radau", 1.0e~4, 1.0e~9, RealVector.sub (yRob, 1), "ode_rob_1")
          val () = cmp ("Ode Robertson y2 vs Radau", 1.0e~4, 1.0e~5, RealVector.sub (yRob, 2), "ode_rob_2")

          (* 5. All 10 Dist families vs scipy.stats *)
          val distCases = [
            ("norm", Dist.Normal {mu = 2.5, sigma = 1.8}, 1.9, 0.82),
            ("unif", Dist.Uniform {a = ~2.0, b = 5.0}, 1.5, 0.35),
            ("t", Dist.StudentT {df = 6.5}, 1.4, 0.92),
            ("chi2", Dist.ChiSquare {df = 7.0}, 5.2, 0.78),
            ("f", Dist.FisherF {df1 = 5.0, df2 = 11.0}, 1.8, 0.88),
            ("expon", Dist.Exponential {rate = 2.5}, 0.7, 0.65),
            ("gamma", Dist.GammaDist {shape = 3.5, rate = 2.0}, 2.1, 0.73),
            ("beta", Dist.BetaDist {alpha = 2.3, beta = 4.7}, 0.38, 0.62),
            ("lognorm", Dist.LogNormal {muLog = 0.4, sigmaLog = 0.7}, 2.2, 0.81),
            ("weibull", Dist.Weibull {shape = 2.2, scale = 3.5}, 2.8, 0.77)
          ]
          val () = List.app (fn (nm, d, x, p) =>
            (cmp ("Dist." ^ nm ^ " pdf", 1.0e~12, 1.0e~14, Dist.pdf d x, "dist_" ^ nm ^ "_pdf");
             cmp ("Dist." ^ nm ^ " logPdf", 1.0e~12, 1.0e~14, Dist.logPdf d x, "dist_" ^ nm ^ "_logpdf");
             cmp ("Dist." ^ nm ^ " cdf", 1.0e~12, 1.0e~14, Dist.cdf d x, "dist_" ^ nm ^ "_cdf");
             cmp ("Dist." ^ nm ^ " sf", 1.0e~12, 1.0e~14, Dist.sf d x, "dist_" ^ nm ^ "_sf");
             cmp ("Dist." ^ nm ^ " quantile",
                  if nm = "t" then 1.0e~10 else 1.0e~12, 1.0e~13, Dist.quantile d p, "dist_" ^ nm ^ "_q");
             check ("Dist." ^ nm ^ " cdf(quantile p) = p < 1e-14",
                    approxRel (1.0e~14, 1.0e~14, Dist.cdf d (Dist.quantile d p), p));
             cmp ("Dist." ^ nm ^ " mean", 1.0e~12, 1.0e~14, Option.valOf (Dist.mean d), "dist_" ^ nm ^ "_mean");
             cmp ("Dist." ^ nm ^ " var", 1.0e~12, 1.0e~14, Option.valOf (Dist.variance d), "dist_" ^ nm ^ "_var")))
            distCases

          (* 6. Stats: R1..R9 quantiles, kde1d, ols, corPearson, corSpearman, covMatrix *)
          val samp = Vector.fromList [3.5, 1.2, 7.8, 2.1, 9.4, 5.5, 4.0, 6.3, 8.1, 2.9]
          val qts = [Stats.R1, Stats.R2, Stats.R3, Stats.R4, Stats.R5, Stats.R6, Stats.R7, Stats.R8, Stats.R9]
          val qps = [0.0, 0.15, 0.25, 0.5, 0.75, 0.9, 1.0]
          val () = List.app (fn (mi, qt) =>
            List.app (fn (pi, p) =>
              cmp ("Stats.quantile R" ^ Int.toString (mi + 1) ^ " p=" ^ Real.toString p,
                   1.0e~13, 1.0e~14, Stats.quantile qt (samp, p),
                   "q_" ^ Int.toString mi ^ "_" ^ Int.toString pi))
              (ListPair.zip ([0, 1, 2, 3, 4, 5, 6], qps)))
            (ListPair.zip ([0, 1, 2, 3, 4, 5, 6, 7, 8], qts))

          val kde = Stats.kde1d {
            kernel = Stats.GaussianKernel,
            bandwidth = Stats.FixedBw 1.25,
            gridSize = 12,
            range = SOME (0.0, 11.0)
          } samp
          val () = List.app (fn idx =>
            cmp ("Stats.kde1d " ^ Int.toString idx, 1.0e~12, 1.0e~14,
                 Vector.sub (#densities kde, idx), "kde_" ^ Int.toString idx))
            (List.tabulate (12, fn i => i))

          val ox = Vector.fromList [1.0, 2.5, 3.2, 4.8, 6.1, 7.4, 9.0, 10.5]
          val oy = Vector.fromList [2.8, 5.9, 7.1, 10.6, 12.9, 15.8, 18.7, 22.1]
          val fit = Stats.ols (ox, oy)
          val () = cmp ("Stats.ols slope", 1.0e~12, 1.0e~14, #slope fit, "ols_slope")
          val () = cmp ("Stats.ols intercept", 1.0e~12, 1.0e~14, #intercept fit, "ols_intercept")
          val () = cmp ("Stats.ols rSquared", 1.0e~12, 1.0e~14, #rSquared fit, "ols_r2")
          val () = cmp ("Stats.ols slopeSe", 1.0e~12, 1.0e~14, #slopeSe fit, "ols_se")
          val () = cmp ("Stats.ols slopePValue", 1.0e~11, 1.0e~14, #slopePValue fit, "ols_p")
          val () = cmp ("Stats.corPearson", 1.0e~12, 1.0e~14, Stats.corPearson (ox, oy), "cor_pearson")

          val tx = Vector.fromList [1.0, 2.0, 2.0, 4.0, 5.0, 5.0, 8.0]
          val ty = Vector.fromList [3.0, 4.0, 6.0, 5.0, 9.0, 8.0, 12.0]
          val () = cmp ("Stats.corSpearman", 1.0e~12, 1.0e~14, Stats.corSpearman (tx, ty), "cor_spearman")

          val cm = Stats.covMatrix (Vector.fromList [ox, oy])
          val () = cmp ("Stats.covMatrix (0,0)", 1.0e~12, 1.0e~14, RealVector.sub (Vector.sub (cm, 0), 0), "cov_00")
          val () = cmp ("Stats.covMatrix (0,1)", 1.0e~12, 1.0e~14, RealVector.sub (Vector.sub (cm, 0), 1), "cov_01")
          val () = cmp ("Stats.covMatrix (1,1)", 1.0e~12, 1.0e~14, RealVector.sub (Vector.sub (cm, 1), 1), "cov_11")
          val crm = Stats.corMatrix (Vector.fromList [ox, oy])
          val () = cmp ("Stats.corMatrix (0,0)", 1.0e~12, 1.0e~14, RealVector.sub (Vector.sub (crm, 0), 0), "cor_00")
          val () = cmp ("Stats.corMatrix (0,1)", 1.0e~12, 1.0e~14, RealVector.sub (Vector.sub (crm, 0), 1), "cor_01")
          val () = cmp ("Stats.corMatrix (1,1)", 1.0e~12, 1.0e~14, RealVector.sub (Vector.sub (crm, 1), 1), "cor_11")
          val () = (OS.FileSys.remove pyPath handle OS.SysErr _ => ())
          val () = (OS.FileSys.remove outPath handle OS.SysErr _ => ())
          val () = (OS.FileSys.rmDir dir handle OS.SysErr _ => ())
        in
          ()
        end
    end

  val tests =
    Test.describe "stats/core/diff_scipy"
      [Test.it "scipy-numpy-live-differential" runDiffOracle]
end

structure StatsCoreDiffScipyTestsMain =
  Main (struct val name = "stats/core/diff_scipy" val tests = StatsCoreDiffScipyTests.tests end)
val () = StatsCoreDiffScipyTestsMain.main ()
