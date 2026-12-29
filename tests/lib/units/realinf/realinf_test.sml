(* libraries: test/unit units/realinf units rational math/realinf *)
(* Unit tests for W5b (`lib/units/realinf`): `UnitBall` certified
   arbitrary-precision ball and demand-driven `RealInf.t` physical quantities. *)
structure UnitsRealInfTests =
struct
  val check = Expect.that

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  fun testCertifiedDegRad () =
    let
      val prec = 256
      val deg180 = UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 180, SiUnits.degree))
      val inRad = UnitBall.to {prec = prec} (deg180, SiUnits.radian)
      val pi256 = RealConst.pi prec
      val backToDeg = UnitBall.to {prec = prec} (inRad, SiUnits.degree)
      val sin30 = UnitBall.sin {prec = prec}
        (UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 30, SiUnits.degree)))
      val halfBall = RealBall.fromRational prec (Rational.make (1, 2))
      val cos60 = UnitBall.cos {prec = prec}
        (UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 60, SiUnits.degree)))
      val deg360 = UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 360, SiUnits.degree))
      val inTurn = UnitBall.to {prec = prec} (deg360, SiUnits.turn)
      val fPi = UnitBall.evalFactor {prec = prec} (Unit.factor SiUnits.degree)
      val expectedDegFactor = RealBall.divide prec (pi256, RealBall.fromInt 180)
    in
      check ("180 deg -> rad overlaps pi at 256 bits",
        RealBall.overlaps (UnitBall.ball inRad, pi256));
      check ("180 deg -> rad relAccuracyBits >= 250",
        RealBall.relAccuracyBits (UnitBall.ball inRad) >= 250);
      check ("180 deg -> rad -> deg contains 180",
        RealBall.containsInt (UnitBall.ball backToDeg, 180));
      check ("360 deg -> 1 turn exact",
        RealBall.containsInt (UnitBall.ball inTurn, 1)
        andalso RealBall.isExact (UnitBall.ball inTurn));
      check ("sin(30 deg) contains 1/2",
        RealBall.contains (UnitBall.ball sin30, halfBall));
      check ("cos(60 deg) contains 1/2",
        RealBall.contains (UnitBall.ball cos60, halfBall));
      check ("evalFactor deg overlaps pi/180",
        RealBall.overlaps (fPi, expectedDegFactor))
    end

  fun testCodataAndUncertain () =
    let
      val prec = 256
      val cEntry = Option.valOf (PhysConst.lookup "speed_of_light_in_vacuum")
      val hEntry = Option.valOf (PhysConst.lookup "planck_constant")
      val hbarEntry = Option.valOf (PhysConst.lookup "reduced_planck_constant")
      val alphaEntry = Option.valOf (PhysConst.lookup "fine_structure_constant")
      val gEntry = Option.valOf (PhysConst.lookup "newtonian_constant_of_gravitation")

      val cBall = UnitBall.fromCodata {prec = prec, k = 1.0} cEntry
      val hBall = UnitBall.fromCodata {prec = prec, k = 1.0} hEntry
      val hbarBall = UnitBall.fromCodata {prec = prec, k = 1.0} hbarEntry
      val twoPi = UnitBall.make (RealBall.mul prec (RealBall.fromInt 2, RealConst.pi prec),
                                 Unit.dimensionless)
      val hFromHbar = UnitBall.mul {prec = prec} (hbarBall, twoPi)

      val alpha1 = UnitBall.fromCodata {prec = 64, k = 1.0} alphaEntry
      val alpha2 = UnitBall.fromCodata {prec = 64, k = 2.0} alphaEntry
      val gBall = UnitBall.fromCodata {prec = 64, k = 1.0} gEntry

      val uq = UncertainQuantity.fromValUnc {
        value = 10.0,
        stdUnc = 0.25,
        unit = SiUnits.meter,
        tag = SOME "L"
      }
      val uqBall1 = UnitBall.fromUncertain {prec = 64, k = 1.0} uq
      val uqBall3 = UnitBall.fromUncertain {prec = 64, k = 3.0} uq
      val qLin = UnitBall.fromQuantity (Quantity.make (2500.0, SiUnits.gram))
      val qBase = UnitBall.toBase {prec = 64} (UnitRegistry.default, qLin)
      val qExact = UnitBall.fromExact {prec = 128}
        (ExactQuantity.make (Rational.make (5, 2), SiUnits.kilometer))
    in
      check ("CODATA c exact",
        RealBall.isExact (UnitBall.ball cBall)
        andalso RealBall.containsInt (UnitBall.ball cBall, 299792458));
      check ("CODATA hbar * 2*pi overlaps h at 256 bits",
        RealBall.overlaps (UnitBall.ball hFromHbar, UnitBall.ball hBall)
        andalso RealBall.relAccuracyBits (UnitBall.ball hbarBall) >= 250);
      check ("CODATA alpha 2-sigma encloses 1-sigma",
        RealBall.contains (UnitBall.ball alpha2, UnitBall.ball alpha1));
      check ("CODATA G radius >= stdUnc",
        Mag.compare (UnitBall.rad gBall, Mag.fromReal (#stdUnc gEntry)) <> LESS);
      check ("fromUncertain k=3 encloses k=1 and 10 +/- 0.75",
        RealBall.contains (UnitBall.ball uqBall3, UnitBall.ball uqBall1)
        andalso RealBall.contains (UnitBall.ball uqBall3,
          RealBall.fromRational 64 (Rational.make (1075, 100))));
      check ("toBase 2500 g -> 2.5 kg",
        Unit.sameUnit (UnitBall.unit qBase, SiUnits.kilogram)
        andalso RealBall.contains (UnitBall.ball qBase,
          RealBall.fromRational 64 (Rational.make (5, 2))));
      check ("fromExact 5/2 km -> 2500 m",
        RealBall.containsInt (UnitBall.ball (UnitBall.to {prec = 128} (qExact, SiUnits.meter)), 2500))
    end

  fun testArithmeticAndTriComparisons () =
    let
      val prec = 128
      val a = UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 1, SiUnits.kilometer))
      val b = UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 500, SiUnits.meter))
      val c = UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 1000, SiUnits.meter))
      val sum = UnitBall.add {prec = prec} (a, b)
      val diff = UnitBall.sub {prec = prec} (a, b)
      val area = UnitBall.mul {prec = prec} (b, UnitBall.fromExact {prec = prec}
        (ExactQuantity.make (Rational.fromInt 2, SiUnits.meter)))
      val ratio = UnitBall.divOp {prec = prec} (a, b)
      val sq = UnitBall.pow {prec = prec} (UnitBall.fromExact {prec = prec}
        (ExactQuantity.make (Rational.fromInt 3, SiUnits.meter)), 2)
      val root = UnitBall.sqrt {prec = prec} sq
      val negA = UnitBall.neg a
      val absNegA = UnitBall.abs negA

      val expOne = UnitBall.exp {prec = prec} (UnitBall.make (RealBall.one, Unit.dimensionless))
      val lnExp = UnitBall.ln {prec = prec} expOne

      val overlap1 = UnitBall.fromMidRad {
        mid = BigFloat.fromInt 10, rad = Mag.fromReal 0.5, unit = SiUnits.meter
      }
      val overlap2 = UnitBall.fromMidRad {
        mid = BigFloat.fromInt 1001, rad = Mag.fromReal 100.0, unit = SiUnits.centimeter
      }
    in
      check ("1 km + 500 m = 1.5 km",
        RealBall.contains (UnitBall.ball sum, RealBall.fromRational prec (Rational.make (3, 2)))
        andalso Unit.sameUnit (UnitBall.unit sum, SiUnits.kilometer));
      check ("1 km - 500 m = 0.5 km",
        RealBall.contains (UnitBall.ball diff, RealBall.fromRational prec (Rational.make (1, 2))));
      check ("500 m * 2 m = 1000 m^2",
        RealBall.containsInt (UnitBall.ball area, 1000)
        andalso Dimension.equal (UnitBall.dimension area, Dimension.area));
      check ("1 km / 500 m has unit km/m and converts to 2",
        RealBall.containsInt (UnitBall.ball (UnitBall.to {prec = prec} (ratio, Unit.dimensionless)), 2));
      check ("sqrt(9 m^2) = 3 m",
        RealBall.containsInt (UnitBall.ball root, 3)
        andalso Dimension.equal (UnitBall.dimension root, Dimension.length));
      check ("abs(neg(1 km)) = 1 km",
        RealBall.containsInt (UnitBall.ball absNegA, 1)
        andalso RealBall.isNegative (UnitBall.ball negA));
      check ("ln(exp(1)) contains 1",
        RealBall.containsInt (UnitBall.ball lnExp, 1));
      check ("500 m < 1 km is SurelyTrue",
        UnitBall.lt {prec = prec} (b, a) = RealBall.SurelyTrue);
      check ("1 km < 500 m is SurelyFalse",
        UnitBall.lt {prec = prec} (a, b) = RealBall.SurelyFalse);
      check ("1 km < 1000 m is SurelyFalse",
        UnitBall.lt {prec = prec} (a, c) = RealBall.SurelyFalse);
      check ("overlapping balls give Unknown",
        UnitBall.lt {prec = prec} (overlap1, overlap2) = RealBall.Unknown)
    end

  fun testRealInfSymbolic () =
    let
      val prec = 256
      val qDeg = UnitBall.makeRealInf (RealInf.fromInt 180, SiUnits.degree)
      val qRad = UnitBall.realInfTo (qDeg, SiUnits.radian)
      val qTurn = UnitBall.realInfTo (qDeg, SiUnits.turn)
      val qBall = UnitBall.realInfToBall {prec = prec} qRad
      val turnBall = UnitBall.realInfToBall {prec = prec} qTurn
      val pi256 = RealConst.pi prec

      val measuredUnit = Unit.derived {
        name = "measured_len",
        symbol = "mlen",
        factor = Unit.factorMeasured (1.234, 0.005),
        dim = Dimension.length
      }
      val qM = UnitBall.makeRealInf (RealInf.fromInt 1, SiUnits.meter)
    in
      check ("realInfUnit preserved",
        Unit.sameUnit (UnitBall.realInfUnit qRad, SiUnits.radian));
      check ("180 deg -> realInf pi rad overlaps RealConst.pi at 256 bits",
        RealBall.overlaps (UnitBall.ball qBall, pi256)
        andalso RealBall.relAccuracyBits (UnitBall.ball qBall) >= 250);
      check ("180 deg -> realInf 1/2 turn is exact 1/2",
        RealBall.contains (UnitBall.ball turnBall, RealBall.fromRational prec (Rational.make (1, 2)))
        andalso RealInf.toRationalExact (UnitBall.realInfValue qTurn) = SOME (Rational.make (1, 2)));
      Expect.raises ("realInfTo rejects MeasuredFactor with stdUnc > 0",
        isUnitErr UnitError.NonExactConversion,
        fn () => ignore (UnitBall.realInfTo (qM, measuredUnit)))
    end

  fun testAffinePointsAndFormatting () =
    let
      val prec = 256
      val p0 = UnitBall.point (RealBall.zero, SiUnits.degC)
      val pF = UnitBall.pointTo {prec = prec} (p0, SiUnits.degF)
      val pK = UnitBall.pointTo {prec = prec} (p0, SiUnits.kelvin)
      val p100C = UnitBall.point (RealBall.fromInt 100, SiUnits.degC)
      val p373K = UnitBall.pointTo {prec = prec} (p100C, SiUnits.kelvin)
      val pShifted = UnitBall.pointAdd {prec = prec}
        (p0, UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 18, SiUnits.deltaDegF)))
      val delta = UnitBall.pointSub {prec = prec} (p100C, p0)

      val negAffReg = UnitRegistry.loadDefinitions {
        sourceName = NONE,
        text = "custom_neg_k = K - 10.0"
      } UnitRegistry.default
      val negAffU = Option.valOf (UnitRegistry.lookup (negAffReg, "custom_neg_k"))
      val pNeg = UnitBall.point (RealBall.fromInt 15, negAffU)
      val pNegInK = UnitBall.pointTo {prec = 64} (pNeg, SiUnits.kelvin)

      val qFmt = UnitBall.fromMidRad {
        mid = BigFloat.fromRational (64, BigFloat.ToNearestEven, Rational.make (314159, 100000)),
        rad = Mag.fromReal 1e~4,
        unit = SiUnits.meter
      }
      val sBall = UnitBall.formatBall {mode = RealBall.FmtBall, digits = 6} qFmt
      val sMid = UnitBall.formatBall {mode = RealBall.FmtMidpoint, digits = 6} qFmt
      val sInt = UnitBall.formatBall {mode = RealBall.FmtInterval, digits = 6} qFmt
      val sDimless = UnitBall.formatBall {mode = RealBall.FmtMidpoint, digits = 4}
        (UnitBall.make (RealBall.fromInt 42, Unit.dimensionless))
    in
      check ("pointUnit preserved", Unit.sameUnit (UnitBall.pointUnit p0, SiUnits.degC));
      check ("0 degC -> 32 degF at 256 bits",
        RealBall.containsInt (UnitBall.pointBall pF, 32));
      check ("0 degC -> 273.15 K at 256 bits",
        RealBall.contains (UnitBall.pointBall pK,
          RealBall.fromRational prec (Rational.make (5463, 20))));
      check ("100 degC -> 373.15 K at 256 bits",
        RealBall.contains (UnitBall.pointBall p373K,
          RealBall.fromRational prec (Rational.make (7463, 20))));
      check ("0 degC + 18 delta_degF = 10 degC",
        RealBall.containsInt (UnitBall.pointBall pShifted, 10));
      check ("100 degC - 0 degC = 100 delta_degC",
        RealBall.containsInt (UnitBall.ball delta, 100)
        andalso Unit.sameUnit (UnitBall.unit delta, SiUnits.deltaDegC));
      check ("affine_neg pointTo works",
        RealBall.containsInt (UnitBall.pointBall pNegInK, 5));
      check ("formatBall FmtBall ends with ' m' and contains '+/-'",
        String.isSuffix " m" sBall andalso String.isSubstring "+/-" sBall);
      check ("formatBall FmtMidpoint ends with ' m'",
        String.isSuffix " m" sMid);
      check ("formatBall FmtInterval ends with ' m'",
        String.isSuffix " m" sInt);
      check ("formatBall dimensionless omits ' 1'",
        sDimless = "42")
    end

  fun testErrorCases () =
    let
      val m1 = UnitBall.make (RealBall.one, SiUnits.meter)
      val s1 = UnitBall.make (RealBall.one, SiUnits.second)
      val j1 = UnitBall.make (RealBall.one, SiUnits.joule)
      val nm1 = UnitBall.make (RealBall.one, SiUnits.newtonMeter)
      val rad1 = UnitBall.make (RealBall.one, SiUnits.radian)
    in
      Expect.raises ("make rejects degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitBall.make (RealBall.zero, SiUnits.degC)));
      Expect.raises ("make rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitBall.make (RealBall.zero, SiUnits.dBm)));
      Expect.raises ("point rejects dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitBall.point (RealBall.zero, SiUnits.dBm)));
      Expect.raises ("add m + s raises DimensionMismatch", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitBall.add {prec = 64} (m1, s1)));
      Expect.raises ("add J + N*m(Torque) raises KindMismatch", isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitBall.add {prec = 64} (j1, nm1)));
      Expect.raises ("exp(1 rad) raises KindMismatch", isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitBall.exp {prec = 64} rad1));
      Expect.raises ("ln(1 m) raises DimensionMismatch", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitBall.ln {prec = 64} m1));
      Expect.raises ("sin(1 m) raises DimensionMismatch", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitBall.sin {prec = 64} m1));
      Expect.raises ("prec <= 0 raises InvalidArgument", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitBall.evalFactor {prec = 0} Unit.factorOne));
      Expect.raises ("negative k raises InvalidArgument", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitBall.fromUncertain {prec = 64, k = ~1.0}
          (UncertainQuantity.exact (1.0, SiUnits.meter))));
      Expect.raises ("evalFactor rejects negative stdUnc in raw MeasuredFactor",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitBall.evalFactor {prec = 64}
          (Unit.MeasuredFactor {value = 1.0, stdUnc = ~0.5})));
      Expect.raises ("evalFactor rejects non-positive rat in raw ExactFactor",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitBall.evalFactor {prec = 64}
          (Unit.ExactFactor {rat = Rational.zero, piExp = Rational.zero})));
      Expect.raises ("formatBall rejects digits > 400000 with LimitExceeded",
        isUnitErr UnitError.LimitExceeded,
        fn () => ignore (UnitBall.formatBall {mode = RealBall.FmtBall, digits = 500000} m1))
    end

  fun testCertifiedSoundnessRegressions () =
    let
      val prec = 256

      (* 1. MeasuredFactor interval soundness in to / lt / mul / divOp / pow *)
      val wideM = Unit.derived {
        name = "wide_m", symbol = "wm",
        factor = Unit.factorMeasured (1.0, 0.5),
        dim = Dimension.length
      }
      val q1Wm = UnitBall.make (RealBall.one, wideM)
      val q06M = UnitBall.fromExact {prec = prec}
        (ExactQuantity.make (Rational.make (3, 5), SiUnits.meter))
      val q06InWm = UnitBall.to {prec = prec} (q06M, wideM)

      val m20a = Unit.derived {
        name = "m20a", symbol = "m20a",
        factor = Unit.factorMeasured (1.0, 0.2),
        dim = Dimension.length
      }
      val m20b = Unit.derived {
        name = "m20b", symbol = "m20b",
        factor = Unit.factorMeasured (1.0, 0.2),
        dim = Dimension.length
      }
      val prodM = UnitBall.mul {prec = prec}
        (UnitBall.make (RealBall.one, m20a), UnitBall.make (RealBall.one, m20b))
      val quotM = UnitBall.divOp {prec = prec}
        (UnitBall.make (RealBall.one, m20a), UnitBall.make (RealBall.one, m20b))

      val mPowU = Unit.derived {
        name = "mpow", symbol = "mpow",
        factor = Unit.factorMeasured (2.0, 0.5),
        dim = Dimension.length
      }
      val pow2 = UnitBall.pow {prec = prec} (UnitBall.make (RealBall.one, mPowU), 2)
      val powNeg1 = UnitBall.pow {prec = prec} (UnitBall.make (RealBall.one, mPowU), ~1)

      (* 2. Exact pi-factor mixed with MeasuredFactor (stdUnc = 0) at 256 bits *)
      val measTwoRad = Unit.derived {
        name = "two_rad_m", symbol = "tworadm",
        factor = Unit.factorMeasured (2.0, 0.0),
        dim = Dimension.angle
      }
      val deg180 = UnitBall.fromExact {prec = prec}
        (ExactQuantity.make (Rational.fromInt 180, SiUnits.degree))
      val deg180InMeas2 = UnitBall.to {prec = prec} (deg180, measTwoRad)
      val halfPi256 = RealBall.divide prec (RealConst.pi prec, RealBall.fromInt 2)
      val riDeg180 = UnitBall.makeRealInf (RealInf.fromInt 180, SiUnits.degree)
      val riInMeas2 = UnitBall.realInfToBall {prec = prec}
        (UnitBall.realInfTo (riDeg180, measTwoRad))

      (* 3. sqrt on non-square exact compound unit (1000 km*m = 10^6 m^2 -> 1000 m) *)
      val kmM = Unit.mul (SiUnits.kilometer, SiUnits.meter)
      val areaNonSq = UnitBall.fromExact {prec = prec}
        (ExactQuantity.make (Rational.fromInt 1000, kmM))
      val rootNonSq = UnitBall.sqrt {prec = prec} areaNonSq
      val rootInM = UnitBall.to {prec = prec} (rootNonSq, SiUnits.meter)

      (* 4. Huge BigFloat exponent (2^3000000) without MathError.Budget or OOM *)
      val hugeExp : IntInf.int = IntInf.fromInt 3000000
      val hugeM = UnitBall.make (RealBall.fromBigFloat (BigFloat.from2Exp hugeExp), SiUnits.meter)
      val hugeKm = UnitBall.to {prec = 64} (hugeM, SiUnits.kilometer)
      val hugePtC = UnitBall.point (RealBall.fromBigFloat (BigFloat.from2Exp hugeExp), SiUnits.degC)
      val hugePtK = UnitBall.pointTo {prec = 64} (hugePtC, SiUnits.kelvin)

      (* 5. Exact trig on degree multiples and huge angles *)
      val sin180 = UnitBall.sin {prec = prec} deg180
      val cos90 = UnitBall.cos {prec = prec}
        (UnitBall.fromExact {prec = prec} (ExactQuantity.make (Rational.fromInt 90, SiUnits.degree)))
      val bigDeg = UnitBall.make (RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt 1000)), SiUnits.degree)
      val sinBigDeg = UnitBall.sin {prec = prec} bigDeg
      val expectedSinBig = RealElem.sinPi prec (RealBall.fromRational prec (Rational.make (4, 45)))

      (* 6. affine_neg with huge negative offset (K - 1e17) avoids cancellation *)
      val hugeNegReg = UnitRegistry.loadDefinitions {
        sourceName = NONE,
        text = "huge_neg_k = K - 1e17"
      } UnitRegistry.default
      val hugeNegU = Option.valOf (UnitRegistry.lookup (hugeNegReg, "huge_neg_k"))
      val offVal = BigFloat.fromIntInf (Option.valOf (IntInf.fromString "100000000000000000"))
      val pHugeNeg = UnitBall.point (
        RealBall.fromBigFloat (BigFloat.add (128, BigFloat.ToNearestEven, offVal, BigFloat.fromInt 5)),
        hugeNegU)
      val pHugeInK = UnitBall.pointTo {prec = 128} (pHugeNeg, SiUnits.kelvin)
      val pHugeAdded = UnitBall.pointAdd {prec = 128}
        (pHugeNeg, UnitBall.make (RealBall.fromInt 7, SiUnits.kelvin))
      val pHugeDiff = UnitBall.pointSub {prec = 128} (pHugeAdded, pHugeNeg)

      (* 7. Indeterminate on non-positive ln / negative sqrt *)
      val lnNeg = UnitBall.ln {prec = 64} (UnitBall.make (RealBall.negOne, Unit.dimensionless))
      val lnZeroCross = UnitBall.ln {prec = 64} (UnitBall.fromMidRad {
        mid = BigFloat.fromRealExact 0.5, rad = Mag.fromReal 1.0, unit = Unit.dimensionless
      })
      val sqrtNeg = UnitBall.sqrt {prec = 64} (UnitBall.make (RealBall.negOne, Unit.dimensionless))
    in
      check ("to(0.6 m, [1 +/- 0.5] m) contains extreme ratio 0.6/0.5 = 1.2 and 0.6/1.5 = 0.4",
        RealBall.contains (UnitBall.ball q06InWm, RealBall.fromRational prec (Rational.make (6, 5)))
        andalso RealBall.contains (UnitBall.ball q06InWm, RealBall.fromRational prec (Rational.make (2, 5))));
      check ("lt(1 [1 +/- 0.5]m, 0.6 m) is Unknown (not false SurelyFalse)",
        UnitBall.lt {prec = prec} (q1Wm, q06M) = RealBall.Unknown);
      check ("mul of [1 +/- 0.2] units encloses [0.64, 1.44] m^2",
        RealBall.contains (UnitBall.ball prodM, RealBall.fromRational prec (Rational.make (16, 25)))
        andalso RealBall.contains (UnitBall.ball prodM, RealBall.fromRational prec (Rational.make (36, 25))));
      check ("divOp of distinct [1 +/- 0.2] units encloses [2/3, 3/2]",
        RealBall.contains (UnitBall.ball quotM, RealBall.fromRational prec (Rational.make (2, 3)))
        andalso RealBall.contains (UnitBall.ball quotM, RealBall.fromRational prec (Rational.make (3, 2))));
      check ("pow(1 [2 +/- 0.5]m, 2) encloses [2.25, 6.25] m^2 and pow(-1) encloses [0.4, 2/3]",
        RealBall.contains (UnitBall.ball pow2, RealBall.fromRational prec (Rational.make (9, 4)))
        andalso RealBall.contains (UnitBall.ball pow2, RealBall.fromRational prec (Rational.make (25, 4)))
        andalso RealBall.contains (UnitBall.ball powNeg1, RealBall.fromRational prec (Rational.make (2, 5)))
        andalso RealBall.contains (UnitBall.ball powNeg1, RealBall.fromRational prec (Rational.make (2, 3))));
      check ("180 deg -> MeasuredFactor(2.0, 0.0) retains full 256-bit pi/2 enclosure",
        RealBall.overlaps (UnitBall.ball deg180InMeas2, halfPi256)
        andalso RealBall.relAccuracyBits (UnitBall.ball deg180InMeas2) >= 245);
      check ("realInfTo(180 deg, MeasuredFactor(2.0, 0.0)) retains full 256-bit pi/2",
        RealBall.overlaps (UnitBall.ball riInMeas2, halfPi256)
        andalso RealBall.relAccuracyBits (UnitBall.ball riInMeas2) >= 245);
      check ("sqrt(1000 km*m) -> m contains exact 1000 at 256 bits",
        RealBall.containsInt (UnitBall.ball rootInM, 1000));
      check ("huge exponent 2^3000000 m -> km and degC -> K succeed cleanly",
        RealBall.isFinite (UnitBall.ball hugeKm) andalso RealBall.isPositive (UnitBall.ball hugeKm)
        andalso RealBall.isFinite (UnitBall.pointBall hugePtK));
      check ("sin(180 deg) = 0 exact, cos(90 deg) = 0 exact, sin(2^1000 deg) accurate at 256 bits",
        RealBall.isZero (UnitBall.ball sin180)
        andalso RealBall.isZero (UnitBall.ball cos90)
        andalso RealBall.overlaps (UnitBall.ball sinBigDeg, expectedSinBig)
        andalso RealBall.relAccuracyBits (UnitBall.ball sinBigDeg) >= 245);
      check ("affine_neg K - 1e17 pointTo/pointAdd/pointSub avoid cancellation",
        RealBall.containsInt (UnitBall.pointBall pHugeInK, 5)
        andalso RealBall.containsInt (UnitBall.ball pHugeDiff, 7));
      check ("ln(-1), ln([0.5 +/- 1.0]), sqrt(-1) return non-finite indeterminate balls",
        not (RealBall.isFinite (UnitBall.ball lnNeg))
        andalso not (RealBall.isFinite (UnitBall.ball lnZeroCross))
        andalso not (RealBall.isFinite (UnitBall.ball sqrtNeg)))
    end

  val suite = Test.describe "units/realinf" [
    Test.it "certified deg/rad/turn at 256 bits" testCertifiedDegRad,
    Test.it "CODATA 2022 & UncertainQuantity enclosures" testCodataAndUncertain,
    Test.it "arithmetic & three-valued comparisons" testArithmeticAndTriComparisons,
    Test.it "RealInf symbolic conversions" testRealInfSymbolic,
    Test.it "affine points & formatBall" testAffinePointsAndFormatting,
    Test.it "error cases" testErrorCases,
    Test.it "certified soundness & edge-case regressions" testCertifiedSoundnessRegressions
  ]
end

structure UnitsRealInfTestsMain =
  Main (struct val name = "units/realinf" val tests = UnitsRealInfTests.suite end)
val () = UnitsRealInfTestsMain.main ()
