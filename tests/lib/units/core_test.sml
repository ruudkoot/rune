(* libraries: test/unit units collections unicode rational pretty source calendar *)
(* Unit tests for W1 foundation modules: UnitError, UnitLimits, Dimension,
   Unit, UnitRegistry, and UnitConvert. *)
structure UnitsCoreTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  fun reqLookup (reg, sym) =
    case UnitRegistry.lookupWithPrefix (reg, sym) of
      SOME u => u
    | NONE => Expect.fail ("Missing unit: " ^ sym)

  (* ---- UnitError ---- *)

  fun testUnitError () =
    let
      val sp = SourcePos.spanBetween (
        SourcePos.spanAt (SOME "units.txt", {byteOffset = 4, bitOffset = 0, line = 1, column = 5}),
        SourcePos.spanAt (SOME "units.txt", {byteOffset = 7, bitOffset = 0, line = 1, column = 8})
      )
      val d = UnitError.make {
        code = UnitError.UnknownUnit,
        message = "Unknown unit 'foo'",
        span = SOME sp,
        context = SOME "parser"
      }
      val fmt = UnitError.format d
      val fmtSrc = UnitError.formatWithSource ("a = foo + m", d)
      val diag = UnitError.toSourceDiagnostic d
    in
      check ("codeToString", UnitError.codeToString UnitError.DimensionMismatch = "DimensionMismatch");
      check ("codeToString cycle", UnitError.codeToString UnitError.CyclicDefinition = "CyclicDefinition");
      check ("format includes message", String.isSubstring "Unknown unit 'foo'" fmt);
      check ("formatWithSource includes caret", String.isSubstring "^" fmtSrc);
      check ("diag code", #code diag = "UnknownUnit");
      Expect.raises ("fail raises", isUnitErr UnitError.ParseError,
        fn () => UnitError.fail (UnitError.ParseError, "bad"));
      Expect.raises ("failAt raises", isUnitErr UnitError.CyclicDefinition,
        fn () => UnitError.failAt (UnitError.CyclicDefinition, sp, "cycle"))
    end

  (* ---- UnitLimits ---- *)

  fun testUnitLimits () =
    let
      val def = UnitLimits.default
      val str = UnitLimits.strict
      val bad : UnitLimits.t = {
        maxInputBytes = #maxInputBytes def,
        maxTokens = #maxTokens def,
        maxDepth = 0,
        maxTerms = #maxTerms def,
        maxExponentNum = #maxExponentNum def,
        maxExponentDen = #maxExponentDen def,
        maxFactorBits = #maxFactorBits def,
        maxRegistryUnits = #maxRegistryUnits def,
        maxDefinitionLines = #maxDefinitionLines def,
        maxPiVars = #maxPiVars def,
        maxVecLen = #maxVecLen def
      }
    in
      UnitLimits.validate def;
      UnitLimits.validate str;
      check ("default maxFactorBits", #maxFactorBits def = 4096);
      check ("strict maxFactorBits", #maxFactorBits str = 512);
      Expect.raises ("validate rejects 0", isUnitErr UnitError.InvalidArgument,
        fn () => UnitLimits.validate bad)
    end

  (* ---- Dimension ---- *)

  fun testDimension () =
    let
      val torqueFromForce = Dimension.mul (Dimension.force, Dimension.length)
      val half = Rational.make (~1, 2)
      val noiseDim = Dimension.powRat (Dimension.frequency, half)
      val customDim = Dimension.base (Dimension.Custom "Pixel")
      val merged = Dimension.fromExponents [
        (Dimension.Length, Rational.one),
        (Dimension.Length, Rational.one),
        (Dimension.Time, Rational.fromInt ~1),
        (Dimension.Time, Rational.one)
      ]
      val hugeQ = Rational.fromInt 2000000
    in
      check ("N*m compatible with J", Dimension.compatible (torqueFromForce, Dimension.energy));
      check ("N*m compatible with torque", Dimension.compatible (torqueFromForce, Dimension.torque));
      check ("Energy incompatible with Torque under StrictKinds",
        not (Dimension.compatible (Dimension.energy, Dimension.torque)));
      check ("Energy compatible with Torque under IgnoreKinds",
        Dimension.compatibleWith Dimension.IgnoreKinds (Dimension.energy, Dimension.torque));
      check ("Frequency vs Activity incompatible",
        not (Dimension.compatible (Dimension.frequency, Dimension.activity)));
      check ("AbsorbedDose vs EquivalentDose incompatible",
        not (Dimension.compatible (Dimension.absorbedDose, Dimension.equivalentDose)));
      check ("Angle vs Plain compatible via isAngle",
        Dimension.isAngle Dimension.angle andalso Dimension.isAngle Dimension.one);
      check ("Angle vs SolidAngle incompatible",
        not (Dimension.compatible (Dimension.angle, Dimension.solidAngle)));
      check ("noiseDim exponent", Dimension.exponentOf (noiseDim, Dimension.Time) = Rational.make (1, 2));
      check ("merged drops zero", Dimension.equal (merged, Dimension.area));
      check ("custom dim", Dimension.exponentOf (customDim, Dimension.Custom "Pixel") = Rational.one);
      check ("dim inv", Dimension.isPlainDimensionless (Dimension.mul (Dimension.energy, Dimension.inv Dimension.energy)));
      check ("toString energy", String.isSubstring "Energy" (Dimension.toString Dimension.energy));
      Expect.raises ("powRatWith enforces exponent limit before compute",
        isUnitErr UnitError.LimitExceeded,
        fn () => Dimension.powRatWith UnitLimits.strict (Dimension.length, hugeQ))
    end

  (* ---- Unit ---- *)

  fun testUnit () =
    let
      val reg = UnitRegistry.default
      val m = reqLookup (reg, "m")
      val s = reqLookup (reg, "s")
      val km = reqLookup (reg, "km")
      val cm = reqLookup (reg, "cm")
      val deg = reqLookup (reg, "deg")
      val turn = reqLookup (reg, "turn")
      val degC = reqLookup (reg, "degC")
      val dBm = reqLookup (reg, "dBm")

      (* Exact rational root in factorPowRat *)
      val fExact = Unit.factorFromRational (Rational.make (8, 27))
      val fPow = Unit.factorPowRat (fExact, Rational.make (2, 3))
      val fIrrat = Unit.factorPowRat (Unit.factorFromInt 2, Rational.make (1, 2))

      (* Large bit-length guard *)
      val fTwoPow1000 = Unit.factorPow (Unit.factorFromInt 2, 1000)

      (* ScaleSpecial comparison without polymorphic equality on functions *)
      val sp1 = Unit.withSpecial {
        name = "spec", symbol = "sp", id = "id:1", dim = Dimension.one,
        toLinear = fn x => x + 1.0, fromLinear = fn y => y - 1.0
      }
      val sp2 = Unit.withSpecial {
        name = "spec", symbol = "sp", id = "id:1", dim = Dimension.one,
        toLinear = fn x => x + 2.0, fromLinear = fn y => y - 2.0
      }
      val sp3 = Unit.withSpecial {
        name = "spec", symbol = "sp", id = "id:2", dim = Dimension.one,
        toLinear = fn x => x + 1.0, fromLinear = fn y => y - 1.0
      }

      (* Term merging *)
      val vel = Unit.divOp (m, s)
      val backToM = Unit.mul (vel, s)
      val mPerM = Unit.divOp (km, cm)
    in
      check ("24 SI prefixes", List.length Unit.siPrefixes = 24);
      check ("8 IEC prefixes", List.length Unit.iecPrefixes = 8);
      check ("quetta lookup", Option.isSome (Unit.lookupPrefix "Q"));
      check ("quecto lookup", Option.isSome (Unit.lookupPrefix "q"));
      check ("micro unicode lookup", Option.isSome (Unit.lookupPrefix "\194\181"));
      check ("micro greek mu lookup", Option.isSome (Unit.lookupPrefix "\206\188"));
      check ("deca alias lookup", Option.isSome (Unit.lookupPrefix "deca"));
      check ("factorPowRat exact root",
        Unit.factorToRationalOpt fPow = SOME (Rational.make (4, 9)));
      check ("factorPowRat irrational falls back",
        not (Unit.factorIsExact fIrrat) andalso approx (1.0e~12, Unit.factorToReal fIrrat, Math.sqrt 2.0));
      check ("deg/turn pi cancels",
        Unit.factorToRationalOpt (Unit.factorDiv (Unit.factor deg, Unit.factor turn))
        = SOME (Rational.make (1, 360)));
      check ("special sameUnit ignores function", Unit.sameUnit (sp1, sp2));
      check ("special compare distinguishes id", Unit.compare (sp1, sp3) = LESS);
      check ("mul/div cancels identical terms", Unit.sameUnit (backToM, m));
      check ("distinct prefixes preserved in terms", List.length (Unit.terms mPerM) = 2);
      check ("deltaOf degC is linear", Unit.isLinear (Unit.deltaOf degC));
      Expect.raises ("factorPow bit limit", isUnitErr UnitError.LimitExceeded,
        fn () => Unit.factorPow (fTwoPow1000, 5));
      Expect.raises ("factorMul bit limit", isUnitErr UnitError.LimitExceeded,
        fn () => Unit.factorMul (fTwoPow1000, Unit.factorPow (fTwoPow1000, 4)));
      Expect.raises ("withPrefix rejects affine", isUnitErr UnitError.AffineScaleError,
        fn () => Unit.withPrefix (valOf (Unit.lookupPrefix "k"), degC));
      Expect.raises ("withPrefix rejects log", isUnitErr UnitError.LogScaleError,
        fn () => Unit.withPrefix (valOf (Unit.lookupPrefix "k"), dBm));
      Expect.raises ("withPrefix rejects already prefixed", isUnitErr UnitError.InvalidArgument,
        fn () => Unit.withPrefix (valOf (Unit.lookupPrefix "m"), km));
      Expect.raises ("mul rejects affine", isUnitErr UnitError.AffineScaleError,
        fn () => Unit.mul (degC, m))
    end

  (* ---- UnitRegistry ---- *)

  fun testUnitRegistry () =
    let
      val minSi = UnitRegistry.minimalSi
      val def = UnitRegistry.default
      val allSys = [
        UnitRegistry.Si, UnitRegistry.Cgs, UnitRegistry.CgsEsu,
        UnitRegistry.CgsEmu, UnitRegistry.CgsGaussian, UnitRegistry.Imperial,
        UnitRegistry.UsCustomary, UnitRegistry.Nautical, UnitRegistry.Astronomical,
        UnitRegistry.Atomic, UnitRegistry.Planck, UnitRegistry.Typography,
        UnitRegistry.IecBinary
      ]
      val dslText = String.concatWith "\n" [
        "# Forward references and custom base dimension",
        "dimension Pixel",
        "screen_w = 1920 * Pixel",
        "half_k = 0.5 * furlong",
        "furlong = 220 * yd",
        "alias fur = furlong",
        "custom_neg = K - 273.15",
        "custom_F = (5/9) * K + 255.37222222222223",
        "c_plus10 = degC + 10",
        "c_minus10 = degC - 10",
        "c_minus300 = degC - 300",
        "c_back = c_minus300 + 300",
        "c_to_k = degC - 273.15",
        "f_plus10 = degF + 10",
        "c_copy = degC"
      ]
      val regCustom = UnitRegistry.loadDefinitions {sourceName = SOME "test.def", text = dslText} def
      val fur = reqLookup (regCustom, "fur")
      val halfK = reqLookup (regCustom, "half_k")
      val customNeg = reqLookup (regCustom, "custom_neg")
      val cPlus10 = reqLookup (regCustom, "c_plus10")
      val cMinus10 = reqLookup (regCustom, "c_minus10")
      val cMinus300 = reqLookup (regCustom, "c_minus300")
      val cBack = reqLookup (regCustom, "c_back")
      val cToK = reqLookup (regCustom, "c_to_k")
      val fPlus10 = reqLookup (regCustom, "f_plus10")
      val cCopy = reqLookup (regCustom, "c_copy")
      val kU = reqLookup (regCustom, "K")
      val degC = reqLookup (regCustom, "degC")
      val degF = reqLookup (regCustom, "degF")

      val cycText = "a_cyc = 2 * b_cyc\nb_cyc = 3 * a_cyc\n"
      val unkText = "bad_u = 2 * nonexistent_u\n"
      val badSyntax = "bad_line_without_equals\n"
    in
      check ("minimalSi has 24+ units", UnitRegistry.unitCount minSi >= 30);
      check ("all 13 systems registered",
        List.all (fn sys => not (List.null (UnitRegistry.systemBaseUnits (def, sys)))) allSys);
      check ("lookupWithPrefix KiB", Option.isSome (UnitRegistry.lookupWithPrefix (def, "KiB")));
      check ("lookupWithPrefix Qm", Option.isSome (UnitRegistry.lookupWithPrefix (def, "Qm")));
      check ("lookupWithPrefix qg", Option.isSome (UnitRegistry.lookupWithPrefix (def, "qg")));
      check ("forward ref furlong", Unit.factorToRationalOpt (Unit.factor fur)
        = SOME (Rational.make (220 * 9144, 10000)));
      check ("forward ref half_k", Unit.factorToRationalOpt (Unit.factor halfK)
        = SOME (Rational.make (110 * 9144, 10000)));
      check ("affine_neg DSL unit converts 0.0 K -> 273.15 custom_neg",
        approx (1.0e~12,
          UnitConvert.convertReal {src = kU, dst = customNeg, value = 0.0}, 273.15));
      check ("affine_neg DSL unit converts 0.0 custom_neg -> -273.15 K",
        approx (1.0e~12,
          UnitConvert.convertReal {src = customNeg, dst = kU, value = 0.0}, ~273.15));
      check ("affine_neg deltaOf works",
        approx (1.0e~12,
          UnitConvert.convertReal {src = Unit.deltaOf customNeg, dst = kU, value = 10.0}, 10.0));
      check ("c_plus10 = degC + 10 converts 0 -> 283.15 K",
        approx (1.0e~12,
          UnitConvert.convertReal {src = cPlus10, dst = kU, value = 0.0}, 283.15));
      check ("c_plus10 exact rational 0 -> 5663/20 K",
        UnitConvert.convertRationalOpt {src = cPlus10, dst = kU, value = Rational.zero}
        = SOME (Rational.make (5663, 20)));
      check ("c_minus10 = degC - 10 converts 0 -> 263.15 K",
        approx (1.0e~12,
          UnitConvert.convertReal {src = cMinus10, dst = kU, value = 0.0}, 263.15));
      check ("c_minus10 exact rational 0 -> 5263/20 K",
        UnitConvert.convertRationalOpt {src = cMinus10, dst = kU, value = Rational.zero}
        = SOME (Rational.make (5263, 20)));
      check ("c_minus300 = degC - 300 converts 0 -> -26.85 K",
        approx (1.0e~12,
          UnitConvert.convertReal {src = cMinus300, dst = kU, value = 0.0}, ~26.85));
      check ("c_minus300 deltaOf works",
        approx (1.0e~12,
          UnitConvert.convertReal {src = Unit.deltaOf cMinus300, dst = kU, value = 10.0}, 10.0));
      check ("c_back = c_minus300 + 300 converts 0 -> 273.15 K",
        approx (1.0e~12,
          UnitConvert.convertReal {src = cBack, dst = kU, value = 0.0}, 273.15));
      check ("c_to_k = degC - 273.15 is linear K",
        Unit.isLinear cToK
        andalso approx (1.0e~12,
          UnitConvert.convertReal {src = cToK, dst = kU, value = 100.0}, 100.0));
      check ("f_plus10 = degF + 10 converts 22 -> 32 degF (0 degC)",
        approx (1.0e~12,
          UnitConvert.convertReal {src = fPlus10, dst = degF, value = 22.0}, 32.0)
        andalso UnitConvert.convertRationalOpt {src = fPlus10, dst = degC, value = Rational.fromInt 22}
                = SOME Rational.zero);
      check ("c_copy = degC preserves affine scale",
        Unit.isAffine cCopy
        andalso approx (1.0e~12,
          UnitConvert.convertReal {src = cCopy, dst = kU, value = 0.0}, 273.15));
      Expect.raises ("cycle detection raises CyclicDefinition",
        isUnitErr UnitError.CyclicDefinition,
        fn () => UnitRegistry.loadDefinitions {sourceName = SOME "cyc.def", text = cycText} def);
      Expect.raises ("unknown unit in DSL",
        isUnitErr UnitError.UnknownUnit,
        fn () => UnitRegistry.loadDefinitions {sourceName = SOME "unk.def", text = unkText} def);
      Expect.raises ("parse error in DSL",
        isUnitErr UnitError.ParseError,
        fn () => UnitRegistry.loadDefinitions {sourceName = SOME "syn.def", text = badSyntax} def);
      Expect.raises ("limit maxInputBytes enforced",
        isUnitErr UnitError.LimitExceeded,
        fn () =>
          let
            val tiny = UnitRegistry.withLimits {
              maxInputBytes = 10, maxTokens = 100, maxDepth = 8, maxTerms = 16,
              maxExponentNum = 100, maxExponentDen = 16, maxFactorBits = 128,
              maxRegistryUnits = 100, maxDefinitionLines = 10, maxPiVars = 8, maxVecLen = 100
            } def
          in
            UnitRegistry.loadDefinitions {sourceName = NONE, text = "long_name = 2 * m\n"} tiny
          end)
    end

  (* ---- UnitConvert ---- *)

  fun testUnitConvert () =
    let
      val reg = UnitRegistry.default
      val m = reqLookup (reg, "m")
      val km = reqLookup (reg, "km")
      val cm = reqLookup (reg, "cm")
      val mm = reqLookup (reg, "mm")
      val g = reqLookup (reg, "g")
      val kg = reqLookup (reg, "kg")
      val s = reqLookup (reg, "s")
      val inch = reqLookup (reg, "in")
      val ft = reqLookup (reg, "ft")
      val mi = reqLookup (reg, "mi")
      val deg = reqLookup (reg, "deg")
      val turn = reqLookup (reg, "turn")
      val rad = reqLookup (reg, "rad")
      val kU = reqLookup (reg, "K")
      val degC = reqLookup (reg, "degC")
      val degF = reqLookup (reg, "degF")
      val psi = reqLookup (reg, "psi")
      val psig = reqLookup (reg, "psig")
      val pa = reqLookup (reg, "Pa")
      val dBm = reqLookup (reg, "dBm")
      val dBW = reqLookup (reg, "dBW")
      val mW = reqLookup (reg, "mW")
      val wU = reqLookup (reg, "W")
      val pH = reqLookup (reg, "pH")
      val mol = reqLookup (reg, "mol")
      val liter = reqLookup (reg, "L")
      val molPerL = Unit.divOp (mol, liter)
      val nm = reqLookup (reg, "nm")
      val thz = reqLookup (reg, "THz")
      val ev = reqLookup (reg, "eV")
      val hz = reqLookup (reg, "Hz")
      val joule = reqLookup (reg, "J")
      val newton = reqLookup (reg, "N")
      val bq = reqLookup (reg, "Bq")
      val byteU = reqLookup (reg, "B")
      val mmolPerL = Unit.divOp (reqLookup (reg, "mmol"), liter)
      val mgPerDL = Unit.divOp (reqLookup (reg, "mg"), reqLookup (reg, "dL"))

      (* Linear & exact conversions *)
      val inToFt = UnitConvert.convertRationalOpt {src = inch, dst = ft, value = Rational.fromInt 12}
      val degToTurn = UnitConvert.convertRationalOpt {src = deg, dst = turn, value = Rational.fromInt 360}
      val kToCExact = UnitConvert.convertRationalOpt {src = kU, dst = degC, value = Rational.fromInt 273}
      val cToFExact = UnitConvert.convertRationalOpt {src = degC, dst = degF, value = Rational.fromInt 100}
      val fToCExact = UnitConvert.convertRationalOpt {src = degF, dst = degC, value = Rational.fromInt ~40}

      (* Reduced unit *)
      val red = UnitConvert.toReducedUnit (Unit.divOp (Unit.mul (m, km), cm))
      val redCancel = UnitConvert.toReducedUnit (Unit.divOp (km, m))

      (* Compact prefix *)
      val cp1 = UnitConvert.toCompactPrefix {value = 0.005, unit = m, binary = false}
      val cp2 = UnitConvert.toCompactPrefix {value = 0.001, unit = kg, binary = false}
      val cp3 = UnitConvert.toCompactPrefix {value = 2048.0, unit = byteU, binary = true}

      (* Contexts *)
      val polSpec = UnitConvert.withContext (UnitRegistry.spectroscopy ())
      val polBoltz = UnitConvert.withContext (UnitRegistry.boltzmann ())
      val polMass = UnitConvert.withContext (UnitRegistry.massEnergy ())
      val polChem = UnitConvert.withContext (UnitRegistry.chemistry {molarMassKgPerMol = 0.180156})

      (* Decomposition & composition *)
      val decomp = UnitConvert.decomposeReal {value = 1.82, src = m, targets = [ft, inch]}
      val recomp = UnitConvert.composeReal {parts = decomp, dst = m}
      val decompRat = UnitConvert.decomposeRational {value = Rational.fromInt 37, src = inch, targets = [ft, inch]}
      val recompRat = UnitConvert.composeRational {parts = decompRat, dst = inch}
    in
      check ("12 in = 1 ft", inToFt = SOME Rational.one);
      check ("360 deg = 1 turn", degToTurn = SOME Rational.one);
      check ("273 K = -3/20 degC exact", kToCExact = SOME (Rational.make (~3, 20)));
      check ("100 degC = 212 degF exact", cToFExact = SOME (Rational.fromInt 212));
      check ("-40 degF = -40 degC exact", fToCExact = SOME (Rational.fromInt ~40));
      check ("273.15 K -> 0.0 degC", approx (1.0e~12,
        UnitConvert.convertReal {src = kU, dst = degC, value = 273.15}, 0.0));
      check ("0 psig -> 101325 Pa", approx (1.0e~9,
        UnitConvert.convertReal {src = psig, dst = pa, value = 0.0}, 101325.0));
      check ("10 delta degC -> 18 delta degF", approx (1.0e~12,
        UnitConvert.convertRealDelta {src = degC, dst = degF, delta = 10.0}, 18.0));
      check ("10 delta psig -> 10 psi", approx (1.0e~10,
        UnitConvert.convertRealDelta {src = psig, dst = psi, delta = 10.0}, 10.0));

      (* Logarithmic *)
      check ("0 dBm = 1 mW", approx (1.0e~12,
        UnitConvert.convertReal {src = dBm, dst = mW, value = 0.0}, 1.0));
      check ("30 dBm = 1 W", approx (1.0e~12,
        UnitConvert.convertReal {src = dBm, dst = wU, value = 30.0}, 1.0));
      check ("1 W = 0 dBW", approx (1.0e~12,
        UnitConvert.convertReal {src = wU, dst = dBW, value = 1.0}, 0.0));
      check ("pH 7 -> 1e-7 mol/L", approxRel (1.0e~12, 0.0,
        UnitConvert.convertReal {src = pH, dst = molPerL, value = 7.0}, 1.0e~7));
      check ("1e-4 mol/L -> pH 4", approx (1.0e~12,
        UnitConvert.convertReal {src = molPerL, dst = pH, value = 1.0e~4}, 4.0));
      Expect.raises ("0 W -> dBm raises LogScaleError", isUnitErr UnitError.LogScaleError,
        fn () => UnitConvert.convertReal {src = wU, dst = dBm, value = 0.0});

      (* Kind enforcement vs IgnoreKinds *)
      check ("StrictKinds blocks Hz -> Bq",
        not (UnitConvert.canConvert {src = hz, dst = bq, policy = UnitConvert.defaultPolicy}));
      check ("IgnoreKinds allows Hz -> Bq",
        UnitConvert.canConvert {src = hz, dst = bq, policy = UnitConvert.ignoreKindsPolicy});
      Expect.raises ("N*m vs J vs Torque", isUnitErr UnitError.KindMismatch,
        fn () => UnitConvert.convertReal {
          src = Unit.withKind (Dimension.KindTorque, Unit.mul (newton, m)),
          dst = joule, value = 5.0
        });

      (* Contexts *)
      check ("500 nm -> ~599.58 THz", approxRel (1.0e~6, 0.0,
        UnitConvert.convertRealWith polSpec {src = nm, dst = thz, value = 500.0}, 599.584916));
      check ("500 nm -> ~2.4797 eV", approxRel (1.0e~5, 0.0,
        UnitConvert.convertRealWith polSpec {src = nm, dst = ev, value = 500.0}, 2.4796839));
      check ("300 K -> eV via Boltzmann", approxRel (1.0e~5, 0.0,
        UnitConvert.convertRealWith polBoltz {src = kU, dst = ev, value = 300.0}, 0.02585199));
      check ("1 kg -> c^2 J via MassEnergy", approxRel (1.0e~12, 0.0,
        UnitConvert.convertRealWith polMass {src = kg, dst = joule, value = 1.0}, 299792458.0 * 299792458.0));
      check ("5.5 mmol/L glucose -> ~99.09 mg/dL", approxRel (1.0e~5, 0.0,
        UnitConvert.convertRealWith polChem {src = mmolPerL, dst = mgPerDL, value = 5.5}, 99.0858));

      (* Simplification & systems *)
      check ("toReducedUnit scale 10^5",
        Unit.factorToRationalOpt (#scale red) = SOME (Rational.fromInt 100000)
        andalso Unit.sameUnit (#unit red, m));
      check ("toReducedUnit cancel all",
        Unit.factorToRationalOpt (#scale redCancel) = SOME (Rational.fromInt 1000)
        andalso Unit.isDimensionless (#unit redCancel));
      check ("toPreferredUnit N*m -> J",
        case UnitConvert.toPreferredUnit (reg, Unit.withKind (Dimension.KindEnergy, Unit.mul (newton, m))) of
          SOME u => Unit.symbol u = "J"
        | NONE => false);
      check ("toCompactPrefix 0.005 m -> 5 mm",
        approx (1.0e~12, #value cp1, 5.0) andalso Unit.sameUnit (#unit cp1, mm));
      check ("toCompactPrefix 0.001 kg -> 1 g",
        approx (1.0e~12, #value cp2, 1.0) andalso Unit.sameUnit (#unit cp2, g));
      check ("toCompactPrefix 2048 B -> 2 KiB",
        approx (1.0e~12, #value cp3, 2.0) andalso Unit.symbol (#unit cp3) = "KiB");
      check ("inSystem Cgs J -> 1e7 erg-equiv",
        approxRel (1.0e~12, 0.0,
          UnitConvert.convertReal {
            src = joule,
            dst = UnitConvert.inSystem (reg, UnitRegistry.Cgs, joule),
            value = 1.0
          }, 1.0e7));
      check ("toBaseUnit J", Unit.isCompatible (UnitConvert.toBaseUnit (reg, joule), joule));

      (* Decompose & compose *)
      check ("1.82 m -> 5 ft + 11.6535 in",
        case decomp of
          [(v1, _), (v2, _)] => approx (1.0e~12, v1, 5.0) andalso approx (1.0e~4, v2, 11.6535433)
        | _ => false);
      check ("composeReal roundtrip", approx (1.0e~12, recomp, 1.82));
      check ("37 in -> 3 ft + 1 in exact",
        case decompRat of
          [(q1, _), (q2, _)] => q1 = Rational.fromInt 3 andalso q2 = Rational.fromInt 1
        | _ => false);
      check ("composeRational roundtrip", recompRat = Rational.fromInt 37);
      Expect.raises ("composeRational rejects pi conversion",
        isUnitErr UnitError.NonExactConversion,
        fn () => UnitConvert.composeRational {parts = [(Rational.one, deg)], dst = rad});
      check ("mi -> ft exact",
        UnitConvert.convertRationalOpt {src = mi, dst = ft, value = Rational.one}
        = SOME (Rational.fromInt 5280))
    end

  (* ---- Audit Regression Tests ---- *)

  fun testAuditRegressions () =
    let
      val reg = UnitRegistry.default
      val m = reqLookup (reg, "m")
      val km = reqLookup (reg, "km")
      val kg = reqLookup (reg, "kg")
      val inch = reqLookup (reg, "in")
      val ft = reqLookup (reg, "ft")
      val s = reqLookup (reg, "s")
      val minU = reqLookup (reg, "min")
      val hr = reqLookup (reg, "h")
      val degC = reqLookup (reg, "degC")
      val dBm = reqLookup (reg, "dBm")
      val coulomb = reqLookup (reg, "C")
      val amp = reqLookup (reg, "A")

      (* Dimension.mul kind symmetry *)
      val jDivS = Dimension.divOp (Dimension.energy, Dimension.time)
      val jMulInvS = Dimension.mul (Dimension.energy, Dimension.inv Dimension.time)
      val jTimesS = Dimension.mul (Dimension.energy, Dimension.time)
      val nmTimesS = Dimension.mul (Dimension.torque, Dimension.time)
      val radSq = Dimension.mul (Dimension.angle, Dimension.angle)

      (* Unit extreme factors *)
      val fBig = Unit.factorMeasured (1.0e200, 1.0e198)
      val fTwo = Unit.factorMeasured (2.0, 0.02)
      val fProd = Unit.factorMul (fBig, fTwo)
      val fTiny = Unit.factorMeasured (1.0e~200, 1.0e~202)
      val fInvTiny = Unit.factorInv fTiny
      val fPowNeg1 = Unit.factorPowRat (fTiny, Rational.fromInt (~1))
      val fCancel =
        Unit.factorFromPi (Rational.fromIntInf (IntInf.pow (10, 350)), Rational.fromInt (~700))

      (* UnitRegistry custom long prefix, deca, Greek mu, alias hygiene *)
      val longPref : Unit.prefix = {
        name = "mycustompre",
        symbol = "mycp",
        unicodeSymbol = "mycp",
        ucumCode = "mycp",
        base = 10,
        exponent = 6
      }
      val regLong = UnitRegistry.registerPrefix (longPref, reg)
      val regStrict = UnitRegistry.withLimits UnitLimits.strict reg

      (* UnitConvert toReducedUnit, decomposeReal, toCompactPrefix, Atomic inSystem *)
      val redKmM = UnitConvert.toReducedUnit (Unit.mul (km, m))
      val redKmDivM2 = UnitConvert.toReducedUnit (Unit.divOp (km, Unit.pow (m, 2)))
      val dec12In = UnitConvert.decomposeReal {value = 12.0, src = inch, targets = [ft, inch]}
      val dec3600S = UnitConvert.decomposeReal {value = 3600.0, src = s, targets = [hr, minU, s]}
      val compKm = UnitConvert.toCompactPrefix {value = 1.0e300, unit = km, binary = false}
      val compKg = UnitConvert.toCompactPrefix {value = 1.0e306, unit = kg, binary = false}
      val cAtomic = UnitConvert.inSystem (reg, UnitRegistry.Atomic, coulomb)
      val aAtomic = UnitConvert.inSystem (reg, UnitRegistry.Atomic, amp)
    in
      (* Dimension *)
      check ("mul(energy, inv time) = divOp(energy, time)", Dimension.equal (jMulInvS, jDivS));
      check ("J*s has KindPlain", Dimension.kind jTimesS = Dimension.KindPlain);
      check ("J*s compatible with N*m*s", Dimension.compatible (jTimesS, nmTimesS));
      check ("rad*rad has KindPlain", Dimension.kind radSq = Dimension.KindPlain);
      check ("rad*rad = pow(rad, 2)", Dimension.equal (radSq, Dimension.pow (Dimension.angle, 2)));
      check ("one * torque = torque",
        Dimension.equal (Dimension.mul (Dimension.one, Dimension.torque), Dimension.torque));
      check ("torque * one = torque",
        Dimension.equal (Dimension.mul (Dimension.torque, Dimension.one), Dimension.torque));

      (* Unit *)
      Expect.raises ("prefixFactor rejects base=0", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (Unit.prefixFactor {
          name = "b0", symbol = "b0", unicodeSymbol = "b0", ucumCode = "b0", base = 0, exponent = 3
        }));
      Expect.raises ("prefixFactor rejects base<0", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (Unit.prefixFactor {
          name = "bn", symbol = "bn", unicodeSymbol = "bn", ucumCode = "bn", base = ~10, exponent = 3
        }));
      Expect.raises ("prefixFactor rejects huge exponent", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (Unit.prefixFactor {
          name = "bb", symbol = "bb", unicodeSymbol = "bb", ucumCode = "bb", base = 10, exponent = 10000
        }));
      Expect.raises ("prefixFactor rejects Int.minInt exponent", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (Unit.prefixFactor {
          name = "bm", symbol = "bm", unicodeSymbol = "bm", ucumCode = "bm",
          base = 10, exponent = Option.getOpt (Int.minInt, ~1073741824)
        }));
      check ("factorMul large scale hypot",
        approxRel (1.0e~12, 0.0, Unit.factorToReal fProd, 2.0e200)
        andalso approxRel (1.0e~12, 0.0, Unit.factorStdUnc fProd, Math.sqrt 2.0 * 2.0e198));
      check ("factorInv tiny no overflow",
        approxRel (1.0e~12, 0.0, Unit.factorToReal fInvTiny, 1.0e200)
        andalso approxRel (1.0e~12, 0.0, Unit.factorStdUnc fInvTiny, 1.0e198));
      check ("factorPowRat tiny^-1 no overflow",
        approxRel (1.0e~12, 0.0, Unit.factorToReal fPowNeg1, 1.0e200)
        andalso approxRel (1.0e~12, 0.0, Unit.factorStdUnc fPowNeg1, 1.0e198));
      check ("factorToReal cancels 10^350 * pi^-700",
        approxRel (1.0e~11, 0.0, Unit.factorToReal fCancel, 98.87559594595868));

      (* UnitRegistry *)
      check ("lookupWithPrefix Greek mu m",
        case UnitRegistry.lookupWithPrefix (reg, "\206\188m") of
          SOME u => approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor u), 1.0e~6)
        | NONE => false);
      check ("lookupWithPrefix decameter",
        case UnitRegistry.lookupWithPrefix (reg, "decameter") of
          SOME u => approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor u), 10.0)
        | NONE => false);
      check ("lookupWithPrefix custom >8-char prefix",
        case UnitRegistry.lookupWithPrefix (regLong, "mycustompremeter") of
          SOME u => approxRel (1.0e~12, 0.0, Unit.factorToReal (Unit.factor u), 1.0e6)
        | NONE => false);
      check ("allAliases has no shadowed C or F",
        not (List.exists (fn (al, _) => al = "C" orelse al = "F") (UnitRegistry.allAliases reg)));
      Expect.raises ("loadDefinitions rejects prefix=0", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRegistry.loadDefinitions {sourceName = NONE, text = "prefix z = 0"} reg));
      Expect.raises ("loadDefinitions huge exponent clean error", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRegistry.loadDefinitions {
          sourceName = NONE, text = "huge = 1e99999999999999999999 * m"
        } reg));
      Expect.raises ("loadDefinitions strict maxFactorBits", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (UnitRegistry.loadDefinitions {
          sourceName = NONE, text = "big = 1e90 * 1e90 * m"
        } regStrict));

      (* UnitConvert *)
      check ("toReducedUnit km*m dim=area scale=1000",
        Dimension.equal (Unit.dimension (#unit redKmM), Dimension.area)
        andalso approxRel (1.0e~12, 0.0, Unit.factorToReal (#scale redKmM), 1000.0)
        andalso Unit.factorToRationalOpt (Unit.factor (#unit redKmM)) = SOME Rational.one);
      check ("toReducedUnit km/m^2 dim=L^-1 scale=1000",
        Dimension.equal (Unit.dimension (#unit redKmDivM2), Dimension.inv Dimension.length)
        andalso approxRel (1.0e~12, 0.0, Unit.factorToReal (#scale redKmDivM2), 1000.0)
        andalso Unit.factorToRationalOpt (Unit.factor (#unit redKmDivM2)) = SOME Rational.one);
      check ("decomposeReal 12 in -> 1 ft 0 in exact",
        case dec12In of
          [(v1, _), (v2, _)] => Real.== (v1, 1.0) andalso Real.== (v2, 0.0)
        | _ => false);
      check ("decomposeReal 3600 s -> 1 h 0 min 0 s exact",
        case dec3600S of
          [(v1, _), (v2, _), (v3, _)] =>
            Real.== (v1, 1.0) andalso Real.== (v2, 0.0) andalso Real.== (v3, 0.0)
        | _ => false);
      Expect.raises ("composeReal rejects degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitConvert.composeReal {parts = [(10.0, degC)], dst = degC}));
      Expect.raises ("composeReal rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitConvert.composeReal {parts = [(10.0, dBm)], dst = dBm}));
      Expect.raises ("composeRational rejects degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitConvert.composeRational {parts = [(Rational.one, degC)], dst = degC}));
      Expect.raises ("composeRational rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitConvert.composeRational {parts = [(Rational.one, dBm)], dst = dBm}));
      check ("toCompactPrefix 1e300 km finite",
        Real.isFinite (#value compKm)
        andalso approxRel (1.0e~12, 0.0, #value compKm, 1.0e273));
      check ("toCompactPrefix 1e306 kg finite",
        Real.isFinite (#value compKg)
        andalso approxRel (1.0e~12, 0.0, #value compKg, 1.0e279));
      check ("inSystem Atomic coulomb = e_charge",
        Dimension.equal (Unit.dimension cAtomic, Dimension.charge)
        andalso Unit.symbol cAtomic = "e_charge");
      check ("inSystem Atomic ampere = e_charge / t_au",
        Dimension.equal (Unit.dimension aAtomic, Dimension.current)
        andalso approxRel (1.0e~6, 0.0,
          UnitConvert.convertReal {src = aAtomic, dst = amp, value = 1.0},
          0.006623618237508027))
    end

  val tests =
    Test.describe "units/core"
      [Test.it "unit-error" testUnitError,
       Test.it "unit-limits" testUnitLimits,
       Test.it "dimension" testDimension,
       Test.it "unit" testUnit,
       Test.it "unit-registry" testUnitRegistry,
       Test.it "unit-convert" testUnitConvert,
       Test.it "audit-regressions" testAuditRegressions]
end

structure UnitsCoreTestsMain =
  Main (struct val name = "units/core" val tests = UnitsCoreTests.tests end)
val () = UnitsCoreTestsMain.main ()
