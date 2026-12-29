(* libraries: test/unit units collections unicode rational pretty source calendar *)
(* Unit tests for W4 standards and analysis modules:
   Ucum, Udunits, UnitFormat, DimAnalysis, and UnitsRepl. *)
structure UnitsStandardsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  (* ---- UCUM v2.1 ---- *)

  fun testUcum () =
    let
      val p1 = Ucum.parse "mg/dL"
      val p2 = Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} "MG/DL"
      val pAnn = Ucum.parse "10*6/{uL}"
      val pBeats = Ucum.parse "{beats}/min"
      val pAtp = Ucum.parse "mol{ATP}/s"
      val pPi = Ucum.parse "2.[pi].rad"
      val pLeadSlash = Ucum.parse "/min"
      val pArb1 = Ucum.parse "[IU]/mL"
      val pArb2 = Ucum.parse "[IU]/L"
      val pArb3 = Ucum.parse "[CFU]/mL"
      val q1 = Ucum.parseQuantity "9.80665 m/s2"
      val canN = Ucum.formatCanonical (#unit (Ucum.parse "N"))
      val canA = Ucum.formatCanonical (#unit (Ucum.parse "A"))
      val canV = Ucum.formatCanonical (#unit (Ucum.parse "V"))
      val canBy = Ucum.formatCanonical (#unit (Ucum.parse "By"))
      val canKBy = Ucum.formatCanonical (#unit (Ucum.parse "kBy"))
      val canArb = Ucum.formatCanonical (#unit (Ucum.parse "[arb'U]"))
      val canIuMl = Ucum.formatCanonical (#unit (Ucum.parse "[IU]/mL"))

      (* All 21 special functions *)
      val specIds = Ucum.specialUnitIds ()
      val cToF = Ucum.convert {value = 100.0, fromCode = "Cel", toCode = "[degF]"}
      val fToC = Ucum.convert {value = 32.0, fromCode = "[degF]", toCode = "Cel"}
      val cToRe = Ucum.convert {value = 100.0, fromCode = "Cel", toCode = "[degRe]"}
      val mCelToCel = Ucum.convert {value = 1000.0, fromCode = "mCel", toCode = "Cel"}
      val phToMolL = Ucum.convert {value = 7.0, fromCode = "[pH]", toCode = "mol/L"}
      val molLToPh = Ucum.convert {value = 1.0e~4, fromCode = "mol/L", toCode = "[pH]"}
      val npToOne = Ucum.convert {value = 1.0, fromCode = "Np", toCode = "1"}
      val bToOne = Ucum.convert {value = 3.0, fromCode = "B", toCode = "1"}
      val dbToOne = Ucum.convert {value = 20.0, fromCode = "dB", toCode = "1"}
      val bsplToPa = Ucum.convert {value = 94.0, fromCode = "dB[SPL]", toCode = "Pa"}
      val bvToV = Ucum.convert {value = 2.0, fromCode = "B[V]", toCode = "V"}
      val bmvToV = Ucum.convert {value = 20.0, fromCode = "dB[mV]", toCode = "V"}
      val buvToV = Ucum.convert {value = 60.0, fromCode = "dB[uV]", toCode = "V"}
      val b10nvToV = Ucum.convert {value = 8.0, fromCode = "B[10.nV]", toCode = "V"}
      val bwToW = Ucum.convert {value = 30.0, fromCode = "dB[W]", toCode = "W"}
      val bkwToW = Ucum.convert {value = 0.0, fromCode = "B[kW]", toCode = "W"}
      val bitsToOne = Ucum.convert {value = 8.0, fromCode = "bit_s", toCode = "1"}
      val diopToDeg = Ucum.convert {value = 100.0, fromCode = "[p'diop]", toCode = "deg"}
      val slopeToDeg = Ucum.convert {value = 100.0, fromCode = "%[slope]", toCode = "deg"}
      val meshToMm = Ucum.convert {value = 100.0, fromCode = "[mesh_i]", toCode = "mm"}
      val hpX = Ucum.convert {value = 3.0, fromCode = "[hp'X]", toCode = "1"}
      val hpC = Ucum.convert {value = 2.0, fromCode = "[hp'C]", toCode = "1"}
      val hpM = Ucum.convert {value = 1.0, fromCode = "[hp'M]", toCode = "1"}
      val hpQ = Ucum.convert {value = 1.0, fromCode = "[hp'Q]", toCode = "1"}

      val tightLim : UnitLimits.t = {
        maxInputBytes = 12, maxTokens = 8, maxDepth = 4, maxTerms = 4,
        maxExponentNum = 10, maxExponentDen = 4, maxFactorBits = 128,
        maxRegistryUnits = 100, maxDefinitionLines = 100, maxPiVars = 8, maxVecLen = 100
      }
    in
      check ("ucumVersion", Ucum.ucumVersion = "2.1");
      check ("21 special unit IDs", List.length specIds = 21);
      check ("isSpecialCode Cel", Ucum.isSpecialCode "Cel");
      check ("isSpecialCode dB", Ucum.isSpecialCode "dB");
      check ("isSpecialCode dB[SPL]", Ucum.isSpecialCode "dB[SPL]");
      check ("isSpecialCode m/s is false", not (Ucum.isSpecialCode "m/s"));
      check ("c/s and c/i mg/dL compatible",
        Unit.isCompatible (#unit p1, #unit p2));
      check ("10*6/{uL} annotation",
        List.length (#annotations pAnn) = 1
        andalso #text (hd (#annotations pAnn)) = "uL");
      check ("{beats}/min annotation + dim",
        List.length (#annotations pBeats) = 1
        andalso Dimension.sameExponents (Unit.dimension (#unit pBeats), Dimension.frequency));
      check ("mol{ATP}/s annotation",
        List.length (#annotations pAtp) = 1
        andalso #text (hd (#annotations pAtp)) = "ATP");
      check ("2.[pi].rad = 1 turn",
        approx (1.0e~12,
          UnitConvert.convertReal {src = #unit pPi, dst = SiUnits.turn, value = 1.0}, 1.0));
      check ("/min = 1/min",
        approx (1.0e~12,
          UnitConvert.convertReal {src = #unit pLeadSlash, dst = SiUnits.hertz, value = 60.0}, 1.0));
      check ("arbitrary [IU] preserved",
        #arbitrary pArb1 = SOME "[IU]");
      check ("[IU]/mL commensurable with [IU]/L",
        Ucum.isCommensurable ("[IU]/mL", "[IU]/L"));
      check ("[IU]/mL NOT commensurable with [CFU]/mL",
        not (Ucum.isCommensurable ("[IU]/mL", "[CFU]/mL")));
      check ("[IU] NOT commensurable with 1",
        not (Ucum.isCommensurable ("[IU]", "1")));
      check ("arbitrary [CFU] non-empty", Option.isSome (#arbitrary pArb3));
      check ("c/i SIE = S, AMP = A, ANN = a, HR = h",
        let
          fun ci u = #unit (Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} u)
          fun cs u = #unit (Ucum.parse u)
        in
          Unit.isCompatible (ci "M/S", cs "m/s")
          andalso Unit.isCompatible (ci "SIE", cs "S")
          andalso Unit.isCompatible (ci "AMP", cs "A")
          andalso Unit.isCompatible (ci "ANN", cs "a")
          andalso Unit.isCompatible (ci "HR", cs "h")
        end);
      check ("parseQuantity 9.80665 m/s2",
        approx (1.0e~12, Quantity.value q1, 9.80665));
      check ("format c/s & c/i",
        Ucum.format {mode = Ucum.CaseSensitive} (Unit.divOp (SiUnits.meter, Unit.pow (SiUnits.second, 2))) = "m.s-2"
        andalso Ucum.format {mode = Ucum.CaseInsensitive} (Unit.divOp (SiUnits.meter, SiUnits.second)) = "M.S-1");
      check ("formatCanonical N = 1000 m.g.s-2",
        approx (1.0e~12, #factor canN, 1000.0) andalso #code canN = "m.g.s-2");
      check ("formatCanonical A = C.s-1",
        approx (1.0e~12, #factor canA, 1.0) andalso #code canA = "s-1.C" orelse #code canA = "C.s-1");
      check ("formatCanonical V = 1000 m2.g.s-2.C-1",
        approx (1.0e~12, #factor canV, 1000.0) andalso #code canV = "m2.g.s-2.C-1");
      check ("formatCanonical By = 8 bit & commensurable",
        approx (1.0e~12, #factor canBy, 8.0) andalso #code canBy = "bit"
        andalso Ucum.isCommensurable ("By", #code canBy));
      check ("formatCanonical kBy = 8000 bit",
        approx (1.0e~12, #factor canKBy, 8000.0) andalso #code canKBy = "bit");
      check ("formatCanonical [arb'U] preserves custom dim",
        approx (1.0e~12, #factor canArb, 1.0) andalso #code canArb = "[arb'U]"
        andalso Ucum.isCommensurable ("[arb'U]", #code canArb));
      check ("formatCanonical [IU]/mL preserves custom dim",
        approx (1.0e~6, #factor canIuMl, 1.0e6) andalso #code canIuMl = "m-3.[IU]"
        andalso Ucum.isCommensurable ("[IU]/mL", #code canIuMl));

      (* All 21 special functions assertions *)
      check ("100 Cel -> 212 [degF]", approx (1.0e~12, cToF, 212.0));
      check ("32 [degF] -> 0 Cel", approx (1.0e~12, fToC, 0.0));
      check ("100 Cel -> 80 [degRe]", approx (1.0e~12, cToRe, 80.0));
      check ("1000 mCel -> 1 Cel", approx (1.0e~12, mCelToCel, 1.0));
      check ("7 [pH] -> 1e-7 mol/L", approxRel (1.0e~12, 0.0, phToMolL, 1.0e~7));
      check ("1e-4 mol/L -> 4 [pH]", approx (1.0e~12, molLToPh, 4.0));
      check ("1 Np -> e", approx (1.0e~12, npToOne, Math.e));
      check ("3 B -> 1000", approx (1.0e~10, bToOne, 1000.0));
      check ("20 dB -> 100", approx (1.0e~10, dbToOne, 100.0));
      check ("94 dB[SPL] -> ~1.00237 Pa", approxRel (1.0e~4, 0.0, bsplToPa, 1.002374));
      check ("2 B[V] -> 10 V", approx (1.0e~12, bvToV, 10.0));
      check ("20 dB[mV] -> 0.01 V", approx (1.0e~12, bmvToV, 0.01));
      check ("60 dB[uV] -> 0.001 V", approx (1.0e~12, buvToV, 0.001));
      check ("8 B[10.nV] -> 1e-4 V", approx (1.0e~14, b10nvToV, 1.0e~4));
      check ("30 dB[W] -> 1000 W", approx (1.0e~10, bwToW, 1000.0));
      check ("0 B[kW] -> 1000 W", approx (1.0e~10, bkwToW, 1000.0));
      check ("8 bit_s -> 256", approx (1.0e~12, bitsToOne, 256.0));
      check ("100 [p'diop] -> 45 deg", approx (1.0e~12, diopToDeg, 45.0));
      check ("100 %[slope] -> 45 deg", approx (1.0e~12, slopeToDeg, 45.0));
      check ("100 [mesh_i] -> 0.254 mm", approx (1.0e~12, meshToMm, 0.254));
      check ("3 [hp'X] -> 1e-3", approx (1.0e~14, hpX, 1.0e~3));
      check ("2 [hp'C] -> 1e-4", approx (1.0e~14, hpC, 1.0e~4));
      check ("1 [hp'M] -> 1e-3", approx (1.0e~14, hpM, 1.0e~3));
      check ("1 [hp'Q] -> 1/50000", approx (1.0e~14, hpQ, 2.0e~5));

      (* Validation & limit rejections *)
      check ("validate ok", not (Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "kg.m/s2")));
      check ("validate rejects m^2", Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "m^2"));
      check ("validate rejects space", Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "m s"));
      check ("validate rejects unterminated {", Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "m{bad"));
      check ("validate rejects unterminated [", Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "[bad"));
      check ("validate rejects Cel/min", Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "Cel/min"));
      check ("validate rejects unknown", Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "foobar"));
      Expect.raises ("parseWith rejects long input", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (Ucum.parseWith {mode = Ucum.CaseSensitive, limits = tightLim} "kg.m2/s2/A/K/mol"))
    end

  (* ---- UDUNITS-2 & CF-Conventions ---- *)

  fun testUdunits () =
    let
      val uVel = Udunits.parseUnit "m s-1"
      val uVel2 = Udunits.parseUnit "meters per second"
      val uPow = Udunits.parseUnit "kg m2 s-2"
      val uPowStar = Udunits.parseUnit "kg*m**2/s^2"
      val uAffC = Udunits.parseUnit "K @ 273.15"
      val uAffF = Udunits.parseUnit "degR @ 459.67"
      val uAffNeg = Udunits.parseUnit "K @ -10.0"
      val uLogDbm = Udunits.parseUnit "0.1 lg(re 1 mW)"
      val uLogBm = Udunits.parseUnit "lg(re 1 mW)"
      val uLogLn = Udunits.parseUnit "ln(re 1)"
      val uLogLb = Udunits.parseUnit "lb(re 1)"

      (* CF-1.11 all 7 calendars *)
      val cals = [
        (Udunits.CfStandard, "standard"),
        (Udunits.CfGregorian, "gregorian"),
        (Udunits.CfProlepticGregorian, "proleptic_gregorian"),
        (Udunits.CfJulian, "julian"),
        (Udunits.CfNoLeap, "noleap"),
        (Udunits.CfAllLeap, "all_leap"),
        (Udunits.Cf360Day, "360_day")
      ]

      val trStd = Udunits.parseTimeRef {calendar = Udunits.CfStandard} "days since 1582-10-04 00:00:00 UTC"
      val instStd = Udunits.offsetToInstant (trStd, 1.0)
      val ymdStd = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain instStd))

      val trJul = Udunits.parseTimeRef {calendar = Udunits.CfJulian} "days since 1900-02-29 00:00:00 UTC"
      val ymdJul = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain (#origin trJul)))

      val trNoLeap1 = Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 2000-01-01 00:00:00 UTC"
      val trNoLeap2 = Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 2001-01-01 00:00:00 UTC"
      val instNoLeap = Udunits.offsetToInstant (trNoLeap1, 365.0)
      val ymdNoLeap = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain instNoLeap))
      val offNoLeapBack = Udunits.instantToOffset (trNoLeap1, instNoLeap)
      val convNoLeap = Udunits.convertTimeRef {src = trNoLeap1, dst = trNoLeap2, offset = 365.0}

      val trNoLeap1850 = Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 1850-01-01 00:00:00 UTC"
      val instNoLeap1950 = Udunits.offsetToInstant (trNoLeap1850, 36500.0)
      val ymdNoLeap1950 = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain instNoLeap1950))

      val trAllLeap1 = Udunits.parseTimeRef {calendar = Udunits.CfAllLeap} "days since 2001-01-01 00:00:00 UTC"
      val instAllLeap = Udunits.offsetToInstant (trAllLeap1, 366.0)
      val ymdAllLeap = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain instAllLeap))
      val trAllLeapFeb29 = Udunits.parseTimeRef {calendar = Udunits.CfAllLeap} "days since 2023-02-29 00:00:00 UTC"

      val tr360a = Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 2000-01-01 00:00:00 UTC"
      val tr360b = Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 2001-01-01 00:00:00 UTC"
      val inst360 = Udunits.offsetToInstant (tr360a, 360.0)
      val ymd360 = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain inst360))
      val conv360 = Udunits.convertTimeRef {src = tr360a, dst = tr360b, offset = 360.0}

      val tr360_1850 = Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 1850-01-01 00:00:00 UTC"
      val inst360_1950 = Udunits.offsetToInstant (tr360_1850, 36000.0)
      val ymd360_1950 = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain inst360_1950))
      val tr360_feb30 = Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 2024-02-30 00:00:00 UTC"

      val trPro = Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian} "hours since 1970-01-01T00:00:00Z"
      val instPro = Udunits.offsetToInstant (trPro, 48.5)
      val backPro = Udunits.instantToOffset (trPro, instPro)
    in
      check ("udunitsVersion", Udunits.udunitsVersion = "2.2.28");
      check ("m s-1 = meters per second", Unit.sameMagnitude (uVel, uVel2));
      check ("kg m2 s-2 = kg*m**2/s^2", Unit.sameMagnitude (uPow, uPowStar));
      check ("K @ 273.15 -> 25 = 298.15 K",
        approx (1.0e~12, UnitConvert.convertReal {src = uAffC, dst = SiUnits.kelvin, value = 25.0}, 298.15));
      check ("degR @ 459.67 -> 212 = 100 degC",
        approx (1.0e~12, UnitConvert.convertReal {src = uAffF, dst = SiUnits.degC, value = 212.0}, 100.0));
      check ("K @ -10.0 -> 0 = -10 K",
        approx (1.0e~12, UnitConvert.convertReal {src = uAffNeg, dst = SiUnits.kelvin, value = 0.0}, ~10.0));
      check ("0.1 lg(re 1 mW) 30 -> 1 W",
        approx (1.0e~12, UnitConvert.convertReal {src = uLogDbm, dst = SiUnits.watt, value = 30.0}, 1.0));
      check ("lg(re 1 mW) 3 -> 30 dBm",
        approx (1.0e~12, UnitConvert.convertReal {src = uLogBm, dst = uLogDbm, value = 3.0}, 30.0));
      check ("ln(re 1) 1 -> e",
        approx (1.0e~12, UnitConvert.convertReal {src = uLogLn, dst = Unit.dimensionless, value = 1.0}, Math.e));
      check ("lb(re 1) 10 -> 1024",
        approx (1.0e~12, UnitConvert.convertReal {src = uLogLb, dst = Unit.dimensionless, value = 10.0}, 1024.0));
      check ("Udunits.convert degC -> degF",
        approx (1.0e~12, Udunits.convert {value = 100.0, fromSpec = "degree_Celsius", toSpec = "degree_Fahrenheit"}, 212.0));
      check ("Udunits.isCompatible",
        Udunits.isCompatible ("m s-1", "mph") andalso not (Udunits.isCompatible ("m", "s")));

      check ("all 7 CF calendar names round-trip",
        List.all (fn (c, s) => Udunits.calendarToString c = s andalso Udunits.calendarFromString s = SOME c) cals);
      check ("CfStandard 1582-10-04 + 1d = 1582-10-15",
        #year ymdStd = 1582 andalso #month ymdStd = 10 andalso #day ymdStd = 15);
      check ("CfJulian 1900-02-29 = 1900-03-13 Gregorian",
        #year ymdJul = 1900 andalso #month ymdJul = 3 andalso #day ymdJul = 13);
      check ("CfNoLeap 2000-01-01 + 365d = 2001-01-01",
        #year ymdNoLeap = 2001 andalso #month ymdNoLeap = 1 andalso #day ymdNoLeap = 1);
      check ("CfNoLeap 1850-01-01 + 36500d = 1950-01-01",
        #year ymdNoLeap1950 = 1950 andalso #month ymdNoLeap1950 = 1 andalso #day ymdNoLeap1950 = 1);
      check ("CfNoLeap roundtrip", approx (1.0e~12, offNoLeapBack, 365.0));
      check ("CfNoLeap convertTimeRef = 0", approx (1.0e~12, convNoLeap, 0.0));
      check ("CfAllLeap 2001-01-01 + 366d = 2002-01-01",
        #year ymdAllLeap = 2002 andalso #month ymdAllLeap = 1 andalso #day ymdAllLeap = 1);
      check ("CfAllLeap 2023-02-29 parses cleanly",
        #calendar trAllLeapFeb29 = Udunits.CfAllLeap);
      check ("Cf360Day 2000-01-01 + 360d = 2001-01-01",
        #year ymd360 = 2001 andalso #month ymd360 = 1 andalso #day ymd360 = 1);
      check ("Cf360Day 1850-01-01 + 36000d = 1950-01-01",
        #year ymd360_1950 = 1950 andalso #month ymd360_1950 = 1 andalso #day ymd360_1950 = 1);
      check ("Cf360Day 2024-02-30 parses cleanly",
        #calendar tr360_feb30 = Udunits.Cf360Day);
      check ("Cf360Day convertTimeRef = 0", approx (1.0e~12, conv360, 0.0));
      Expect.raises ("Cf360Day rejects 2024-02-31", isUnitErr UnitError.ParseError,
        fn () => ignore (Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 2024-02-31 00:00:00 UTC"));
      Expect.raises ("CfNoLeap rejects 2024-02-29", isUnitErr UnitError.ParseError,
        fn () => ignore (Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 2024-02-29 00:00:00 UTC"));
      check ("CfProlepticGregorian 48.5 h roundtrip", approx (1.0e~12, backPro, 48.5));
      check ("formatTimeRef contains since",
        String.isSubstring " since 1970-01-01 00:00:00 UTC" (Udunits.formatTimeRef trPro));
      Expect.raises ("extreme year overflow guarded", isUnitErr UnitError.Overflow,
        fn () => ignore (Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian}
                            "nanoseconds since 999999999999-01-01 00:00:00"))
    end

  (* ---- UnitFormat ---- *)

  fun testUnitFormat () =
    let
      val uUni = UnitFormat.parseUnit "m\194\183s\226\129\187\194\178"
      val uUm = UnitFormat.parseUnit "\194\181m"
      val uOhm = UnitFormat.parseUnit "k\206\169"
      val uNoise = UnitFormat.parseUnit "Hz^(-1/2)"
      val q = UnitFormat.parseQuantity "9.80665 m/s^2"
      val p = UnitFormat.parsePoint "25 \194\176C"
      val ex = UnitFormat.parseExact "3/4 ft"
      val unc1 = UnitFormat.parseUncertain "1.234(56) m/s"
      val unc2 = UnitFormat.parseUncertain "1.234 +/- 0.056 m/s"
      val unc3 = UnitFormat.parseUncertain "1.23(4)e5 m"
      val mixed = UnitFormat.parseMixed "5 ft 11.5 in"

      val latexCfg : UnitFormat.fmt_config = {
        style = UnitFormat.StyleLatex,
        sigDigits = NONE,
        uncStyle = UnitFormat.UncPlusMinus,
        uncDigits = 2,
        useSlash = false,
        showKind = false
      }
      val sAsc = UnitFormat.formatQuantity UnitFormat.defaultConfig q
      val sUni = UnitFormat.formatQuantity UnitFormat.unicodeConfig q
      val sLat = UnitFormat.formatQuantity latexCfg q
      val sSi = UnitFormat.formatQuantity UnitFormat.siunitxConfig q
      val sUcum = UnitFormat.formatUnit {
        style = UnitFormat.StyleUcum, sigDigits = NONE,
        uncStyle = UnitFormat.UncPlusMinusAscii, uncDigits = 2,
        useSlash = true, showKind = false
      } uUni
      val sUd = UnitFormat.formatUnit {
        style = UnitFormat.StyleUdunits, sigDigits = NONE,
        uncStyle = UnitFormat.UncPlusMinusAscii, uncDigits = 2,
        useSlash = true, showKind = false
      } uUni
      val sUncParen = UnitFormat.formatUncertain {
        style = UnitFormat.StyleAscii, sigDigits = NONE,
        uncStyle = UnitFormat.UncParen, uncDigits = 2,
        useSlash = true, showKind = false
      } unc1
      val sMixed = UnitFormat.formatMixed UnitFormat.defaultConfig mixed
      val pDoc = Pretty.render 80 (UnitFormat.prettyQuantity UnitFormat.unicodeConfig q)
    in
      check ("unicode m*s^-2 compatible with m/s^2",
        Unit.isCompatible (uUni, Unit.divOp (SiUnits.meter, Unit.pow (SiUnits.second, 2))));
      check ("um = 1e-6 m",
        approx (1.0e~15, Unit.factorToReal (Unit.factor uUm), 1.0e~6));
      check ("kOhm = 1000 Ohm",
        approx (1.0e~12, UnitConvert.convertReal {src = uOhm, dst = SiUnits.ohm, value = 1.0}, 1000.0));
      check ("Hz^(-1/2) exponent",
        Dimension.exponentOf (Unit.dimension uNoise, Dimension.Time) = Rational.make (1, 2));
      check ("parsePoint 25 degC", approx (1.0e~12, Quantity.pointValue p, 25.0));
      check ("parseExact 3/4 ft", ExactQuantity.value ex = Rational.make (3, 4));
      check ("parseUncertain 1.234(56) m/s",
        approx (1.0e~12, UncertainQuantity.value unc1, 1.234)
        andalso approx (1.0e~12, UncertainQuantity.stdUnc unc1, 0.056));
      check ("parseUncertain +/- matches",
        approx (1.0e~12, UncertainQuantity.value unc2, 1.234)
        andalso approx (1.0e~12, UncertainQuantity.stdUnc unc2, 0.056));
      check ("parseUncertain 1.23(4)e5",
        approx (1.0e~6, UncertainQuantity.value unc3, 1.23e5)
        andalso approx (1.0e~6, UncertainQuantity.stdUnc unc3, 4000.0));
      check ("parseMixed 5 ft 11.5 in",
        List.length mixed = 2
        andalso approx (1.0e~12, Quantity.value (Quantity.compose (mixed, SiUnits.inch)), 71.5));
      check ("formatAscii", String.isSubstring "m/s^2" sAsc);
      check ("formatUnicode has UTF-8", String.isSubstring "\194\178" sUni);
      check ("formatLatex has \\cdot", String.isSubstring "\\cdot" sLat);
      check ("formatSiunitx has \\qty{", String.isSubstring "\\qty{" sSi
        andalso String.isSubstring "\\metre" sSi);
      check ("formatUcum", sUcum = "m.s-2");
      check ("formatUdunits", sUd = "m s-2");
      check ("formatUncParen", sUncParen = "1.234(56) m/s");
      check ("formatMixed", String.isSubstring "ft" sMixed andalso String.isSubstring "in" sMixed);
      check ("prettyQuantity renders", pDoc = sUni);
      Expect.raises ("parseQuantity rejects affine degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitFormat.parseQuantity "25 degC"))
    end

  (* ---- DimAnalysis ---- *)

  fun verifyPiGroup (vars : DimAnalysis.var_spec list) (g : DimAnalysis.pi_group) : bool =
    let
      fun findDim nm =
        case List.find (fn v => #name v = nm) vars of
          SOME v => #dim v
        | NONE => Expect.fail ("Missing var " ^ nm)
      val prod =
        List.foldl (fn ((nm, q), acc) =>
          Dimension.mul (acc, Dimension.powRat (findDim nm, q)))
          Dimension.one (#factors g)
    in
      Dimension.isDimensionless prod andalso not (List.null (#factors g))
    end

  fun testDimAnalysis () =
    let
      val fluidVars : DimAnalysis.var_spec list = [
        {name = "rho", dim = Dimension.density},
        {name = "v", dim = Dimension.velocity},
        {name = "L", dim = Dimension.length},
        {name = "mu", dim = Dimension.dynamicViscosity},
        {name = "g", dim = Dimension.acceleration},
        {name = "c", dim = Dimension.velocity},
        {name = "sigma", dim = Dimension.divOp (Dimension.force, Dimension.length)}
      ]
      val pis = DimAnalysis.buckinghamPi fluidVars
      val repPis = DimAnalysis.buckinghamPiWithRepeating {
        vars = fluidVars,
        repeating = ["rho", "v", "L"]
      }

      (* Check heat transfer: Nu and Pr *)
      val dimK = Dimension.divOp (Dimension.power, Dimension.mul (Dimension.length, Dimension.temperature))
      val dimCp = Dimension.divOp (Dimension.energy, Dimension.mul (Dimension.mass, Dimension.temperature))
      val dimH = Dimension.divOp (Dimension.power, Dimension.mul (Dimension.area, Dimension.temperature))
      val heatVars : DimAnalysis.var_spec list = [
        {name = "h", dim = dimH},
        {name = "L", dim = Dimension.length},
        {name = "k", dim = dimK},
        {name = "cp", dim = dimCp},
        {name = "mu", dim = Dimension.dynamicViscosity}
      ]
      val heatPis = DimAnalysis.buckinghamPiWithRepeating {
        vars = heatVars,
        repeating = ["L", "k", "mu"]
      }

      (* Scaling law: pendulum T ~ L^a * g^b *)
      val pendSol = DimAnalysis.solveScaling {
        target = Dimension.time,
        vars = [
          {name = "L", dim = Dimension.length},
          {name = "g", dim = Dimension.acceleration}
        ]
      }
      val badSol = DimAnalysis.solveScaling {
        target = Dimension.temperature,
        vars = [{name = "L", dim = Dimension.length}, {name = "t", dim = Dimension.time}]
      }

      (* Check equation: 0.5 * m * v^2 = m * g * h *)
      val eqEnv : DimAnalysis.var_spec list = [
        {name = "m", dim = Dimension.mass},
        {name = "v", dim = Dimension.velocity},
        {name = "g", dim = Dimension.acceleration},
        {name = "h", dim = Dimension.length},
        {name = "theta", dim = Dimension.angle}
      ]
      val lhs = DimAnalysis.DimMul (DimAnalysis.DimVar "m", DimAnalysis.DimPow (DimAnalysis.DimVar "v", 2))
      val rhs = DimAnalysis.DimMul (DimAnalysis.DimVar "m",
                  DimAnalysis.DimMul (DimAnalysis.DimVar "g", DimAnalysis.DimVar "h"))
      val eqRes = DimAnalysis.checkEquation {env = eqEnv, lhs = lhs, rhs = rhs}
      val badEqRes = DimAnalysis.checkEquation {
        env = eqEnv,
        lhs = DimAnalysis.DimAdd (DimAnalysis.DimVar "v", DimAnalysis.DimVar "g"),
        rhs = DimAnalysis.DimVar "v"
      }
      val trigRes = DimAnalysis.checkFormula {
        env = eqEnv,
        expr = DimAnalysis.DimTrig ("sin", DimAnalysis.DimVar "theta")
      }

      (* Change of basis to Planck {c, hbar, G} *)
      val dimHbar = Dimension.mul (Dimension.stripKind Dimension.energy, Dimension.time)
      val dimG = Dimension.divOp (Dimension.pow (Dimension.length, 3),
                   Dimension.mul (Dimension.mass, Dimension.pow (Dimension.time, 2)))
      val planckBasis : DimAnalysis.var_spec list = [
        {name = "c", dim = Dimension.velocity},
        {name = "hbar", dim = dimHbar},
        {name = "G", dim = dimG}
      ]
      val lpBasis = DimAnalysis.changeBasis {newBasis = planckBasis, target = Dimension.length}
      val mpBasis = DimAnalysis.changeBasis {newBasis = planckBasis, target = Dimension.mass}

      val half = Rational.make (1, 2)
      val negHalf = Rational.make (~1, 2)
      val neg3Half = Rational.make (~3, 2)
      val tightLim : UnitLimits.t = {
        maxInputBytes = 100, maxTokens = 100, maxDepth = 8, maxTerms = 8,
        maxExponentNum = 10, maxExponentDen = 8, maxFactorBits = 128,
        maxRegistryUnits = 100, maxDefinitionLines = 100, maxPiVars = 2, maxVecLen = 100
      }
    in
      check ("fluid rank = 3", DimAnalysis.dimensionRank (List.map #dim fluidVars) = 3);
      check ("buckinghamPi returns n - r = 4 groups", List.length pis = 4);
      check ("all Pi groups dimensionless", List.all (verifyPiGroup fluidVars) pis);
      check ("all repeating Pi groups dimensionless", List.all (verifyPiGroup fluidVars) repPis);
      check ("repeating Pi count = 4", List.length repPis = 4);
      check ("heat transfer Nu & Pr count = 2", List.length heatPis = 2
        andalso List.all (verifyPiGroup heatVars) heatPis);
      check ("formatPiGroup contains =",
        String.isSubstring " = " (DimAnalysis.formatPiGroup (hd repPis)));
      check ("pendulum T = L^(1/2) * g^(-1/2)",
        pendSol = DimAnalysis.Unique [("L", half), ("g", negHalf)]);
      check ("inconsistent scaling",
        case badSol of DimAnalysis.Inconsistent _ => true | _ => false);
      check ("checkEquation m*v^2 = m*g*h homogeneous",
        case eqRes of DimAnalysis.Homogeneous _ => true | _ => false);
      check ("checkEquation v + g inhomogeneous",
        case badEqRes of DimAnalysis.Inhomogeneous _ => true | _ => false);
      check ("checkFormula sin(theta) homogeneous",
        case trigRes of DimAnalysis.Homogeneous d => Dimension.isDimensionless d | _ => false);
      check ("isIndependent Planck basis", DimAnalysis.isIndependent (List.map #dim planckBasis));
      check ("Planck length = c^(-3/2) * hbar^(1/2) * G^(1/2)",
        lpBasis = [("c", neg3Half), ("hbar", half), ("G", half)]);
      check ("Planck mass = c^(1/2) * hbar^(1/2) * G^(-1/2)",
        mpBasis = [("c", half), ("hbar", half), ("G", negHalf)]);
      Expect.raises ("buckinghamPiWith maxPiVars", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (DimAnalysis.buckinghamPiWith tightLim fluidVars));
      Expect.raises ("repeating dependent raises SingularSystem", isUnitErr UnitError.SingularSystem,
        fn () => ignore (DimAnalysis.buckinghamPiWithRepeating {
          vars = fluidVars,
          repeating = ["v", "c", "L"]
        }))
    end

  (* ---- UnitsRepl ---- *)

  fun testUnitsRepl () =
    let
      val () = UnitsRepl.installPrinters ()
      val q = Quantity.make (9.81, Unit.divOp (SiUnits.meter, Unit.pow (SiUnits.second, 2)))
      val p = Quantity.point (25.0, SiUnits.degC)
      val ex = ExactQuantity.make (Rational.make (3, 4), SiUnits.foot)
      val unc = UncertainQuantity.fromValUnc {
        value = 1.234, stdUnc = 0.056, unit = SiUnits.meter, tag = NONE
      }
      val v = QuantityVec.fromList ([1.0, 2.0, 3.0, 4.0], SiUnits.meter)
      val _ = UnitsRepl.ascii := true
      val sDim = Pretty.render 80 (UnitsRepl.prettyDim Dimension.energy)
      val sUnit = Pretty.render 80 (UnitsRepl.prettyUnit SiUnits.joule)
      val sQty = Pretty.render 80 (UnitsRepl.prettyQty q)
      val sPt = Pretty.render 80 (UnitsRepl.prettyPoint p)
      val sEx = Pretty.render 80 (UnitsRepl.prettyExact ex)
      val sUnc = Pretty.render 80 (UnitsRepl.prettyUncertain unc)
      val sVec = Pretty.render 80 (UnitsRepl.prettyVec v)
      val _ = UnitsRepl.ascii := false
      val sUniQty = Pretty.render 80 (UnitsRepl.prettyQty q)
    in
      check ("prettyDim ASCII", String.isSubstring "Energy" sDim);
      check ("prettyUnit ASCII", sUnit = "J");
      check ("prettyQty ASCII", String.isSubstring "9.81" sQty);
      check ("prettyPoint ASCII", String.isSubstring "degC" sPt);
      check ("prettyExact ASCII", String.isSubstring "3/4" sEx);
      check ("prettyUncertain ASCII", String.isSubstring "+/-" sUnc);
      check ("prettyVec ASCII", String.isSubstring "(4)" sVec);
      check ("prettyQty Unicode", String.isSubstring "\194\178" sUniQty)
    end

  (* ---- Audit Regression Tests ---- *)

  fun testAuditRegressions () =
    let
      (* UCUM metrological fixes *)
      val pcToM = Ucum.convert {value = 1.0, fromCode = "pc", toCode = "m"}
      val cmlToM2 = Ucum.convert {value = 1.0, fromCode = "[cml_i]", toCode = "m2"}
      val gbToA = Ucum.convert {value = 1.0, fromCode = "Gb", toCode = "A"}
      val fdrToMl = Ucum.convert {value = 1.0, fromCode = "[fdr_us]", toCode = "mL"}
      val woodToSi = Ucum.convert {value = 1.0, fromCode = "[wood'U]", toCode = "Pa.s/m3"}
      val metToMlMinKg = Ucum.convert {value = 1.0, fromCode = "[MET]", toCode = "mL/min/kg"}
      val minBrToGalBr = Ucum.convert {value = 1.0, fromCode = "[min_br]", toCode = "[gal_br]"}
      val ozApCi = Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} "[OZ_AP]"
      val lbApCi = Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} "[LB_AP]"
      val iuCi = Ucum.parseWith {mode = Ucum.CaseInsensitive, limits = UnitLimits.default} "[IU]"
      val mCelParsed = Ucum.parse "mCel"

      (* UDUNITS fixes *)
      val duToMolM2 = Udunits.convert {value = 1.0, fromSpec = "DU", toSpec = "mol/m2"}
      val atDate = Udunits.parse "days @ 1970-01-01"
      val fromDate = Udunits.parse "days from 1970-01-01 00:00:00"
      val udDbmDiv = Udunits.convert {value = 30.0, fromSpec = "lg(re 1 mW) / 10", toSpec = "W"}
      val udKOff = Udunits.parseUnit "K @ 273.15"
      val tref1000 = Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian}
        "days since 1970-01-01 00:00:00 UTC"
      val inst1000 = Udunits.offsetToInstant (tref1000, 365242.0)
      val todNanos1000 = TimeOfDay.toNanos (DateTime.plainTime (DateTime.instantToUtcPlain inst1000))
      val back1000 = Udunits.instantToOffset (tref1000, inst1000)

      (* UnitFormat fixes *)
      val qSciPlus = UnitFormat.parseQuantity "1.5e+3 m"
      val qAvogadro = UnitFormat.parseQuantity "6.02214076e+23 mol^-1"
      val ptSciPlus = UnitFormat.parsePoint "1.0e+2 degC"
      val u2DotM = UnitFormat.parseUnit "2.m"
      val uncParenUnit = UnitFormat.parseUncertain "9.8 kg/(m*s^2)"
      val uncWrapped = UnitFormat.parseUncertain "(1.23 +/- 0.05) m/s"
      val uncSubOverflowSafe = UnitFormat.parseUncertain "0.00123(4)e310 m"
      val uDeltaUni = UnitFormat.parseUnit (UnitFormat.formatUnit UnitFormat.unicodeConfig SiUnits.deltaDegC)
      val uMuUni = UnitFormat.parseUnit "\206\188m"
      val uDeca = UnitFormat.parseUnit "decameter"
      val latexCfg : UnitFormat.fmt_config = {
        style = UnitFormat.StyleLatex, sigDigits = NONE,
        uncStyle = UnitFormat.UncParen, uncDigits = 2,
        useSlash = true, showKind = false
      }
      val latexUm = UnitFormat.formatUnit latexCfg SiUnits.micrometer
      val siunitxDam = UnitFormat.formatUnit UnitFormat.siunitxConfig uDeca
    in
      (* UCUM *)
      check ("UCUM pc -> m (includes pi^-1)",
        approxRel (1.0e~11, 0.0, pcToM, 3.0856775814913673e16));
      check ("UCUM [cml_i] -> m2 (includes pi)",
        approxRel (1.0e~11, 0.0, cmlToM2, 5.067074790974977e~10));
      check ("UCUM Gb -> A (5/(2*pi))",
        approxRel (1.0e~11, 0.0, gbToA, 0.7957747154594768));
      check ("UCUM [fdr_us] -> mL (3.6966911953125)",
        approxRel (1.0e~12, 0.0, fdrToMl, 3.6966911953125));
      check ("UCUM [wood'U] -> Pa.s/m3 (7999320)",
        approxRel (1.0e~12, 0.0, woodToSi, 7999320.0));
      check ("UCUM [MET] -> mL/min/kg (3.5)",
        approxRel (1.0e~12, 0.0, metToMlMinKg, 3.5));
      check ("UCUM [min_br] -> [gal_br] (1/76800)",
        approxRel (1.0e~12, 0.0, minBrToGalBr, 1.0 / 76800.0));
      check ("UCUM c/i [OZ_AP] & [LB_AP] & [IU]",
        approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor (#unit ozApCi)), 0.0311034768)
        andalso approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor (#unit lbApCi)), 0.3732417216)
        andalso #arbitrary iuCi = SOME "[IU]");
      check ("UCUM mCel exact rational factor 1/1000",
        Unit.factorToRationalOpt (Unit.factor (#unit mCelParsed)) = SOME (Rational.make (1, 1000)));
      Expect.raises ("UCUM parseQuantity rejects trailing garbage", isUnitErr UnitError.ParseError,
        fn () => ignore (Ucum.parseQuantity "100abc"));
      Expect.raises ("UCUM parseQuantity rejects garbage in value", isUnitErr UnitError.ParseError,
        fn () => ignore (Ucum.parseQuantity "100abc m"));
      check ("UCUM format round-trips SiUnits",
        Ucum.format {mode = Ucum.CaseSensitive} SiUnits.pH = "[pH]"
        andalso Ucum.format {mode = Ucum.CaseSensitive} SiUnits.dBW = "dB[W]"
        andalso Ucum.format {mode = Ucum.CaseSensitive} SiUnits.troyOunce = "[oz_tr]"
        andalso Ucum.format {mode = Ucum.CaseSensitive} SiUnits.mmHg = "mm[Hg]"
        andalso Ucum.format {mode = Ucum.CaseSensitive} SiUnits.kilowattHour = "kW.h"
        andalso Ucum.format {mode = Ucum.CaseInsensitive} SiUnits.kilowattHour = "KW.HR");
      Expect.raises ("UCUM parseWith strict enforces maxFactorBits",
        isUnitErr UnitError.LimitExceeded,
        fn () => ignore (Ucum.parseWith {mode = Ucum.CaseSensitive, limits = UnitLimits.strict} "10*200"));

      (* UDUNITS *)
      check ("UDUNITS 1 DU -> 4.4615e-4 mol/m2",
        approxRel (1.0e~12, 0.0, duToMolM2, 4.4615e~4));
      check ("UDUNITS days @ 1970-01-01 parses as UdTimeRef",
        case atDate of Udunits.UdTimeRef _ => true | _ => false);
      check ("UDUNITS days from 1970-01-01 00:00:00 parses as UdTimeRef",
        case fromDate of Udunits.UdTimeRef _ => true | _ => false);
      check ("UDUNITS lg(re 1 mW) / 10 = dBm (30 -> 1 W)",
        approxRel (1.0e~12, 0.0, udDbmDiv, 1.0));
      check ("UDUNITS K @ 273.15 preserves exact rational offset",
        case Unit.scale udKOff of
          Unit.ScaleAffine {offset} => Unit.factorToRationalOpt offset = SOME (Rational.make (5463, 20))
        | _ => false);
      check ("UDUNITS 1000-year exact-day offset has 0 ns drift",
        todNanos1000 = 0 andalso Real.== (back1000, 365242.0));
      check ("UDUNITS 2.m = 2 * m",
        approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor (Udunits.parseUnit "2.m")), 2.0));
      Expect.raises ("UDUNITS K @ 273.15 garbage raises ParseError", isUnitErr UnitError.ParseError,
        fn () => ignore (Udunits.parse "K @ 273.15 garbage"));
      Expect.raises ("UDUNITS m^1e100 raises LimitExceeded", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (Udunits.parseUnit "m^1e100"));
      Expect.raises ("UDUNITS huge float exponent clean error", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (Udunits.parseUnit "1e99999999999999999999 m"));
      Expect.raises ("UDUNITS malformed timestamp hour raises ParseError", isUnitErr UnitError.ParseError,
        fn () => ignore (Udunits.parseTimeRef {calendar = Udunits.CfStandard} "days since 1970-01-01 12x:00:00"));

      (* UnitFormat *)
      check ("UnitFormat parseQuantity 1.5e+3 m = 1500",
        approxRel (1.0e~12, 0.0, Quantity.value qSciPlus, 1500.0));
      check ("UnitFormat parseQuantity 6.02214076e+23 mol^-1",
        approxRel (1.0e~12, 0.0, Quantity.value qAvogadro, 6.02214076e23));
      check ("UnitFormat parsePoint 1.0e+2 degC = 100",
        approxRel (1.0e~12, 0.0, Quantity.pointValue ptSciPlus, 100.0));
      check ("UnitFormat parseUnit 2.m = 2 * m",
        approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor u2DotM), 2.0));
      check ("UnitFormat parseUncertain 9.8 kg/(m*s^2) preserves unit parens",
        approxRel (1.0e~12, 0.0, UncertainQuantity.value uncParenUnit, 9.8)
        andalso Real.== (UncertainQuantity.stdUnc uncParenUnit, 0.0)
        andalso Dimension.equal (UncertainQuantity.dimension uncParenUnit, Dimension.pressure));
      check ("UnitFormat parseUncertain (1.23 +/- 0.05) m/s",
        approxRel (1.0e~12, 0.0, UncertainQuantity.value uncWrapped, 1.23)
        andalso approxRel (1.0e~12, 0.0, UncertainQuantity.stdUnc uncWrapped, 0.05));
      check ("UnitFormat parseUncertain 0.00123(4)e310 m no intermediate overflow",
        approxRel (1.0e~12, 0.0, UncertainQuantity.value uncSubOverflowSafe, 1.23e307)
        andalso approxRel (1.0e~12, 0.0, UncertainQuantity.stdUnc uncSubOverflowSafe, 4.0e305));
      check ("UnitFormat parseUncertain large PDG digits no Int overflow",
        approxRel (1.0e~12, 0.0,
          UncertainQuantity.stdUnc (UnitFormat.parseUncertain "1.23(99999999999999999999) m"),
          1.0e18));
      Expect.raises ("UnitFormat parseUncertain rejects unclosed '('", isUnitErr UnitError.ParseError,
        fn () => ignore (UnitFormat.parseUncertain "(1.23 +/- 0.05 m/s"));
      Expect.raises ("UnitFormat parseUncertain rejects non-integer exponent", isUnitErr UnitError.ParseError,
        fn () => ignore (UnitFormat.parseUncertain "1.23(4)e1.5 m"));
      Expect.raises ("UnitFormat parseUnit m^1e100 raises LimitExceeded", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (UnitFormat.parseUnit "m^1e100"));
      check ("UnitFormat Unicode deltaDegC roundtrip",
        Unit.sameUnit (uDeltaUni, SiUnits.deltaDegC));
      check ("UnitFormat Greek mu m and decameter",
        approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor uMuUni), 1.0e~6)
        andalso approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor uDeca), 10.0));
      check ("UnitFormat StyleLatex um = \\mu\\mathrm{m}",
        latexUm = "\\mu\\mathrm{m}");
      check ("UnitFormat StyleSiunitx dam = \\unit{\\deca\\metre}",
        siunitxDam = "\\unit{\\deca\\metre}")
    end

  val tests =
    Test.describe "units/standards" [
      Test.it "UCUM v2.1" testUcum,
      Test.it "UDUNITS-2 & CF-Conventions" testUdunits,
      Test.it "UnitFormat" testUnitFormat,
      Test.it "DimAnalysis" testDimAnalysis,
      Test.it "UnitsRepl" testUnitsRepl,
      Test.it "Audit regressions" testAuditRegressions
    ]
end

structure UnitsStandardsTestsMain =
  Main (struct val name = "units/standards" val tests = UnitsStandardsTests.tests end)
val () = UnitsStandardsTestsMain.main ()
