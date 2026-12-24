(* Pure-SML 3-Tier Physical Units, UCUM v2.1, UDUNITS-2 / CF-1.11,
   CODATA 2022, NIST SP 811, Buckingham Pi, and GUM Uncertainty Differential
   Conformance Runner (`bin/rune-external unitsconf`, docs/plans/lib/units.md M17).

   Verifies 3 conformance tiers across `lib/units`:
     Tier 1 -- Offline Curated Golden KATs (`--no-oracle`, always 100% green):
       1. kat/ucum-functional     (UCUM v2.1 c/s, c/i, annotations, arbitrary, 21 special units)
       2. kat/codata-2022-iau     (2019 SI exact constants, cross-constant identities, IAU 2012/2015)
       3. kat/nist-sp811          (SI / Imperial / US Customary / Survey ft / Troy / calorie / BTU)
       4. kat/cf-udunits          (CF-1.11 calendars, epoch time refs, UDUNITS-2 log scales)
       5. kat/buckingham-gum      (Buckingham Pi Re/Fr/Ma/We/Pr/Nu/Ra + GUM correlated uncertainty)
     Tier 2 -- Live Multi-Engine Differential Oracles (auto-probed; mandatory
               under `--require-oracles`; skipped under `--no-oracle`):
       6. oracle/scipy-constants  (Python scipy.constants CODATA + unit conversion factors)
       7. oracle/pint             (Python pint compound/affine/context conversions)
       8. oracle/uncertainties    (Python uncertainties correlated GUM expressions)
       9. oracle/udunits2         (Unidata udunits2 CLI / libudunits2 / R units/udunits2)
     Tier 3 -- External Corpus Hooks (optional CLI flags):
      10. corpus/ucum-xml         (--ucum-xml DIR)
      11. corpus/codata-file      (--codata-file FILE)
      12. corpus/udunits-dir      (--udunits-dir DIR) *)
