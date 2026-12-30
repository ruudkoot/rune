(* libraries: test/unit units collections unicode rational pretty source calendar *)
(* Unit tests for W2 modules: QuantityFn, Quantity, ExactQuantity,
   UncertainQuantity, QuantityVec, SiUnits, and PhysConst. *)
structure UnitsQuantityTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  (* ---- Quantity & ExactQuantity ---- *)

  fun testQuantity () =
    let
      val d1 = Quantity.make (500.0, SiUnits.meter)
      val d2 = Quantity.make (1.5, SiUnits.kilometer)
      val sumD = Quantity.add (d1, d2)
      val prodA = Quantity.mul (Quantity.make (3.0, SiUnits.meter),
                                Quantity.make (4.0, SiUnits.meter))
      val negAffReg = UnitRegistry.loadDefinitions {
        sourceName = NONE,
        text = "custom_neg_c = K - 10.0"
      } UnitRegistry.default
      val negAffU = Option.valOf (UnitRegistry.lookup (negAffReg, "custom_neg_c"))

      (* Affine points *)
      val p0 = Quantity.point (0.0, SiUnits.degC)
      val pF = Quantity.pointTo (p0, SiUnits.degF)
      val pK = Quantity.pointTo (p0, SiUnits.kelvin)
      val p1 = Quantity.point (30.0, SiUnits.degC)
      val p2 = Quantity.point (20.0, SiUnits.degC)
      val delta = Quantity.pointSub (p1, p2)
      val pShifted = Quantity.pointAdd (p2, Quantity.make (18.0, SiUnits.deltaDegF))
      val pNeg = Quantity.point (15.0, negAffU)
      val pNegK = Quantity.pointTo (pNeg, SiUnits.kelvin)
      val pLinK = Quantity.pointToLinear (Quantity.point (300.0, SiUnits.kelvin))

      (* ExactQuantity *)
      val exDeg = ExactQuantity.make (Rational.fromInt 360, SiUnits.degree)
      val exTurn = ExactQuantity.to (exDeg, SiUnits.turn)
      val exFt = ExactQuantity.make (Rational.fromInt 5, SiUnits.foot)
      val exIn = ExactQuantity.make (Rational.fromInt 6, SiUnits.inch)
      val exTotalIn = ExactQuantity.to (ExactQuantity.add (exFt, exIn), SiUnits.inch)
      val exParts = ExactQuantity.decompose (exTotalIn, [SiUnits.foot, SiUnits.inch])
      val exArea = ExactQuantity.make (Rational.fromInt 9, Unit.pow (SiUnits.meter, 2))
      val exSqrt = ExactQuantity.sqrt exArea
      val exC0 = ExactQuantity.point (Rational.zero, SiUnits.degC)
      val exF0 = ExactQuantity.pointTo (exC0, SiUnits.degF)
    in
      check ("add m + km", approx (1e~12, Quantity.value sumD, 2000.0));
      check ("mul m * m", approx (1e~12, Quantity.value prodA, 12.0));
      check ("point 0 degC -> 32 degF", approx (1e~12, Quantity.pointValue pF, 32.0));
      check ("point 0 degC -> 273.15 K", approx (1e~12, Quantity.pointValue pK, 273.15));
      check ("pointSub 30C - 20C = 10 delta_degC",
        approx (1e~12, Quantity.value delta, 10.0)
        andalso Unit.sameUnit (Quantity.unit delta, SiUnits.deltaDegC));
      check ("pointAdd 20C + 18 delta_degF = 30C",
        approx (1e~12, Quantity.pointValue pShifted, 30.0));
      check ("point accepts affine_neg:", approx (1e~12, Quantity.pointValue pNegK, 5.0));
      check ("pointToLinear on K", approx (1e~12, Quantity.value pLinK, 300.0));
      check ("sin 30 deg = 0.5",
        approx (1e~12, Quantity.value (Quantity.sin (Quantity.make (30.0, SiUnits.degree))), 0.5));
      check ("atan2(1 m, 1 m) = 45 deg",
        approx (1e~12,
          Quantity.valueIn (Quantity.atan2 (Quantity.make (1.0, SiUnits.meter),
                                            Quantity.make (1.0, SiUnits.meter)),
                            SiUnits.degree),
          45.0));

      Expect.raises ("Quantity.make rejects degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (Quantity.make (20.0, SiUnits.degC)));
      Expect.raises ("Quantity.make rejects affine_neg:", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (Quantity.make (20.0, negAffU)));
      Expect.raises ("Quantity.point rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.point (0.0, SiUnits.dBm)));
      Expect.raises ("Quantity.point rejects pH", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.point (7.0, SiUnits.pH)));
      Expect.raises ("Quantity.pointToLinear rejects degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (Quantity.pointToLinear p0));
      Expect.raises ("StrictKinds rejects J + N*m(Torque)", isUnitErr UnitError.KindMismatch,
        fn () => ignore (Quantity.add (Quantity.make (10.0, SiUnits.joule),
                                       Quantity.make (10.0, SiUnits.newtonMeter))));

      (* ExactQuantity checks *)
      check ("360 deg = 1 turn exact", ExactQuantity.value exTurn = Rational.one);
      check ("5 ft + 6 in = 66 in exact", ExactQuantity.value exTotalIn = Rational.fromInt 66);
      check ("decompose 66 in -> [5 ft, 6 in]",
        List.length exParts = 2
        andalso ExactQuantity.value (List.nth (exParts, 0)) = Rational.fromInt 5
        andalso ExactQuantity.value (List.nth (exParts, 1)) = Rational.fromInt 6);
      check ("ExactQuantity.sqrt (9 m^2) = 3 m", ExactQuantity.value exSqrt = Rational.fromInt 3);
      check ("ExactQuantity 0 degC = 32 degF",
        ExactQuantity.pointValue exF0 = Rational.fromInt 32);

      Expect.raises ("ExactQuantity.to deg -> rad fails", isUnitErr UnitError.NonExactConversion,
        fn () => ignore (ExactQuantity.to (exDeg, SiUnits.radian)));
      Expect.raises ("ExactQuantity.to Da -> kg fails", isUnitErr UnitError.NonExactConversion,
        fn () => ignore (ExactQuantity.to (ExactQuantity.make (Rational.one, SiUnits.dalton),
                                            SiUnits.kilogram)));
      Expect.raises ("ExactQuantity.sin fails", isUnitErr UnitError.NonExactConversion,
        fn () => ignore (ExactQuantity.sin exDeg));
      Expect.raises ("ExactQuantity.sqrt 2 fails", isUnitErr UnitError.NonExactConversion,
        fn () => ignore (ExactQuantity.sqrt (ExactQuantity.make (Rational.fromInt 2,
                                                                 Unit.pow (SiUnits.meter, 2)))))
    end

  (* ---- UncertainQuantity ---- *)

  fun testUncertain () =
    let
      val x = UncertainQuantity.fromValUnc {
        value = 1.7, stdUnc = 0.25, unit = SiUnits.meter, tag = SOME "x"
      }
      val diffSelf = UncertainQuantity.sub (x, x)
      val ratioSelf = UncertainQuantity.divOp (x, x)

      (* Correlated 2x2 with rho = 0.5 *)
      val corrVec = UncertainQuantity.fromCorrelated {
        means = Vector.fromList [10.0, 20.0],
        covMatrix = Vector.fromList [
          Vector.fromList [4.0, 3.0],
          Vector.fromList [3.0, 9.0]
        ],
        units = Vector.fromList [SiUnits.meter, SiUnits.meter],
        tags = Vector.fromList [SOME "a", SOME "b"]
      }
      val a = Vector.sub (corrVec, 0)
      val b = Vector.sub (corrVec, 1)
      val sumAB = UncertainQuantity.add (a, b)
      val subAB = UncertainQuantity.sub (a, b)

      (* Zero-variance + rank-deficient rho = +1 and rho = -1 *)
      val zeroVarVec = UncertainQuantity.fromCorrelated {
        means = Vector.fromList [5.0, 7.0],
        covMatrix = Vector.fromList [
          Vector.fromList [4.0, 0.0],
          Vector.fromList [0.0, 0.0]
        ],
        units = Vector.fromList [SiUnits.meter, SiUnits.meter],
        tags = Vector.fromList [NONE, NONE]
      }
      val rankDefVec = UncertainQuantity.fromCorrelated {
        means = Vector.fromList [2.0, 4.0],
        covMatrix = Vector.fromList [
          Vector.fromList [1.0, ~2.0],
          Vector.fromList [~2.0, 4.0]
        ],
        units = Vector.fromList [SiUnits.meter, SiUnits.meter],
        tags = Vector.fromList [SOME "u", SOME "v"]
      }
      val u0 = Vector.sub (rankDefVec, 0)
      val v0 = Vector.sub (rankDefVec, 1)
      val linDep = UncertainQuantity.add (UncertainQuantity.scale (2.0, u0), v0)

      (* Empirical conversion factor propagation: Da -> kg *)
      val oneDa = UncertainQuantity.exact (1.0, SiUnits.dalton)
      val inKg = UncertainQuantity.to (oneDa, SiUnits.kilogram)
      val inDaAgain = UncertainQuantity.to (oneDa, SiUnits.dalton)

      (* Formatting *)
      val qFmt = UncertainQuantity.fromValUnc {
        value = 1.234, stdUnc = 0.056, unit = SiUnits.meter, tag = NONE
      }
      val parenStr = UncertainQuantity.formatParen {uncDigits = 2} qFmt
      val pmStr = UncertainQuantity.formatPlusMinus {ascii = true, sigDigits = 4} qFmt

      (* Affine points *)
      val pt = UncertainQuantity.point {
        value = 20.0, stdUnc = 0.5, unit = SiUnits.degC, tag = SOME "T"
      }
      val ptF = UncertainQuantity.pointTo (pt, SiUnits.degF)
      val ptZeroDiff = UncertainQuantity.pointSub (pt, pt)
    in
      check ("x - x stdUnc = 0", Real.== (UncertainQuantity.stdUnc diffSelf, 0.0));
      check ("x / x value = 1, stdUnc = 0",
        approx (1e~15, UncertainQuantity.value ratioSelf, 1.0)
        andalso Real.== (UncertainQuantity.stdUnc ratioSelf, 0.0));
      check ("corr(a, b) = 0.5",
        approx (1e~12, Option.valOf (UncertainQuantity.correlation (a, b)), 0.5));
      check ("var(a + b) = 4 + 9 + 2*3 = 19",
        approx (1e~12, UncertainQuantity.variance sumAB, 19.0));
      check ("var(a - b) = 4 + 9 - 2*3 = 7",
        approx (1e~12, UncertainQuantity.variance subAB, 7.0));
      check ("zero variance row",
        approx (1e~12, UncertainQuantity.stdUnc (Vector.sub (zeroVarVec, 0)), 2.0)
        andalso Real.== (UncertainQuantity.stdUnc (Vector.sub (zeroVarVec, 1)), 0.0));
      check ("rank-deficient rho = -1 correlation",
        approx (1e~12, Option.valOf (UncertainQuantity.correlation (u0, v0)), ~1.0));
      check ("rank-deficient 2u + v has 0 uncertainty",
        approx (1e~12, UncertainQuantity.stdUnc linDep, 0.0));

      Expect.raises ("fromCorrelated rejects negative eigenvalue",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UncertainQuantity.fromCorrelated {
          means = Vector.fromList [0.0, 0.0],
          covMatrix = Vector.fromList [
            Vector.fromList [1.0, 2.0],
            Vector.fromList [2.0, 1.0]
          ],
          units = Vector.fromList [SiUnits.meter, SiUnits.meter],
          tags = Vector.fromList [NONE, NONE]
        }));
      Expect.raises ("fromCorrelated rejects indefinite off-diagonal",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UncertainQuantity.fromCorrelated {
          means = Vector.fromList [0.0, 0.0],
          covMatrix = Vector.fromList [
            Vector.fromList [0.0, 1.0],
            Vector.fromList [1.0, 0.0]
          ],
          units = Vector.fromList [SiUnits.meter, SiUnits.meter],
          tags = Vector.fromList [NONE, NONE]
        }));

      check ("1 Da -> kg propagates m_u unc",
        approxRel (1e~6, 0.0, UncertainQuantity.stdUnc inKg, 5.2e~37));
      check ("1 Da -> Da adds zero unc",
        Real.== (UncertainQuantity.stdUnc inDaAgain, 0.0));
      check ("formatParen 1.234(56) m", parenStr = "1.234(56) m");
      check ("formatPlusMinus contains +/-", String.isSubstring "+/-" pmStr);
      check ("pointTo degF unc = 0.9",
        approx (1e~12, UncertainQuantity.pointValue ptF, 68.0)
        andalso approx (1e~12, UncertainQuantity.pointStdUnc ptF, 0.9));
      check ("pointSub (pt, pt) unc = 0",
        Real.== (UncertainQuantity.stdUnc ptZeroDiff, 0.0))
    end

  (* ---- QuantityVec ---- *)

  fun testQuantityVec () =
    let
      val v1 = QuantityVec.fromList ([1.0e16, 1.0, ~1.0e16], SiUnits.meter)
      val s1 = QuantityVec.sum v1
      val vBig = QuantityVec.fromList ([3.0e200, 4.0e200], SiUnits.meter)
      val nBig = QuantityVec.norm2 vBig
      val qv = QuantityVec.fromQuantities [
        Quantity.make (1.0, SiUnits.meter),
        Quantity.make (50.0, SiUnits.centimeter),
        Quantity.make (0.001, SiUnits.kilometer)
      ]
      val qvSum = QuantityVec.sum qv
      val qvMean = QuantityVec.mean qv
      val vA = QuantityVec.fromList ([1.0, 2.0, 3.0], SiUnits.newton)
      val vB = QuantityVec.fromList ([4.0, 5.0, 6.0], SiUnits.meter)
      val dotQ = QuantityVec.dot (vA, vB)
      val tightLim : UnitLimits.t = {
        maxInputBytes = 4096,
        maxTokens = 256,
        maxDepth = 16,
        maxTerms = 16,
        maxExponentNum = 16,
        maxExponentDen = 16,
        maxFactorBits = 512,
        maxRegistryUnits = 512,
        maxDefinitionLines = 256,
        maxPiVars = 16,
        maxVecLen = 2
      }
    in
      check ("Neumaier sum cancels 1e16", approx (1e~12, Quantity.value s1, 1.0));
      check ("norm2 overflow-safe", approxRel (1e~12, 0.0, Quantity.value nBig, 5.0e200));
      check ("fromQuantities converts to element 0 unit",
        approx (1e~12, Quantity.value qvSum, 2.5)
        andalso Unit.sameUnit (QuantityVec.unit qv, SiUnits.meter));
      check ("mean qv", approx (1e~12, Quantity.value qvMean, 2.5 / 3.0));
      check ("dot N * m = 32", approx (1e~12, Quantity.value dotQ, 32.0));
      Expect.raises ("fromQuantities rejects empty", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (QuantityVec.fromQuantities []));
      Expect.raises ("fromVectorWith enforces maxVecLen", isUnitErr UnitError.LimitExceeded,
        fn () => ignore (QuantityVec.fromVectorWith tightLim (
          RealVector.fromList [1.0, 2.0, 3.0], SiUnits.meter)))
    end

  (* ---- SiUnits & Calendar Bridges ---- *)

  fun testSiUnits () =
    let
      val dur = DateTime.durationFromNanos (IntInf.fromLarge 1500000000)
      val exSec = SiUnits.fromDuration dur
      val backDur = SiUnits.toDurationExact exSec
      val realSec = SiUnits.fromDurationReal dur
      val backDurReal = SiUnits.toDuration realSec
      val minQ = Quantity.make (2.5, SiUnits.minute)
      val durMin = SiUnits.toDuration minQ
    in
      check ("fromDuration exact 3/2 s",
        ExactQuantity.value exSec = Rational.make (3, 2));
      check ("toDurationExact round-trip",
        DateTime.compareDuration (dur, backDur) = EQUAL);
      check ("toDuration round-trip",
        DateTime.compareDuration (dur, backDurReal) = EQUAL);
      check ("toDuration 2.5 min = 150 s",
        DateTime.durationToTotalNanos durMin = IntInf.fromLarge 150000000000);
      check ("1 KiB = 1024 B",
        approx (1e~12, Quantity.valueIn (Quantity.make (1.0, SiUnits.kibibyte), SiUnits.byte), 1024.0));
      check ("1 gal_us -> in^3 = 231",
        approx (1e~9,
          Quantity.valueIn (Quantity.make (1.0, SiUnits.gallonUs), Unit.pow (SiUnits.inch, 3)),
          231.0))
    end

  (* ---- PhysConst & CODATA 2022 Identities ---- *)

  fun checkWithinUnc (name : string, diff : UncertainQuantity.t, sigmaLimit : real) : unit =
    let
      val v = Real.abs (UncertainQuantity.value diff)
      val u = UncertainQuantity.stdUnc diff
      val tol = sigmaLimit * u + 1e~14 * Real.max (1.0, v)
    in
      check (name ^ " within " ^ Real.toString sigmaLimit ^ " sigma",
        Real.isFinite v andalso Real.isFinite u andalso v <= tol)
    end

  fun testPhysConst () =
    let
      val cnt = PhysConst.count ()
      val allEntries = PhysConst.all ()
      val _ = List.app (fn e =>
        (ignore (PhysConst.asQuantity e); ignore (PhysConst.asUncertain e))) allEntries

      val two = 2.0
      val piQ = UncertainQuantity.exact (Math.pi, Unit.dimensionless)
      val oneQ = UncertainQuantity.exact (1.0, Unit.dimensionless)

      (* CODATA identities *)
      (* 1. R = N_A * k_B (exact) *)
      val diffR = UncertainQuantity.sub (
        PhysConst.gasConstantR,
        UncertainQuantity.mul (PhysConst.nA, PhysConst.kB))

      (* 2. F = N_A * e (exact) *)
      val diffF = UncertainQuantity.sub (
        PhysConst.faraday,
        UncertainQuantity.mul (PhysConst.nA, PhysConst.eCharge))

      (* 3. sigma = pi^2 * k_B^4 / (60 * hbar^3 * c^2) (exact) *)
      val numSigma = UncertainQuantity.mul (
        UncertainQuantity.pow (piQ, 2),
        UncertainQuantity.pow (PhysConst.kB, 4))
      val denSigma = UncertainQuantity.scale (60.0,
        UncertainQuantity.mul (
          UncertainQuantity.pow (PhysConst.hbar, 3),
          UncertainQuantity.pow (PhysConst.c, 2)))
      val calcSigma = UncertainQuantity.divOp (numSigma, denSigma)
      val diffSigma = UncertainQuantity.sub (PhysConst.stefanBoltzmann, calcSigma)

      (* 4. eps0 * mu0 * c^2 = 1 *)
      val prodEpsMuC2 = UncertainQuantity.mul (
        UncertainQuantity.mul (PhysConst.eps0, PhysConst.mu0),
        UncertainQuantity.pow (PhysConst.c, 2))
      val diffEpsMuC2 = UncertainQuantity.sub (prodEpsMuC2, oneQ)

      (* 5. mu0 = 2 * alpha * h / (c * e^2) *)
      val calcMu0 = UncertainQuantity.divOp (
        UncertainQuantity.scale (two, UncertainQuantity.mul (PhysConst.alpha, PhysConst.h)),
        UncertainQuantity.mul (PhysConst.c, UncertainQuantity.pow (PhysConst.eCharge, 2)))
      val diffMu0 = UncertainQuantity.sub (PhysConst.mu0, calcMu0)

      (* 6. R_inf = alpha^2 * m_e * c / (2 * h) *)
      val calcRinf = UncertainQuantity.divOp (
        UncertainQuantity.mul (
          UncertainQuantity.pow (PhysConst.alpha, 2),
          UncertainQuantity.mul (PhysConst.mElectron, PhysConst.c)),
        UncertainQuantity.scale (two, PhysConst.h))
      val diffRinf = UncertainQuantity.sub (PhysConst.rydberg, calcRinf)

      (* 7. a_0 = alpha / (4 * pi * R_inf) *)
      val calcA0 = UncertainQuantity.divOp (
        PhysConst.alpha,
        UncertainQuantity.scale (4.0, UncertainQuantity.mul (piQ, PhysConst.rydberg)))
      val diffA0 = UncertainQuantity.sub (PhysConst.bohrRadius, calcA0)

      (* 8. E_h = 2 * R_inf * h * c *)
      val calcEh = UncertainQuantity.scale (two,
        UncertainQuantity.mul (PhysConst.rydberg,
          UncertainQuantity.mul (PhysConst.h, PhysConst.c)))
      val diffEh = UncertainQuantity.sub (PhysConst.hartreeEnergy, calcEh)

      (* 9. mu_B = e * hbar / (2 * m_e) *)
      val calcMuB = UncertainQuantity.divOp (
        UncertainQuantity.mul (PhysConst.eCharge, PhysConst.hbar),
        UncertainQuantity.scale (two, PhysConst.mElectron))
      val diffMuB = UncertainQuantity.sub (PhysConst.bohrMagneton, calcMuB)

      (* 10. mu_N = e * hbar / (2 * m_p) *)
      val calcMuN = UncertainQuantity.divOp (
        UncertainQuantity.mul (PhysConst.eCharge, PhysConst.hbar),
        UncertainQuantity.scale (two, PhysConst.mProton))
      val diffMuN = UncertainQuantity.sub (PhysConst.nuclearMagneton, calcMuN)

      (* 11. Exact lookup & asExactOpt *)
      val cEntry = Option.valOf (PhysConst.lookup "speed_of_light_in_vacuum")
      val hbarEntry = Option.valOf (PhysConst.lookup "hbar")
      val alphaEntry = Option.valOf (PhysConst.lookup "alpha")
    in
      check ("CODATA count >= 354", cnt >= 354);
      check ("CODATA 2022 alpha central value",
        approxRel (1e~12, 0.0, UncertainQuantity.value PhysConst.alpha, 7.2973525643e~3));
      check ("CODATA 2022 m_e central value",
        approxRel (1e~12, 0.0, UncertainQuantity.value PhysConst.mElectron, 9.1093837139e~31));
      check ("c asExactOpt = SOME", Option.isSome (PhysConst.asExactOpt cEntry));
      check ("hbar asExactOpt = NONE (pi^-1)", not (Option.isSome (PhysConst.asExactOpt hbarEntry)));
      check ("alpha asExactOpt = NONE (measured)", not (Option.isSome (PhysConst.asExactOpt alphaEntry)));
      check ("search('electron mass') non-empty",
        List.length (PhysConst.search "electron mass") >= 3);

      check ("R = N_A * k_B exact",
        approxRel (1e~15, 0.0, UncertainQuantity.value diffR, 0.0)
        andalso Real.== (UncertainQuantity.stdUnc diffR, 0.0));
      check ("F = N_A * e exact",
        approxRel (1e~15, 0.0, UncertainQuantity.value diffF, 0.0)
        andalso Real.== (UncertainQuantity.stdUnc diffF, 0.0));
      check ("sigma identity exact",
        approx (1e~22, UncertainQuantity.value diffSigma, 0.0));
      checkWithinUnc ("eps0 * mu0 * c^2 = 1", diffEpsMuC2, 2.0);
      checkWithinUnc ("mu0 = 2*alpha*h/(c*e^2)", diffMu0, 2.0);
      checkWithinUnc ("R_inf = alpha^2*m_e*c/(2*h)", diffRinf, 2.0);
      checkWithinUnc ("a_0 = alpha/(4*pi*R_inf)", diffA0, 2.0);
      checkWithinUnc ("E_h = 2*R_inf*h*c", diffEh, 2.0);
      checkWithinUnc ("mu_B = e*hbar/(2*m_e)", diffMuB, 2.0);
      checkWithinUnc ("mu_N = e*hbar/(2*m_p)", diffMuN, 2.0)
    end

  (* ---- Audit Regression Tests ---- *)

  fun testAuditRegressions () =
    let
      (* Quantity & ExactQuantity log-scale guards & exact division *)
      val pDbm = Quantity.make (30.0, SiUnits.dBm)
      val pZeroDbm = Quantity.make (0.0, SiUnits.dBm)
      val pZeroW = Quantity.make (0.0, SiUnits.watt)
      val ph7 = Quantity.make (7.0, SiUnits.pH)
      val u49in = Unit.derived {
        name = "49in", symbol = "49in",
        factor = Unit.factorMul (Unit.factor SiUnits.inch, Unit.factorFromInt 49),
        dim = Dimension.length
      }
      val q49To1 = Quantity.to (Quantity.make (49.0, SiUnits.inch), u49in)
      val exDbm = ExactQuantity.make (Rational.fromInt 30, SiUnits.dBm)
      val hugeIntRat = Rational.fromIntInf (IntInf.pow (10, 30))

      (* UncertainQuantity small-scale covariance, spectroscopy FD, extreme scales, formatParen *)
      val corrSmall = UncertainQuantity.fromCorrelated {
        means = Vector.fromList [1.0e~6, 2.0e~6],
        covMatrix = Vector.fromList [
          Vector.fromList [1.0e~16, 5.0e~17],
          Vector.fromList [5.0e~17, 1.0e~16]
        ],
        units = Vector.fromList [SiUnits.meter, SiUnits.meter],
        tags = Vector.fromList [SOME "a", SOME "b"]
      }
      val ca = Vector.sub (corrSmall, 0)
      val cb = Vector.sub (corrSmall, 1)
      val lam = UncertainQuantity.fromValUnc {
        value = 500.0e~9, stdUnc = 1.0e~9, unit = SiUnits.meter, tag = SOME "lambda"
      }
      val nu = UncertainQuantity.toWith
        (UnitConvert.withContext (UnitRegistry.spectroscopy ()))
        (lam, SiUnits.hertz)
      val tinyU = UncertainQuantity.fromValUnc {
        value = 1.0e~198, stdUnc = 1.0e~200, unit = SiUnits.meter, tag = SOME "tiny"
      }
      val hugeU = UncertainQuantity.fromValUnc {
        value = 1.0e202, stdUnc = 1.0e200, unit = SiUnits.meter, tag = SOME "huge"
      }
      val exactTiny = UncertainQuantity.exact (1.0e~200, SiUnits.meter)
      val invExactTiny = UncertainQuantity.inv exactTiny
      val divExactTiny = UncertainQuantity.divOp (UncertainQuantity.exact (2.0, SiUnits.meter), exactTiny)
      val qWideUnc = UncertainQuantity.fromValUnc {
        value = 1.0, stdUnc = 560.0, unit = SiUnits.meter, tag = NONE
      }
      val qNegExp = UncertainQuantity.fromValUnc {
        value = 1.234e~6, stdUnc = 5.6e~8, unit = SiUnits.meter, tag = NONE
      }
      val qSubnorm = UncertainQuantity.fromValUnc {
        value = 1.5e~314, stdUnc = 2.0e~315, unit = SiUnits.meter, tag = NONE
      }
      val subnormStr = UncertainQuantity.formatParen {uncDigits = 2} qSubnorm

      (* QuantityVec overflow-safe slice, toCompact, mean *)
      val vSmall = QuantityVec.fromList ([1.0, 2.0, 3.0], SiUnits.meter)
      val vBig = QuantityVec.fromList ([1.0e308, 1.0e308], SiUnits.meter)
      val vBigCompact = QuantityVec.toCompact {binary = false} vBig
      val vBigMean = QuantityVec.mean vBig
    in
      (* Quantity log-scale guards *)
      Expect.raises ("Quantity.add rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.add (pDbm, pDbm)));
      Expect.raises ("Quantity.sub rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.sub (pDbm, pDbm)));
      Expect.raises ("Quantity.scale rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.scale (2.0, pDbm)));
      Expect.raises ("Quantity.neg rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.neg pDbm));
      Expect.raises ("Quantity.abs rejects pH", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.abs ph7));
      Expect.raises ("Quantity.atan2 rejects pH", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.atan2 (ph7, ph7)));
      Expect.raises ("Quantity.decompose rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.decompose (pDbm, [SiUnits.dBm])));
      Expect.raises ("Quantity.compose rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (Quantity.compose ([pDbm], SiUnits.dBm)));
      check ("Quantity.equal 0 dBm vs 0 W is false without raising",
        not (Quantity.equal (pZeroDbm, pZeroW)));
      check ("Quantity.to exact division 49 in -> 49in = 1.0",
        Real.== (Quantity.value q49To1, 1.0));

      (* ExactQuantity *)
      Expect.raises ("ExactQuantity.add rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (ExactQuantity.add (exDbm, exDbm)));
      Expect.raises ("ExactQuantity.sub rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (ExactQuantity.sub (exDbm, exDbm)));
      Expect.raises ("ExactQuantity.powRat huge int raises LimitExceeded",
        isUnitErr UnitError.LimitExceeded,
        fn () => ignore (ExactQuantity.powRat (ExactQuantity.make (Rational.fromInt 2, SiUnits.meter), hugeIntRat)));

      (* UncertainQuantity *)
      check ("fromCorrelated small variance preserved",
        approxRel (1.0e~12, 0.0, UncertainQuantity.stdUnc ca, 1.0e~8)
        andalso approxRel (1.0e~12, 0.0, UncertainQuantity.stdUnc cb, 1.0e~8)
        andalso (case UncertainQuantity.correlation (ca, cb) of
                   SOME r => approxRel (1.0e~12, 0.0, r, 0.5)
                 | NONE => false));
      Expect.raises ("fromCorrelated rejects small-scale asymmetric covariance",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UncertainQuantity.fromCorrelated {
          means = Vector.fromList [0.0, 0.0],
          covMatrix = Vector.fromList [
            Vector.fromList [1.0e~16, 2.0e~17],
            Vector.fromList [3.0e~17, 1.0e~16]
          ],
          units = Vector.fromList [SiUnits.meter, SiUnits.meter],
          tags = Vector.fromList [NONE, NONE]
        }));
      check ("toWith spectroscopy optical wavelength uncertainty",
        approxRel (1.0e~9, 0.0, UncertainQuantity.value nu, 5.99584916e14)
        andalso approxRel (1.0e~5, 0.0, UncertainQuantity.stdUnc nu, 1.199169832e12));
      check ("correlation tiny stdUnc = 1.0",
        case UncertainQuantity.correlation (tinyU, UncertainQuantity.scale (3.0, tinyU)) of
          SOME r => approxRel (1.0e~12, 0.0, r, 1.0)
        | NONE => false);
      check ("correlation huge stdUnc = 1.0",
        case UncertainQuantity.correlation (hugeU, UncertainQuantity.scale (2.0, hugeU)) of
          SOME r => approxRel (1.0e~12, 0.0, r, 1.0)
        | NONE => false);
      Expect.raises ("UncertainQuantity.powRat huge int raises LimitExceeded",
        isUnitErr UnitError.LimitExceeded,
        fn () => ignore (UncertainQuantity.powRat (UncertainQuantity.exact (2.0, SiUnits.meter), hugeIntRat)));
      check ("inv exact 1e-200 no overflow",
        approxRel (1.0e~12, 0.0, UncertainQuantity.value invExactTiny, 1.0e200)
        andalso Real.== (UncertainQuantity.stdUnc invExactTiny, 0.0));
      check ("divOp exact 2 / 1e-200 no overflow",
        approxRel (1.0e~12, 0.0, UncertainQuantity.value divExactTiny, 2.0e200)
        andalso Real.== (UncertainQuantity.stdUnc divExactTiny, 0.0));
      check ("formatParen wide unc uses scaleExp = max(expV, expU)",
        UncertainQuantity.formatParen {uncDigits = 2} qWideUnc = "0.0(56)e2 m");
      check ("formatParen negative exp uses ASCII minus",
        UncertainQuantity.formatParen {uncDigits = 2} qNegExp = "1.234(56)e-6 m");
      check ("formatParen subnormal finite string",
        String.isSubstring "e-314" subnormStr);

      (* QuantityVec *)
      Expect.raises ("QuantityVec.slice start+len overflow raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (QuantityVec.slice (vSmall, Option.getOpt (Int.maxInt, 1073741823), 1)));
      check ("QuantityVec.toCompact 1e308 finite",
        Real.isFinite (Quantity.value (QuantityVec.sub (vBigCompact, 0)))
        andalso approxRel (1.0e~12, 0.0, Quantity.value (QuantityVec.sub (vBigCompact, 0)), 1.0e278));
      check ("QuantityVec.mean 1e308 no overflow",
        approxRel (1.0e~12, 0.0, Quantity.value vBigMean, 1.0e308))
    end

  val suite = Test.describe "units/quantity" [
    Test.it "Quantity & ExactQuantity" testQuantity,
    Test.it "UncertainQuantity" testUncertain,
    Test.it "QuantityVec" testQuantityVec,
    Test.it "SiUnits & Calendar" testSiUnits,
    Test.it "PhysConst & CODATA 2022" testPhysConst,
    Test.it "Audit regressions" testAuditRegressions
  ]
end

structure UnitsQuantityTestsMain =
  Main (struct val name = "units/quantity" val tests = UnitsQuantityTests.suite end)
val () = UnitsQuantityTestsMain.main ()
