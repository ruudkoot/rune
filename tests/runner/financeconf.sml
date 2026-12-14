(* Pure-SML Quantitative Finance, Multi-Curve & Volatility Calibration,
   Derivatives Pricing, Monte Carlo, Risk, and XVA Conformance Runner
   (docs/plans/lib/finance.md, D9 & M12).

   Verifies 12 independent differential conformance cases comparing live Rune
   lib/finance execution against live host Python 3 SciPy, NumPy, arbitrary-
   precision mpmath, and symbolic SymPy oracles, plus pure-SML offline checks:
     1.  yield-curve-scipy-pchip-cubic
     2.  yield-curve-bootstrap-scipy-brentq
     3.  credit-curve-isda-cds-scipy-quad
     4.  vol-surface-svi-sabr-mpmath
     5.  higham-correlation-numpy-scipy
     6.  bsm-gk-bachelier-sympy-mpmath
     7.  heston-little-trap-mpmath
     8.  pde1d-american-barrier-scipy
     9.  bond-swap-analytics-scipy
     10. to-contract-mc-equivalence
     11. xva-analytical-gaussian-and-csa
     12. risk-crif-cache-consistency *)
structure FinanceConf : sig val run : string list -> unit end =
struct
  val tmpSeq : int ref = ref 0

  val allCaseNames : string list = [
    "yield-curve-scipy-pchip-cubic",
    "yield-curve-bootstrap-scipy-brentq",
    "credit-curve-isda-cds-scipy-quad",
    "vol-surface-svi-sabr-mpmath",
    "higham-correlation-numpy-scipy",
    "bsm-gk-bachelier-sympy-mpmath",
    "heston-little-trap-mpmath",
    "pde1d-american-barrier-scipy",
    "bond-swap-analytics-scipy",
    "to-contract-mc-equivalence",
    "xva-analytical-gaussian-and-csa",
    "risk-crif-cache-consistency"
  ]

  (* ---- Shell, Temp-Dir, File & Formatting Helpers ---- *)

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

  fun fmtReal (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 16)) x)

  fun fmtShort (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.GEN (SOME 6)) x)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun addYears (d : CivilDate.t, n : int) : CivilDate.t =
    CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
      (d, {years = n, months = 0, weeks = 0, days = 0})

  fun addMonths (d : CivilDate.t, n : int) : CivilDate.t =
    CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
      (d, {years = 0, months = n, weeks = 0, days = 0})

  fun makeSched (eff : CivilDate.t, mat : CivilDate.t, ten : BusinessCalendar.tenor,
                 cal : BusinessCalendar.t, roll : BusinessCalendar.roll_convention)
                : BusinessCalendar.schedule_spec = {
    effective = eff,
    termination = mat,
    tenor = ten,
    calendar = cal,
    roll = roll,
    stub = BusinessCalendar.ShortFront,
    endOfMonth = false,
    maxPeriods = 2000
  }

  (* ---- Result Accumulator & Python Oracle Execution ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    pyAvailable : bool,
    verbose : bool,
    onlyName : string option,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    let
      val okOnly =
        case #onlyName c of
          NONE => true
        | SOME target => name = target
      val okFilter =
        case #filter c of
          NONE => true
        | SOME sub => String.isSubstring sub name
    in
      okOnly andalso okFilter
    end

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     if #verbose c then print ("PASS financeconf [" ^ name ^ "]: " ^ detail ^ "\n")
     else print ("PASS financeconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ name ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL financeconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP financeconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, name : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, name, detail)
    else recordFail (c, name, detail)

  fun hasPythonOracleStack () : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c 'import importlib.util as u, sys; sys.exit(0 if all(u.find_spec(m) for m in [\"scipy\",\"numpy\",\"mpmath\",\"sympy\"]) else 1)' >/dev/null 2>&1"))

  fun runPythonOracleCase (
      c : ctx,
      name : string,
      buildData : unit -> string,
      pyScript : string,
      extraCheck : unit -> bool * string
    ) : unit =
    if not (wantCheck (c, name)) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, name, "skipped (--no-oracle)")
    else if not (#pyAvailable c) then
      if #strictOracle c then
        recordFail (c, name, "python3 scipy/numpy/mpmath/sympy unavailable (--oracle-check)")
      else
        recordSkip (c, name, "python3 scipy/numpy/mpmath/sympy unavailable")
    else
      withTempDir ("financeconf-" ^ name) (fn dir =>
        let
          val dataPath = joinPath (dir, "rune_data.txt")
          val pyPath = joinPath (dir, "oracle.py")
          val outPath = joinPath (dir, "result.txt")
          val errPath = joinPath (dir, "stderr.txt")
          val dataText = buildData ()
          val () = writeTextFile (dataPath, dataText)
          val () = writeTextFile (pyPath, pyScript)
          val cmd =
            "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath
            ^ " 2>" ^ shQuote errPath
          val okExec = OS.Process.isSuccess (OS.Process.system cmd)
          val resLine = if isReadable outPath then trim (readTextFile outPath) else ""
          val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
          val (extraOk, extraNote) = extraCheck ()
          val pyOk = okExec andalso String.isPrefix "OK " resLine
          val detail =
            if pyOk andalso extraOk then
              String.extract (resLine, 3, NONE)
              ^ (if extraNote = "" then "" else "; " ^ extraNote)
            else if not pyOk then
              (if resLine <> "" then resLine else "python oracle failed")
              ^ (if errTxt <> "" then " | stderr: " ^ errTxt else "")
            else
              "extra check failed: " ^ extraNote
        in
          recordBool (c, name, pyOk andalso extraOk, detail)
        end)
      handle ex => recordFail (c, name, "exception: " ^ General.exnMessage ex)

  (* ---- Case 1: yield-curve-scipy-pchip-cubic ---- *)

  fun case1YieldCurveScipyPchipCubic (c : ctx) : unit =
    let
      fun buildData () =
        let
          val asOf = ymd (2026, 1, 5)
          val dc = BusinessCalendar.Act365Fixed
          val pillars = Vector.fromList [
            (ymd (2026, 4, 5), 0.0410),
            (ymd (2026, 7, 5), 0.0425),
            (ymd (2027, 1, 5), 0.0440),
            (ymd (2028, 1, 5), 0.0455),
            (ymd (2031, 1, 5), 0.0430),
            (ymd (2036, 1, 5), 0.0475)
          ]
          fun mk k = YieldCurve.fromZeroRates {
            id = "YC", currency = Money.usd, asOf = asOf, dayCount = dc,
            compounding = YieldCurve.Continuous, interp = k, pillars = pillars
          }
          val cLogLin = mk YieldCurve.LogLinearDiscount
          val cPchip = mk YieldCurve.MonotonePchipZero
          val cLogCub = mk YieldCurve.LogCubicDiscount
          val queryTs = [0.10, 0.35, 0.75, 1.50, 3.50, 7.50, 15.0]
          val pLines = Vector.foldr (fn ((d, z), acc) =>
            ("PILLAR|" ^ fmtReal (YieldCurve.yearFrac (cLogLin, d)) ^ "|" ^ fmtReal z) :: acc) [] pillars
          fun emitCurve (tag, yc) =
            List.map (fn t =>
              tag ^ "|" ^ fmtReal t ^ "|" ^ fmtReal (YieldCurve.discountAtTime (yc, t))
              ^ "|" ^ fmtReal (YieldCurve.zeroRateAtTime (yc, t))
              ^ "|" ^ fmtReal (YieldCurve.instForwardAtTime (yc, t))) queryTs
        in
          String.concatWith "\n" (pLines @ emitCurve ("LOGLIN", cLogLin) @ emitCurve ("PCHIP", cPchip) @ emitCurve ("LOGCUB", cLogCub)) ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys, math",
        "import numpy as np",
        "from scipy.interpolate import PchipInterpolator, CubicSpline",
        "p_ts, p_zs = [], []",
        "rows = []",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    parts = line.strip().split('|')",
        "    if parts[0] == 'PILLAR':",
        "      p_ts.append(float(parts[1])); p_zs.append(float(parts[2]))",
        "    else:",
        "      rows.append((parts[0], float(parts[1]), float(parts[2]), float(parts[3]), float(parts[4])))",
        "p_ts = np.array(p_ts); p_zs = np.array(p_zs)",
        "log_dfs = -p_zs * p_ts",
        "t_all = np.concatenate(([0.0], p_ts))",
        "ld_all = np.concatenate(([0.0], log_dfs))",
        "pchip = PchipInterpolator(p_ts, p_zs)",
        "pchip_d = pchip.derivative()",
        "last_fwd_pchip = float(p_zs[-1] + p_ts[-1] * pchip_d(p_ts[-1]))",
        "cs = CubicSpline(t_all, ld_all, bc_type='not-a-knot')",
        "cs_d = cs.derivative()",
        "last_fwd_cub = float(-cs_d(p_ts[-1]))",
        "last_fwd_lin = float(-(log_dfs[-1] - log_dfs[-2]) / (p_ts[-1] - p_ts[-2]))",
        "def eval_loglin(t):",
        "  if t <= p_ts[-1]:",
        "    idx = int(np.searchsorted(t_all, t, side='right')) - 1",
        "    idx = max(0, min(len(t_all) - 2, idx))",
        "    t0, t1 = t_all[idx], t_all[idx + 1]",
        "    y0, y1 = ld_all[idx], ld_all[idx + 1]",
        "    slope = (y1 - y0) / (t1 - t0)",
        "    ld = y0 + slope * (t - t0)",
        "    fwd = -slope",
        "  else:",
        "    ld = log_dfs[-1] - last_fwd_lin * (t - p_ts[-1])",
        "    fwd = last_fwd_lin",
        "  return math.exp(ld), -ld / t, fwd",
        "def eval_pchip(t):",
        "  if t < p_ts[0]:",
        "    z = float(p_zs[0]); ld = -z * t; fwd = z",
        "  elif t <= p_ts[-1]:",
        "    z = float(pchip(t)); ld = -z * t; fwd = float(z + t * pchip_d(t))",
        "  else:",
        "    ld = float(log_dfs[-1] - last_fwd_pchip * (t - p_ts[-1]))",
        "    z = -ld / t; fwd = last_fwd_pchip",
        "  return math.exp(ld), z, fwd",
        "def eval_logcub(t):",
        "  if t <= p_ts[-1]:",
        "    ld = float(cs(t)); fwd = float(-cs_d(t))",
        "  else:",
        "    ld = float(log_dfs[-1] - last_fwd_cub * (t - p_ts[-1]))",
        "    fwd = last_fwd_cub",
        "  return math.exp(ld), -ld / t, fwd",
        "fn_map = {'LOGLIN': eval_loglin, 'PCHIP': eval_pchip, 'LOGCUB': eval_logcub}",
        "max_err = 0.0",
        "for tag, t, df_r, z_r, f_r in rows:",
        "  df_p, z_p, f_p = fn_map[tag](t)",
        "  h = 1e-6",
        "  df_hi, _, _ = fn_map[tag](t + h)",
        "  df_lo, _, _ = fn_map[tag](t - h)",
        "  f_fd = -(math.log(df_hi) - math.log(df_lo)) / (2.0 * h)",
        "  max_err = max(max_err, abs(df_r - df_p), abs(z_r - z_p), abs(f_r - f_p))",
        "  if abs(f_r - f_fd) > 1e-7:",
        "    open(sys.argv[2], 'w').write(f'FAIL FD mismatch {tag} t={t}: {f_r} vs {f_fd}\\n')",
        "    sys.exit(0)",
        "with open(sys.argv[2], 'w') as out:",
        "  if max_err < 1e-11:",
        "    out.write(f'OK SciPy PchipInterpolator & CubicSpline(not-a-knot) parity across 63 checks (max_err={max_err:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL max_err={max_err:.3e} >= 1e-11\\n')"
      ]
    in
      runPythonOracleCase (c, "yield-curve-scipy-pchip-cubic", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 2: yield-curve-bootstrap-scipy-brentq ---- *)

  fun case2YieldCurveBootstrapScipyBrentq (c : ctx) : unit =
    let
      fun buildData () =
        let
          val asOf = ymd (2026, 1, 5)
          val dcCurve = BusinessCalendar.Act365Fixed
          val cal = BusinessCalendar.isoWeekends
          val roll = BusinessCalendar.Unadjusted
          val d3m = addMonths (asOf, 3)
          val d6m = addMonths (asOf, 6)
          val d1y = addYears (asOf, 1)
          val d2y = addYears (asOf, 2)
          val d3y = addYears (asOf, 3)
          val d5y = addYears (asOf, 5)

          val oisHelpers = [
            YieldCurve.DepositHelper {tenorLabel = "3M", startDate = asOf, maturity = d3m, rate = 0.0414, dayCount = BusinessCalendar.Act360},
            YieldCurve.DepositHelper {tenorLabel = "6M", startDate = asOf, maturity = d6m, rate = 0.0420, dayCount = BusinessCalendar.Act360},
            YieldCurve.OisSwapHelper {tenorLabel = "1Y", schedule = makeSched (asOf, d1y, BusinessCalendar.TenorYears 1, cal, roll),
                                      fixedRate = 0.0422, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
            YieldCurve.OisSwapHelper {tenorLabel = "2Y", schedule = makeSched (asOf, d2y, BusinessCalendar.TenorYears 1, cal, roll),
                                      fixedRate = 0.0428, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
            YieldCurve.OisSwapHelper {tenorLabel = "3Y", schedule = makeSched (asOf, d3y, BusinessCalendar.TenorYears 1, cal, roll),
                                      fixedRate = 0.0432, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
            YieldCurve.OisSwapHelper {tenorLabel = "5Y", schedule = makeSched (asOf, d5y, BusinessCalendar.TenorYears 1, cal, roll),
                                      fixedRate = 0.0438, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360}
          ]
          val oisCurve = YieldCurve.bootstrapDiscount {
            id = "USD-OIS", currency = Money.usd, asOf = asOf, dayCount = dcCurve,
            interp = YieldCurve.LogLinearDiscount, helpers = oisHelpers
          }

          val iborHelpers = [
            YieldCurve.DepositHelper {tenorLabel = "3M", startDate = asOf, maturity = d3m, rate = 0.0435, dayCount = BusinessCalendar.Act360},
            YieldCurve.FraHelper {tenorLabel = "3x6", startDate = d3m, endDate = d6m, rate = 0.0442, dayCount = BusinessCalendar.Act360},
            YieldCurve.IborSwapHelper {
              tenorLabel = "1Y",
              fixedSchedule = makeSched (asOf, d1y, BusinessCalendar.TenorMonths 6, cal, roll),
              floatSchedule = makeSched (asOf, d1y, BusinessCalendar.TenorMonths 3, cal, roll),
              fixedRate = 0.0448, fixedDayCount = BusinessCalendar.Thirty360Us, floatDayCount = BusinessCalendar.Act360
            },
            YieldCurve.IborSwapHelper {
              tenorLabel = "2Y",
              fixedSchedule = makeSched (asOf, d2y, BusinessCalendar.TenorMonths 6, cal, roll),
              floatSchedule = makeSched (asOf, d2y, BusinessCalendar.TenorMonths 3, cal, roll),
              fixedRate = 0.0454, fixedDayCount = BusinessCalendar.Thirty360Us, floatDayCount = BusinessCalendar.Act360
            },
            YieldCurve.IborSwapHelper {
              tenorLabel = "3Y",
              fixedSchedule = makeSched (asOf, d3y, BusinessCalendar.TenorMonths 6, cal, roll),
              floatSchedule = makeSched (asOf, d3y, BusinessCalendar.TenorMonths 3, cal, roll),
              fixedRate = 0.0458, fixedDayCount = BusinessCalendar.Thirty360Us, floatDayCount = BusinessCalendar.Act360
            },
            YieldCurve.IborSwapHelper {
              tenorLabel = "5Y",
              fixedSchedule = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 6, cal, roll),
              floatSchedule = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 3, cal, roll),
              fixedRate = 0.0464, fixedDayCount = BusinessCalendar.Thirty360Us, floatDayCount = BusinessCalendar.Act360
            }
          ]
          val projCurve = YieldCurve.bootstrapProjection {
            id = "USD-LIBOR3M", currency = Money.usd, asOf = asOf, dayCount = dcCurve,
            interp = YieldCurve.LogLinearDiscount, discountCurve = oisCurve, helpers = iborHelpers
          }

          val eurBase = YieldCurve.flat {
            id = "EUR-OIS", currency = Money.eur, asOf = asOf, continuousRate = 0.025, dayCount = dcCurve
          }
          val fxSpot = 1.10
          val fxPillars = [
            {tenorLabel = "6M", maturity = d6m, outrightForward = 1.1095},
            {tenorLabel = "1Y", maturity = d1y, outrightForward = 1.1195},
            {tenorLabel = "2Y", maturity = d2y, outrightForward = 1.1405},
            {tenorLabel = "5Y", maturity = d5y, outrightForward = 1.2100}
          ]
          val fxBasisCurve = YieldCurve.bootstrapFxImpliedDiscount {
            id = "USD-FXBASIS", quoteCurrency = Money.usd, asOf = asOf, dayCount = dcCurve,
            interp = YieldCurve.LogLinearDiscount, spotQuotePerBase = fxSpot,
            baseDiscountCurve = eurBase, pillars = fxPillars
          }

          fun schedPeriodsStr (sched : BusinessCalendar.schedule_spec, dc : BusinessCalendar.day_count) : string =
            let
              val ds = BusinessCalendar.generateSchedule sched
              fun go [] = []
                | go [_] = []
                | go (a :: (rest as b :: _)) =
                    let
                      val t1 = YieldCurve.yearFrac (oisCurve, a)
                      val t2 = YieldCurve.yearFrac (oisCurve, b)
                      val tau = BusinessCalendar.yearFraction dc (a, b)
                    in
                      (fmtReal t1 ^ "," ^ fmtReal t2 ^ "," ^ fmtReal tau) :: go rest
                    end
            in
              String.concatWith ";" (go ds)
            end

          val oisHelperLines = List.map (fn h =>
            case h of
              YieldCurve.DepositHelper {startDate, maturity, rate, dayCount, ...} =>
                "OIS_DEP|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, startDate))
                ^ "|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, maturity))
                ^ "|" ^ fmtReal (BusinessCalendar.yearFraction dayCount (startDate, maturity))
                ^ "|" ^ fmtReal rate
            | YieldCurve.OisSwapHelper {schedule, fixedRate, fixedDayCount, ...} =>
                "OIS_SWAP|" ^ fmtReal fixedRate ^ "|" ^ schedPeriodsStr (schedule, fixedDayCount)
            | _ => "") oisHelpers
          val oisPillarLines = Vector.foldr (fn ((d, df), acc) =>
            ("OIS_PIL|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, d)) ^ "|" ^ fmtReal df) :: acc) [] (YieldCurve.pillars oisCurve)
          val iborHelperLines = List.map (fn h =>
            case h of
              YieldCurve.DepositHelper {startDate, maturity, rate, dayCount, ...} =>
                "PROJ_DEP|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, startDate))
                ^ "|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, maturity))
                ^ "|" ^ fmtReal (BusinessCalendar.yearFraction dayCount (startDate, maturity))
                ^ "|" ^ fmtReal rate
            | YieldCurve.FraHelper {startDate, endDate, rate, dayCount, ...} =>
                "PROJ_FRA|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, startDate))
                ^ "|" ^ fmtReal (YieldCurve.yearFrac (oisCurve, endDate))
                ^ "|" ^ fmtReal (BusinessCalendar.yearFraction dayCount (startDate, endDate))
                ^ "|" ^ fmtReal rate
            | YieldCurve.IborSwapHelper {fixedSchedule, floatSchedule, fixedRate, fixedDayCount, floatDayCount, ...} =>
                "PROJ_SWAP|" ^ fmtReal fixedRate
                ^ "|" ^ schedPeriodsStr (fixedSchedule, fixedDayCount)
                ^ "|" ^ schedPeriodsStr (floatSchedule, floatDayCount)
            | _ => "") iborHelpers
          val projPillarLines = Vector.foldr (fn ((d, df), acc) =>
            ("PROJ_PIL|" ^ fmtReal (YieldCurve.yearFrac (projCurve, d)) ^ "|" ^ fmtReal df) :: acc) [] (YieldCurve.pillars projCurve)
          val fxLines = List.map (fn {maturity, outrightForward, ...} =>
            "FX_BASIS|" ^ fmtReal (YieldCurve.yearFrac (eurBase, maturity))
            ^ "|" ^ fmtReal fxSpot ^ "|" ^ fmtReal outrightForward
            ^ "|" ^ fmtReal (YieldCurve.discount (eurBase, maturity))
            ^ "|" ^ fmtReal (YieldCurve.discount (fxBasisCurve, maturity))) fxPillars
        in
          String.concatWith "\n" (oisHelperLines @ oisPillarLines @ iborHelperLines @ projPillarLines @ fxLines) ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys, math",
        "from scipy.optimize import brentq",
        "ois_h, ois_p, proj_h, proj_p, fx_rows = [], [], [], [], []",
        "def parse_pers(s):",
        "  return [tuple(map(float, p.split(','))) for p in s.split(';') if p]",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    ps = line.strip().split('|')",
        "    k = ps[0]",
        "    if k == 'OIS_DEP': ois_h.append(('DEP', float(ps[1]), float(ps[2]), float(ps[3]), float(ps[4])))",
        "    elif k == 'OIS_SWAP': ois_h.append(('SWAP', float(ps[1]), parse_pers(ps[2])))",
        "    elif k == 'OIS_PIL': ois_p.append((float(ps[1]), float(ps[2])))",
        "    elif k == 'PROJ_DEP': proj_h.append(('DEP', float(ps[1]), float(ps[2]), float(ps[3]), float(ps[4])))",
        "    elif k == 'PROJ_FRA': proj_h.append(('FRA', float(ps[1]), float(ps[2]), float(ps[3]), float(ps[4])))",
        "    elif k == 'PROJ_SWAP': proj_h.append(('SWAP', float(ps[1]), parse_pers(ps[2]), parse_pers(ps[3])))",
        "    elif k == 'PROJ_PIL': proj_p.append((float(ps[1]), float(ps[2])))",
        "    elif k == 'FX_BASIS': fx_rows.append(tuple(map(float, ps[1:])))",
        "def df_loglin(ts, lds, t):",
        "  if t <= 0.0: return 1.0",
        "  for i in range(len(ts) - 1):",
        "    if t <= ts[i + 1]:",
        "      w = (t - ts[i]) / (ts[i + 1] - ts[i])",
        "      return math.exp(lds[i] + w * (lds[i + 1] - lds[i]))",
        "  slope = (lds[-1] - lds[-2]) / (ts[-1] - ts[-2])",
        "  return math.exp(lds[-1] + slope * (t - ts[-1]))",
        "ois_ts, ois_lds = [0.0], [0.0]",
        "for h in ois_h:",
        "  if h[0] == 'DEP':",
        "    _, t1, t2, tau, r = h",
        "    df2 = df_loglin(ois_ts, ois_lds, t1) / (1.0 + r * tau)",
        "    ois_ts.append(t2); ois_lds.append(math.log(df2))",
        "  else:",
        "    _, sr, pers = h",
        "    t_end = pers[-1][1]",
        "    def obj(ld_new):",
        "      ts_c = ois_ts + [t_end]; lds_c = ois_lds + [ld_new]",
        "      fix = sum(sr * tau * df_loglin(ts_c, lds_c, t2) for (_, t2, tau) in pers)",
        "      flt = df_loglin(ts_c, lds_c, pers[0][0]) - df_loglin(ts_c, lds_c, t_end)",
        "      return flt - fix",
        "    sol = brentq(obj, -5.0, 1.0, xtol=1e-15, rtol=1e-15)",
        "    ois_ts.append(t_end); ois_lds.append(sol)",
        "pr_ts, pr_lds = [0.0], [0.0]",
        "for h in proj_h:",
        "  if h[0] in ('DEP', 'FRA'):",
        "    _, t1, t2, tau, r = h",
        "    df2 = df_loglin(pr_ts, pr_lds, t1) / (1.0 + r * tau)",
        "    pr_ts.append(t2); pr_lds.append(math.log(df2))",
        "  else:",
        "    _, sr, fix_p, flt_p = h",
        "    t_end = flt_p[-1][1]",
        "    fix_pv = sum(sr * tau * df_loglin(ois_ts, ois_lds, t2) for (_, t2, tau) in fix_p)",
        "    def obj_p(ld_new):",
        "      ts_c = pr_ts + [t_end]; lds_c = pr_lds + [ld_new]",
        "      flt_pv = 0.0",
        "      for (t1, t2, tau) in flt_p:",
        "        fwd = (df_loglin(ts_c, lds_c, t1) / df_loglin(ts_c, lds_c, t2) - 1.0) / tau",
        "        flt_pv += tau * fwd * df_loglin(ois_ts, ois_lds, t2)",
        "      return flt_pv - fix_pv",
        "    sol = brentq(obj_p, -5.0, 1.0, xtol=1e-15, rtol=1e-15)",
        "    pr_ts.append(t_end); pr_lds.append(sol)",
        "max_err = 0.0",
        "for i, (t, df_r) in enumerate(ois_p):",
        "  max_err = max(max_err, abs(df_r - math.exp(ois_lds[i + 1])))",
        "for i, (t, df_r) in enumerate(proj_p):",
        "  max_err = max(max_err, abs(df_r - math.exp(pr_lds[i + 1])))",
        "for (t, spot, fwd, p_base, p_quote_r) in fx_rows:",
        "  p_quote_p = (spot / fwd) * p_base",
        "  max_err = max(max_err, abs(p_quote_r - p_quote_p))",
        "r_ois_ts = [0.0] + [t for (t, _) in ois_p]; r_ois_lds = [0.0] + [math.log(d) for (_, d) in ois_p]",
        "r_pr_ts = [0.0] + [t for (t, _) in proj_p]; r_pr_lds = [0.0] + [math.log(d) for (_, d) in proj_p]",
        "max_rep = 0.0",
        "for h in ois_h:",
        "  if h[0] == 'DEP':",
        "    _, t1, t2, tau, r = h",
        "    max_rep = max(max_rep, abs(df_loglin(r_ois_ts, r_ois_lds, t2) * (1.0 + r * tau) - df_loglin(r_ois_ts, r_ois_lds, t1)))",
        "  else:",
        "    _, sr, pers = h",
        "    fix = sum(sr * tau * df_loglin(r_ois_ts, r_ois_lds, t2) for (_, t2, tau) in pers)",
        "    flt = df_loglin(r_ois_ts, r_ois_lds, pers[0][0]) - df_loglin(r_ois_ts, r_ois_lds, pers[-1][1])",
        "    max_rep = max(max_rep, abs(flt - fix))",
        "for h in proj_h:",
        "  if h[0] in ('DEP', 'FRA'):",
        "    _, t1, t2, tau, r = h",
        "    max_rep = max(max_rep, abs(df_loglin(r_pr_ts, r_pr_lds, t2) * (1.0 + r * tau) - df_loglin(r_pr_ts, r_pr_lds, t1)))",
        "  else:",
        "    _, sr, fix_p, flt_p = h",
        "    fix_pv = sum(sr * tau * df_loglin(r_ois_ts, r_ois_lds, t2) for (_, t2, tau) in fix_p)",
        "    flt_pv = sum((df_loglin(r_pr_ts, r_pr_lds, t1) / df_loglin(r_pr_ts, r_pr_lds, t2) - 1.0) * df_loglin(r_ois_ts, r_ois_lds, t2) for (t1, t2, _) in flt_p)",
        "    max_rep = max(max_rep, abs(flt_pv - fix_pv))",
        "with open(sys.argv[2], 'w') as out:",
        "  if max_err < 1e-11 and max_rep < 1e-11:",
        "    out.write(f'OK SciPy brentq OIS + dual-curve IBOR + CIP FX-basis bootstrap (max_df_err={max_err:.2e}, max_reprice={max_rep:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL max_df_err={max_err:.3e} max_reprice={max_rep:.3e}\\n')"
      ]
    in
      runPythonOracleCase (c, "yield-curve-bootstrap-scipy-brentq", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 3: credit-curve-isda-cds-scipy-quad ---- *)

  fun case3CreditCurveIsdaCdsScipyQuad (c : ctx) : unit =
    let
      fun buildData () =
        let
          val asOf = ymd (2026, 1, 5)
          val dc = BusinessCalendar.Act365Fixed
          val rFlat = 0.04
          val recov = 0.40
          val discFlat = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = rFlat, dayCount = dc}
          val mats = [
            ("1Y", addYears (asOf, 1), 60.0),
            ("3Y", addYears (asOf, 3), 85.0),
            ("5Y", addYears (asOf, 5), 110.0),
            ("7Y", addYears (asOf, 7), 130.0),
            ("10Y", addYears (asOf, 10), 150.0)
          ]
          fun mkQs (accr : bool) : CreditCurve.cds_quote list =
            List.map (fn (lbl, mat, sp) => {
              tenorLabel = lbl, maturity = mat, parSpreadBps = sp, runningCouponBps = 100.0,
              paymentTenor = BusinessCalendar.TenorMonths 3,
              calendar = BusinessCalendar.isoWeekends, roll = BusinessCalendar.Unadjusted,
              dayCount = BusinessCalendar.Act360, accruedOnDefault = accr
            }) mats
          val ccAccr = CreditCurve.bootstrapCds {
            entityId = "CORP-A", currency = Money.usd, asOf = asOf,
            recoveryRate = recov, discountCurve = discFlat, quotes = mkQs true
          }
          val ccNoAccr = CreditCurve.bootstrapCds {
            entityId = "CORP-N", currency = Money.usd, asOf = asOf,
            recoveryRate = recov, discountCurve = discFlat, quotes = mkQs false
          }
          val m0 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (Market.empty asOf, discFlat), Money.usd, "USD-OIS")
          val m = Market.withCreditCurve (Market.withCreditCurve (m0, ccAccr), ccNoAccr)
          val d5y = addYears (asOf, 5)
          val cdsSched5y = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
          fun evalMetrics (eid, accr) =
            Pricing.cdsMetrics {market = m, fixings = Market.emptyFixings} (Instrument.CreditDefaultSwap {
              referenceEntityId = eid, currency = Money.usd, side = Instrument.ProtectionBuyer,
              notional = 10000000.0, runningCouponBps = 100.0,
              schedule = cdsSched5y, dayCount = BusinessCalendar.Act360,
              discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = accr
            })
          val cmAccr = evalMetrics ("CORP-A", true)
          val cmNoAccr = evalMetrics ("CORP-N", false)

          fun schedIntervalsStr (mat : CivilDate.t) : string =
            let
              val ds = BusinessCalendar.generateSchedule (makeSched (asOf, mat, BusinessCalendar.TenorMonths 3, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted))
              fun go [] = []
                | go [_] = []
                | go (a :: (rest as b :: _)) =
                    (fmtReal (YieldCurve.yearFrac (discFlat, a)) ^ ","
                     ^ fmtReal (YieldCurve.yearFrac (discFlat, b)) ^ ","
                     ^ fmtReal (BusinessCalendar.yearFraction BusinessCalendar.Act360 (a, b))) :: go rest
            in
              String.concatWith ";" (go ds)
            end

          val quoteLines = List.map (fn (_, mat, sp) =>
            "QUOTE|" ^ fmtReal (YieldCurve.yearFrac (discFlat, mat)) ^ "|" ^ fmtReal sp ^ "|" ^ schedIntervalsStr mat) mats
          fun knotLines (tag, cc) =
            Vector.foldr (fn ((d, h), acc) =>
              (tag ^ "|" ^ fmtReal (YieldCurve.yearFrac (discFlat, d)) ^ "|" ^ fmtReal h) :: acc) [] (CreditCurve.knots cc)
          fun metLine (tag, cm : Pricing.cds_metrics) =
            tag ^ "|" ^ fmtReal (#protectionLegPv cm) ^ "|" ^ fmtReal (#premiumLegPv cm)
            ^ "|" ^ fmtReal (#rpv01 cm) ^ "|" ^ fmtReal (#parSpreadBps cm) ^ "|" ^ fmtReal (#cleanNpv cm)
        in
          String.concatWith "\n" (
            quoteLines
            @ knotLines ("KNOT_ACCR", ccAccr)
            @ knotLines ("KNOT_NOACCR", ccNoAccr)
            @ [metLine ("MET_ACCR", cmAccr), metLine ("MET_NOACCR", cmNoAccr)]
          ) ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys, math",
        "from scipy.integrate import quad",
        "from scipy.optimize import brentq",
        "r_flat = 0.04; recov = 0.40; lgd = 1.0 - recov",
        "quotes, k_accr, k_noaccr = [], [], []",
        "mets = {}",
        "def parse_iv(s): return [tuple(map(float, p.split(','))) for p in s.split(';') if p]",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    ps = line.strip().split('|')",
        "    if ps[0] == 'QUOTE': quotes.append((float(ps[1]), float(ps[2]), parse_iv(ps[3])))",
        "    elif ps[0] == 'KNOT_ACCR': k_accr.append((float(ps[1]), float(ps[2])))",
        "    elif ps[0] == 'KNOT_NOACCR': k_noaccr.append((float(ps[1]), float(ps[2])))",
        "    elif ps[0] in ('MET_ACCR', 'MET_NOACCR'): mets[ps[0]] = tuple(map(float, ps[1:]))",
        "def surv_and_haz(knots, u):",
        "  cum = 0.0; t_prev = 0.0",
        "  for (tk, lam) in knots:",
        "    if u <= tk:",
        "      return math.exp(-(cum + lam * (u - t_prev))), lam",
        "    cum += lam * (tk - t_prev); t_prev = tk",
        "  lam = knots[-1][1]",
        "  return math.exp(-(cum + lam * (u - t_prev))), lam",
        "def cds_legs(knots, ivs, accr):",
        "  prot = 0.0; rpv01 = 0.0",
        "  pts_k = [tk for (tk, _) in knots]",
        "  for (t1, t2, tau) in ivs:",
        "    subs = sorted(set([t1, t2] + [tk for tk in pts_k if t1 + 1e-12 < tk < t2 - 1e-12]))",
        "    for a, b in zip(subs[:-1], subs[1:]):",
        "      p_sub, _ = quad(lambda u: lgd * math.exp(-r_flat * u) * surv_and_haz(knots, u)[1] * surv_and_haz(knots, u)[0], a, b, epsabs=1e-14, epsrel=1e-13)",
        "      prot += p_sub",
        "      if accr:",
        "        a_sub, _ = quad(lambda u: (tau / (t2 - t1)) * (u - t1) * math.exp(-r_flat * u) * surv_and_haz(knots, u)[1] * surv_and_haz(knots, u)[0], a, b, epsabs=1e-14, epsrel=1e-13)",
        "        rpv01 += a_sub",
        "    s2, _ = surv_and_haz(knots, t2)",
        "    rpv01 += tau * math.exp(-r_flat * t2) * s2",
        "  return prot, rpv01",
        "def strip(accr):",
        "  knots = []",
        "  for (t_mat, sp_bps, ivs) in quotes:",
        "    sp = sp_bps * 1e-4",
        "    def obj(lam):",
        "      prot, rpv = cds_legs(knots + [(t_mat, lam)], ivs, accr)",
        "      return prot - sp * rpv",
        "    lam_sol = brentq(obj, 1e-9, 5.0, xtol=1e-14, rtol=1e-14)",
        "    knots.append((t_mat, lam_sol))",
        "  return knots",
        "py_accr = strip(True); py_noaccr = strip(False)",
        "max_haz_err = max(max(abs(a[1] - b[1]) for a, b in zip(k_accr, py_accr)), max(abs(a[1] - b[1]) for a, b in zip(k_noaccr, py_noaccr)))",
        "notional = 10000000.0; run_sp = 0.01",
        "max_met_rel = 0.0",
        "for (tag, py_k, accr) in [('MET_ACCR', py_accr, True), ('MET_NOACCR', py_noaccr, False)]:",
        "  prot1, rpv1 = cds_legs(py_k, quotes[2][2], accr)",
        "  exp_prot = notional * prot1",
        "  exp_prem = notional * run_sp * rpv1",
        "  exp_rpv01 = notional * 1e-4 * rpv1",
        "  exp_par = (prot1 / rpv1) * 1e4",
        "  exp_clean = exp_prot - exp_prem",
        "  got = mets[tag]",
        "  for g, e in zip(got, (exp_prot, exp_prem, exp_rpv01, exp_par, exp_clean)):",
        "    max_met_rel = max(max_met_rel, abs(g - e) / max(1.0, abs(e)))",
        "with open(sys.argv[2], 'w') as out:",
        "  if max_haz_err < 1e-9 and max_met_rel < 1e-9:",
        "    out.write(f'OK SciPy quad+brentq ISDA CDS bootstrap & metrics accrued=T/F (haz_err={max_haz_err:.2e}, met_rel={max_met_rel:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL haz_err={max_haz_err:.3e} met_rel={max_met_rel:.3e}\\n')"
      ]
    in
      runPythonOracleCase (c, "credit-curve-isda-cds-scipy-quad", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 4: vol-surface-svi-sabr-mpmath ---- *)

  fun case4VolSurfaceSviSabrMpmath (c : ctx) : unit =
    let
      fun buildData () =
        let
          val asOf = ymd (2026, 1, 5)
          val dc = BusinessCalendar.Act365Fixed
          val sviP : VolSurface.svi_params = {a = 0.02, b = 0.12, rho = ~0.5, m = 0.05, sigma = 0.15}
          val sviKs = [~0.40, ~0.15, 0.0, 0.05, 0.25, 0.50]
          val sabrB05 : VolSurface.sabr_params = {alpha = 0.05, beta = 0.5, rho = ~0.3, nu = 0.4}
          val sabrB10 : VolSurface.sabr_params = {alpha = 0.20, beta = 1.0, rho = ~0.4, nu = 0.5}
          val sabrN0 : VolSurface.sabr_params = {alpha = 0.008, beta = 0.0, rho = ~0.2, nu = 0.35}
          val sabrN05 : VolSurface.sabr_params = {alpha = 0.05, beta = 0.5, rho = ~0.25, nu = 0.40}

          val sviLines = List.map (fn k =>
            "SVI|" ^ fmtReal k ^ "|" ^ fmtReal (VolSurface.sviTotalVariance sviP k)) sviKs
          val sabrBLines =
            List.map (fn k =>
              "SABR_B|0.05|0.5|-0.3|0.4|0.04|" ^ fmtReal k ^ "|2.0|"
              ^ fmtReal (VolSurface.sabrImpliedVolBlack sabrB05 {forward = 0.04, strike = k, expiry = 2.0}))
              [0.02, 0.03, 0.04, 0.04 * (1.0 + 1.0e~7), 0.05, 0.06]
            @ List.map (fn k =>
              "SABR_B|0.20|1.0|-0.4|0.5|100.0|" ^ fmtReal k ^ "|1.0|"
              ^ fmtReal (VolSurface.sabrImpliedVolBlack sabrB10 {forward = 100.0, strike = k, expiry = 1.0}))
              [80.0, 100.0, 100.0 * (1.0 - 1.0e~7), 120.0]
          val sabrNLines =
            List.map (fn k =>
              "SABR_N|0.008|0.0|-0.2|0.35|-0.005|" ^ fmtReal k ^ "|3.0|"
              ^ fmtReal (VolSurface.sabrImpliedVolNormal sabrN0 {forward = ~0.005, strike = k, expiry = 3.0}))
              [~0.015, ~0.005, ~0.005 + 1.0e~8, 0.005, 0.015]
            @ List.map (fn k =>
              "SABR_N|0.05|0.5|-0.25|0.40|0.04|" ^ fmtReal k ^ "|2.0|"
              ^ fmtReal (VolSurface.sabrImpliedVolNormal sabrN05 {forward = 0.04, strike = k, expiry = 2.0}))
              [0.02, 0.04, 0.04 * (1.0 + 1.0e~7), 0.06]
          val convPairs = [
            (100.0, 100.0, 1.0, 0.20),
            (100.0, 85.0, 2.0, 0.25),
            (0.04, 0.035, 2.0, 0.22)
          ]
          val convLines = List.map (fn (fwd, strk, t, vb) =>
            let
              val fb = VolSurface.flatBlack {id = "B", asOf = asOf, dayCount = dc, vol = vb}
              val vn = VolSurface.impliedVolNormal fb {expiry = t, forward = fwd, strike = strk}
              val fnS = VolSurface.flatNormal {id = "N", asOf = asOf, dayCount = dc, normalVol = vn}
              val vbBack = VolSurface.impliedVolBlack fnS {expiry = t, forward = fwd, strike = strk}
            in
              "CONV|" ^ fmtReal fwd ^ "|" ^ fmtReal strk ^ "|" ^ fmtReal t ^ "|" ^ fmtReal vb
              ^ "|" ^ fmtReal vn ^ "|" ^ fmtReal vbBack
            end) convPairs
        in
          String.concatWith "\n" (sviLines @ sabrBLines @ sabrNLines @ convLines) ^ "\n"
        end

      fun checkArb () =
        let
          val asOf = ymd (2026, 1, 5)
          val dc = BusinessCalendar.Act365Fixed
          val cleanSurf = VolSurface.fromSviSlices {
            id = "SVI-CLEAN", asOf = asOf, dayCount = dc,
            slices = Vector.fromList [
              {expiry = 0.5, forward = 100.0, params = {a = 0.015, b = 0.05, rho = ~0.30, m = 0.0, sigma = 0.20}},
              {expiry = 1.0, forward = 102.0, params = {a = 0.032, b = 0.09, rho = ~0.30, m = 0.0, sigma = 0.22}},
              {expiry = 2.0, forward = 106.0, params = {a = 0.068, b = 0.16, rho = ~0.30, m = 0.0, sigma = 0.25}}
            ]
          }
          val cleanArb = VolSurface.checkArbitrage cleanSurf {
            expiries = Vector.fromList [0.5, 1.0, 2.0],
            forwards = Vector.fromList [100.0, 102.0, 106.0],
            logMoneynessGrid = Vector.fromList [~0.3, ~0.15, 0.0, 0.15, 0.3]
          }
          val badSurf = VolSurface.fromStrikeGrid {
            id = "CAL-ARB", asOf = asOf, dayCount = dc, quoteType = VolSurface.LognormalBlack,
            expiries = Vector.fromList [0.5, 1.0],
            forwards = Vector.fromList [100.0, 100.0],
            strikes = Vector.fromList [80.0, 100.0, 120.0],
            vols = Vector.fromList [Vector.fromList [0.40, 0.40, 0.40], Vector.fromList [0.20, 0.20, 0.20]]
          }
          val badArb = VolSurface.checkArbitrage badSurf {
            expiries = Vector.fromList [0.5, 1.0],
            forwards = Vector.fromList [100.0, 100.0],
            logMoneynessGrid = Vector.fromList [~0.1, 0.0, 0.1]
          }
        in
          (#calendarFree cleanArb andalso #butterflyFree cleanArb andalso not (#calendarFree badArb),
           "checkArbitrage clean=T planted=F")
        end

      val pyScript = String.concatWith "\n" [
        "import sys",
        "import mpmath as mp",
        "mp.mp.dps = 50",
        "def ncdf(x): return mp.mpf('0.5') * (1 + mp.erf(x / mp.sqrt(2)))",
        "def npdf(x): return mp.exp(-x * x / 2) / mp.sqrt(2 * mp.pi)",
        "def z_over_x(z, rho):",
        "  if abs(z) < mp.mpf('1e-12'):",
        "    return 1 - rho * z / 2 + (2 - 3 * rho * rho) * z * z / 12",
        "  rad = mp.sqrt(1 - 2 * rho * z + z * z)",
        "  xz = mp.log((rad + z - rho) / (1 - rho))",
        "  return z / xz",
        "def sabr_black(a, b, r, nu, F, K, T):",
        "  om = 1 - b",
        "  if abs(F - K) < mp.mpf('1e-18') * F:",
        "    fom = F ** om",
        "    return (a / fom) * (1 + (om*om/24 * a*a/(fom*fom) + r*b*nu*a/(4*fom) + (2-3*r*r)*nu*nu/24) * T)",
        "  lfk = mp.log(F / K)",
        "  fk_h = (F * K) ** (om / 2)",
        "  d1 = fk_h * (1 + om*om/24 * lfk**2 + om**4/1920 * lfk**4)",
        "  z = (nu / a) * fk_h * lfk",
        "  tc = 1 + (om*om/24 * a*a/(fk_h*fk_h) + r*b*nu*a/(4*fk_h) + (2-3*r*r)*nu*nu/24) * T",
        "  return (a / d1) * z_over_x(z, r) * tc",
        "def sabr_normal(a, b, r, nu, F, K, T):",
        "  if b == 0:",
        "    z = (nu / a) * (F - K)",
        "    return a * z_over_x(z, r) * (1 + (2 - 3*r*r) * nu*nu / 24 * T)",
        "  om = 1 - b",
        "  fk_om = (F * K) ** (om / 2)",
        "  if abs(F - K) < mp.mpf('1e-18') * F:",
        "    lead = F ** b; integ = mp.mpf('0')",
        "  else:",
        "    integ = (F**om - K**om) / om if om != 0 else mp.log(F / K)",
        "    lead = (F - K) / integ",
        "  z = (nu / a) * integ",
        "  c1 = b * (b - 2) / 24 * a*a / (fk_om * fk_om)",
        "  c2 = r * b * nu * a / (4 * fk_om)",
        "  c3 = (2 - 3*r*r) * nu*nu / 24",
        "  return a * lead * z_over_x(z, r) * (1 + (c1 + c2 + c3) * T)",
        "def black76_call(F, K, v, T):",
        "  s = v * mp.sqrt(T); d1 = (mp.log(F/K) + s*s/2)/s; d2 = d1 - s",
        "  return F * ncdf(d1) - K * ncdf(d2)",
        "def bach_call(F, K, vn, T):",
        "  s = vn * mp.sqrt(T); d = (F - K) / s",
        "  return (F - K) * ncdf(d) + s * npdf(d)",
        "max_err = mp.mpf('0')",
        "n_chk = 0",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    ps = line.strip().split('|')",
        "    if ps[0] == 'SVI':",
        "      k, got = mp.mpf(ps[1]), mp.mpf(ps[2])",
        "      ref = mp.mpf('0.02') + mp.mpf('0.12') * (mp.mpf('-0.5') * (k - mp.mpf('0.05')) + mp.sqrt((k - mp.mpf('0.05'))**2 + mp.mpf('0.15')**2))",
        "      max_err = max(max_err, abs(got - ref)); n_chk += 1",
        "    elif ps[0] == 'SABR_B':",
        "      a, b, r, nu, F, K, T, got = [mp.mpf(x) for x in ps[1:]]",
        "      ref = sabr_black(a, b, r, nu, F, K, T)",
        "      max_err = max(max_err, abs(got - ref)); n_chk += 1",
        "    elif ps[0] == 'SABR_N':",
        "      a, b, r, nu, F, K, T, got = [mp.mpf(x) for x in ps[1:]]",
        "      ref = sabr_normal(a, b, r, nu, F, K, T)",
        "      max_err = max(max_err, abs(got - ref)); n_chk += 1",
        "    elif ps[0] == 'CONV':",
        "      F, K, T, vb, vn_r, vb_back = [mp.mpf(x) for x in ps[1:]]",
        "      target = black76_call(F, K, vb, T)",
        "      vn_ref = mp.findroot(lambda vn: bach_call(F, K, vn, T) - target, vb * F)",
        "      max_err = max(max_err, abs(vn_r - vn_ref) / max(mp.mpf('1'), abs(vn_ref)), abs(vb_back - vb)); n_chk += 2",
        "with open(sys.argv[2], 'w') as out:",
        "  if float(max_err) < 1e-11:",
        "    out.write(f'OK 50-digit mpmath SVI, Black/Normal SABR (ATM & neg strikes) & Black<->Normal ({n_chk} checks, max_err={float(max_err):.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL max_err={float(max_err):.3e} >= 1e-11\\n')"
      ]
    in
      runPythonOracleCase (c, "vol-surface-svi-sabr-mpmath", buildData, pyScript, checkArb)
    end

  (* ---- Case 5: higham-correlation-numpy-scipy ---- *)

  fun case5HighamCorrelationNumpyScipy (c : ctx) : unit =
    let
      fun buildData () =
        let
          fun matFromLists rows = LinAlg.fromRows (Vector.fromList (List.map Vector.fromList rows))
          val m3Raw = matFromLists [
            [1.0, 0.9, 0.9],
            [0.9, 1.0, ~0.9],
            [0.9, ~0.9, 1.0]
          ]
          val m5Raw = matFromLists [
            [1.0, 0.95, 0.85, 0.80, ~0.70],
            [0.91, 1.0, 0.90, ~0.85, 0.75],
            [0.85, 0.90, 1.0, 0.80, 0.80],
            [0.80, ~0.85, 0.80, 1.0, ~0.90],
            [~0.70, 0.75, 0.80, ~0.90, 1.0]
          ]
          val cm3 = Market.nearestCorrelationMatrix {maxIters = 500, tol = 1.0e~13} (Vector.fromList ["A", "B", "C"], m3Raw)
          val cm5 = Market.nearestCorrelationMatrix {maxIters = 500, tol = 1.0e~13} (Vector.fromList ["F1", "F2", "F3", "F4", "F5"], m5Raw)
          fun matToStr (m : LinAlg.mat) : string =
            let
              val n = LinAlg.rows m
              val rows = List.tabulate (n, fn i =>
                String.concatWith "," (List.tabulate (n, fn j => fmtReal (LinAlg.sub (m, i, j)))))
            in
              String.concatWith ";" rows
            end
        in
          String.concatWith "\n" [
            "CASE|3|" ^ matToStr m3Raw ^ "|" ^ matToStr (Market.correlationMatrix cm3) ^ "|" ^ matToStr (Market.choleskyFactor cm3),
            "CASE|5|" ^ matToStr m5Raw ^ "|" ^ matToStr (Market.correlationMatrix cm5) ^ "|" ^ matToStr (Market.choleskyFactor cm5)
          ] ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys",
        "import numpy as np",
        "def parse_mat(s): return np.array([[float(x) for x in r.split(',')] for r in s.split(';')])",
        "def higham(A, max_iter=1000, tol=1e-13):",
        "  Y = 0.5 * (A + A.T)",
        "  dS = np.zeros_like(Y)",
        "  for _ in range(max_iter):",
        "    R = Y - dS",
        "    w, V = np.linalg.eigh(0.5 * (R + R.T))",
        "    X = (V * np.maximum(w, 0.0)) @ V.T",
        "    X = 0.5 * (X + X.T)",
        "    dS = X - R",
        "    Y_new = X.copy()",
        "    np.fill_diagonal(Y_new, 1.0)",
        "    if np.linalg.norm(Y_new - Y, 'fro') <= tol:",
        "      Y = Y_new; break",
        "    Y = Y_new",
        "  w, V = np.linalg.eigh(0.5 * (Y + Y.T))",
        "  Y = (V * np.maximum(w, 0.0)) @ V.T",
        "  d = np.sqrt(np.diag(Y))",
        "  Y = Y / np.outer(d, d)",
        "  np.fill_diagonal(Y, 1.0)",
        "  return 0.5 * (Y + Y.T)",
        "max_chol = 0.0; max_frob = 0.0; min_eig = 1.0",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    _, n_s, raw_s, sig_s, l_s = line.strip().split('|')",
        "    A = parse_mat(raw_s); S_r = parse_mat(sig_s); L_r = parse_mat(l_s)",
        "    S_py = higham(A)",
        "    max_chol = max(max_chol, float(np.max(np.abs(L_r @ L_r.T - S_r))))",
        "    max_frob = max(max_frob, float(np.linalg.norm(S_r - S_py, 'fro')))",
        "    min_eig = min(min_eig, float(np.min(np.linalg.eigvalsh(S_r))))",
        "with open(sys.argv[2], 'w') as out:",
        "  if max_chol < 1e-11 and max_frob < 1e-8 and min_eig >= -1e-11:",
        "    out.write(f'OK NumPy eigh Higham(2002) projection 3x3 & 5x5 (chol_inf={max_chol:.2e}, frob={max_frob:.2e}, min_eig={min_eig:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL chol_inf={max_chol:.3e} frob={max_frob:.3e} min_eig={min_eig:.3e}\\n')"
      ]
    in
      runPythonOracleCase (c, "higham-correlation-numpy-scipy", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 6: bsm-gk-bachelier-sympy-mpmath ---- *)

  fun case6BsmGkBachelierSympyMpmath (c : ctx) : unit =
    let
      fun buildData () =
        let
          val bsmC = Pricing.blackScholes {optionKind = Instrument.Call, spot = 105.0, strike = 100.0, rate = 0.045, divYield = 0.025, vol = 0.24, expiry = 1.35}
          val bsmP = Pricing.blackScholes {optionKind = Instrument.Put, spot = 105.0, strike = 100.0, rate = 0.045, divYield = 0.025, vol = 0.24, expiry = 1.35}
          val gkC = Pricing.garmanKohlhagen {optionKind = Instrument.Call, spot = 1.12, strike = 1.10, domRate = 0.04, forRate = 0.015, vol = 0.11, expiry = 0.75}
          val gkP = Pricing.garmanKohlhagen {optionKind = Instrument.Put, spot = 1.12, strike = 1.10, domRate = 0.04, forRate = 0.015, vol = 0.11, expiry = 0.75}
          val b76C = Pricing.black76 {optionKind = Instrument.Call, forward = 0.042, strike = 0.045, discountFactor = 0.92, vol = 0.28, expiry = 2.0}
          val b76P = Pricing.black76 {optionKind = Instrument.Put, forward = 0.042, strike = 0.045, discountFactor = 0.92, vol = 0.28, expiry = 2.0}
          val bachC = Pricing.bachelier {optionKind = Instrument.Call, forward = ~0.005, strike = ~0.002, discountFactor = 0.92, normalVol = 0.0085, expiry = 2.0}
          val bachP = Pricing.bachelier {optionKind = Instrument.Put, forward = ~0.005, strike = ~0.002, discountFactor = 0.92, normalVol = 0.0085, expiry = 2.0}
          val ivCases = [
            ("C", Instrument.Call, 100.0, 100.0, 0.95, 1.0, 0.20),
            ("P", Instrument.Put, 100.0, 80.0, 0.90, 2.0, 0.35),
            ("C", Instrument.Call, 100.0, 130.0, 0.92, 1.5, 0.42),
            ("P", Instrument.Put, 0.045, 0.050, 0.88, 3.0, 0.28)
          ]
          fun fmtOptGreeks (tag : string, g : Pricing.option_greeks) : string =
            let
              val fr = case #foreignRho g of SOME x => fmtReal x | NONE => "NONE"
            in
              String.concatWith "|" [
                tag, fmtReal (#price g), fmtReal (#delta g), fmtReal (#gamma g),
                fmtReal (#vega g), fmtReal (#thetaPerDay g), fmtReal (#rho g),
                fr, fmtReal (#vanna g), fmtReal (#volga g)
              ]
            end
          val ivLines = List.map (fn (kTag, kind, fwd, strk, df, t, vTrue) =>
            let
              val px = #price (Pricing.black76 {optionKind = kind, forward = fwd, strike = strk, discountFactor = df, vol = vTrue, expiry = t})
              val ivRec = Pricing.impliedVolBlack {optionKind = kind, forward = fwd, strike = strk, discountFactor = df, expiry = t, targetPrice = px}
            in
              String.concatWith "|" ["IV", kTag, fmtReal fwd, fmtReal strk, fmtReal df, fmtReal t, fmtReal vTrue, fmtReal ivRec]
            end) ivCases
        in
          String.concatWith "\n" ([
            fmtOptGreeks ("BSM_C", bsmC),
            fmtOptGreeks ("BSM_P", bsmP),
            fmtOptGreeks ("GK_C", gkC),
            fmtOptGreeks ("GK_P", gkP),
            String.concatWith "|" ["B76_C", fmtReal (#price b76C), fmtReal (#deltaFwd b76C), fmtReal (#gammaFwd b76C), fmtReal (#vega b76C)],
            String.concatWith "|" ["B76_P", fmtReal (#price b76P), fmtReal (#deltaFwd b76P), fmtReal (#gammaFwd b76P), fmtReal (#vega b76P)],
            String.concatWith "|" ["BACH_C", fmtReal (#price bachC), fmtReal (#deltaFwd bachC), fmtReal (#gammaFwd bachC), fmtReal (#normalVega bachC)],
            String.concatWith "|" ["BACH_P", fmtReal (#price bachP), fmtReal (#deltaFwd bachP), fmtReal (#gammaFwd bachP), fmtReal (#normalVega bachP)]
          ] @ ivLines) ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys",
        "import sympy as sp",
        "import mpmath as mp",
        "mp.mp.dps = 50",
        "S, K, r, q, v, T, df = sp.symbols('S K r q v T df', real=True, positive=True)",
        "Fn, Kn = sp.symbols('Fn Kn', real=True)",
        "N = lambda x: sp.Rational(1, 2) * (1 + sp.erf(x / sp.sqrt(2)))",
        "d1 = (sp.log(S / K) + (r - q + v**2 / 2) * T) / (v * sp.sqrt(T))",
        "d2 = d1 - v * sp.sqrt(T)",
        "bsm_call = S * sp.exp(-q * T) * N(d1) - K * sp.exp(-r * T) * N(d2)",
        "bsm_put = K * sp.exp(-r * T) * N(-d2) - S * sp.exp(-q * T) * N(-d1)",
        "def diff_bsm(expr):",
        "  dS = sp.diff(expr, S); dv = sp.diff(expr, v)",
        "  return [expr, dS, sp.diff(dS, S), dv, -sp.diff(expr, T) / 365, sp.diff(expr, r), sp.diff(expr, q), sp.diff(dS, v), sp.diff(dv, v)]",
        "call_exprs = diff_bsm(bsm_call); put_exprs = diff_bsm(bsm_put)",
        "def eval_bsm(exprs, subs_dict, with_frho):",
        "  return [None if (i == 6 and not with_frho) else mp.mpf(str(e.subs(subs_dict).evalf(50))) for i, e in enumerate(exprs)]",
        "b76_d1 = (sp.log(S / K) + v**2 / 2 * T) / (v * sp.sqrt(T)); b76_d2 = b76_d1 - v * sp.sqrt(T)",
        "b76_call = df * (S * N(b76_d1) - K * N(b76_d2))",
        "b76_put = df * (K * N(-b76_d2) - S * N(-b76_d1))",
        "def sym_fwd(expr, subs_dict):",
        "  dS = sp.diff(expr, S)",
        "  return [mp.mpf(str(e.subs(subs_dict).evalf(50))) for e in [expr, dS, sp.diff(dS, S), sp.diff(expr, v)]]",
        "bn_d = (Fn - Kn) / (v * sp.sqrt(T))",
        "bn_pdf = sp.exp(-bn_d**2 / 2) / sp.sqrt(2 * sp.pi)",
        "bach_call = df * ((Fn - Kn) * N(bn_d) + v * sp.sqrt(T) * bn_pdf)",
        "bach_put = df * ((Kn - Fn) * N(-bn_d) + v * sp.sqrt(T) * bn_pdf)",
        "def sym_bach(expr, subs_dict):",
        "  dF = sp.diff(expr, Fn)",
        "  return [mp.mpf(str(e.subs(subs_dict).evalf(50))) for e in [expr, dF, sp.diff(dF, Fn), sp.diff(expr, v)]]",
        "s_bsm = {S: sp.Rational(105), K: sp.Rational(100), r: sp.Rational(45, 1000), q: sp.Rational(25, 1000), v: sp.Rational(24, 100), T: sp.Rational(135, 100)}",
        "s_gk = {S: sp.Rational(112, 100), K: sp.Rational(110, 100), r: sp.Rational(4, 100), q: sp.Rational(15, 1000), v: sp.Rational(11, 100), T: sp.Rational(75, 100)}",
        "s_b76 = {S: sp.Rational(42, 1000), K: sp.Rational(45, 1000), df: sp.Rational(92, 100), v: sp.Rational(28, 100), T: sp.Rational(2)}",
        "s_bach = {Fn: sp.Rational(-5, 1000), Kn: sp.Rational(-2, 1000), df: sp.Rational(92, 100), v: sp.Rational(85, 10000), T: sp.Rational(2)}",
        "refs = {",
        "  'BSM_C': eval_bsm(call_exprs, s_bsm, False), 'BSM_P': eval_bsm(put_exprs, s_bsm, False),",
        "  'GK_C': eval_bsm(call_exprs, s_gk, True), 'GK_P': eval_bsm(put_exprs, s_gk, True),",
        "  'B76_C': sym_fwd(b76_call, s_b76), 'B76_P': sym_fwd(b76_put, s_b76),",
        "  'BACH_C': sym_bach(bach_call, s_bach), 'BACH_P': sym_bach(bach_put, s_bach)",
        "}",
        "max_err = mp.mpf('0'); n_chk = 0",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    ps = line.strip().split('|')",
        "    tag = ps[0]",
        "    if tag in refs:",
        "      for g_s, ref in zip(ps[1:], refs[tag]):",
        "        if ref is None:",
        "          assert g_s == 'NONE'",
        "        else:",
        "          g = mp.mpf(g_s)",
        "          err = abs(g - ref) / max(mp.mpf('1'), abs(ref))",
        "          max_err = max(max_err, err); n_chk += 1",
        "    elif tag == 'IV':",
        "      v_true, v_rec = mp.mpf(ps[6]), mp.mpf(ps[7])",
        "      max_err = max(max_err, abs(v_rec - v_true)); n_chk += 1",
        "with open(sys.argv[2], 'w') as out:",
        "  if float(max_err) < 1e-10:",
        "    out.write(f'OK SymPy symbolic derivatives evaluated in 50-digit mpmath across BSM/GK/Black76/Bachelier/IV ({n_chk} checks, max_err={float(max_err):.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL max_err={float(max_err):.3e} >= 1e-10\\n')"
      ]
    in
      runPythonOracleCase (c, "bsm-gk-bachelier-sympy-mpmath", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 7: heston-little-trap-mpmath ---- *)

  fun case7HestonLittleTrapMpmath (c : ctx) : unit =
    let
      fun buildData () =
        let
          val cases = [
            ("C", Instrument.Call, 0.04, 2.0, 0.04, 0.5, ~0.7, 100.0, 100.0, 0.05, 0.02, 0.25),
            ("C", Instrument.Call, 0.04, 2.0, 0.04, 0.5, ~0.7, 100.0, 100.0, 0.05, 0.02, 1.0),
            ("P", Instrument.Put,  0.04, 2.0, 0.04, 0.5, ~0.7, 100.0, 100.0, 0.05, 0.02, 1.0),
            ("C", Instrument.Call, 0.04, 1.5, 0.04, 0.4, ~0.6, 100.0, 100.0, 0.04, 0.01, 15.0),
            ("C", Instrument.Call, 0.06, 1.0, 0.05, 0.7, ~0.8, 100.0,  60.0, 0.05, 0.01, 2.0),
            ("C", Instrument.Call, 0.06, 1.0, 0.05, 0.7, ~0.8, 100.0, 140.0, 0.05, 0.01, 2.0),
            ("C", Instrument.Call, 0.09, 0.4, 0.09, 0.8,  0.65, 100.0, 105.0, 0.02, 0.0, 5.0)
          ]
        in
          String.concatWith "\n" (List.map (fn (kTag, kind, v0, kappa, theta, xi, rho, s, k, r, q, t) =>
            let
              val px = Pricing.hestonEuropean {v0 = v0, kappa = kappa, theta = theta, xi = xi, rho = rho} {
                optionKind = kind, spot = s, strike = k, rate = r, divYield = q, expiry = t
              }
            in
              String.concatWith "|" [
                kTag, fmtReal v0, fmtReal kappa, fmtReal theta, fmtReal xi, fmtReal rho,
                fmtReal s, fmtReal k, fmtReal r, fmtReal q, fmtReal t, fmtReal px
              ]
            end) cases) ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys",
        "import mpmath as mp",
        "mp.mp.dps = 30",
        "def heston_lewis(kind, v0, kappa, theta, xi, rho, S, K, r, q, T):",
        "  F = S * mp.exp((r - q) * T)",
        "  k_log = mp.log(F / K)",
        "  def phi(z):",
        "    b = kappa - rho * xi * mp.j * z",
        "    d = mp.sqrt(b*b + xi*xi * (z*z + mp.j * z))",
        "    g = (b - d) / (b + d)",
        "    e = mp.exp(-d * T)",
        "    C = (kappa * theta / (xi * xi)) * ((b - d) * T - 2 * mp.log((1 - g * e) / (1 - g)))",
        "    D = ((b - d) / (xi * xi)) * ((1 - e) / (1 - g * e))",
        "    return mp.exp(C + D * v0)",
        "  def integrand(u):",
        "    z = u - mp.mpf('0.5') * mp.j",
        "    val = mp.exp(mp.j * u * k_log) * phi(z) / (u * u + mp.mpf('0.25'))",
        "    return mp.re(val)",
        "  I = mp.quad(integrand, [0, 8, 30, 120, 400], maxdegree=6)",
        "  call = S * mp.exp(-q * T) - mp.sqrt(S * K) * mp.exp(-0.5 * (r + q) * T) / mp.pi * I",
        "  if kind == 'C': return call",
        "  return call - S * mp.exp(-q * T) + K * mp.exp(-r * T)",
        "max_err = mp.mpf('0'); n_chk = 0",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    ps = line.strip().split('|')",
        "    kind = ps[0]",
        "    vals = [mp.mpf(x) for x in ps[1:]]",
        "    v0, kappa, theta, xi, rho, S, K, r, q, T, got = vals",
        "    ref = heston_lewis(kind, v0, kappa, theta, xi, rho, S, K, r, q, T)",
        "    max_err = max(max_err, abs(got - ref)); n_chk += 1",
        "with open(sys.argv[2], 'w') as out:",
        "  if float(max_err) < 1e-8:",
        "    out.write(f'OK 30-digit mpmath.quad Little-Trap Heston Fourier across {n_chk} regimes incl. 15Y & pos/neg rho (max_err={float(max_err):.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL max_err={float(max_err):.3e} >= 1e-8\\n')"
      ]
    in
      runPythonOracleCase (c, "heston-little-trap-mpmath", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 8: pde1d-american-barrier-scipy ---- *)

  fun case8Pde1dAmericanBarrierScipy (c : ctx) : unit =
    let
      fun buildData () =
        let
          val asOf = ymd (2026, 1, 1)
          val exp1Y = ymd (2027, 1, 1)
          val dc = BusinessCalendar.Act365Fixed
          val m0 = Market.empty asOf
          val yc = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.05, dayCount = dc}
          val surf = VolSurface.flatBlack {id = "EQA-VOL", asOf = asOf, dayCount = dc, vol = 0.20}
          val m = Market.withEquity (
            Market.withVolSurface (
              Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, yc), Money.usd, "USD-OIS"),
              surf),
            {ticker = "EQA", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
             discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQA-VOL"})
          val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
          val cfg : Pricing.pde_config = {spaceNodes = 300, timeSteps = 150, rannacherSteps = 4, stdDevs = 6.0}
          val meth = Pricing.Pde1d cfg
          fun priceOne (kp, k, ex, bar) =
            #amount (#npv (Pricing.priceInstrument meth env (Instrument.EquityOption {
              ticker = "EQA", optionKind = kp, exercise = ex, barrier = bar, asian = NONE,
              contracts = 1.0, strike = k, expiryDate = exp1Y, settlementDate = exp1Y
            })))
          val euroC = priceOne (Instrument.Call, 100.0, Instrument.EuropeanExercise, NONE)
          val euroP = priceOne (Instrument.Put, 100.0, Instrument.EuropeanExercise, NONE)
          val amerP100 = priceOne (Instrument.Put, 100.0, Instrument.AmericanExercise {gridSteps = 50}, NONE)
          val amerP110 = priceOne (Instrument.Put, 110.0, Instrument.AmericanExercise {gridSteps = 50}, NONE)
          val doc85 = priceOne (Instrument.Call, 100.0, Instrument.EuropeanExercise,
            SOME {kind = Instrument.DownAndOut, level = 85.0, rebate = 0.0, observationDates = NONE})
          val dic85 = priceOne (Instrument.Call, 100.0, Instrument.EuropeanExercise,
            SOME {kind = Instrument.DownAndIn, level = 85.0, rebate = 0.0, observationDates = NONE})
          val uoc125 = priceOne (Instrument.Call, 100.0, Instrument.EuropeanExercise,
            SOME {kind = Instrument.UpAndOut, level = 125.0, rebate = 0.0, observationDates = NONE})
          val uic125 = priceOne (Instrument.Call, 100.0, Instrument.EuropeanExercise,
            SOME {kind = Instrument.UpAndIn, level = 125.0, rebate = 0.0, observationDates = NONE})
        in
          String.concatWith "\n" [
            "EURO_C|" ^ fmtReal euroC,
            "EURO_P|" ^ fmtReal euroP,
            "AMER_P100|" ^ fmtReal amerP100,
            "AMER_P110|" ^ fmtReal amerP110,
            "DOC85|" ^ fmtReal doc85,
            "DIC85|" ^ fmtReal dic85,
            "UOC125|" ^ fmtReal uoc125,
            "UIC125|" ^ fmtReal uic125
          ] ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys, math",
        "import numpy as np",
        "import mpmath as mp",
        "mp.mp.dps = 30",
        "S, r, q, sig, T = 100.0, 0.05, 0.0, 0.20, 1.0",
        "def ncdf(x): return float(mp.mpf('0.5') * (1 + mp.erf(mp.mpf(x) / mp.sqrt(2))))",
        "def bsm(kind, K):",
        "  sT = sig * math.sqrt(T); d1 = (math.log(S/K) + (r - q + 0.5*sig*sig)*T)/sT; d2 = d1 - sT",
        "  if kind == 'C': return S*math.exp(-q*T)*ncdf(d1) - K*math.exp(-r*T)*ncdf(d2)",
        "  return K*math.exp(-r*T)*ncdf(-d2) - S*math.exp(-q*T)*ncdf(-d1)",
        "def crr_amer_put(K, N=2000):",
        "  dt = T / N; u = math.exp(sig * math.sqrt(dt)); d = 1.0 / u",
        "  disc = math.exp(-r * dt); p = (math.exp((r - q) * dt) - d) / (u - d)",
        "  j = np.arange(N + 1)",
        "  st = S * (u ** j) * (d ** (N - j))",
        "  v = np.maximum(K - st, 0.0)",
        "  for i in range(N - 1, -1, -1):",
        "    st = st[:-1] / d",
        "    v = np.maximum(K - st, disc * (p * v[1:] + (1.0 - p) * v[:-1]))",
        "  return float(v[0])",
        "sT = sig * math.sqrt(T); lam = (r - q + 0.5 * sig * sig) / (sig * sig)",
        "vanC = bsm('C', 100.0); vanP = bsm('P', 100.0)",
        "H_d = 85.0",
        "y_d = math.log(H_d * H_d / (S * 100.0)) / sT + lam * sT",
        "dic_ref = S * math.exp(-q*T) * ((H_d/S)**(2*lam)) * ncdf(y_d) - 100.0 * math.exp(-r*T) * ((H_d/S)**(2*lam - 2)) * ncdf(y_d - sT)",
        "doc_ref = vanC - dic_ref",
        "H_u = 125.0",
        "x1 = math.log(S / 100.0) / sT + lam * sT",
        "x2 = math.log(S / H_u) / sT + lam * sT",
        "y1 = math.log(H_u * H_u / (S * 100.0)) / sT + lam * sT",
        "y2 = math.log(H_u / S) / sT + lam * sT",
        "A = S * math.exp(-q*T) * ncdf(x1) - 100.0 * math.exp(-r*T) * ncdf(x1 - sT)",
        "B = S * math.exp(-q*T) * ncdf(x2) - 100.0 * math.exp(-r*T) * ncdf(x2 - sT)",
        "C_r = S * math.exp(-q*T) * ((H_u/S)**(2*lam)) * ncdf(-y1) - 100.0 * math.exp(-r*T) * ((H_u/S)**(2*lam - 2)) * ncdf(-y1 + sT)",
        "D_r = S * math.exp(-q*T) * ((H_u/S)**(2*lam)) * ncdf(-y2) - 100.0 * math.exp(-r*T) * ((H_u/S)**(2*lam - 2)) * ncdf(-y2 + sT)",
        "uoc_ref = A - B + C_r - D_r",
        "uic_ref = vanC - uoc_ref",
        "refs = {",
        "  'EURO_C': vanC, 'EURO_P': vanP,",
        "  'AMER_P100': crr_amer_put(100.0), 'AMER_P110': crr_amer_put(110.0),",
        "  'DOC85': doc_ref, 'DIC85': dic_ref, 'UOC125': uoc_ref, 'UIC125': uic_ref",
        "}",
        "max_err = 0.0",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    k, v = line.strip().split('|')",
        "    got = float(v); ref = refs[k]",
        "    err = abs(got - ref) / max(1.0, abs(ref))",
        "    max_err = max(max_err, err)",
        "with open(sys.argv[2], 'w') as out:",
        "  if max_err < 5e-3:",
        "    out.write(f'OK Pde1d vs 2000-step CRR American & Reiner-Rubinstein continuous barriers across 8 contracts (max_err={max_err:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL max_err={max_err:.3e} >= 5e-3\\n')"
      ]
    in
      runPythonOracleCase (c, "pde1d-american-barrier-scipy", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 9: bond-swap-analytics-scipy ---- *)

  fun case9BondSwapAnalyticsScipy (c : ctx) : unit =
    let
      fun buildData () =
        let
          val asOf = ymd (2026, 1, 1)
          val dc = BusinessCalendar.Act365Fixed
          val ycOis = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.04, dayCount = dc}
          val ycProj = YieldCurve.flat {id = "USD-LIBOR3M", currency = Money.usd, asOf = asOf, continuousRate = 0.045, dayCount = dc}
          val ccAcme = CreditCurve.flat {entityId = "ACME", currency = Money.usd, asOf = asOf, hazardRate = 0.02, recoveryRate = 0.40, dayCount = dc}
          val m0 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (Market.empty asOf, ycOis), Money.usd, "USD-OIS")
          val m = Market.withCreditCurve (Market.withYieldCurve (m0, ycProj), ccAcme)

          val issueD = ymd (2025, 10, 1)
          val matD = ymd (2030, 10, 1)
          val bondSched = makeSched (issueD, matD, BusinessCalendar.TenorMonths 6, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
          val rfBond = Instrument.Bond {
            currency = Money.usd, notional = 1000.0, issueDate = issueD, maturityDate = matD,
            discountCurveId = "USD-OIS", issuerEntityId = NONE,
            coupon = Instrument.FixedCouponBond {couponRate = 0.055, schedule = bondSched, dayCount = dc}
          }
          val riskyBond = Instrument.Bond {
            currency = Money.usd, notional = 1000.0, issueDate = issueD, maturityDate = matD,
            discountCurveId = "USD-OIS", issuerEntityId = SOME "ACME",
            coupon = Instrument.FixedCouponBond {couponRate = 0.055, schedule = bondSched, dayCount = dc}
          }
          val bmRf = Pricing.bondMetrics {market = m, fixings = Market.emptyFixings} rfBond
          val bmRisky = Pricing.bondMetrics {market = m, fixings = Market.emptyFixings} riskyBond

          val d5y = addYears (asOf, 5)
          val swFixSched = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 6, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
          val swFltSched = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
          val irsInst = Instrument.InterestRateSwap {
            currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
            notionalSchedule = NONE, fixedRate = 0.042,
            fixedSchedule = swFixSched, fixedDayCount = BusinessCalendar.Thirty360Us,
            floatSchedule = swFltSched, floatDayCount = BusinessCalendar.Act360,
            discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
            fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
          }
          val sm = Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} irsInst

          val bDates = BusinessCalendar.generateSchedule bondSched
          fun bondFlows [] = []
            | bondFlows [_] = []
            | bondFlows (a :: (rest as b :: _)) =
                let
                  val accr =
                    if CivilDate.compare (a, asOf) = LESS andalso CivilDate.compare (asOf, b) = LESS then
                      ["BOND_ACCR|" ^ fmtReal (BusinessCalendar.yearFraction dc (a, asOf))]
                    else []
                  val cf =
                    if CivilDate.compare (b, asOf) = LESS then []
                    else
                      let
                        val t = YieldCurve.yearFrac (ycOis, b)
                        val alpha = BusinessCalendar.yearFraction dc (a, b)
                        val amt = 1000.0 * 0.055 * alpha + (if b = matD then 1000.0 else 0.0)
                      in
                        ["BOND_CF|" ^ fmtReal t ^ "|" ^ fmtReal amt]
                      end
                in
                  accr @ cf @ bondFlows rest
                end
          fun fmtBondMet (tag, bm : Pricing.bond_metrics) =
            String.concatWith "|" [
              tag, fmtReal (#cleanPricePct bm), fmtReal (#dirtyPricePct bm),
              fmtReal (#accruedInterestPct bm), fmtReal (#ytm bm),
              fmtReal (#macaulayDuration bm), fmtReal (#modifiedDuration bm),
              fmtReal (#convexity bm), fmtReal (#zSpreadBps bm)
            ]
          fun swapPers (tag, sched, dcLeg) =
            let
              val ds = BusinessCalendar.generateSchedule sched
              fun go [] = []
                | go [_] = []
                | go (a :: (rest as b :: _)) =
                    (tag ^ "|" ^ fmtReal (YieldCurve.yearFrac (ycOis, a)) ^ "|" ^ fmtReal (YieldCurve.yearFrac (ycOis, b))
                     ^ "|" ^ fmtReal (BusinessCalendar.yearFraction dcLeg (a, b))) :: go rest
            in go ds end
          val swapLine = String.concatWith "|" [
            "SWAP_MET", fmtReal (#amount (#npv sm)), fmtReal (#parRate sm),
            fmtReal (#annuity sm), fmtReal (#fixedLegPv sm), fmtReal (#floatLegPv sm)
          ]
        in
          String.concatWith "\n" (
            bondFlows bDates
            @ [fmtBondMet ("BM_RF", bmRf), fmtBondMet ("BM_RISKY", bmRisky)]
            @ swapPers ("SW_FIX", swFixSched, BusinessCalendar.Thirty360Us)
            @ swapPers ("SW_FLT", swFltSched, BusinessCalendar.Act360)
            @ [swapLine]
          ) ^ "\n"
        end

      val pyScript = String.concatWith "\n" [
        "import sys, math",
        "from scipy.optimize import brentq",
        "from scipy.integrate import quad",
        "r_ois, r_proj, lam, recov = 0.04, 0.045, 0.02, 0.40",
        "cfs, sw_fix, sw_flt = [], [], []",
        "accr_yf = 0.0; bm = {}; sw_m = None",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    ps = line.strip().split('|')",
        "    if ps[0] == 'BOND_ACCR': accr_yf = float(ps[1])",
        "    elif ps[0] == 'BOND_CF': cfs.append((float(ps[1]), float(ps[2])))",
        "    elif ps[0] in ('BM_RF', 'BM_RISKY'): bm[ps[0]] = tuple(map(float, ps[1:]))",
        "    elif ps[0] == 'SW_FIX': sw_fix.append(tuple(map(float, ps[1:])))",
        "    elif ps[0] == 'SW_FLT': sw_flt.append(tuple(map(float, ps[1:])))",
        "    elif ps[0] == 'SWAP_MET': sw_m = tuple(map(float, ps[1:]))",
        "accr_pct = 100.0 * 0.055 * accr_yf",
        "def check_bond(dirty_pv, got, is_risky):",
        "  m = 2.0",
        "  ytm = brentq(lambda y: sum(a * ((1.0 + y/m)**(-m*t)) for (t, a) in cfs) - dirty_pv, -0.9, 2.0, xtol=1e-14)",
        "  u = 1.0 + ytm / m",
        "  mac = sum(t * a * (u**(-m*t)) for (t, a) in cfs) / dirty_pv",
        "  mod = mac / u",
        "  conv = sum(t * (t + 1.0/m) * a * (u**(-m*t)) for (t, a) in cfs) / (dirty_pv * u * u)",
        "  if is_risky:",
        "    z = brentq(lambda zv: sum(a * math.exp(-(r_ois + zv) * t) for (t, a) in cfs) - dirty_pv, -0.5, 1.0, xtol=1e-14) * 1e4",
        "  else:",
        "    z = 0.0",
        "  dirty_pct = 100.0 * dirty_pv / 1000.0; clean_pct = dirty_pct - accr_pct",
        "  exp = (clean_pct, dirty_pct, accr_pct, ytm, mac, mod, conv, z)",
        "  return max(abs(g - e) / max(1.0, abs(e)) for g, e in zip(got, exp))",
        "rf_pv = sum(a * math.exp(-r_ois * t) for (t, a) in cfs)",
        "t_mat = cfs[-1][0]",
        "rec_int, _ = quad(lambda u: math.exp(-r_ois * u) * lam * math.exp(-lam * u), 0.0, t_mat, epsabs=1e-14, epsrel=1e-13)",
        "risky_pv = sum(a * math.exp(-(r_ois + lam) * t) for (t, a) in cfs) + 1000.0 * recov * rec_int",
        "err_rf = check_bond(rf_pv, bm['BM_RF'], False)",
        "err_rk = check_bond(risky_pv, bm['BM_RISKY'], True)",
        "N = 1000000.0; K_fix = 0.042",
        "ann = sum(N * tau * math.exp(-r_ois * t2) for (_, t2, tau) in sw_fix)",
        "fix_pv = K_fix * ann",
        "flt_pv = sum(N * (math.exp(-r_proj * t1) / math.exp(-r_proj * t2) - 1.0) * math.exp(-r_ois * t2) for (t1, t2, _) in sw_flt)",
        "par_r = flt_pv / ann; npv = flt_pv - fix_pv",
        "err_sw = max(abs(g - e) / max(1.0, abs(e)) for g, e in zip(sw_m, (npv, par_r, ann, fix_pv, flt_pv)))",
        "max_err = max(err_rf, err_rk, err_sw)",
        "with open(sys.argv[2], 'w') as out:",
        "  if max_err < 1e-9:",
        "    out.write(f'OK SciPy brentq/quad RF+Risky Bond (YTM/Dur/Conv/Z-spread) & Dual-Curve Swap (max_rel={max_err:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL err_rf={err_rf:.3e} err_rk={err_rk:.3e} err_sw={err_sw:.3e}\\n')"
      ]
    in
      runPythonOracleCase (c, "bond-swap-analytics-scipy", buildData, pyScript, fn () => (true, ""))
    end

  (* ---- Case 10: to-contract-mc-equivalence (Pure-SML Offline + Live) ---- *)

  fun case10ToContractMcEquivalence (c : ctx) : unit =
    if not (wantCheck (c, "to-contract-mc-equivalence")) then ()
    else
      let
        val asOf = ymd (2026, 1, 1)
        val d1y = addYears (asOf, 1)
        val d2y = addYears (asOf, 2)
        val dc = BusinessCalendar.Act365Fixed
        val ycUsd = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.05, dayCount = dc}
        val ycEur = YieldCurve.flat {id = "EUR-OIS", currency = Money.eur, asOf = asOf, continuousRate = 0.02, dayCount = dc}
        val surfEq = VolSurface.flatBlack {id = "EQA-VOL", asOf = asOf, dayCount = dc, vol = 0.20}
        val surfFx = VolSurface.flatBlack {id = "EURUSD-VOL", asOf = asOf, dayCount = dc, vol = 0.12}
        val ccAcme = CreditCurve.flat {entityId = "ACME", currency = Money.usd, asOf = asOf, hazardRate = 0.02, recoveryRate = 0.40, dayCount = dc}
        val m0 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (Market.empty asOf, ycUsd), Money.usd, "USD-OIS")
        val m1 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, ycEur), Money.eur, "EUR-OIS")
        val m2 = Market.withVolSurface (Market.withVolSurface (Market.withFxSpot (m1, Money.eur, Money.usd, 1.10), surfEq), surfFx)
        val m3 = Market.withEquity (m2, {
          ticker = "EQA", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
          discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQA-VOL"
        })
        val m = Market.withCreditCurve (m3, ccAcme)
        val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}

        val mcCfg : MonteCarlo.config = {
          numPaths = 4096, antithetic = true, seed = 0w20261210,
          timeGrid = NONE, maxStepsPerYear = 12,
          model = {
            defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
            currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
          }
        }
        val bondSched = makeSched (asOf, d2y, BusinessCalendar.TenorMonths 6, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
        val cdsSched = makeSched (asOf, d2y, BusinessCalendar.TenorMonths 3, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)

        val instruments : (string * Instrument.t * real) list = [
          ("Cash", Instrument.Cash {currency = Money.usd, amount = 1000.0, settlementDate = d1y}, 1.0e~4),
          ("FxForward", Instrument.FxForward {
            baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 10000.0,
            strike = 1.12, deliveryDate = d1y, settlementCcy = NONE
          }, 1.0e~3),
          ("FxOption", Instrument.FxOption {
            baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
            optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise, barrier = NONE,
            notionalBase = 1000.0, strike = 1.12, expiryDate = d1y, deliveryDate = d1y
          }, 0.5),
          ("EquityOption", Instrument.EquityOption {
            ticker = "EQA", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
            barrier = NONE, asian = NONE, contracts = 10.0, strike = 100.0,
            expiryDate = d1y, settlementDate = d1y
          }, 0.1),
          ("Bond", Instrument.Bond {
            currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = d2y,
            discountCurveId = "USD-OIS", issuerEntityId = NONE,
            coupon = Instrument.FixedCouponBond {couponRate = 0.05, schedule = bondSched, dayCount = dc}
          }, 1.0e~3),
          ("InterestRateSwap", Instrument.InterestRateSwap {
            currency = Money.usd, side = Instrument.PayFixed, notional = 100000.0,
            notionalSchedule = NONE, fixedRate = 0.048,
            fixedSchedule = bondSched, fixedDayCount = dc,
            floatSchedule = bondSched, floatDayCount = dc,
            discountCurveId = "USD-OIS", projectionCurveId = "USD-OIS",
            fixingIndexId = "USD-OIS", floatSpreadBps = 0.0
          }, 1.0e~2),
          ("CreditDefaultSwap", Instrument.CreditDefaultSwap {
            referenceEntityId = "ACME", currency = Money.usd, side = Instrument.ProtectionBuyer,
            notional = 100000.0, runningCouponBps = 100.0,
            schedule = cdsSched, dayCount = BusinessCalendar.Act360,
            discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
          }, 20.0)
        ]

        fun checkInst (lbl, inst, floorTol) =
          let
            val ct = Instrument.toContract {asOf = asOf, market = m, fixings = Market.emptyFixings} inst
            val vAn = #amount (#npv (Pricing.priceInstrument Pricing.Analytical env inst))
            val estMc = MonteCarlo.priceContract mcCfg {
              market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = ct
            }
            val diff = Real.abs (#amount (#mean estMc) - vAn)
            val bound = 3.0 * #stdError estMc + floorTol
          in
            if diff <= bound then NONE
            else SOME (lbl ^ " diff=" ^ fmtShort diff ^ " > 3*SE+tol=" ^ fmtShort bound)
          end

        val instErrs = List.mapPartial checkInst instruments

        val hp : Pricing.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.4, rho = ~0.7}
        val hRef = Pricing.hestonEuropean hp {
          optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0
        }
        val eqCallCt = Instrument.toContract {asOf = asOf, market = m, fixings = Market.emptyFixings}
          (Instrument.EquityOption {
            ticker = "EQA", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
            barrier = NONE, asian = NONE, contracts = 1.0, strike = 100.0,
            expiryDate = d1y, settlementDate = d1y
          })
        val mcHestonCfg : MonteCarlo.config = {
          numPaths = 4096, antithetic = true, seed = 0w20261211,
          timeGrid = NONE, maxStepsPerYear = 24,
          model = {
            defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
            currencyHw1f = [],
            equityModels = [("EQA", MonteCarlo.HestonQe {
              v0 = #v0 hp, kappa = #kappa hp, theta = #theta hp, xi = #xi hp, rhoSpotVar = #rho hp
            })],
            lsmPolynomialDegree = 3
          }
        }
        val hMc = MonteCarlo.priceContract mcHestonCfg {
          market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = eqCallCt
        }
        val hDiff = Real.abs (#amount (#mean hMc) - hRef)
        val hBound = 3.0 * #stdError hMc + 0.05
        val allErrs =
          if hDiff <= hBound then instErrs
          else ("HestonQe diff=" ^ fmtShort hDiff ^ " > 3*SE=" ^ fmtShort hBound) :: instErrs
      in
        recordBool (c, "to-contract-mc-equivalence", List.null allErrs,
          if List.null allErrs then
            "toContract + MonteCarlo matches Analytical within 3*SE across 7 instruments + HestonQe vs HestonFourier (diff="
            ^ fmtShort hDiff ^ ", 3*SE=" ^ fmtShort (3.0 * #stdError hMc) ^ ")"
          else String.concatWith "; " allErrs)
      end
      handle ex => recordFail (c, "to-contract-mc-equivalence", "exception: " ^ General.exnMessage ex)

  (* ---- Case 11: xva-analytical-gaussian-and-csa ---- *)

  fun case11XvaAnalyticalGaussianAndCsa (c : ctx) : unit =
    let
      fun mkEnv () =
        let
          val asOf = ymd (2026, 1, 1)
          val dc = BusinessCalendar.Act365Fixed
          val ycUsd = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.04, dayCount = dc}
          val ycEur = YieldCurve.flat {id = "EUR-OIS", currency = Money.eur, asOf = asOf, continuousRate = 0.02, dayCount = dc}
          val fxVol = VolSurface.flatBlack {id = "EURUSD-VOL", asOf = asOf, dayCount = dc, vol = 0.12}
          val ccCpty = CreditCurve.flat {entityId = "CPTY-A", currency = Money.usd, asOf = asOf, hazardRate = 0.03, recoveryRate = 0.40, dayCount = dc}
          val ccOwn = CreditCurve.flat {entityId = "OWN-A", currency = Money.usd, asOf = asOf, hazardRate = 0.01, recoveryRate = 0.40, dayCount = dc}
          val m0 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (Market.empty asOf, ycUsd), Money.usd, "USD-OIS")
          val m1 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, ycEur), Money.eur, "EUR-OIS")
          val m2 = Market.withVolSurface (Market.withFxSpot (m1, Money.eur, Money.usd, 1.10), fxVol)
          val m = Market.withCreditCurve (Market.withCreditCurve (m2, ccCpty), ccOwn)
          val eff = ymd (2020, 1, 1)
          val lbBase =
            Legal.withMasterAgreement (
              Legal.withMasterAgreement (
                Legal.withParty (
                  Legal.withParty (Legal.emptyBook, {
                    id = "US", name = "Own", creditCurveId = "OWN-A",
                    fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 30.0, rating = SOME "AA"
                  }),
                  {
                    id = "CPTY", name = "Cpty", creditCurveId = "CPTY-A",
                    fundingSpreadPosBps = 120.0, fundingSpreadNegBps = 90.0, rating = SOME "BBB"
                  }),
                {
                  id = "ISDA-NET", version = Legal.Isda2002, partyA = "US", partyB = "CPTY",
                  effectiveDate = eff, terminationDate = NONE, closeOutNettingEnforceable = true, eligibleProducts = NONE
                }),
              {
                id = "ISDA-UNNET", version = Legal.Isda1992, partyA = "US", partyB = "CPTY",
                effectiveDate = eff, terminationDate = NONE, closeOutNettingEnforceable = false, eligibleProducts = NONE
              })
          val lbCsa = Legal.withCsa (lbBase, {
            id = "CSA-MPOR10", masterAgreementId = "ISDA-NET",
            effectiveDate = eff, terminationDate = NONE,
            baseCurrency = Money.usd, collateralCurveId = "USD-OIS",
            postingDirection = Legal.TwoWay,
            thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
            independentAmount = 0.0, marginPeriodOfRiskDays = 10,
            marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
          })
        in
          (asOf, dc, m, lbBase, lbCsa)
        end

      fun buildData () =
        let
          val (asOf, _, m, lbBase, _) = mkEnv ()
          val d1y = ymd (2027, 1, 1)
          val d2y = ymd (2028, 1, 1)
          val cfgDet : Xva.config = {
            mode = Xva.UnilateralCva,
            mc = {
              numPaths = 4096, antithetic = true, seed = 0w20261212,
              timeGrid = NONE, maxStepsPerYear = 24,
              model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                       currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 2}
            },
            pfeQuantile1 = 0.95, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
          }
          val pfCash : Instrument.portfolio = {
            id = "CASH-CVA", ourParty = "US", reportingCurrency = Money.usd,
            trades = Vector.fromList [{
              id = "C1", instrument = Instrument.Cash {currency = Money.usd, amount = 1000000.0, settlementDate = d2y},
              ourParty = "US", counterparty = "CPTY", tradeDate = asOf,
              masterAgreementId = NONE, csaId = NONE, book = NONE
            }]
          }
          val fwd1y = Market.fxForward (m, Money.eur, Money.usd, d1y)
          val pfFx : Instrument.portfolio = {
            id = "FXFWD-CVA", ourParty = "US", reportingCurrency = Money.usd,
            trades = Vector.fromList [{
              id = "FX1",
              instrument = Instrument.FxForward {
                baseCcy = Money.eur, quoteCcy = Money.usd,
                notionalBase = 1000000.0, strike = fwd1y, deliveryDate = d1y, settlementCcy = NONE
              },
              ourParty = "US", counterparty = "CPTY", tradeDate = asOf,
              masterAgreementId = NONE, csaId = NONE, book = NONE
            }]
          }
          val repCash = Xva.valuePortfolioXva cfgDet {market = m, fixings = Market.emptyFixings, legalBook = lbBase} pfCash
          val repFx = Xva.valuePortfolioXva cfgDet {market = m, fixings = Market.emptyFixings, legalBook = lbBase} pfFx
        in
          String.concatWith "\n" [
            "CASH_CVA|" ^ fmtReal (#cva (#totals repCash)),
            "FX_CVA|" ^ fmtReal (#cva (#totals repFx))
          ] ^ "\n"
        end

      fun checkNettingCsaAndSigns () : bool * string =
        let
          val (asOf, dc, m, lbBase, lbCsa) = mkEnv ()
          val d3y = ymd (2029, 1, 1)
          val swSched = makeSched (asOf, d3y, BusinessCalendar.TenorMonths 6, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
          val swPay = Instrument.InterestRateSwap {
            currency = Money.usd, side = Instrument.PayFixed, notional = 10000000.0,
            notionalSchedule = NONE, fixedRate = 0.0405,
            fixedSchedule = swSched, fixedDayCount = dc, floatSchedule = swSched, floatDayCount = dc,
            discountCurveId = "USD-OIS", projectionCurveId = "USD-OIS", fixingIndexId = "USD-OIS", floatSpreadBps = 0.0
          }
          val swRec = Instrument.InterestRateSwap {
            currency = Money.usd, side = Instrument.ReceiveFixed, notional = 8000000.0,
            notionalSchedule = NONE, fixedRate = 0.0405,
            fixedSchedule = swSched, fixedDayCount = dc, floatSchedule = swSched, floatDayCount = dc,
            discountCurveId = "USD-OIS", projectionCurveId = "USD-OIS", fixingIndexId = "USD-OIS", floatSpreadBps = 0.0
          }
          fun mkSwPf (maId, csaOpt) : Instrument.portfolio = {
            id = "SW-XVA", ourParty = "US", reportingCurrency = Money.usd,
            trades = Vector.fromList [
              {id = "S1", instrument = swPay, ourParty = "US", counterparty = "CPTY",
               tradeDate = asOf, masterAgreementId = SOME maId, csaId = csaOpt, book = NONE},
              {id = "S2", instrument = swRec, ourParty = "US", counterparty = "CPTY",
               tradeDate = asOf, masterAgreementId = SOME maId, csaId = csaOpt, book = NONE}
            ]
          }
          val cfgStoch : Xva.config = {
            mode = Xva.FullLinearXva,
            mc = {
              numPaths = 512, antithetic = true, seed = 0w20261213,
              timeGrid = NONE, maxStepsPerYear = 8, model = MonteCarlo.defaultModelSpec
            },
            pfeQuantile1 = 0.95, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
          }
          val cfgBil : Xva.config = {
            mode = Xva.BilateralCvaDva,
            mc = #mc cfgStoch,
            pfeQuantile1 = 0.95, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
          }
          val repUnnet = Xva.valuePortfolioXva cfgStoch {market = m, fixings = Market.emptyFixings, legalBook = lbBase} (mkSwPf ("ISDA-UNNET", NONE))
          val repNet = Xva.valuePortfolioXva cfgStoch {market = m, fixings = Market.emptyFixings, legalBook = lbBase} (mkSwPf ("ISDA-NET", NONE))
          val repCsa = Xva.valuePortfolioXva cfgStoch {market = m, fixings = Market.emptyFixings, legalBook = lbCsa} (mkSwPf ("ISDA-NET", SOME "CSA-MPOR10"))
          val repBil = Xva.valuePortfolioXva cfgBil {market = m, fixings = Market.emptyFixings, legalBook = lbBase} (mkSwPf ("ISDA-NET", NONE))
          val tFull = #totals repNet
          val tBil = #totals repBil
          val ok =
            #nettedUncollateralizedEpePeak repNet < #unnettedEpePeak repNet
            andalso #nettingBenefitRatio repNet > 0.5
            andalso Real.abs (#cva tFull) < Real.abs (#cva (#totals repUnnet))
            andalso #collateralizedEpePeak repCsa > 0.0
            andalso #collateralizedEpePeak repCsa < #nettedUncollateralizedEpePeak repNet
            andalso #cva tBil < 0.0 andalso #dva tBil > 0.0 andalso approx (1.0e~12, #fva tBil, 0.0)
            andalso #cva tFull <= 0.0 andalso #dva tFull >= 0.0 andalso #fca tFull <= 0.0 andalso #fba tFull >= 0.0 andalso #mva tFull <= 0.0
            andalso approx (1.0e~9, #adjustedValue tFull, #baseFairValue tFull + #totalXva tFull)
        in
          (ok, "nettingBenefit=" ^ fmtShort (#nettingBenefitRatio repNet) ^ " CSA/bilateral/full signs OK")
        end

      val pyScript = String.concatWith "\n" [
        "import sys, math",
        "from scipy.integrate import quad",
        "from scipy.stats import norm",
        "r_usd, r_eur, s0, sig, lam, recov = 0.04, 0.02, 1.10, 0.12, 0.03, 0.40",
        "lgd = 1.0 - recov; N = 1000000.0",
        "vals = {}",
        "with open(sys.argv[1]) as f:",
        "  for line in f:",
        "    k, v = line.strip().split('|'); vals[k] = float(v)",
        "exact_cash = -lgd * N * math.exp(-r_usd * 2.0) * (1.0 - math.exp(-lam * 2.0))",
        "p_eur_1y = math.exp(-r_eur * 1.0)",
        "fx_int, _ = quad(lambda t: N * s0 * p_eur_1y * (2.0 * norm.cdf(0.5 * sig * math.sqrt(t)) - 1.0) * lam * math.exp(-lam * t), 0.0, 1.0, epsabs=1e-12, epsrel=1e-12)",
        "exact_fx = -lgd * fx_int",
        "cash_err = abs(vals['CASH_CVA'] - exact_cash) / abs(exact_cash)",
        "fx_err = abs(vals['FX_CVA'] - exact_fx) / abs(exact_fx)",
        "with open(sys.argv[2], 'w') as out:",
        "  if cash_err < 1e-6 and fx_err < 0.02:",
        "    out.write(f'OK SciPy quad analytical Unilateral CVA (cash_rel={cash_err:.2e}, fx_rel={fx_err:.2e})\\n')",
        "  else:",
        "    out.write(f'FAIL cash_rel={cash_err:.3e} fx_rel={fx_err:.3e}\\n')"
      ]
    in
      runPythonOracleCase (c, "xva-analytical-gaussian-and-csa", buildData, pyScript, checkNettingCsaAndSigns)
    end

  (* ---- Case 12: risk-crif-cache-consistency (Pure-SML Offline + Live) ---- *)

  fun case12RiskCrifCacheConsistency (c : ctx) : unit =
    if not (wantCheck (c, "risk-crif-cache-consistency")) then ()
    else
      let
        val asOf = ymd (2026, 1, 5)
        val d1y = addYears (asOf, 1)
        val d3y = addYears (asOf, 3)
        val d5y = addYears (asOf, 5)
        val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w20261212)

        fun mkSwap (ccy, discId, projId, cal, fixTen, fltTen, fixDc, mat, side, notl) =
          let
            val fSched = makeSched (asOf, mat, fixTen, cal, BusinessCalendar.ModifiedFollowing)
            val lSched = makeSched (asOf, mat, fltTen, cal, BusinessCalendar.ModifiedFollowing)
            val probe = Instrument.InterestRateSwap {
              currency = ccy, side = side, notional = notl, notionalSchedule = NONE,
              fixedRate = 0.04, fixedSchedule = fSched, fixedDayCount = fixDc,
              floatSchedule = lSched, floatDayCount = BusinessCalendar.Act360,
              discountCurveId = discId, projectionCurveId = projId,
              fixingIndexId = projId, floatSpreadBps = 0.0
            }
            val par = #parRate (Pricing.swapMetrics {market = market, fixings = fixings} probe)
          in
            Instrument.InterestRateSwap {
              currency = ccy, side = side, notional = notl, notionalSchedule = NONE,
              fixedRate = par, fixedSchedule = fSched, fixedDayCount = fixDc,
              floatSchedule = lSched, floatDayCount = BusinessCalendar.Act360,
              discountCurveId = discId, projectionCurveId = projId,
              fixingIndexId = projId, floatSpreadBps = 0.0
            }
          end

        val usdSw = mkSwap (Money.usd, "USD-SOFR", "USD-LIBOR3M", BusinessCalendar.usFederal,
                            BusinessCalendar.TenorMonths 6, BusinessCalendar.TenorMonths 3,
                            BusinessCalendar.Thirty360Us, d5y, Instrument.ReceiveFixed, 10000000.0)
        val eurSw = mkSwap (Money.eur, "EUR-ESTR", "EUR-EURIBOR6M", BusinessCalendar.target2,
                            BusinessCalendar.TenorYears 1, BusinessCalendar.TenorMonths 6,
                            BusinessCalendar.ThirtyE360Eurobond, d3y, Instrument.PayFixed, 6000000.0)
        val cdsInst = Instrument.CreditDefaultSwap {
          referenceEntityId = "ACME-CORP", currency = Money.usd,
          side = Instrument.ProtectionBuyer, notional = 10000000.0, runningCouponBps = 100.0,
          schedule = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing),
          dayCount = BusinessCalendar.Act360, discountCurveId = "USD-SOFR",
          upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
        }
        val aaplOpt = Instrument.EquityOption {
          ticker = "AAPL", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
          barrier = NONE, asian = NONE, contracts = 200.0, strike = 210.0,
          expiryDate = d1y, settlementDate = d1y
        }

        val pfMix : Instrument.portfolio = {
          id = "RISK-MIX", ourParty = "US", reportingCurrency = Money.usd,
          trades = Vector.fromList [
            {id = "USD-SW", instrument = usdSw, ourParty = "US", counterparty = "ACME",
             tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE},
            {id = "EUR-SW", instrument = eurSw, ourParty = "US", counterparty = "EUROFIN",
             tradeDate = asOf, masterAgreementId = SOME "ISDA-EUROFIN", csaId = NONE, book = NONE},
            {id = "EQ-AAPL", instrument = aaplOpt, ourParty = "US", counterparty = "ACME",
             tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE}
          ]
        }

        (* 1. Cached vs uncached Fair Value exactness before and after EUR bump *)
        val cache = Risk.newCache ()
        val fvRef0 = Xva.valuePortfolioFairValue Pricing.Analytical {market = market, fixings = fixings} pfMix
        val fvCac0 = Risk.pricePortfolioCached cache Pricing.Analytical {market = market, fixings = fixings} pfMix
        val (mEurBumped, _) = Market.applyBump (market, (Money.RatePillar {curveId = "EUR-ESTR", tenor = "3Y"}, Market.ShiftAbsolute 1.0e~4))
        val fvRef1 = Xva.valuePortfolioFairValue Pricing.Analytical {market = mEurBumped, fixings = fixings} pfMix
        val fvCac1 = Risk.pricePortfolioCached cache Pricing.Analytical {market = mEurBumped, fixings = fixings} pfMix
        val stCache = Risk.cacheStats cache
        val cacheOk =
          approx (1.0e~12, #amount (#totalNpv fvCac0), #amount (#totalNpv fvRef0))
          andalso approx (1.0e~12, #amount (#totalNpv fvCac1), #amount (#totalNpv fvRef1))
          andalso #tradeHits stCache = 2 andalso #tradeMisses stCache = 4

        val fastBumps : Risk.bump_config = {
          scheme = Risk.ForwardDiff, rateBumpBps = 1.0, creditBumpBps = 1.0,
          fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01, correlationShift = 0.01, thetaDays = 0
        }
        val allMktFactors = Market.riskFactors market
        val sofrFactors = List.filter (fn Money.RatePillar {curveId, ...} => curveId = "USD-SOFR" | _ => false) allMktFactors
        val acmeFactors = List.filter (fn Money.CreditPillar {entityId, ...} => entityId = "ACME-CORP" | _ => false) allMktFactors

        (* 2. Risk.pv01 vs sum(dv01Ladder) *)
        val pfSw : Instrument.portfolio = {
          id = "SW-ONLY", ourParty = "US", reportingCurrency = Money.usd,
          trades = Vector.fromList [{
            id = "USD-SW", instrument = usdSw, ourParty = "US", counterparty = "ACME",
            tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE
          }]
        }
        val swRisks = Risk.fairValueSensitivities {
          cache = SOME cache, method = Pricing.Analytical, bumps = fastBumps, factors = SOME sofrFactors
        } {market = market, fixings = fixings} pfSw
        val sofrLad = Risk.dv01Ladder (swRisks, "USD-SOFR")
        val sumDv01 = Vector.foldl (fn ((_, v), a) => a + v) 0.0 sofrLad
        val pv01Val = #amount (Risk.pv01 {cache = SOME cache, method = Pricing.Analytical, curveId = "USD-SOFR"} {market = market, fixings = fixings} pfSw)
        val pv01Ok = relApprox (0.02, 1.0, sumDv01, pv01Val)

        (* 3. Risk.cs01Ladder vs Pricing.cdsMetrics rpv01 *)
        val pfCds : Instrument.portfolio = {
          id = "CDS-ONLY", ourParty = "US", reportingCurrency = Money.usd,
          trades = Vector.fromList [{
            id = "CDS1", instrument = cdsInst, ourParty = "US", counterparty = "EUROFIN",
            tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE
          }]
        }
        val cdsM = Pricing.cdsMetrics {market = market, fixings = fixings} cdsInst
        val cdsRisks = Risk.fairValueSensitivities {
          cache = SOME cache, method = Pricing.Analytical, bumps = fastBumps, factors = SOME acmeFactors
        } {market = market, fixings = fixings} pfCds
        val cs01Lad = Risk.cs01Ladder (cdsRisks, "ACME-CORP")
        val sumCs01 = Vector.foldl (fn ((_, v), a) => a + v) 0.0 cs01Lad
        val cs01Ok = relApprox (0.03, 5.0, sumCs01, #rpv01 cdsM)

        (* 4. Risk.xvaSensitivities selective netting-set skipping *)
        val eff = ymd (2020, 1, 1)
        val lb =
          Legal.withMasterAgreement (
            Legal.withMasterAgreement (
              Legal.withParty (
                Legal.withParty (
                  Legal.withParty (Legal.emptyBook, {
                    id = "US", name = "Own", creditCurveId = "RUNE-BANK",
                    fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 30.0, rating = SOME "AA"
                  }),
                  {id = "ACME", name = "Acme", creditCurveId = "ACME-CORP",
                   fundingSpreadPosBps = 120.0, fundingSpreadNegBps = 90.0, rating = SOME "BBB"}),
                {id = "EUROFIN", name = "EuroFin", creditCurveId = "EURO-FIN",
                 fundingSpreadPosBps = 80.0, fundingSpreadNegBps = 60.0, rating = SOME "A"}),
              {id = "ISDA-ACME", version = Legal.Isda2002, partyA = "US", partyB = "ACME",
               effectiveDate = eff, terminationDate = NONE, closeOutNettingEnforceable = true, eligibleProducts = NONE}),
            {id = "ISDA-EUROFIN", version = Legal.Isda2002, partyA = "US", partyB = "EUROFIN",
             effectiveDate = eff, terminationDate = NONE, closeOutNettingEnforceable = true, eligibleProducts = NONE})
        val pfXva : Instrument.portfolio = {
          id = "XVA-RISK", ourParty = "US", reportingCurrency = Money.usd,
          trades = Vector.fromList [
            {id = "SW-ACME", instrument = usdSw, ourParty = "US", counterparty = "ACME",
             tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE},
            {id = "SW-EURO", instrument = eurSw, ourParty = "US", counterparty = "EUROFIN",
             tradeDate = asOf, masterAgreementId = SOME "ISDA-EUROFIN", csaId = NONE, book = NONE}
          ]
        }
        val xvaCache = Risk.newCache ()
        val xvaCfg : Xva.config = {
          mode = Xva.FullLinearXva,
          mc = {numPaths = 256, antithetic = true, seed = 0w20261214, timeGrid = NONE, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec},
          pfeQuantile1 = 0.95, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
        }
        val xvaRes = Risk.xvaSensitivities {
          cache = SOME xvaCache, xvaConfig = xvaCfg, bumps = fastBumps,
          factors = SOME [Money.CreditPillar {entityId = "ACME-CORP", tenor = "ALL"}]
        } {market = market, fixings = fixings, legalBook = lb} pfXva
        val xvaSt = Risk.cacheStats xvaCache
        val cvaCs01 = #value (Vector.sub (#cvaRisks xvaRes, 0))
        val xvaSkipOk = #curveRebuildsSaved xvaSt > 0 andalso cvaCs01 < ~1.0
      in
        recordBool (c, "risk-crif-cache-consistency", cacheOk andalso pv01Ok andalso cs01Ok andalso xvaSkipOk,
          "cached==uncached (<1e-12, hits=" ^ Int.toString (#tradeHits stCache)
          ^ "), sum(dv01)=" ^ fmtShort sumDv01 ^ " vs pv01=" ^ fmtShort pv01Val
          ^ ", sum(cs01)=" ^ fmtShort sumCs01 ^ " vs rpv01=" ^ fmtShort (#rpv01 cdsM)
          ^ ", xvaSkipped=" ^ Int.toString (#curveRebuildsSaved xvaSt))
      end
      handle ex => recordFail (c, "risk-crif-cache-consistency", "exception: " ^ General.exnMessage ex)

  (* ---- CLI Entry Point ---- *)

  fun run (args : string list) : unit =
    let
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val verboseRef : bool ref = ref false
      val listRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val filterRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref 40
      val helpRef : bool ref = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--list" :: rest) = (listRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external financeconf [--oracle-check|--no-oracle] [--list] [--only NAME] [--filter SUBSTR] [-v|--verbose]\n"
      else if !listRef then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        let
          val pyOk = if !oracleRef then hasPythonOracleStack () else false
          val c : ctx = {
            oracleEnabled = !oracleRef,
            strictOracle = !strictOracleRef,
            pyAvailable = pyOk,
            verbose = !verboseRef,
            onlyName = !onlyRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref ([] : string list)
          }
          val () = case1YieldCurveScipyPchipCubic c
          val () = case2YieldCurveBootstrapScipyBrentq c
          val () = case3CreditCurveIsdaCdsScipyQuad c
          val () = case4VolSurfaceSviSabrMpmath c
          val () = case5HighamCorrelationNumpyScipy c
          val () = case6BsmGkBachelierSympyMpmath c
          val () = case7HestonLittleTrapMpmath c
          val () = case8Pde1dAmericanBarrierScipy c
          val () = case9BondSwapAnalyticsScipy c
          val () = case10ToContractMcEquivalence c
          val () = case11XvaAnalyticalGaussianAndCsa c
          val () = case12RiskCrifCacheConsistency c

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
          val okExit =
            failN = 0 andalso (not (!strictOracleRef) orelse skipN = 0)
            andalso (total > 0)
          val status = if okExit then "PASS" else "FAIL"
        in
          print ("SUMMARY financeconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " financeconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