structure UnitsConf : sig val run : string list -> unit end =
struct
  structure D = Dimension
  structure DA = DimAnalysis
  structure UQ = UncertainQuantity

  val shQuote = Sh.quote
  val trim = Sh.trim
  val isReadable = Sh.exists
  val isDir = Sh.isDir
  val joinPath = OS.Path.concat
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText

  val setupHint =
    "sudo apt install python3-pint python3-scipy libudunits2-dev r-cran-units r-cran-udunits2"

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun fmtSci (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then (if x > 0.0 then "inf" else "-inf")
    else String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 12)) x)

  fun approxAbs (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun splitLines (txt : string) : string list =
    List.filter (fn s => s <> "")
      (List.map (fn s =>
        let val n = String.size s
        in if n > 0 andalso String.sub (s, n - 1) = #"\r"
           then String.substring (s, 0, n - 1) else s
        end)
        (String.fields (fn c => c = #"\n") txt))

  fun splitTab (ln : string) : string list =
    String.fields (fn c => c = #"\t") ln

  val keepSeq = ref 0

  fun withWorkDir (keep : bool) (prefix : string) (f : string -> 'a) : 'a =
    if not keep then ConfHarness.withTempDir prefix f
    else
      let
        val id = !keepSeq
        val () = keepSeq := id + 1
        val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val clean = if prefix = "" then "unitsconf" else prefix
        val dir = "/tmp/" ^ clean ^ "_keep_" ^ Int.toString pid ^ "_" ^ Int.toString id
        val () = FileIo.mkdirs dir
        val () = print ("  [keep] preserved temp dir: " ^ dir ^ "\n")
      in
        f dir
      end

  fun findOnPath (binName : string) : string option =
    let
      val pEnv = Option.getOpt (OS.Process.getEnv "PATH", "/usr/bin:/bin:/usr/local/bin")
      val dirs = String.fields (fn c => c = #":") pEnv
      fun search [] = NONE
        | search (d :: ds) =
            if d = "" then search ds
            else
              let val cand = joinPath (d, binName)
              in if isExec cand then SOME cand else search ds end
    in
      search dirs
    end

  fun pythonBin () : string option =
    if isExec "/usr/bin/python3" then SOME "/usr/bin/python3"
    else findOnPath "python3"

  fun hasPythonModule (py : string, importStmt : string) : bool =
    OS.Process.isSuccess (OS.Process.system (
      shQuote py ^ " -c " ^ shQuote importStmt ^ " >/dev/null 2>&1"))

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val full = cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath
      val ok = OS.Process.isSuccess (OS.Process.system full)
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
    in
      (ok, outTxt, errTxt)
    end

  fun runPythonFile (dir : string, py : string, tag : string, script : string, args : string list)
      : bool * string * string =
    let
      val pyPath = joinPath (dir, tag ^ ".py")
      val () = writeTextFile (pyPath, script)
      val argStr = String.concatWith " " (List.map shQuote args)
      val cmd = shQuote py ^ " " ^ shQuote pyPath ^ (if argStr = "" then "" else " " ^ argStr)
    in
      runShellCapture (dir, tag, cmd)
    end

  datatype oracle_mode = OracleAuto | OracleRequire | OracleNone

  type ctx = {
    mode : oracle_mode,
    keep : bool,
    verbose : bool,
    onlyGroup : string option,
    ucumXml : string option,
    codataFile : string option,
    udunitsDir : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally
  }

  val allGroups : string list = [
    "kat/ucum-functional",
    "kat/codata-2022-iau",
    "kat/nist-sp811",
    "kat/cf-udunits",
    "kat/buckingham-gum",
    "oracle/scipy-constants",
    "oracle/pint",
    "oracle/uncertainties",
    "oracle/udunits2",
    "corpus/ucum-xml",
    "corpus/codata-file",
    "corpus/udunits-dir"
  ]

  fun wantGroup (c : ctx, name : string) : bool =
    let
      val onlyOk =
        case #onlyGroup c of
          NONE => true
        | SOME g => name = g orelse String.isPrefix (g ^ "/") name
    in
      onlyOk andalso ConfHarness.matchesFilter (#opts c, name)
    end

  fun logV (c : ctx, group : string, msg : string) : unit =
    if #verbose c then print ("  [" ^ group ^ "] " ^ msg ^ "\n") else ()

  fun recordPass (c : ctx, group : string, detail : string) : unit =
    (ConfHarness.recordPass (#tally c, group);
     print ("PASS unitsconf [" ^ group ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, group : string, detail : string) : unit =
    (ConfHarness.recordFail (#tally c, group, detail);
     print ("FAIL unitsconf [" ^ group ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, group : string, reason : string) : unit =
    (ConfHarness.recordSkip (#tally c, group, reason);
     print ("SKIP unitsconf [" ^ group ^ "]: " ^ reason ^ "\n"))

  fun recordBool (c : ctx, group : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, group, detail)
    else recordFail (c, group, detail)

  fun handleMissingOracle (c : ctx, group : string, pkgDesc : string) : unit =
    case #mode c of
      OracleRequire =>
        recordFail (c, group, "required oracle missing (" ^ pkgDesc ^ "); install via: " ^ setupHint)
    | OracleAuto =>
        recordSkip (c, group, "missing optional oracle (" ^ pkgDesc ^ "); install via: " ^ setupHint)
    | OracleNone =>
        recordSkip (c, group, "skipped (--no-oracle)")

  fun checkAll (checks : (string * bool) list) : string option =
    case List.find (fn (_, ok) => not ok) checks of
      NONE => NONE
    | SOME (label, _) => SOME label

  (* ======================================================================
     Tier 1: Offline Curated Golden KATs (--no-oracle, always 100% green)
     ====================================================================== *)

  (* 1. UCUM v2.1 Functional Test KATs *)
  fun runKatUcum (c : ctx) : unit =
    let val grp = "kat/ucum-functional"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val pCs = Ucum.parse "mg/dL"
          val pCi = Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} "MG/DL"
          val pAnn = Ucum.parse "10*6/{uL}"
          val pBeats = Ucum.parse "{beats}/min"
          val pAtp = Ucum.parse "mol{ATP}/s"
          val pPi = Ucum.parse "2.[pi].rad"
          val pSlash = Ucum.parse "/min"
          val pArb1 = Ucum.parse "[IU]/mL"
          val pArb2 = Ucum.parse "[IU]/L"
          val pArb3 = Ucum.parse "[CFU]/mL"

          fun ciUnit s = #unit (Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} s)
          fun csUnit s = #unit (Ucum.parse s)

          val specIds = Ucum.specialUnitIds ()
          val canN = Ucum.formatCanonical (#unit (Ucum.parse "N"))
          val canV = Ucum.formatCanonical (#unit (Ucum.parse "V"))

          fun uconv (v, f, t) = Ucum.convert {value = v, fromCode = f, toCode = t}

          val invalidCodes = ["m^2", "m s", "m{bad", "[bad", "Cel/min", "foobar", ""]
          val allInvalidRejected =
            List.all (fn code => Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} code)) invalidCodes

          val phDomainRejected =
            (ignore (uconv (0.0, "mol/L", "[pH]")); false)
            handle UnitError.Error {code = UnitError.LogScaleError, ...} => true
                 | _ => false

          val checks = [
            ("ucumVersion = 2.1", Ucum.ucumVersion = "2.1"),
            ("c/s vs c/i mg/dL compatible", Unit.isCompatible (#unit pCs, #unit pCi)),
            ("c/i SIE/AMP/ANN/HR",
              Unit.isCompatible (ciUnit "M/S", csUnit "m/s")
              andalso Unit.isCompatible (ciUnit "SIE", csUnit "S")
              andalso Unit.isCompatible (ciUnit "AMP", csUnit "A")
              andalso Unit.isCompatible (ciUnit "ANN", csUnit "a")
              andalso Unit.isCompatible (ciUnit "HR", csUnit "h")),
            ("annotation 10*6/{uL}",
              List.length (#annotations pAnn) = 1 andalso #text (hd (#annotations pAnn)) = "uL"),
            ("annotation {beats}/min",
              List.length (#annotations pBeats) = 1
              andalso Dimension.sameExponents (Unit.dimension (#unit pBeats), Dimension.frequency)),
            ("annotation mol{ATP}/s",
              List.length (#annotations pAtp) = 1 andalso #text (hd (#annotations pAtp)) = "ATP"),
            ("2.[pi].rad -> 1 turn",
              approxAbs (1.0e~12,
                UnitConvert.convertReal {src = #unit pPi, dst = SiUnits.turn, value = 1.0}, 1.0)),
            ("60 /min -> 1 Hz",
              approxAbs (1.0e~12,
                UnitConvert.convertReal {src = #unit pSlash, dst = SiUnits.hertz, value = 60.0}, 1.0)),
            ("arbitrary [IU] preserved", #arbitrary pArb1 = SOME "[IU]" andalso #arbitrary pArb2 = SOME "[IU]"),
            ("arbitrary commensurability",
              Ucum.isCommensurable ("[IU]/mL", "[IU]/L")
              andalso not (Ucum.isCommensurable ("[IU]/mL", "[CFU]/mL"))
              andalso not (Ucum.isCommensurable ("[IU]", "1"))
              andalso Option.isSome (#arbitrary pArb3)),
            ("canonical N & V",
              approxAbs (1.0e~12, #factor canN, 1000.0) andalso #code canN = "m.g.s-2"
              andalso approxAbs (1.0e~12, #factor canV, 1000.0) andalso #code canV = "m2.g.s-2.C-1"),
            ("21 special unit IDs",
              List.length specIds = 21 andalso List.all Ucum.isSpecialCode specIds),
            ("special Cel -> [degF]", approxAbs (1.0e~12, uconv (100.0, "Cel", "[degF]"), 212.0)),
            ("special [degF] -> Cel", approxAbs (1.0e~12, uconv (32.0, "[degF]", "Cel"), 0.0)),
            ("special Cel -> [degRe]", approxAbs (1.0e~12, uconv (100.0, "Cel", "[degRe]"), 80.0)),
            ("special mCel -> Cel", approxAbs (1.0e~12, uconv (1000.0, "mCel", "Cel"), 1.0)),
            ("special [pH] -> mol/L", approxRel (1.0e~12, 0.0, uconv (7.0, "[pH]", "mol/L"), 1.0e~7)),
            ("special mol/L -> [pH]", approxAbs (1.0e~12, uconv (1.0e~4, "mol/L", "[pH]"), 4.0)),
            ("special Np -> 1", approxAbs (1.0e~12, uconv (1.0, "Np", "1"), Math.e)),
            ("special B -> 1", approxAbs (1.0e~10, uconv (3.0, "B", "1"), 1000.0)),
            ("special dB -> 1", approxAbs (1.0e~10, uconv (20.0, "dB", "1"), 100.0)),
            ("special dB[SPL] -> Pa", approxRel (1.0e~4, 0.0, uconv (94.0, "dB[SPL]", "Pa"), 1.002374)),
            ("special B[V] -> V", approxAbs (1.0e~12, uconv (2.0, "B[V]", "V"), 10.0)),
            ("special dB[mV] -> V", approxAbs (1.0e~12, uconv (20.0, "dB[mV]", "V"), 0.01)),
            ("special dB[uV] -> V", approxAbs (1.0e~12, uconv (60.0, "dB[uV]", "V"), 0.001)),
            ("special B[10.nV] -> V", approxAbs (1.0e~14, uconv (8.0, "B[10.nV]", "V"), 1.0e~4)),
            ("special dB[W] -> W", approxAbs (1.0e~10, uconv (30.0, "dB[W]", "W"), 1000.0)),
            ("special B[kW] -> W", approxAbs (1.0e~10, uconv (0.0, "B[kW]", "W"), 1000.0)),
            ("special bit_s -> 1", approxAbs (1.0e~12, uconv (8.0, "bit_s", "1"), 256.0)),
            ("special [p'diop] -> deg", approxAbs (1.0e~12, uconv (100.0, "[p'diop]", "deg"), 45.0)),
            ("special %[slope] -> deg", approxAbs (1.0e~12, uconv (100.0, "%[slope]", "deg"), 45.0)),
            ("special [mesh_i] -> mm", approxAbs (1.0e~12, uconv (100.0, "[mesh_i]", "mm"), 0.254)),
            ("special [hp'X]", approxAbs (1.0e~14, uconv (3.0, "[hp'X]", "1"), 1.0e~3)),
            ("special [hp'C]", approxAbs (1.0e~14, uconv (2.0, "[hp'C]", "1"), 1.0e~4)),
            ("special [hp'M]", approxAbs (1.0e~14, uconv (1.0, "[hp'M]", "1"), 1.0e~3)),
            ("special [hp'Q]", approxAbs (1.0e~14, uconv (1.0, "[hp'Q]", "1"), 2.0e~5)),
            ("invalid codes rejected", allInvalidRejected),
            ("pH <= 0 rejected", phDomainRejected)
          ]
        in
          case checkAll checks of
            NONE =>
              recordPass (c, grp,
                "UCUM 2.1 c/s, c/i, annotations, [arbitrary], canonical, all 21 special functions, invalid codes")
          | SOME bad => recordFail (c, grp, "failed check: " ^ bad)
        end
        handle ex => recordFail (c, grp, Sh.exnText ex)
    end

  (* 2. NIST CODATA 2022 + IAU 2012/2015 KATs *)
  fun runKatCodata (c : ctx) : unit =
    let val grp = "kat/codata-2022-iau"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val pi = 4.0 * Math.atan 1.0

          (* Exact 2019 SI defining constants *)
          val cVal = UQ.value PhysConst.c
          val hVal = UQ.value PhysConst.h
          val hbarVal = UQ.value PhysConst.hbar
          val eVal = UQ.value PhysConst.eCharge
          val kBVal = UQ.value PhysConst.kB
          val nAVal = UQ.value PhysConst.nA
          val kCdVal = UQ.value PhysConst.kCd
          val dnuVal = UQ.value PhysConst.deltaNuCs

          (* Derived exact constants *)
          val rDerived = UQ.mul (PhysConst.nA, PhysConst.kB)
          val fDerived = UQ.mul (PhysConst.nA, PhysConst.eCharge)
          val sigmaNum = 2.0 * Math.pow (pi, 5.0) * Math.pow (kBVal, 4.0)
          val sigmaDen = 15.0 * Math.pow (hVal, 3.0) * cVal * cVal
          val sigmaCalc = sigmaNum / sigmaDen

          (* Measured cross-constant identities within combined GUM uncertainty *)
          val c2MuEps = UQ.mul (UQ.pow (PhysConst.c, 2), UQ.mul (PhysConst.mu0, PhysConst.eps0))
          val z0Diff = UQ.sub (PhysConst.z0, UQ.mul (PhysConst.mu0, PhysConst.c))

          (* alpha = e^2 / (4 * pi * eps_0 * hbar * c) *)
          val alphaCalc =
            eVal * eVal / (4.0 * pi * UQ.value PhysConst.eps0 * hbarVal * cVal)
          val alphaRelErr =
            Real.abs (alphaCalc - UQ.value PhysConst.alpha) / UQ.value PhysConst.alpha

          (* a_0 = hbar / (m_e * c * alpha) *)
          val a0Calc =
            hbarVal / (UQ.value PhysConst.mElectron * cVal * UQ.value PhysConst.alpha)
          val a0RelErr =
            Real.abs (a0Calc - UQ.value PhysConst.bohrRadius) / UQ.value PhysConst.bohrRadius

          (* E_h = alpha^2 * m_e * c^2 and 2 * R_inf * h * c *)
          val ehCalc1 =
            Math.pow (UQ.value PhysConst.alpha, 2.0) * UQ.value PhysConst.mElectron * cVal * cVal
          val ehCalc2 =
            2.0 * UQ.value PhysConst.rydberg * hVal * cVal
          val ehVal = UQ.value PhysConst.hartreeEnergy

          (* mu_B = e * hbar / (2 * m_e) and mu_N = e * hbar / (2 * m_p) *)
          val muBCalc = eVal * hbarVal / (2.0 * UQ.value PhysConst.mElectron)
          val muNCalc = eVal * hbarVal / (2.0 * UQ.value PhysConst.mProton)

          (* IAU 2012/2015 nominal constants *)
          val auVal = UQ.value PhysConst.au
          val pcCalc = 648000.0 / pi * auVal
          val lyCalc = cVal * 365.25 * 86400.0

          val checks = [
            ("CODATA count >= 350", PhysConst.count () >= 350),
            ("exact 2019 SI c", approxAbs (0.0, cVal, 299792458.0) andalso UQ.isExact PhysConst.c),
            ("exact 2019 SI h", approxRel (1.0e~15, 0.0, hVal, 6.62607015e~34) andalso UQ.isExact PhysConst.h),
            ("exact 2019 SI e", approxRel (1.0e~15, 0.0, eVal, 1.602176634e~19) andalso UQ.isExact PhysConst.eCharge),
            ("exact 2019 SI kB", approxRel (1.0e~15, 0.0, kBVal, 1.380649e~23) andalso UQ.isExact PhysConst.kB),
            ("exact 2019 SI NA", approxRel (1.0e~15, 0.0, nAVal, 6.02214076e23) andalso UQ.isExact PhysConst.nA),
            ("exact 2019 SI Kcd", approxAbs (0.0, kCdVal, 683.0) andalso UQ.isExact PhysConst.kCd),
            ("exact 2019 SI DeltaNuCs", approxAbs (0.0, dnuVal, 9192631770.0) andalso UQ.isExact PhysConst.deltaNuCs),
            ("hbar = h/(2*pi)", approxRel (1.0e~14, 0.0, hbarVal, hVal / (2.0 * pi))),
            ("R = NA * kB",
              approxRel (1.0e~14, 0.0, UQ.value rDerived, UQ.value PhysConst.gasConstantR)
              andalso UQ.isExact PhysConst.gasConstantR),
            ("F = NA * e",
              approxRel (1.0e~14, 0.0, UQ.value fDerived, UQ.value PhysConst.faraday)
              andalso UQ.isExact PhysConst.faraday),
            ("sigma = 2*pi^5*kB^4/(15*h^3*c^2)",
              approxRel (1.0e~12, 0.0, sigmaCalc, UQ.value PhysConst.stefanBoltzmann)),
            ("c^2 * mu0 * eps0 = 1", approxRel (1.0e~9, 0.0, UQ.value c2MuEps, 1.0)),
            ("Z0 = mu0 * c", approxRel (1.0e~14, 0.0, UQ.value z0Diff, 0.0) orelse approxAbs (1.0e~20, UQ.value z0Diff, 0.0)),
            ("alpha identity", alphaRelErr < 1.0e~9),
            ("Bohr radius a0 identity", a0RelErr < 1.0e~9),
            ("Hartree Eh = alpha^2*me*c^2", approxRel (1.0e~9, 0.0, ehCalc1, ehVal)),
            ("Hartree Eh = 2*Rinf*h*c", approxRel (1.0e~9, 0.0, ehCalc2, ehVal)),
            ("Bohr magneton muB", approxRel (1.0e~9, 0.0, muBCalc, UQ.value PhysConst.bohrMagneton)),
            ("Nuclear magneton muN", approxRel (1.0e~9, 0.0, muNCalc, UQ.value PhysConst.nuclearMagneton)),
            ("IAU AU = 149597870700 m", approxAbs (0.0, auVal, 149597870700.0) andalso UQ.isExact PhysConst.au),
            ("IAU parsec", approxRel (1.0e~12, 0.0, UQ.value PhysConst.parsec, pcCalc)),
            ("IAU light-year", approxRel (1.0e~12, 0.0, UQ.value PhysConst.lightYear, lyCalc)),
            ("IAU solar/earth nominals",
              approxRel (1.0e~12, 0.0, UQ.value PhysConst.gmSun, 1.3271244e20)
              andalso approxRel (1.0e~12, 0.0, UQ.value PhysConst.gmEarth, 3.986004e14)
              andalso approxRel (1.0e~12, 0.0, UQ.value PhysConst.solarRadius, 6.957e8)
              andalso approxRel (1.0e~12, 0.0, UQ.value PhysConst.solarLuminosity, 3.828e26))
          ]
        in
          case checkAll checks of
            NONE =>
              recordPass (c, grp,
                "NIST CODATA 2022 (" ^ Int.toString (PhysConst.count ()) ^
                " entries), 7 exact 2019 SI constants, R/F/sigma/alpha/Z0/a0/Eh/muB/muN identities, IAU 2012/2015")
          | SOME bad => recordFail (c, grp, "failed check: " ^ bad)
        end
        handle ex => recordFail (c, grp, Sh.exnText ex)
    end

  (* 3. NIST SP 811 Conversion KATs *)
  fun runKatNistSp811 (c : ctx) : unit =
    let val grp = "kat/nist-sp811"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)
          fun exactConv (v, src, dst) =
            UnitConvert.convertRationalOpt {src = src, dst = dst, value = v}
          fun realConv (v, src, dst) =
            UnitConvert.convertReal {src = src, dst = dst, value = v}

          val usFtDiff =
            realConv (1000000.0, SiUnits.usSurveyFoot, SiUnits.meter)
            - realConv (1000000.0, SiUnits.foot, SiUnits.meter)

          val lbfExpected = 0.45359237 * 9.80665
          val psiExpected = lbfExpected / (0.0254 * 0.0254)
          val hpExpected = 550.0 * 0.3048 * lbfExpected

          val checks = [
            ("1 in = 254/10000 m (exact)",
              exactConv (Rational.one, SiUnits.inch, SiUnits.meter) = SOME (rat (254, 10000))),
            ("1 ft = 12 in (exact)",
              exactConv (Rational.one, SiUnits.foot, SiUnits.inch) = SOME (Rational.fromInt 12)),
            ("1 yd = 3 ft (exact)",
              exactConv (Rational.one, SiUnits.yard, SiUnits.foot) = SOME (Rational.fromInt 3)),
            ("1 mi = 5280 ft (exact)",
              exactConv (Rational.one, SiUnits.mile, SiUnits.foot) = SOME (Rational.fromInt 5280)),
            ("1 us_ft = 1200/3937 m (exact)",
              exactConv (Rational.one, SiUnits.usSurveyFoot, SiUnits.meter) = SOME (rat (1200, 3937))),
            ("1e6 us_ft - 1e6 ft ~ 0.6096012 m",
              approxRel (1.0e~5, 0.0, usFtDiff, 0.6096012)),
            ("1 nmi = 1852 m (exact)",
              exactConv (Rational.one, SiUnits.nauticalMile, SiUnits.meter) = SOME (Rational.fromInt 1852)),
            ("1 kt = 1852/3600 m/s",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.knot, Unit.divOp (SiUnits.meter, SiUnits.second)), 1852.0 / 3600.0)),
            ("1 acre = 4046.8564224 m^2",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.acre, Unit.pow (SiUnits.meter, 2)), 4046.8564224)),
            ("1 lb = 0.45359237 kg (exact)",
              exactConv (Rational.one, SiUnits.pound, SiUnits.kilogram) = SOME (rat (45359237, 100000000))),
            ("16 oz = 1 lb (exact)",
              exactConv (Rational.fromInt 16, SiUnits.ounce, SiUnits.pound) = SOME Rational.one),
            ("1 ozt = 31.1034768 g (exact)",
              exactConv (Rational.one, SiUnits.troyOunce, SiUnits.gram) = SOME (rat (311034768, 10000000))),
            ("1 gal_us = 3.785411784 L",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.gallonUs, SiUnits.liter), 3.785411784)),
            ("1 gal_uk = 4.54609 L",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.gallonUk, SiUnits.liter), 4.54609)),
            ("1 cal_IT = 4.1868 J",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.calorieIt, SiUnits.joule), 4.1868)),
            ("1 cal_th = 4.184 J",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.calorieTh, SiUnits.joule), 4.184)),
            ("1 Btu_IT = 1055.05585262 J",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.btuIt, SiUnits.joule), 1055.05585262)),
            ("1 lbf = 4.4482216152605 N",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.poundForce, SiUnits.newton), lbfExpected)),
            ("1 psi = 6894.757293168361 Pa",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.psi, SiUnits.pascal), psiExpected)),
            ("1 hp = 745.6998715822702 W",
              approxRel (1.0e~12, 0.0, realConv (1.0, SiUnits.horsepower, SiUnits.watt), hpExpected)),
            ("1 atm = 760 Torr (exact)",
              exactConv (Rational.one, SiUnits.atm, SiUnits.torr) = SOME (Rational.fromInt 760)),
            ("360 deg = 1 turn (exact pi cancellation)",
              exactConv (Rational.fromInt 360, SiUnits.degree, SiUnits.turn) = SOME Rational.one),
            ("affine 0 degC = 32 degF = 273.15 K",
              approxAbs (1.0e~12, realConv (0.0, SiUnits.degC, SiUnits.degF), 32.0)
              andalso approxAbs (1.0e~12, realConv (0.0, SiUnits.degC, SiUnits.kelvin), 273.15)),
            ("affine -40 degC = -40 degF",
              approxAbs (1.0e~12, realConv (~40.0, SiUnits.degC, SiUnits.degF), ~40.0)),
            ("delta 100 ddegC = 180 ddegF",
              approxAbs (1.0e~12,
                UnitConvert.convertRealDelta {src = SiUnits.deltaDegC, dst = SiUnits.deltaDegF, delta = 100.0},
                180.0))
          ]
        in
          case checkAll checks of
            NONE =>
              recordPass (c, grp,
                "NIST SP 811 SI/Imperial/US Customary/Survey ft/Troy/gal/cal/BTU/lbf/psi/hp/affine KATs")
          | SOME bad => recordFail (c, grp, "failed check: " ^ bad)
        end
        handle ex => recordFail (c, grp, Sh.exnText ex)
    end

  (* 4. CF-1.11 & UDUNITS-2 Calendar + Logarithmic Unit KATs *)
  fun runKatCfUdunits (c : ctx) : unit =
    let val grp = "kat/cf-udunits"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          fun ymdOf (inst : DateTime.instant) =
            CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain inst))

          val trStd = Udunits.parseTimeRef {calendar = Udunits.CfStandard} "days since 1582-10-04 00:00:00 UTC"
          val ymdStdNext = ymdOf (Udunits.offsetToInstant (trStd, 1.0))

          val trPro = Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian} "days since 1582-10-04 00:00:00 UTC"
          val ymdProNext = ymdOf (Udunits.offsetToInstant (trPro, 1.0))

          val trJul = Udunits.parseTimeRef {calendar = Udunits.CfJulian} "days since 1900-02-28 00:00:00 UTC"
          val instJulNext = Udunits.offsetToInstant (trJul, 1.0)
          val cdJulNext = DateTime.plainDate (DateTime.instantToUtcPlain instJulNext)
          val ymdJulGreg = CivilDate.toYmd cdJulNext
          val calJulNext = CalendarSystem.fromCivilDate CalendarSystem.Julian cdJulNext

          val trNoLeap = Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 2000-01-01 00:00:00 UTC"
          val ymdNoLeap = ymdOf (Udunits.offsetToInstant (trNoLeap, 365.0))

          val trAllLeap = Udunits.parseTimeRef {calendar = Udunits.CfAllLeap} "days since 2001-01-01 00:00:00 UTC"
          val ymdAllLeap = ymdOf (Udunits.offsetToInstant (trAllLeap, 366.0))

          val tr360 = Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 2000-01-01 00:00:00 UTC"
          val ymd360 = ymdOf (Udunits.offsetToInstant (tr360, 360.0))

          val trHr = Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian} "hours since 2000-01-01 00:00:00 UTC"
          val trDay = Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian} "days since 2000-01-02 00:00:00 UTC"
          val shiftedDays = Udunits.convertTimeRef {src = trHr, dst = trDay, offset = 36.0}

          (* Logarithmic UDUNITS-2 units *)
          val uLgMw = Udunits.parseUnit "lg(re 1 mW)"
          val uDbm = Udunits.parseUnit "0.1 lg(re 1 mW)"
          val uLn = Udunits.parseUnit "ln(re 1)"
          val uLb = Udunits.parseUnit "lb(re 1)"

          val cals = [
            (Udunits.CfStandard, "standard"),
            (Udunits.CfGregorian, "gregorian"),
            (Udunits.CfProlepticGregorian, "proleptic_gregorian"),
            (Udunits.CfJulian, "julian"),
            (Udunits.CfNoLeap, "noleap"),
            (Udunits.CfAllLeap, "all_leap"),
            (Udunits.Cf360Day, "360_day")
          ]
          val calAttrOk =
            List.all (fn (cal, s) =>
              Udunits.calendarToString cal = s
              andalso Udunits.calendarFromString s = SOME cal) cals

          val checks = [
            ("CF calendar strings", calAttrOk),
            ("CfStandard 1582-10-04 + 1d = 1582-10-15",
              ymdStdNext = {year = 1582, month = 10, day = 15}),
            ("CfProlepticGregorian 1582-10-04 + 1d = 1582-10-05",
              ymdProNext = {year = 1582, month = 10, day = 5}),
            ("CfJulian 1900-02-28 + 1d = 1900-02-29 Julian (1900-03-13 Greg)",
              ymdJulGreg = {year = 1900, month = 2, day = 29} orelse
              (ymdJulGreg = {year = 1900, month = 3, day = 13}
               andalso #year calJulNext = 1900 andalso #month calJulNext = 2 andalso #day calJulNext = 29)),
            ("CfNoLeap 2000 + 365d = 2001-01-01",
              ymdNoLeap = {year = 2001, month = 1, day = 1}),
            ("CfAllLeap 2001 + 366d = 2002-01-01",
              ymdAllLeap = {year = 2002, month = 1, day = 1}),
            ("Cf360Day 2000 + 360d = 2001-01-01",
              ymd360 = {year = 2001, month = 1, day = 1}),
            ("convertTimeRef 36h since Jan 1 = 0.5d since Jan 2",
              approxAbs (1.0e~12, shiftedDays, 0.5)),
            ("lg(re 1 mW) 3 -> 1 W",
              approxRel (1.0e~12, 0.0,
                UnitConvert.convertReal {src = uLgMw, dst = SiUnits.watt, value = 3.0}, 1.0)),
            ("0.1 lg(re 1 mW) 30 -> 1 W",
              approxRel (1.0e~12, 0.0,
                UnitConvert.convertReal {src = uDbm, dst = SiUnits.watt, value = 30.0}, 1.0)),
            ("0.1 lg(re 1 mW) 0 -> 1 mW",
              approxRel (1.0e~12, 0.0,
                UnitConvert.convertReal {src = uDbm, dst = SiUnits.watt, value = 0.0}, 1.0e~3)),
            ("lg(re 1 mW) <-> 0.1 lg(re 1 mW)",
              approxAbs (1.0e~12,
                UnitConvert.convertReal {src = uLgMw, dst = uDbm, value = 3.0}, 30.0)),
            ("ln(re 1) 1 -> e",
              approxRel (1.0e~12, 0.0,
                UnitConvert.convertReal {src = uLn, dst = Unit.dimensionless, value = 1.0}, Math.e)),
            ("lb(re 1) 10 -> 1024",
              approxRel (1.0e~12, 0.0,
                UnitConvert.convertReal {src = uLb, dst = Unit.dimensionless, value = 10.0}, 1024.0))
          ]
        in
          case checkAll checks of
            NONE =>
              recordPass (c, grp,
                "CF-1.11 all 6 calendars (1582 reform, Julian 1900-02-29, noleap, all_leap, 360_day) + UDUNITS-2 lg/ln/lb")
          | SOME bad => recordFail (c, grp, "failed check: " ^ bad)
        end
        handle ex => recordFail (c, grp, Sh.exnText ex)
    end

  (* 5. Buckingham Pi Fluid Mechanics / Heat Transfer & GUM Correlated Uncertainty KATs *)
  fun runKatBuckinghamGum (c : ctx) : unit =
    let val grp = "kat/buckingham-gum"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val dimNu = D.divOp (D.area, D.time)
          val dimHeatCoeff = D.divOp (D.power, D.mul (D.area, D.temperature))
          val dimThermCond = D.divOp (D.power, D.mul (D.length, D.temperature))
          val dimCp = D.divOp (D.energy, D.mul (D.mass, D.temperature))
          val dimSurfTen = D.divOp (D.force, D.length)
          val dimBetaT = D.inv D.temperature

          fun isPiDimensionless (vars : DA.var_spec list) (g : DA.pi_group) : bool =
            let
              fun findDim nm =
                case List.find (fn v : DA.var_spec => #name v = nm) vars of
                  SOME v => #dim v
                | NONE => D.one
              val prod =
                List.foldl (fn ((nm, q), acc) =>
                  D.mul (acc, D.powRat (findDim nm, q))) D.one (#factors g)
            in
              D.isDimensionless prod
            end

          fun expOf (nm : string, g : DA.pi_group) : Rational.t =
            case List.find (fn (x, _) => x = nm) (#factors g) of
              SOME (_, q) => q
            | NONE => Rational.zero

          fun groupHasRatio (g : DA.pi_group, numVars : string list, denVars : string list) : bool =
            let
              val e0 = expOf (hd numVars, g)
              val nonZero = not (Rational.isZero e0)
              val numOk = List.all (fn nm => expOf (nm, g) = e0) numVars
              val denOk = List.all (fn nm => expOf (nm, g) = Rational.~ e0) denVars
            in
              nonZero andalso numOk andalso denOk
            end

          val varsRe : DA.var_spec list = [
            {name = "rho", dim = D.density},
            {name = "v", dim = D.velocity},
            {name = "L", dim = D.length},
            {name = "mu", dim = D.dynamicViscosity}
          ]
          val pisRe = DA.buckinghamPi varsRe

          val varsFr : DA.var_spec list = [
            {name = "v", dim = D.velocity},
            {name = "g", dim = D.acceleration},
            {name = "L", dim = D.length}
          ]
          val pisFr = DA.buckinghamPi varsFr

          val varsMa : DA.var_spec list = [
            {name = "v", dim = D.velocity},
            {name = "c", dim = D.velocity}
          ]
          val pisMa = DA.buckinghamPi varsMa

          val varsNu : DA.var_spec list = [
            {name = "h", dim = dimHeatCoeff},
            {name = "L", dim = D.length},
            {name = "k", dim = dimThermCond}
          ]
          val pisNu = DA.buckinghamPi varsNu

          val varsPr : DA.var_spec list = [
            {name = "cp", dim = dimCp},
            {name = "mu", dim = D.dynamicViscosity},
            {name = "k", dim = dimThermCond}
          ]
          val pisPr = DA.buckinghamPi varsPr

          val varsWe : DA.var_spec list = [
            {name = "rho", dim = D.density},
            {name = "v", dim = D.velocity},
            {name = "L", dim = D.length},
            {name = "sigma", dim = dimSurfTen}
          ]
          val pisWe = DA.buckinghamPi varsWe

          (* Rayleigh convection: 6 vars (L,T,Theta -> 3 Pi groups) and 4-var buoyancy form (L,T -> 2 Pi groups) *)
          val varsRa : DA.var_spec list = [
            {name = "g", dim = D.acceleration},
            {name = "beta", dim = dimBetaT},
            {name = "dT", dim = D.temperature},
            {name = "L", dim = D.length},
            {name = "nu", dim = dimNu},
            {name = "alpha", dim = dimNu}
          ]
          val pisRa = DA.buckinghamPi varsRa
          val varsRaCombined : DA.var_spec list = [
            {name = "gBetaDt", dim = D.acceleration},
            {name = "L", dim = D.length},
            {name = "nu", dim = dimNu},
            {name = "alpha", dim = dimNu}
          ]
          val pisRaCombined = DA.buckinghamPi varsRaCombined

          (* Check Ra = g * beta * dT * L^3 / (nu * alpha) is dimensionless *)
          val raExpr = DA.DimDiv (
            DA.DimMul (DA.DimVar "g",
              DA.DimMul (DA.DimVar "beta",
                DA.DimMul (DA.DimVar "dT", DA.DimPow (DA.DimVar "L", 3)))),
            DA.DimMul (DA.DimVar "nu", DA.DimVar "alpha"))
          val raHomog =
            case DA.checkFormula {env = varsRa, expr = raExpr} of
              DA.Homogeneous d => D.isDimensionless d
            | DA.Inhomogeneous _ => false

          (* GUM correlated uncertainty KATs *)
          val x = UQ.fromValUnc {value = 10.0, stdUnc = 0.25, unit = SiUnits.meter, tag = SOME "x"}
          val diffSelf = UQ.sub (x, x)
          val ratioSelf = UQ.divOp (x, x)

          val cov = Vector.fromList [
            Vector.fromList [0.04, 0.036],
            Vector.fromList [0.036, 0.09]
          ]
          val corrVec = UQ.fromCorrelated {
            means = Vector.fromList [5.0, 3.0],
            covMatrix = cov,
            units = Vector.fromList [SiUnits.meter, SiUnits.meter],
            tags = Vector.fromList [SOME "a", SOME "b"]
          }
          val a = Vector.sub (corrVec, 0)
          val b = Vector.sub (corrVec, 1)
          val sumAB = UQ.add (a, b)
          val diffAB = UQ.sub (a, b)

          val covRank1 = Vector.fromList [
            Vector.fromList [0.04, 0.04],
            Vector.fromList [0.04, 0.04]
          ]
          val corrOne = UQ.fromCorrelated {
            means = Vector.fromList [2.0, 2.0],
            covMatrix = covRank1,
            units = Vector.fromList [SiUnits.second, SiUnits.second],
            tags = Vector.fromList [SOME "t1", SOME "t2"]
          }
          val diffRank1 = UQ.sub (Vector.sub (corrOne, 0), Vector.sub (corrOne, 1))

          val daltonToKg = UQ.to (UQ.exact (1.0, SiUnits.dalton), SiUnits.kilogram)

          val checks = [
            ("Re group count = 1 & dimensionless",
              List.length pisRe = 1 andalso isPiDimensionless varsRe (hd pisRe)
              andalso groupHasRatio (hd pisRe, ["rho", "v", "L"], ["mu"])),
            ("Fr group count = 1 & dimensionless",
              List.length pisFr = 1 andalso isPiDimensionless varsFr (hd pisFr)),
            ("Ma group count = 1 & dimensionless",
              List.length pisMa = 1 andalso isPiDimensionless varsMa (hd pisMa)
              andalso groupHasRatio (hd pisMa, ["v"], ["c"])),
            ("Nu group count = 1 & dimensionless",
              List.length pisNu = 1 andalso isPiDimensionless varsNu (hd pisNu)
              andalso groupHasRatio (hd pisNu, ["h", "L"], ["k"])),
            ("Pr group count = 1 & dimensionless",
              List.length pisPr = 1 andalso isPiDimensionless varsPr (hd pisPr)
              andalso groupHasRatio (hd pisPr, ["cp", "mu"], ["k"])),
            ("We group count = 1 & dimensionless",
              List.length pisWe = 1 andalso isPiDimensionless varsWe (hd pisWe)),
            ("Ra system (3 Pi groups; 2 combined) & Ra formula dimensionless",
              List.length pisRa = 3 andalso List.all (isPiDimensionless varsRa) pisRa
              andalso List.length pisRaCombined = 2 andalso List.all (isPiDimensionless varsRaCombined) pisRaCombined
              andalso raHomog),
            ("GUM x - x = 0 +/- 0",
              approxAbs (0.0, UQ.value diffSelf, 0.0) andalso UQ.isExact diffSelf),
            ("GUM x / x = 1 +/- 0",
              approxAbs (0.0, UQ.value ratioSelf, 1.0) andalso UQ.isExact ratioSelf),
            ("GUM correlated Var(a+b) = 0.202",
              approxAbs (1.0e~12, UQ.variance sumAB, 0.202)),
            ("GUM correlated Var(a-b) = 0.058",
              approxAbs (1.0e~12, UQ.variance diffAB, 0.058)),
            ("GUM correlation(a, b) = 0.6",
              case UQ.correlation (a, b) of
                SOME r => approxAbs (1.0e~12, r, 0.6)
              | NONE => false),
            ("GUM rho=1.0 cancellation",
              approxAbs (1.0e~12, UQ.stdUnc diffRank1, 0.0)),
            ("GUM dalton -> kg propagates m_u uncertainty",
              UQ.stdUnc daltonToKg > 0.0
              andalso approxRel (1.0e~8, 0.0, UQ.value daltonToKg, UQ.value PhysConst.atomicMassUnit))
          ]
        in
          case checkAll checks of
            NONE =>
              recordPass (c, grp,
                "Buckingham Pi (Re, Fr, Ma, Nu, Pr, We, Ra) + GUM correlation, self-cancellation & factor uncertainty")
          | SOME bad => recordFail (c, grp, "failed check: " ^ bad)
        end
        handle ex => recordFail (c, grp, Sh.exnText ex)
    end

  (* ======================================================================
     Tier 2: Live Multi-Engine Differential Oracles
     ====================================================================== *)

  (* 6. Python scipy.constants Differential Oracle *)
  fun runOracleScipy (c : ctx) : unit =
    let val grp = "oracle/scipy-constants"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + python3-scipy")
        | SOME py =>
            if not (hasPythonModule (py, "import scipy.constants")) then
              handleMissingOracle (c, grp, "python3-scipy")
            else
              withWorkDir (#keep c) "unitsconf-scipy" (fn dir =>
                let
                  (* (scipy_key, tolKind): 0 = exact SI defining, 1 = truncated 10-sig-fig exact derived, 2 = measured *)
                  val constPairs : (string * int) list = [
                    ("speed of light in vacuum", 0),
                    ("Planck constant", 0),
                    ("elementary charge", 0),
                    ("Boltzmann constant", 0),
                    ("Avogadro constant", 0),
                    ("luminous efficacy", 0),
                    ("molar gas constant", 1),
                    ("Faraday constant", 1),
                    ("Stefan-Boltzmann constant", 1),
                    ("standard acceleration of gravity", 0),
                    ("standard atmosphere", 0),
                    ("Newtonian constant of gravitation", 2),
                    ("fine-structure constant", 2),
                    ("electron mass", 2),
                    ("proton mass", 2),
                    ("neutron mass", 2),
                    ("muon mass", 2),
                    ("atomic mass constant", 2),
                    ("Rydberg constant", 2),
                    ("Bohr radius", 2),
                    ("Hartree energy", 2),
                    ("vacuum electric permittivity", 2),
                    ("vacuum mag. permeability", 2),
                    ("Bohr magneton", 2),
                    ("nuclear magneton", 2)
                  ]
                  val unitChecks : (string * real) list = [
                    ("inch", UnitConvert.convertReal {src = SiUnits.inch, dst = SiUnits.meter, value = 1.0}),
                    ("foot", UnitConvert.convertReal {src = SiUnits.foot, dst = SiUnits.meter, value = 1.0}),
                    ("yard", UnitConvert.convertReal {src = SiUnits.yard, dst = SiUnits.meter, value = 1.0}),
                    ("mile", UnitConvert.convertReal {src = SiUnits.mile, dst = SiUnits.meter, value = 1.0}),
                    ("nautical_mile", UnitConvert.convertReal {src = SiUnits.nauticalMile, dst = SiUnits.meter, value = 1.0}),
                    ("pound", UnitConvert.convertReal {src = SiUnits.pound, dst = SiUnits.kilogram, value = 1.0}),
                    ("ounce", UnitConvert.convertReal {src = SiUnits.ounce, dst = SiUnits.kilogram, value = 1.0}),
                    ("calorie", UnitConvert.convertReal {src = SiUnits.calorieTh, dst = SiUnits.joule, value = 1.0}),
                    ("Btu", UnitConvert.convertReal {src = SiUnits.btuIt, dst = SiUnits.joule, value = 1.0}),
                    ("horsepower", UnitConvert.convertReal {src = SiUnits.horsepower, dst = SiUnits.watt, value = 1.0}),
                    ("bar", UnitConvert.convertReal {src = SiUnits.bar, dst = SiUnits.pascal, value = 1.0}),
                    ("atm", UnitConvert.convertReal {src = SiUnits.atm, dst = SiUnits.pascal, value = 1.0}),
                    ("torr", UnitConvert.convertReal {src = SiUnits.torr, dst = SiUnits.pascal, value = 1.0}),
                    ("psi", UnitConvert.convertReal {src = SiUnits.psi, dst = SiUnits.pascal, value = 1.0}),
                    ("degree", UnitConvert.convertReal {src = SiUnits.degree, dst = SiUnits.radian, value = 1.0}),
                    ("arcmin", UnitConvert.convertReal {src = SiUnits.arcmin, dst = SiUnits.radian, value = 1.0}),
                    ("arcsec", UnitConvert.convertReal {src = SiUnits.arcsec, dst = SiUnits.radian, value = 1.0}),
                    ("electron_volt", UnitConvert.convertReal {src = SiUnits.electronVolt, dst = SiUnits.joule, value = 1.0}),
                    ("au", UnitConvert.convertReal {src = SiUnits.au, dst = SiUnits.meter, value = 1.0}),
                    ("parsec", UnitConvert.convertReal {src = SiUnits.parsec, dst = SiUnits.meter, value = 1.0}),
                    ("light_year", UnitConvert.convertReal {src = SiUnits.lightYear, dst = SiUnits.meter, value = 1.0})
                  ]
                  val specPath = joinPath (dir, "scipy_queries.tsv")
                  val specText =
                    String.concat (
                      List.map (fn (nm, _) => "C\t" ^ nm ^ "\n") constPairs
                      @ List.map (fn (nm, _) => "U\t" ^ nm ^ "\n") unitChecks
                    )
                  val () = writeTextFile (specPath, specText)
                  val pyScript = String.concat [
                    "import sys\n",
                    "import scipy.constants as sc\n",
                    "with open(sys.argv[1], 'r') as f:\n",
                    "    for line in f:\n",
                    "        line = line.rstrip('\\n')\n",
                    "        if not line:\n",
                    "            continue\n",
                    "        kind, name = line.split('\\t', 1)\n",
                    "        if kind == 'C':\n",
                    "            val, _unit, unc = sc.physical_constants[name]\n",
                    "            print(f'C\\t{name}\\t{val:.17e}\\t{unc:.17e}')\n",
                    "        else:\n",
                    "            val = float(getattr(sc, name))\n",
                    "            print(f'U\\t{name}\\t{val:.17e}\\t0.0')\n"
                  ]
                  val (okCmd, outTxt, errTxt) = runPythonFile (dir, py, "scipy_oracle", pyScript, [specPath])
                in
                  if not okCmd then
                    recordFail (c, grp, "scipy oracle script failed: " ^ errTxt)
                  else
                    let
                      val rows = splitLines outTxt
                      fun findTolKind nm =
                        case List.find (fn (x, _) => x = nm) constPairs of
                          SOME (_, k) => k
                        | NONE => 2
                      fun findRuneUnitVal nm =
                        case List.find (fn (x, _) => x = nm) unitChecks of
                          SOME (_, v) => SOME v
                        | NONE => NONE
                      val bad = ref ([] : string list)
                      val checked = ref 0
                      val () =
                        List.app (fn row =>
                          case splitTab row of
                            ["C", nm, vStr, uStr] =>
                              (case (PhysConst.lookup nm, parseReal vStr, parseReal uStr) of
                                 (SOME e, SOME sv, SOME su) =>
                                   let
                                     val rv = #value e
                                     val ru = #stdUnc e
                                     val kind = findTolKind nm
                                     val tol =
                                       if kind = 0 then 1.0e~13 * Real.max (1.0, Real.abs sv)
                                       else if kind = 1 then 1.0e~9 * Real.max (1.0, Real.abs sv)
                                       else Real.max (1.0e~7 * Real.abs sv, 10.0 * (ru + su))
                                     val diff = Real.abs (rv - sv)
                                   in
                                     checked := !checked + 1;
                                     logV (c, grp, nm ^ ": rune=" ^ fmtSci rv ^ " scipy=" ^ fmtSci sv);
                                     if not (Real.isFinite diff) orelse diff > tol then
                                       bad := ("C " ^ nm ^ " diff=" ^ fmtSci diff ^ " tol=" ^ fmtSci tol) :: !bad
                                     else ()
                                   end
                               | _ => bad := ("C lookup/parse failed: " ^ nm) :: !bad)
                          | ["U", nm, vStr, _] =>
                              (case (findRuneUnitVal nm, parseReal vStr) of
                                 (SOME rv, SOME sv) =>
                                   let
                                     val tol = 1.0e~11 * Real.max (1.0, Real.abs sv)
                                     val diff = Real.abs (rv - sv)
                                   in
                                     checked := !checked + 1;
                                     if not (Real.isFinite diff) orelse diff > tol then
                                       bad := ("U " ^ nm ^ " diff=" ^ fmtSci diff ^ " tol=" ^ fmtSci tol) :: !bad
                                     else ()
                                   end
                               | _ => bad := ("U parse failed: " ^ nm) :: !bad)
                          | _ => bad := ("malformed scipy output row: " ^ row) :: !bad)
                          rows
                      val expectedCount = List.length constPairs + List.length unitChecks
                    in
                      if !checked <> expectedCount then
                        recordFail (c, grp,
                          "expected " ^ Int.toString expectedCount ^ " rows, got " ^ Int.toString (!checked))
                      else if not (List.null (!bad)) then
                        recordFail (c, grp, String.concatWith "; " (List.rev (!bad)))
                      else
                        recordPass (c, grp,
                          Int.toString (!checked) ^
                          " scipy.constants CODATA + unit factor differential checks (with CODATA 2018/2022 uncertainty window)")
                    end
                end
                handle ex => recordFail (c, grp, Sh.exnText ex))
    end

  (* 7. Python pint Differential Oracle *)
  fun runOraclePint (c : ctx) : unit =
    let val grp = "oracle/pint"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + python3-pint")
        | SOME py =>
            if not (hasPythonModule (py, "import pint")) then
              handleMissingOracle (c, grp, "python3-pint")
            else
              withWorkDir (#keep c) "unitsconf-pint" (fn dir =>
                let
                  val cases : (string * real * string * string * real * string) list = [
                    ("120 km/h -> m/s", 120.0, "km/h", "m/s",
                      UnitConvert.convertReal {
                        src = UnitFormat.parseUnit "km/h",
                        dst = UnitFormat.parseUnit "m/s",
                        value = 120.0
                      }, "linear"),
                    ("1000 Btu_IT/h -> W", 1000.0, "Btu / hour", "watt",
                      UnitConvert.convertReal {
                        src = Unit.divOp (SiUnits.btuIt, SiUnits.hour),
                        dst = SiUnits.watt,
                        value = 1000.0
                      }, "linear"),
                    ("30 psi -> kPa", 30.0, "psi", "kPa",
                      UnitConvert.convertReal {
                        src = SiUnits.psi,
                        dst = Unit.withPrefix (valOf (Unit.lookupPrefix "k"), SiUnits.pascal),
                        value = 30.0
                      }, "linear"),
                    ("2.5 kWh -> MJ", 2.5, "kWh", "MJ",
                      UnitConvert.convertReal {
                        src = SiUnits.kilowattHour,
                        dst = Unit.withPrefix (valOf (Unit.lookupPrefix "M"), SiUnits.joule),
                        value = 2.5
                      }, "linear"),
                    ("13.534 g/cm^3 -> kg/m^3", 13.534, "g / cm ** 3", "kg / m ** 3",
                      UnitConvert.convertReal {
                        src = UnitFormat.parseUnit "g/cm^3",
                        dst = UnitFormat.parseUnit "kg/m^3",
                        value = 13.534
                      }, "linear"),
                    ("30 mi/gal_us -> km/L", 30.0, "mile / gallon", "km / liter",
                      UnitConvert.convertReal {
                        src = Unit.divOp (SiUnits.mile, SiUnits.gallonUs),
                        dst = Unit.divOp (SiUnits.kilometer, SiUnits.liter),
                        value = 30.0
                      }, "linear"),
                    ("37 degC -> degF", 37.0, "degC", "degF",
                      UnitConvert.convertReal {src = SiUnits.degC, dst = SiUnits.degF, value = 37.0},
                      "affine"),
                    ("68 degF -> K", 68.0, "degF", "K",
                      UnitConvert.convertReal {src = SiUnits.degF, dst = SiUnits.kelvin, value = 68.0},
                      "affine"),
                    ("500 nm -> THz (spectroscopy)", 500.0, "nm", "THz",
                      UnitConvert.convertRealWith (UnitConvert.withContext (UnitRegistry.spectroscopy ())) {
                        src = SiUnits.nanometer,
                        dst = Unit.withPrefix (valOf (Unit.lookupPrefix "T"), SiUnits.hertz),
                        value = 500.0
                      }, "spectroscopy"),
                    ("300 K -> eV (boltzmann)", 300.0, "K", "eV",
                      UnitConvert.convertRealWith (UnitConvert.withContext (UnitRegistry.boltzmann ())) {
                        src = SiUnits.kelvin,
                        dst = SiUnits.electronVolt,
                        value = 300.0
                      }, "boltzmann")
                  ]
                  val specPath = joinPath (dir, "pint_cases.tsv")
                  val () = writeTextFile (specPath,
                    String.concat (List.map (fn (id, v, s, d, _, modeTag) =>
                      id ^ "\t" ^ fmtSci v ^ "\t" ^ s ^ "\t" ^ d ^ "\t" ^ modeTag ^ "\n") cases))
                  val pyScript = String.concat [
                    "import sys, pint\n",
                    "ureg = pint.UnitRegistry()\n",
                    "with open(sys.argv[1], 'r') as f:\n",
                    "    for line in f:\n",
                    "        cid, v, s, d, mode = line.rstrip('\\n').split('\\t')\n",
                    "        q = ureg.Quantity(float(v), s)\n",
                    "        if mode in ('spectroscopy', 'boltzmann'):\n",
                    "            with ureg.context(mode):\n",
                    "                res = q.to(d).magnitude\n",
                    "        else:\n",
                    "            res = q.to(d).magnitude\n",
                    "        print(f'{cid}\\t{res:.17e}')\n"
                  ]
                  val (okCmd, outTxt, errTxt) = runPythonFile (dir, py, "pint_oracle", pyScript, [specPath])
                in
                  if not okCmd then
                    recordFail (c, grp, "pint oracle script failed: " ^ errTxt)
                  else
                    let
                      val rows = splitLines outTxt
                      val bad = ref ([] : string list)
                      val checked = ref 0
                      val () =
                        List.app (fn row =>
                          case splitTab row of
                            [cid, pvStr] =>
                              (case (List.find (fn (x, _, _, _, _, _) => x = cid) cases, parseReal pvStr) of
                                 (SOME (_, _, _, _, rv, _), SOME pv) =>
                                   let
                                     val tol = 1.0e~9 * Real.max (1.0, Real.abs pv)
                                     val diff = Real.abs (rv - pv)
                                   in
                                     checked := !checked + 1;
                                     if not (Real.isFinite diff) orelse diff > tol then
                                       bad := (cid ^ " rune=" ^ fmtSci rv ^ " pint=" ^ fmtSci pv) :: !bad
                                     else ()
                                   end
                               | _ => bad := ("pint lookup/parse failed: " ^ cid) :: !bad)
                          | _ => bad := ("malformed pint output: " ^ row) :: !bad)
                          rows
                    in
                      if !checked <> List.length cases then
                        recordFail (c, grp, "pint case count mismatch")
                      else if not (List.null (!bad)) then
                        recordFail (c, grp, String.concatWith "; " (List.rev (!bad)))
                      else
                        recordPass (c, grp, Int.toString (!checked) ^ " Python pint differential checks")
                    end
                end
                handle ex => recordFail (c, grp, Sh.exnText ex))
    end

  (* 8. Python uncertainties Differential Oracle *)
  fun runOracleUncertainties (c : ctx) : unit =
    let val grp = "oracle/uncertainties"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + uncertainties")
        | SOME py =>
            if not (hasPythonModule (py, "import uncertainties")) then
              handleMissingOracle (c, grp, "python uncertainties")
            else
              withWorkDir (#keep c) "unitsconf-unc" (fn dir =>
                let
                  val cov = Vector.fromList [
                    Vector.fromList [0.04, 0.036],
                    Vector.fromList [0.036, 0.09]
                  ]
                  val vs = UQ.fromCorrelated {
                    means = Vector.fromList [5.0, 3.0],
                    covMatrix = cov,
                    units = Vector.fromList [Unit.dimensionless, Unit.dimensionless],
                    tags = Vector.fromList [SOME "a", SOME "b"]
                  }
                  val a = Vector.sub (vs, 0)
                  val b = Vector.sub (vs, 1)
                  val e1 = UQ.add (UQ.mul (a, b), UQ.divOp (a, b))
                  val e2 = UQ.mul (UQ.sin (UQ.scale (0.2, a)), UQ.exp (UQ.neg (UQ.scale (0.1, b))))
                  val pyScript = String.concat [
                    "import uncertainties as unc\n",
                    "from uncertainties import umath\n",
                    "a, b = unc.correlated_values([5.0, 3.0], [[0.04, 0.036], [0.036, 0.09]])\n",
                    "e1 = a * b + a / b\n",
                    "e2 = umath.sin(0.2 * a) * umath.exp(-0.1 * b)\n",
                    "print(f'e1\\t{e1.nominal_value:.17e}\\t{e1.std_dev:.17e}')\n",
                    "print(f'e2\\t{e2.nominal_value:.17e}\\t{e2.std_dev:.17e}')\n"
                  ]
                  val (okCmd, outTxt, errTxt) = runPythonFile (dir, py, "unc_oracle", pyScript, [])
                in
                  if not okCmd then
                    recordFail (c, grp, "uncertainties oracle script failed: " ^ errTxt)
                  else
                    let
                      val rows = splitLines outTxt
                      fun checkRow (row, nm, q) =
                        case splitTab row of
                          [k, nvStr, sdStr] =>
                            if k <> nm then false
                            else
                              (case (parseReal nvStr, parseReal sdStr) of
                                 (SOME nv, SOME sd) =>
                                   approxRel (1.0e~10, 1.0e~12, UQ.value q, nv)
                                   andalso approxRel (1.0e~10, 1.0e~12, UQ.stdUnc q, sd)
                               | _ => false)
                        | _ => false
                      val ok =
                        case rows of
                          [r1, r2] => checkRow (r1, "e1", e1) andalso checkRow (r2, "e2", e2)
                        | _ => false
                    in
                      recordBool (c, grp, ok, "Python uncertainties correlated GUM differential checks")
                    end
                end
                handle ex => recordFail (c, grp, Sh.exnText ex))
    end

  (* 9. Unidata udunits2 / R units Differential Oracle *)
  fun runOracleUdunits2 (c : ctx) : unit =
    let val grp = "oracle/udunits2"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        let
          val udBin = findOnPath "udunits2"
          val rBin = findOnPath "Rscript"
          fun hasRPkg r pkg =
            OS.Process.isSuccess (OS.Process.system (
              shQuote r ^ " -e " ^ shQuote ("quit(status=ifelse(requireNamespace('" ^ pkg ^ "', quietly=TRUE), 0, 1))")
              ^ " >/dev/null 2>&1"))
          val rPkgOpt =
            case rBin of
              SOME r =>
                if hasRPkg r "units" then SOME (r, "units")
                else if hasRPkg r "udunits2" then SOME (r, "udunits2")
                else NONE
            | NONE => NONE
        in
          case (udBin, rPkgOpt) of
            (NONE, NONE) =>
              handleMissingOracle (c, grp, "udunits2 CLI or R packages units/udunits2")
          | (SOME ud, _) =>
              withWorkDir (#keep c) "unitsconf-ud2" (fn dir =>
                let
                  val pairs = [
                    (120.0, "km/h", "m/s", Udunits.convert {value = 120.0, fromSpec = "km/h", toSpec = "m/s"}),
                    (37.0, "degC", "degF", Udunits.convert {value = 37.0, fromSpec = "degC", toSpec = "degF"}),
                    (30.0, "psi", "bar", Udunits.convert {value = 30.0, fromSpec = "psi", toSpec = "bar"}),
                    (30.0, "0.1 lg(re 1 mW)", "W", Udunits.convert {value = 30.0, fromSpec = "0.1 lg(re 1 mW)", toSpec = "W"})
                  ]
                  val inPath = joinPath (dir, "ud_in.txt")
                  val () = writeTextFile (inPath,
                    String.concat (List.map (fn (v, s, d, _) =>
                      fmtSci v ^ " " ^ s ^ "\n" ^ d ^ "\n") pairs))
                  val (okCmd, outTxt, errTxt) = runShellCapture (dir, "ud2",
                    shQuote ud ^ " < " ^ shQuote inPath)
                  fun parseUdunits2Line (ln : string) : real option =
                    let
                      val n = String.size ln
                      fun findEq i =
                        if i + 3 > n then NONE
                        else if String.substring (ln, i, 3) = " = " then SOME i
                        else findEq (i + 1)
                    in
                      case findEq 0 of
                        NONE => NONE
                      | SOME eqIdx =>
                          let
                            val lhs = String.substring (ln, 0, eqIdx)
                            val rhs = trim (String.extract (ln, eqIdx + 3, NONE))
                          in
                            if String.isSubstring "x/" lhs then NONE
                            else
                              case String.tokens Char.isSpace rhs of
                                tok :: _ => parseReal tok
                              | [] => NONE
                          end
                    end
                in
                  if not okCmd then
                    recordFail (c, grp, "udunits2 CLI failed: " ^ errTxt)
                  else
                    let
                      val vals = List.mapPartial parseUdunits2Line (splitLines outTxt)
                      val bad = ref ([] : string list)
                      fun checkPairs ([], []) = ()
                        | checkPairs ((_, s, d, rv) :: ps, ov :: os) =
                            (if not (approxRel (1.0e~4, 1.0e~9, rv, ov)) then
                               bad := (s ^ " -> " ^ d ^ " rune=" ^ fmtSci rv ^ " udunits2=" ^ fmtSci ov) :: !bad
                             else ();
                             checkPairs (ps, os))
                        | checkPairs _ = ()
                    in
                      logV (c, grp, outTxt);
                      if List.length vals <> List.length pairs then
                        recordFail (c, grp,
                          "udunits2 CLI output count mismatch: expected "
                          ^ Int.toString (List.length pairs) ^ ", got "
                          ^ Int.toString (List.length vals))
                      else
                        (checkPairs (pairs, vals);
                         if not (List.null (!bad)) then
                           recordFail (c, grp, String.concatWith "; " (List.rev (!bad)))
                         else
                           recordPass (c, grp,
                             Int.toString (List.length pairs) ^ " udunits2 CLI differential checks"))
                    end
                end)
          | (NONE, SOME (r, pkg)) =>
              withWorkDir (#keep c) "unitsconf-runits" (fn dir =>
                let
                  val pairs = [
                    ("km/h", "m/s", 120.0, Udunits.convert {value = 120.0, fromSpec = "km/h", toSpec = "m/s"}),
                    ("degC", "degF", 37.0, Udunits.convert {value = 37.0, fromSpec = "degC", toSpec = "degF"}),
                    ("psi", "bar", 30.0, Udunits.convert {value = 30.0, fromSpec = "psi", toSpec = "bar"})
                  ]
                  val rScript =
                    if pkg = "units" then
                      String.concat [
                        "library(units)\n",
                        "cat(as.numeric(set_units(set_units(120, 'km/h'), 'm/s')), '\\n')\n",
                        "cat(as.numeric(set_units(set_units(37, 'degC'), 'degF')), '\\n')\n",
                        "cat(as.numeric(set_units(set_units(30, 'psi'), 'bar')), '\\n')\n"
                      ]
                    else
                      String.concat [
                        "library(udunits2)\n",
                        "cat(ud.convert(120, 'km/h', 'm/s'), '\\n')\n",
                        "cat(ud.convert(37, 'degC', 'degF'), '\\n')\n",
                        "cat(ud.convert(30, 'psi', 'bar'), '\\n')\n"
                      ]
                  val rPath = joinPath (dir, "check.R")
                  val () = writeTextFile (rPath, rScript)
                  val (okCmd, outTxt, errTxt) = runShellCapture (dir, "runits",
                    shQuote r ^ " --vanilla " ^ shQuote rPath)
                in
                  if not okCmd then
                    recordFail (c, grp, "R " ^ pkg ^ " failed: " ^ errTxt)
                  else
                    let
                      val vals = List.mapPartial parseReal (splitLines outTxt)
                      val ok =
                        List.length vals = List.length pairs
                        andalso ListPair.all (fn ((_, _, _, rv), ov) => approxRel (1.0e~9, 1.0e~12, rv, ov))
                                  (pairs, vals)
                    in
                      recordBool (c, grp, ok, "R " ^ pkg ^ " differential checks")
                    end
                end)
        end
    end

  (* ======================================================================
     Tier 3: Optional External Corpus Hooks
     ====================================================================== *)

  fun extractAttr (tagText : string, attrName : string) : string option =
    let
      val key = attrName ^ "=\""
      val kLen = String.size key
      val n = String.size tagText
      fun findAt i =
        if i + kLen > n then NONE
        else if String.substring (tagText, i, kLen) = key then
          let
            val start = i + kLen
            fun findEnd j =
              if j >= n then NONE
              else if String.sub (tagText, j) = #"\"" then
                SOME (String.substring (tagText, start, j - start))
              else findEnd (j + 1)
          in
            findEnd start
          end
        else findAt (i + 1)
    in
      findAt 0
    end

  fun extractTagBlocks (txt : string, openPrefix : string, closeTag : string) : string list =
    let
      val oLen = String.size openPrefix
      val cLen = String.size closeTag
      val n = String.size txt
      fun findStr (pat, pLen, from) =
        if from + pLen > n then NONE
        else if String.substring (txt, from, pLen) = pat then SOME from
        else findStr (pat, pLen, from + 1)
      fun loop (pos, acc) =
        case findStr (openPrefix, oLen, pos) of
          NONE => List.rev acc
        | SOME s =>
            let
              val gtOpt = findStr (">", 1, s)
            in
              case gtOpt of
                NONE => List.rev acc
              | SOME gt =>
                  if gt > s andalso String.sub (txt, gt - 1) = #"/" then
                    loop (gt + 1, String.substring (txt, s, gt - s + 1) :: acc)
                  else
                    (case findStr (closeTag, cLen, gt + 1) of
                       NONE => loop (gt + 1, String.substring (txt, s, gt - s + 1) :: acc)
                     | SOME cl =>
                         loop (cl + cLen, String.substring (txt, s, cl + cLen - s) :: acc))
            end
    in
      loop (0, [])
    end

  fun extractTextBetween (block : string, openTag : string, closeTag : string) : string option =
    let
      val oLen = String.size openTag
      val cLen = String.size closeTag
      val n = String.size block
      fun findStr (pat, pLen, from) =
        if from + pLen > n then NONE
        else if String.substring (block, from, pLen) = pat then SOME from
        else findStr (pat, pLen, from + 1)
    in
      case findStr (openTag, oLen, 0) of
        NONE => NONE
      | SOME s =>
          let val bodyStart = s + oLen
          in
            case findStr (closeTag, cLen, bodyStart) of
              NONE => NONE
            | SOME e => SOME (trim (String.substring (block, bodyStart, e - bodyStart)))
          end
    end

  (* 10. --ucum-xml DIR *)
  fun runCorpusUcumXml (c : ctx) : unit =
    let val grp = "corpus/ucum-xml"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #ucumXml c of
          NONE =>
            recordSkip (c, grp, "pass --ucum-xml DIR to validate official ucum-essence.xml / UcumFunctionalTests.xml")
        | SOME path =>
            let
              val essencePath =
                if isDir path then joinPath (path, "ucum-essence.xml")
                else if String.isSuffix "ucum-essence.xml" path then path
                else ""
              val testsPath =
                if isDir path then joinPath (path, "UcumFunctionalTests.xml")
                else if String.isSuffix "UcumFunctionalTests.xml" path then path
                else ""
              val hasEssence = essencePath <> "" andalso isReadable essencePath
              val hasTests = testsPath <> "" andalso isReadable testsPath
            in
              if not hasEssence andalso not hasTests then
                recordFail (c, grp, "neither ucum-essence.xml nor UcumFunctionalTests.xml found at " ^ path)
              else
                let
                  val essenceCount = ref 0
                  val essenceBad = ref ([] : string list)
                  val testCount = ref 0
                  val testBad = ref ([] : string list)
                  val () =
                    if not hasEssence then ()
                    else
                      let
                        val xml = readTextFile essencePath
                        val unitTags = extractTagBlocks (xml, "<unit ", "</unit>")
                      in
                        List.app (fn blk =>
                          case extractAttr (blk, "Code") of
                            NONE => ()
                          | SOME code =>
                              (essenceCount := !essenceCount + 1;
                               case Ucum.validate {mode = Ucum.CaseSensitive} code of
                                 NONE => ()
                               | SOME err => essenceBad := (code ^ ": " ^ UnitError.format err) :: !essenceBad))
                          unitTags
                      end
                  val () =
                    if not hasTests then ()
                    else
                      let
                        val xml = readTextFile testsPath
                        val cases = extractTagBlocks (xml, "<case ", "/>")
                      in
                        List.app (fn blk =>
                          case (extractAttr (blk, "unit"), extractAttr (blk, "valid")) of
                            (SOME u, SOME "true") =>
                              (testCount := !testCount + 1;
                               case Ucum.validate {mode = Ucum.CaseSensitive} u of
                                 NONE => ()
                               | SOME err => testBad := (u ^ ": " ^ UnitError.format err) :: !testBad)
                          | (SOME u, SOME "false") =>
                              (testCount := !testCount + 1;
                               case Ucum.validate {mode = Ucum.CaseSensitive} u of
                                 SOME _ => ()
                               | NONE => testBad := (u ^ ": expected invalid") :: !testBad)
                          | _ =>
                              (case (extractAttr (blk, "value"), extractAttr (blk, "srcUnit"),
                                     extractAttr (blk, "dstUnit"), extractAttr (blk, "outcome")) of
                                 (SOME vStr, SOME srcU, SOME dstU, SOME outStr) =>
                                   (case (parseReal vStr, parseReal outStr) of
                                      (SOME v, SOME expected) =>
                                        (testCount := !testCount + 1;
                                         let
                                           val got = Ucum.convert {value = v, fromCode = srcU, toCode = dstU}
                                         in
                                           if not (approxRel (1.0e~6, 1.0e~12, got, expected)) then
                                             testBad := (srcU ^ "->" ^ dstU ^ " got " ^ fmtSci got ^ " expected " ^ fmtSci expected) :: !testBad
                                           else ()
                                         end
                                         handle ex => testBad := (srcU ^ "->" ^ dstU ^ ": " ^ Sh.exnText ex) :: !testBad)
                                    | _ => ())
                               | _ => ()))
                          cases
                      end
                  val total = !essenceCount + !testCount
                  val allBad = List.rev (!essenceBad) @ List.rev (!testBad)
                in
                  if total = 0 then
                    recordFail (c, grp, "no UCUM XML entries parsed from " ^ path)
                  else if not (List.null allBad) then
                    recordFail (c, grp, String.concatWith "; " allBad)
                  else
                    recordPass (c, grp, Int.toString total ^ " UCUM XML entries validated")
                end
            end
    end

  (* 11. --codata-file FILE *)
  fun runCorpusCodataFile (c : ctx) : unit =
    let val grp = "corpus/codata-file"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #codataFile c of
          NONE =>
            recordSkip (c, grp, "pass --codata-file FILE to verify NIST allascii.txt")
        | SOME file =>
            if not (isReadable file) then
              recordFail (c, grp, "CODATA file not found: " ^ file)
            else
              let
                val lines = splitLines (readTextFile file)
                fun afterDash [] = []
                  | afterDash (ln :: rest) =
                      if String.isPrefix "----" (trim ln) then rest
                      else afterDash rest
                val body = afterDash lines
                fun parseCleanReal s =
                  let
                    val cleaned = String.translate (fn #" " => "" | #"." => "." | ch => String.str ch) s
                    val noDots =
                      if String.isSuffix "..." cleaned then
                        String.substring (cleaned, 0, String.size cleaned - 3)
                      else cleaned
                  in
                    parseReal noDots
                  end
                fun splitTwoSpaces (ln : string) : string list =
                  let
                    val n = String.size ln
                    fun flush (cur, acc) =
                      let val s = trim (implode (List.rev cur))
                      in if s = "" then acc else s :: acc end
                    fun scan (i, cur, acc) =
                      if i >= n then List.rev (flush (cur, acc))
                      else if String.sub (ln, i) = #" "
                              andalso i + 1 < n
                              andalso String.sub (ln, i + 1) = #" " then
                        let
                          fun skipSpaces j =
                            if j < n andalso String.sub (ln, j) = #" " then skipSpaces (j + 1) else j
                        in
                          scan (skipSpaces i, [], flush (cur, acc))
                        end
                      else scan (i + 1, String.sub (ln, i) :: cur, acc)
                  in
                    scan (0, [], [])
                  end
                val matched = ref 0
                val bad = ref ([] : string list)
                val () =
                  List.app (fn ln =>
                    case splitTwoSpaces ln of
                      nm :: valStr :: uncStr :: _ =>
                        (case PhysConst.lookup nm of
                           NONE => ()
                         | SOME e =>
                             (case parseCleanReal valStr of
                                NONE => bad := (nm ^ ": unparseable value " ^ valStr) :: !bad
                              | SOME fv =>
                                  let
                                    val fu =
                                      if trim uncStr = "(exact)" then 0.0
                                      else Option.getOpt (parseCleanReal uncStr, ~1.0)
                                    val tol = Real.max (1.0e~12 * Real.abs fv, 1.0e~12)
                                  in
                                    matched := !matched + 1;
                                    if Real.abs (#value e - fv) > tol then
                                      bad := (nm ^ ": value mismatch") :: !bad
                                    else if fu >= 0.0 andalso Real.abs (#stdUnc e - fu) > Real.max (1.0e~10 * fu, 1.0e~40) then
                                      bad := (nm ^ ": uncertainty mismatch") :: !bad
                                    else ()
                                  end))
                    | _ => ())
                    body
              in
                if !matched = 0 then
                  recordFail (c, grp, "no matching constants parsed from " ^ file)
                else if not (List.null (!bad)) then
                  recordFail (c, grp, String.concatWith "; " (List.rev (!bad)))
                else
                  recordPass (c, grp, Int.toString (!matched) ^ " NIST allascii.txt constants verified")
              end
    end

  (* 12. --udunits-dir DIR *)
  fun runCorpusUdunitsDir (c : ctx) : unit =
    let val grp = "corpus/udunits-dir"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #udunitsDir c of
          NONE =>
            recordSkip (c, grp, "pass --udunits-dir DIR to validate Unidata udunits2-*.xml")
        | SOME dir =>
            if not (isDir dir) then
              recordFail (c, grp, "UDUNITS directory not found: " ^ dir)
            else
              let
                val files = ConfHarness.walkFiles {root = dir, exts = [".xml"]}
                val udFiles = List.filter (fn p => String.isSubstring "udunits2" (OS.Path.file p)) files
                val parsedOk = ref 0
                val totalSeen = ref 0
                val bad = ref ([] : string list)
                val () =
                  List.app (fn path =>
                    let
                      val xml = readTextFile path
                      val blocks = extractTagBlocks (xml, "<unit>", "</unit>")
                    in
                      List.app (fn blk =>
                        let
                          val symOpt =
                            case extractTextBetween (blk, "<symbol>", "</symbol>") of
                              SOME s => SOME s
                            | NONE => extractTextBetween (blk, "<singular>", "</singular>")
                        in
                          case symOpt of
                            NONE => ()
                          | SOME s =>
                              (totalSeen := !totalSeen + 1;
                               (ignore (Udunits.parseUnit s); parsedOk := !parsedOk + 1)
                               handle _ => bad := (s ^ " (" ^ OS.Path.file path ^ ")") :: !bad)
                        end)
                        blocks
                    end)
                    udFiles
              in
                if List.null udFiles orelse !totalSeen = 0 then
                  recordFail (c, grp, "no udunits2-*.xml <unit> entries found in " ^ dir)
                else if not (List.null (!bad)) then
                  let
                    val badList = List.rev (!bad)
                    val shown =
                      if List.length badList > 10 then List.take (badList, 10) else badList
                  in
                    recordFail (c, grp,
                      Int.toString (List.length badList) ^ "/" ^ Int.toString (!totalSeen) ^
                      " UDUNITS-2 XML unit entries failed: " ^ String.concatWith "; " shown)
                  end
                else
                  recordPass (c, grp,
                    Int.toString (!parsedOk) ^ "/" ^ Int.toString (!totalSeen) ^
                    " UDUNITS-2 XML unit entries parsed across " ^
                    Int.toString (List.length udFiles) ^ " files")
              end
    end

  fun printUsage () : unit =
    print (String.concat [
      "Usage: rune-external unitsconf [OPTIONS]\n",
      "  --no-oracle        Run Tier 1 offline KATs only\n",
      "  --require-oracles  Fail if any optional Tier 2 oracle is missing\n",
      "  --ucum-xml DIR     Validate official ucum-essence.xml / UcumFunctionalTests.xml\n",
      "  --codata-file FILE Validate NIST CODATA allascii.txt table\n",
      "  --udunits-dir DIR  Validate Unidata udunits2-*.xml files\n",
      "  --only GROUP       Run only the named check group\n",
      "  --filter SUBSTR    Run only check groups matching SUBSTR\n",
      "  --keep             Preserve temporary scratch directories under /tmp\n",
      "  --list             List available check groups\n",
      "  -v, --verbose      Verbose diagnostics\n",
      "  --max-print N      Cap failure details printed (default 30)\n",
      "  -h, --help         Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val modeRef = ref OracleAuto
      val keepRef = ref false
      val helpRef = ref false
      val onlyRef = ref (NONE : string option)
      val ucumXmlRef = ref (NONE : string option)
      val codataRef = ref (NONE : string option)
      val udunitsRef = ref (NONE : string option)
      val hasMax = List.exists (fn a =>
        a = "--max-print" orelse a = "--max-errors"
        orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMax then #maxPrint opts else 30)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--keep" :: rest) = (keepRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (modeRef := OracleNone; parse rest)
        | parse ("--require-oracles" :: rest) = (modeRef := OracleRequire; parse rest)
        | parse ("--oracle-check" :: rest) = (modeRef := OracleRequire; parse rest)
        | parse ("--only" :: g :: rest) = (onlyRef := SOME g; parse rest)
        | parse ("--ucum-xml" :: d :: rest) = (ucumXmlRef := SOME d; parse rest)
        | parse ("--codata-file" :: f :: rest) = (codataRef := SOME f; parse rest)
        | parse ("--udunits-dir" :: d :: rest) = (udunitsRef := SOME d; parse rest)
        | parse (a :: rest) =
            if String.isPrefix "--only=" a then
              (onlyRef := SOME (String.extract (a, String.size "--only=", NONE)); parse rest)
            else if String.isPrefix "--ucum-xml=" a then
              (ucumXmlRef := SOME (String.extract (a, String.size "--ucum-xml=", NONE)); parse rest)
            else if String.isPrefix "--codata-file=" a then
              (codataRef := SOME (String.extract (a, String.size "--codata-file=", NONE)); parse rest)
            else if String.isPrefix "--udunits-dir=" a then
              (udunitsRef := SOME (String.extract (a, String.size "--udunits-dir=", NONE)); parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val tally = ConfHarness.newTally {suite = "unitsconf", maxPrint = !maxPrintRef}
          val c : ctx = {
            mode = !modeRef,
            keep = !keepRef,
            verbose = #verbose opts,
            onlyGroup = !onlyRef,
            ucumXml = !ucumXmlRef,
            codataFile = !codataRef,
            udunitsDir = !udunitsRef,
            opts = opts,
            tally = tally
          }
          (* Tier 1 *)
          val () = runKatUcum c
          val () = runKatCodata c
          val () = runKatNistSp811 c
          val () = runKatCfUdunits c
          val () = runKatBuckinghamGum c
          (* Tier 2 *)
          val () = runOracleScipy c
          val () = runOraclePint c
          val () = runOracleUncertainties c
          val () = runOracleUdunits2 c
          (* Tier 3 *)
          val () = runCorpusUcumXml c
          val () = runCorpusCodataFile c
          val () = runCorpusUdunitsDir c
          val st = ConfHarness.finish tally
        in
          if OS.Process.isSuccess st then () else Posix.Process.exit 0w1
        end
    end
end
