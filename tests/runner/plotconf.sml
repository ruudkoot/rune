(* Pure-SML Numerical Analysis, Statistical Computing, and 2D/3D Plotting
   Conformance Runner (docs/plans/lib/plot.md, M15). Cross-checks lib/math and
   lib/plot against installed NumPy 1.26, SciPy 1.11, Matplotlib 3.6, librsvg-2,
   MuPDF, and Ghostscript 10.02:
     1. Numerical core (Complex, Special, Spline, Ode stiff VdP/Robertson,
        Dist all 10 families, Stats R1..R9 quantiles, KDE, OLS/LOESS, NIST StRD)
     2. Plot algorithms (Talbot-Lin-Hanrahan ticks, histogram, boxplot, ECDF/QQ,
        Marching Squares level & saddle topology, adaptive pole splitting,
        Jobard-Lefer streamlines, Oklch complex domain coloring, Plot.compile &
        Plot.hitTestFigure data-coordinate round-trip, PlotStat faceting, 3D)
     3. End-to-end pure-native Plot.toDraw -> SvgDraw.fromDraw &
        PdfDraw.fromDrawBytes + Png/Tiff validation (SvgValidate, PdfValidate,
        librsvg-2, mutool, gs) *)
structure PlotConf : sig val run : string list -> unit end =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d

  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun writeBytesFile (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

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

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun fmtSci (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 4)) x)

  fun approxRel (rel : real, absTol : real, got : real, refVal : real) : bool =
    Real.isFinite got andalso Real.isFinite refVal
    andalso Real.abs (got - refVal) <= Real.max (absTol, rel * Real.max (Real.abs got, Real.abs refVal))

  fun approxAbs (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun runCmdCapture (cmd : string, outFile : string) : bool * string =
    let
      val ok = OS.Process.isSuccess (OS.Process.system (cmd ^ " > " ^ shQuote outFile ^ " 2>&1"))
      val out = (readTextFile outFile) handle IO.Io _ => ""
    in (ok, out) end

  (* ---- Result accumulator ---- *)

  type ctx = {
    oracleEnabled : bool,
    verbose : bool,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantSection (c : ctx, name : string) : bool =
    case #filter c of
      NONE => true
    | SOME f => String.isSubstring f name

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS plotconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ section ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL plotconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, section : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP plotconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  (* ---- Scene geometry inspection helpers ---- *)

  fun collectCurveSegments (n : Draw.node) : (G2.point * G2.point) list =
    case n of
      Draw.Stroke {contours, ...} =>
        List.concat (List.map (List.mapPartial (fn G2.SegLine (a, b) => SOME (a, b) | _ => NONE)) contours)
    | Draw.Tagged {child, ...} => collectCurveSegments child
    | Draw.Group ns => List.concat (List.map collectCurveSegments ns)
    | Draw.Transform (_, ch) => collectCurveSegments ch
    | Draw.Clip {child, ...} => collectCurveSegments child
    | Draw.Opacity (_, ch) => collectCurveSegments ch
    | _ => []

  fun collectTaggedCurveSegs (n : Draw.node) : (G2.point * G2.point) list =
    case n of
      Draw.Tagged {role = "curve2d", child, ...} => collectCurveSegments child
    | Draw.Tagged {child, ...} => collectTaggedCurveSegs child
    | Draw.Group ns => List.concat (List.map collectTaggedCurveSegs ns)
    | Draw.Transform (_, ch) => collectTaggedCurveSegs ch
    | Draw.Clip {child, ...} => collectTaggedCurveSegs child
    | Draw.Opacity (_, ch) => collectTaggedCurveSegs ch
    | _ => []

  fun findFirstRaster (n : Draw.node) : Image.t option =
    case n of
      Draw.Raster {image, ...} => SOME image
    | Draw.Tagged {child, ...} => findFirstRaster child
    | Draw.Group ns =>
        let
          fun go [] = NONE
            | go (x :: xs) = (case findFirstRaster x of SOME im => SOME im | NONE => go xs)
        in go ns end
    | Draw.Transform (_, ch) => findFirstRaster ch
    | Draw.Clip {child, ...} => findFirstRaster child
    | Draw.Opacity (_, ch) => findFirstRaster ch
    | _ => NONE

  (* ---- Section 1: NIST StRD Certified Accuracy Benchmarks (offline pure-SML) ---- *)

  fun runNistStrdChecks (c : ctx) : unit =
    if not (wantSection (c, "nist")) andalso not (wantSection (c, "math")) then ()
    else
      let
        (* Norris linear regression *)
        val nYs = Vector.fromList [
          0.1, 338.8, 118.1, 888.0, 9.2, 228.1, 668.5, 998.5, 449.1, 778.9,
          559.2, 0.3, 0.1, 778.1, 668.8, 339.3, 448.9, 10.8, 557.7, 228.3,
          998.0, 888.8, 119.6, 0.3, 0.6, 557.6, 339.3, 888.0, 998.5, 778.9,
          10.2, 117.6, 228.9, 668.4, 449.2, 0.2
        ]
        val nXs = Vector.fromList [
          0.2, 337.4, 118.2, 884.6, 10.1, 226.5, 666.3, 996.3, 448.6, 777.0,
          558.2, 0.4, 0.6, 775.5, 666.9, 338.0, 447.5, 11.6, 556.0, 228.1,
          995.8, 887.6, 120.2, 0.3, 0.3, 556.8, 339.1, 887.2, 999.0, 779.0,
          11.1, 118.3, 229.2, 669.1, 448.9, 0.5
        ]
        val nFit = Stats.ols (nXs, nYs)
        val norrisOk =
          #df nFit = 34
          andalso approxRel (1.0e~11, 0.0, #intercept nFit, ~0.262323073774029)
          andalso approxRel (1.0e~13, 0.0, #slope nFit, 1.00211681802045)
          andalso approxRel (1.0e~12, 0.0, #residualSe nFit, 0.884796396144373)
          andalso approxRel (1.0e~13, 0.0, #rSquared nFit, 0.999993745883712)

        (* Pontius quadratic regression *)
        val pYs = Vector.fromList [
          0.11019, 0.21956, 0.32949, 0.43899, 0.54803, 0.65694, 0.76562, 0.87487, 0.98292, 1.09146,
          1.20001, 1.30822, 1.41599, 1.52399, 1.63194, 1.73947, 1.84646, 1.95392, 2.06128, 2.16844,
          0.11052, 0.22018, 0.32939, 0.43886, 0.54798, 0.65739, 0.76596, 0.87474, 0.98300, 1.09150,
          1.20004, 1.30818, 1.41613, 1.52408, 1.63159, 1.73965, 1.84696, 1.95445, 2.06177, 2.16829
        ]
        val pXs = Vector.fromList [
          150000.0, 300000.0, 450000.0, 600000.0, 750000.0, 900000.0, 1050000.0, 1200000.0, 1350000.0, 1500000.0,
          1650000.0, 1800000.0, 1950000.0, 2100000.0, 2250000.0, 2400000.0, 2550000.0, 2700000.0, 2850000.0, 3000000.0,
          150000.0, 300000.0, 450000.0, 600000.0, 750000.0, 900000.0, 1050000.0, 1200000.0, 1350000.0, 1500000.0,
          1650000.0, 1800000.0, 1950000.0, 2100000.0, 2250000.0, 2400000.0, 2550000.0, 2700000.0, 2850000.0, 3000000.0
        ]
        val pFit = Stats.polyFit 2 (pXs, pYs)
        val pcs = #coeffs pFit
        val pontiusOk =
          approxRel (1.0e~10, 0.0, Vector.sub (pcs, 0), 6.73565789473684e~4)
          andalso approxRel (1.0e~11, 0.0, Vector.sub (pcs, 1), 7.32059160401003e~7)
          andalso approxRel (1.0e~10, 0.0, Vector.sub (pcs, 2), ~3.16081871345029e~15)
          andalso approxRel (1.0e~11, 0.0, #residualSe pFit, 2.05177424076185e~4)

        (* Wampler1 & Wampler4 degree-5 *)
        val wXs = Vector.tabulate (21, Real.fromInt)
        val wDelta = Vector.fromList [
          759.0, ~2048.0, 2048.0, ~2048.0, 2523.0, ~2048.0, 2048.0,
          ~2048.0, 1838.0, ~2048.0, 2048.0, ~2048.0, 1838.0, ~2048.0,
          2048.0, ~2048.0, 2523.0, ~2048.0, 2048.0, ~2048.0, 759.0
        ]
        fun poly1 x = 1.0 + x * (1.0 + x * (1.0 + x * (1.0 + x * (1.0 + x))))
        val yW1 = Vector.map poly1 wXs
        val yW4 = Vector.tabulate (21, fn i => Vector.sub (yW1, i) + 100.0 * Vector.sub (wDelta, i))
        val fW1 = Stats.polyFit 5 (wXs, yW1)
        val fW4 = Stats.polyFit 5 (wXs, yW4)
        val sBase = Math.sqrt (83554268.0 / 15.0)
        val wamplerOk =
          List.all (fn k => approxRel (1.0e~9, 1.0e~9, Vector.sub (#coeffs fW1, k), 1.0)) [0, 1, 2, 3, 4, 5]
          andalso List.all (fn k => approxRel (1.0e~7, 0.0, Vector.sub (#coeffs fW4, k), 1.0)) [0, 1, 2, 3, 4, 5]
          andalso approxRel (1.0e~12, 0.0, #residualSe fW4, 100.0 * sBase)

        (* Filip-scale degree-10 ill-conditioned regression on [-8.7, -3.1] *)
        val cTrue = Vector.fromList [
          0.85, ~0.12, 0.035, ~0.006, 0.0008, ~8.0e~5,
          6.0e~6, ~3.5e~7, 1.5e~8, ~4.0e~10, 5.0e~12
        ]
        fun evalP x =
          let fun lp (k, a) = if k < 0 then a else lp (k - 1, a * x + Vector.sub (cTrue, k))
          in lp (10, 0.0) end
        val theta = Vector.tabulate (82, fn i => (Real.fromInt (2 * i + 1) * Math.pi) / 164.0)
        val fXs = Vector.tabulate (82, fn i => ~5.9 + 2.8 * Math.cos (Vector.sub (theta, i)))
        val fYs = Vector.tabulate (82, fn i => evalP (Vector.sub (fXs, i)) + 0.004 * Math.cos (11.0 * Vector.sub (theta, i)))
        val fFit = Stats.polyFit 10 (fXs, fYs)
        val sCert = Math.sqrt ((0.004 * 0.004 * 41.0) / 71.0)
        val filipOk = approxRel (1.0e~11, 0.0, #residualSe fFit, sCert) andalso #rSquared fFit > 0.9999
      in
        recordBool (c, "math/nist-strd", norrisOk andalso pontiusOk andalso wamplerOk andalso filipOk,
          "NIST StRD Norris, Pontius, Wampler1/4, and Filip-scale deg10 certified accuracy")
      end

  (* ---- Section 2: Batched NumPy + SciPy + Matplotlib Live Differential Oracle ---- *)

  fun runNumpyScipyMatplotlibOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "math")) andalso not (wantSection (c, "plot"))
       andalso not (wantSection (c, "scipy")) andalso not (wantSection (c, "matplotlib")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "scipy-matplotlib", "skipped (--no-oracle)")
    else
      withTempDir "plotconf-py" (fn dir =>
        let
          val mplDir = joinPath (dir, "mplcfg")
          val () = OS.FileSys.mkDir mplDir handle OS.SysErr _ => ()
          val hasStack =
            isExec "/usr/bin/python3" andalso
            OS.Process.isSuccess (OS.Process.system (
              "/usr/bin/python3 -c 'import importlib.util as u, sys; sys.exit(0 if all(u.find_spec(m) for m in [\"numpy\",\"scipy\",\"matplotlib\",\"contourpy\"]) else 1)' >/dev/null 2>&1"))
        in
          if not hasStack then
            recordSkip (c, "scipy-matplotlib", "python3 with numpy/scipy/matplotlib/contourpy unavailable")
          else
            let
              val pyPath = joinPath (dir, "oracle.py")
              val outPath = joinPath (dir, "results.tsv")
              val pySrc = String.concatWith "\n" [
                "import math, sys",
                "import numpy as np",
                "import scipy.special as sp",
                "import scipy.stats as st",
                "import scipy.integrate as ig",
                "import scipy.interpolate as ip",
                "import matplotlib.cbook as cbook",
                "import matplotlib.ticker as ticker",
                "import contourpy",
                "out = []",
                "def emit(k, v): out.append(f'{k}\\t{float(v):.17e}')",
                "# 1. Complex",
                "for idx, z in enumerate([0.5+1.5j, 3.2-2.1j, -0.7+1.2j, -1.3+15.0j]):",
                "    g = sp.gamma(z)",
                "    emit(f'cgamma_re_{idx}', g.real); emit(f'cgamma_im_{idx}', g.imag)",
                "for idx, z in enumerate([2+0j, -2+0j, 0+2j, 0-2j, 1.3-0.7j]):",
                "    a = np.arcsin(z); c = np.arccos(z); t = np.arctan(z)",
                "    emit(f'casin_re_{idx}', a.real); emit(f'casin_im_{idx}', a.imag)",
                "    emit(f'cacos_re_{idx}', c.real); emit(f'cacos_im_{idx}', c.imag)",
                "    emit(f'catan_re_{idx}', t.real); emit(f'catan_im_{idx}', t.imag)",
                "# 2. Special",
                "for idx, x in enumerate([-5.5, -1.2, -0.3, 0.0, 0.45, 1.5, 4.2, 8.0]):",
                "    emit(f'erf_{idx}', sp.erf(x)); emit(f'erfc_{idx}', sp.erfc(x))",
                "for idx, y in enumerate([-0.999, -0.7, -0.1, 0.25, 0.85, 0.9999]):",
                "    emit(f'erfinv_{idx}', sp.erfinv(y))",
                "for idx, x in enumerate([0.25, 0.5, 1.7, 5.5, 12.3, -1.5, -2.3]):",
                "    emit(f'gamma_{idx}', sp.gamma(x)); emit(f'lgamma_{idx}', sp.gammaln(x)); emit(f'digamma_{idx}', sp.digamma(x))",
                "for idx, (a, b) in enumerate([(0.5, 0.5), (2.3, 4.7), (15.0, 25.0), (200.0, 350.0)]):",
                "    emit(f'lbeta_{idx}', sp.betaln(a, b))",
                "for idx, (a, x) in enumerate([(0.5, 0.2), (2.5, 1.5), (2.5, 6.0), (15.0, 12.0), (15.0, 22.0), (120.0, 125.0)]):",
                "    emit(f'gammainc_{idx}', sp.gammainc(a, x)); emit(f'gammaincc_{idx}', sp.gammaincc(a, x))",
                "for idx, (a, b, x) in enumerate([(0.5, 0.5, 0.25), (2.5, 5.0, 0.3), (2.5, 5.0, 0.8), (10.0, 4.0, 0.7), (0.3, 4.0, 0.05)]):",
                "    emit(f'betainc_{idx}', sp.betainc(a, b, x))",
                "for idx, (n, x) in enumerate([(0, 0.5), (0, 5.5), (0, 25.0), (0, 55.0), (1, 2.3), (1, 45.0), (3, 4.2), (7, 12.5), (-4, 6.0)]):",
                "    emit(f'bessel_{idx}', sp.jv(n, x))",
                "for idx, x in enumerate([-2.5, -0.3, 0.0, 0.5, 1.25, 3.0]):",
                "    emit(f'sinc_{idx}', sp.sinc(x))",
                "# 3. Splines",
                "sx = np.array([0.0, 0.7, 1.5, 2.8, 4.0, 5.5])",
                "sy = np.array([0.0, 0.8, 0.95, 0.2, -0.5, 0.6])",
                "qx = np.array([0.3, 1.1, 2.2, 3.4, 4.9])",
                "cs_nat = ip.CubicSpline(sx, sy, bc_type='natural')",
                "cs_nak = ip.CubicSpline(sx, sy, bc_type='not-a-knot')",
                "cs_clp = ip.CubicSpline(sx, sy, bc_type=((1, 0.5), (1, -0.25)))",
                "pc = ip.PchipInterpolator(sx, sy)",
                "ak = ip.Akima1DInterpolator(sx, sy)",
                "for idx, x in enumerate(qx):",
                "    emit(f'sp_nat_{idx}', cs_nat(x)); emit(f'sp_nak_{idx}', cs_nak(x))",
                "    emit(f'sp_clp_{idx}', cs_clp(x)); emit(f'sp_pchip_{idx}', pc(x)); emit(f'sp_akima_{idx}', ak(x))",
                "# 4. ODEs (RK45 LV, Radau Van der Pol mu=1000 & Robertson)",
                "sol_lv = ig.solve_ivp(lambda t, y: [1.5*y[0]-y[0]*y[1], -3.0*y[1]+y[0]*y[1]], (0.0, 5.0), [2.0, 1.0], method='RK45', rtol=1e-10, atol=1e-13)",
                "emit('ode_lv_0', sol_lv.y[0, -1]); emit('ode_lv_1', sol_lv.y[1, -1])",
                "sol_vdp = ig.solve_ivp(lambda t, y: [y[1], 1000.0*(1.0-y[0]**2)*y[1]-y[0]], (0.0, 1500.0), [2.0, 0.0], method='Radau', rtol=1e-9, atol=1e-12)",
                "emit('ode_vdp_0', sol_vdp.y[0, -1]); emit('ode_vdp_1', sol_vdp.y[1, -1])",
                "sol_rob = ig.solve_ivp(lambda t, y: [-0.04*y[0]+1e4*y[1]*y[2], 0.04*y[0]-1e4*y[1]*y[2]-3e7*y[1]**2, 3e7*y[1]**2], (0.0, 1e4), [1.0, 0.0, 0.0], method='Radau', rtol=1e-10, atol=1e-13)",
                "emit('ode_rob_0', sol_rob.y[0, -1]); emit('ode_rob_1', sol_rob.y[1, -1]); emit('ode_rob_2', sol_rob.y[2, -1])",
                "# 5. All 10 Dist families",
                "dists = [",
                "    ('norm', st.norm(loc=2.5, scale=1.8), 1.9, 0.82),",
                "    ('unif', st.uniform(loc=-2.0, scale=7.0), 1.5, 0.35),",
                "    ('t', st.t(df=6.5), 1.4, 0.92),",
                "    ('chi2', st.chi2(df=7.0), 5.2, 0.78),",
                "    ('f', st.f(dfn=5.0, dfd=11.0), 1.8, 0.88),",
                "    ('expon', st.expon(scale=1.0/2.5), 0.7, 0.65),",
                "    ('gamma', st.gamma(a=3.5, scale=1.0/2.0), 2.1, 0.73),",
                "    ('beta', st.beta(a=2.3, b=4.7), 0.38, 0.62),",
                "    ('lognorm', st.lognorm(s=0.7, scale=math.exp(0.4)), 2.2, 0.81),",
                "    ('weibull', st.weibull_min(c=2.2, scale=3.5), 2.8, 0.77),",
                "]",
                "for name, d, x, p in dists:",
                "    emit(f'dist_{name}_pdf', d.pdf(x)); emit(f'dist_{name}_logpdf', d.logpdf(x))",
                "    emit(f'dist_{name}_cdf', d.cdf(x)); emit(f'dist_{name}_sf', d.sf(x))",
                "    emit(f'dist_{name}_q', d.ppf(p)); emit(f'dist_{name}_mean', d.mean()); emit(f'dist_{name}_var', d.var())",
                "# 6. Stats: R1..R9 quantiles, KDE, OLS+CI, Pearson/Spearman/Cov",
                "samp = np.array([3.5, 1.2, 7.8, 2.1, 9.4, 5.5, 4.0, 6.3, 8.1, 2.9])",
                "qmethods = ['inverted_cdf','averaged_inverted_cdf','closest_observation','interpolated_inverted_cdf','hazen','weibull','linear','median_unbiased','normal_unbiased']",
                "qps = [0.0, 0.15, 0.25, 0.5, 0.75, 0.9, 1.0]",
                "for mi, m in enumerate(qmethods):",
                "    for pi, p in enumerate(qps): emit(f'q_{mi}_{pi}', np.quantile(samp, p, method=m))",
                "kde_f = st.gaussian_kde(samp, bw_method=1.25 / np.std(samp, ddof=1))",
                "for idx, kv in enumerate(kde_f(np.linspace(0.0, 11.0, 12))): emit(f'kde_{idx}', kv)",
                "ox = np.array([1.0, 2.5, 3.2, 4.8, 6.1, 7.4, 9.0, 10.5])",
                "oy = np.array([2.8, 5.9, 7.1, 10.6, 12.9, 15.8, 18.7, 22.1])",
                "lr = st.linregress(ox, oy)",
                "emit('ols_slope', lr.slope); emit('ols_intercept', lr.intercept)",
                "emit('ols_r2', lr.rvalue**2); emit('ols_se', lr.stderr); emit('ols_p', lr.pvalue)",
                "yhat = lr.intercept + lr.slope * ox",
                "s2 = np.sum((oy - yhat)**2) / (len(ox) - 2)",
                "t975 = st.t.ppf(0.975, len(ox) - 2)",
                "se_m = math.sqrt(s2 * (1.0/len(ox) + (5.5 - np.mean(ox))**2 / np.sum((ox - np.mean(ox))**2)))",
                "emit('ols_ci_half', t975 * se_m)",
                "emit('cor_pearson', st.pearsonr(ox, oy)[0])",
                "tx = np.array([1.0, 2.0, 2.0, 4.0, 5.0, 5.0, 8.0]); ty = np.array([3.0, 4.0, 6.0, 5.0, 9.0, 8.0, 12.0])",
                "emit('cor_spearman', st.spearmanr(tx, ty)[0])",
                "cm = np.cov(np.vstack([ox, oy]))",
                "emit('cov_00', cm[0,0]); emit('cov_01', cm[0,1]); emit('cov_11', cm[1,1])",
                "# 7. Plot algorithms vs NumPy/SciPy/Matplotlib (contourpy mpl2014 backend)",
                "pdata = np.array([-2.1, -1.3, -0.8, -0.4, 0.0, 0.2, 0.5, 0.9, 1.1, 1.4, 1.8, 2.3, 2.9, 3.5, 4.1, 11.5])",
                "hcnts, hedges = np.histogram(pdata, bins=5)",
                "for i, e in enumerate(hedges): emit(f'hist_edge_{i}', e)",
                "for i, cn in enumerate(hcnts): emit(f'hist_cnt_{i}', cn)",
                "bp = cbook.boxplot_stats(pdata)[0]",
                "emit('bp_q1', bp['q1']); emit('bp_med', bp['med']); emit('bp_q3', bp['q3'])",
                "emit('bp_whislo', bp['whislo']); emit('bp_whishi', bp['whishi']); emit('bp_nfly', len(bp['fliers']))",
                "if len(bp['fliers']) > 0: emit('bp_fly0', bp['fliers'][0])",
                "ksamp = np.array([-1.5, -0.9, -0.4, 0.1, 0.3, 0.8, 1.2, 1.7, 2.1, 2.6])",
                "for i in range(len(ksamp)): emit(f'qq_th_{i}', st.norm.ppf((i + 1 - 0.375) / (len(ksamp) + 0.25)))",
                "emit('ecdf_dkw95', math.sqrt(math.log(2.0 / 0.05) / (2.0 * len(ksamp))))",
                "gx = np.linspace(-2.0, 2.0, 41); gy = np.linspace(-2.0, 2.0, 41)",
                "XX, YY = np.meshgrid(gx, gy)",
                "cg_circ = contourpy.contour_generator(x=XX, y=YY, z=XX**2 + YY**2 - 1.0, name='mpl2014')",
                "vc = np.vstack(cg_circ.lines(0.0)[0])",
                "emit('mpl_circ_maxerr', np.max(np.abs(vc[:,0]**2 + vc[:,1]**2 - 1.0)))",
                "cg_sad = contourpy.contour_generator(x=XX, y=YY, z=XX * YY, name='mpl2014')",
                "emit('mpl_sad_npaths', len(cg_sad.lines(0.25)[0]))",
                "t_lin = ticker.MaxNLocator(nbins=6).tick_values(-3.7, 8.4)",
                "emit('mpl_lin_nticks', len(t_lin))",
                "open(sys.argv[1], 'w').write('\\n'.join(out) + '\\n')",
                ""
              ]
              val () = writeTextFile (pyPath, pySrc)
              val rc = OS.Process.system (
                "MPLCONFIGDIR=" ^ shQuote mplDir ^ " /usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
            in
              if not (OS.Process.isSuccess rc andalso isReadable outPath) then
                recordFail (c, "scipy-matplotlib", "python3 NumPy/SciPy/Matplotlib oracle script failed")
              else
                let
                  val lines =
                    List.filter (fn s => String.size (trim s) > 0)
                      (String.fields (fn ch => ch = #"\n") (readTextFile outPath))
                  val tbl =
                    List.mapPartial (fn ln =>
                      case String.fields (fn ch => ch = #"\t") ln of
                        [k, v] => (case parseReal v of SOME r => SOME (k, r) | NONE => NONE)
                      | _ => NONE) lines
                  fun getRef key =
                    case List.find (fn (k, _) => k = key) tbl of
                      SOME (_, v) => v
                    | NONE => 0.0 / 0.0

                  (* 2a. Complex vs SciPy/NumPy + overflow-safe div + Borwein zeta *)
                  val cpxOk =
                    List.all (fn (idx, z) =>
                      let val g = Complex.gamma z val s = Int.toString idx
                      in approxRel (1.0e~12, 1.0e~14, #re g, getRef ("cgamma_re_" ^ s))
                         andalso approxRel (1.0e~12, 1.0e~14, #im g, getRef ("cgamma_im_" ^ s)) end)
                      [(0, Complex.rect (0.5, 1.5)), (1, Complex.rect (3.2, ~2.1)),
                       (2, Complex.rect (~0.7, 1.2)), (3, Complex.rect (~1.3, 15.0))]
                    andalso List.all (fn (idx, z) =>
                      let val a = Complex.asin z; val cc = Complex.acos z; val t = Complex.atan z; val s = Int.toString idx
                      in approxRel (1.0e~13, 1.0e~14, #re a, getRef ("casin_re_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, #im a, getRef ("casin_im_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, #re cc, getRef ("cacos_re_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, #im cc, getRef ("cacos_im_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, #re t, getRef ("catan_re_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, #im t, getRef ("catan_im_" ^ s)) end)
                      [(0, Complex.rect (2.0, 0.0)), (1, Complex.rect (~2.0, 0.0)),
                       (2, Complex.rect (0.0, 2.0)), (3, Complex.rect (0.0, ~2.0)),
                       (4, Complex.rect (1.3, ~0.7))]
                    andalso approxAbs (1.0e~12, #re (Complex.div (Complex.rect (3.0e200, 4.0e200), Complex.rect (1.0e200, 2.0e200))), 2.2)
                    andalso approxAbs (1.0e~13, #re (Complex.zeta (Complex.fromReal 2.0)), Math.pi * Math.pi / 6.0)
                    andalso approxAbs (1.0e~12, #re (Complex.zeta (Complex.fromReal ~1.0)), ~1.0 / 12.0)
                  val () = recordBool (c, "math/complex-vs-scipy", cpxOk,
                    "Complex.gamma, asin/acos/atan branch cuts (<1e-12), 1e200 div, Borwein zeta(2) & zeta(-1)")

                  (* 2b. Special functions vs scipy.special *)
                  val specOk =
                    List.all (fn (i, x) =>
                      let val s = Int.toString i
                      in approxRel (1.0e~13, 1.0e~14, Special.erf x, getRef ("erf_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~30, Special.erfc x, getRef ("erfc_" ^ s)) end)
                      (ListPair.zip ([0,1,2,3,4,5,6,7], [~5.5, ~1.2, ~0.3, 0.0, 0.45, 1.5, 4.2, 8.0]))
                    andalso List.all (fn (i, y) =>
                      approxRel (1.0e~13, 1.0e~14, Special.erfinv y, getRef ("erfinv_" ^ Int.toString i)))
                      (ListPair.zip ([0,1,2,3,4,5], [~0.999, ~0.7, ~0.1, 0.25, 0.85, 0.9999]))
                    andalso List.all (fn (i, x) =>
                      let val s = Int.toString i
                      in approxRel (1.0e~13, 1.0e~14, Special.gamma x, getRef ("gamma_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Special.lgamma x, getRef ("lgamma_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Special.digamma x, getRef ("digamma_" ^ s)) end)
                      (ListPair.zip ([0,1,2,3,4,5,6], [0.25, 0.5, 1.7, 5.5, 12.3, ~1.5, ~2.3]))
                    andalso List.all (fn (i, (a, b)) =>
                      approxRel (1.0e~13, 1.0e~14, Special.lbeta (a, b), getRef ("lbeta_" ^ Int.toString i)))
                      (ListPair.zip ([0,1,2,3], [(0.5,0.5), (2.3,4.7), (15.0,25.0), (200.0,350.0)]))
                    andalso List.all (fn (i, (a, x)) =>
                      let val s = Int.toString i
                      in approxRel (1.0e~13, 1.0e~14, Special.regGammaP (a, x), getRef ("gammainc_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Special.regGammaQ (a, x), getRef ("gammaincc_" ^ s)) end)
                      (ListPair.zip ([0,1,2,3,4,5], [(0.5,0.2),(2.5,1.5),(2.5,6.0),(15.0,12.0),(15.0,22.0),(120.0,125.0)]))
                    andalso List.all (fn (i, (a, b, x)) =>
                      approxRel (1.0e~13, 1.0e~14, Special.regBetaI (a, b, x), getRef ("betainc_" ^ Int.toString i)))
                      (ListPair.zip ([0,1,2,3,4], [(0.5,0.5,0.25),(2.5,5.0,0.3),(2.5,5.0,0.8),(10.0,4.0,0.7),(0.3,4.0,0.05)]))
                    andalso List.all (fn (i, (n, x)) =>
                      approxRel (1.0e~13, 1.0e~14, Special.besselJn (n, x), getRef ("bessel_" ^ Int.toString i)))
                      (ListPair.zip ([0,1,2,3,4,5,6,7,8], [(0,0.5),(0,5.5),(0,25.0),(0,55.0),(1,2.3),(1,45.0),(3,4.2),(7,12.5),(~4,6.0)]))
                    andalso List.all (fn (i, x) =>
                      approxRel (1.0e~13, 1.0e~15, Special.sincPi x, getRef ("sinc_" ^ Int.toString i)))
                      (ListPair.zip ([0,1,2,3,4,5], [~2.5, ~0.3, 0.0, 0.5, 1.25, 3.0]))
                  val () = recordBool (c, "math/special-vs-scipy", specOk,
                    "Special erf/erfc/erfinv/gamma/lgamma/digamma/lbeta/regGamma/regBeta/besselJn/sinc (<1e-13)")

                  (* 2c. Splines vs scipy.interpolate *)
                  val sx = Vector.fromList [0.0, 0.7, 1.5, 2.8, 4.0, 5.5]
                  val sy = Vector.fromList [0.0, 0.8, 0.95, 0.2, ~0.5, 0.6]
                  val spNat = Spline.fit Spline.NaturalCubic (sx, sy)
                  val spNak = Spline.fit Spline.NotAKnotCubic (sx, sy)
                  val spClp = Spline.fit (Spline.ClampedCubic (0.5, ~0.25)) (sx, sy)
                  val spPch = Spline.fit Spline.MonotonePchip (sx, sy)
                  val spAkm = Spline.fit Spline.Akima (sx, sy)
                  val splOk =
                    List.all (fn (i, x) =>
                      let val s = Int.toString i
                      in approxRel (1.0e~13, 1.0e~14, Spline.eval (spNat, x), getRef ("sp_nat_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Spline.eval (spNak, x), getRef ("sp_nak_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Spline.eval (spClp, x), getRef ("sp_clp_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Spline.eval (spPch, x), getRef ("sp_pchip_" ^ s))
                         andalso approxRel (1.0e~13, 1.0e~14, Spline.eval (spAkm, x), getRef ("sp_akima_" ^ s)) end)
                      (ListPair.zip ([0,1,2,3,4], [0.3, 1.1, 2.2, 3.4, 4.9]))
                  val () = recordBool (c, "math/splines-vs-scipy", splOk,
                    "Natural/NotAKnot/Clamped Cubic, PCHIP & Akima match scipy.interpolate (<1e-13)")

                  (* 2d. ODE: RK45 Lotka-Volterra & stiff Rosenbrock23 Van der Pol / Robertson vs SciPy *)
                  val solLv = Ode.solveIvp {
                    method = Ode.DormandPrince45, rtol = 1.0e~8, atol = 1.0e~11,
                    minStep = 1.0e~12, maxStep = NONE, initialStep = NONE, maxSteps = 50000
                  } {
                    rhs = fn (_, y) =>
                      let val y0 = Vector.sub (y, 0); val y1 = Vector.sub (y, 1)
                      in Vector.fromList [1.5 * y0 - y0 * y1, ~3.0 * y1 + y0 * y1] end,
                    t0 = 0.0, t1 = 5.0, y0 = Vector.fromList [2.0, 1.0]
                  }
                  val yLv = #eval solLv 5.0
                  val solVdp = Ode.solveIvp {
                    method = Ode.Rosenbrock23Stiff, rtol = 1.0e~5, atol = 1.0e~8,
                    minStep = 1.0e~12, maxStep = NONE, initialStep = NONE, maxSteps = 20000
                  } {
                    rhs = fn (_, y) =>
                      let val y0 = Vector.sub (y, 0); val y1 = Vector.sub (y, 1)
                      in Vector.fromList [y1, 1000.0 * (1.0 - y0 * y0) * y1 - y0] end,
                    t0 = 0.0, t1 = 1500.0, y0 = Vector.fromList [2.0, 0.0]
                  }
                  val yVdp = #eval solVdp 1500.0
                  val solRob = Ode.solveIvp {
                    method = Ode.Rosenbrock23Stiff, rtol = 1.0e~6, atol = 1.0e~10,
                    minStep = 1.0e~12, maxStep = NONE, initialStep = SOME 1.0e~5, maxSteps = 20000
                  } {
                    rhs = fn (_, y) =>
                      let val y0 = Vector.sub (y, 0); val y1 = Vector.sub (y, 1); val y2 = Vector.sub (y, 2)
                      in Vector.fromList [~0.04 * y0 + 1.0e4 * y1 * y2,
                                          0.04 * y0 - 1.0e4 * y1 * y2 - 3.0e7 * y1 * y1,
                                          3.0e7 * y1 * y1] end,
                    t0 = 0.0, t1 = 1.0e4, y0 = Vector.fromList [1.0, 0.0, 0.0]
                  }
                  val yRob = #eval solRob 1.0e4
                  val solBlow = Ode.solveIvp {
                    method = Ode.DormandPrince45, rtol = 1.0e~6, atol = 1.0e~9,
                    minStep = 1.0e~12, maxStep = NONE, initialStep = NONE, maxSteps = 5000
                  } {
                    rhs = fn (_, y) => let val v = Vector.sub (y, 0) in Vector.fromList [v * v] end,
                    t0 = 0.0, t1 = 2.0, y0 = Vector.fromList [1.0]
                  }
                  val odeOk =
                    #status solLv = Ode.Completed
                    andalso approxRel (1.0e~6, 1.0e~6, Vector.sub (yLv, 0), getRef "ode_lv_0")
                    andalso approxRel (1.0e~6, 1.0e~6, Vector.sub (yLv, 1), getRef "ode_lv_1")
                    andalso #status solVdp = Ode.Completed
                    andalso approxRel (1.0e~3, 1.0e~4, Vector.sub (yVdp, 0), getRef "ode_vdp_0")
                    andalso approxRel (1.0e~3, 1.0e~5, Vector.sub (yVdp, 1), getRef "ode_vdp_1")
                    andalso #status solRob = Ode.Completed
                    andalso approxRel (1.0e~4, 1.0e~5, Vector.sub (yRob, 0), getRef "ode_rob_0")
                    andalso approxRel (1.0e~4, 1.0e~9, Vector.sub (yRob, 1), getRef "ode_rob_1")
                    andalso approxRel (1.0e~4, 1.0e~5, Vector.sub (yRob, 2), getRef "ode_rob_2")
                    andalso #status solBlow <> Ode.Completed
                  val () = recordBool (c, "math/ode-rk45-stiff-vs-scipy", odeOk,
                    "RK45 Lotka-Volterra + stiff Rosenbrock23 Van der Pol (mu=1000) & Robertson vs SciPy Radau + y'=y^2 guard")

                  (* 2e. All 10 Dist families vs scipy.stats *)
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
                  val distOk =
                    List.all (fn (nm, d, x, p) =>
                      approxRel (1.0e~12, 1.0e~14, Dist.pdf d x, getRef ("dist_" ^ nm ^ "_pdf"))
                      andalso approxRel (1.0e~12, 1.0e~14, Dist.logPdf d x, getRef ("dist_" ^ nm ^ "_logpdf"))
                      andalso approxRel (1.0e~12, 1.0e~14, Dist.cdf d x, getRef ("dist_" ^ nm ^ "_cdf"))
                      andalso approxRel (1.0e~12, 1.0e~14, Dist.sf d x, getRef ("dist_" ^ nm ^ "_sf"))
                      andalso approxRel (if nm = "t" then 1.0e~10 else 1.0e~12, 1.0e~13, Dist.quantile d p, getRef ("dist_" ^ nm ^ "_q"))
                      andalso approxRel (1.0e~14, 1.0e~14, Dist.cdf d (Dist.quantile d p), p)
                      andalso approxRel (1.0e~12, 1.0e~14, Option.valOf (Dist.mean d), getRef ("dist_" ^ nm ^ "_mean"))
                      andalso approxRel (1.0e~12, 1.0e~14, Option.valOf (Dist.variance d), getRef ("dist_" ^ nm ^ "_var")))
                      distCases
                  val () = recordBool (c, "math/dist-10-families-vs-scipy", distOk,
                    "all 10 Dist families pdf/logPdf/cdf/sf/quantile/mean/var match scipy.stats (<1e-12)")

                  (* 2f. Stats: R1..R9 quantiles, KDE, OLS/LOESS, Pearson/Spearman/Cov *)
                  val samp = Vector.fromList [3.5, 1.2, 7.8, 2.1, 9.4, 5.5, 4.0, 6.3, 8.1, 2.9]
                  val qts = [Stats.R1, Stats.R2, Stats.R3, Stats.R4, Stats.R5, Stats.R6, Stats.R7, Stats.R8, Stats.R9]
                  val qps = [0.0, 0.15, 0.25, 0.5, 0.75, 0.9, 1.0]
                  val qOk =
                    List.all (fn (mi, qt) =>
                      List.all (fn (pi, p) =>
                        approxRel (1.0e~13, 1.0e~14, Stats.quantile qt (samp, p),
                                   getRef ("q_" ^ Int.toString mi ^ "_" ^ Int.toString pi)))
                        (ListPair.zip ([0,1,2,3,4,5,6], qps)))
                      (ListPair.zip ([0,1,2,3,4,5,6,7,8], qts))
                  val kde = Stats.kde1d {
                    kernel = Stats.GaussianKernel, bandwidth = Stats.FixedBw 1.25,
                    gridSize = 12, range = SOME (0.0, 11.0)
                  } samp
                  val kdeOk =
                    List.all (fn i => approxRel (1.0e~12, 1.0e~14, Vector.sub (#densities kde, i), getRef ("kde_" ^ Int.toString i)))
                      (List.tabulate (12, fn i => i))
                  val ox = Vector.fromList [1.0, 2.5, 3.2, 4.8, 6.1, 7.4, 9.0, 10.5]
                  val oy = Vector.fromList [2.8, 5.9, 7.1, 10.6, 12.9, 15.8, 18.7, 22.1]
                  val fit = Stats.ols (ox, oy)
                  val pred55 = #predict fit 5.5
                  val loessFit = Stats.loess {span = 0.75, degree = 1, robustIters = 2} (ox, oy)
                  val tx = Vector.fromList [1.0, 2.0, 2.0, 4.0, 5.0, 5.0, 8.0]
                  val ty = Vector.fromList [3.0, 4.0, 6.0, 5.0, 9.0, 8.0, 12.0]
                  val cm = Stats.covMatrix (Vector.fromList [ox, oy])
                  val statsOk =
                    qOk andalso kdeOk
                    andalso approxRel (1.0e~12, 1.0e~14, #slope fit, getRef "ols_slope")
                    andalso approxRel (1.0e~12, 1.0e~14, #intercept fit, getRef "ols_intercept")
                    andalso approxRel (1.0e~12, 1.0e~14, #rSquared fit, getRef "ols_r2")
                    andalso approxRel (1.0e~12, 1.0e~14, #slopeSe fit, getRef "ols_se")
                    andalso approxRel (1.0e~11, 1.0e~14, #slopePValue fit, getRef "ols_p")
                    andalso approxRel (1.0e~7, 1.0e~10, 0.5 * (#ci95Hi pred55 - #ci95Lo pred55), getRef "ols_ci_half")
                    andalso approxAbs (0.35, #mean (#eval loessFit 5.5), #mean pred55)
                    andalso #se (#eval loessFit 5.5) > 0.0
                    andalso approxRel (1.0e~12, 1.0e~14, Stats.corPearson (ox, oy), getRef "cor_pearson")
                    andalso approxRel (1.0e~12, 1.0e~14, Stats.corSpearman (tx, ty), getRef "cor_spearman")
                    andalso approxRel (1.0e~12, 1.0e~14, LinAlg.sub (cm, 0, 0), getRef "cov_00")
                    andalso approxRel (1.0e~12, 1.0e~14, LinAlg.sub (cm, 0, 1), getRef "cov_01")
                    andalso approxRel (1.0e~12, 1.0e~14, LinAlg.sub (cm, 1, 1), getRef "cov_11")
                  val () = recordBool (c, "math/stats-r1-r9-kde-ols-loess", statsOk,
                    "Hyndman-Fan R1..R9 (63 checks), KDE, OLS + 95% CI, LOESS, Pearson/Spearman/Cov match NumPy/SciPy")

                  (* 2g. Plot algorithms vs Matplotlib: ticks, histogram, boxplot, ECDF/QQ, Marching Squares *)
                  val rTicks = List.filter #major (PlotScale.ticks {
                    scale = PlotScale.Linear, minVal = ~3.7, maxVal = 8.4,
                    targetCount = 6, availablePt = 320.0, labelSizePt = 8.5
                  })
                  val mplNTicks = Real.round (getRef "mpl_lin_nticks")
                  val ticksOk =
                    not (List.null rTicks)
                    andalso #value (List.hd rTicks) <= ~3.0
                    andalso #value (List.last rTicks) >= 8.0
                    andalso Int.abs (List.length rTicks - mplNTicks) <= 4
                    andalso List.all (fn (sc, x) =>
                      approxAbs (1.0e~10, PlotScale.inverse sc (PlotScale.forward sc x), x)) [
                        (PlotScale.Linear, ~4.25), (PlotScale.Log10, 250.0),
                        (PlotScale.Symlog {linThresh = 1.0}, ~18.5), (PlotScale.Sqrt, 14.4),
                        (PlotScale.Reverse PlotScale.Linear, 3.75)
                      ]
                  val () = recordBool (c, "plot/talbot-ticks-and-scales", ticksOk,
                    "Talbot-Lin-Hanrahan ticks (" ^ Int.toString (List.length rTicks) ^ " vs Matplotlib "
                    ^ Int.toString mplNTicks ^ ") & Linear/Log10/Symlog/Sqrt/Reverse invertibility")

                  val pdata = Vector.fromList [~2.1, ~1.3, ~0.8, ~0.4, 0.0, 0.2, 0.5, 0.9, 1.1, 1.4, 1.8, 2.3, 2.9, 3.5, 4.1, 11.5]
                  val hist = Stats.histogram (Stats.FixedBins 5) pdata
                  val cfHist = Plot.compile book (Plot.single (Plot.plot2d [
                    Plot.histogram {bins = Stats.FixedBins 5, density = false} pdata
                  ]))
                  val barVals = Vector.foldr (fn ((_, Plot.HitBar {value, ...}), a) => value :: a | (_, a) => a) [] (#hits cfHist)
                  val histOk =
                    List.all (fn i => approxAbs (1.0e~12, Vector.sub (#edges hist, i), getRef ("hist_edge_" ^ Int.toString i))) [0,1,2,3,4,5]
                    andalso List.length barVals = 5
                    andalso List.all (fn i => approxAbs (1.0e~9, List.nth (barVals, i), getRef ("hist_cnt_" ^ Int.toString i))) [0,1,2,3,4]

                  val cfBp = Plot.compile book (Plot.single (Plot.plot2d [Plot.boxplot {notched = true} [("S", pdata)]]))
                  val bpOpt = Vector.foldl (fn ((_, Plot.HitBoxplot {stats, ...}), _) => SOME stats | (_, a) => a) NONE (#hits cfBp)
                  val bpOk =
                    case bpOpt of
                      NONE => false
                    | SOME bp =>
                        approxAbs (1.0e~11, #q25 bp, getRef "bp_q1")
                        andalso approxAbs (1.0e~11, #median bp, getRef "bp_med")
                        andalso approxAbs (1.0e~11, #q75 bp, getRef "bp_q3")
                        andalso approxAbs (1.0e~11, #loWhisker bp, getRef "bp_whislo")
                        andalso approxAbs (1.0e~11, #hiWhisker bp, getRef "bp_whishi")
                        andalso approxAbs (1.0e~9, Real.fromInt (Vector.length (#outliers bp)), getRef "bp_nfly")
                        andalso approxAbs (1.0e~11, Vector.sub (#outliers bp, 0), getRef "bp_fly0")

                  val ksamp = Vector.fromList [~1.5, ~0.9, ~0.4, 0.1, 0.3, 0.8, 1.2, 1.7, 2.1, 2.6]
                  val ec = Stats.ecdf ksamp
                  val cfQq = Plot.compile book (Plot.single (Plot.plot2d [Plot.qqNorm {showEnvelope95 = true} ksamp]))
                  val qqXs = Vector.foldr (fn ((_, Plot.HitPoint2d {x, ...}), a) => x :: a | (_, a) => a) [] (#hits cfQq)
                  val ecQqOk =
                    approxAbs (1.0e~12, #dkwBand95 ec, getRef "ecdf_dkw95")
                    andalso List.length qqXs = Vector.length ksamp
                    andalso List.all (fn i => approxAbs (1.0e~10, List.nth (qqXs, i), getRef ("qq_th_" ^ Int.toString i)))
                      (List.tabulate (Vector.length ksamp, fn i => i))
                  val () = recordBool (c, "plot/hist-boxplot-ecdf-qq-vs-mpl", histOk andalso bpOk andalso ecQqOk,
                    "histogram counts, Tukey boxplot whiskers/quartiles/fliers, ECDF DKW, Q-Q quantiles match NumPy/Matplotlib")

                  (* Marching Squares circle level accuracy & asymptotic-decider saddle cell topology *)
                  val cfCirc = Plot.compile book (Plot.single (
                    Plot.withXLim (~2.0, 2.0) (Plot.withYLim (~2.0, 2.0) (
                      Plot.plot2d [Plot.implicit2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (40, 40)},
                                                    fn (x, y) => x * x + y * y - 1.0)]))))
                  val pvCirc = Vector.sub (#panels2d cfCirc, 0)
                  val circSegs = collectTaggedCurveSegs (#root (#scene cfCirc))
                  val circMaxErr = List.foldl (fn ((a, b), mx) =>
                    let fun e pt = case #screenToData pvCirc pt of SOME (x, y) => Real.abs (x * x + y * y - 1.0) | NONE => 1.0
                    in Real.max (mx, Real.max (e a, e b)) end) 0.0 circSegs
                  val mplCircErr = getRef "mpl_circ_maxerr"

                  val cfSadPos = Plot.compile book (Plot.single (
                    Plot.withXLim (~1.5, 1.5) (Plot.withYLim (~1.5, 1.5) (
                      Plot.plot2d [Plot.implicit2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (3, 3)},
                                                    fn (x, y) => x * y - 0.1)]))))
                  val pvSadPos = Vector.sub (#panels2d cfSadPos, 0)
                  val sadPosSegs = collectTaggedCurveSegs (#root (#scene cfSadPos))
                  val sadPosOk =
                    not (List.null sadPosSegs) andalso
                    List.all (fn (a, b) =>
                      case #screenToData pvSadPos (G2.lerpPt 0.5 (a, b)) of SOME (x, y) => x * y > 0.0 | NONE => false) sadPosSegs

                  val cfSadNeg = Plot.compile book (Plot.single (
                    Plot.withXLim (~1.5, 1.5) (Plot.withYLim (~1.5, 1.5) (
                      Plot.plot2d [Plot.implicit2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (3, 3)},
                                                    fn (x, y) => x * y + 0.1)]))))
                  val pvSadNeg = Vector.sub (#panels2d cfSadNeg, 0)
                  val sadNegSegs = collectTaggedCurveSegs (#root (#scene cfSadNeg))
                  val sadNegOk =
                    not (List.null sadNegSegs) andalso
                    List.all (fn (a, b) =>
                      case #screenToData pvSadNeg (G2.lerpPt 0.5 (a, b)) of SOME (x, y) => x * y < 0.0 | NONE => false) sadNegSegs

                  val contourOk =
                    List.length circSegs >= 40 andalso circMaxErr <= mplCircErr + 1.0e~3 andalso circMaxErr < 5.0e~3
                    andalso sadPosOk andalso sadNegOk andalso Real.round (getRef "mpl_sad_npaths") = 2
                  val () = recordBool (c, "plot/marching-squares-and-saddle", contourOk,
                    "circle err=" ^ fmtSci circMaxErr ^ " (mpl=" ^ fmtSci mplCircErr ^ "), saddle xy=+/-0.1 exact topology")
                in () end
            end
        end)

  (* ---- Section 3: Streamlines, Oklch Complex Domain, Pole Splitting & Compile/HitTest ---- *)

  fun runPlotAlgorithmChecks (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "plot")) andalso not (wantSection (c, "alg")) then ()
    else
      let
        (* 3a. Jobard-Lefer streamlines + quiver2d *)
        val cfStream = Plot.compile book (Plot.single (
          Plot.withSizePt (240.0, 200.0) (
            Plot.plot2d [
              Plot.stream2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), density = 1.0}, fn (x, y) => (~y, x)),
              Plot.quiver2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (7, 7)}, fn (x, y) => (~y, x))
            ])))
        val streamSegs = collectCurveSegments (#root (#scene cfStream))
        val () = recordBool (c, "plot/jobard-lefer-streamlines", List.length streamSegs >= 80,
          "vortex stream2d + quiver2d emitted " ^ Int.toString (List.length streamSegs) ^ " vector segments")

        (* 3b. Oklch complex domain coloring *)
        fun fCpx (z : Complex.t) : Complex.t =
          Complex.div (Complex.sub (Complex.mul (z, z), Complex.one),
                       Complex.add (z, Complex.rect (0.0, 2.0)))
        val cfDom = Plot.compile book (Plot.single (
          Plot.withSizePt (220.0, 200.0) (
            Plot.plot2d [Plot.complexDomain ({
              reRange = (~3.0, 3.0), imRange = (~3.0, 3.0), grid = (61, 61),
              phaseContours = true, modContours = true
            }, fCpx)])))
        val domOk =
          case findFirstRaster (#root (#scene cfDom)) of
            NONE => false
          | SOME im =>
              let
                fun oklchL (px, py) =
                  let val (r, g, b, _) = Image.getRgba8 (im, px, py)
                  in #l (Color.toOklch (Color.fromRgb8 (Word8.toInt r, Word8.toInt g, Word8.toInt b))) end
                val lZero = oklchL (40, 30)
                val lPole = oklchL (30, 50)
                val (rA, gA, bA, _) = Image.getRgba8 (im, 50, 20)
                val (rB, gB, bB, _) = Image.getRgba8 (im, 14, 44)
              in
                Image.width im = 61 andalso Image.height im = 61
                andalso lZero < 0.25 andalso lPole > 0.95 andalso lPole > lZero + 0.70
                andalso (rA <> rB orelse gA <> gB orelse bA <> bB)
              end
        val () = recordBool (c, "plot/oklch-complex-domain", domOk,
          "f(z)=(z^2-1)/(z+2i) dark zero (L<0.25), bright pole (L>0.95), distinct quadrant Oklch hues")

        (* 3c. Pole splitting on tan(x) & 1/x (zero false vertical asymptote chords!) *)
        val cfPole = Plot.compile book (Plot.single (
          Plot.withXLim (~3.0, 3.0) (Plot.withYLim (~5.0, 5.0) (
            Plot.plot2d [Plot.fun2dRange ((~3.0, 3.0), fn x => 1.0 / x)]))))
        val pvPole = Vector.sub (#panels2d cfPole, 0)
        val poleSegs = collectTaggedCurveSegs (#root (#scene cfPole))
        val noAsymChord =
          not (List.null poleSegs) andalso
          List.all (fn (a, b) =>
            case (#screenToData pvPole a, #screenToData pvPole b) of
              (SOME (x1, y1), SOME (x2, y2)) =>
                not (x1 < 0.0 andalso x2 > 0.0 andalso y1 * y2 < 0.0)
                andalso not (x2 < 0.0 andalso x1 > 0.0 andalso y1 * y2 < 0.0)
            | _ => true) poleSegs
        val () = recordBool (c, "plot/pole-splitting", noAsymChord,
          "adaptive 1/x curve has 0 false asymptote chords across x=0 (" ^ Int.toString (List.length poleSegs) ^ " segments)")

        (* 3d. Plot.compile + Plot.hitTestFigure + dataToScreen/screenToData round-trip *)
        val pts = Vector.fromList [(1.0, 2.0), (2.5, 4.5), (4.0, 3.2), (6.0, 7.8)]
        val cfHit = Plot.compile book (Plot.single (
          Plot.withXLim (0.0, 8.0) (Plot.withYLim (0.0, 10.0) (
            Plot.plot2d [Plot.withLabel "obs" (Plot.scatter pts)]))))
        val pv0 = Vector.sub (#panels2d cfHit, 0)
        val rtCoordsOk =
          List.all (fn (x, y) =>
            let val sp = #dataToScreen pv0 (x, y)
            in
              case #screenToData pv0 sp of
                SOME (x', y') => approxAbs (1.0e~9, x, x') andalso approxAbs (1.0e~9, y, y')
              | NONE => false
            end) [(1.0, 2.0), (2.5, 4.5), (4.0, 3.2), (6.0, 7.8)]
        val sp2 = #dataToScreen pv0 (2.5, 4.5)
        val hits2 = Plot.hitTestFigure (cfHit, sp2, 4.0)
        val hitPtOk =
          List.exists (fn
            Plot.HitPoint2d {series = "obs", index = 1, x, y, ...} =>
              approxAbs (1.0e~9, x, 2.5) andalso approxAbs (1.0e~9, y, 4.5)
          | _ => false) hits2

        (* Also verify log10 & symlog panel coordinate round-trips *)
        val cfLog = Plot.compile book (Plot.single (
          Plot.withXScale PlotScale.Log10 (Plot.withYScale (PlotScale.Symlog {linThresh = 1.0}) (
            Plot.withXLim (1.0, 1000.0) (Plot.withYLim (~100.0, 100.0) (
              Plot.plot2d [Plot.fun2dRange ((1.0, 1000.0), fn x => x * 0.05)]))))))
        val pvLog = Vector.sub (#panels2d cfLog, 0)
        val logRtOk =
          case #screenToData pvLog (#dataToScreen pvLog (42.0, ~25.0)) of
            SOME (x', y') => approxAbs (1.0e~9, x', 42.0) andalso approxAbs (1.0e~9, y', ~25.0)
          | NONE => false
        val () = recordBool (c, "plot/compile-hittest-roundtrip", rtCoordsOk andalso hitPtOk andalso logRtOk,
          "screenToData o dataToScreen < 1e-9 (Linear/Log10/Symlog) & hitTestFigure resolved HitPoint2d index=1")
      in () end

  (* ---- Section 4: End-to-End Plot.toDraw -> SvgDraw & PdfDraw + Png/Tiff Validation ---- *)

  fun runEndToEndExportChecks (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "export")) andalso not (wantSection (c, "pipeline"))
       andalso not (wantSection (c, "svg")) andalso not (wantSection (c, "pdf")) then ()
    else
      let
        (* Figure 1: Single-panel 2D mathematical plot (contours + inline labels + colorbar) *)
        val fMathSingle = Plot.single (
          Plot.withTitle "Contour $z = \\sin(x)\\cos(y)$" (
            Plot.withSizePt (220.0, 170.0) (
              Plot.plot2d [
                Plot.contour2d ({xRange = (~2.5, 2.5), yRange = (~2.5, 2.5),
                                 grid = (20, 20), levels = 6, filled = true, showLabels = true},
                                fn (x, y) => Math.sin x * Math.cos y)
              ])))

        (* Figure 2: Single-panel 2D statistical plot (scatter + OLS 95% CI) *)
        val fStatSingle = Plot.single (
          Plot.withTitle "OLS Fit & 95% CI" (
            Plot.withSizePt (220.0, 170.0) (
              Plot.plot2d [
                Plot.withLabel "obs" (Plot.scatter (Vector.fromList [(1.0, 2.1), (2.0, 3.9), (3.0, 6.2), (4.0, 8.1)])),
                Plot.withLabel "OLS" (Plot.smoothOls {showCi95 = true} (Vector.fromList [(1.0, 2.1), (2.0, 3.9), (3.0, 6.2), (4.0, 8.1)]))
              ])))

        (* Figure 3: R/ggplot2 PlotStat faceted statistical figure *)
        val rows = Vector.fromList [
          {grp = "A", x = 1.0, y = 2.1}, {grp = "A", x = 2.0, y = 3.9},
          {grp = "A", x = 3.0, y = 6.2}, {grp = "A", x = 4.0, y = 8.1},
          {grp = "B", x = 1.0, y = 5.0}, {grp = "B", x = 2.0, y = 4.2},
          {grp = "B", x = 3.0, y = 3.1}, {grp = "B", x = 4.0, y = 1.8}
        ]
        val fStatFacet = PlotStat.facetWrap {by = #grp, cols = 2, freeScales = false} (fn (lbl, sub) =>
          Plot.withTitle ("Group " ^ lbl) (
            Plot.withSizePt (180.0, 150.0) (
              Plot.plot2d (
                PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub
                @ PlotStat.smoothOlsBy {x = #x, y = #y, groupBy = NONE, showCi95 = true} sub)))) rows

        (* Figure 4: 3D surface + 3D curve with BspExactVector HSR *)
        val f3d = Plot.single3d (
          Plot.withTitle3d "Saddle $z = x^2 - y^2$" (
            Plot.withSizePt3d (220.0, 180.0) (
              Plot.withHsr3d Draw3d.defaultHsr (
                Plot.plot3d [
                  Plot.surface3d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5),
                                   grid = (10, 10), wireframe = true, floorContours = true},
                                  fn (x, y) => 0.4 * (x * x - y * y)),
                  Plot.curve3d ((0.0, 6.28318), fn t => G3.pt3 (Math.cos t, Math.sin t, 0.25 * Math.sin (2.0 * t)))
                ]))))

        val figs = [
          ("math_contour", fMathSingle),
          ("stats_ols", fStatSingle),
          ("stats_facet", fStatFacet),
          ("surface_3d", f3d)
        ]
        val exported =
          List.map (fn (name, fig) =>
            let
              val sc = Plot.toDraw book fig
              val svgDoc = SvgDraw.fromDraw sc
              val svgStr = Svg.toString svgDoc
              val svgValid = SvgValidate.isValid Svg.Svg2 svgDoc
              val svgReparseOk = (ignore (Svg.parse svgStr); true) handle _ => false
              val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) sc
              val pdfBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) sc
              val pdfValid = PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
              val pdfHdrOk = Byte.unpackStringVec (Word8VectorSlice.slice (pdfBytes, 0, SOME 8)) = "%PDF-2.0"
            in
              (name, sc, svgStr, svgValid andalso svgReparseOk, pdfBytes, pdfValid andalso pdfHdrOk)
            end) figs

        (* Also verify pure-native Plot.toImage -> Png & Tiff round-trip *)
        val imgStat = Plot.toImage (book, {dpi = 72.0}) fStatSingle
        val pngDec = Png.decode (Png.encode imgStat)
        val tiffDec = Tiff.decode (Tiff.encode imgStat)
        val rasterRtOk =
          Image.width pngDec = Image.width imgStat andalso Image.height pngDec = Image.height imgStat
          andalso Image.width tiffDec = Image.width imgStat andalso Image.height tiffDec = Image.height imgStat
        val staticValidOk =
          List.all (fn (_, _, _, svOk, _, pvOk) => svOk andalso pvOk) exported
        val () = recordBool (c, "export/native-svg-pdf-png-tiff", staticValidOk andalso rasterRtOk,
          "4 figures (math contour, OLS, PlotStat facet, 3D BSP) valid SvgValidate + PdfValidate %PDF-2.0 + PNG/TIFF")
      in
        if not (#oracleEnabled c) then
          recordSkip (c, "export/external-renderers", "skipped (--no-oracle)")
        else if not (isExec "/usr/bin/mutool" andalso isExec "/usr/bin/gs" andalso isExec "/usr/bin/python3") then
          recordSkip (c, "export/external-renderers", "mutool / gs / python3 unavailable")
        else
          withTempDir "plotconf-exp" (fn dir =>
            let
              val pdfResults =
                List.map (fn (name, _, _, _, pdfBytes, _) =>
                  let
                    val pPath = joinPath (dir, name ^ ".pdf")
                    val ppmPath = joinPath (dir, name ^ ".ppm")
                    val () = writeBytesFile (pPath, pdfBytes)
                    val (miOk, miOut) = runCmdCapture ("/usr/bin/mutool info " ^ shQuote pPath, joinPath (dir, name ^ "_mi.txt"))
                    val (mdOk, _) = runCmdCapture ("/usr/bin/mutool draw -q -r 72 -F ppm -o " ^ shQuote ppmPath ^ " " ^ shQuote pPath, joinPath (dir, name ^ "_md.txt"))
                    val (gsOk, gsOut) = runCmdCapture ("/usr/bin/gs -q -dNODISPLAY -dBATCH -dNOPAUSE " ^ shQuote pPath, joinPath (dir, name ^ "_gs.txt"))
                    val ok =
                      miOk andalso not (String.isSubstring "error:" miOut)
                      andalso mdOk andalso isReadable ppmPath
                      andalso gsOk andalso not (String.isSubstring "Error:" gsOut)
                      andalso not (String.isSubstring "Warning:" gsOut)
                  in (name, ok) end) exported
              val allPdfOk = List.all #2 pdfResults
              val () = recordBool (c, "export/mupdf-gs-pdf20", allPdfOk,
                "all 4 Plot->PdfDraw %PDF-2.0 exports passed mutool info/draw + Ghostscript 0 errors/warnings")

              (* Also verify all 4 Plot->SvgDraw exports parse & render cleanly in librsvg-2.so.2 *)
              val hasRsvg = OS.Process.isSuccess (OS.Process.system
                "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"librsvg-2.so.2\"); ctypes.CDLL(\"libcairo.so.2\")' >/dev/null 2>&1")
            in
              if not hasRsvg then
                recordSkip (c, "export/librsvg-svg2", "librsvg-2.so.2 / libcairo.so.2 unavailable")
              else
                let
                  val svgPaths =
                    List.map (fn (name, _, svgStr, _, _, _) =>
                      let val p = joinPath (dir, name ^ ".svg")
                      in writeTextFile (p, svgStr); p end) exported
                  val pyPath = joinPath (dir, "check_rsvg.py")
                  val pyCode = String.concatWith "\n" [
                    "import ctypes, sys",
                    "class Rect(ctypes.Structure):",
                    "  _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double), ('width', ctypes.c_double), ('height', ctypes.c_double)]",
                    "rsvg = ctypes.CDLL('librsvg-2.so.2')",
                    "cairo = ctypes.CDLL('libcairo.so.2')",
                    "gobj = ctypes.CDLL('libgobject-2.0.so.0')",
                    "rsvg.rsvg_handle_new_from_data.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]",
                    "rsvg.rsvg_handle_new_from_data.restype = ctypes.c_void_p",
                    "rsvg.rsvg_handle_render_document.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(Rect), ctypes.POINTER(ctypes.c_void_p)]",
                    "rsvg.rsvg_handle_render_document.restype = ctypes.c_int",
                    "cairo.cairo_image_surface_create.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int]",
                    "cairo.cairo_image_surface_create.restype = ctypes.c_void_p",
                    "cairo.cairo_create.argtypes = [ctypes.c_void_p]; cairo.cairo_create.restype = ctypes.c_void_p",
                    "cairo.cairo_destroy.argtypes = [ctypes.c_void_p]; cairo.cairo_surface_destroy.argtypes = [ctypes.c_void_p]",
                    "gobj.g_object_unref.argtypes = [ctypes.c_void_p]",
                    "for p in sys.argv[1:]:",
                    "  data = open(p, 'rb').read()",
                    "  err = ctypes.c_void_p()",
                    "  h = rsvg.rsvg_handle_new_from_data(data, len(data), ctypes.byref(err))",
                    "  assert h, f'rsvg failed on {p}'",
                    "  s = cairo.cairo_image_surface_create(0, 200, 160)",
                    "  cr = cairo.cairo_create(s)",
                    "  vp = Rect(0.0, 0.0, 200.0, 160.0)",
                    "  ok = rsvg.rsvg_handle_render_document(h, cr, ctypes.byref(vp), ctypes.byref(err))",
                    "  cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s); gobj.g_object_unref(h)",
                    "  assert ok, f'rsvg render failed on {p}'",
                    ""
                  ]
                  val () = writeTextFile (pyPath, pyCode)
                  val cmd = "/usr/bin/python3 " ^ shQuote pyPath ^ " "
                            ^ String.concatWith " " (List.map shQuote svgPaths) ^ " >/dev/null 2>&1"
                  val rsvgOk = OS.Process.isSuccess (OS.Process.system cmd)
                in
                  recordBool (c, "export/librsvg-svg2", rsvgOk,
                    "all 4 Plot->SvgDraw SVG 2 exports parsed and rendered cleanly in librsvg-2.so.2")
                end
            end)
      end

  fun run (args : string list) : unit =
    let
      val oracleRef = ref true
      val verboseRef = ref false
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val helpRef = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external plotconf [--oracle-check|--no-oracle] [--filter SUBSTR] [-v|--verbose]\n"
      else
        let
          val c : ctx = {
            oracleEnabled = !oracleRef,
            verbose = !verboseRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref []
          }
          val book = FontBook.default ()
          val () = runNistStrdChecks c
          val () = runNumpyScipyMatplotlibOracle (c, book)
          val () = runPlotAlgorithmChecks (c, book)
          val () = runEndToEndExportChecks (c, book)

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val status = if failN = 0 then "PASS" else "FAIL"
        in
          print ("SUMMARY plotconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " plotconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if failN = 0 then () else Posix.Process.exit 0w1
        end
    end
end
