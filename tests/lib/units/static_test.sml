(* libraries: test/unit units collections unicode rational pretty source calendar *)
(* Unit tests for W3 compile-time static layer: StaticQty, StaticDimFn,
   and StaticAffineFn. *)
structure UnitsStaticTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  (* ---- All 38+ Tags & Dynamic Bridges ---- *)

  fun checkTag (label : string, tag : 'a StaticQty.dim_tag, expectedDim : Dimension.t) : unit =
    let
      val u = StaticQty.tagUnit tag
      val d = Unit.dimension u
      val dynIn = Quantity.make (4.25, u)
      val st = StaticQty.fromDyn tag dynIn
      val dynOut = StaticQty.toDyn tag st
      val ptIn = Quantity.point (4.25, u)
      val ptSt = StaticQty.pointFromDyn tag ptIn
      val ptOut = StaticQty.pointToDyn tag ptSt
    in
      check (label ^ " dimension matches", Dimension.equal (d, expectedDim));
      check (label ^ " toDyn/fromDyn round-trip",
        approx (1e~12, Quantity.value dynOut, 4.25)
        andalso Unit.sameUnit (Quantity.unit dynOut, u));
      check (label ^ " pointToDyn/pointFromDyn round-trip",
        approx (1e~12, Quantity.pointValue ptOut, 4.25)
        andalso Unit.sameUnit (Quantity.pointUnit ptOut, u))
    end

  fun testAllTags () =
    let
      val dCharge = Dimension.charge
      val dVoltage = Dimension.voltage
      val dResistance = Dimension.resistance
      val dConductance = Dimension.conductance
      val dCapacitance = Dimension.capacitance
      val dInductance = Dimension.inductance
      val dMagFlux = Dimension.magneticFlux
      val dMagField = Dimension.magneticField
      val dDensity = Dimension.density
      val dMomentum = Dimension.momentum
      val dDynVisc = Dimension.dynamicViscosity
      val dEntropy = Dimension.entropy
      val dMolarMass = Dimension.divOp (Dimension.mass, Dimension.amount)
      val dConc = Dimension.divOp (Dimension.amount, Dimension.volume)
    in
      checkTag ("tagDimensionless", StaticQty.tagDimensionless, Dimension.one);
      checkTag ("tagLength", StaticQty.tagLength, Dimension.length);
      checkTag ("tagMass", StaticQty.tagMass, Dimension.mass);
      checkTag ("tagTime", StaticQty.tagTime, Dimension.time);
      checkTag ("tagCurrent", StaticQty.tagCurrent, Dimension.current);
      checkTag ("tagTemp", StaticQty.tagTemp, Dimension.temperature);
      checkTag ("tagAmount", StaticQty.tagAmount, Dimension.amount);
      checkTag ("tagLuminosity", StaticQty.tagLuminosity, Dimension.luminousIntensity);
      checkTag ("tagInfo", StaticQty.tagInfo, Dimension.information);
      checkTag ("tagAngle", StaticQty.tagAngle, Dimension.angle);
      checkTag ("tagSolidAngle", StaticQty.tagSolidAngle, Dimension.solidAngle);
      checkTag ("tagArea", StaticQty.tagArea, Dimension.area);
      checkTag ("tagVolume", StaticQty.tagVolume, Dimension.volume);
      checkTag ("tagVelocity", StaticQty.tagVelocity, Dimension.velocity);
      checkTag ("tagAcceleration", StaticQty.tagAcceleration, Dimension.acceleration);
      checkTag ("tagForce", StaticQty.tagForce, Dimension.force);
      checkTag ("tagEnergy", StaticQty.tagEnergy, Dimension.energy);
      checkTag ("tagTorque", StaticQty.tagTorque, Dimension.torque);
      checkTag ("tagPower", StaticQty.tagPower, Dimension.power);
      checkTag ("tagPressure", StaticQty.tagPressure, Dimension.pressure);
      checkTag ("tagFrequency", StaticQty.tagFrequency, Dimension.frequency);
      checkTag ("tagAngularVel", StaticQty.tagAngularVel, Dimension.angularVelocity);
      checkTag ("tagActivity", StaticQty.tagActivity, Dimension.activity);
      checkTag ("tagCharge", StaticQty.tagCharge, dCharge);
      checkTag ("tagVoltage", StaticQty.tagVoltage, dVoltage);
      checkTag ("tagResistance", StaticQty.tagResistance, dResistance);
      checkTag ("tagConductance", StaticQty.tagConductance, dConductance);
      checkTag ("tagCapacitance", StaticQty.tagCapacitance, dCapacitance);
      checkTag ("tagInductance", StaticQty.tagInductance, dInductance);
      checkTag ("tagMagneticFlux", StaticQty.tagMagneticFlux, dMagFlux);
      checkTag ("tagMagneticField", StaticQty.tagMagneticField, dMagField);
      checkTag ("tagDensity", StaticQty.tagDensity, dDensity);
      checkTag ("tagMomentum", StaticQty.tagMomentum, dMomentum);
      checkTag ("tagDynamicViscosity", StaticQty.tagDynamicViscosity, dDynVisc);
      checkTag ("tagEntropy", StaticQty.tagEntropy, dEntropy);
      checkTag ("tagMolarMass", StaticQty.tagMolarMass, dMolarMass);
      checkTag ("tagConcentration", StaticQty.tagConcentration, dConc);
      checkTag ("tagAbsorbedDose", StaticQty.tagAbsorbedDose, Dimension.absorbedDose);
      checkTag ("tagEquivalentDose", StaticQty.tagEquivalentDose, Dimension.equivalentDose)
    end

  (* ---- Kind Enforcement & Dynamic Bridge Conversions ---- *)

  fun testDynamicBridgesAndKinds () =
    let
      val qKm = Quantity.make (2.5, SiUnits.kilometer)
      val sLen = StaticQty.fromDyn StaticQty.tagLength qKm
      val qPlainTorque = Quantity.make (15.0, Unit.mul (SiUnits.newton, SiUnits.meter))
      val sEnergyFromPlain = StaticQty.fromDyn StaticQty.tagEnergy qPlainTorque
      val sTorqueFromPlain = StaticQty.fromDyn StaticQty.tagTorque qPlainTorque
      val ptDegC = Quantity.point (20.0, SiUnits.degC)
      val stTempPt = StaticQty.pointFromDyn StaticQty.tagTemp ptDegC
    in
      check ("fromDyn converts km -> m", approx (1e~12, StaticQty.inMeters sLen, 2500.0));
      check ("fromDyn accepts KindPlain into KindEnergy",
        approx (1e~12, StaticQty.inJoules sEnergyFromPlain, 15.0));
      check ("fromDyn accepts KindPlain into KindTorque",
        approx (1e~12, StaticQty.inNewtonMeters sTorqueFromPlain, 15.0));
      check ("pointFromDyn degC -> celsius",
        approx (1e~12, StaticQty.inCelsius stTempPt, 20.0));
      check ("pointFromDyn degC -> kelvin",
        approx (1e~12, StaticQty.inKelvin stTempPt, 293.15));

      Expect.raises ("fromDyn tagEnergy rejects KindTorque",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (StaticQty.fromDyn StaticQty.tagEnergy
          (Quantity.make (10.0, SiUnits.newtonMeter))));
      Expect.raises ("fromDyn tagTorque rejects KindEnergy",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (StaticQty.fromDyn StaticQty.tagTorque
          (Quantity.make (10.0, SiUnits.joule))));
      Expect.raises ("fromDyn tagFrequency rejects KindActivity",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (StaticQty.fromDyn StaticQty.tagFrequency
          (Quantity.make (10.0, SiUnits.becquerel))));
      Expect.raises ("fromDyn tagAbsorbedDose rejects KindEquivalentDose",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (StaticQty.fromDyn StaticQty.tagAbsorbedDose
          (Quantity.make (1.0, SiUnits.sievert))));
      Expect.raises ("fromDyn tagLength rejects time",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (StaticQty.fromDyn StaticQty.tagLength
          (Quantity.make (1.0, SiUnits.second))));
      Expect.raises ("pointFromDyn tagLength rejects time",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (StaticQty.pointFromDyn StaticQty.tagLength
          (Quantity.point (1.0, SiUnits.second))));
      Expect.raises ("pointFromDyn tagEnergy rejects KindTorque",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (StaticQty.pointFromDyn StaticQty.tagEnergy
          (Quantity.point (1.0, SiUnits.newtonMeter))))
    end

  (* ---- Constructors, Extractors, Polymorphic Ops, Combinators ---- *)

  fun testConstructorsAndCombinators () =
    let
      val l1 = StaticQty.kilometers 1.5
      val l2 = StaticQty.meters 500.0
      val lSum = StaticQty.add (l1, l2)
      val lSub = StaticQty.sub (l1, l2)
      val lNeg = StaticQty.neg l2
      val lAbs = StaticQty.abs lNeg
      val lScaled = StaticQty.scale (3.0, l2)
      val lZero : StaticQty.length StaticQty.qty = StaticQty.zero ()
      val lMin = StaticQty.min (l1, l2)
      val lMax = StaticQty.max (l1, l2)
      val lClamped = StaticQty.clamp {lo = StaticQty.meters 100.0, hi = StaticQty.meters 1000.0} l1
      val lLerp = StaticQty.lerp (l2, l1, 0.25)
      val lSumList = StaticQty.sum [
        StaticQty.meters 1.0e16,
        StaticQty.meters 1.0,
        StaticQty.meters ~1.0e16
      ]
      val lMean = StaticQty.mean [StaticQty.meters 10.0, StaticQty.meters 20.0, StaticQty.meters 30.0]

      (* Length / Mass / Time extractors *)
      val lFt = StaticQty.feet 10.0
      val lIn = StaticQty.inches 24.0
      val lMi = StaticQty.miles 1.0
      val mKg = StaticQty.kilograms 2.0
      val mG = StaticQty.grams 500.0
      val mLb = StaticQty.pounds 10.0
      val tS = StaticQty.seconds 120.0
      val tMin = StaticQty.minutes 2.0
      val tHr = StaticQty.hours 1.0

      (* Velocity / Pressure / Electrical / Info *)
      val vKmh = StaticQty.kmPerHour 36.0
      val vMph = StaticQty.milesPerHour 60.0
      val pBar = StaticQty.bars 2.0
      val pPsi = StaticQty.psi 14.69594877551345
      val infoKiB = StaticQty.kibibytes 1.0
      val infoB = StaticQty.bytes 1024.0

      (* Physics combinators *)
      val area = StaticQty.areaFromLengths (StaticQty.meters 3.0, StaticQty.meters 4.0)
      val vol = StaticQty.volumeFromAreaLength (area, StaticQty.meters 5.0)
      val vel = StaticQty.velocityFromLengthTime (StaticQty.meters 100.0, StaticQty.seconds 10.0)
      val dist = StaticQty.lengthFromVelocityTime (vel, StaticQty.seconds 4.0)
      val travTime = StaticQty.timeFromLengthVelocity (dist, vel)
      val acc = StaticQty.accelFromVelocityTime (vel, StaticQty.seconds 2.0)
      val dv = StaticQty.velocityFromAccelTime (acc, StaticQty.seconds 3.0)
      val force = StaticQty.forceFromMassAccel (StaticQty.kilograms 5.0, acc)
      val acc2 = StaticQty.accelFromForceMass (force, StaticQty.kilograms 5.0)
      val work = StaticQty.energyFromForceLength (force, StaticQty.meters 3.0)
      val torque = StaticQty.torqueFromForceLength (force, StaticQty.meters 3.0)
      val power = StaticQty.powerFromEnergyTime (work, StaticQty.seconds 5.0)
      val energy2 = StaticQty.energyFromPowerTime (power, StaticQty.seconds 5.0)
      val press = StaticQty.pressureFromForceArea (force, area)
      val force2 = StaticQty.forceFromPressureArea (press, area)
      val dens = StaticQty.densityFromMassVolume (StaticQty.kilograms 120.0, vol)
      val mass2 = StaticQty.massFromDensityVolume (dens, vol)
      val mom = StaticQty.momentumFromMassVelocity (StaticQty.kilograms 2.0, vel)
      val freq = StaticQty.freqFromPeriod (StaticQty.seconds 0.01)
      val period = StaticQty.periodFromFreq freq
      val omega = StaticQty.angularVelFromAngleTime (StaticQty.degrees 180.0, StaticQty.seconds 2.0)
      val volts = StaticQty.voltageFromCurrentResistance (StaticQty.amperes 2.0, StaticQty.ohms 5.0)
      val elecP = StaticQty.powerFromVoltageCurrent (volts, StaticQty.amperes 2.0)
      val charge = StaticQty.chargeFromCurrentTime (StaticQty.amperes 3.0, StaticQty.seconds 4.0)
      val ke = StaticQty.kineticEnergy (StaticQty.kilograms 4.0, StaticQty.metersPerSec 3.0)
      val pe = StaticQty.potentialEnergy (StaticQty.kilograms 2.0, StaticQty.metersPerSec2 10.0, StaticQty.meters 5.0)
    in
      check ("add 1.5km + 500m = 2km", approx (1e~12, StaticQty.inKilometers lSum, 2.0));
      check ("sub 1.5km - 500m = 1000m", approx (1e~12, StaticQty.inMeters lSub, 1000.0));
      check ("abs (~500m)", approx (1e~12, StaticQty.inMeters lAbs, 500.0));
      check ("scale 3 * 500m", approx (1e~12, StaticQty.inMeters lScaled, 1500.0));
      check ("ratio 1500m / 500m = 3", approx (1e~12, StaticQty.ratio (l1, l2), 3.0));
      check ("zero = 0", approx (1e~15, StaticQty.inMeters lZero, 0.0));
      check ("compare", StaticQty.compare (l2, l1) = LESS);
      check ("min/max", approx (1e~12, StaticQty.inMeters lMin, 500.0)
        andalso approx (1e~12, StaticQty.inMeters lMax, 1500.0));
      check ("clamp", approx (1e~12, StaticQty.inMeters lClamped, 1000.0));
      check ("lerp", approx (1e~12, StaticQty.inMeters lLerp, 750.0));
      check ("lerp overflow-safe at 1e308",
        Real.== (StaticQty.inMeters (StaticQty.lerp (StaticQty.meters ~1.0e308, StaticQty.meters 1.0e308, 0.5)), 0.0));
      check ("sum Neumaier", approx (1e~12, StaticQty.inMeters lSumList, 1.0));
      check ("mean", approx (1e~12, StaticQty.inMeters lMean, 20.0));
      check ("close", StaticQty.close {relTol = 1e~9, absTol = 0.0} (tS, tMin));
      check ("feet/inches/miles",
        approx (1e~12, StaticQty.inFeet lFt, 10.0)
        andalso approx (1e~12, StaticQty.inFeet lIn, 2.0)
        andalso approx (1e~12, StaticQty.inInches lIn, 24.0)
        andalso approx (1e~12, StaticQty.inMiles lMi, 1.0)
        andalso approx (1e~12, StaticQty.inMeters lMi, 1609.344));
      check ("mass units",
        approx (1e~12, StaticQty.inKilograms mKg, 2.0)
        andalso approx (1e~12, StaticQty.inGrams mG, 500.0)
        andalso approx (1e~12, StaticQty.inKilograms mG, 0.5)
        andalso approx (1e~12, StaticQty.inPounds mLb, 10.0));
      check ("time units",
        approx (1e~12, StaticQty.inSeconds tS, 120.0)
        andalso approx (1e~12, StaticQty.inMinutes tS, 2.0)
        andalso approx (1e~12, StaticQty.inHours tHr, 1.0)
        andalso approx (1e~12, StaticQty.inSeconds tHr, 3600.0));
      check ("velocity/pressure/info",
        approx (1e~12, StaticQty.inMetersPerSec vKmh, 10.0)
        andalso approx (1e~12, StaticQty.inKmPerHour vKmh, 36.0)
        andalso approx (1e~12, StaticQty.inMilesPerHour vMph, 60.0)
        andalso approx (1e~12, StaticQty.inPascals pBar, 2.0e5)
        andalso approx (1e~12, StaticQty.inBars pBar, 2.0)
        andalso approx (1e~9, StaticQty.inPsi pPsi, 14.69594877551345)
        andalso approx (1e~12, StaticQty.inBytes infoKiB, 1024.0)
        andalso approx (1e~12, StaticQty.inKibibytes infoB, 1.0));
      check ("combinators mechanics",
        approx (1e~12, Quantity.value (StaticQty.toDyn StaticQty.tagArea area), 12.0)
        andalso approx (1e~12, Quantity.value (StaticQty.toDyn StaticQty.tagVolume vol), 60.0)
        andalso approx (1e~12, StaticQty.inMetersPerSec vel, 10.0)
        andalso approx (1e~12, StaticQty.inMeters dist, 40.0)
        andalso approx (1e~12, StaticQty.inSeconds travTime, 4.0)
        andalso approx (1e~12, StaticQty.inMetersPerSec2 acc, 5.0)
        andalso approx (1e~12, StaticQty.inMetersPerSec dv, 15.0)
        andalso approx (1e~12, StaticQty.inNewtons force, 25.0)
        andalso approx (1e~12, StaticQty.inMetersPerSec2 acc2, 5.0)
        andalso approx (1e~12, StaticQty.inJoules work, 75.0)
        andalso approx (1e~12, StaticQty.inNewtonMeters torque, 75.0)
        andalso approx (1e~12, StaticQty.inWatts power, 15.0)
        andalso approx (1e~12, StaticQty.inJoules energy2, 75.0)
        andalso approx (1e~12, StaticQty.inPascals press, 25.0 / 12.0)
        andalso approx (1e~12, StaticQty.inNewtons force2, 25.0)
        andalso approx (1e~12, Quantity.value (StaticQty.toDyn StaticQty.tagDensity dens), 2.0)
        andalso approx (1e~12, StaticQty.inKilograms mass2, 120.0)
        andalso approx (1e~12, Quantity.value (StaticQty.toDyn StaticQty.tagMomentum mom), 20.0));
      check ("combinators freq/em/energy",
        approx (1e~12, StaticQty.inHertz freq, 100.0)
        andalso approx (1e~12, StaticQty.inSeconds period, 0.01)
        andalso approx (1e~12, Quantity.value (StaticQty.toDyn StaticQty.tagAngularVel omega), Math.pi / 2.0)
        andalso approx (1e~12, StaticQty.inVolts volts, 10.0)
        andalso approx (1e~12, StaticQty.inWatts elecP, 20.0)
        andalso approx (1e~12, Quantity.value (StaticQty.toDyn StaticQty.tagCharge charge), 12.0)
        andalso approx (1e~12, StaticQty.inJoules ke, 18.0)
        andalso approx (1e~12, StaticQty.inJoules pe, 100.0));
      check ("trig functions",
        approx (1e~12, StaticQty.sinAngle (StaticQty.degrees 30.0), 0.5)
        andalso approx (1e~12, StaticQty.cosAngle (StaticQty.degrees 60.0), 0.5)
        andalso approx (1e~12, StaticQty.tanAngle (StaticQty.degrees 45.0), 1.0)
        andalso approx (1e~12, StaticQty.inDegrees (StaticQty.atan2Same (StaticQty.meters 1.0, StaticQty.meters 1.0)), 45.0)
        andalso approx (1e~12, StaticQty.inRadians (StaticQty.radians 1.25), 1.25));
      Expect.raises ("clamp rejects lo > hi", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (StaticQty.clamp {lo = StaticQty.meters 10.0, hi = StaticQty.meters 5.0} l1));
      Expect.raises ("mean rejects []", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (StaticQty.mean ([] : StaticQty.length StaticQty.qty list)))
    end

  (* ---- Affine Point / Delta Safety in StaticQty ---- *)

  fun testStaticAffineTemp () =
    let
      val p0 = StaticQty.celsiusPoint 0.0
      val pF = StaticQty.fahrenheitPoint 212.0
      val pK = StaticQty.kelvinPoint 300.0
      val pShifted = StaticQty.pointAdd (p0, StaticQty.fahrenheitDelta 18.0)
      val d = StaticQty.pointSub (pF, p0)
    in
      check ("0 degC = 32 degF = 273.15 K",
        Real.== (StaticQty.inFahrenheit p0, 32.0)
        andalso Real.== (StaticQty.inKelvin p0, 273.15));
      check ("bit-exact C -> F and -459.67 F = 0 K",
        Real.== (StaticQty.inFahrenheit (StaticQty.celsiusPoint 100.0), 212.0)
        andalso Real.== (StaticQty.inFahrenheit (StaticQty.celsiusPoint ~40.0), ~40.0)
        andalso Real.== (StaticQty.inFahrenheit (StaticQty.celsiusPoint 20.0), 68.0)
        andalso Real.== (StaticQty.inCelsius (StaticQty.fahrenheitPoint 32.0), 0.0)
        andalso Real.== (StaticQty.inKelvin (StaticQty.fahrenheitPoint ~459.67), 0.0));
      check ("212 degF = 100 degC", approx (1e~12, StaticQty.inCelsius pF, 100.0));
      check ("300 K = 26.85 degC", approx (1e~12, StaticQty.inCelsius pK, 26.85));
      check ("0 degC + 18 delta_degF = 10 degC",
        approx (1e~12, StaticQty.inCelsius pShifted, 10.0));
      check ("212 degF - 0 degC = 100 delta_degC = 180 delta_degF",
        approx (1e~12, StaticQty.inKelvinDelta d, 100.0)
        andalso approx (1e~12, StaticQty.inFahrenheitDelta d, 180.0));
      check ("pointCompare/pointMin/pointMax",
        StaticQty.pointCompare (p0, pF) = LESS
        andalso approx (1e~12, StaticQty.inCelsius (StaticQty.pointMin (p0, pF)), 0.0)
        andalso approx (1e~12, StaticQty.inCelsius (StaticQty.pointMax (p0, pF)), 100.0))
    end

  (* ---- Generative Functors: StaticDimFn & StaticAffineFn ---- *)

  structure Stress = StaticDimFn (val unit = SiUnits.pascal)

  structure TempC = StaticAffineFn (
    val pointUnit = SiUnits.degC
    val deltaUnit = SiUnits.deltaDegF
  )

  structure GaugePsi = StaticAffineFn (
    val pointUnit = SiUnits.psi
    val deltaUnit = SiUnits.psi
  )

  fun testGenerativeFunctors () =
    let
      val s1 = Stress.fromCanonical 2.0e6
      val s2 = Stress.fromCanonical 5.0e5
      val sSum = Stress.add (s1, s2)
      val sDiff = Stress.sub (s1, s2)
      val sNeg = Stress.neg s2
      val sAbs = Stress.abs sNeg
      val sScaled = Stress.scale (2.0, s2)
      val sZero = Stress.zero
      val dynStress = Stress.toDyn sSum
      val backStress = Stress.fromDyn (Quantity.make (3.0, SiUnits.bar))

      val tp1 = TempC.pointFromCanonical 20.0
      val td = TempC.deltaFromCanonical 18.0
      val tp2 = TempC.pointAdd (tp1, td)
      val tdSub = TempC.pointSub (tp2, tp1)
      val tdDouble = TempC.deltaAdd (td, td)
      val tdDiff = TempC.deltaSub (tdDouble, td)
      val tdHalf = TempC.deltaScale (0.5, td)
      val dynTp = TempC.pointToDyn tp2
      val backTp = TempC.pointFromDyn (Quantity.point (300.0, SiUnits.kelvin))
      val dynTd = TempC.deltaToDyn td
      val backTd = TempC.deltaFromDyn (Quantity.make (10.0, SiUnits.deltaDegC))

      val gp = GaugePsi.pointAdd (GaugePsi.pointFromCanonical 14.7, GaugePsi.deltaFromCanonical 5.3)
    in
      check ("StaticDimFn canonicalUnit", Unit.sameUnit (Stress.canonicalUnit, SiUnits.pascal));
      check ("StaticDimFn ops",
        approx (1e~12, Stress.toCanonical sZero, 0.0)
        andalso approx (1e~12, Stress.toCanonical sSum, 2.5e6)
        andalso approx (1e~12, Stress.toCanonical sDiff, 1.5e6)
        andalso approx (1e~12, Stress.toCanonical sAbs, 5.0e5)
        andalso approx (1e~12, Stress.toCanonical sScaled, 1.0e6)
        andalso approx (1e~12, Stress.ratio (s1, s2), 4.0)
        andalso Stress.compare (s2, s1) = LESS);
      check ("StaticDimFn toDyn/fromDyn",
        approx (1e~12, Quantity.value dynStress, 2.5e6)
        andalso approx (1e~12, Stress.toCanonical backStress, 3.0e5));
      Expect.raises ("StaticDimFn fromDyn rejects length",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (Stress.fromDyn (Quantity.make (1.0, SiUnits.meter))));

      check ("StaticAffineFn mixed degC + deltaDegF",
        approx (1e~12, TempC.pointToCanonical tp2, 30.0)
        andalso approx (1e~12, TempC.deltaToCanonical tdSub, 18.0)
        andalso approx (1e~12, TempC.deltaToCanonical tdDiff, 18.0)
        andalso approx (1e~12, TempC.deltaToCanonical tdHalf, 9.0)
        andalso TempC.comparePoint (tp1, tp2) = LESS);
      check ("StaticAffineFn dynamic bridges",
        approx (1e~12, Quantity.pointValue dynTp, 30.0)
        andalso approx (1e~12, TempC.pointToCanonical backTp, 26.85)
        andalso approx (1e~12, Quantity.value dynTd, 18.0)
        andalso approx (1e~12, TempC.deltaToCanonical backTd, 18.0));
      check ("StaticAffineFn linear psi",
        approx (1e~12, GaugePsi.pointToCanonical gp, 20.0));
      Expect.raises ("StaticAffineFn pointFromDyn rejects length",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (TempC.pointFromDyn (Quantity.point (1.0, SiUnits.meter))));
      Expect.raises ("StaticAffineFn deltaFromDyn rejects length",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (TempC.deltaFromDyn (Quantity.make (1.0, SiUnits.meter))))
    end

  val suite = Test.describe "units/static" [
    Test.it "all 38+ tags and dynamic bridges" testAllTags,
    Test.it "dynamic bridges and strict kind enforcement" testDynamicBridgesAndKinds,
    Test.it "constructors, extractors, and combinators" testConstructorsAndCombinators,
    Test.it "affine point/delta temperature safety" testStaticAffineTemp,
    Test.it "StaticDimFn and StaticAffineFn generative functors" testGenerativeFunctors
  ]
end

structure UnitsStaticTestsMain =
  Main (struct val name = "units/static" val tests = UnitsStaticTests.suite end)
val () = UnitsStaticTestsMain.main ()
